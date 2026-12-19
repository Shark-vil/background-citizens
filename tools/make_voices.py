"""Voices the NPC phrases of config/replics/language/sh_<lang>.lua with XTTS-v2 (the mlp-g5 pipeline's worker).

Writes sound/background_npcs/vo/<lang>/<line id>/<index>[_f].ogg, which actor/cl_actor_voice.lua plays:
  police lines (defense_police, police_*, police roles of conversations): a male voice through a radio filter
  with a squelch at both ends
  citizen lines (everything else): a male take and a female one (_f)
Speakers rotate by the phrase's index, so the crowd sounds like many people; in a conversation
(config/states/sh_conversations.lua) each participant keeps one voice.
Only changed lines are voiced again (tools/voices_state.json); clips of removed lines are deleted.

Run:  D:/mlp-g5-work/tools/tts_venv/Scripts/python tools/make_voices.py [--force] [--only <line id>]
Needs ffmpeg on PATH, the XTTS setup of D:/mlp-g5-work/pipeline/scripts/voice_tts.py (and its dxRevive for citizens).
"""
from pathlib import Path
from hashlib import sha256
import argparse, json, subprocess, sys, tempfile, wave
from lupa import LuaRuntime

sys.path.insert(0, 'D:/mlp-g5-work/pipeline/scripts')
import voice_tts as v  # synth_xtts (the worker), revive (dxRevive)

ROOT = Path(__file__).resolve().parent.parent
LANGS = {'english': 'en', 'russian': 'ru'}
SRC = ROOT / 'lua/background_npcs_core/config/replics/language'
OUT = ROOT / 'sound/background_npcs/vo'
STATE = Path(__file__).resolve().parent / 'voices_state.json'
CONVERSATIONS = ROOT / 'lua/background_npcs_core/config/states/sh_conversations.lua'

POLICE = ['Damien Black', 'Torcull Diarmuid']
MALE = ['Ilkin Urbano', 'Viktor Menelaos', 'Luis Moray']
FEMALE = ['Sofia Hellen', 'Ana Florence', 'Tammy Grit']

# a radio mask (our own take on a metrocop): narrow band, crushed, compressed, a little metallic ring
RADIO = ('asetrate=24000*0.92,atempo=1/0.92,aresample=24000,'
         'highpass=f=380,lowpass=f=3300,acompressor=threshold=-26dB:ratio=8:attack=3:release=50,'
         'acrusher=bits=9:mode=log:aa=1:mix=0.35,equalizer=f=1900:t=q:w=1.3:g=6,aecho=0.7:0.5:9:0.3,volume=1.6')
TRIM = ('silenceremove=start_periods=1:start_threshold=-50dB,areverse,'
        'silenceremove=start_periods=1:start_threshold=-50dB,areverse')
MONO = 'aresample=44100,aformat=sample_fmts=fltp:channel_layouts=mono'
OGG = ['-ac', '1', '-ar', '44100', '-c:a', 'libvorbis', '-q:a', '3']
RADIO_LEVEL = 'loudnorm=I=-16:TP=-1.5:LRA=11'


def is_police(line_id):
    return line_id == 'defense_police' or line_id.startswith('police_')


def load(lang):
    lua = LuaRuntime()
    lua.execute('bgNPC = { cfg = { replics = {} } }')
    lua.execute((SRC / f'sh_{lang}.lua').read_text(encoding='utf-8-sig'))
    tables = lua.eval('bgNPC.cfg.replics')
    return {k: [t[i] for i in range(1, len(t) + 1)] for k, t in tables.items()}


def conversation_data():
    """Read the scene order and role, mood, and ending metadata."""
    lua = LuaRuntime()
    lua.execute('bgNPC = { cfg = {} }')
    lua.execute(CONVERSATIONS.read_text(encoding='utf-8-sig'))
    out = {}
    for script in lua.eval('bgNPC.cfg.conversations').values():
        roles = [list(r.values()) if not isinstance(r, str) else [r] for r in script.roles.values()]
        lines = [script.lines[i] for i in range(1, len(script.lines) + 1)]
        out['conv_' + script.id] = {
            'order': [line[1] for line in lines],
            'moods': [line[2] or 'talk' for line in lines],
            'roles': roles,
            'chance': script.chance if script.chance is not None else 10,
            'final': script.final,
        }
    return out


def conversations():
    return {key: (scene['order'], ['police' in role for role in scene['roles']])
            for key, scene in conversation_data().items()}


def takes(line_id, i, conv):
    """[(file suffix, speaker, police)]: a conversation keeps one voice per participant (role), other lines
    rotate the speakers by index"""
    if line_id in conv:
        roles, police = conv[line_id]
        role = roles[i - 1]
        if police[role - 1]:
            return [('', POLICE[(role - 1) % len(POLICE)], True)]
        return [('', MALE[(role - 1) % len(MALE)], False), ('_f', FEMALE[(role - 1) % len(FEMALE)], False)]
    if is_police(line_id):
        return [('', POLICE[i % len(POLICE)], True)]
    return [('', MALE[i % len(MALE)], False), ('_f', FEMALE[i % len(FEMALE)], False)]


