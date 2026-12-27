extends SceneTree
const Layout = preload("res://editor/ActorLayout.gd")
var failures := 0
var checks := 0
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL actor_layout ", label)
func run() -> void:
	var layout := Layout.new()
	root.add_child(layout)
	layout.ground_resolver = func(p: Vector2) -> Dictionary:
		return {"ok": p.length() < 12, "point": Vector3(p.x, p.x * 0.1, p.y)}
	var a := layout.add_actor(Vector2.ZERO, 1.65)
	var b := layout.add_actor(Vector2(1, 0), 1.8)
	check(a.id == "a1" and b.id == "a2" and a.color != b.color, "defaults and unique colors")
	check(layout.get_child_count() == 2, "two scene sprites")
	var sprite := layout.get_node("Actor_a1") as Sprite3D
	check(sprite.billboard == BaseMaterial3D.BILLBOARD_FIXED_Y and not sprite.no_depth_test and sprite.alpha_cut == SpriteBase3D.ALPHA_CUT_DISCARD, "depth tested fixed-y billboard")
	check(sprite.texture == (layout.get_node("Actor_a2") as Sprite3D).texture, "shared mask texture")
	check(is_equal_approx(sprite.global_position.y, 0.825), "feet at ground")
	var before := layout.revision_key()
	check(layout.move_actor(a.id, Vector2(2, 0)), "move actor")
	check(is_equal_approx(layout.get_actor(a.id).point[1], 0.2) and is_equal_approx(sprite.global_position.y, 1.025), "ground height snapped")
	check(before != layout.revision_key(), "move invalidates render cache")
	check(not layout.move_actor(a.id, Vector2(100, 100)), "reject invalid terrain")
	check(not layout.set_actor_height(a.id, 10) and not layout.set_actor_color(a.id, "bad"), "reject invalid actor edits")
	check(layout.set_actor_height(a.id, 1.5) and layout.set_actor_color(a.id, "#123abc"), "valid actor edits")
	check(layout.get_actor(a.id).color == "#123ABC", "normalized color")
	var snapshot := layout.snapshot()
	var json: Variant = JSON.parse_string(JSON.stringify(snapshot))
	check(layout.replace(json), "JSON roundtrip")
	var rev := layout.revision_key()
	var duplicate: Array = snapshot.duplicate(true)
	duplicate.append(snapshot[0].duplicate(true))
	check(not layout.replace(duplicate) and layout.revision_key() == rev, "duplicate rejected atomically")
	var displaced: Array = snapshot.duplicate(true)
	displaced[0].point[1] += 2
	check(not layout.replace(displaced) and layout.revision_key() == rev, "floating placement rejected atomically")
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0, 1, 7)
	camera.look_at(Vector3(0, 1, 0), Vector3.UP)
	camera.current = true
	check(layout.move_actor(a.id, Vector2.ZERO) and layout.move_actor(b.id, Vector2(0, -1)), "place aligned")
	var bounds := layout.screen_bounds(a.id, camera)
	check(bounds.ok and bounds.rect.get_area() > 0, "camera projected rectangle")
	var common := layout.overlap(a.id, b.id, camera)
	check(common.ok and common.area > 0 and common.fraction > 0.5, "screen silhouette overlap")
	check(layout.move_actor(b.id, Vector2(5, -1)) and layout.overlap(a.id, b.id, camera).area == 0, "separated overlap")
	var previous := layout.revision_key()
	var old_foot: Array = layout.get_actor(a.id).point
	check(layout.nudge_in_camera(a.id, camera, 0.5, 0.6, 0.25), "camera relative nudge")
	var moved := layout.get_actor(a.id)
	check(is_equal_approx(moved.point[0], old_foot[0] + 0.5) and is_equal_approx(moved.point[2], old_foot[2] - 0.6) and is_equal_approx(moved.point[1], moved.point[0] * 0.1), "camera movement syncs world map")
	check(is_equal_approx(moved.elevation, 0.25) and layout.revision_key() != previous, "vertical offset and cache invalidation")
	check(layout.replace(JSON.parse_string(JSON.stringify(layout.snapshot()))) and is_equal_approx(layout.get_actor(a.id).elevation, 0.25), "elevation roundtrip")
	var invalid_rev := layout.revision_key()
	check(not layout.nudge_in_camera(a.id, camera, 30, 0, 0) and layout.revision_key() == invalid_rev, "unsupported nudge is atomic")
	check(not layout.nudge_in_camera(a.id, camera, 0, 0, -10) and layout.revision_key() == invalid_rev, "underground nudge rejected")
	check(layout.move_actor(a.id, Vector2(0, 0)) and is_equal_approx(layout.get_actor(a.id).elevation, 0.25), "map dragging preserves vertical offset")
	check(layout.remove_actor(a.id) and layout.get_actor(a.id).is_empty(), "delete")
	check(layout.add_actor(Vector2.ZERO).id == "a3", "no ID reuse")
	print("ACTOR_LAYOUT ", checks - failures, "/", checks, " passed")
	quit(0 if failures == 0 else 1)
