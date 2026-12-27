extends Control
## Lightweight overlay over the actual XZ map texture; no input interception.
const R=preload("res://editor/TriggerRegions.gd")
const Badge=preload("res://editor/ContextBadge.gd")
var map:Control
var workspace:Control
func bind(canvas:Control,owner:Control):
	map=canvas
	workspace=owner
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.view_changed.connect(queue_redraw)
func _draw():
	if workspace==null or map==null or map.camera==null:return
	var font:=get_theme_default_font()
	for row:Dictionary in workspace.document.get("regions",[]):
		var poly:PackedVector2Array=workspace.evaluator.polygons.get(row.id,PackedVector2Array())
		if poly.size()<3:continue
		var projected:=PackedVector2Array()
		for p in poly:projected.append(map.screen_at(p))
		var chosen:bool=row.id==workspace.selected_id
		var winner:bool=row.id==workspace.last_winner
		var color:=Color("#75e1c7") if winner else (Badge.REGION_COLOR if chosen else Color("#87b4ff"))
		var fill:=color
		fill.a=.12
		draw_colored_polygon(projected,fill)
		projected.append(projected[0])
		if chosen or winner:draw_polyline(projected,Color("#243439"),5,true)
		draw_polyline(projected,color,3 if chosen or winner else 1.5,true)
		if chosen or winner:
			# Only the active/selected region is labelled; dense maps stay readable.
			var condition:="→" if row.condition=="enter" else ("←" if row.condition=="exit" else "●")
			draw_tag(font,projected[0]+Vector2(5,14),("✓ " if chosen else "▶ ")+row.id+"  "+condition+"  "+row.cut_id)
		if chosen and row.shape.kind=="bezier":
			draw_knots(row.shape.knots)
	if workspace.dragging and workspace.mode.selected==0:
		var a:Vector2=map.screen_at(workspace.start)
		var b:Vector2=map.screen_at(workspace.finish)
		draw_rect(Rect2(a,b-a).abs(),Color("#f6bd62"),false,2)
	var draft:Array=workspace.knots.duplicate(true)
	if workspace.dragging and workspace.mode.selected==1:
		draft.append(R.knot(workspace.start,workspace.finish))
	if not draft.is_empty():
		draw_knots(draft)
		var open_points:Array[Vector2]=[R.point(draft[0].point)]
		var complete:=true
		for i in range(1,draft.size()):
			var a:Dictionary=draft[i-1]
			var b:Dictionary=draft[i]
			if not R.flatten(R.point(a.point),R.point(a.out),R.point(b["in"]),R.point(b.point),open_points):
				complete=false
				break
		if complete and open_points.size()>=2:
			var screen:=PackedVector2Array()
			for p:Vector2 in open_points:screen.append(map.screen_at(p))
			draw_polyline(screen,Color("#f6bd62"),2,true)
	if workspace.test_valid:
		var p:Vector2=map.screen_at(workspace.test_point)
		draw_circle(p,6,Color("#FCE7AC"))
		draw_arc(p,9,0,TAU,20,Color("#18252d"),2,true)
		draw_string(font,p+Vector2(10,-8),tr("仮player"),HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color.WHITE)

func draw_knots(knots:Array):
	for k:Dictionary in knots:
		var a:Vector2=map.screen_at(R.point(k.point))
		var b:Vector2=map.screen_at(R.point(k["in"]))
		var c:Vector2=map.screen_at(R.point(k.out))
		draw_line(a,b,Color("#c6cdd4"),1,true)
		draw_line(a,c,Color("#c6cdd4"),1,true)
		draw_circle(b,3,Color("#c6cdd4"))
		draw_circle(c,3,Color("#c6cdd4"))
		draw_circle(a,5,Color("#f6bd62"))

func draw_tag(font:Font,p:Vector2,text:String):
	text=tr(text)
	var width:=font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x+8.
	var at:=Vector2(clampf(p.x,2.,maxf(2.,size.x-width-2.)),clampf(p.y,15.,maxf(15.,size.y-2.)))
	draw_rect(Rect2(at-Vector2(3,12),Vector2(width,16)),Color("#243439e8"))
	draw_string(font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("#f6f2df"))
