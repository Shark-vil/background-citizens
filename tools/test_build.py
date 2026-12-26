"""Build checks: python.exe -m unittest discover -s tools -p test_build.py -v"""
import hashlib
from pathlib import Path
import tempfile
import unittest

import build_addon


class BuildTests(unittest.TestCase):
    def test_build_rebuild_and_failure_preserve_sources(self):
        with tempfile.TemporaryDirectory(prefix='bgn build test ') as temporary:
            root = Path(temporary)
            (root / 'lua/nested').mkdir(parents=True)
            source = root / 'lua/nested/test.lua'
            source.write_bytes(b'-- comment\r\nlocal values = {42}\r\nlocal value = values[1]\r\n'
                               b'::done::\r\nreturn value\r\n')
            (source.parent / 'empty.lua').touch()
            (root / 'materials').mkdir()
            asset = root / 'materials/test.vmt'
            asset.write_bytes(b'"UnlitGeneric" {}')
            (root / 'models').mkdir()
            model = root / 'models/test.mdl'
            model.write_bytes(b'model')
            (root / 'models/test.sw.vtx').write_bytes(b'excluded')
            (root / 'models/source.blend').write_bytes(b'excluded')
            (root / 'addon.json').write_text('{"title":"Test","type":"npc","tags":["fun"]}')
            (root / 'LICENSE').write_text('License')
            (root / 'tools').mkdir()
            (root / 'tools/dev.lua').write_text('error("must not ship")')
            original = {file: hashlib.sha256(file.read_bytes()).digest() for file in (source, asset, model)}
            output = build_addon.build(root)
            self.assertFalse((output / 'tools').exists())
            self.assertFalse((output / 'models/test.sw.vtx').exists())
            self.assertFalse((output / 'models/source.blend').exists())
            self.assertFalse((output / 'materials').is_symlink())
            self.assertEqual((output / 'models/test.mdl').read_bytes(), b'model')
            self.assertEqual((output / 'lua/nested/test.lua').read_bytes(), source.read_bytes())
            self.assertEqual((output / 'lua/nested/empty.lua').read_bytes(), b'return')
            self.assertEqual((source.parent / 'empty.lua').read_bytes(), b'')
            (output / 'stale.txt').write_text('old build')
            build_addon.build(root)
            self.assertFalse((output / 'stale.txt').exists())
            for file, digest in original.items():
                self.assertEqual(hashlib.sha256(file.read_bytes()).digest(), digest)
            successful = (output / 'lua/nested/test.lua').read_bytes()
            source.write_text('local =')
            with self.assertRaisesRegex(RuntimeError, 'Source GLua syntax'):
                build_addon.build(root)
            self.assertEqual((output / 'lua/nested/test.lua').read_bytes(), successful)

    def test_reject_linked_build(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            target = root / 'outside'
            target.mkdir()
            (root / 'build').symlink_to(target, target_is_directory=True)
            with self.assertRaisesRegex(RuntimeError, 'linked build directory'):
                build_addon.build(root)
            self.assertTrue(target.exists())


if __name__ == '__main__':
    unittest.main()
