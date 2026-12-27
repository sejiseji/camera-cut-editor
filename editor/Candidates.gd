extends RefCounted
## A finite, ordinary preset grid. Direction is the direction of viewing,
## so the camera stands BEHIND the target relative to the dragged arrow.
static func generate(adapter: Node3D, target: Dictionary) -> Array:
	var results: Array = []
	var aim := vector3(target.point)
	var forward := Vector3(float(target.direction[0]), 0, float(target.direction[1])).normalized()
	var focus_only:bool=target.get("focus_only",false)
	var directions:Array=[{"yaw":-20,"label":"-20°","id":"-20"},{"yaw":0,"label":"+0°","id":"0"},{"yaw":20,"label":"+20°","id":"20"}]
	if focus_only:
		directions=[{"yaw":0,"label":"北向き","id":"fN"},{"yaw":-90,"label":"東向き","id":"fE"},{"yaw":180,"label":"南向き","id":"fS"},{"yaw":90,"label":"西向き","id":"fW"}]
	for scale in 3:
		for high in 2:
			for heading in directions:
				var yaw:int=heading.yaw
				var distance: float = [3.0, 5.5, 8.0][scale]
				var height: float = [1.8, 3.8][high]
				var fov: float = [55.0, 50.0, 45.0][scale]
				var offset := -forward.rotated(Vector3.UP, deg_to_rad(yaw)) * distance
				var ground: Dictionary = adapter.ground_at(Vector2(aim.x + offset.x, aim.z + offset.z))
				var eye := Vector3(aim.x + offset.x, aim.y + height, aim.z + offset.z)
				if ground.ok:
					eye.y = ground.point.y + height
				var verdict: Dictionary = adapter.validate(eye, aim, fov)
				var key := "%s_%d_%d_%s" % [target.id, scale, high, heading.id]
				results.append({"id": key, "target_id": target.id, "camera": array3(eye), "look_at": target.point.duplicate(), "fov": fov, "duration": 2.0, "preset": "%s / %s / %s" % [["近景", "中景", "遠景"][scale], ["低", "高"][high], heading.label], "ok": verdict.ok, "reason": verdict.reason})
	return results

## Compass labels are legacy metadata, not world orientation. Preserve saved
## preset strings and candidate IDs while presenting direction-neutral names.
static func display_name(value: String) -> String:
	for suffix in ["北向き", "東向き", "南向き", "西向き", "North", "East", "South", "West"]:
		if value.ends_with(" / " + suffix):
			return value.trim_suffix(" / " + suffix)
	return value

static func vector3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))

static func array3(v: Vector3) -> Array:
	return [v.x, v.y, v.z]
