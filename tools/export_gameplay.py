#!/usr/bin/env python3
"""Canonical structural Lean gate for distinct gameplay region bundles.
Geometry and lane checks are the Godot compiler/host's responsibility.
"""
from __future__ import annotations
import argparse, os, json, re, shutil, tempfile, time, subprocess, hashlib
from pathlib import Path
from decimal import Decimal as D
from export_scene import (SceneError, require, decode, number, vector, string,
                          digest, json_bytes, lean_string, lean_int, exact_scaled,
                          compile_certificate, MAX_BYTES)
SCHEMA='kamito-gameplay-camera-regions/1'
BUNDLE='kamito-gameplay-camera-bundle/1'
KEYS='id cut_id min max priority margin dwell position gaze camera look_at focus baseline height fov uv yaw pitch'.split()
TOP={'schema','map_id','map_revision','fallback','regions'}
ID=re.compile(r'[A-Za-z0-9_-]{1,64}\Z')
HASH=re.compile(r'[a-f0-9]{64}\Z')
MAX_ROWS=256

def validate(doc,map_id,revision):
    require(type(doc) is dict and set(doc)==TOP and doc['schema']==SCHEMA,'unknown gameplay fields/schema')
    require(doc['map_id']==map_id and isinstance(map_id,str) and 1<=len(map_id)<=128 and map_id.isprintable() and bool(map_id.strip()) and doc['map_revision']==revision and isinstance(revision,str) and HASH.fullmatch(revision),'map ID/revision mismatch')
    require(doc['fallback']=='existing_game_camera','fallback must be explicit')
    rs=doc['regions']; require(type(rs) is list and 1<=len(rs)<=MAX_ROWS,'region count')
    ids=set()
    for r in rs:
        require(type(r) is dict and set(r)==set(KEYS),'unknown region fields')
        i=r['id']; c=r['cut_id']; require(isinstance(i,str) and ID.fullmatch(i) and i not in ids and isinstance(c,str) and ID.fullmatch(c),'invalid/duplicate region ID or cut source ID');ids.add(i)
        a,b=vector(r['min'],2,i),vector(r['max'],2,i)
        m=number(r['margin'],i);d=number(r['dwell'],i);p=number(r['priority'],i)
        require(0<=m<=D('.5') and 0<=d<=5 and p==int(p) and 0<=p<=1000,i+': margin/dwell/priority')
        require(all(y-x>=D('.2') and y-x>2*m for x,y in zip(a,b)),i+': invalid or eroded rectangle')
        require(r['position'] in ('fixed','relative') and r['gaze'] in ('focus','player'),i+': unsupported mode')
        eye=vector(r['camera'],3,i);look=vector(r['look_at'],3,i);focus=vector(r['focus'],3,i)
        require(sum((x-y)**2 for x,y in zip(eye,look))>=D('.000001'),i+': zero gaze')
        if r['position']=='relative':
            baseline=vector(r['baseline'],2,i);require(all(x+m<=z<=y-m for x,y,z in zip(a,b,baseline)),i+': baseline outside eroded rectangle')
        else: require(r['baseline'] is None,i+': fixed baseline must be null')
        h=number(r['height'],i); f=number(r['fov'],i);u=vector(r['uv'],2,i); yaw=number(r['yaw'],i);pitch=number(r['pitch'],i)
        require(D('.5')<=h<=10 and 15<=f<=100 and all(0<=v<=1 for v in u) and -15<=yaw<=15 and -15<=pitch<=15,i+': invalid lens/height/framing')
    return doc

