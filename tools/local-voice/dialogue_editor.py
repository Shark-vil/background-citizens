"""Local voice editor adapted from pony-companion's dialogue_editor.py."""
import argparse
from datetime import datetime, timezone
from hashlib import sha256
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import math
from pathlib import Path
import re
import socket
import subprocess
import sys
from tempfile import NamedTemporaryFile, TemporaryDirectory
from threading import Lock, Thread, Timer
from urllib.parse import parse_qs, urlsplit
import webbrowser

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import make_voices as voices
from voice_audio import MIN_CLIP_SECONDS, check_dxrevive, encode_speech, filter_radio_take, restore_wave
from voice_settings import (BANKS, DEFAULT_PROMPTS, DXREVIVE_DEFAULTS, DXREVIVE_PRESETS, ENGINES, FILTERS, LOCAL, ROOT,
                            SETTINGS, catalog as voice_catalog, defaults_for,
                            dxrevive_options, load_settings, resolve, tone_for, upgrade, voice_prompt)
import numpy as np
import soundfile as sf

WORK = voices.ROOT / "build" / "voice-editor"
ADDON = ROOT
DEST = BANKS
ENGINES_PYTHON = {
    "qwen": LOCAL / "qwen-venv/Scripts/python.exe",
    "xtts": Path("D:/mlp-g5-work/tools/tts_venv/Scripts/python.exe"),
}
LOCK = Lock()
STATUS = {"running": False, "message": "", "error": False, "warning": False,
          "done": 0, "total": 0, "preview": {}, "takes": [], "pending_cuts": []}
SUBTITLES_LUA = Path("lua/background_npcs_core/config/replics/language/subtitles.lua")


def atomic(path, content):
    path.parent.mkdir(parents=True, exist_ok=True)
    with NamedTemporaryFile(dir=path.parent, delete=False) as pending:
        temp = Path(pending.name)
        pending.write(content)
    try:
        temp.replace(path)
    finally:
        temp.unlink(missing_ok=True)


def stamp():
    return datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S%fZ")


def catalog():
    return voice_catalog(voices)


def validate(settings, rows):
    required = {"folders", "groups", "clips", "profiles", "bindings"}
    if not isinstance(settings, dict) or set(settings) - (required | {"prompts", "subtitles"} | DXREVIVE_DEFAULTS.keys()) or not required <= settings.keys():
        raise ValueError("Неверная структура настроек.")
    if any(not isinstance(value, dict) for key, value in settings.items() if key not in DXREVIVE_DEFAULTS):
        raise ValueError("Настройки должны быть объектами JSON.")
    dxrevive_options(settings)
    for path, value in settings.get("subtitles", {}).items():
        if path not in rows or rows[path]["female"] or not isinstance(value, str) or not value.strip() or len(value) > 4000:
            raise ValueError(f"Некорректный текст для игровой реплики {path}.")
    prompts = settings.get("prompts", DEFAULT_PROMPTS)
    if prompts.keys() != DEFAULT_PROMPTS.keys() or any(not isinstance(value, str) or len(value) > 4000 for value in prompts.values()):
        raise ValueError("Укажи общие промпты для мужского и женского голоса, до 4000 символов каждый.")

    def options(value, fields):
        if not isinstance(value, dict) or value.keys() - fields:
            raise ValueError("Неизвестный параметр синтеза.")
        for key, item in value.items():
            if key == "use_default_prompt":
                if type(item) is not bool:
                    raise ValueError("Неверное значение галочки общего промпта.")
            elif key == "seed":
                if type(item) is not int or not 0 <= item < 2**32:
                    raise ValueError("Seed должен быть целым числом от 0 до 4294967295.")
            elif not isinstance(item, str) or not item.strip() or len(item) > 4000:
                raise ValueError("Укажите непустое значение длиной до 4000 символов.")
            elif key == "engine" and item not in ENGINES:
                raise ValueError("Доступны Qwen и XTTS.")
            elif key == "speaker" and item not in {*voices.MALE, *voices.FEMALE, *voices.POLICE}:
                raise ValueError("Неизвестный голос XTTS.")
            elif key == "filter" and item not in FILTERS:
                raise ValueError("Неизвестный аудиофильтр.")
            elif key == "gender" and item not in ("male", "female"):
                raise ValueError("Неизвестный вариант голоса.")

    folders = {row["folder"] for row in rows.values()}
    for folder, value in settings["folders"].items():
        if folder not in folders:
            raise ValueError(f"Неизвестная папка {folder}")
        options(value, {"filter"})
    for path, value in settings["clips"].items():
        if path not in rows or rows[path]["builtin"]:
            raise ValueError(f"Недоступная реплика {path}")
        options(value, {"text", "filter", "delivery"})
        delivery = value.get("delivery")
        if delivery and delivery.splitlines() != [delivery]:
            raise ValueError(f"Укажи промпт Qwen для {path} в одну строку.")
    used = set()
    for name, group in settings["groups"].items():
        if not name.strip() or len(name) > 100 or not isinstance(group, dict) or set(group) != {"settings", "clips"}:
            raise ValueError("Некорректная группа.")
        members = group["clips"]
        if not isinstance(members, list) or not members:
            raise ValueError(f"Группа «{name}» пуста.")
        for path in members:
            if path not in rows or rows[path]["builtin"] or path in used:
                raise ValueError(f"Реплика недоступна или входит в несколько групп: {path}")
            used.add(path)
        options(group["settings"], {"filter"})
    defaults = defaults_for(rows)
    for key, profile in settings["profiles"].items():
        options(profile, {"name", "gender", "seed", "direction", "use_default_prompt", "engine", "speaker", "filter"})
        if key not in defaults and (not key.startswith("profile/") or not {"name", "gender"} <= profile.keys()):
            raise ValueError("У нового профиля должны быть имя и вариант голоса.")
        if key in defaults and profile.get("gender", defaults[key]["gender"]) != defaults[key]["gender"]:
            raise ValueError("Нельзя изменить вариант стандартного профиля.")
    casts = {row["cast"]: "female" if row["female"] else "male" for row in rows.values() if not row["builtin"]}
    for cast, key in settings["bindings"].items():
        profile = {**defaults.get(key, {}), **settings["profiles"].get(key, {})} if isinstance(key, str) else {}
        if cast not in casts or profile.get("gender") != casts[cast]:
            raise ValueError(f"Профиль не подходит персонажу {cast}.")


