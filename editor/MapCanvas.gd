extends TextureRect
const ActorLayout = preload("res://editor/ActorLayout.gd")
signal marked(point: Vector2, direction: Vector2)
signal focused(point: Vector2)
signal target_selected(id: String)
signal view_changed
signal actor_place(flat: Vector2)
signal actor_select(id: String)
signal actor_direction(flat: Vector2, direction: Vector2)
signal actor_move(id: String, flat: Vector2)
var motion: Node
var trigger_regions: Node
var tracking: Node
var actor_mode := false
var actor_edit_context := false
var actors: Array = []
var selected_actor := ""
var dragging_actor := ""
var drawing_actor := false
var camera: Camera3D
var targets: Array = []
var selected := ""
var center := Vector2(0, 14)
var span := 38.0
var dragging := false
var panning := false
var start := Vector2.ZERO
var finish := Vector2.ZERO
var start_pixel := Vector2.ZERO
var navigation_bar: HBoxContainer
var zoom_in_button: Button
var zoom_out_button: Button
var reset_view_button: Button
var initial_center := Vector2.ZERO
var initial_span := 38.0
var initial_view_captured := false


func _ready() -> void:
	gui_input.connect(input_map)
	resized.connect(update_view)
	custom_minimum_size = Vector2(220, 170)
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	clip_contents = true
	build_view_navigation()

# Map navigation is always available independently of the current authoring mode.
# Child buttons consume their clicks and never create a focus, point or region.
func build_view_navigation() -> void:
	navigation_bar = HBoxContainer.new()
	navigation_bar.name = "MapNavigation"
	navigation_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	navigation_bar.z_index = 20
	navigation_bar.add_theme_constant_override("separation", 3)
	add_child(navigation_bar)
	navigation_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	navigation_bar.offset_left = -101
	navigation_bar.offset_right = -8
	navigation_bar.offset_top = 8
	navigation_bar.offset_bottom = 38
	zoom_in_button = make_view_button("ZoomIn", "拡大（ホイール上と同じ、中央を基準）",
		'<circle cx="9" cy="9" r="6"/><path d="M13.5 13.5 L18 18 M6 9 H12 M9 6 V12"/>')
	zoom_out_button = make_view_button("ZoomOut", "縮小（ホイール下と同じ、中央を基準）",
		'<circle cx="9" cy="9" r="6"/><path d="M13.5 13.5 L18 18 M6 9 H12"/>')
	reset_view_button = make_view_button("ResetView", "最初の俯瞰位置と倍率へ戻す",
		'<rect x="4" y="4" width="12" height="12" rx="1"/><path d="M2 7V2H7 M13 2H18V7 M18 13V18H13 M7 18H2V13"/>')
	zoom_in_button.pressed.connect(func(): zoom_by(.8, size*.5))
	zoom_out_button.pressed.connect(func(): zoom_by(1.25, size*.5))
	reset_view_button.pressed.connect(reset_view)
	reset_view_button.disabled = true

func make_view_button(label: String, hint: String, paths: String) -> Button:
	var b := Button.new()
	b.name = label
	b.custom_minimum_size = Vector2(29, 30)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.tooltip_text = hint
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="20" height="20" viewBox="0 0 20 20"><g fill="none" stroke="#e3edf0" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round">' + paths + '</g></svg>'
	var icon_image := Image.new()
	icon_image.load_svg_from_string(svg)
	b.icon = ImageTexture.create_from_image(icon_image)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for pair in [["normal","#18252d"],["hover","#33454e"],["pressed","#52636b"],["disabled","#18252d"]]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(pair[1])
		style.bg_color.a = .95
		style.set_corner_radius_all(3)
		b.add_theme_stylebox_override(pair[0], style)
	navigation_bar.add_child(b)
	return b

func refresh_view_navigation() -> void:
	if zoom_in_button == null: return
	zoom_in_button.disabled = is_equal_approx(span, 10.0)
	zoom_out_button.disabled = is_equal_approx(span, 230.0)
	reset_view_button.disabled = not initial_view_captured or (center.is_equal_approx(initial_center) and is_equal_approx(span, initial_span))

func zoom_by(factor: float, anchor_pixel: Vector2) -> void:
	if camera == null: return
	var next_span := clampf(span * factor, 10, 230)
	if is_equal_approx(next_span, span): return
	var anchor := world_at(anchor_pixel)
	center = anchor + (center - anchor) * (next_span / span)
	span = next_span
	update_view()

func reset_view() -> void:
	if not initial_view_captured: return
	center = initial_center
	span = initial_span
	update_view()

func update_view() -> void:
	if camera == null or size.x < 1 or size.y < 1:
		return
	if not initial_view_captured:
		initial_center = center
		initial_span = span
		initial_view_captured = true
	var viewport := camera.get_viewport() as SubViewport
	viewport.size = Vector2i(maxi(1, int(size.x)), maxi(1, int(size.y)))
	camera.size = span
	camera.position = Vector3(center.x, 220, center.y)
	camera.look_at(Vector3(center.x, 0, center.y), Vector3.FORWARD)
	refresh_view_navigation()
	view_changed.emit()
	queue_redraw()

func world_at(pixel: Vector2) -> Vector2:
	var ray := camera.project_ray_origin(pixel)
	return Vector2(ray.x, ray.z)

func screen_at(flat: Vector2) -> Vector2:
	return camera.unproject_position(Vector3(flat.x, 0, flat.y))

