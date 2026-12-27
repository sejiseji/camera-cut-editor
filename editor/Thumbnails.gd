extends Node
## Exactly one viewport, one UPDATE_ONCE request at a time, immutable CPU images.
## Appearance is the snapshot at capture time, not a synchronized live wave phase.
signal ready_image(key: String, texture: Texture2D)
const C = preload("res://editor/Candidates.gd")
const MAX_CACHE_WRITES := 3
var viewport: SubViewport
var camera: Camera3D
var pending: Array = []
var cache := {}
var active := false
var active_key := ""
var renders := 0
var unavailable := false
var revision := ""
var actor_revision := ""
var cache_dir := "user://.cut_cache"
var cache_writes := {} # key -> WorkerThreadPool task ID

func configure(world: World3D, map_revision: String) -> void:
	revision = "thumb-v2-visual-snapshot:" + map_revision + FileAccess.get_file_as_string("res://.cut_render_revision")
	unavailable = DisplayServer.get_name() == "headless"
	viewport = SubViewport.new()
	viewport.size = Vector2i(256, 144)
	viewport.world_3d = world
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	camera = Camera3D.new()
	viewport.add_child(camera)
	camera.current = true
	camera.near = 0.15
	camera.far = 2000
	if not unavailable:
		DirAccess.make_dir_recursive_absolute(cache_dir)

func key_for(cut: Dictionary) -> String:
	return (revision + actor_revision + str(cut.camera) + str(cut.look_at) + str(cut.fov)).sha256_text()

func request(cut: Dictionary, priority:=false) -> String:
	var key := key_for(cut)
	if cache.has(key) or unavailable or active_key == key:
		return key
	var path := cache_dir.path_join(key + ".png")
	if not cache_writes.has(key) and FileAccess.file_exists(path):
		var image := Image.load_from_file(path)
		if image != null and not image.is_empty() and image.get_size() == viewport.size:
			cache[key] = ImageTexture.create_from_image(image)
			trim_cache()
			return key
	for index in pending.size():
		if pending[index].key == key:
			if priority:
				pending.push_front(pending.pop_at(index))
			return key
	var item:Dictionary={"key": key, "cut": cut.duplicate(true), "actors": actor_revision}
	if priority:pending.push_front(item)
	else:pending.append(item)
	return key

func cancel_pending() -> void:
	pending.clear()

func trim_cache() -> void:
	while cache.size() > 128:
		cache.erase(cache.keys()[0])

## Optional disk cache. Keep the actual immutable texture available immediately;
## under CPU contention, drop disk writes rather than delaying camera interaction.
## Only a private image copy and plain filesystem paths cross the worker boundary.
func reap_cache_writes() -> void:
	for key in cache_writes.keys():
		var task: int = cache_writes[key]
		if WorkerThreadPool.is_task_completed(task):
			WorkerThreadPool.wait_for_task_completion(task)
			cache_writes.erase(key)

func queue_cache_write(key: String, image: Image) -> bool:
	reap_cache_writes()
	if cache_writes.has(key) or cache_writes.size() >= MAX_CACHE_WRITES:
		return false
	var path := ProjectSettings.globalize_path(cache_dir.path_join(key + ".png"))
	var temporary := path + ".%d.%d.tmp" % [get_instance_id(), Time.get_ticks_usec()]
	var copy := image.duplicate() as Image
	var task := WorkerThreadPool.add_task(write_cache_file.bind(copy, temporary, path), false, "thumbnail disk cache")
	cache_writes[key] = task
	return true

static func write_cache_file(image: Image, temporary: String, path: String) -> void:
	# Never expose a partially encoded PNG to another editor or a cache reader.
	if image.save_png(temporary) == OK:
		DirAccess.rename_absolute(temporary, path)
	if FileAccess.file_exists(temporary):
		DirAccess.remove_absolute(temporary)

func _exit_tree() -> void:
	# Join every task before this script/Node can be freed. No unbounded queue.
	for task in cache_writes.values():
		WorkerThreadPool.wait_for_task_completion(task)
	cache_writes.clear()

func _process(_delta: float) -> void:
	reap_cache_writes()
	if active or pending.is_empty() or unavailable:
		return
	active = true
	var entry: Dictionary = pending.pop_front()
	active_key = entry.key
	apply(camera, entry.cut)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if image != null and not image.is_empty() and entry.actors == actor_revision:
		cache[entry.key] = ImageTexture.create_from_image(image)
		queue_cache_write(entry.key, image)
		renders += 1
		# Bounded memory; disk cache is keyed by map geometry and exact camera parameters.
		trim_cache()
		ready_image.emit(entry.key, cache[entry.key])
	active = false
	active_key = ""

static func apply(cam: Camera3D, cut: Dictionary) -> void:
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = float(cut.fov)
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.position = C.vector3(cut.camera)
	cam.look_at(C.vector3(cut.look_at), Vector3.UP)
