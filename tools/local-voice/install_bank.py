"""Copy generated audio to the editor's local voice bank."""
import argparse
import shutil

from voice_settings import BANKS, LOCAL, is_builtin

parser = argparse.ArgumentParser()
parser.add_argument("bank", choices=["qwen", "xtts"])
args = parser.parse_args()
source = LOCAL / args.bank
clips = sorted(clip for clip in source.rglob("*.ogg")
               if not is_builtin(clip.relative_to(source).as_posix()))
if not clips:
    parser.error(f"No OGG files in {source}")
destination = BANKS / args.bank
for clip in clips:
    target = destination / clip.relative_to(source)
    target.parent.mkdir(parents=True, exist_ok=True)
    temporary = target.with_suffix(".tmp")
    shutil.copyfile(clip, temporary)
    temporary.replace(target)
print(f"Saved {len(clips)} {args.bank} clips in {destination}")
