extends Node3D
## Independent blocking model. Point is a world-space FOOT, not target-at eye height.
## A scene adapter may bind its real support queries; no placeholder height fallback.
signal changed

const PALETTE := ["#E57B7B", "#73BCCC", "#ECC56D", "#B69BEE", "#7DC99B", "#EC9B6D"]
const MAX_ACTORS := 128
const MIN_HEIGHT := 0.5
const MAX_HEIGHT := 3.0
const MAX_ELEVATION := 3.0
const IMAGE_SIZE := Vector2i(40, 80)
const WIDTH_RATIO := 0.5
const PROFILES := ["neutral", "male", "female"]
const PROFILE_LABELS := ["共通", "男性", "女性"]
const PROFILE_WIDTHS := {"neutral": 40, "male": 44, "female": 38}
const MAX_COORDINATE := 100000.0
var ground_resolver: Callable
var _records: Array = []
var _sprites := {}
var _next_id := 1
var _preview_substitute := ""
const PREVIEW_SUBSTITUTE_LAYER:=16
static var _textures: Dictionary = {}

func bind_adapter(adapter: Node3D) -> void:
	ground_resolver = func(flat: Vector2) -> Dictionary:
		var target: Dictionary = adapter.target_at(flat)
		if not target.get("ok", false):
			return target
		return adapter.ground_at(flat)

func snapshot() -> Array:
	return _records.duplicate(true)

func get_actor(id: String) -> Dictionary:
	for entry: Dictionary in _records:
		if entry.id == id:
			return entry.duplicate(true)
	return {}

func revision_key() -> String:
	return JSON.stringify(_records).sha256_text()

func add_actor(flat: Vector2, height: float = 1.65, color: String = "", profile: String = "neutral") -> Dictionary:
	if _records.size() >= MAX_ACTORS or not _height_ok(height) or not _profile_ok(profile):
		return {}
	if color.is_empty():
		color = PALETTE[(_next_id - 1) % PALETTE.size()]
	if not _color_ok(color):
		return {}
	var ground := _resolve(flat)
	if not ground.get("ok", false):
		return {}
	var id := "a%d" % _next_id
	while not get_actor(id).is_empty():
		_next_id += 1
		id = "a%d" % _next_id
	_next_id += 1
	var point: Vector3 = ground.point
	var record := {"id": id, "point": _point_array(point), "height": height, "color": color.to_upper(), "elevation": 0.0}
	if profile != "neutral": record.profile = profile
	_records.append(record)
	_create_sprite(record)
	changed.emit()
	return record.duplicate(true)

func move_actor(id: String, flat: Vector2) -> bool:
	var index := _index(id)
	if index < 0:
		return false
	var ground := _resolve(flat)
	if not ground.get("ok", false):
		return false
	_records[index].point = _point_array(ground.point)
	_update_sprite(_records[index])
	changed.emit()
	return true

func remove_actor(id: String) -> bool:
	var index := _index(id)
	if index < 0:
		return false
	_records.remove_at(index)
	_remove_sprite(id)
	changed.emit()
	return true

func set_actor_height(id: String, height: float) -> bool:
	var index := _index(id)
	if index < 0 or not _height_ok(height):
		return false
	_records[index].height = height
	_update_sprite(_records[index])
	changed.emit()
	return true

func set_actor_color(id: String, color: String) -> bool:
	var index := _index(id)
	if index < 0 or not _color_ok(color):
		return false
	_records[index].color = color.to_upper()
	_update_sprite(_records[index])
	changed.emit()
	return true

## Optional silhouette profile; never changes stature, identity, position or color.
func set_actor_profile(id: String, profile: String) -> bool:
	var index := _index(id)
	if index < 0 or not _profile_ok(profile): return false
	if profile == "neutral": _records[index].erase("profile")
	else: _records[index].profile = profile
	_update_sprite(_records[index])
	changed.emit()
	return true

static func _profile_ok(profile: Variant) -> bool:
	return profile is String and profile in PROFILES

