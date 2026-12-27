#!/usr/bin/env python3
"""Export and verify a self-contained, Lean-checked camera scene bundle.

Canonical JSON retains exact decimal values and array order. The generated Lean
certificate uses a common decimal integer scale without rounding. The manifest
binds bytes but is not a signature. A caller supplies the trusted map ID/revision
from the game's map adapter, not the bundle itself. Runtime geometry/visibility
and asset availability are deliberately outside this structural certificate.
"""
from __future__ import annotations

import argparse
from decimal import Decimal
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

SCHEMAS = {"camera-cut-editor/1", "camera-cut-editor/2"}
BUNDLE_SCHEMA = "kamito-scene-bundle/1"
MAX_BYTES = 4_000_000
MAX_DECIMAL_PLACES = 100
COLOR = re.compile(r"#[0-9a-fA-F]{6}\Z")
ACTOR_ID = re.compile(r"[A-Za-z0-9_-]{1,32}\Z")


class SceneError(ValueError):
    pass


def require(condition, message):
    if not condition:
        raise SceneError(message)


def decimal_token(token):
    value = Decimal(token)
    require(value.is_finite(), "nonfinite number")
    require(abs(value.as_tuple().exponent) <= MAX_DECIMAL_PLACES and
            len(value.as_tuple().digits) <= MAX_DECIMAL_PLACES,
            "decimal precision exceeds export limit")
    return value


def reject_constant(token):
    raise SceneError("invalid JSON constant: " + token)


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, "duplicate JSON object key: " + key)
        result[key] = value
    return result


def decode(raw):
    require(len(raw) <= MAX_BYTES, "JSON exceeds size limit")
    try:
        return json.loads(raw.decode("utf-8"), object_pairs_hook=unique_object,
                          parse_float=decimal_token, parse_int=decimal_token,
                          parse_constant=reject_constant)
    except (UnicodeError, json.JSONDecodeError, ArithmeticError, RecursionError) as error:
        raise SceneError("invalid JSON: " + str(error)) from error


def number(value, name):
    require(type(value) in (Decimal, int, float), f"{name}: expected finite number")
    if type(value) is not Decimal:
        value = decimal_token(str(value))
    require(value.is_finite() and abs(value) <= 100000, f"{name}: coordinate/number bound")
    require(abs(value.as_tuple().exponent) <= MAX_DECIMAL_PLACES and
            len(value.as_tuple().digits) <= MAX_DECIMAL_PLACES, f"{name}: precision bound")
    return value


def vector(value, length, name):
    require(isinstance(value, list) and len(value) == length, f"{name}: vector length")
    return [number(x, name) for x in value]


def string(value, name):
    require(isinstance(value, str) and value.strip() and value.isprintable(), f"{name}: nonempty printable string")
    return value


def items(value, limit, name):
    require(isinstance(value, list) and len(value) <= limit, f"{name}: invalid array/limit")
    require(all(isinstance(x, dict) for x in value), f"{name}: expected objects")
    return value