def saved_document(rows=None):
    content = SETTINGS.read_bytes()
    settings = json.loads(content.decode("utf-8-sig"))
    return upgrade(settings, catalog() if rows is None else rows), sha256(content).hexdigest()


def backups():
    return sorted((WORK / "settings").glob("*.json"), reverse=True)


def write_subtitles(settings):
    def lua_string(value):
        escaped = ''.join(f'\\{ord(char):03d}' if ord(char) < 32 or ord(char) == 127
                          else '\\' + char if char in ('\\', '"') else char for char in value)
        return '"' + escaped + '"'

    languages = {}
    for path, value in sorted(settings.get("subtitles", {}).items()):
        language, folder, name = path.split('/')
        lines = languages.setdefault(language, {}).setdefault(folder, [])
        lines.append(f'      [{Path(name).stem}] = {lua_string(value)},')
    target = ADDON / SUBTITLES_LUA
    if not languages and not target.exists():
        return
    output = ['-- Generated by the local voice editor.', 'return {']
    for language, folders in languages.items():
        output.append(f'  [{lua_string(language)}] = {{')
        for folder, lines in folders.items():
            output.extend([f'    [{lua_string(folder)}] = {{', *lines, '    },'])
        output.append('  },')
    content = ('\n'.join([*output, '}', ''])).encode('utf-8')
    if not target.is_file() or target.read_bytes() != content:
        atomic(target, content)


def save(settings, revision):
    with LOCK:
        _, current = saved_document()
        if current != revision:
            raise ValueError("Настройки на диске изменились. Обновите страницу.")
        validate(settings, catalog())
        content = (json.dumps(settings, ensure_ascii=False, indent=2) + "\n").encode()
        old = SETTINGS.read_bytes()
        write_subtitles(settings)
        if old != content:
            atomic(WORK / "settings" / f"{stamp()}.json", old)
            atomic(SETTINGS, content)
            for entry in backups()[20:]:
                entry.unlink()
        return sha256(content).hexdigest()


