extends Node
## Game-side static scene contract. Bind the trusted real map adapter and a Camera3D.
## Camera must live in a shared-map 16:9 viewport (for example a 640x360
## SubViewport); letterbox that viewport in the host without changing its aspect.
## No root-window changes, dependency on Main, or camera interpolation.
const Document = preload("res://editor/Document.gd")
const Actors = preload("res://editor/ActorLayout.gd")
const C = preload("res://editor/Candidates.gd")
const TICKET_SCHEMA := "kamito-scene-verification/1"
const HELPER_SHA256 := "5cbdaa95a8808f701ba64dd9275346ac06ad47f9e3c217ba73942a07fd34d8da"
signal cut_started(index: int, cut_id: String)
signal finished
var adapter: Node3D
var camera: Camera3D
var actors: Node3D
var document: RefCounted
var playing := false
var index := -1
var remaining := 0.0
var verified_sha256 := ""
var last_error := ""
var _verified_document := ""
var _verified_actors := ""

func bind(map_adapter: Node3D, playback_camera: Camera3D) -> String:
	stop()
	index = -1
	remaining = 0
	verified_sha256 = ""
	_verified_document = ""
	_verified_actors = ""
	adapter = map_adapter
	camera = playback_camera
	if is_instance_valid(actors):
		actors.queue_free()
	actors = Actors.new()
	add_child(actors)
	actors.bind_adapter(adapter)
	document = Document.new(adapter.MAP_ID, adapter.revision)
	last_error = frame_error()
	return last_error

func frame_error() -> String:
	if not is_instance_valid(camera) or not camera.is_inside_tree():
		return "Playback camera must be inside a viewport"
	var frame := camera.get_viewport().get_visible_rect().size
	if frame.x <= 0 or frame.y <= 0 or absf(frame.x / frame.y - 16.0 / 9.0) > 0.00001:
		return "Reviewed composition requires a 16:9 camera viewport"
	if camera.get_world_3d() != adapter.get_world_3d():
		return "Playback camera viewport must share the validated map World3D"
	return ""

## Blocking local Lean verification; a host UI should display an explicit checking state.
## No shell command interpretation. stderr is captured separately from JSON stdout.
func verify_and_load(directory: String, python := "python3", lean := "") -> String:
	if not is_instance_valid(adapter) or not is_instance_valid(camera):
		return "Playback adapter and camera are not bound"
	var frame_problem := frame_error()
	if not frame_problem.is_empty(): return frame_problem
	var bridge := ProjectSettings.globalize_path("res://tools/runtime_bridge.py")
	var helper := ProjectSettings.globalize_path("res://tools/export_scene.py")
	if not FileAccess.file_exists(bridge) or not FileAccess.file_exists(helper):
		return "Local verification helper is missing; run tools/setup.py"
	var args := PackedStringArray([bridge, "--helper", helper, "--helper-sha256", HELPER_SHA256])
	if not lean.is_empty():
		args.append_array(PackedStringArray(["--lean", lean]))
	args.append_array(PackedStringArray(["verify", ProjectSettings.globalize_path(directory), "--map-id", adapter.MAP_ID, "--map-revision", adapter.revision]))
	var output: Array = []
	var code := OS.execute(python, args, output, false)
	if code != 0 or output.is_empty():
		return "Lean bundle verification failed (exit %d)" % code
	var ticket: Variant = JSON.parse_string(output[0])
	if not ticket is Dictionary:
		return "Verification helper returned an invalid ticket"
	return load_verified_bundle(directory, ticket, str(ticket.get("scene_sha256", "")))

