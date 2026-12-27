#!/usr/bin/env python3
"""Create a new local sample runtime from this source distribution."""
import argparse
import hashlib
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
RUNTIME = ROOT / "runtime"
PROFILE = ROOT / "examples/portable-demo/profile"

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sample", action="store_true", help="Create the included sample (default)")
    parser.parse_args()
    if RUNTIME.exists() or RUNTIME.is_symlink():
        raise SystemExit("runtime already exists; move it to a different folder before recreating")
    is_git = shutil.which("git") and subprocess.run(
        ["git","rev-parse","--is-inside-work-tree"],cwd=ROOT,capture_output=True).returncode==0
    if is_git and subprocess.run(["git","check-ignore","-q","runtime/"],cwd=ROOT).returncode:
        raise SystemExit("runtime must be ignored by Git")
    with tempfile.TemporaryDirectory(prefix=".sample-build-",dir=ROOT) as td:
        target=Path(td)/"runtime"
        ignore=shutil.ignore_patterns(".git",".godot","*.log","__pycache__","*.pyc","*.uid")
        shutil.copytree(ROOT/"examples/portable-demo/game",target,ignore=ignore)
        for name in ("editor","tests"):
            shutil.copytree(ROOT/name,target/name,ignore=ignore)
        for path in PROFILE.glob("*.gd"):
            shutil.copy2(path,target/"editor"/path.name)
        for path in (ROOT/"runtime_kit/generic").glob("*.gd"):
            shutil.copy2(path,target/path.name)
        (target/"tools").mkdir()
        for name in ("export_scene.py","export_gameplay.py","runtime_bridge.py","preview_encode.py","EncodePreview.swift"):
            shutil.copy2(ROOT/"tools"/name,target/"tools"/name)
        project=target/"project.godot"
        config=project.read_text()
        config=re.sub(r"^run/main_scene=.*$", 'run/main_scene="res://editor/Editor.tscn"',config,flags=re.MULTILINE)
        config=re.sub(r"^config/name=.*$", 'config/name="Camera Cut Editor"',config,flags=re.MULTILINE)
        project.write_text(config)
        digest=hashlib.sha256()
        for path in sorted(target.rglob("*")):
            relative=path.relative_to(target)
            if any(part.startswith(".") for part in relative.parts) or relative.parts[0] in ("editor","tests"):continue
            if path.is_file() and path.suffix.lower() in (".gd",".gdshader",".json",".tscn",".tres"):
                digest.update(relative.as_posix().encode());digest.update(path.read_bytes())
        (target/".cut_render_revision").write_text(digest.hexdigest())
        (target/".cut_cache").mkdir()
        if RUNTIME.exists() or RUNTIME.is_symlink():raise SystemExit("runtime appeared; refusing replacement")
        target.rename(RUNTIME)
    print("Created runtime/project.godot. Existing projects were not changed.")
if __name__ == "__main__":
    main()