static func width_ratio(profile: String) -> float:
	return float(PROFILE_WIDTHS.get(profile, 40)) / float(IMAGE_SIZE.y)

static func profile_texture(profile: String) -> ImageTexture:
	if not _textures.has(profile): _textures[profile] = _make_texture(profile)
	return _textures[profile]

## Elevation is an explicit offset above the terrain, independent of stature.
func set_actor_elevation(id: String, elevation: float) -> bool:
	var index := _index(id)
	if index < 0 or not _elevation_ok(elevation):
		return false
	_records[index].elevation = elevation
	_update_sprite(_records[index])
	changed.emit()
	return true

## Positive depth moves farther into the shot along the horizontal camera forward.
## Horizontal and depth offset update the map point; vertical edits only the elevation.
func nudge_in_camera(id: String, camera: Camera3D, horizontal: float, depth: float, vertical: float) -> bool:
	var index := _index(id)
	if index < 0 or not is_instance_valid(camera) or not camera.is_inside_tree():
		return false
	if not Vector3(horizontal, depth, vertical).is_finite():
		return false
	var right := camera.global_basis.x
	var forward := -camera.global_basis.z
	right.y = 0
	forward.y = 0
	if right.length_squared() < 0.001 or forward.length_squared() < 0.001:
		return false
	right = right.normalized()
	forward = forward.normalized()
	var point := _point_vector(_records[index].point)
	point += right * horizontal + forward * depth
	var elevation: float = float(_records[index].elevation) + vertical
	if not _elevation_ok(elevation):
		return false
	var ground := _resolve(Vector2(point.x, point.z))
	if not ground.get("ok", false):
		return false
	_records[index].point = _point_array(ground.point)
	_records[index].elevation = elevation
	_update_sprite(_records[index])
	changed.emit()
	return true

func clear() -> void:
	replace([])

## Validate the entire input array first; a bad row never clears a valid stage.
func replace(records: Variant) -> bool:
	if not records is Array or records.size() > MAX_ACTORS:
		return false
	var ids := {}
	var accepted: Array = []
	var next := _next_id
	for item in records:
		if not item is Dictionary:
			return false
		var id = item.get("id")
		var point = item.get("point")
		var height = item.get("height")
		var color = item.get("color")
		var elevation = item.get("elevation", 0.0)
		var profile = item.get("profile", "neutral")
		if not _id_ok(id) or ids.has(id) or not _coordinate_array_ok(point) or not _height_ok(height) or not _color_ok(color) or not _elevation_ok(elevation) or not _profile_ok(profile):
			return false
		var foot := _point_vector(point)
		var ground := _resolve(Vector2(foot.x, foot.z))
		if not ground.get("ok", false):
			return false
		var actual: Vector3 = ground.point
		if actual.distance_to(foot) > 0.12:
			return false
		ids[id] = true
		var accepted_record := {"id": id, "point": _point_array(actual), "height": float(height), "color": color.to_upper(), "elevation": float(elevation)}
		if item.has("profile"): accepted_record.profile = profile
		accepted.append(accepted_record)
		if id.begins_with("a") and id.substr(1).is_valid_int():
			next = maxi(next, int(id.substr(1)) + 1)
	for old: String in _sprites.keys():
		_remove_sprite(old)
	_records = accepted
	_next_id = next
	for record: Dictionary in _records:
		_create_sprite(record)
	changed.emit()
	return true

## Conservative full billboard rectangle, not a pixel mask or occlusion claim.
## Clipping or a point behind camera makes the measurement unavailable.
func screen_bounds(id: String, camera: Camera3D) -> Dictionary:
	var entry := get_actor(id)
	if entry.is_empty() or not is_instance_valid(camera) or not camera.is_inside_tree():
		return {"ok": false}
	var foot := _point_vector(entry.point) + Vector3.UP * float(entry.elevation)
	var height: float = entry.height
	var right := camera.global_basis.x
	right.y = 0
	if right.length_squared() < 0.001:
		return {"ok": false}
	right = right.normalized()
	var pixels: Array[Vector2] = []
	for sign_x: float in [-1.0, 1.0]:
		for y: float in [0.0, height]:
			var corner := foot + Vector3.UP * y + right * (sign_x * height * width_ratio(entry.get("profile", "neutral")) * 0.5)
			if camera.is_position_behind(corner):
				return {"ok": false}
			pixels.append(camera.unproject_position(corner))
	var bounds := Rect2(pixels[0], Vector2.ZERO)
	for pixel in pixels:
		bounds = bounds.expand(pixel)
	var visible_rect := camera.get_viewport().get_visible_rect()
	return {"ok": true, "rect": bounds, "on_screen": bounds.intersects(visible_rect)}

