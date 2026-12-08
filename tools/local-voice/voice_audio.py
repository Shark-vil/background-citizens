"""Audio processing shared by Qwen generation and the manual cut editor."""
from importlib.util import find_spec
from functools import lru_cache
import subprocess
from threading import Lock

import soundfile as sf

import make_voices as voices
from limit_pitch import limit_pitch
from voice_settings import DXREVIVE_PRESETS

MIN_CLIP_SECONDS = 0.15
DXREVIVE_LOCK = Lock()


def duration(path):
    return float(subprocess.check_output([
        "ffprobe", "-v", "error", "-show_entries", "format=duration",
        "-of", "default=noprint_wrappers=1:nokey=1", str(path),
    ], text=True))


def check_dxrevive():
    if not find_spec("pedalboard"):
        raise ValueError("Для dxRevive Pro нужен пакет pedalboard в окружении Qwen.")
    if not voices.v.REVIVE.exists():
        raise ValueError(f"Не найден плагин dxRevive Pro: {voices.v.REVIVE}")


@lru_cache(maxsize=1)
def dxrevive_plugin():
    from pedalboard import load_plugin
    return load_plugin(str(voices.v.REVIVE))


def restore_wave(source, dest, dxrevive, *, trim=False):
    preset, mix = dxrevive
    prepared = dest.with_suffix(".48k.wav")
    filters = ["-af", voices.TRIM] if trim else []
    subprocess.run([
        "ffmpeg", "-v", "error", "-y", "-i", str(source), *filters,
        "-ac", "1", "-ar", "48000", "-c:a", "pcm_f32le", str(prepared),
    ], check=True)
    samples, rate = sf.read(prepared, dtype="float32")
    with DXREVIVE_LOCK:
        plugin = dxrevive_plugin()
        plugin.algorithm = f"{DXREVIVE_PRESETS.index(preset)}: {preset}"
        plugin.mix = mix
        restored = plugin(samples, rate, reset=True)
    sf.write(dest, restored, rate, subtype="PCM_16")


def encode_speech(samples, rate, effect, raw, encoded, *, dxrevive=None):
    sf.write(raw, samples, rate, subtype="PCM_16")
    source = raw
    audio_filters = f"{voices.TRIM},loudnorm=I=-18:TP=-2:LRA=11"
    if dxrevive:
        restored = raw.with_suffix(".restored.wav")
        restore_wave(raw, restored, dxrevive, trim=True)
        source = restored
        audio_filters = "loudnorm=I=-18:TP=-2:LRA=11"
        if effect == "metrocop":
            # The radio filter's pitch shift expects a 24 kHz input.
            subprocess.run([
                "ffmpeg", "-v", "error", "-y", "-i", str(restored), "-ar", "24000", str(raw),
            ], check=True)
    if effect == "metrocop":
        voices.finish(raw, True, encoded)
    else:
        subprocess.run([
            "ffmpeg", "-v", "error", "-y", "-i", str(source), "-af", audio_filters, *voices.OGG, str(encoded),
        ], check=True)
    return duration(encoded)


def finish_speech(encoded, seconds, slot):
    if slot and seconds > slot - 0.15:
        # Fit the server's dialogue slot while retaining the pitch.
        speed = seconds / (slot - 0.2)
        adjusted = encoded.with_suffix(".adjusted.ogg")
        subprocess.run([
            "ffmpeg", "-v", "error", "-y", "-i", str(encoded),
            "-af", f"atempo={speed:.5f}", *voices.OGG, str(adjusted),
        ], check=True)
        adjusted.replace(encoded)
        seconds = duration(encoded)
    if seconds < MIN_CLIP_SECONDS or (slot and seconds > slot):
        raise ValueError(f"Недопустимая длительность фрагмента: {seconds:.2f} с.")
    limit_pitch(encoded)
    return seconds
