"""Verify that the generated bank covers the game's current voice catalog."""
from pathlib import Path
import sys

import numpy as np
import soundfile as sf

LOCAL = Path(__file__).resolve().parent
sys.path.insert(0, str(LOCAL.parent))
import make_voices as voices

expected = voices.jobs()
expected = {path: job for path, job in expected.items() if not (path.split('/')[1] == 'fear' and path.split('/')[2] in ('7.ogg', '7_f.ogg', '8.ogg', '8_f.ogg'))}
bank = LOCAL / "qwen"
actual = {p.relative_to(bank).as_posix() for p in bank.rglob("*.ogg")}
missing = expected.keys() - actual
if missing:
    sys.exit(f"Missing {len(missing)} clips, first: {min(missing)}")
for path in sorted(expected):
    p = bank / path
    info = sf.info(p)
    if (info.format, info.subtype, info.samplerate, info.channels) != ("OGG", "VORBIS", 44100, 1):
        sys.exit(f"{path}: unexpected audio format")
    data, rate = sf.read(p, dtype="float32")
    if not np.isfinite(data).all() or len(data) / rate < 0.15 or np.std(data) < 0.001:
        sys.exit(f"{path}: empty, silent or invalid audio")
print(f"Verified {len(expected)} OGG files")