def certificate(doc,h):
    rows=doc['regions'];nums=[]
    for r in rows:
        for k in ('min','max','camera','look_at','focus','baseline','uv','height','fov','yaw','pitch','margin','dwell'):
            v=r[k];nums.extend(v if isinstance(v,list) else ([] if v is None else [v]))
    places=max(0,*[-number(x,'scale').as_tuple().exponent for x in nums]); scale=10**places
    q=lambda x:lean_int(exact_scaled(number(x,'scale'),places)); v=lambda x:'['+', '.join(q(z) for z in x)+']'; st=lean_string
    rr=[]
    for r in rows:
        rr.append('⟨'+', '.join([st(r['id']),st(r['cut_id']),v(r['min']),v(r['max']),str(int(r['priority'])),q(r['margin']),q(r['dwell']),st(r['position']),st(r['gaze']),v(r['camera']),v(r['look_at']),v(r['focus']),v(r['baseline'] or []),q(r['height']),q(r['fov']),v(r['uv']),q(r['yaw']),q(r['pitch'])])+'⟩')
    return ('''import Lean
namespace GameplayCertificate
structure Region where
  id : String
  cutId : String
  lo : List Int
  hi : List Int
  priority : Nat
  margin : Int
  dwell : Int
  position : String
  gaze : String
  camera : List Int
  lookAt : List Int
  focus : List Int
  baseline : List Int
  height : Int
  fov : Int
  uv : List Int
  yaw : Int
  pitch : Int

def vec (s : Int) (n : Nat) (v : List Int) : Bool :=
  decide (v.length = n) && v.all (fun x => decide (-100000*s ≤ x ∧ x ≤ 100000*s))
def unique (xs : List String) : Bool := xs.eraseDups.length == xs.length

def regionOk (s : Int) (r : Region) : Bool :=
  !r.id.isEmpty && !r.cutId.isEmpty && vec s 2 r.lo && vec s 2 r.hi &&
  decide (r.priority ≤ 1000 ∧ 0 ≤ r.margin ∧ 2*r.margin ≤ s ∧ 0 ≤ r.dwell ∧ r.dwell ≤ 5*s) &&
  (r.lo.zip r.hi).all (fun (x,y) => decide ((y-x)*5 ≥ s ∧ y-x > 2*r.margin)) &&
  (r.position == "fixed" || r.position == "relative") && (r.gaze == "focus" || r.gaze == "player") &&
  vec s 3 r.camera && vec s 3 r.lookAt && vec s 3 r.focus &&
  decide ((r.camera.zip r.lookAt).foldl (fun n (x,y) => n+(x-y)*(x-y)) 0 * 1000000 ≥ s*s) &&
  (if r.position == "fixed" then r.baseline.isEmpty else
    vec s 2 r.baseline && ((r.lo.zip r.hi).zip r.baseline).all (fun ((x,y),z) => decide (x+r.margin ≤ z ∧ z ≤ y-r.margin))) &&
  decide (2*r.height ≥ s ∧ r.height ≤ 10*s ∧ 15*s ≤ r.fov ∧ r.fov ≤ 100*s ∧ -15*s ≤ r.yaw ∧ r.yaw ≤ 15*s ∧ -15*s ≤ r.pitch ∧ r.pitch ≤ 15*s) &&
  vec s 2 r.uv && r.uv.all (fun x => decide (0 ≤ x ∧ x ≤ s))
''' + f'''\ndef gameplaySha256 : String := "{h}"
def mapId : String := {st(doc['map_id'])}
def mapRevision : String := {st(doc['map_revision'])}
def expectedMap : String := {st(doc['map_id'])}
def expectedRevision : String := {st(doc['map_revision'])}
def fallback : String := {st(doc['fallback'])}
def scale : Int := {scale}
def regions : List Region := [\n  ''' + ',\n  '.join(rr) + '''\n]
def valid : Bool := !mapId.isEmpty && mapId == expectedMap && mapRevision == expectedRevision && !mapRevision.isEmpty && fallback == "existing_game_camera" &&
  decide (scale > 0 ∧ 1 ≤ regions.length ∧ regions.length ≤ 256) &&
  unique (regions.map Region.id) && regions.all (regionOk scale)
theorem certificate : valid = true := by native_decide
end GameplayCertificate
''').encode()

def expected(doc,map_id,revision):
    validate(doc,map_id,revision); body=json_bytes(doc);cert=certificate(decode(body),digest(body)); manifest=json_bytes({'schema':BUNDLE,'map_id':map_id,'map_revision':revision,'gameplay_sha256':digest(body),'lean_sha256':digest(cert)})
    return {'gameplay.json':body,'Gameplay.lean':cert,'manifest.json':manifest}

def verify(directory,map_id,revision,lean=None):
    directory=Path(directory); file=directory/'gameplay.json';require(file.is_file() and not file.is_symlink() and file.stat().st_size<=MAX_BYTES,'missing gameplay JSON')
    files=expected(decode(file.read_bytes()),map_id,revision)
    for n,b in files.items():
        p=directory/n;require(p.is_file() and not p.is_symlink() and p.stat().st_size==len(b) and p.read_bytes()==b,'bundle mismatch: '+n)
    with tempfile.TemporaryDirectory() as t:
        cert=Path(t)/'Gameplay.lean';cert.write_bytes(files['Gameplay.lean']);compile_certificate(cert,lean)
    return files

def export(source,out,map_id,revision,lean=None):
    out=Path(out);require(not out.exists() and not out.is_symlink() and out.parent.is_dir(),'output must be a new directory')
    files=expected(decode(Path(source).read_bytes()),map_id,revision)
    with tempfile.TemporaryDirectory(prefix='.gameplay-',dir=out.parent) as d:
        stage=Path(d)/'bundle';stage.mkdir()
        for n,b in files.items():(stage/n).write_bytes(b)
        verify(stage,map_id,revision,lean);require(not out.exists() and not out.is_symlink(),'output exists');stage.rename(out)
    return out

def godot_bin(godot=None):
    candidate=godot or os.environ.get('GODOT_BIN') or shutil.which('godot') or str(Path.home()/'Applications/Godot.app/Contents/MacOS/Godot')
    require(shutil.which(candidate) is not None,'Godot unavailable: provide --godot or GODOT_BIN')
    return candidate

def compile_editor(scene,trigger,tracking,output,map_id,revision,lean=None,godot=None,runtime=None,lanes=None):
    """AI/CLI one-step actual editor compilation plus verified bundle export."""
    paths=[Path(scene).resolve(),Path(trigger).resolve(),Path(tracking).resolve()]
    if lanes is not None:lanes=Path(lanes).resolve()
    for path in paths+([lanes] if lanes else []):
        require(path.is_file() and path.stat().st_size<=MAX_BYTES,'missing/oversized source: '+str(path))
        decode(path.read_bytes()) # strict duplicate-key/nonfinite validation before Godot
    output=Path(output).resolve();require(not output.exists() and output.parent.is_dir(),'output must be a new directory')
    runtime=Path(runtime or Path(__file__).resolve().parents[1]/'runtime').resolve()
    require((runtime/'project.godot').is_file() and (runtime/'editor/GameplayCompileCLI.gd').is_file(),'registered editor runtime missing; run setup.py')
    with tempfile.TemporaryDirectory(prefix='gameplay-compile-') as temp:
        raw=Path(temp)/'raw.json'
        args=[godot_bin(godot),'--headless','--audio-driver','Dummy','--path',str(runtime),'--script','res://editor/GameplayCompileCLI.gd','--',*[str(p) for p in paths],str(raw)]
        if lanes:args.append(str(lanes))
        try:res=subprocess.run(args,capture_output=True,text=True,timeout=600)
        except (OSError,subprocess.TimeoutExpired) as error:raise SceneError('real map compile unavailable: '+str(error)) from error
        marks=[line.removeprefix('GAMEPLAY_COMPILED ') for line in res.stdout.splitlines() if line.startswith('GAMEPLAY_COMPILED ')]
        require(res.returncode==0 and len(marks)==1 and 'SCRIPT ERROR' not in res.stdout+res.stderr and raw.is_file(),'real map compile rejected: '+(res.stdout+res.stderr)[-2000:])
        report=json.loads(marks[0]);export(raw,output,map_id,revision,lean)
    return {'output':str(output),'geometry_report':report}

# Never trust a target's imported cache: source-only snapshots are the map authority.
# Keep import sidecars and assets, but discard caches/VCS directories from the copy.
PROBE_IGNORE={'.godot','.git','__pycache__'}
def source_manifest(root):
    manifest={}
    for directory,dirs,files in os.walk(root,followlinks=False):
        dirs[:]=sorted(n for n in dirs if n not in PROBE_IGNORE)
        for n in dirs:
            require(not (Path(directory)/n).is_symlink(),'source contains unsupported symlink: '+str(Path(directory)/n))
        for n in sorted(files):
            if n in PROBE_IGNORE:continue
            path=Path(directory)/n
            require(path.is_file() and not path.is_symlink(),'source contains unsupported file: '+str(path))
            with path.open('rb') as f:
                h=hashlib.sha256()
                for block in iter(lambda:f.read(1024*1024),b''):h.update(block)
            manifest[str(path.relative_to(root))]=h.hexdigest()
    return manifest

def probe_errors(result):
    # Successful Godot exit is insufficient: absent imported resources previously
    # produced a partial scene and a misleading (different) revision with exit 0.
    combined=re.sub(r'\x1b\[[0-9;]*[A-Za-z]','',result.stdout+'\n'+result.stderr)
    pattern=re.compile(r'^\s*(?:ERROR:|SCRIPT ERROR:|USER ERROR:)',re.MULTILINE)
    return result.returncode!=0 or bool(pattern.search(combined))