func input_map(event: InputEvent) -> void:
	if tracking != null and tracking.map_input(event): return
	if trigger_regions != null and trigger_regions.map_input(event): return
	if motion != null and motion.map_input(event): return
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoom_by(0.8 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.25, event.position)
		elif event.button_index in [MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
			panning = event.pressed
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if actor_edit_context and not actor_mode:return
			if event.pressed:
				start_pixel = event.position
				start = world_at(event.position)
				finish = start
				if actor_mode:
					for actor in actors:
						if event.position.distance_to(screen_at(Vector2(actor.point[0], actor.point[2]))) < maxf(15., clampf(float(actor.height) * 12., 10., 28.)*.5 + 3.):
							dragging_actor = actor.id
							actor_select.emit(actor.id)
							return
					drawing_actor = true
					return
				dragging = true
			else:
				if drawing_actor:
					drawing_actor = false
					finish = world_at(event.position)
					if start_pixel.distance_to(event.position) >= 6 and finish.distance_to(start)>.001:
						actor_direction.emit(start,(finish-start).normalized())
					else: actor_place.emit(start)
					queue_redraw()
					return
				if not dragging_actor.is_empty():
					actor_move.emit(dragging_actor, world_at(event.position))
					dragging_actor = ""
					return
				if dragging:
					dragging = false
					finish = world_at(event.position)
					if start_pixel.distance_to(event.position) < 6:
						for target in targets:
							if event.position.distance_to(screen_at(Vector2(target.point[0], target.point[2]))) < 16:
								target_selected.emit(target.id)
								queue_redraw()
								return
					if start_pixel.distance_to(event.position) >= 6 and finish.distance_to(start) > .001:
						marked.emit(start, (finish-start).normalized())
					else: focused.emit(start)
				queue_redraw()
	elif event is InputEventMouseMotion:
		if panning:
			center -= Vector2(event.relative.x, event.relative.y) * span / maxf(1, size.y)
			update_view()
		elif not dragging_actor.is_empty():
			actor_move.emit(dragging_actor, world_at(event.position))
		elif drawing_actor or dragging:
			finish = world_at(event.position)
			queue_redraw()

func _draw() -> void:
	if camera == null:
		return
	var font := get_theme_default_font()
	for index in targets.size():
		var target: Dictionary = targets[index]
		var flat := Vector2(target.point[0], target.point[2])
		var at := screen_at(flat)
		var color := Color("ffd073") if target.id == selected else Color("b1f4e4")
		draw_circle(at, 11, Color("18252d"))
		draw_arc(at, 12, 0, TAU, 32, color, 2, true)
		draw_string(font, at + Vector2(-5, 5), str(index + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, color)
		if not target.get("focus_only",false):
			var heading := Vector2(target.direction[0], target.direction[1]).normalized()
			arrow(at, at + heading * 35, color)
	for actor in actors:
		var at := screen_at(Vector2(actor.point[0], actor.point[2]))
		var marker_height := clampf(float(actor.height) * 12.0, 10.0, 28.0)
		var marker_width := marker_height * ActorLayout.width_ratio(actor.get("profile", "neutral"))
		var marker_size := Vector2(marker_width, marker_height)
		var radius := marker_height * .5 + 2
		draw_circle(at, radius, Color("18252d"))
		draw_texture_rect(ActorLayout.profile_texture(actor.get("profile", "neutral")), Rect2(at-marker_size*.5, marker_size), false, Color(actor.color))
		if actor.id == selected_actor: draw_arc(at, radius + 1, 0, TAU, 24, Color.WHITE, 2)
		draw_string(font, at + Vector2(radius+3, 4), actor.id, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	if motion != null: motion.draw_map(self)
	if dragging or drawing_actor:
		if start_pixel.distance_to(screen_at(finish)) >= 6:
			arrow(screen_at(start), screen_at(finish), Color("ffd073"))
	draw_scale_marker(font)

# Metric scale drawn from the real vertical world span, not an invented
# decorative line. It replaces the verbose overview range label.
func scale_marker() -> Dictionary:
	var px_per_meter := maxf(1.0, size.y) / maxf(.001, span)
	var ideal := 74.0 / px_per_meter
	var decade := pow(10.0, floor(log(ideal) / log(10.0)))
	var meters := decade
	for step: float in [2.0, 5.0, 10.0]:
		if step * decade <= ideal + .00001: meters = step * decade
	return {"meters":meters, "pixels":meters * px_per_meter}

func draw_scale_marker(font: Font) -> void:
	var marker := scale_marker()
	var meters: float = marker.meters
	var pixels: float = marker.pixels
	var text := "%d m" % int(round(meters)) if meters >= 1.0 else "%s m" % str(meters)
	var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var width := maxf(pixels, text_width) + 16.0
	draw_rect(Rect2(8, 8, width, 32), Color("#18252d").lerp(Color(0,0,0,0),.12))
	var label_x := 8.0 + (width - text_width)*.5
	draw_string(font, Vector2(label_x, 21), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	var x := 8.0 + (width - pixels)*.5
	draw_line(Vector2(x,31), Vector2(x+pixels,31), Color.WHITE,2,true)
	draw_line(Vector2(x,27), Vector2(x,35), Color.WHITE,1.5,true)
	draw_line(Vector2(x+pixels,27), Vector2(x+pixels,35), Color.WHITE,1.5,true)

func arrow(from: Vector2, to: Vector2, color: Color) -> void:
	draw_line(from, to, color, 2, true)
	var back := (from - to).normalized() * 9
	draw_line(to, to + back.rotated(0.5), color, 2, true)
	draw_line(to, to + back.rotated(-0.5), color, 2, true)