def validate(scene, expected_map_id, expected_revision):
    require(isinstance(scene, dict) and scene.get("schema") in SCHEMAS, "unsupported scene schema")
    require(string(scene.get("map_id"), "map_id") == expected_map_id, "map ID mismatch")
    require(string(scene.get("map_revision"), "map_revision") == expected_revision, "map revision mismatch")
    targets = items(scene.get("targets"), 1000, "targets")
    cuts = items(scene.get("cuts"), 2000, "cuts")
    actors = items(scene.get("actors", []), 128, "actors")
    by_id = {}
    for t in targets:
        i = string(t.get("id"), "target ID")
        require(i not in by_id, "duplicate target ID: " + i)
        by_id[i] = vector(t.get("point"), 3, i)
        d = vector(t.get("direction"), 2, i)
        require(sum(x*x for x in d) >= Decimal("0.0001"), i + ": direction too small")
        if "focus_only" in t:
            require(type(t["focus_only"]) is bool, i + ": focus_only must be boolean")
            require(not t["focus_only"] or d == [0,-1], i + ": focus-only compatibility direction must be north")
    seen = set()
    for c in cuts:
        require("motion" not in c, "dynamic path game export is not implemented")
        i = string(c.get("id"), "cut ID")
        require(i not in seen, "duplicate cut ID: " + i)
        seen.add(i)
        ref = string(c.get("target_id"), "target reference")
        require(ref in by_id, i + ": missing target")
        eye = vector(c.get("camera"), 3, i)
        aim = vector(c.get("look_at"), 3, i)
        require(eye != aim, i + ": zero gaze")
        if scene["schema"].endswith("/1"):
            require(sum((x-y)**2 for x, y in zip(aim, by_id[ref])) <= Decimal("0.00000001"), i + ": v1 look_at mismatch")
        require(Decimal(15) <= number(c.get("fov"), i) <= Decimal(100), i + ": FOV")
        require(0 < number(c.get("duration"), i) <= 600, i + ": duration")
        require(isinstance(c.get("preset"), str), i + ": missing preset")
    seen = set()
    for a in actors:
        i = a.get("id")
        require(isinstance(i, str) and ACTOR_ID.fullmatch(i), "invalid actor ID")
        require(i not in seen, "duplicate actor ID: " + i)
        seen.add(i)
        vector(a.get("point"), 3, i)
        require(Decimal("0.5") <= number(a.get("height"), i) <= 3, i + ": actor height")
        require(0 <= number(a.get("elevation"), i) <= 3, i + ": actor elevation")
        require(isinstance(a.get("color"), str) and COLOR.fullmatch(a["color"]), i + ": actor color")
        require(a.get("profile", "neutral") in ("neutral", "male", "female"), i + ": actor profile")
    return {**scene, "actors": actors}


def canonical(value):
    """Canonical UTF-8 JSON without conversion of Decimal to binary floats."""
    if isinstance(value, dict):
        return "{" + ",".join(canonical(k) + ":" + canonical(value[k]) for k in sorted(value)) + "}"
    if isinstance(value, list):
        return "[" + ",".join(canonical(v) for v in value) + "]"
    if type(value) in (Decimal, float, int):
        d = value if type(value) is Decimal else decimal_token(str(value))
        require(d.is_finite(), "nonfinite JSON number")
        raw = format(d, "f")
        if "." in raw:
            raw = raw.rstrip("0").rstrip(".")
        return "0" if d.is_zero() else raw
    return json.dumps(value, ensure_ascii=False, allow_nan=False, separators=(",", ":"))


def json_bytes(value):
    return (canonical(value) + "\n").encode("utf-8")


def digest(data):
    return hashlib.sha256(data).hexdigest()


def lean_string(s):
    # All embedded strings were checked printable (therefore no Lean control escapes).
    return json.dumps(s, ensure_ascii=False)


def lean_int(value):
    return f"({value})" if value < 0 else str(value)


def exact_scaled(d, places):
    d = d if isinstance(d, Decimal) else decimal_token(str(d))
    tup = d.as_tuple()
    mantissa = int("".join(str(x) for x in tup.digits))
    exponent = tup.exponent + places
    require(exponent >= 0, "integer scale precision error")
    return (-1 if tup.sign else 1) * mantissa * 10**exponent


LEAN = """import Lean
namespace SceneCertificate

structure Target where
  id : String
  point : List Int
  direction : List Int
structure Cut where
  id : String
  target : String
  eye : List Int
  aim : List Int
  fov : Int
  duration : Int
  start : Int
structure Actor where
  id : String
  point : List Int
  height : Int
  elevation : Int
  color : String

def unique (xs : List String) : Bool := xs.eraseDups.length == xs.length
def vec (n : Nat) (s : Int) (vs : List Int) : Bool :=
  vs.length == n && vs.all (fun v => decide (-100000*s ≤ v ∧ v ≤ 100000*s))
def normSq (xs : List Int) : Int := (xs.map (fun x => x*x)).sum
def diffSq (xs ys : List Int) : Int :=
  normSq ((xs.zip ys).map (fun (x,y) => x-y))
def targetOk (s : Int) (t : Target) : Bool :=
  !t.id.isEmpty && vec 3 s t.point && vec 2 s t.direction &&
  decide (10000 * normSq t.direction ≥ s*s)
def cutOk (s : Int) (legacy : Bool) (ts : List Target) (c : Cut) : Bool :=
  !c.id.isEmpty && vec 3 s c.eye && vec 3 s c.aim && c.eye != c.aim &&
  decide (15*s ≤ c.fov ∧ c.fov ≤ 100*s ∧ 0 < c.duration ∧ c.duration ≤ 600*s) &&
  (match ts.find? (fun t => t.id == c.target) with
    | none => false
    | some t => !legacy || decide (100000000 * diffSq c.aim t.point ≤ s*s))
def sequenceOk (start : Int) : List Cut → Bool
  | [] => true
  | c :: cs => c.start == start && sequenceOk (start + c.duration) cs
def actorOk (s : Int) (a : Actor) : Bool :=
  !a.id.isEmpty && decide (a.id.length ≤ 32) &&
  a.id.toList.all (fun c => "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-".contains c) &&
  vec 3 s a.point && decide (s ≤ 2*a.height ∧ a.height ≤ 3*s ∧ 0 ≤ a.elevation ∧ a.elevation ≤ 3*s) &&
  a.color.length == 7 && a.color.startsWith "#" &&
  (a.color.toList.drop 1).all (fun c => "0123456789abcdefABCDEF".contains c)

"""


