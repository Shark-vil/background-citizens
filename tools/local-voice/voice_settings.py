"""Editable synthesis settings keyed by the existing sound paths."""
from pathlib import Path
import json

LOCAL = Path(__file__).resolve().parent
ROOT = LOCAL.parents[1]
BANKS = ROOT / "sound" / "bgn_local_voice"
RUNTIME_HOOK = Path("lua/autorun/client/cl_background_citizens_voice_bank.lua")
SETTINGS = LOCAL / "voice_settings.json"
ENGINES = ("qwen", "xtts")
FILTERS = {"none": "Без фильтра", "metrocop": "Метрокоп"}
DXREVIVE_PRESETS = ("Studio 3", "Studio 2", "Studio", "Retain", "Natural 2", "Natural", "EQ Restore")
DXREVIVE_DEFAULTS = {"use_dxrevive": False, "dxrevive_preset": "Studio", "dxrevive_mix": 50}
DEFAULT_PROMPTS = {
    gender: f"Native {{language}} adult {gender} voice, mature and grounded, with {{tone}}. Read the whole line without adding words."
    for gender in ("male", "female")
}


def load_settings(path=SETTINGS):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def dxrevive_options(settings):
    enabled, preset, mix = (settings.get(key, default) for key, default in DXREVIVE_DEFAULTS.items())
    if type(enabled) is not bool or preset not in DXREVIVE_PRESETS or type(mix) is not int or not 0 <= mix <= 100:
        raise ValueError("Укажи пресет dxRevive и целое значение силы от 0 до 100.")
    return (preset, mix) if enabled and mix else None


def is_builtin(path):
    _, folder, filename = path.split("/")
    return folder == "fear" and filename in ("7.ogg", "7_f.ogg", "8.ogg", "8_f.ogg")


def catalog(voices):
    rows = {}
    scenes = voices.conversation_data()
    for path, (text, _, speaker, police) in voices.jobs().items():
        language, folder, name = path.split("/")
        number = int(name.split(".")[0].split("_")[0])
        female = name.endswith("_f.ogg")
        gender = "female" if female else "male"
        scene = scenes.get(folder)
        role = scene["order"][number - 1] if scene else None
        actor_types = scene["roles"][role - 1] if role else []
        cast = f"{folder}/{role or 0}/{gender}"
        profile = f"role/{cast}"
        if not role:
            speaker = (voices.POLICE if police else voices.FEMALE if female else voices.MALE)[0]
        rows[path] = {
            "path": path, "language": language, "folder": f"{language}/{folder}",
            "number": number, "female": female, "text": text, "role": role,
            "actor_types": actor_types, "police": police, "builtin": is_builtin(path),
            "cast": cast, "profile": profile,
            "speaker": speaker, "seed": (84 if police else 42) + (role - 1 if role else 0),
            "mood": scene["moods"][number - 1] if scene else None,
            "scene_weight": scene["chance"] if scene else None,
            "scene_final": scene["final"] if scene else None,
        }
    return rows


def defaults_for(rows):
    profiles = {}
    for row in rows.values():
        key = row["profile"]
        gender = "female" if row["female"] else "male"
        if row["role"]:
            name = f'{row["folder"].split("/")[1]} · Роль {row["role"]}'
        else:
            name = "Полицейский" if row["police"] else "Жительница" if row["female"] else "Житель"
            template = f"{'police' if row['police'] else 'citizen'}-{gender}"
            profiles[template] = {"name": name, "gender": gender, "seed": row["seed"], "speaker": row["speaker"]}
            name = f'{row["folder"].split("/")[1]} · {name}'
        profiles[key] = {"name": name, "gender": gender, "seed": row["seed"], "speaker": row["speaker"]}
    return profiles


def layers(settings, path):
    folder = settings["folders"].get(path.rsplit("/", 1)[0], {})
    group = next((group["settings"] for group in settings["groups"].values() if path in group["clips"]), {})
    return folder, group, settings["clips"].get(path, {})


def tone_for(row):
    return "a clear, urgent radio dispatch" if row["police"] else "natural conversational speech"


def upgrade(settings, rows):
    if "profiles" in settings:
        return settings
    # Keep one existing voice per cast. Earlier explicitly edited lines win ties.
    profiles, by_cast = {}, {}
    voice_fields = ("seed", "speaker", "engine")
    for row in sorted(rows.values(), key=lambda row: (row["number"], row["language"] != "russian")):
        if not row["builtin"]:
            by_cast.setdefault(row["cast"], []).append(row)
    defaults = defaults_for(rows)
    for members in by_cast.values():
        profile = {}
        candidates = [(row, layers(settings, row["path"])) for row in members]
        for level in (2, 1, 0):
            for row, scopes in candidates:
                values = scopes[level]
                for field in voice_fields:
                    if field in values:
                        profile.setdefault(field, values[field])
                direction = values.get("direction")
                use_default = values.get("use_default_prompt")
                if "use_default_prompt" in profile or (use_default is None and not direction):
                    continue
                gender = defaults[row["profile"]]["gender"]
                common = voice_prompt(settings, {}, row["language"].title(), gender, tone_for(row))
                if use_default is None and direction == common:
                    continue
                profile["use_default_prompt"] = use_default is True
                if direction and (use_default is False or direction != common):
                    profile["direction"] = direction
        if profile:
            profiles[members[0]["profile"]] = profile
    for values in [*settings["folders"].values(), *settings["clips"].values(),
                   *(group["settings"] for group in settings["groups"].values())]:
        for field in (*voice_fields, "direction", "use_default_prompt"):
            values.pop(field, None)
    for scope in ("folders", "clips"):
        settings[scope] = {key: value for key, value in settings[scope].items() if value}
    return {**settings, "profiles": profiles, "bindings": {}}


def resolve(settings, row, defaults):
    key = settings["bindings"].get(row["cast"], row["profile"])
    profile = {**defaults.get(key, {}), **settings["profiles"].get(key, {})}
    folder, group, clip = layers(settings, row["path"])
    subtitle_key = row["path"].removesuffix("_f.ogg") + ".ogg" if row["female"] else row["path"]
    return {"seed": row["seed"], "speaker": row["speaker"], "engine": "qwen",
            "text": settings.get("subtitles", {}).get(subtitle_key, row["text"]),
            "filter": "metrocop" if row["police"] else "none", **profile, **folder, **group, **clip}


def voice_prompt(settings, options, language, gender, tone):
    delivery = options.get("delivery")
    if options.get("use_default_prompt", "direction" not in options):
        template = settings.get("prompts", DEFAULT_PROMPTS)[gender]
        prompt = template.replace("{language}", language).replace("{tone}", delivery or tone)
        if not delivery or "{tone}" in template:
            return prompt
    else:
        prompt = options.get("direction", "")
        if not delivery:
            return prompt
    identity = f"Native {language} adult {gender} voice."
    return " ".join(part for part in (identity, prompt, f"Deliver with {delivery}.") if part)