## expected_sha must come from the trusted bridge result, never from unverified JSON.
## This entry supports a host that already ran Lean off its UI thread.
func load_verified_bundle(directory: String, ticket: Dictionary, expected_sha: String) -> String:
	if not is_instance_valid(adapter) or not is_instance_valid(camera):
		return "Playback adapter and camera are not bound"
	var frame_problem := frame_error()
	if not frame_problem.is_empty(): return frame_problem
	if ticket.get("schema") != TICKET_SCHEMA or ticket.get("verified") != true or ticket.get("helper_sha256") != HELPER_SHA256:
		return "Missing trusted verification receipt"
	if ticket.get("map_id") != adapter.MAP_ID or ticket.get("map_revision") != adapter.revision:
		return "Verification receipt map binding differs"
	if expected_sha.length() != 64 or ticket.get("scene_sha256") != expected_sha:
		return "Expected scene SHA256 differs"
	var scene_path := directory.path_join("scene.json")
	for pair in [["scene.json", "scene_sha256"], ["Scene.lean", "lean_sha256"], ["manifest.json", "manifest_sha256"]]:
		var path: String = directory.path_join(pair[0])
		if not FileAccess.file_exists(path) or FileAccess.get_sha256(path) != ticket.get(pair[1], ""):
			return "Verified bundle bytes changed: " + pair[0]
	var file := FileAccess.open(scene_path, FileAccess.READ)
	if file == null or file.get_length() > 4000000:
		return "Scene is missing or oversized"
	var bytes := file.get_buffer(file.get_length())
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(bytes)
	if digest.finish().hex_encode() != expected_sha:
		return "Scene changed while reading"
	var value: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	var replacement = Document.new(adapter.MAP_ID, adapter.revision)
	var error: String = replacement.replace(value, adapter)
	if not error.is_empty():
		return "Real map validation rejected scene: " + error
	# ActorLayout validates every actor before replacing any current proxy.
	if not actors.replace(replacement.data.get("actors", [])):
		return "Real map validation rejected actor layout"
	stop()
	document = replacement
	verified_sha256 = expected_sha
	_verified_document = JSON.stringify(document.data)
	_verified_actors = actors.revision_key()
	index = -1
	last_error = ""
	return ""

func play() -> bool:
	if document == null or document.data.cuts.is_empty() or not unchanged():
		return false
	playing = true
	index = 0
	remaining = float(document.data.cuts[0].duration)
	return apply_cut(index)

func stop() -> void:
	playing = false

func unchanged() -> bool:
	return not verified_sha256.is_empty() and JSON.stringify(document.data) == _verified_document and actors.revision_key() == _verified_actors

func apply_cut(at: int) -> bool:
	if document == null or at < 0 or at >= document.data.cuts.size() or not unchanged():
		last_error = "Verified scene state changed; reimport the bundle"
		stop()
		return false
	var frame_problem := frame_error()
	if not frame_problem.is_empty():
		last_error = frame_problem
		stop()
		return false
	var cut: Dictionary = document.data.cuts[at]
	var target := Vector3.ZERO
	for entry in document.data.targets:
		if entry.id == cut.target_id:
			target = C.vector3(entry.point)
			break
	var verdict: Dictionary = adapter.validate(C.vector3(cut.camera), target, cut.fov, C.vector3(cut.look_at), camera.get_viewport().get_visible_rect().size.aspect())
	if not verdict.ok:
		last_error = verdict.reason
		stop()
		return false
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.near = 0.15
	camera.far = 250
	camera.global_position = C.vector3(cut.camera)
	camera.look_at(C.vector3(cut.look_at), Vector3.UP)
	camera.fov = float(cut.fov)
	camera.h_offset = 0
	camera.v_offset = 0
	camera.frustum_offset = Vector2.ZERO
	camera.current = true
	cut_started.emit(at, cut.id)
	return true

func _process(delta: float) -> void:
	advance(delta)

func advance(delta: float) -> void:
	if not playing or not is_finite(delta) or delta < 0:
		return
	var frame_problem := frame_error()
	if not frame_problem.is_empty():
		last_error = frame_problem
		stop()
		return
	remaining -= delta
	while playing and remaining <= 0:
		index += 1
		if index >= document.data.cuts.size():
			stop()
			finished.emit()
			break
		remaining += float(document.data.cuts[index].duration)
		if not apply_cut(index):
			break
