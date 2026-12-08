"""Lower clips whose estimated median fundamental exceeds 400 Hz."""
from pathlib import Path
import os
import tempfile

import librosa
import numpy as np
import soundfile as sf


def limit_pitch(path):
    samples, rate = sf.read(path, dtype="float32")
    mono = librosa.resample(samples, orig_sr=rate, target_sr=16000)
    pitches = librosa.yin(mono, fmin=75, fmax=650, sr=16000, frame_length=1024, hop_length=256)
    rms = librosa.feature.rms(y=mono, frame_length=1024, hop_length=256)[0]
    pitches = pitches[rms > 0.015]
    if len(pitches) <= 8:
        return None
    median = float(np.median(pitches))
    if median <= 390:
        return median
    steps = 12 * np.log2(380 / median)
    shifted = librosa.effects.pitch_shift(samples, sr=rate, n_steps=steps)
    with tempfile.NamedTemporaryFile(suffix=".ogg", dir=path.parent, delete=False) as temp:
        temporary = Path(temp.name)
    try:
        sf.write(temporary, shifted, rate, format="OGG", subtype="VORBIS")
        os.replace(temporary, path)
    finally:
        temporary.unlink(missing_ok=True)
    return median


if __name__ == "__main__":
    root = Path(__file__).resolve().parent / "qwen"
    changed = 0
    for path in root.rglob("*.ogg"):
        if path.parent.name == "fear" and path.stem in ("7", "7_f", "8", "8_f"):
            continue
        before = limit_pitch(path)
        if before is not None and before > 390:
            changed += 1
            print(f"{path.relative_to(root)}: {before:.0f} Hz", flush=True)
    print(f"Lowered {changed} clips", flush=True)
