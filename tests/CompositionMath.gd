extends SceneTree
const C = preload("res://editor/Composition.gd")
const FRAME := Vector2(640, 360)
var checked := 0
var failed := 0

func _initialize() -> void:
	call_deferred("run_checks")

func check(condition: bool, description: String) -> void:
	checked += 1
	if not condition:
		failed += 1
		printerr("FAIL: " + description)

func run_checks() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(FRAME)
	root.add_child(viewport)
	var camera := Camera3D.new()
	camera.current = true
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.near = 0.15
	viewport.add_child(camera)
	await process_frame
	var subject := Vector3(4.0, 1.0, -2.0)
	var offsets: Array[Vector3] = [
		Vector3(0, 0, 6), Vector3(6, 0, 0), Vector3(0, 0, -6), Vector3(-6, 0, 0),
		Vector3(0, 3, 6), Vector3(6, -1, 0), Vector3(3, 2, 5), Vector3(-4, 4, -5)]
	var anchors: Array[Vector2] = [
		Vector2(0.5, 0.5), Vector2(1.0/3.0, 0.5), Vector2(2.0/3.0, 0.5),
		Vector2(1.0/3.0, 1.0/3.0), Vector2(2.0/3.0, 2.0/3.0)]
	for offset in offsets:
		var eye := subject + offset
		for fov: float in [15.0, 50.0, 100.0]:
			for anchor in anchors:
				var result := C.solve(eye, subject, fov, anchor)
				check(result.ok, "solvable: %s %.1f %s %s" % [offset, fov, anchor, result.get("reason")])
				if not result.ok:
					continue
				camera.position = eye
				camera.fov = fov
				camera.look_at(result.look_at, Vector3.UP)
				var actual := camera.unproject_position(subject)
				check(actual.distance_to(anchor * FRAME) <= 0.5, "projected pixel %s vs %s" % [actual, anchor * FRAME])
				check(camera.position.distance_to(eye) < 0.00001, "unchanged eye")
				check(absf(camera.global_transform.basis.x.y) < 0.00001, "zero roll")
				check(not camera.is_position_behind(subject), "in front")
	var eye := subject + Vector3(0, 1, 6)
	var base := C.solve(eye, subject, 50.0)
	var adjusted := C.adjust(eye, base.look_at, 5, 3)
	check(adjusted.ok, "manual adjustment")
	if adjusted.ok:
		camera.position = eye
		camera.fov = 50.0
		camera.look_at(adjusted.look_at, Vector3.UP)
		var moved := camera.unproject_position(subject)
		check(moved.x < FRAME.x * 0.5 and moved.y > FRAME.y * 0.5, "positive yaw/pitch moves subject left/down")
	var reset := C.adjust(eye, base.look_at, 0, 0)
	check(reset.ok and reset.look_at.distance_to(base.look_at) < 0.00001, "zero adjustment")
	check(not C.solve(eye, eye, 50.0).ok, "coincident")
	check(not C.solve(eye, eye + Vector3.UP, 50.0).ok, "vertical")
	check(not C.solve(eye, subject, 120.0).ok, "invalid fov")
	check(not C.solve(eye, subject, 50.0, Vector2(-0.1, 0.5)).ok, "invalid uv")
	check(not C.solve(eye, subject, 50.0, Vector2(0.5, 0.5), 0.0).ok, "invalid aspect")
	check(not C.adjust(eye, base.look_at, 0, 90).ok, "impossible pitch")
	print("COMPOSITION_MATH %d checks, %d failures" % [checked, failed])
	quit(0 if failed == 0 else 1)
