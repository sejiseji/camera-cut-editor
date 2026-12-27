extends SceneTree
## Trusted operations only; launched headlessly by tools/cutctl.py.
## No user-supplied scripts, arbitrary file paths, or network actions.
const Adapter = preload("res://editor/MapAdapter.gd")
const Document = preload("res://editor/Document.gd")
const C = preload("res://editor/Candidates.gd")
const Composition = preload("res://editor/Composition.gd")
const Presets = preload("res://editor/CompositionPresets.gd")
const Actors = preload("res://editor/ActorLayout.gd")
const Thumbnails = preload("res://editor/Thumbnails.gd")
var adapter: Node3D
var doc: RefCounted
var actors: Node3D
var camera: Camera3D
var aliases: Dictionary = {}
var results: Array = []
var response_path := ""
var initial: Dictionary = {}

func _initialize() -> void:
	call_deferred("run")

func ok(value: Variant = {}) -> Dictionary:
	return {"ok": true, "value": value}

func reject(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}

func finish(result: Dictionary, code: int) -> void:
	var file := FileAccess.open(response_path, FileAccess.WRITE)
	if file == null:
		printerr("Unable to write command response")
		quit(2)
		return
	file.store_string(JSON.stringify(result, "", true, true))
	file.close()
	quit(code)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		printerr("Expected internal request and response paths")
		quit(2)
		return
	response_path = args[1]
	var file := FileAccess.open(args[0], FileAccess.READ)
	if file == null or file.get_length() > 8000000:
		finish({"ok": false, "error": "invalid internal request"}, 2)
		return
	var request: Variant = JSON.parse_string(file.get_as_text())
	if not request is Dictionary or not request.get("commands") is Array:
		finish({"ok": false, "error": "invalid internal request"}, 2)
		return
	root.disable_3d = true
	adapter = Adapter.new()
	root.add_child(adapter)
	await adapter.build()
	await physics_frame
	await physics_frame
	if request.has("expected_map_id") and (request.expected_map_id != adapter.MAP_ID or request.expected_map_revision != adapter.revision):
		finish({"ok": false, "error": "expected map revision or ID does not match real map", "map_id": adapter.MAP_ID, "map_revision": adapter.revision, "rolled_back": true}, 1)
		return
	doc = Document.new(adapter.MAP_ID, adapter.revision)
	actors = Actors.new()
	adapter.add_child(actors)
	actors.bind_adapter(adapter)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(640, 360)
	viewport.world_3d = adapter.get_world_3d()
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(viewport)
	camera = Camera3D.new()
	camera.near = 0.15
	camera.far = 250
	camera.current = true
	viewport.add_child(camera)
	if request.get("scene") != null:
		var error: String = doc.replace(request.scene, adapter)
		if not error.is_empty() or not actors.replace(doc.data.actors):
			finish({"ok": false, "error": "input scene rejected: " + error}, 1)
			return
	initial = {"map_id": adapter.MAP_ID, "map_revision": adapter.revision, "targets": doc.data.targets.size(), "cuts": doc.data.cuts.size(), "actors": actors.snapshot().size()}
	for i in request.commands.size():
		var command: Dictionary = request.commands[i]
		var answer := execute(command)
		if not answer.ok:
			finish({"ok": false, "failed_index": i, "op": command.op, "error": answer.reason, "results": results, "initial": initial, "rolled_back": true}, 1)
			return
		if command.has("as"):
			var alias_name: String = command["as"]
			if aliases.has(alias_name) or not answer.value is Dictionary or not answer.value.has("id"):
				finish({"ok": false, "failed_index": i, "op": command.op, "error": "invalid alias assignment", "results": results, "initial": initial, "rolled_back": true}, 1)
				return
			aliases[alias_name] = answer.value.id
		results.append({"index": i, "op": command.op, "value": answer.value})
	doc.data.actors = actors.snapshot()
	# Full pre-save gate on a fresh document/real geometry, independent of command dispatch.
	var gate := Document.new(adapter.MAP_ID, adapter.revision)
	var final_error: String = gate.replace(doc.data, adapter)
	if not final_error.is_empty():
		finish({"ok": false, "error": "final geometry gate: " + final_error, "results": results, "initial": initial, "rolled_back": true}, 1)
		return
	finish({"ok": true, "map_id": adapter.MAP_ID, "map_revision": adapter.revision,
		"initial": initial, "results": results, "aliases": aliases, "scene": gate.data,
		"validation": "Geometry, support and camera frustum checked; no image rendered; actor silhouette visibility not certified"}, 0)