def source(scene, expected_id, expected_rev, json_hash):
    # Canonical values are parsed back as Decimal before this function.
    numbers = []
    for t in scene["targets"]:
        numbers += t["point"] + t["direction"]
    for c in scene["cuts"]:
        numbers += c["camera"] + c["look_at"] + [c["fov"], c["duration"]]
    for a in scene["actors"]:
        numbers += a["point"] + [a["height"], a["elevation"]]
    places = max([0] + [-d.as_tuple().exponent for d in numbers])
    def q(x):
        return lean_int(exact_scaled(x, places))
    def v(xs):
        return "[" + ", ".join(q(x) for x in xs) + "]"
    def st(x):
        return lean_string(x)
    ts = [f"⟨{st(t['id'])}, {v(t['point'])}, {v(t['direction'])}⟩" for t in scene["targets"]]
    cs = []
    start = 0
    for c in scene["cuts"]:
        cs.append(f"⟨{st(c['id'])}, {st(c['target_id'])}, {v(c['camera'])}, {v(c['look_at'])}, {q(c['fov'])}, {q(c['duration'])}, {start}⟩")
        start += exact_scaled(c["duration"], places)
    # Preserve the byte-exact original certificate for legacy bundles.
    has_profiles = any("profile" in a for a in scene["actors"])
    lean = LEAN
    if has_profiles:
        lean = lean.replace("  color : String\n", "  color : String\n  profile : String\n", 1)
        lean = lean.replace("(a.color.toList.drop 1).all (fun c => \"0123456789abcdefABCDEF\".contains c)", "(a.color.toList.drop 1).all (fun c => \"0123456789abcdefABCDEF\".contains c) &&\n  (a.profile == \"neutral\" || a.profile == \"male\" || a.profile == \"female\")", 1)
    aa = [f"⟨{st(a['id'])}, {v(a['point'])}, {q(a['height'])}, {q(a['elevation'])}, {st(a['color'])}" + (", " + st(a.get("profile", "neutral")) if has_profiles else "") + "⟩" for a in scene["actors"]]
    def ls(xs):
        return "[\n  " + ",\n  ".join(xs) + "\n]"
    return (lean + f"""-- Bound by manifest and deterministic reconstruction; Lean does not hash files.
def sceneSha256 : String := "{json_hash}"
def scale : Int := {10**places}
def mapId : String := {st(scene['map_id'])}
def mapRevision : String := {st(scene['map_revision'])}
def expectedMap : String := {st(expected_id)}
def expectedRevision : String := {st(expected_rev)}
def isLegacy : Bool := {"true" if scene['schema'].endswith('/1') else "false"}
def targets : List Target := {ls(ts)}
def cuts : List Cut := {ls(cs)}
def actors : List Actor := {ls(aa)}

def valid : Bool :=
  decide (scale > 0) && !mapId.isEmpty && !mapRevision.isEmpty &&
  mapId == expectedMap && mapRevision == expectedRevision &&
  decide (targets.length ≤ 1000 ∧ cuts.length ≤ 2000 ∧ actors.length ≤ 128) &&
  unique (targets.map Target.id) && unique (cuts.map Cut.id) &&
  unique (actors.map Actor.id) && targets.all (targetOk scale) &&
  cuts.all (cutOk scale isLegacy targets) && sequenceOk 0 cuts &&
  actors.all (actorOk scale)

theorem certificate : valid = true := by native_decide
end SceneCertificate
""").encode("utf-8")


