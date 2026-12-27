extends SceneTree
const Map=preload("res://editor/MapCanvas.gd")
var checks:=0
var failures:=0
var actions:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
 checks+=1
 if not ok:failures+=1;printerr("FAIL ",label)
func click(button:Button):
 var p:=button.get_global_rect().get_center()
 for pressed in [true,false]:
  var ev:=InputEventMouseButton.new()
  ev.button_index=MOUSE_BUTTON_LEFT;ev.pressed=pressed;ev.position=p;ev.global_position=p
  root.push_input(ev,true)
  await process_frame
func run():
 root.size=Vector2i(700,650)
 root.disable_3d=true
 var vp:=SubViewport.new();root.add_child(vp)
 var cam:=Camera3D.new();cam.projection=Camera3D.PROJECTION_ORTHOGONAL;vp.add_child(cam)
 var map=Map.new();map.position=Vector2(10,10);map.size=Vector2(320,260)
 map.camera=cam;map.center=Vector2(6,23);map.span=45.;root.add_child(map)
 map.marked.connect(func(_p,_d):actions+=1)
 map.focused.connect(func(_p):actions+=1)
 map.actor_place.connect(func(_p):actions+=1)
 map.target_selected.connect(func(_id):actions+=1)
 await process_frame;map.update_view();await process_frame
 var old:Vector2=map.center
 var initial:float=map.span
 ck(map.reset_view_button.disabled,"initial reset disabled")
 ck(not map.zoom_in_button.disabled and not map.zoom_out_button.disabled,"initial zoom active")
 await click(map.zoom_in_button)
 ck(is_equal_approx(map.span,initial*.8),"actual mouse click zoom in")
 ck(map.center.distance_to(old)<.001,"zoom center anchor held")
 ck(not map.reset_view_button.disabled,"reset available after zoom")
 await click(map.zoom_out_button)
 ck(is_equal_approx(map.span,initial),"actual mouse click zoom out")
 map.center+=Vector2(8,7);map.update_view()
 await click(map.reset_view_button)
 ck(map.center.distance_to(old)<.001 and is_equal_approx(map.span,initial),"actual mouse click resets pan and span")
 ck(actions==0,"toolbar clicks create no map target actor or selection")
 for i in 30:map.zoom_by(.8,map.size*.5)
 ck(is_equal_approx(map.span,10.) and map.zoom_in_button.disabled,"minimum clamp and disabled")
 for i in 60:map.zoom_by(1.25,map.size*.5)
 ck(is_equal_approx(map.span,230.) and map.zoom_out_button.disabled,"maximum clamp and disabled")
 map.size=Vector2(220,170)
 await process_frame
 var a:Rect2=map.navigation_bar.get_global_rect();var b:Rect2=map.get_global_rect()
 ck(b.encloses(a),"toolbar contained at map minimum size")
 ck(not map.zoom_in_button.tooltip_text.is_empty() and map.zoom_in_button.focus_mode==Control.FOCUS_ALL,"tooltips and keyboard focus")
 for scale in [10.,38.,230.]:
  map.span=scale;map.update_view()
  var marker:Dictionary=map.scale_marker()
  ck(marker.meters>0. and is_equal_approx(float(marker.pixels),float(marker.meters)*map.size.y/map.span) and marker.pixels<=74.001,"real scale marker at %.0fm"%scale)

 print("MAP_NAV_CONTROLS ",checks," checks ",failures," failures")
 quit(1 if failures else 0)
