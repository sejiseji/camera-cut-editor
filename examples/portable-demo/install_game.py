#!/usr/bin/env python3
"""Create a new standalone demo game (never edit an existing project)."""
import argparse
from pathlib import Path
import shutil

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('destination',type=Path)
    args=p.parse_args()
    dest=args.destination.expanduser()
    if dest.exists() or dest.is_symlink() or not dest.parent.is_dir():
        p.error('choose a new directory under an existing parent')
    base=Path(__file__).resolve().parent
    root=base.parents[1]
    shutil.copytree(base/'game',dest,ignore=shutil.ignore_patterns('.godot','*.uid','__pycache__'))
    for source in (root/'runtime_kit/generic').glob('*.gd'):
        shutil.copy2(source,dest/source.name)
    print(dest/'project.godot')
if __name__=='__main__':main()
