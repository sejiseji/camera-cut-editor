extends Control
## Only the small central stick consumes input. The rest of the card remains
## ItemList's ordinary selection/activation surface.
const C=preload("res://editor/Candidates.gd")
const METERS_PER_PIXEL:=0.025
const CLICK_SLOP:=4.0
const UPDATE_MS:=33
var host:Control
var motion_key_id:=""
var badges:Control
var row:=-1
var held:=false
var moved:=false
var origin:=Vector2.ZERO
var delta:=Vector2.ZERO
var applied:=Vector2.INF
var drag_start:Dictionary={}
var last_update:=0
var rejected:=false
func configure(owner:Control,overlay:Control):
 host=owner;badges=overlay
 size=Vector2(38,38)
 mouse_filter=Control.MOUSE_FILTER_STOP
 mouse_default_cursor_shape=Control.CURSOR_DRAG
 tooltip_text="カメラ位置：左右・高さをドラッグ ／ クリックで元の位置へ"
 hide()
func current_row()->int:
 return host.candidate_stick_index() if motion_key_id.is_empty() else host.motion_panel.key_stick_row(motion_key_id)
func _process(_dt:float):
 var index:int=current_row()
 if held and index!=row:
  held=false;drag_start={};delta=Vector2.ZERO
 if index<0:
  hide();row=-1;return
 var icon:Rect2=badges.icon_rect(index)
 var at:=icon.get_center()-size*.5
 var area:=Rect2(Vector2.ZERO,badges.size)
 if not area.encloses(Rect2(at,size)):
  if not held:hide()
  return
 row=index
 position=at
 show()
 if held and moved and delta!=applied and Time.get_ticks_msec()-last_update>=UPDATE_MS:apply_drag()
func _gui_input(event:InputEvent):
 if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
  if event.pressed:
   if current_row()!=row:return
   drag_start=host.candidate_position_origin() if motion_key_id.is_empty() else host.motion_panel.begin_key_stick(motion_key_id)
   if drag_start.is_empty():return
   # event.global_position is reliable for forwarded synthetic GUI input too.
   origin=event.global_position
   delta=Vector2.ZERO;applied=Vector2.INF;moved=false;held=true;rejected=false
   last_update=0;queue_redraw();accept_event()
  elif held:
   delta=event.global_position-origin
   moved=moved or delta.length()>=CLICK_SLOP
   if moved:
    if delta!=applied:apply_drag()
   else:
    rejected=not (host.reset_candidate_position() if motion_key_id.is_empty() else host.motion_panel.reset_key_stick(drag_start))
   held=false;drag_start={};delta=Vector2.ZERO
   if motion_key_id.is_empty():host.finish_candidate_position()
   else:host.motion_panel.finish_key_stick()
   queue_redraw();accept_event()
 elif event is InputEventMouseMotion and held:
  delta=event.global_position-origin
  moved=moved or delta.length()>=CLICK_SLOP
  if moved and Time.get_ticks_msec()-last_update>=UPDATE_MS:apply_drag()
  queue_redraw();accept_event()
func apply_drag():
 last_update=Time.get_ticks_msec();applied=delta
 var offset:=delta*Vector2(METERS_PER_PIXEL,-METERS_PER_PIXEL)
 rejected=not (host.move_candidate_position(drag_start,offset) if motion_key_id.is_empty() else host.motion_panel.move_key_stick(drag_start,offset))
 queue_redraw()
func _draw():
 var center:=size*.5
 var shift:=delta.limit_length(13.0) if held else Vector2.ZERO
 draw_circle(center,17,Color(.04,.06,.08,.78),true,-1,true)
 draw_arc(center,17,0,TAU,32,Color("e6edf0"),1.3,true)
 for v:Vector2 in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
  draw_line(center+v*11,center+v*15,Color("e6edf0"),1.5,true)
 draw_line(center,center+shift,Color("dee8ec"),2,true)
 draw_circle(center+shift,6,Color("ef9b83") if held and rejected else Color("f4d28a"),true,-1,true)
