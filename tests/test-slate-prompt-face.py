import importlib.util
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location(
    'slate_install', ROOT / 'kitty/slate-prompt-face/install.py')
installer = importlib.util.module_from_spec(spec)
spec.loader.exec_module(installer)


class InstallTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.home = Path(self.temp.name)
        self.config = self.home / 'custom config' / 'kitty'
        self.data = self.home / 'custom data'
        self.source = self.home / 'source'
        self.source.mkdir()
        (self.source / installer.FONT).write_bytes(b'test font fixture')
        (self.source / 'kitty-face.conf').write_bytes(
            b'symbol_map U+EFFD-U+EFFF Slate Prompt Face\n'
            b'narrow_symbols U+EFFD-U+EFFF 1\nenv SLATE_PROMPT_FACE_GLYPHS=1\nenv SLATE_PROMPT_CAT_GLYPHS=1\n')
        for mock in (patch.object(installer, 'SOURCE', self.source),
                     patch.object(installer.shutil, 'which', return_value=None)):
            mock.start()
            self.addCleanup(mock.stop)

    def run_install(self, system='Linux', dry=False):
        installer.install(self.home, self.config, self.data, system, dry)

    def test_linux_preserves_settings_and_is_idempotent(self):
        self.config.mkdir(parents=True)
        conf = self.config / 'kitty.conf'
        old = b'font_family Custom Mono\nenv SLATE_PROMPT_FACE_GLYPHS=ascii\nbackground #123456'
        conf.write_bytes(old)
        conf.chmod(0o640)
        self.run_install()
        self.assertEqual(conf.read_bytes(), installer.INCLUDE + b'\n' + old)
        self.assertEqual(conf.stat().st_mode & 0o777, 0o640)
        font = self.data / 'fonts/SlatePromptFace' / installer.FONT
        include = self.config / 'slate-prompt-face/kitty-face.conf'
        self.assertEqual(font.read_bytes(), (self.source / installer.FONT).read_bytes())
        self.assertEqual(include.read_bytes(), (self.source / 'kitty-face.conf').read_bytes())
        before = [p.stat().st_mtime_ns for p in (conf, font, include)]
        self.run_install()
        self.assertEqual(before, [p.stat().st_mtime_ns for p in (conf, font, include)])

    def test_macos_new_profile(self):
        self.run_install('Darwin')
        self.assertTrue((self.home / 'Library/Fonts' / installer.FONT).is_file())
        self.assertEqual((self.config / 'kitty.conf').read_bytes(), installer.INCLUDE + b'\n')

    def test_dry_run(self):
        self.run_install(dry=True)
        self.assertFalse(self.config.exists())
        self.assertFalse(self.data.exists())

    def test_manual_include(self):
        self.config.mkdir(parents=True)
        conf = self.config / 'kitty.conf'
        old = b'  include   slate-prompt-face/kitty-face.conf\n'
        conf.write_bytes(old)
        self.run_install()
        self.assertEqual(conf.read_bytes(), old)

    def test_conflicting_asset(self):
        font = self.data / 'fonts/SlatePromptFace' / installer.FONT
        font.parent.mkdir(parents=True)
        font.write_bytes(b'custom font')
        with self.assertRaises(ValueError):
            self.run_install()
        self.assertEqual(font.read_bytes(), b'custom font')
        self.assertFalse(self.config.exists())

    def test_symlink_profile(self):
        self.config.parent.mkdir()
        self.config.symlink_to(self.source, target_is_directory=True)
        with self.assertRaises(ValueError):
            self.run_install()
        self.assertFalse(self.data.exists())


if __name__ == '__main__':
    unittest.main()
