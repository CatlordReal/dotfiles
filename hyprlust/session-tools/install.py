#!/usr/bin/env python3
"""Conservatively install session/cursor fixes on an existing Hyprlust setup."""
import argparse, os, shutil, subprocess, tempfile, time
from pathlib import Path

ROOT=Path(__file__).resolve().parent
PATCHES={'.local/bin/hyprlust-theme':('hyprlust-theme.patch','hyprlust-theme-latte-migration.patch'),'.local/bin/hyprlust-cursor':'hyprlust-cursor.patch','.local/bin/amtui':'amtui.patch','.config/hypr/hyprland.lua':'hyprland.lua.patch'}
FILES={'.local/bin/hyprlust-chatgpt':('bin/hyprlust-chatgpt',0o755),'.local/bin/hyprlust-desktop-sessions':('bin/hyprlust-desktop-sessions',0o755),'.local/share/applications/desktop-sessions.desktop':('desktop-sessions.desktop',0o644),'.local/share/color-schemes/CatppuccinLatteLavender.colors':('plasma/CatppuccinLatteLavender.colors',0o644)}

def patched(target,deltas):
    if target.is_symlink() or not target.is_file():raise RuntimeError(f'Expected existing regular file: {target}')
    with tempfile.TemporaryDirectory() as t:
        copy=Path(t)/'input'
        args=['patch','--batch','--fuzz=0','--no-backup-if-mismatch']
        for delta in deltas:
            shutil.copyfile(target,copy);data=delta.read_bytes()
            r=subprocess.run(args+['--forward',str(copy)],input=data,capture_output=True)
            if r.returncode==0:return copy.read_bytes()
            shutil.copyfile(target,copy)
            r=subprocess.run(args+['--reverse','--dry-run',str(copy)],input=data,capture_output=True)
            if r.returncode==0:return target.read_bytes()
        raise RuntimeError(f'Local changes diverge from patch: {target}; merge manually')

def prepare(home):
    changes=[]
    for rel,name in PATCHES.items():
        target=home/rel;names=(name,) if isinstance(name,str) else name;content=patched(target,[ROOT/'patches'/n for n in names])
        if target.read_bytes()!=content:changes.append((target,content,target.stat().st_mode & 0o777))
    for rel,(src,mode) in FILES.items():
        target=home/rel;content=(ROOT/src).read_bytes()
        if target.is_symlink():raise RuntimeError(f'Refusing symlink: {target}')
        if target.exists():
            if not target.is_file() or target.read_bytes()!=content:raise RuntimeError(f'Existing custom file differs: {target}')
            continue
        changes.append((target,content,mode))
    return changes

def main():
    p=argparse.ArgumentParser();p.add_argument('--dry-run',action='store_true');p.add_argument('--home',type=Path,default=Path.home());a=p.parse_args();home=a.home.resolve()
    changes=prepare(home);print(f'{len(changes)} file(s) to update');
    for target,_,_ in changes:print(target.relative_to(home))
    if a.dry_run or not changes:return
    backup=home/'.local/state/hyprlust-session-tools-backups'/str(time.time_ns())
    for target,_,_ in changes:
        if target.exists():
            dest=backup/target.relative_to(home);dest.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(target,dest)
    for target,data,mode in changes:
        target.parent.mkdir(parents=True,exist_ok=True)
        fd,tmp=tempfile.mkstemp(prefix='.'+target.name+'.',dir=target.parent)
        with os.fdopen(fd,'wb') as f:f.write(data)
        os.chmod(tmp,mode);os.replace(tmp,target)
    print('Installed. No desktop or login session was restarted.')
if __name__=='__main__':main()