def plan(body, rows, settings):
    selected = body["clips"]
    if not isinstance(selected, list) or not selected or any(path not in rows for path in selected):
        raise ValueError("Выберите реплики из списка.")
    chosen = {path for path in selected if not rows[path]["builtin"]}
    if not chosen:
        raise ValueError("Для выбранных реплик используются звуки HL2.")
    defaults = defaults_for(rows)
    engine = {path: resolve(settings, row, defaults)["engine"] for path, row in rows.items()}
    keys = {(rows[path]["language"], rows[path]["cast"]) for path in chosen
            if rows[path]["role"] and engine[path] == "qwen"}
    chosen.update(path for path, row in rows.items()
                  if not row["builtin"] and (row["language"], row["cast"]) in keys)
    return {name: sorted(path for path in chosen if engine[path] == name) for name in ENGINES}


def log_message(message):
    with LOCK:
        STATUS["message"] = message


def progress(done):
    with LOCK:
        STATUS["done"] = max(STATUS["done"], min(done, STATUS["total"]))


def explain_split(reason):
    match = re.search(r"Expected (\d+) pauses, found (\d+)", reason)
    if match:
        expected, found = match.groups()
        return f"Не удалось выбрать границы реплик. Ожидалось пауз: {expected}, найдено: {found}."
    return {
        "shared take reached the token limit": "Общий дубль достиг предельной длины Qwen.",
        "implausible segment length": "После нарезки один из отрезков оказался слишком коротким или без звука.",
    }.get(reason, reason)


def run_worker(engine, selection, work, settings_file, output, *, force=False, completed=0):
    python = ENGINES_PYTHON[engine]
    if not python.is_file():
        raise ValueError(f"Окружение {engine.upper()} не найдено: {python}")
    selected = work / f"{engine}-selection.json"
    selected.write_text(json.dumps(selection), encoding="utf-8")
    command = [str(python), "-u", "-X", "utf8", str(LOCAL / f"{engine}_voices.py"),
               "--selection", str(selected), "--settings", str(settings_file), "--output", str(output)]
    if engine == "qwen":
        command.extend(("--shared-takes", "--strict-shared-takes", "--takes-dir", str(work / "takes")))
    else:
        command.extend(("--raw-cache", str(WORK / "xtts-raw")))
    if force:
        command.append("--force")
    log_message(f"{engine.upper()} · Подготовка {len(selection)} реплик")
    log = WORK / f"{engine}.log"
    with log.open("w", encoding="utf-8") as history, subprocess.Popen(
        command, cwd=voices.ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
        encoding="utf-8", errors="replace", creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
    ) as process:
        for line in process.stdout:
            history.write(line)
            history.flush()
            count = re.match(r"\[(\d+)/\d+\]", line)
            if count:
                log_message(f"{engine.upper()} · {line.strip()}")
                progress(completed + int(count[1]))
    if process.returncode:
        lines = log.read_text(encoding="utf-8").strip().splitlines()
        detail = explain_split(lines[-1].removeprefix("ValueError: ")) if lines else "Подробностей нет."
        raise ValueError(f"{engine.upper()} завершился с ошибкой.\n{detail}")


def publish(clips):
    history = WORK / "audio-backups" / stamp()
    changed = []
    try:
        for path, source in clips.items():
            target = DEST / "editor" / path
            data = source.read_bytes()
            if target.is_file() and target.read_bytes() == data:
                continue
            previous = target if target.is_file() else current_audio(path, "qwen")
            if previous:
                atomic(history / path, previous.read_bytes())
            existed = target.is_file()
            atomic(target, data)
            changed.append((path, existed))
    except OSError:
        for path, existed in reversed(changed):
            target = DEST / "editor" / path
            if existed:
                atomic(target, (history / path).read_bytes())
            else:
                target.unlink(missing_ok=True)
        raise


def current_audio(path, engine):
    for candidate in (DEST / "editor" / path, DEST / engine / path, LOCAL / engine / path,
                      voices.OUT / path):
        if candidate.is_file() and candidate.stat().st_size:
            return candidate


def take_path(anchor, extension=".wav"):
    return WORK / "takes" / Path(anchor).with_suffix(extension)


def remember_take(take):
    atomic(take_path(take["anchor"], ".json"), json.dumps(take, ensure_ascii=False).encode())


