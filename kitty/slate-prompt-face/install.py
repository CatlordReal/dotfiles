#!/usr/bin/env python3
"""Opt in to Slate Prompt Face without replacing the Kitty profile."""
import argparse
import os
from pathlib import Path
import platform
import shutil
import subprocess
import tempfile

SOURCE = Path(__file__).resolve().parent
FONT = 'SlatePromptFace-Regular.ttf'
INCLUDE = b'include slate-prompt-face/kitty-face.conf'


def install(home, config_dir, data_dir, system, dry_run=False):
    if system == 'Linux':
        font_dir = data_dir / 'fonts' / 'SlatePromptFace'
    elif system == 'Darwin':
        font_dir = home / 'Library' / 'Fonts'
    else:
        raise ValueError('Only Linux and macOS are supported')
    config = config_dir / 'kitty.conf'
    # Refuse linked profiles rather than silently editing a dotfiles checkout.
    if config_dir.is_symlink() or config.is_symlink():
        raise ValueError('Linked Kitty profile: use the documented manual include')
    include = config_dir / 'slate-prompt-face' / 'kitty-face.conf'
    if include.parent.is_symlink():
        raise ValueError('Linked Slate include directory')
    assets = [(SOURCE / FONT, font_dir / FONT),
              (SOURCE / 'kitty-face.conf', include)]
    pending = []
    for source, target in assets:
        content = source.read_bytes()
        if target.is_symlink():
            raise ValueError(f'Refusing linked asset: {target}')
        if target.exists():
            if target.read_bytes() != content:
                raise ValueError(f'Existing asset differs; kept unchanged: {target}')
        else:
            pending.append((target, content))
    old = config.read_bytes() if config.exists() else b''
    # Match the documented manual include, allowing whitespace differences.
    present = any(line.split() == INCLUDE.split() for line in old.splitlines())
    if not present:
        # Existing settings (including explicit ASCII overrides) take precedence.
        pending.append((config, INCLUDE + b'\n' + old))
    for target, content in pending:
        print(f'{"Would write" if dry_run else "Installing"} {target}')
        if dry_run:
            continue
        target.parent.mkdir(parents=True, exist_ok=True)
        # Stage beside the destination, preserving existing config permissions.
        with tempfile.NamedTemporaryFile(dir=target.parent, delete=False) as stream:
            temporary = Path(stream.name)
            try:
                stream.write(content)
                stream.close()
                if target.exists():
                    shutil.copymode(target, temporary)
                os.replace(temporary, target)
            finally:
                temporary.unlink(missing_ok=True)
    if system == 'Linux' and pending and not dry_run and shutil.which('fc-cache'):
        if subprocess.run(['fc-cache', str(font_dir)], check=False).returncode:
            print('Warning: font cache refresh failed; restart Kitty after refreshing it.')
    if not pending:
        print('Slate Prompt Face already installed')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--dry-run', action='store_true')
    args = parser.parse_args()
    home = Path.home()
    config = Path(os.environ.get('KITTY_CONFIG_DIRECTORY') or
                  Path(os.environ.get('XDG_CONFIG_HOME') or home / '.config') / 'kitty')
    data = Path(os.environ.get('XDG_DATA_HOME') or home / '.local' / 'share')
    try:
        install(home, config, data, platform.system(), args.dry_run)
    except (OSError, ValueError) as error:
        parser.exit(1, f'{error}\n')


if __name__ == '__main__':
    main()
