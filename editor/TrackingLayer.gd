extends Control
const R=preload("res://editor/TriggerRegions.gd")
const Badge=preload("res://editor/ContextBadge.gd")
var host:Control
var map:Control
func bind(workspace:Control,canvas:Control):
	host=workspace;map=canvas
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map.view_changed.connect(queue_redraw)
func _draw():
	if host==null or map.camera==null:return
	var font:=get_theme_default_font()
	for row:Dictionary in host.evaluator.regions:
		var poly:PackedVector2Array=host.evaluator.polygons.get(row.id,PackedVector2Array())
		var points:=PackedVector2Array()
		for p in poly:points.append(map.screen_at(p))
		if points.size()<3:continue
		var col:=Color("#65dabb") if row.id==host.winner else (Badge.REGION_COLOR if row.id==host.region_id() else Color("#87b4ff"))
		var fill:=col;fill.a=.10
		draw_colored_polygon(points,fill);points.append(points[0])
		var selected:bool=row.id==host.region_id()
		if selected or row.id==host.winner:draw_polyline(points,Color("#243439"),5,true)
		var state:String=host.region_state(row)
		if state=="✓ 設定済":draw_polyline(points,col,3 if selected or row.id==host.winner else 1.5,true)
		else:
			for i in range(points.size()-1):draw_dashed_line(points[i],points[i+1],col,2.,6.,true)
		if selected or row.id==host.winner:
			draw_tag(font,points[0]+Vector2(4,14),("▶ " if selected else "")+row.id+" "+state+" → "+row.cut_id)
	var col:=Color("#65dabb")
	if host.position_mode.selected==1 and host.baseline!=null:
		var p:Vector2=map.screen_at(R.point(host.baseline))
		draw_arc(p,7,0,TAU,20,col,2,true);draw_line(p-Vector2(10,0),p+Vector2(10,0),col,1.5);draw_line(p-Vector2(0,10),p+Vector2(0,10),col,1.5)
		if host.tool_mode.selected==1 or not host.player_valid:draw_tag(font,p+Vector2(10,-8),"基準")
	if host.position_mode.selected==2 and not host.axis.is_empty():
		var a:Vector2=map.screen_at(R.point(host.axis[0]))
		draw_circle(a,5,col);draw_tag(font,a+Vector2(6,-8),"A")
		if host.axis.size()==2:
			var b:Vector2=map.screen_at(R.point(host.axis[1]))
			draw_line(a,b,col,3,true);draw_circle(b,5,col)
			if a.distance_to(b)>12:
				var arrow:Vector2=(a-b).normalized()*12.
				draw_line(b,b+arrow.rotated(.45),col,2,true);draw_line(b,b+arrow.rotated(-.45),col,2,true)
			draw_tag(font,b+Vector2(6,-8),"B")
	var rec:Dictionary=host.cache.get(host.region_id(),{})
	if not rec.is_empty() and rec.row.position=="route":
		var route:=PackedVector2Array()
		for p in rec.route:route.append(map.screen_at(p))
		if route.size()>1:draw_polyline(route,Color("#ac94f4"),2,true)
	if host.player_valid:
		var p:Vector2=map.screen_at(host.player)
		var c:=Color("#f6bd62") if host.failure.is_empty() else Color("#ef6c6c")
		draw_circle(p,6,c);draw_arc(p,9,0,TAU,20,Color("#18252d"),2,true)
		draw_tag(font,p+Vector2(10,-8),"仮人物")
	if not host.last_pose.is_empty():
		var eye:Vector2=map.screen_at(Vector2(host.last_pose.camera[0],host.last_pose.camera[2]))
		var target:Vector2=map.screen_at(Vector2(host.last_pose.subject[0],host.last_pose.subject[2]))
		draw_line(eye,target,Color("#ac94f4"),2,true)
		draw_rect(Rect2(eye-Vector2(4,4),Vector2(8,8)),Color("#ac94f4"))

func draw_tag(font:Font,p:Vector2,text:String):
	text=tr(text)
	var width:=font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x+8.
	var at:=Vector2(clampf(p.x,2.,maxf(2.,size.x-width-2.)),clampf(p.y,15.,maxf(15.,size.y-2.)))
	draw_rect(Rect2(at-Vector2(3,12),Vector2(width,16)),Color("#243439e8"))
	draw_string(font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("#f6f2df"))