def saved_takes():
    rows = catalog()
    settings, _ = saved_document(rows)
    defaults = defaults_for(rows)
    takes = []
    for wav in sorted((WORK / "takes").rglob("*.wav")):
        anchor = wav.relative_to(WORK / "takes").with_suffix(".ogg").as_posix()
        row = rows.get(anchor)
        if not row or row["builtin"]:
            continue
        paths = [anchor]
        if row["role"]:
            paths = [item["path"] for item in sorted(
                (item for item in rows.values() if not item["builtin"]
                 and item["folder"] == row["folder"] and item["cast"] == row["cast"]),
                key=lambda item: item["number"])]
            if paths[0] != anchor:
                continue
        try:
            take = load_settings(wav.with_suffix(".json"))
        except (OSError, ValueError):
            take = {}
        if (not isinstance(take, dict) or take.get("anchor") != anchor or take.get("clips") != paths
                or not {"id", "cues", "split_error", "filters"} <= take.keys()):
            if not row["role"]:
                continue
            take = {"anchor": anchor, "id": stamp(), "clips": paths, "cues": [],
                    "split_error": "Проверь границы фрагментов в сохранённом дубле.",
                    "filters": {path: resolve(settings, rows[path], defaults)["filter"] for path in paths}}
        takes.append(take)
    return takes


def find_take(take_id):
    take = next((item for item in STATUS["takes"] if item["id"] == take_id), None)
    if take is None:
        raise ValueError("Этот дубль заменён. Открой актуальное предпрослушивание.")
    return take


def audio_key(*inputs):
    content = json.dumps(inputs, ensure_ascii=False, sort_keys=True).encode("utf-8")
    return sha256(content).hexdigest()


def cached_clip(engine, key):
    return WORK / "clip-cache" / engine / f"{key}.ogg"


def qwen_source(take):
    key = take.get("raw_key")
    return WORK / "qwen-raw" / f"{key}.wav" if key else take_path(take["anchor"])


def cache_take(take, wav=None):
    if take.get("raw_key"):
        source = qwen_source(take)
        if wav is not None:
            atomic(source, wav.read_bytes())
        atomic(source.with_suffix(".json"), json.dumps(take, ensure_ascii=False).encode())
    if wav is not None or not take_path(take["anchor"]).is_file():
        atomic(take_path(take["anchor"]), qwen_source(take).read_bytes())
    remember_take(take)


def qwen_jobs(settings, paths, rows, resolved):
    roles = {}
    for path in paths:
        row = rows[path]
        key = (row["folder"], row["cast"]) if row["role"] else path
        roles.setdefault(key, []).append(path)
    jobs = {}
    for members in roles.values():
        members.sort(key=lambda path: rows[path]["number"])
        phrases = []
        for path in members:
            row, opts = rows[path], resolved[path]
            language = row["language"].title()
            gender = "female" if row["female"] else "male"
            phrases.append((path, opts["text"], opts["seed"],
                            voice_prompt(settings, opts, language, gender, tone_for(row))))
        directed = len(members) > 1 and any(resolved[path].get("delivery") for path in members)
        version = "qwen-directed-take-v2" if directed else "qwen-take-v1"
        jobs[members[0]] = (audio_key(version, phrases), members)
    return jobs


def cached_take(anchor, key, paths):
    source = WORK / "qwen-raw" / f"{key}.wav"
    try:
        take = load_settings(source.with_suffix(".json"))
    except (OSError, ValueError):
        return None
    if (not isinstance(take, dict) or take.get("anchor") != anchor or take.get("raw_key") != key
            or take.get("clips") != paths or not source.is_file()):
        return None
    active = next((item for item in STATUS["takes"] if item["anchor"] == anchor), None)
    if not active or active.get("raw_key") != key or not take_path(anchor).is_file():
        atomic(take_path(anchor), source.read_bytes())
        remember_take(take)
    return take