func overlap(id1: String, id2: String, camera: Camera3D) -> Dictionary:
	var a := screen_bounds(id1, camera)
	var b := screen_bounds(id2, camera)
	if not a.get("ok", false) or not b.get("ok", false) or id1 == id2:
		return {"ok": false}
	var screen := camera.get_viewport().get_visible_rect()
	var ar: Rect2 = a.rect.intersection(screen)
	var br: Rect2 = b.rect.intersection(screen)
	var common := ar.intersection(br)
	var area := common.get_area()
	var denominator := minf(ar.get_area(), br.get_area())
	return {"ok": true, "area": area, "fraction": area / denominator if denominator > 0 else 0.0, "rect": common}

func _resolve(flat: Vector2) -> Dictionary:
	if not flat.is_finite() or absf(flat.x) > MAX_COORDINATE or absf(flat.y) > MAX_COORDINATE or not ground_resolver.is_valid():
		return {"ok": false}
	var result = ground_resolver.call(flat)
	if not result is Dictionary or not result.get("ok", false) or not result.get("point") is Vector3:
		return {"ok": false}
	var point: Vector3 = result.point
	if not point.is_finite() or absf(point.y) > MAX_COORDINATE or Vector2(point.x, point.z).distance_to(flat) > 0.12:
		return {"ok": false}
	return {"ok": true, "point": point}

func _index(id: String) -> int:
	for index in _records.size():
		if _records[index].id == id:
			return index
	return -1

## Warm one transient visual without modifying records, IDs, snapshots or signals.
func prepare_render_probe(foot: Vector3) -> void:
	if not _sprites.has("__warmup__"):
		_create_sprite({"id":"__warmup__", "point":_point_array(foot), "height":1.65, "color":PALETTE[0], "elevation":0.0})

func release_render_probe() -> void:
	_remove_sprite("__warmup__")

## Move just the assigned color silhouette to a preview-excluded render layer.
## Map and cached thumbnail cameras still include it. No record or ID change.
func set_preview_substitute(id:String)->void:
	if id!=_preview_substitute and _sprites.has(_preview_substitute):
		var old:Sprite3D=_sprites[_preview_substitute]
		old.layers=1
		old.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_preview_substitute=id
	if _sprites.has(id):
		var shown:Sprite3D=_sprites[id]
		if shown.layers!=1<<(PREVIEW_SUBSTITUTE_LAYER-1):shown.layers=1<<(PREVIEW_SUBSTITUTE_LAYER-1)
		if shown.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:shown.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _create_sprite(entry: Dictionary) -> void:
	var sprite := Sprite3D.new()
	sprite.name = "Actor_" + entry.id
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.no_depth_test = false
	sprite.shaded = false
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	add_child(sprite)
	_sprites[entry.id] = sprite
	_update_sprite(entry)

func _update_sprite(entry: Dictionary) -> void:
	var sprite: Sprite3D = _sprites[entry.id]
	sprite.texture = profile_texture(entry.get("profile", "neutral"))
	sprite.pixel_size = float(entry.height) / float(IMAGE_SIZE.y)
	sprite.global_position = _point_vector(entry.point) + Vector3.UP * (float(entry.height) * 0.5 + float(entry.elevation))
	sprite.modulate = Color.html(entry.color)
	if str(entry.id)==_preview_substitute:
		sprite.layers=1<<(PREVIEW_SUBSTITUTE_LAYER-1)
		sprite.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _remove_sprite(id: String) -> void:
	if _sprites.has(id):
		var sprite: Sprite3D = _sprites[id]
		remove_child(sprite)
		sprite.queue_free()
		_sprites.erase(id)

