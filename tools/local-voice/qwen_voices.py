"""Build a local Qwen voice bank using the addon's existing casting and radio filter."""
import argparse
import hashlib
import json
import msvcrt
import sys
import tempfile
from collections import defaultdict
from pathlib import Path

import numpy as np
import soundfile as sf
import torch
from qwen_tts import Qwen3TTSModel

LOCAL = Path(__file__).resolve().parent
sys.path.insert(0, str(LOCAL.parent))
import make_voices as voices
from voice_audio import MIN_CLIP_SECONDS, check_dxrevive, encode_speech
from voice_settings import SETTINGS, catalog, defaults_for, dxrevive_options, load_settings, resolve, tone_for, upgrade, voice_prompt

REVISION = "5ecdb67327fd37bb2e042aab12ff7391903235d3"
SNAPSHOT = LOCAL / "qwen-cache/models--Qwen--Qwen3-TTS-12Hz-1.7B-VoiceDesign/snapshots" / REVISION
OUT = LOCAL / "qwen"
SEED = 42
POLICE_SEED = 84
BATCH_SIZE = 8
ROLE_PROMPT = " Read each paragraph once in the same voice, with a full second of silence between paragraphs."


def trim_edges(samples, rate, start, end):
    frame = max(1, rate // 100)
    frames = np.arange(start, end, frame)
    peaks = np.maximum.reduceat(np.abs(samples[start:end]), frames - start)
    audible = np.flatnonzero(peaks >= 10 ** (-50 / 20))
    if not len(audible):
        return start, end
    # Keep a short margin for soft consonants and breaths at the edges.
    margin = round(rate * 0.04)
    first = max(start, int(frames[audible[0]]) - margin)
    last = min(end, int(frames[audible[-1]]) + frame + margin)
    return (first, last) if last - first >= MIN_CLIP_SECONDS * rate else (start, end)


def split_role(samples, rate, lines):
    # shortcut: use deliberate silence; upgrade to text alignment if Qwen skips pauses.
    frame = rate // 100
    windows = samples[:len(samples) // frame * frame].reshape(-1, frame)
    quiet = np.max(np.abs(windows), axis=1) < 0.008
    starts = np.flatnonzero(np.diff(np.r_[False, quiet, False].astype(int)) == 1)
    ends = np.flatnonzero(np.diff(np.r_[False, quiet, False].astype(int)) == -1)
    pauses = [(b - a, (a + b) // 2 * frame) for a, b in zip(starts, ends)
              if b - a >= 22 and a > 15 and b < len(quiet) - 15]
    needed = len(lines) - 1
    if 0 < needed < len(pauses):
        ranked = sorted(pauses, reverse=True)
        shortest_boundary = ranked[needed - 1][0]
        longest_extra = ranked[needed][0]
        if shortest_boundary - longest_extra >= 12 and shortest_boundary >= 1.4 * longest_extra:
            pauses = ranked[:needed]
    cuts = sorted(cut for _, cut in pauses)
    if len(cuts) != len(lines) - 1:
        raise ValueError(f"Expected {len(lines) - 1} pauses, found {len(cuts)}")
    points = [0, *cuts, len(samples)]
    return [trim_edges(samples, rate, start, end) for start, end in zip(points, points[1:])]


def usable_audio(samples, rate):
    return (rate == 24000 and 0 < len(samples) < 383 * 1920
            and np.isfinite(samples).all() and np.std(samples) >= 0.001)


def save_take(root, paths, samples, rate, bounds=(), error=""):
    take = root / Path(paths[0]).with_suffix(".wav")
    take.parent.mkdir(parents=True, exist_ok=True)
    sf.write(take, samples, rate)
    info = {
        "anchor": paths[0], "clips": paths, "split_error": error,
        "cues": [{"clip": path, "start": start / rate} for path, (start, _) in zip(paths, bounds)],
    }
    if bounds:
        info["ranges"] = [[start / rate, end / rate] for start, end in bounds]
    take.with_suffix(".json").write_text(json.dumps(info), encoding="utf-8")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--language", choices=voices.LANGS)
    parser.add_argument("--only", help="Build one line ID")
    parser.add_argument("--clip", action="append", help="Build this relative OGG path (repeatable)")
    parser.add_argument("--force", action="store_true")
    parser.add_argument("--police", action="store_true", help="Build only police lines and dialogue roles")
    parser.add_argument("--shared-takes", action="store_true", help="Generate each dialogue role as one take and split at pauses")
    parser.add_argument("--strict-shared-takes", action="store_true", help="Fail if a shared take cannot be split")
    parser.add_argument("--selection", type=Path, help="JSON list of relative OGG paths")
    parser.add_argument("--takes-dir", type=Path, help="Save full shared takes and their cut points for preview")
    parser.add_argument("--settings", type=Path, default=SETTINGS)
    parser.add_argument("--output", type=Path, default=OUT)
    args = parser.parse_args()
    rows = catalog(voices)
    defaults = defaults_for(rows)
    settings = upgrade(load_settings(args.settings), rows)
    dxrevive = dxrevive_options(settings)
    selected = set(args.clip or ())
    if args.selection:
        selected.update(json.loads(args.selection.read_text(encoding="utf-8-sig")))
    roles = defaultdict(list)
    jobs = []
    for path, row in sorted(rows.items()):
        if row["builtin"]:
            continue
        language = row["language"].title()
        gender = "female" if row["female"] else "male"
        options = resolve(settings, row, defaults)
        line = options["text"]
        tone = tone_for(row)
        direction = voice_prompt(settings, options, language, gender, tone)
        seed, effect = options["seed"], options["filter"]
        signature = (REVISION, seed, line, direction, effect, voices.RADIO if effect == "metrocop" else "", 7)
        if dxrevive:
            signature += ("dxrevive", *dxrevive)
        sig = hashlib.sha256(repr(signature).encode()).hexdigest()
        dest = args.output / path
        stamp = dest.with_suffix(".sha256")
        jobs.append((line, language, direction, row["police"], dest, stamp, sig, seed, effect))
        if args.shared_takes and row["role"]:
            cue = options.get("delivery")
            profile_prompt = voice_prompt(settings, {**options, "delivery": None}, language, gender, tone) if cue else direction
            roles[language, row["cast"]].append((row["number"], jobs[-1], profile_prompt, cue))

    if args.only and not any(job[4].parent.name == args.only for job in jobs):
        parser.error("Unknown line ID")
    unknown = selected - {job[4].relative_to(args.output).as_posix() for job in jobs}
    if unknown:
        parser.error(f"Unknown clip: {min(unknown)}")
    jobs.sort(key=lambda job: (job[1], len(job[0])))
    batches = [jobs[i:i + BATCH_SIZE] for i in range(0, len(jobs), BATCH_SIZE)]
    pending = set()
    role_jobs = {}
    role_prompts = {}
    for members in roles.values():
        if len(members) < 2:
            continue
        members.sort()
        group = [job for _, job, _, _ in members]
        cues = [f"Paragraph {i}: {cue}" for i, (_, _, _, cue) in enumerate(members, 1) if cue]
        take_prompt = ROLE_PROMPT
        if cues:
            take_prompt += "\nFollow these delivery cues in the same voice. Do not speak the cues.\n" + "\n".join(cues)
        role_prompts[group[0][4]] = members[0][2] + take_prompt
        signature = hashlib.sha256(repr((take_prompt, 3, [job[6] for job in group])).encode()).hexdigest()
        group = [(*job[:6], f"role:{signature}:{i}", *job[7:]) for i, job in enumerate(group)]
        role_jobs.update((job[4], group) for job in group)
    for batch in batches:
        batch_sig = hashlib.sha256("".join(job[6] for job in batch).encode()).hexdigest()
        for i, job in enumerate(batch):
            dest, stamp = job[4:6]
            sig = f"{batch_sig}:{i}"
            if dest in role_jobs:
                sig = next(member[6] for member in role_jobs[dest] if member[4] == dest)
            batch[i] = (*job[:6], sig, *job[7:])
            if args.police and not job[3]:
                continue
            if args.language and dest.parent.parent.name != args.language:
                continue
            if args.only and dest.parent.name != args.only:
                continue
            if selected and dest.relative_to(args.output).as_posix() not in selected:
                continue
            if args.force or not dest.is_file() or not stamp.is_file() or stamp.read_text() != sig:
                pending.add(dest)
    for dest in tuple(pending):
        if dest in role_jobs:
            pending.update(job[4] for job in role_jobs[dest])
    print(f"{len(pending)} clips to generate (citizens seed {SEED}, police seed {POLICE_SEED})", flush=True)
    if not pending:
        return
    if dxrevive:
        check_dxrevive()
    if not torch.cuda.is_available():
        raise RuntimeError("CUDA is unavailable in the local Qwen environment")
    model = Qwen3TTSModel.from_pretrained(
        str(SNAPSHOT), device_map="cuda:0", dtype=torch.bfloat16, attn_implementation="sdpa",
    )
    args.output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".qwen-", dir=args.output) as folder:
        raw = Path(folder) / "raw.wav"
        encoded = raw.with_suffix(".ogg")
        def generate(batch):
            torch.manual_seed(batch[0][7])
            return model.generate_voice_design(
                text=[job[0] for job in batch], language=[job[1] for job in batch],
                instruct=[job[2] for job in batch], max_new_tokens=384,
            )

        def render():
            shared = set()
            groups = {group[0][5]: group for dest, group in role_jobs.items() if dest in pending}
            for group in groups.values():
                paths = [job[4].relative_to(args.output).as_posix() for job in group]
                lines = [job[0] for job in group]
                token_limit = min(4096, max(192, 32 * len(lines) + 2 * sum(map(len, lines))))
                torch.manual_seed(group[0][7])
                (samples,), rate = model.generate_voice_design(
                    text="\n\n".join(lines), language=group[0][1],
                    instruct=role_prompts[group[0][4]], max_new_tokens=token_limit,
                )
                try:
                    if len(samples) >= (token_limit - 1) * 1920:
                        raise ValueError("shared take reached the token limit")
                    bounds = split_role(samples, rate, lines)
                    pieces = [samples[start:end] for start, end in bounds]
                    if any(not np.isfinite(piece).all() or np.std(piece) < 0.001
                           or len(piece) < MIN_CLIP_SECONDS * rate for piece in pieces):
                        raise ValueError("implausible segment length")
                except ValueError as exc:
                    if args.takes_dir and len(samples) and np.isfinite(samples).all() and np.std(samples) >= 0.001:
                        save_take(args.takes_dir, paths, samples, rate, error=str(exc))
                        shared.update(job[4] for job in group)
                        print(f"Uncut preview for {paths[0]}: {exc}", flush=True)
                        continue
                    if args.strict_shared_takes:
                        raise ValueError(f"{paths[0]}: {exc}") from exc
                    print(f"Separate takes for {group[0][4]}: {exc}", flush=True)
                    continue
                shared.update(job[4] for job in group)
                if args.takes_dir:
                    save_take(args.takes_dir, paths, samples, rate, bounds)
                for job, samples in zip(group, pieces, strict=True):
                    yield job, samples, rate
            for batch in batches:
                batch = [job for job in batch if job[4] not in shared]
                if not any(job[4] in pending for job in batch):
                    continue
                if selected:
                    for job in batch:
                        if job[4] in pending:
                            (samples,), rate = generate([job])
                            yield job, samples, rate
                    continue
                by_seed = defaultdict(list)
                for job in batch:
                    by_seed[job[7]].append(job)
                for group in by_seed.values():
                    if not any(job[4] in pending for job in group):
                        continue
                    try:
                        wavs, rate = generate(group)
                    except torch.OutOfMemoryError:
                        torch.cuda.empty_cache()
                        for job in group:
                            if job[4] in pending:
                                (samples,), rate = generate([job])
                                yield job, samples, rate
                    else:
                        for job, samples in zip(group, wavs, strict=True):
                            if job[4] in pending:
                                yield job, samples, rate

        for n, (job, samples, rate) in enumerate(render(), 1):
            _, _, direction, _, dest, stamp, sig, _, effect = job
            for attempt in range(3):
                if usable_audio(samples, rate):
                    start, end = (0, len(samples)) if dest in role_jobs else trim_edges(samples, rate, 0, len(samples))
                    seconds = encode_speech(samples[start:end], rate, effect, raw, encoded, dxrevive=dxrevive)
                    if seconds >= MIN_CLIP_SECONDS:
                        break
                if args.strict_shared_takes and dest in role_jobs:
                    raise ValueError(f"Invalid segment in shared take: {dest}")
                if attempt == 0 and not selected:
                    (samples,), rate = generate([job])
                elif attempt == 1 or (attempt == 0 and selected):
                    concise = direction + " Speak exactly once, with no trailing sounds." if direction else ""
                    (samples,), rate = generate([(*job[:2], concise, *job[3:])])
            else:
                raise ValueError(f"Qwen could not produce a usable take for {dest}")
            if args.takes_dir and dest not in role_jobs:
                save_take(args.takes_dir, [dest.relative_to(args.output).as_posix()], samples, rate, [(start, end)])
            dest.parent.mkdir(parents=True, exist_ok=True)
            stamp.unlink(missing_ok=True)
            encoded.replace(dest)
            stamp.write_text(sig)
            print(f"[{n}/{len(pending)}] {dest.relative_to(args.output)} ({seconds:.2f}s)", flush=True)


if __name__ == "__main__":
    with (LOCAL / "qwen.lock").open("a+b") as lock:
        try:
            msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
        except OSError:
            sys.exit("A Qwen build is already running")
        main()
