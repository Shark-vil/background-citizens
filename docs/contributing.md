# Building the docs

From the repository root:

```text
python -m pip install -r requirements-docs.txt
python -m mkdocs serve
```

Open the address printed in the terminal. Before committing:

```text
python -m mkdocs build --strict
git diff --check
```

English pages use `.md`; Russian siblings use `.ru.md`. Link to `.md` paths: the plugin resolves the selected language and falls back to English for missing translations. Preserve existing page paths for external links.

The workflow checks pull requests and deploys only on pushes to master. GitHub Actions needs write access, and GitHub Pages must serve the gh-pages branch. Local builds publish nothing.

Before changing public behavior, read [AI documentation rules](ai.md) and [architecture](architecture.md). Update both languages and the relevant realm reference with the code; preserve page URLs. See [history](history.md) for the baseline and release boundaries.

## Local Workshop build

On Windows, install Python 3.12+ and put `glualint` in PATH. Run `build.bat` from
any working directory, or double-click it. The result is `build/background-citizens/`,
a Workshop addon folder containing `addon.json`, the license, Lua files and game
resources. `build/` is ignored by Git. The build leaves the source files untouched
and runs locally.

Lua files are copied byte for byte, preserving comments and source line numbers.
Zero-byte Lua files are packaged as `return` because GMad rejects empty files.

Resources are copied from `materials/` (`vmt/vtf/png/jpg/jpeg`), `models/`
(`mdl/vvd/vtx/phy/ani`), `sound/` (`wav/mp3/ogg`) and `resource/`
(`properties/ttf`). Other extensions and Workshop-incompatible `*.sw.vtx` are
excluded. The build folder is a standalone copy; rebuild to pick up changes.

Source Lua must pass `glualint dump-ast`. A failed syntax check leaves the previous
successful output intact. A successful rebuild replaces only
`build/background-citizens/`, removing stale generated files. Other
files under `build/` are retained. Development tools, docs and quarantined files
are not included. To update the Workshop item (id `2341497926`), run `publish.bat`: it builds, packs
`build/background-citizens.gma` with `bin/gmad.exe`, asks for the update description
(empty cancels) and uploads with `bin/gmpublish.exe` (Steam must be running).

Build regression checks:

```text
python.exe -m unittest discover -s tools -p test_build.py -v
```

These checks cover Lua copying, resource filtering and build output handling.
Test the generated addon in GMod before publishing it.