def encode_take(take, ranges, filters, dxrevive, work, generated=None, *, final, completed=0):
    retained = take.get("retained")
    edit_key = [retained] if retained is not None else []
    radio_paths = {path for path in take["clips"] if final and filters[path] == "metrocop"}
    keys = [audio_key("qwen-radio-before-cut-v2" if path in radio_paths else "qwen-ogg-v5",
                      take["id"], path, span, filters[path], dxrevive, *edit_key)
            for path, span in zip(take["clips"], ranges, strict=True)]
    clips = {path: cached_clip("qwen", key) for path, key in zip(take["clips"], keys, strict=True)}
    if all(path.is_file() for path in clips.values()):
        progress(completed + len(clips))
        return clips
    source = qwen_source(take)
    if not source.is_file():
        source = take_path(take["anchor"])
    samples, rate = sf.read(source, dtype="float32")
    if dxrevive:
        check_dxrevive()
    radio = filter_radio_take(samples, rate, work, dxrevive) if any(
        not clips[path].is_file() for path in radio_paths) else None
    if retained is not None:
        spans = sample_ranges(retained, len(samples), rate, 1)
        samples = np.concatenate([samples[start:end] for start, end in spans])
        if radio is not None:
            radio = np.concatenate([radio[start:end] for start, end in spans])
    bounds = cut_ranges(ranges, len(take["clips"]), len(samples), rate)
    for index, (path, (start, end)) in enumerate(zip(take["clips"], bounds, strict=True), 1):
        progress(completed + index - 1)
        if clips[path].is_file():
            continue
        radio_filtered = path in radio_paths
        output = generated / path if generated and retained is None and not radio_filtered else None
        if not output or not output.is_file() or not output.stat().st_size:
            piece = samples[start:end]
            if not np.isfinite(piece).all() or np.std(piece) < 0.001:
                raise ValueError(f"В выбранном фрагменте нет звука: {path}")
            log_message(f"Обработка звука · {path}")
            output = work / "clip.ogg"
            seconds = encode_speech(radio[start:end] if radio_filtered else piece, rate, filters[path],
                                    work / "raw.wav", output, dxrevive=dxrevive, radio_filtered=radio_filtered)
            if seconds < MIN_CLIP_SECONDS:
                raise ValueError(f"Недопустимая длительность фрагмента: {seconds:.2f} с.")
        atomic(clips[path], output.read_bytes())
    progress(completed + len(clips))
    return clips


def render(settings, batches, rows, preview, force=False):
    try:
        defaults = defaults_for(rows)
        changed = {path for paths in batches.values() for path in paths}
        resolved = {path: resolve(settings, rows[path], defaults) for path in changed}
        dxrevive = dxrevive_options(settings)
        jobs = qwen_jobs(settings, batches["qwen"], rows, resolved)
        takes = {anchor: None if force else cached_take(anchor, key, paths)
                 for anchor, (key, paths) in jobs.items()}
        fresh = [path for anchor, (_, paths) in jobs.items() if not takes[anchor] for path in paths]
        xtts_clips = {
            path: cached_clip("xtts", audio_key("xtts-ogg-v1", rows[path]["language"],
                opts["text"], opts["speaker"], opts["filter"], voices.RADIO, voices.v.REVIVE_SIG))
            for path in batches["xtts"] for opts in (resolved[path],)
        }
        with TemporaryDirectory(dir=WORK) as folder:
            work = Path(folder)
            settings_file = work / SETTINGS.name
            settings_file.write_text(json.dumps(settings, ensure_ascii=False), encoding="utf-8")
            problems = []
            generated_xtts = set()
            if fresh:
                try:
                    run_worker("qwen", fresh, work, settings_file, work / "qwen")
                except ValueError as error:
                    problems.append(str(error))
            generated_anchors = set()
            for entry in sorted((work / "takes").rglob("*.json")):
                info = load_settings(entry)
                anchor = info["anchor"]
                info.update(id=stamp(), raw_key=jobs[anchor][0],
                            split_error=explain_split(info["split_error"]),
                            filters={path: resolved[path]["filter"] for path in info["clips"]})
                cache_take(info, entry.with_suffix(".wav"))
                takes[anchor] = info
                generated_anchors.add(anchor)
            clips = {}
            for anchor, take in takes.items():
                if not take or take["split_error"]:
                    continue
                filters = {path: resolved[path]["filter"] for path in take["clips"]}
                fx = dxrevive
                if take.get("dxrevive_at_cut") == list(dxrevive or ()):
                    fx = tuple(take.get("manual_dxrevive", ())) or None
                try:
                    generated = work / "qwen" if anchor in generated_anchors else None
                    clips.update(encode_take(take, take["ranges"], filters, fx, work, generated,
                                             final=not preview, completed=len(clips)))
                except (ValueError, RuntimeError, subprocess.SubprocessError) as error:
                    problems.append(str(error))
            missing_xtts = [path for path, target in xtts_clips.items() if force or not target.is_file()]
            if missing_xtts:
                try:
                    run_worker("xtts", missing_xtts, work, settings_file, work / "xtts", force=force, completed=len(clips))
                    for path in missing_xtts:
                        atomic(xtts_clips[path], (work / "xtts" / path).read_bytes())
                        generated_xtts.add(path)
                except (OSError, ValueError) as error:
                    problems.append(str(error))
            clips.update({path: source for path, source in xtts_clips.items()
                          if source.is_file() and (not force or path in generated_xtts)})
            progress(len(clips))
            pending = [take for take in takes.values() if take and take["split_error"]]
            previewed = {}
            if preview or pending or problems or len(clips) != len(changed):
                for path, source in clips.items():
                    engine = resolved[path]["engine"]
                    atomic(WORK / "preview" / engine / path, source.read_bytes())
                    previewed[path] = engine
            else:
                publish(clips)
        with LOCK:
            message = f"Готово · {len(clips)} реплик" if preview else f"Сохранено в банк · {len(clips)} реплик"
            if pending:
                message = f"Дублей для ручной нарезки: {len(pending)}"
            if problems:
                message = "\n".join(problems + ([message] if pending else []))
            elif not pending and len(clips) != len(changed):
                problems.append("Не все реплики готовы.")
                message = problems[0]
            ready = {path: engine for path, engine in STATUS["preview"].items() if path not in changed}
            ready.update(previewed)
            old_takes = [take for take in STATUS["takes"] if not takes.get(take["anchor"])]
            STATUS.update(message=message, error=bool(problems), warning=bool(pending), done=len(clips), preview=ready,
                          pending_cuts=[take["id"] for take in pending],
                          takes=[*old_takes, *(take for take in takes.values() if take)])
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        with LOCK:
            STATUS.update(message=str(error), error=True)
    finally:
        with LOCK:
            STATUS["running"] = False


