extends Control
const Presets=preload("res://editor/CompositionPresets.gd")
var preset_id: String="center"
var motion_anchor: Vector2 = Vector2.INF
var camera: Camera3D
var actors: Node3D
var selected_actor := ""
var real_actor := ""
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
func _draw() -> void:
	if camera == null or actors == null: return
	var preset:=Presets.by_id(preset_id)
	var lines: Array=[1.0/3.0,2.0/3.0]
	if preset.get("group")=="golden":lines=[(3.0-sqrt(5.0))/2.0,(sqrt(5.0)-1.0)/2.0]
	elif preset.get("group")=="off-center":lines=[.25,.75]
	elif preset.get("group")=="center":lines=[.5]
	if motion_anchor.is_finite():
		# During the moving cut, show the actual interpolated composition target.
		var anchor := motion_anchor * size
		draw_line(Vector2(anchor.x,0),Vector2(anchor.x,size.y),Color(1,1,1,0.18))
		draw_line(Vector2(0,anchor.y),Vector2(size.x,anchor.y),Color(1,1,1,0.18))
		draw_circle(anchor,4,Color(1,0.82,0.35,0.8),false,1.5,true)
	else:
		for ratio in lines:
			draw_line(Vector2(size.x * ratio,0), Vector2(size.x * ratio,size.y), Color(1,1,1,0.25))
			draw_line(Vector2(0,size.y * ratio), Vector2(size.x,size.y * ratio), Color(1,1,1,0.25))
		if not preset.is_empty():
			var anchor := Presets.anchor(preset)*size
			draw_circle(anchor,4,Color(1,0.82,0.35,0.8),false,1.5,true)
	var frame := Vector2(camera.get_viewport().get_visible_rect().size)
	for actor in actors.snapshot():
		if actor.id==real_actor:continue
		var bounds: Dictionary = actors.screen_bounds(actor.id, camera)
		if not bounds.get("ok", false): continue
		var rect: Rect2 = bounds.rect
		var scale := size / frame
		draw_rect(Rect2(rect.position * scale, rect.size * scale), Color.WHITE if actor.id == selected_actor else Color(actor.color), false, 2)
