"""Audio processing shared by Qwen generation and the manual cut editor."""
from importlib.util import find_spec
from functools import lru_cache
import subprocess
from threading import Lock

import soundfile as sf

import make_voices as voices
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


def restore_wave(source, dest, dxrevive):
    preset, mix = dxrevive
    prepared = dest.with_suffix(".48k.wav")
    subprocess.run([
        "ffmpeg", "-v", "error", "-y", "-i", str(source),
        "-ac", "1", "-ar", "48000", "-c:a", "pcm_f32le", str(prepared),
    ], check=True)
    samples, rate = sf.read(prepared, dtype="float32")
    with DXREVIVE_LOCK:
        plugin = dxrevive_plugin()
        plugin.algorithm = f"{DXREVIVE_PRESETS.index(preset)}: {preset}"
        plugin.mix = mix
        restored = plugin(samples, rate, reset=True)
    sf.write(dest, restored, rate, subtype="PCM_16")


def filter_radio_take(samples, rate, work, dxrevive):
    source = work / "take.wav"
    sf.write(source, samples, rate, subtype="PCM_16")
    if dxrevive:
        restored = work / "take.restored.wav"
        restore_wave(source, restored, dxrevive)
        source = restored
    filtered = work / "take.radio.wav"
    # Keep cut coordinates on the original sample grid even after the pitch shift.
    subprocess.run([
        "ffmpeg", "-v", "error", "-y", "-i", str(source), "-af",
        f"aresample=24000,{voices.RADIO},{voices.RADIO_LEVEL},aresample={rate},"
        f"apad=whole_len={len(samples)},atrim=end_sample={len(samples)}",
        "-c:a", "pcm_f32le", str(filtered),
    ], check=True)
    return sf.read(filtered, dtype="float32")[0]


def encode_speech(samples, rate, effect, raw, encoded, *, dxrevive=None, radio_filtered=False):
    if radio_filtered:
        sf.write(raw, samples, rate, subtype="FLOAT")
        voices.finish(raw, True, encoded, trim=False, radio_filtered=True)
        return duration(encoded)
    sf.write(raw, samples, rate, subtype="PCM_16")
    source = raw
    if dxrevive:
        restored = raw.with_suffix(".restored.wav")
        restore_wave(raw, restored, dxrevive)
        source = restored
        if effect == "metrocop":
            # The radio filter's pitch shift expects a 24 kHz input.
            subprocess.run([
                "ffmpeg", "-v", "error", "-y", "-i", str(restored), "-ar", "24000", str(raw),
            ], check=True)
    if effect == "metrocop":
        voices.finish(raw, True, encoded, trim=False)
    else:
        length = len(samples) / rate
        # Count normalized samples from zero so the duration cap keeps the cut's end.
        subprocess.run([
            "ffmpeg", "-v", "error", "-y", "-i", str(source), "-af",
            f"loudnorm=I=-18:TP=-2:LRA=11,asetpts=N/SR/TB,atrim=duration={length:.9f}",
            *voices.OGG, str(encoded),
        ], check=True)
    return duration(encoded)