def cut_ranges(ranges, count, frames, rate):
    if not isinstance(ranges, list) or len(ranges) != count:
        raise ValueError(f"В дубле должно быть фрагментов: {count}.")
    return sample_ranges(ranges, frames, rate, math.ceil(MIN_CLIP_SECONDS * rate))


def sample_ranges(ranges, frames, rate, minimum):
    if not isinstance(ranges, list) or not ranges:
        raise ValueError("Укажи хотя бы один оставшийся участок дорожки.")
    previous_end = 0
    bounds = []
    for number, item in enumerate(ranges, 1):
        if (not isinstance(item, list) or len(item) != 2 or
                any(type(point) not in (int, float)
                    or not 0 <= point <= (frames + 1) / rate for point in item)):
            raise ValueError(f"Границы фрагмента {number} выходят за дорожку.")
        start, end = [min(round(point * rate), frames) for point in item]
        if start < previous_end or end - start < minimum:
            raise ValueError(f"Фрагмент {number} перекрывает предыдущий или короче {minimum / rate:.3g} с.")
        bounds.append((start, end))
        previous_end = end
    return bounds


def apply_cuts(take, ranges, install, dxrevive, settings, retained=None):
    try:
        rows = catalog()
        wav = take_path(take["anchor"])
        info = sf.info(wav)
        frames, rate = info.frames, info.samplerate
        if retained is not None:
            spans = sample_ranges(retained, frames, rate, 1)
            frames = sum(end - start for start, end in spans)
            retained = [[start / rate, end / rate] for start, end in spans]
        bounds = cut_ranges(ranges, len(take["clips"]), frames, rate)
        ranges = [[start / rate, end / rate] for start, end in bounds]
        defaults = defaults_for(rows)
        resolved = {path: resolve(settings, rows[path], defaults) for path in take["clips"]}
        filters = {path: opts["filter"] for path, opts in resolved.items()}
        with TemporaryDirectory(dir=WORK) as folder:
            clips = encode_take({**take, "retained": retained}, ranges, filters, dxrevive, Path(folder), final=install)
            if install:
                publish(clips)
            else:
                for path, source in clips.items():
                    atomic(WORK / "preview" / "qwen" / path, source.read_bytes())
        with LOCK:
            take.update(ranges=ranges, retained=retained, split_error="", filters=filters,
                        dxrevive_at_cut=list(dxrevive_options(settings) or ()), manual_dxrevive=list(dxrevive or ()))
            take["cues"] = [{"clip": path, "start": start}
                            for path, (start, _) in zip(take["clips"], ranges, strict=True)]
            cache_take(take)
            ready = dict(STATUS["preview"])
            if install:
                for path in clips:
                    ready.pop(path, None)
            else:
                ready.update(dict.fromkeys(clips, "qwen"))
            STATUS.update(message=(f"Сохранено в банк фрагментов: {len(clips)}" if install else
                                   f"Фрагментов для прослушивания: {len(clips)}"), preview=ready,
                          pending_cuts=[item for item in STATUS["pending_cuts"] if item != take["id"]])
    except (OSError, ValueError, KeyError, RuntimeError, subprocess.SubprocessError) as error:
        with LOCK:
            STATUS.update(message=str(error), error=True)
    finally:
        with LOCK:
            STATUS["running"] = False