def jobs():
    """{relative clip path: (text, xtts lang, speaker, police)}"""
    out, conv, counts = {}, conversations(), {}
    for lang, code in LANGS.items():
        for line_id, lines in load(lang).items():
            counts.setdefault(line_id, set()).add(len(lines))
            for i, text in enumerate(lines, 1):
                for suffix, speaker, police in takes(line_id, i, conv):
                    out[f'{lang}/{line_id}/{i}{suffix}.ogg'] = (text, code, speaker, police)
    # a clip is played by index: the voice-only and conversation lines must match across languages
    odd = [k for k, n in counts.items() if len(n) > 1 and (k in conv or k.startswith(('police_', 'gangster_', 'stare_', 'brawl_')))]
    assert not odd, f'phrase counts differ between languages: {odd}'
    return out


def finish(raw, police, dest, *, trim=True, radio_filtered=False):
    dest.parent.mkdir(parents=True, exist_ok=True)
    if police:
        # click-in, the voice, a burst of static: three branches joined
        trim_filter = f'{TRIM},' if trim else ''
        speech_filter = '' if radio_filtered else f'{RADIO},'
        level = '' if radio_filtered else f',{RADIO_LEVEL}'
        # A prefiltered take was normalized before the radio effects were added.
        sfx_gain = ',volume=18dB' if radio_filtered else ''
        static_limit = ',alimiter=limit=0.7:level=false:latency=true' if radio_filtered else ''
        graph = (f'[0]{trim_filter}{speech_filter}{MONO}[v];'
                 f'[1]volume=0.2,afade=t=out:st=0.025:d=0.02{sfx_gain},{MONO}[a];'
                 f'[2]highpass=f=900,lowpass=f=4200,afade=t=in:d=0.01,afade=t=out:st=0.05:d=0.17'
                 f'{sfx_gain}{static_limit},{MONO}[b];'
                 f'[a][v][b]concat=n=3:v=0:a=1{level}[o]')
        subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', str(raw),
                        '-f', 'lavfi', '-i', 'sine=f=1250:d=0.05:sample_rate=44100',
                        '-f', 'lavfi', '-i', 'anoisesrc=d=0.22:c=pink:a=0.4:r=44100',
                        '-filter_complex', graph, '-map', '[o]', *OGG, str(dest)], check=True)
        return
    mid, rv = raw.with_suffix('.mid.wav'), raw.with_suffix('.rv.wav')
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', str(raw), '-af', TRIM, '-ac', '1', '-ar', '48000',
                    '-c:a', 'pcm_f32le', str(mid)], check=True)
    v.revive(mid, rv)
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', str(rv), '-af', 'loudnorm=I=-18:TP=-2:LRA=11',
                    *OGG, str(dest)], check=True)
    mid.unlink()
    rv.unlink()


def main(argv=None, *, wanted=None, output=OUT, state_path=STATE, raw_cache=None):
    ap = argparse.ArgumentParser()
    ap.add_argument('--force', action='store_true')
    ap.add_argument('--only', help='voice only this line id')
    ap.add_argument('--selection', type=Path, help='JSON list of relative OGG paths')
    args = ap.parse_args(argv)

    state = json.loads(state_path.read_text(encoding='utf-8-sig')) if state_path.exists() else {}
    wanted = jobs() if wanted is None else wanted
    selected = set(json.loads(args.selection.read_text(encoding='utf-8-sig'))) if args.selection else wanted.keys()
    if selected - wanted.keys():
        ap.error(f'Unknown clip: {min(selected - wanted.keys())}')
    sig = {path: f'{text}|{speaker}|{RADIO if police else "revive"}' for path, (text, _, speaker, police) in wanted.items()}

    todo = [p for p in wanted if p in selected and (args.force or state.get(p) != sig[p] or not (output / p).exists())
            and (not args.only or p.split('/')[1] == args.only)]
    print(f'{len(wanted)} clips, {len(todo)} to voice', flush=True)

    raw_files = {}
    if raw_cache is not None:
        raw_cache.mkdir(parents=True, exist_ok=True)
        for path in todo:
            key = sha256(repr(('xtts-raw-v1', *wanted[path][:3])).encode()).hexdigest()
            raw_files[path] = raw_cache / f'{key}.wav'

    with tempfile.TemporaryDirectory(dir=raw_cache) as tmp:
        tmp = Path(tmp)
        if raw_cache is None:
            missing = todo
        else:
            missing = list({raw_files[path]: path for path in todo
                            if args.force or not raw_files[path].is_file()}.values())
        batch = [(tmp / f'{n}.wav', wanted[p][0], wanted[p][1], (wanted[p][2],), output / p)
                 for n, p in enumerate(missing)]
        if batch:
            if raw_cache is not None:
                print(f'XTTS synthesis: {len(batch)}, cached WAV: {len(todo) - len(batch)}', flush=True)
            v.synth_xtts(batch, tmp)
        for p, (raw, *_) in zip(missing, batch, strict=True):
            if raw_cache is None:
                raw_files[p] = raw
            else:
                raw.replace(raw_files[p])
        for p in todo:
            finish(raw_files[p], wanted[p][3], output / p)
            state[p] = sig[p]

    for p in list(state):
        if p not in wanted:
            (output / p).unlink(missing_ok=True)
            del state[p]
    state_path.parent.mkdir(parents=True, exist_ok=True)
    state_path.write_text(json.dumps(state, ensure_ascii=False, indent=1, sort_keys=True), encoding='utf8')

    size = sum(f.stat().st_size for f in output.rglob('*.ogg'))
    print(f'done: {len(todo)} voiced, {len(wanted)} clips, {size / 1048576:.1f} MB', flush=True)


if __name__ == '__main__':
    main()
