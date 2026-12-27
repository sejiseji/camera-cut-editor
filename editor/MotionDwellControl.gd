extends Control
## Stopwatch is a compact child of the thumbnail overlay; only this rectangle
## consumes pointer input. Other parts preserve regular tile selection/drag.
var panel:Node
var badges:Control
var key_id:=""
var row:=-1
var value:=0.0
var pressed:=false
func configure(owner:Node,overlay:Control,id:String):
 panel=owner;badges=overlay;key_id=id
 size=Vector2(25,24);mouse_filter=Control.MOUSE_FILTER_STOP
 focus_mode=Control.FOCUS_ALL;mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
 hide()
func _process(_dt:float):
 var next:int=panel.dwell_row(key_id)
 if next<0:row=-1;pressed=false;hide();return
 var icon:Rect2=badges.icon_rect(next)
 var at:=icon.end-size-Vector2(3,3)
 var limit:=Rect2(Vector2.ZERO,badges.size)
 var bar:ScrollBar=badges.list.get_v_scroll_bar()
 if bar.visible:limit.size.x-=bar.size.x
 if not limit.encloses(Rect2(at,size)):
  row=-1;pressed=false;hide();return
 row=next;position=at
 var now:float=panel.key_dwell(key_id)
 if now!=value:
  value=now;queue_redraw()
 tooltip_text="中間キー待機 %.1f秒。クリックして変更（往復とも適用）"%value
 show()
func _gui_input(event:InputEvent):
 if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
  if event.pressed:pressed=true;grab_focus();accept_event()
  elif pressed:
   pressed=false
   if Rect2(Vector2.ZERO,size).has_point(event.position):panel.open_dwell(key_id,self)
   accept_event()
 elif event.is_action_pressed("ui_accept") and has_focus():
  panel.open_dwell(key_id,self);accept_event()
func _draw():
 var ink:=Color("ffd073") if value>0 else Color("e8edf0")
 draw_rect(Rect2(Vector2.ZERO,size),Color(.07,.10,.14,.92))
 if has_focus():draw_rect(Rect2(Vector2.ZERO,size),ink,false,1)
 var center:=Vector2(12.5,10 if value>0 else 13)
 draw_arc(center,6,0,TAU,24,ink,1.3,true)
 draw_line(center+Vector2(0,-6),center+Vector2(0,-9),ink,1.5,true)
 draw_line(center+Vector2(-2,-9),center+Vector2(2,-9),ink,1.5,true)
 draw_line(center,center+Vector2(0,-3.7),ink,1.2,true)
 draw_line(center,center+Vector2(3,1),ink,1.2,true)
 if value>0:
  var title:="%.1f"%value
  var font:=get_theme_default_font()
  var width:=font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,9).x
  draw_string(font,Vector2((size.x-width)*.5,23),title,HORIZONTAL_ALIGNMENT_LEFT,-1,9,ink)