class Handler(BaseHTTPRequestHandler):
    def respond(self, value, status=200, mime="application/json; charset=utf-8"):
        data = value if isinstance(value, bytes) else json.dumps(value, ensure_ascii=False).encode()
        self.send_response(status)
        self.send_header("Content-Type", mime)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.end_headers()
        self.wfile.write(data)

    def local(self):
        port = self.server.server_port
        return self.headers.get("Host") in (f"127.0.0.1:{port}", f"localhost:{port}")

    def do_GET(self):
        if not self.local():
            return self.respond({"error": "Локальный редактор."}, 403)
        url = urlsplit(self.path)
        if url.path == "/":
            return self.respond((LOCAL / "dialogue_editor.html").read_bytes(), mime="text/html; charset=utf-8")
        if url.path == "/manual-cuts.js":
            return self.respond((LOCAL / "manual-cuts.js").read_bytes(), mime="text/javascript; charset=utf-8")
        if url.path == "/api/status":
            with LOCK:
                return self.respond(dict(STATUS))
        if url.path == "/api/document":
            rows = catalog()
            settings, revision = saved_document(rows)
            return self.respond({"settings": settings, "revision": revision, "rows": list(rows.values()),
                                 "supportsSubtitles": True,
                                 "backups": [entry.stem for entry in backups()], "defaults": DEFAULT_PROMPTS,
                                 "profileDefaults": defaults_for(rows), "filters": FILTERS,
                                 "dxReviveDefaults": DXREVIVE_DEFAULTS, "dxRevivePresets": DXREVIVE_PRESETS,
                                 "speakers": [*voices.MALE, *voices.FEMALE, *voices.POLICE]})
        if url.path == "/api/scene-audio":
            folder = parse_qs(url.query).get("folder", [""])[0]
            paths = [path for path, row in catalog().items() if row["folder"] == folder and not row["builtin"]]
            return self.respond({engine: [path for path in paths if current_audio(path, engine)] for engine in ENGINES})
        if url.path == "/api/audio":
            query = parse_qs(url.query)
            path = query.get("clip", [""])[0]
            engine = query.get("engine", ["qwen"])[0]
            if path in catalog() and "take" in query:
                with LOCK:
                    available = any(item["anchor"] == path for item in STATUS["takes"])
                wav = take_path(path)
                if available and wav.is_file():
                    return self.respond(wav.read_bytes(), mime="audio/wav")
            elif path in catalog() and engine in ENGINES:
                if "preview" in query:
                    with LOCK:
                        audio = WORK / "preview" / engine / path if STATUS["preview"].get(path) == engine else None
                else:
                    audio = current_audio(path, engine)
                if audio and audio.is_file():
                    return self.respond(audio.read_bytes(), mime="audio/ogg")
        return self.respond({"error": "Файл не найден."}, 404)

    def do_POST(self):
        if not self.local() or self.headers.get("Origin") != f'http://{self.headers.get("Host")}':
            return self.respond({"error": "Запрос должен идти из окна локального редактора."}, 403)
        try:
            size = int(self.headers.get("Content-Length", 0))
            if not 0 < size <= 2_000_000:
                raise ValueError("Недопустимый размер запроса.")
            body = json.loads(self.rfile.read(size))
            if self.path == "/api/save":
                return self.respond({"revision": save(body["settings"], body["revision"])})
            if self.path == "/api/restore":
                entry = next((p for p in backups() if p.stem == body["backup"]), None)
                if entry is None:
                    raise ValueError("Копия настроек не найдена.")
                settings = upgrade(load_settings(entry), catalog())
                return self.respond({"settings": settings, "revision": save(settings, body["revision"])})
            if self.path == "/api/dxrevive-preview":
                dxrevive = dxrevive_options(body)
                with LOCK:
                    if STATUS["running"]:
                        raise ValueError("Сборка уже выполняется.")
                    take = find_take(body["take"])
                    source = take_path(take["anchor"])
                    key = audio_key("dxrevive-preview-v2", take["id"], dxrevive)
                    cached = WORK / "dxrevive-preview" / f"{key}.wav"
                    from_cache = dxrevive and cached.is_file()
                    raw = (cached if from_cache else source).read_bytes()
                if not dxrevive or from_cache:
                    return self.respond(raw, mime="audio/wav")
                check_dxrevive()
                with TemporaryDirectory(dir=WORK) as folder:
                    source, dest = Path(folder) / "raw.wav", Path(folder) / "restored.wav"
                    source.write_bytes(raw)
                    restore_wave(source, dest, dxrevive)
                    audio = dest.read_bytes()
                    atomic(cached, audio)
                    return self.respond(audio, mime="audio/wav")
            if self.path == "/api/cuts":
                dxrevive = dxrevive_options(body)
                rows = catalog()
                settings = body.get("settings")
                if settings is None:
                    settings, _ = saved_document(rows)
                validate(settings, rows)
                with LOCK:
                    if STATUS["running"]:
                        raise ValueError("Сборка уже выполняется.")
                    take = find_take(body["take"])
                    ranges = body["ranges"]
                    retained = body.get("retained", take.get("retained"))
                    STATUS.update(running=True, message="Подготовка нарезки…", error=False, warning=False,
                                  done=0, total=len(take["clips"]))
                    Thread(target=apply_cuts, args=(take, ranges, body.get("install", True) is True, dxrevive, settings, retained),
                           daemon=True).start()
                return self.respond({"running": True}, 202)
            if self.path in ("/api/preview", "/api/build"):
                preview = self.path == "/api/preview"
                rows = catalog()
                with LOCK:
                    if STATUS["running"]:
                        raise ValueError("Сборка уже выполняется.")
                    saved, revision = saved_document(rows)
                    if not preview and revision != body["revision"]:
                        raise ValueError("Настройки изменились. Обновите страницу.")
                    settings = body["settings"] if preview else saved
                    validate(settings, rows)
                    batches = plan(body, rows, settings)
                    force = body.get("force", False)
                    if not isinstance(force, bool):
                        raise ValueError("Некорректный режим перегенерации.")
                    STATUS.update(running=True, message="Подготовка сборки…", error=False, warning=False,
                                  done=0, total=sum(map(len, batches.values())), pending_cuts=[])
                    Thread(target=render, args=(settings, batches, rows, preview, force), daemon=True).start()
                return self.respond({"running": True}, 202)
            return self.respond({"error": "Неизвестная операция."}, 404)
        except (ValueError, KeyError, TypeError, OSError, RuntimeError, subprocess.SubprocessError) as error:
            return self.respond({"error": str(error)}, 400)


class EditorServer(ThreadingHTTPServer):
    allow_reuse_address = False
    allow_reuse_port = False

    def server_bind(self):
        if hasattr(socket, "SO_EXCLUSIVEADDRUSE"):
            self.socket.setsockopt(socket.SOL_SOCKET, socket.SO_EXCLUSIVEADDRUSE, 1)
        super().server_bind()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=8766)
    parser.add_argument("--open", action="store_true")
    args = parser.parse_args()
    WORK.mkdir(parents=True, exist_ok=True)
    STATUS["takes"] = saved_takes()
    try:
        server = EditorServer(("127.0.0.1", args.port), Handler)
    except OSError as error:
        parser.exit(1, f"Не удалось открыть редактор на 127.0.0.1:{args.port}: {error}\n")
    with server:
        url = f"http://127.0.0.1:{server.server_port}/"
        print(url, flush=True)
        if args.open:
            Timer(0.25, webbrowser.open, args=(url,)).start()
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass
