#!/usr/bin/env python3
"""Test the bundled source-only demo in a new disposable directory, without opening a window."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from export_gameplay import godot_bin

ROOT=Path(__file__).resolve().parents[1]
SUITES={
 "ActorLayoutTest":"ACTOR_LAYOUT","CompositionMath":"COMPOSITION_MATH",
 "DocumentStructure":"DocumentStructureV2","GroupShotMath":"GROUP_MATH",
 "MapCanvasZoomTest":"MAP_ZOOM_TESTS", "MapNavigationControlsTest":"MAP_NAV_CONTROLS ","MotionCurvesTest":"CURVE ",
 "MotionDwellMath":"DWELL_MATH_END","MotionHeightMath":"HEIGHT_MATH",
 "ShotClassificationMath":"SHOT_MATH","TriggerRegionsTest":"TRIGGER_REGIONS",
}
def run(args,cwd,env,marker=None):
    proc=subprocess.run(args,cwd=cwd,env=env,text=True,capture_output=True,timeout=300)
    log=proc.stdout+"\n"+proc.stderr
    if proc.returncode or "SCRIPT ERROR" in log or "\nERROR:" in "\n"+log or (marker and marker not in log):
        raise RuntimeError(f"command failed: {args}\n{log[-4000:]}")
    return log

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--godot");p.add_argument("--lean")
    p.add_argument("--intent-mutant",action="store_true",help="Optional negative control: compile a valid but unintended relative r1 and require real playback rejection")
    p.add_argument("--all-locales",action="store_true",help="Run first-use and motion in all six languages; require byte-identical verified exports")
    a=p.parse_args()
    godot=godot_bin(a.godot);env=os.environ.copy();env["CAMERA_EDITOR_TEST_LOCALE"]="ja"
    if a.lean:env["LEAN_BIN"]=a.lean
    with tempfile.TemporaryDirectory(prefix="camera-editor-demo-test-") as temp:
        stage=Path(temp)/"source";stage.mkdir()
        for name in ("examples","editor","runtime_kit","tools","tests"):
            shutil.copytree(ROOT/name,stage/name,ignore=shutil.ignore_patterns("__pycache__","*.pyc",".godot","*.uid"))
        (stage/"artifacts/stage2").mkdir(parents=True)
        run([sys.executable,"tools/setup.py","--sample"],stage,env)
        runtime=stage/"runtime";common=[godot,"--headless","--audio-driver","Dummy","--path",str(runtime)]
        run([*common,"--editor","--import"],stage,env)
        for name,marker in SUITES.items():
            run([*common,"--script",f"res://tests/{name}.gd"],stage,env,marker)
            print("PASS",name,flush=True)
        run([sys.executable,"-m","unittest","discover","-s","tests","-p","test_*.py"],stage,env)
        print("PASS Python unit tests",flush=True)
        cmd=Path(temp)/"commands.json"
        cmd.write_text(json.dumps({"schema":"kamito-cut-commands/1","commands":[
            {"op":"map.info"},
            {"op":"target.add","point":[-1.5,12],"direction":[0,1],"as":"focus"},
            {"op":"candidate.list","target":"$focus"},
            {"op":"cut.add","target":"$focus","candidate":"first-valid","as":"cut"},
            {"op":"cut.duration","cut":"$cut","seconds":1.5}
        ]}))
        clip=Path(temp)/"command-scene.json"
        response=json.loads(run([sys.executable,"tools/cutctl.py",str(cmd),"--godot",godot,"--output",str(clip)],stage,env))
        if not response.get("ok") or not clip.is_file() or len(response["scene"]["cuts"])!=1:
            raise RuntimeError("AI command batch did not produce the expected scene")
        info=response["results"][0]["value"]
        if info["map_id"]!="example/primitive-courtyard" or info["proxy_count"]!=5 or info["support_count"]!=1:
            raise RuntimeError("AI map metadata mismatch")
        print("PASS actual AI command batch",flush=True)
        out=Path(temp)/"out";out.mkdir();env["DEMO_OUT"]=str(out)
        run([*common,"--script","res://tests/ThumbnailCacheWorkerTest.gd"],stage,env,"THUMB_CACHE_WORKER failures=0")
        print("PASS bounded thumbnail cache writes",flush=True)
        run([*common,"--script","res://tests/GameplayCameraRegionParityTest.gd"],stage,env,"REGION_PARITY samples=2412 failures=0")
        print("PASS region selector state parity",flush=True)
        run([*common,"--script","res://editor/DemoCapabilityVisibilityTest.gd"],stage,env,"CAPABILITY_VISIBILITY 6 checks 0 failures")
        print("PASS adapter capability visibility",flush=True)
        run([*common,"--script","res://editor/DemoMotionViewportTest.gd"],stage,env,"DEMO_MOTION_VIEWPORT ")
        print("PASS motion viewport scrolling and draft duration input",flush=True)
        visual_log=run([*common,"--script","res://editor/DemoVisualControlsTest.gd"],stage,env,"DEMO_VISUAL_CONTROLS ")
        print(visual_log.strip(),flush=True)
        run([*common,"--script","res://tests/VisualRegionUXTest.gd"],stage,env,"VISUAL_REGION_UX ")
        print("PASS actual map-first region and tracking pointer interaction",flush=True)
        run([*common,"--script","res://editor/DemoActorModeIsolationTest.gd"],stage,env,"INDEPENDENT 33 checks 0 failures")
        print("PASS actor tool mode isolated between tabs",flush=True)
        run([*common,"--script","res://tests/TwoPaneUXTest.gd"],stage,env,"TWO_PANE_UX 28 checks 0 failures")
        print("PASS actual two-pane mode, divider and search",flush=True)
        quiet_log=run([*common,"--script","res://tests/QuietEditorUXTest.gd"],stage,env,"QUIET_EDITOR_UX 24 checks 0 failures")
        print(quiet_log.strip(),flush=True)
        locale_log=run([*common,"--script","res://tests/LocalizationUITest.gd"],stage,env,"LOCALE_UI 103 checks 0 failures")
        print(locale_log.strip(),flush=True)
        badge_log=run([*common,"--script","res://tests/MotionKeyBadgeUXTest.gd"],stage,env,"MOTION_KEY_BADGES ")
        print(badge_log.strip(),flush=True)
        first_use=run([*common,"--script","res://tests/GameplayFirstUseTest.gd"],stage,env,"GAMEPLAY_FIRST_USE 35 checks 0 failures")
        print(first_use.strip(),flush=True)
        static_log=run([*common,"--script","res://editor/DemoStaticPlaybackTest.gd"],stage,env,"DEMO_STATIC_PLAYBACK ")
        print(static_log.strip(),flush=True)
        log=run([*common,"--script","res://editor/DemoEditorTest.gd"],stage,env,"DEMO_BUNDLE ")
        bundle=next(l.split(" ",1)[1] for l in log.splitlines() if l.startswith("DEMO_BUNDLE "))
        revision=next(l.split(" ",1)[1] for l in log.splitlines() if l.startswith("DEMO_MAP "))
        print("PASS actual editor export with Lean",flush=True)
        if a.all_locales:
            for language in ("en","zh_CN","pt_BR","es","ru"):
                language_out=out/language;language_out.mkdir()
                local_env={**env,"CAMERA_EDITOR_TEST_LOCALE":language,"DEMO_OUT":str(language_out)}
                run([*common,"--script","res://tests/GameplayFirstUseTest.gd"],stage,local_env,"GAMEPLAY_FIRST_USE 35 checks 0 failures")
                run([*common,"--script","res://editor/DemoMotionViewportTest.gd"],stage,local_env,"DEMO_MOTION_VIEWPORT checks=45 failures=0")
                local_log=run([*common,"--script","res://editor/DemoEditorTest.gd"],stage,local_env,"DEMO_BUNDLE ")
                local_bundle=Path(next(l.split(" ",1)[1] for l in local_log.splitlines() if l.startswith("DEMO_BUNDLE ")))
                for name in ("scene.json","triggers.json","tracking.json"):
                    if (out/name).read_bytes()!=(language_out/name).read_bytes():
                        raise RuntimeError(f"localized editing data changed: {language} {name}")
                for name in ("gameplay.json","Gameplay.lean","manifest.json"):
                    if (Path(bundle)/name).read_bytes()!=(local_bundle/name).read_bytes():
                        raise RuntimeError(f"localized export changed: {language} {name}")
                print(f"PASS {language}: gameplay 35/35, motion 45/45, all six export files byte-identical",flush=True)

        game=Path(temp)/"game"
        run([sys.executable,"examples/portable-demo/install_game.py",str(game)],stage,env)
        run([sys.executable,"tools/export_gameplay.py","--godot",godot,"apply",bundle,str(game),"--map-id","example/primitive-courtyard","--map-revision",revision,"--profile","portable"],stage,env)
        native=[godot,"--headless","--audio-driver","Dummy","--path",str(game)]
        run([*native,"--editor","--import"],stage,env)
        play=run([*native,"--script","res://DemoPlayTest.gd"],stage,env,"DEMO_PLAY")
        print(play.strip(),flush=True)
        if a.intent_mutant:
            # Change only r1's mode and its required baseline in the actual
            # editor export. The real map and Lean verifier must accept it.
            wrong_tracking=out/"tracking-wrong-mode.json"
            altered=json.loads((out/"tracking.json").read_text())
            row=next(r for r in altered["rules"] if r["region_id"]=="r1")
            if row["position"]!="fixed" or row["baseline"] is not None:
                raise RuntimeError("unexpected original intent in fixture")
            row["position"]="relative";row["baseline"]=[-1.5,12.0]
            wrong_tracking.write_text(json.dumps(altered,separators=(",",":")))
            wrong_bundle=out/"wrong-mode-verified"
            compiled=json.loads(run([sys.executable,"tools/export_gameplay.py","--godot",godot,"compile",str(out/"scene.json"),str(out/"triggers.json"),str(wrong_tracking),str(wrong_bundle),"--map-id","example/primitive-courtyard","--map-revision",revision,"--runtime",str(runtime)],stage,env))
            if not compiled.get("ok") or not all(r["valid"]>0 and r["not_walkable"]==0 for r in compiled["geometry_report"]["regions"]):
                raise RuntimeError("negative control failed the actual map compiler, not the behavioral oracle")
            wrong_game=Path(temp)/"wrong-mode-game"
            run([sys.executable,"examples/portable-demo/install_game.py",str(wrong_game)],stage,env)
            run([sys.executable,"tools/export_gameplay.py","--godot",godot,"apply",str(wrong_bundle),str(wrong_game),"--map-id","example/primitive-courtyard","--map-revision",revision,"--profile","portable"],stage,env)
            wrong_native=[godot,"--headless","--audio-driver","Dummy","--path",str(wrong_game)]
            run([*wrong_native,"--editor","--import"],stage,env)
            proc=subprocess.run([*wrong_native,"--script","res://DemoPlayTest.gd"],cwd=stage,env=env,text=True,capture_output=True,timeout=300)
            output=proc.stdout+"\n"+proc.stderr
            marks=[json.loads(l.removeprefix("DEMO_PLAY ")) for l in output.splitlines() if l.startswith("DEMO_PLAY ")]
            if proc.returncode!=1 or "SCRIPT ERROR" in output or "\nERROR:" in "\n"+output or len(marks)!=1:
                raise RuntimeError("negative control did not produce a genuine rejection: "+output[-4000:])
            report=marks[0]
            if report["pass"] or report["intent_match"] or report["intent_modes"]!={"r1":"relative","r2":"relative"} or report["bad"]<=0 or report["invalid"]!=0 or any(report["counts"].get(k,0)<=0 for k in ("r1","r2","existing")) or min(report["player_span_m"].values())<=1:
                raise RuntimeError("wrong mode did not exercise the intended real camera/region behavior: "+output[-4000:])
            print("PASS actual compiled+Lean verified wrong mode rejected by 600-tick intention gate",flush=True)
            print("INTENT_MUTANT "+json.dumps({"geometry":compiled["geometry_report"],"native":report},sort_keys=True),flush=True)
        print(json.dumps({"ok":True,"pure_suites":len(SUITES),"source_only":True,"actual_writeback":True}))
    return 0

if __name__=="__main__":
    sys.exit(main())
