#!/usr/bin/env python3
"""Local transactional JSON command interface to the real Godot cut editor."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

import export_scene as export

ROOT = Path(__file__).resolve().parents[1]
RUNTIME = ROOT / "runtime"
GODOT = "godot"
SCHEMA = "kamito-cut-commands/1"
MAX_BYTES = 4_000_000
COMPOSITION_REGISTRY = ROOT / "editor/composition_presets.json"
COMPOSITION_IDS = [r["id"] for r in json.loads(COMPOSITION_REGISTRY.read_text())["presets"]]


def num(low, high):
    return {"type": "number", "minimum": low, "maximum": high}


def vector(n, low, high):
    return {"type": "array", "minItems": n, "maxItems": n, "items": num(low, high)}


ID = {"type": "string", "minLength": 1, "maxLength": 128}
ALIAS = {"type": "string", "pattern": r"^[A-Za-z_][A-Za-z0-9_]{0,31}$"}
POINT = vector(2, -100000, 100000)
DIRECTION = vector(2, -100000, 100000)
HEIGHT = num(.5, 3)
ELEVATION = num(0, 3)
PROFILE = {"enum": ["neutral", "male", "female"]}
COLOR = {"type": "string", "pattern": r"^#[0-9a-fA-F]{6}$"}
ANGLE = num(-15, 15)


def command(op, required=(), alias=False, **fields):
    props = {"op": {"const": op}, **fields}
    if alias:
        props["as"] = ALIAS
    return {"type": "object", "properties": props, "required": ["op", *required], "additionalProperties": False}


OPS = [
    command("map.info"), command("composition.list"), command("scene.inspect"),
    command("target.add", ("point", "direction"), True, point=POINT, direction=DIRECTION, focus_only={"type":"boolean"}),
    command("target.remove", ("target",), target=ID),
    command("candidate.list", ("target",), target=ID),
    command("cut.add", ("target", "candidate"), True, target=ID, candidate=ID),
    command("cut.compose", ("cut",), cut=ID, composition={"enum": COMPOSITION_IDS},
            fov=num(15,100), yaw=ANGLE, pitch=ANGLE, height=num(.5,10)),
    command("cut.duration", ("cut","seconds"), cut=ID, seconds={**num(0,600),"exclusiveMinimum":0}),
    command("cut.remove", ("cut",), cut=ID),
    command("timeline.order", ("cuts",), cuts={"type":"array","maxItems":2000,"items":ID}),
    command("cut.inspect", ("cut",), cut=ID),
    command("actor.add", ("point",), True, point=POINT, height=HEIGHT, color=COLOR, elevation=ELEVATION, profile=PROFILE),
    command("actor.move", ("actor","point"), actor=ID, point=POINT),
    command("actor.edit", ("actor",), actor=ID, height=HEIGHT, color=COLOR, elevation=ELEVATION, profile=PROFILE),
    command("actor.nudge", ("actor","cut"), actor=ID, cut=ID, horizontal=num(-10,10), depth=num(-10,10), vertical=num(-3,3)),
    command("actor.remove", ("actor",), actor=ID),
    command("actor.inspect", ("actor","cut"), actor=ID, cut=ID),
]
SCHEMA_DOC = {
    "$schema":"https://json-schema.org/draft/2020-12/schema",
    "title":"Camera Cut Editor local command batch",
    "type":"object","properties":{"schema":{"const":SCHEMA},
                                  "expected_map_id": ID, "expected_map_revision": ID,
                                  "commands":{"type":"array","minItems":1,"maxItems":128,"items":{"oneOf":OPS}}},
    "required":["schema","commands"],"additionalProperties":False
}
OP_BY_NAME = {s["properties"]["op"]["const"]:s for s in OPS}


class CommandError(ValueError):
    pass


def require(condition, message):
    if not condition:
        raise CommandError(message)


def validate(value, schema, label="request"):
    if "const" in schema:
        require(value == schema["const"], f"{label}: expected {schema['const']}")
    if "enum" in schema:
        require(value in schema["enum"], f"{label}: invalid choice")
    kind = schema.get("type")
    if kind == "object":
        require(isinstance(value,dict), f"{label}: expected object")
        for key in schema.get("required",[]):
            require(key in value,f"{label}: missing {key}")
        for key,item in value.items():
            require(key in schema["properties"],f"{label}: unexpected {key}")
            validate(item,schema["properties"][key],f"{label}.{key}")
    elif kind == "array":
        require(isinstance(value,list),f"{label}: expected array")
        require(schema.get("minItems",0) <= len(value) <= schema.get("maxItems",2000),f"{label}: invalid array length")
        for i,item in enumerate(value):
            validate(item,schema["items"],f"{label}[{i}]")
    elif kind == "string":
        require(isinstance(value,str),f"{label}: expected string")
        require(schema.get("minLength",0) <= len(value) <= schema.get("maxLength",128),f"{label}: invalid string length")
        require(value.isprintable(),f"{label}: invalid string characters")
        if "pattern" in schema:
            require(re.fullmatch(schema["pattern"],value) is not None,f"{label}: invalid string")
    elif kind == "boolean":
        require(type(value) is bool, f"{label}: expected boolean")
    elif kind == "number":
        from decimal import Decimal
        require(type(value) in (Decimal,int,float),f"{label}: expected finite number")
        require(schema["minimum"] <= value <= schema["maximum"],f"{label}: outside range")
        if "exclusiveMinimum" in schema:
            require(value > schema["exclusiveMinimum"],f"{label}: outside range")
    if "oneOf" in schema:
        require(isinstance(value,dict) and isinstance(value.get("op"),str) and value["op"] in OP_BY_NAME,f"{label}: unknown op")
        validate(value,OP_BY_NAME[value["op"]],label)


def read(path):
    if path is None:
        return export.decode(sys.stdin.buffer.read(MAX_BYTES+1))
    require(path.stat().st_size <= MAX_BYTES,"request/scene exceeds size limit")
    return export.decode(path.read_bytes())


def validate_request(request):
    from decimal import Decimal
    validate(request,SCHEMA_DOC)
    require(("expected_map_id" in request)==("expected_map_revision" in request), "map pin requires both ID and revision")
    aliases=set()
    for i,cmd in enumerate(request["commands"]):
        if cmd["op"]=="target.add":
            require(sum(x*x for x in cmd["direction"]) >= Decimal("0.0001"), f"command {i}: direction too small")
            require(not cmd.get("focus_only",False) or cmd["direction"]==[0,-1], f"command {i}: focus-only compatibility direction must be north")
        for field in ("actor","cut","target"):
            if field in cmd and cmd[field].startswith("$"):
                require(cmd[field][1:] in aliases,f"command {i}: alias must be defined earlier")
        if cmd["op"]=="timeline.order":
            for value in cmd["cuts"]:
                if value.startswith("$"):
                    require(value[1:] in aliases,f"command {i}: alias must be defined earlier")
        if "as" in cmd:
            require(cmd["as"] not in aliases,f"command {i}: duplicate alias")
            aliases.add(cmd["as"])


def emit(value):
    sys.stdout.buffer.write(export.json_bytes(value))


def stage_result(path, body, overwrite=False):
    # Atomic no-overwrite publication, even if another process creates path.
    require(not path.is_symlink() and (not path.exists() or (overwrite and path.is_file())), "output file already exists or is not a regular file")
    with tempfile.NamedTemporaryFile(dir=path.parent,prefix=".cutctl-",delete=False) as f:
        temporary=Path(f.name)
        f.write(body)
        f.flush()
        os.fsync(f.fileno())
    try:
        if overwrite:
            os.replace(temporary,path)
        else:
            os.link(temporary,path)
    finally:
        temporary.unlink(missing_ok=True)


def run(request, input_scene, godot, output=None, bundle=None, lean=None, overwrite=False):
    validate_request(request)
    worker=RUNTIME/"editor/CommandBatch.gd"
    require((RUNTIME/"project.godot").is_file() and worker.is_file() and worker.read_bytes()==(ROOT/"editor/CommandBatch.gd").read_bytes(),
            "runtime is not prepared; run python3 tools/setup.py")
    # Prevent use of stale editing rules after code changes.
    for name in ("Document.gd","ActorLayout.gd","MapAdapter.gd","Candidates.gd","Composition.gd","CompositionPresets.gd","composition_presets.json","Thumbnails.gd"):
        require((RUNTIME/"editor"/name).is_file() and (RUNTIME/"editor"/name).read_bytes()==(ROOT/"editor"/name).read_bytes(),
                f"runtime is stale: {name}; run python3 tools/setup.py")
    require(not overwrite or output is not None, "--overwrite applies only to --output")
    for path in [output,bundle]:
        if path is not None:
            require(not path.is_symlink() and (not path.exists() or (path == output and overwrite and path.is_file())), "output path already exists")
            require(path.parent.is_dir(),"output parent does not exist")
    if input_scene is not None:
        require(isinstance(input_scene,dict) and isinstance(input_scene.get("map_id"),str) and isinstance(input_scene.get("map_revision"),str),"invalid input scene")
        # Structural validation here preserves exact numeric bounds before Godot's float conversion.
        export.validate(input_scene,input_scene["map_id"],input_scene["map_revision"])
    with tempfile.TemporaryDirectory(prefix="cutctl-") as tmp:
        temp=Path(tmp)
        source=temp/"request.json"
        result=temp/"response.json"
        source.write_bytes(export.json_bytes({**request,"scene":input_scene}))
        process=subprocess.run([str(godot),"--headless","--audio-driver","Dummy","--path",str(RUNTIME),
                                 "--script","res://editor/CommandBatch.gd","--",str(source),str(result)],
                               capture_output=True,text=True,timeout=180)
        require(result.is_file(),"Godot returned no response: "+(process.stdout+process.stderr)[-3000:])
        response=export.decode(result.read_bytes())
        if not response.get("ok"):
            return response
        require(process.returncode==0 and "SCRIPT ERROR" not in process.stdout+process.stderr,
                "Godot reported an execution error")
        scene=response["scene"]
        # Same Lean generator/gate used by the GUI's real-game export. A plain
        # output also receives an actual Lean verification before publication.
        body=export.json_bytes(scene)
        canonical=temp/"scene.json"
        canonical.write_bytes(body)
        if output is not None or bundle is not None:
            require(bool(scene["cuts"]) or bundle is None,"playback bundle requires at least one cut")
            dest=bundle if bundle is not None else temp/"validated"
            export.export_scene(canonical,dest,response["map_id"],response["map_revision"],lean)
            if output is not None:
                stage_result(output,(dest/"scene.json").read_bytes(),overwrite)
                response["saved"]={"path":str(output),"sha256":export.digest(output.read_bytes()),"lean_verified":True}
            else:
                response["saved"]={"path":str(bundle),"sha256":export.digest((bundle/"scene.json").read_bytes()),"lean_verified":True}
        return response


def main(argv=None):
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("request",nargs="?",type=Path,help="JSON request; stdin if omitted")
    parser.add_argument("--input",type=Path,help="existing editor scene (read-only)")
    output=parser.add_mutually_exclusive_group()
    output.add_argument("--output",type=Path,help="new editable scene JSON")
    output.add_argument("--bundle",type=Path,help="new verified Lean playback directory")
    parser.add_argument("--overwrite",action="store_true",help="explicitly replace an existing regular --output file; never --input or bundle")
    parser.add_argument("--schema",action="store_true",help="print machine-readable request JSON Schema")
    parser.add_argument("--godot",default=os.environ.get("GODOT_BIN",str(GODOT)))
    parser.add_argument("--lean",default=os.environ.get("LEAN_BIN"))
    args=parser.parse_args(argv)
    try:
        if args.schema:
            emit(SCHEMA_DOC)
            return 0
        request=read(args.request)
        scene=read(args.input) if args.input else None
        for protected in (args.input,args.request):
            if protected is None:
                continue
            for path in (args.output,args.bundle):
                if path is not None:
                    same = path.resolve() == protected.resolve() or (path.exists() and protected.exists() and path.samefile(protected))
                    require(not same, "input or request file must not be overwritten")
        response=run(request,scene,args.godot,args.output,args.bundle,args.lean,args.overwrite)
        emit(response)
        return 0 if response.get("ok") else 1
    except (CommandError,export.SceneError,OSError,ValueError,TypeError,KeyError,RecursionError,subprocess.TimeoutExpired) as error:
        emit({"ok":False,"error":str(error),"rolled_back":True})
        return 2


if __name__=="__main__":
    raise SystemExit(main())