## Original unisex legacy mask + two schematic body-proportion options.
## Clothing, hair, facial traits and stature are independent; these are blocking proxies.
static func _make_texture(profile: String) -> ImageTexture:
	var width: int = PROFILE_WIDTHS.get(profile, IMAGE_SIZE.x)
	var torso_width := .55 if profile == "male" else (.44 if profile == "female" else .49)
	var hip_width := .40 if profile == "male" else (.52 if profile == "female" else .42)
	var shoulder := .44 if profile == "male" else (.36 if profile == "female" else .39)
	var hand := .65 if profile == "male" else (.58 if profile == "female" else .60)
	var image := Image.create_empty(width, IMAGE_SIZE.y, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	for y in IMAGE_SIZE.y:
		for x in width:
			var p := Vector2((float(x) + 0.5 - width * .5) / (width * .5), (float(y) + 0.5) / 80.0)
			var head := _ellipse(p, Vector2(0, .105), Vector2(.38, .105))
			var neck := absf(p.x) < .18 and p.y >= .18 and p.y < .26
			var torso := _ellipse(p, Vector2(0, .365), Vector2(torso_width, .185))
			var hip := _ellipse(p, Vector2(0, .51), Vector2(hip_width, .10))
			var arm := _stroke(p, Vector2(-shoulder, .25), Vector2(-hand, .52), .115) or _stroke(p, Vector2(shoulder, .25), Vector2(hand, .52), .115)
			var leg := _stroke(p, Vector2(-.19, .55), Vector2(-.22, .91), .135) or _stroke(p, Vector2(.19, .55), Vector2(.22, .91), .135)
			var shoe := p.y >= .89 and p.y < 1.0 and (absf(p.x - .27) < .205 or absf(p.x + .27) < .205)
			if head or neck or torso or hip or arm or leg or shoe:
				image.set_pixel(x, y, Color.WHITE)
	return ImageTexture.create_from_image(image)

static func _ellipse(p: Vector2, center: Vector2, radius: Vector2) -> bool:
	return ((p - center) / radius).length_squared() <= 1.0

static func _stroke(p: Vector2, a: Vector2, b: Vector2, radius: float) -> bool:
	# Convert y into same normalized scale as x (mask height is twice its width).
	var pp := Vector2(p.x, p.y * 4.0)
	var aa := Vector2(a.x, a.y * 4.0)
	var bb := Vector2(b.x, b.y * 4.0)
	return pp.distance_to(Geometry2D.get_closest_point_to_segment(pp, aa, bb)) <= radius

static func _point_array(point: Vector3) -> Array:
	return [point.x, point.y, point.z]

static func _point_vector(point: Array) -> Vector3:
	return Vector3(float(point[0]), float(point[1]), float(point[2]))

static func _coordinate_array_ok(point: Variant) -> bool:
	if not point is Array or point.size() != 3:
		return false
	for item in point:
		if not (item is int or item is float) or not is_finite(float(item)) or absf(float(item)) > MAX_COORDINATE:
			return false
	return true

static func _height_ok(height: Variant) -> bool:
	return (height is int or height is float) and is_finite(float(height)) and float(height) >= MIN_HEIGHT and float(height) <= MAX_HEIGHT

static func _elevation_ok(elevation: Variant) -> bool:
	return (elevation is int or elevation is float) and is_finite(float(elevation)) and float(elevation) >= 0 and float(elevation) <= MAX_ELEVATION

static func _color_ok(color: Variant) -> bool:
	if not color is String or color.length() != 7 or not color.begins_with("#"):
		return false
	for c in color.substr(1).to_lower():
		if not "0123456789abcdef".contains(c):
			return false
	return true

static func _id_ok(id: Variant) -> bool:
	if not id is String or id.length() < 1 or id.length() > 32:
		return false
	for c in id:
		if not "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-".contains(c):
			return false
	return true
