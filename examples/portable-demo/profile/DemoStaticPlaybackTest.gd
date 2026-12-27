extends SceneTree
const Playback = preload("res://editor/GamePlayback.gd")
const C = preload("res://editor/Candidates.gd")
var failures := 0
var checks := 0
func _initialize(): call_deferred("run")
func ck(ok: bool, label: String):
 checks += 1
 print(("PASS " if ok else "FAIL ") + label)
 if not ok: failures += 1
func done():
 print("DEMO_STATIC_PLAYBACK %d checks %d failures" % [checks, failures])
 quit(1 if failures else 0)
func pose_matches(cam: Camera3D, cut: Dictionary) -> bool:
 var expected := (C.vector3(cut.look_at) - C.vector3(cut.camera)).normalized()
 return cam.global_position.distance_to(C.vector3(cut.camera)) < 0.001 and (-cam.global_basis.z).distance_to(expected) < 0.001 and absf(cam.fov - float(cut.fov)) < 0.001
func run():
 var ui = load("res://editor/Editor.tscn").instantiate()
 root.add_child(ui); root.size = Vector2i(1180, 850)
 for i in 500:
  if ui.status != null and ui.status.text.contains("俯瞰図"): break
  await process_frame
 await physics_frame; await physics_frame
 ck(ui.adapter.MAP_ID == "example/primitive-courtyard", "actual neutral demo editor")
 ui.mark_target(Vector2(-1.5, 12), Vector2(0, 1))
 var chosen := -1
 for i in ui.candidate_rows.size():
  var candidate: Dictionary = ui.candidate_rows[i].candidate
  if candidate.ok and candidate.id.ends_with("_2_1_0"): chosen = i; break
 ck(chosen >= 0, "first real camera candidate")
 if chosen < 0: done(); return
 ui.choose_candidate(chosen); ui.adopt_selected(); ui.change_duration(0.5)
 ck(ui.document.data.cuts.size() == 1, "first camera cut adopted")
 if ui.document.data.cuts.size() != 1: done(); return
 var first := C.vector3(ui.document.data.cuts[0].camera)
 chosen = -1
 for i in ui.candidate_rows.size():
  var candidate: Dictionary = ui.candidate_rows[i].candidate
  if candidate.ok and C.vector3(candidate.camera).distance_to(first) > 1.: chosen = i; break
 ck(chosen >= 0, "second distinct real camera candidate")
 if chosen < 0: done(); return
 ui.choose_candidate(chosen); ui.adopt_selected(); ui.change_duration(0.75)
 ck(ui.document.data.cuts.size() == 2, "second camera cut adopted")
 if ui.document.data.cuts.size() != 2: done(); return
 ck(ui.export_to_game(OS.get_environment("DEMO_OUT")), "actual static cinematic export starts")
 while ui.export_thread != null: await process_frame
 var bundle: String = ui.export_destination
 ck(FileAccess.file_exists(bundle.path_join("manifest.json")), "actual Lean-verified static bundle exists")
 var viewport := SubViewport.new()
 viewport.size = Vector2i(640, 360)
 viewport.world_3d = ui.adapter.get_world_3d()
 root.add_child(viewport)
 var camera := Camera3D.new(); viewport.add_child(camera)
 var playback := Playback.new(); root.add_child(playback)
 ck(playback.bind(ui.adapter, camera).is_empty(), "separate playback camera bound to real map in 16:9 viewport")
 playback.set_process(false)
 var err := playback.verify_and_load(bundle, "python3", OS.get_environment("LEAN_BIN"))
 ck(err.is_empty(), "trusted helper verifies and loads actual exported bytes: " + err)
 if not err.is_empty(): done(); return
 ck(playback.document.data.cuts.size() == 2, "both verified cuts loaded")
 ck(playback.play() and pose_matches(camera, playback.document.data.cuts[0]), "first cut position/gaze/FOV applied")
 playback.advance(0.25)
 ck(playback.playing and playback.index == 0, "first cut retains authored duration")
 playback.advance(0.30)
 ck(playback.playing and playback.index == 1 and pose_matches(camera, playback.document.data.cuts[1]), "second cut switches to verified position/gaze/FOV")
 playback.advance(0.8)
 ck(not playback.playing, "playback finishes after ordered authored cuts")
 var sha := playback.verified_sha256
 var path := bundle.path_join("Scene.lean")
 var original := FileAccess.get_file_as_bytes(path)
 var f := FileAccess.open(path, FileAccess.WRITE)
 f.store_buffer(original); f.store_string("\n-- tampered\n"); f.close()
 ck(not playback.verify_and_load(bundle, "python3", OS.get_environment("LEAN_BIN")).is_empty(), "modified Lean bundle rejected")
 ck(playback.verified_sha256 == sha and playback.unchanged(), "tampered load leaves prior verified memory intact")
 f = FileAccess.open(path, FileAccess.WRITE); f.store_buffer(original); f.close()
 ck(playback.verify_and_load(bundle, "python3", OS.get_environment("LEAN_BIN")).is_empty(), "restored bundle verified again")
 done()
