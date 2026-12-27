extends SceneTree
const D = preload("res://editor/Document.gd")
var failures := 0
var checks := 0
class FakeMap extends Node3D:
	func target_at(flat: Vector2) -> Dictionary:
		return {"ok": flat.x < 100, "point": Vector3(flat.x, 1, flat.y)}
	func ground_at(flat: Vector2) -> Dictionary:
		return {"ok": flat.x < 100, "point": Vector3(flat.x, 0, flat.y)}
	func validate(eye: Vector3, subject: Vector3, fov: float, gaze: Vector3) -> Dictionary:
		return {"ok": eye.x < 100 and subject.y == 1 and fov >= 15 and gaze != eye, "reason": "fake geometry fixture"}
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)
func fixture(version := 2) -> Dictionary:
	return {"schema": "camera-cut-editor/%d" % version, "map_id": "m", "map_revision": "r", "targets": [{"id":"t1", "point":[0,1,0], "direction":[0,-1]}], "cuts":[{"id":"c1", "target_id":"t1", "camera":[0,3,-4], "look_at":[0,1,0], "duration":2, "fov":50, "preset":"center"}], "actors":[]}
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var map := FakeMap.new()
	root.add_child(map)
	var doc := D.new("m", "r")
	check(doc.data.schema == "camera-cut-editor/2" and doc.data.actors.is_empty(), "new V2 document")
	var v1 := fixture(1)
	v1.erase("actors")
	check(doc.replace(v1, map).is_empty() and doc.data.schema == D.SCHEMA and doc.data.actors.is_empty(), "transactional V1 migration")
	var v2 := fixture()
	v2.cuts[0].look_at = [1,1,0]
	v2.actors = [{"id":"a1", "point":[1,0,1], "height":1.65, "elevation":0.3, "color":"#E57B7B"}]
	check(D.structure(v2).is_empty(), "V2 subject distinct optical gaze")
	check(doc.replace(v2, map).is_empty() and doc.data.actors.size() == 1, "actor support validated and imported")
	check(doc.subject_for(doc.data.cuts[0]) == Vector3(0,1,0), "physical subject lookup")
	var before := doc.data.duplicate(true)
	var broken := v2.duplicate(true)
	broken.actors[0].point = [101,0,1]
	check(not doc.replace(broken, map).is_empty() and doc.data == before, "bad real support leaves state unchanged")
	broken = v2.duplicate(true)
	broken.cuts[0].camera = [101,3,-4]
	check(not doc.replace(broken, map).is_empty() and doc.data == before, "bad camera leaves actors and cuts unchanged")
	for mode in ["schema", "missing_actors", "actor_duplicate", "actor_color", "actor_height", "actor_elevation", "zero_gaze", "whitespace_id", "control_id", "nonfinite", "zero_duration", "duplicate_target", "reference"]:
		broken = v2.duplicate(true)
		match mode:
			"schema": broken.schema = "unknown/99"
			"missing_actors": broken.erase("actors")
			"actor_duplicate": broken.actors.append(broken.actors[0].duplicate())
			"actor_color": broken.actors[0].color = "#GG0000"
			"actor_height": broken.actors[0].height = 0.49
			"actor_elevation": broken.actors[0].elevation = -0.1
			"zero_gaze": broken.cuts[0].look_at = broken.cuts[0].camera.duplicate()
			"whitespace_id": broken.targets[0].id = "  "
			"control_id": broken.targets[0].id = "t\n1"
			"nonfinite": broken.actors[0].point[0] = INF
			"zero_duration": broken.cuts[0].duration = 0
			"duplicate_target": broken.targets.append(broken.targets[0].duplicate())
			"reference": broken.cuts[0].target_id = "absent"
		check(not D.structure(broken).is_empty(), "reject " + mode)
	var mismatch := fixture(1)
	mismatch.cuts[0].look_at = [1,1,0]
	check(not D.structure(mismatch).is_empty(), "V1 still requires look_at == target")
	var saved := "res://../artifacts/stage2/document-roundtrip.json"
	check(doc.save_file(saved).is_empty(), "V2 save")
	var loaded := D.new("m", "r")
	var load_error := loaded.load_file(saved, map)
	check(load_error.is_empty(), "V2 load: " + load_error)
	if load_error.is_empty():
		check(loaded.subject_for(loaded.data.cuts[0]) == doc.subject_for(doc.data.cuts[0]) and D.C.vector3(loaded.data.cuts[0].look_at) == D.C.vector3(doc.data.cuts[0].look_at), "V2 physical target and optical gaze roundtrip")
		check(loaded.data.actors.size() == 1 and loaded.data.actors[0].id == doc.data.actors[0].id and loaded.data.actors[0].color == doc.data.actors[0].color and is_equal_approx(loaded.data.actors[0].height, doc.data.actors[0].height) and is_equal_approx(loaded.data.actors[0].elevation, doc.data.actors[0].elevation) and D.C.vector3(loaded.data.actors[0].point) == D.C.vector3(doc.data.actors[0].point), "V2 actor values roundtrip")
	print(JSON.stringify({"suite":"DocumentStructureV2", "checks":checks, "failures":failures}))
	quit(1 if failures else 0)
