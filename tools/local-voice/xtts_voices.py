"""Use the existing XTTS pipeline and keep its results in a separate local bank."""
from pathlib import Path
import argparse
import sys

LOCAL = Path(__file__).resolve().parent
sys.path.insert(0, str(LOCAL.parent))
import make_voices as voices
from voice_settings import SETTINGS, catalog, defaults_for, load_settings, resolve, upgrade

if __name__ == "__main__":
    parser = argparse.ArgumentParser(add_help=False)
    parser.add_argument("--settings", type=Path, default=SETTINGS)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--raw-cache", type=Path, default=voices.ROOT / "build" / "voice-editor" / "xtts-raw")
    args, remaining = parser.parse_known_args()
    rows = catalog(voices)
    defaults = defaults_for(rows)
    settings = upgrade(load_settings(args.settings), rows)
    wanted = {}
    for path, row in rows.items():
        if not row["builtin"]:
            options = resolve(settings, row, defaults)
            wanted[path] = (options.get("text", row["text"]), voices.LANGS[row["language"]],
                            options["speaker"], options["filter"] == "metrocop")
    voices.main(
        remaining,
        wanted=wanted,
        output=args.output or LOCAL / "xtts",
        state_path=args.output / "xtts_state.json" if args.output else LOCAL / "xtts_state.json",
        raw_cache=args.raw_cache,
    )
