"""Build a Workshop folder from validated addon sources."""
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
WORKSHOP_ID = '2341497926'
RESOURCES = {
    'materials': {'.vmt', '.vtf', '.png', '.jpg', '.jpeg'},
    'models': {'.mdl', '.vvd', '.vtx', '.phy', '.ani'},
    'sound': {'.wav', '.mp3', '.ogg'},
    'resource': {'.properties', '.ttf'},
}


def copy_resources(source, destination):
    for file in source.rglob('*'):
        relative = file.relative_to(source)
        if source.name == 'sound' and relative.parts[0] == 'bgn_local_voice':
            continue
        if (file.is_file() and file.suffix.lower() in RESOURCES[source.name]
                and not file.name.lower().endswith('.sw.vtx')):
            target = destination / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(file, target)


def reject_link(path):
    if path.is_symlink() or (hasattr(path, 'is_junction') and path.is_junction()):
        raise RuntimeError(f'Refusing to replace linked build directory: {path}')


def build(root=ROOT):
    if sys.version_info < (3, 12):
        raise RuntimeError('Python 3.12 or newer is required')
    validator = shutil.which('glualint')
    if not validator:
        raise RuntimeError('glualint was not found in PATH')
    build_dir = root / 'build'
    reject_link(build_dir)
    build_dir.mkdir(exist_ok=True)
    output = build_dir / 'background-citizens'
    reject_link(output)
    print('Validating source Lua with glualint...', flush=True)
    validation = subprocess.run([validator, 'dump-ast', str(root / 'lua')], capture_output=True)
    if validation.returncode:
        raise RuntimeError('Source GLua syntax validation failed:\n' +
                           (validation.stdout + validation.stderr).decode('utf-8', errors='replace'))
    count = 0
    with tempfile.TemporaryDirectory(prefix='.staging-', dir=build_dir) as temporary:
        stage = Path(temporary) / 'background-citizens'
        stage.mkdir()
        for source in sorted((root / 'lua').rglob('*')):
            if not source.is_file():
                continue
            relative = source.relative_to(root)
            if relative.as_posix() == 'lua/autorun/client/cl_background_citizens_voice_bank.lua':
                continue
            if source.suffix != '.lua':
                raise RuntimeError(f'Unexpected non-Lua file in lua/: {source}')
            destination = stage / relative
            destination.parent.mkdir(parents=True, exist_ok=True)
            if source.stat().st_size == 0:
                # GMad rejects zero-byte files.
                destination.write_bytes(b'return')
            else:
                shutil.copy2(source, destination)
            count += 1
        if not count:
            raise RuntimeError('No Lua files found')
        shutil.copy2(root / 'addon.json', stage / 'addon.json')
        shutil.copy2(root / 'LICENSE', stage / 'LICENSE')
        for name in RESOURCES:
            if (root / name).is_dir():
                copy_resources(root / name, stage / name)
        # Only remove this generated folder, after the replacement is ready.
        reject_link(output)
        if output.parent.resolve() != build_dir.resolve():
            raise RuntimeError('Build output escaped build/')
        if output.exists():
            shutil.rmtree(output)
        stage.replace(output)
    print(f'Built: {output}\nLua: {count} files.')
    return output


def publish(output):
    """Pack the build into a .gma with gmad and update the Workshop item with gmpublish."""
    bin_dir = ROOT.parents[2] / 'bin'  # <GarrysMod>/garrysmod/addons/<addon> -> <GarrysMod>/bin
    gmad, gmpublish = bin_dir / 'gmad.exe', bin_dir / 'gmpublish.exe'
    for tool in (gmad, gmpublish):
        if not tool.is_file():
            raise RuntimeError(f'Not found: {tool}')
    gma = output.parent / 'background-citizens.gma'
    gma.unlink(missing_ok=True)
    subprocess.run([str(gmad), 'create', '-folder', str(output), '-out', str(gma)], check=True)
    changes = input('Update description (empty = cancel): ').strip()
    if not changes:
        print('Cancelled. The .gma was built but not uploaded:', gma)
        return
    subprocess.run([str(gmpublish), 'update', '-addon', str(gma), '-id', WORKSHOP_ID,
                    '-changes', changes], check=True)
    print(f'Updated https://steamcommunity.com/sharedfiles/filedetails/?id={WORKSHOP_ID}')


if __name__ == '__main__':
    try:
        result = build()
        if '--publish' in sys.argv:
            publish(result)
    except Exception as exc:
        print(f'ERROR: {exc}', file=sys.stderr)
        sys.exit(1)