def probe_game(game,map_id,revision,godot=None):
    """Rebuild only a disposable, exact source snapshot; never touch target cache.

    Import before the registered no-Main geometry probe. A partial/failed import
    cannot issue a receipt. Validate the copied source bytes and ensure the source
    did not change during the check; then require the original map fingerprint.
    """
    game=Path(game).resolve()
    probe=game/'GameplayCameraMapProbe.gd'
    require(probe.is_file() and not probe.is_symlink(),'registered map probe missing')
    candidate=godot_bin(godot)
    original=source_manifest(game)
    # Godot legitimately regenerates import/UID metadata only in the clone.
    immutable=lambda files:{k:v for k,v in files.items() if not k.endswith(('.import','.uid'))}
    with tempfile.TemporaryDirectory(prefix='camera-map-probe-') as temp:
        clone=Path(temp)/'game'
        shutil.copytree(game,clone,symlinks=True,ignore=shutil.ignore_patterns(*PROBE_IGNORE))
        require(source_manifest(clone)==original and source_manifest(game)==original,'target source changed during snapshot')
        common=[candidate,'--headless','--audio-driver','Dummy','--path',str(clone)]
        try:
            imported=subprocess.run([*common,'--editor','--import'],capture_output=True,text=True,timeout=300)
            require(not probe_errors(imported),'fresh map import failed: '+(imported.stderr+imported.stdout)[-2000:])
            require(immutable(source_manifest(clone))==immutable(original),'fresh import changed map source bytes')
            process=subprocess.run([*common,'--script','res://GameplayCameraMapProbe.gd'],capture_output=True,text=True,timeout=180)
        except (OSError,subprocess.TimeoutExpired) as error:raise SceneError('actual map probe unavailable: '+str(error)) from error
        lines=[line.removeprefix('GAMEPLAY_MAP ') for line in process.stdout.splitlines() if line.startswith('GAMEPLAY_MAP ')]
        require(not probe_errors(process) and len(lines)==1,'actual map probe failed: '+(process.stderr+process.stdout)[-2000:])
        receipt=decode(lines[0].encode())
        require(receipt=={'map_id':map_id,'map_revision':revision},'actual target game map revision mismatch')
        require(immutable(source_manifest(clone))==immutable(original),'map probe changed source bytes')
        require(source_manifest(game)==original,'target source changed during map verification')
    return receipt

def apply(bundle,game,map_id,revision,lean=None,godot=None,profile='portable'):
    """Explicit writeback of exactly three files to a selected real game directory."""
    require(profile=='portable','unknown writeback profile')
    files=verify(bundle,map_id,revision,lean); game=Path(game).resolve()
    require((game/'project.godot').is_file(),'not a Godot game directory')
    require(all((game/name).is_file() for name in ('GameplayCameraMapProbe.gd','GameplayCameraRegions.gd','GameplayCameraComposition.gd')),'portable adapter/runtime must be installed by the game author')
    probe_game(game,map_id,revision,godot)
    camera=game/'camera';dest=camera/'gameplay';require(not camera.is_symlink() and not dest.is_symlink(),'refuse symlink')
    require(not dest.exists() or (dest.is_dir() and set(p.name for p in dest.iterdir())==set(files) and all(p.is_file() and not p.is_symlink() for p in dest.iterdir())), 'existing gameplay directory has unknown files')
    camera.mkdir(exist_ok=True); backup=None
    with tempfile.TemporaryDirectory(prefix='.gameplay-apply-',dir=camera) as d:
        stage=Path(d)/'bundle';stage.mkdir()
        for n,b in files.items():(stage/n).write_bytes(b)
        if dest.exists():
            backup=camera/f'gameplay-backup-{time.time_ns()}';dest.rename(backup)
        try:stage.rename(dest)
        except Exception:
            if backup is not None and not dest.exists():backup.rename(dest)
            raise
    return {'output':str(dest),'backup':str(backup) if backup else None}

def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--lean');p.add_argument('--godot');sub=p.add_subparsers(dest='op',required=True)
    for name in ('export','verify','apply'):
        s=sub.add_parser(name);s.add_argument('bundle' if name!='export' else 'source',type=Path)
        if name=='export':s.add_argument('output',type=Path)
        if name=='apply':
            s.add_argument('game',type=Path);s.add_argument('--profile',choices=['portable'],default='portable',help='portable requires a trusted, installed map probe and game-side core')
        s.add_argument('--map-id',required=True);s.add_argument('--map-revision',required=True)
    c=sub.add_parser('compile');c.add_argument('scene',type=Path);c.add_argument('trigger',type=Path);c.add_argument('tracking',type=Path);c.add_argument('output',type=Path);c.add_argument('--map-id',required=True);c.add_argument('--map-revision',required=True);c.add_argument('--lanes',type=Path);c.add_argument('--runtime',type=Path)
    a=p.parse_args(); args=(a.map_id,a.map_revision,a.lean)
    try:
        if a.op=='compile':result=compile_editor(a.scene,a.trigger,a.tracking,a.output,*args,godot=a.godot,runtime=a.runtime,lanes=a.lanes)
        elif a.op=='export':result={'output':str(export(a.source,a.output,*args))}
        elif a.op=='verify':result={'gameplay_sha256':digest(verify(a.bundle,*args)['gameplay.json'])}
        else:result=apply(a.bundle,a.game,*args,godot=a.godot,profile=a.profile)
        print(json.dumps({'ok':True,**result}));return 0
    except (SceneError,OSError,ValueError,KeyError,TypeError) as e:print(json.dumps({'ok':False,'error':str(e)}));return 1
if __name__=='__main__':raise SystemExit(main())