def lean_binary(override=None):
    candidate = override or os.environ.get("LEAN_BIN") or shutil.which("lean")
    result = shutil.which(candidate) if candidate else None
    require(result is not None, "Lean unavailable; set LEAN_BIN")
    return result


def compile_certificate(path, lean=None):
    try:
        result = subprocess.run([lean_binary(lean), str(path.resolve())],
                                capture_output=True, text=True, timeout=120)
    except (OSError, subprocess.TimeoutExpired) as error:
        raise SceneError("Lean verification unavailable: " + str(error)) from error
    require(result.returncode == 0, "Lean rejected certificate: " + (result.stdout + result.stderr)[-4000:])


def expected_files(scene, expected_id, expected_rev):
    normalized = validate(scene, expected_id, expected_rev)
    body = json_bytes(normalized)
    require(len(body) <= MAX_BYTES, "canonical scene exceeds size limit")
    normalized = decode(body)
    cert = source(normalized, expected_id, expected_rev, digest(body))
    manifest = json_bytes({"schema": BUNDLE_SCHEMA, "map_id": expected_id,
                           "map_revision": expected_rev,
                           "scene_sha256": digest(body), "lean_sha256": digest(cert)})
    return {"scene.json": body, "Scene.lean": cert, "manifest.json": manifest}


def export_scene(input_path, output_dir, expected_map_id, expected_revision, lean=None):
    """Create a new bundle atomically. Never overwrite an existing directory."""
    input_path, output_dir = Path(input_path), Path(output_dir)
    require(not output_dir.exists(), "output directory already exists")
    require(input_path.stat().st_size <= MAX_BYTES, "input exceeds size limit")
    files = expected_files(decode(input_path.read_bytes()), expected_map_id, expected_revision)
    require(output_dir.parent.is_dir(), "output parent directory does not exist")
    with tempfile.TemporaryDirectory(prefix=".scene-export-", dir=output_dir.parent) as tmp:
        stage = Path(tmp) / "bundle"
        stage.mkdir()
        for name, data in files.items():
            (stage / name).write_bytes(data)
        verify_scene(stage, expected_map_id, expected_revision, lean)
        require(not output_dir.exists(), "output directory already exists")
        stage.rename(output_dir)
    return output_dir


def verify_scene(directory, expected_map_id, expected_revision, lean=None):
    """Reconstruct trusted Lean and manifest from scene, compare bytes then compile."""
    directory = Path(directory)
    scene = directory / "scene.json"
    require(scene.is_file() and scene.stat().st_size <= MAX_BYTES, "missing or oversized scene JSON")
    expected = expected_files(decode(scene.read_bytes()), expected_map_id, expected_revision)
    for filename, data in expected.items():
        path = directory / filename
        require(path.is_file() and path.stat().st_size == len(data) and path.read_bytes() == data,
                "bundle mismatch: " + filename)
    # Compile reconstructed bytes, not untrusted source at a mutable bundle path.
    with tempfile.TemporaryDirectory(prefix="scene-verify-") as tmp:
        cert = Path(tmp) / "Scene.lean"
        cert.write_bytes(expected["Scene.lean"])
        compile_certificate(cert, lean)
    return {"map_id": expected_map_id, "map_revision": expected_revision,
            "scene_sha256": digest(expected["scene.json"])}


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--lean")
    sub = p.add_subparsers(dest="command", required=True)
    for name in ("export", "verify"):
        cmd = sub.add_parser(name)
        if name == "export":
            cmd.add_argument("input", type=Path)
        cmd.add_argument("directory", type=Path)
        cmd.add_argument("--map-id", required=True)
        cmd.add_argument("--map-revision", required=True)
    args = p.parse_args(argv)
    try:
        if args.command == "export":
            export_scene(args.input, args.directory, args.map_id, args.map_revision, args.lean)
            print("SCENE_EXPORTED")
        else:
            print(json.dumps(verify_scene(args.directory, args.map_id, args.map_revision, args.lean)))
        return 0
    except (SceneError, OSError, RecursionError) as error:
        print("SCENE_REJECTED: " + str(error), file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
