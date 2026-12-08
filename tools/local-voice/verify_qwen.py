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
english = voices.load("english")
for path, (line, *_) in sorted(expected.items()):
    p = bank / path
    _, line_id, name = path.split("/")
    info = sf.info(p)
    if (info.format, info.subtype, info.samplerate, info.channels) != ("OGG", "VORBIS", 44100, 1):
        sys.exit(f"{path}: unexpected audio format")
    data, rate = sf.read(p, dtype="float32")
    if not np.isfinite(data).all() or len(data) / rate < 0.15 or np.std(data) < 0.001:
        sys.exit(f"{path}: empty, silent or invalid audio")
    if line_id.startswith("conv_"):
        index = int(name.split(".")[0].split("_")[0]) - 1
        if info.duration > 1.2 + 0.09 * len(english[line_id][index]):
            sys.exit(f"{path}: longer than the server's dialogue slot")
    elif info.duration > max(3.5, 1.5 + 0.16 * len(line)):
        sys.exit(f"{path}: unusually long for its text")
print(f"Verified {len(expected)} OGG files")
