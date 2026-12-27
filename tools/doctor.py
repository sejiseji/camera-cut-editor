#!/usr/bin/env python3
"""Read-only prerequisite check. Does not start Godot, install or download anything."""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

def find_executable(explicit, env_name, names, alternatives=()):
    value = explicit or os.environ.get(env_name)
    if value:
        return shutil.which(os.path.expanduser(value))
    for name in (*names, *alternatives):
        result = shutil.which(os.path.expanduser(str(name)))
        if result:
            return result
    return None

def version(executable, *args):
    if not executable:
        return None
    try:
        result = subprocess.run([executable, *args], capture_output=True, text=True, timeout=8)
    except (OSError, subprocess.TimeoutExpired):
        return None
    if result.returncode:
        return None
    return (result.stdout or result.stderr).strip().splitlines()[0:1] or None

def probe(key, executable, args, requirement, check=None, optional=False):
    output = version(executable, *args)
    supported = bool(output) and (check(output[0]) if check else True)
    return {"name": key, "path": executable, "version": output[0] if output else None,
            "status": "ok" if supported else ("optional" if optional else "missing" if not executable else "unverified"),
            "requirement": requirement}

def inspect(args):
    godot = find_executable(args.godot, "GODOT_BIN", ("godot", "godot4"), (
        "/Applications/Godot.app/Contents/MacOS/Godot",
        Path.home() / "Applications/Godot.app/Contents/MacOS/Godot"))
    lean = find_executable(args.lean, "LEAN_BIN", ("lean",))
    ffmpeg = find_executable(args.ffmpeg, "KAMITO_PREVIEW_FFMPEG", ("ffmpeg",), ("/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg"))
    git = find_executable(None, "GIT_BIN", ("git",))
    return [
        {"name": "Python", "path": sys.executable, "version": sys.version.split()[0],
         "status": "ok" if sys.version_info >= (3, 10) else "unverified", "requirement": "Python 3.10+"},
        probe("Godot", godot, ("--version",), "Godot 4.8.x (tested); GODOT_BIN", lambda s: bool(re.match(r"^4\.8(?:\.|$)", s))),
        probe("Lean", lean, ("--version",), "Lean 4.19.x (tested); LEAN_BIN; required for verified exports", lambda s: bool(re.search(r"\b4\.19(?:\.|\b)", s)), optional=not args.require_export),
        probe("FFmpeg", ffmpeg, ("-version",), "Optional: recording backend; KAMITO_PREVIEW_FFMPEG", optional=True),
        probe("Git", git, ("--version",), "Version-control tooling", optional=True),
        *([probe("Swift", shutil.which("swiftc"), ("--version",),
                 "Optional: macOS AVFoundation recording fallback", optional=True)] if sys.platform == "darwin" else []),
    ]

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot")
    parser.add_argument("--lean")
    parser.add_argument("--ffmpeg")
    parser.add_argument("--require-export", action="store_true", help="Also fail if the tested Lean version is unavailable")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    results = inspect(args)
    if args.json:
        print(json.dumps(results, ensure_ascii=False, indent=2))
    else:
        for row in results:
            print(f"{row['status']:10} {row['name']:8} {row['version'] or 'not detected'}")
            if row["status"] != "ok":
                print(f"           {row['requirement']}")
        print("No projects were opened or modified. Other versions/platforms may work but are not verified by this check.")
    return int(any(row["status"] in ("missing", "unverified") for row in results))

if __name__ == "__main__":
    sys.exit(main())