func identifier(value: String) -> String:
	return str(aliases.get(value.substr(1), "")) if value.begins_with("$") else value

func flat(value: Array) -> Vector2:
	return Vector2(float(value[0]), float(value[1]))

func find_index(rows: Array, id: String) -> int:
	for i in rows.size():
		if rows[i].id == id: return i
	return -1

func target(value: String) -> Dictionary:
	var index := find_index(doc.data.targets, identifier(value))
	return {} if index < 0 else doc.data.targets[index]

func cut_index(value: String) -> int:
	return find_index(doc.data.cuts, identifier(value))

func execute(cmd: Dictionary) -> Dictionary:
	match cmd.op:
		"map.info":
			return ok({"map_id": adapter.MAP_ID, "map_revision": adapter.revision, "proxy_count": adapter.proxy_count, "support_count": adapter.support_count, "frame": [640,360]})
		"composition.list":
			return ok(Presets.all())
		"scene.inspect":
			var snapshot: Dictionary = doc.data.duplicate(true)
			snapshot.actors = actors.snapshot()
			return ok(snapshot)
		"target.add":
			var place: Dictionary = adapter.target_at(flat(cmd.point))
			if not place.ok: return reject(place.reason)
			return ok(doc.mark(place.point, flat(cmd.direction), cmd.get("focus_only",false)).duplicate(true))
		"target.remove":
			var t := target(cmd.target)
			if t.is_empty(): return reject("unknown target")
			for cut: Dictionary in doc.data.cuts:
				if cut.target_id == t.id: return reject("target still referenced by cut")
			doc.data.targets.remove_at(find_index(doc.data.targets,t.id))
			return ok({"id": t.id})
		"candidate.list":
			var t := target(cmd.target)
			if t.is_empty(): return reject("unknown target")
			return ok(C.generate(adapter, t))
		"cut.add":
			var t := target(cmd.target)
			if t.is_empty(): return reject("unknown target")
			for candidate: Dictionary in C.generate(adapter, t):
				if candidate.id == cmd.candidate or (cmd.candidate == "first-valid" and candidate.ok):
					if not candidate.ok: return reject(candidate.reason)
					return ok(doc.adopt(candidate).duplicate(true))
			return reject("candidate unknown or no valid candidate")
		"cut.compose":
			var i := cut_index(cmd.cut)
			if i < 0: return reject("unknown cut")
			var cut: Dictionary = doc.data.cuts[i].duplicate(true)
			var eye := C.vector3(cut.camera)
			if cmd.has("height"):
				var support: Dictionary = adapter.ground_at(Vector2(eye.x,eye.z))
				if not support.ok: return reject(support.reason)
				eye.y = support.point.y + float(cmd.height)
			var preset: Dictionary = Presets.by_id(cmd.composition) if cmd.has("composition") else Presets.for_cut(cut)
			if preset.is_empty(): return reject("unknown composition preset")
			var fov: float = float(cmd.get("fov",cut.fov))
			var yaw: float = float(cmd.get("yaw",cut.get("manual_yaw",0)))
			var pitch: float = float(cmd.get("pitch",cut.get("manual_pitch",0)))
			var subject: Vector3 = doc.subject_for(cut)
			var solved := Composition.solve(eye,subject,fov,Presets.anchor(preset))
			if not solved.ok: return reject(solved.reason)
			var adjusted := Composition.adjust(eye,solved.look_at,yaw,pitch)
			if not adjusted.ok: return reject(adjusted.reason)
			var verdict: Dictionary = adapter.validate(eye,subject,fov,adjusted.look_at)
			if not verdict.ok: return reject(verdict.reason)
			cut.camera = C.array3(eye)
			cut.look_at = C.array3(adjusted.look_at)
			cut.fov = fov
			Presets.stamp(cut,preset)
			cut.manual_yaw = yaw
			cut.manual_pitch = pitch
			doc.data.cuts[i] = cut
			return ok(cut.duplicate(true))
		"cut.duration":
			var i := cut_index(cmd.cut)
			if i < 0: return reject("unknown cut")
			doc.data.cuts[i].duration = float(cmd.seconds)
			return ok(doc.data.cuts[i].duplicate(true))
		"cut.remove":
			var i := cut_index(cmd.cut)
			if i < 0: return reject("unknown cut")
			var removed: Dictionary = doc.data.cuts.pop_at(i)
			return ok({"id": removed.id})
		"timeline.order":
			var ordered: Array = []
			var seen := {}
			if cmd.cuts.size() != doc.data.cuts.size(): return reject("order must be a complete permutation")
			for id: String in cmd.cuts:
				var i := cut_index(id)
				if i < 0 or seen.has(doc.data.cuts[i].id): return reject("order must be a complete permutation")
				seen[doc.data.cuts[i].id] = true
				ordered.append(doc.data.cuts[i])
			doc.data.cuts = ordered
			return ok(ordered.duplicate(true))
		"cut.inspect":
			var i := cut_index(cmd.cut)
			if i < 0: return reject("unknown cut")
			var cut: Dictionary = doc.data.cuts[i]
			Thumbnails.apply(camera,cut)
			var pixels := camera.unproject_position(doc.subject_for(cut))
			return ok({"cut": cut.duplicate(true), "subject_pixel": [pixels.x,pixels.y], "frame": [640,360], "behind": camera.is_position_behind(doc.subject_for(cut))})
		"actor.add":
			var a: Dictionary = actors.add_actor(flat(cmd.point),float(cmd.get("height",1.65)),str(cmd.get("color","")),str(cmd.get("profile","neutral")))
			if a.is_empty(): return reject("actor placement rejected")
			if cmd.has("elevation") and not actors.set_actor_elevation(a.id,float(cmd.elevation)): return reject("actor elevation rejected")
			return ok(actors.get_actor(a.id))
		"actor.move":
			if not actors.move_actor(identifier(cmd.actor),flat(cmd.point)): return reject("actor move rejected")
			return ok(actors.get_actor(identifier(cmd.actor)))
		"actor.edit":
			var id := identifier(cmd.actor)
			if actors.get_actor(id).is_empty(): return reject("unknown actor")
			if cmd.has("height") and not actors.set_actor_height(id,float(cmd.height)): return reject("actor height rejected")
			if cmd.has("elevation") and not actors.set_actor_elevation(id,float(cmd.elevation)): return reject("actor elevation rejected")
			if cmd.has("color") and not actors.set_actor_color(id,cmd.color): return reject("actor color rejected")
			if cmd.has("profile") and not actors.set_actor_profile(id,cmd.profile): return reject("actor profile rejected")
			return ok(actors.get_actor(id))
		"actor.nudge":
			var i := cut_index(cmd.cut)
			if i < 0: return reject("unknown cut")
			Thumbnails.apply(camera,doc.data.cuts[i])
			var id := identifier(cmd.actor)
			if not actors.nudge_in_camera(id,camera,float(cmd.get("horizontal",0)),float(cmd.get("depth",0)),float(cmd.get("vertical",0))):
				return reject("actor nudge rejected")
			return ok(actors.get_actor(id))
		"actor.remove":
			var id := identifier(cmd.actor)
			if not actors.remove_actor(id): return reject("unknown actor")
			return ok({"id": id})
		"actor.inspect":
			var i := cut_index(cmd.cut)
			var id := identifier(cmd.actor)
			var actor: Dictionary = actors.get_actor(id)
			if i < 0 or actor.is_empty(): return reject("unknown actor or cut")
			Thumbnails.apply(camera,doc.data.cuts[i])
			var bounds: Dictionary = actors.screen_bounds(id,camera)
			var result := {"actor": actor, "projected": bounds.get("ok",false), "on_screen": bounds.get("on_screen",false)}
			if bounds.get("ok",false):
				var rect: Rect2 = bounds.rect
				result.rect = [rect.position.x,rect.position.y,rect.size.x,rect.size.y]
			return ok(result)
		_:
			return reject("unknown operation")
