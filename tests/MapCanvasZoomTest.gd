extends SceneTree
const New=preload("res://editor/MapCanvas.gd")
var checks:Array=[]
func _initialize():call_deferred("run")
func note(ok:bool,name:String):
 checks.append(ok)
 print("ZOOM ", "PASS " if ok else "FAIL ",name)
func setup(script:GDScript):
 var vp:=SubViewport.new()
 vp.size=Vector2i(570,450)
 root.add_child(vp)
 var cam:=Camera3D.new()
 cam.projection=Camera3D.PROJECTION_ORTHOGONAL
 vp.add_child(cam)
 var m=script.new()
 root.add_child(m)
 m.camera=cam
 m.size=Vector2(570,450)
 m.center=Vector2(.54,29.45)
 m.span=38.0
 m.update_view()
 return m
func wheel(m,p:Vector2,up:bool):
 var e:=InputEventMouseButton.new()
 e.position=p
 e.button_index=MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
 e.pressed=true
 m.input_map(e)
func right(m,down:bool):
 var e:=InputEventMouseButton.new()
 e.button_index=MOUSE_BUTTON_RIGHT
 e.pressed=down
 m.input_map(e)
func drag(m,rel:Vector2):
 var e:=InputEventMouseMotion.new()
 e.relative=rel
 m.input_map(e)
func stats(times:Array)->Dictionary:
 times.sort()
 var n=times.size()
 return {"n":n,"median_us":(times[(n-1)/2]+times[n/2])/2.0,"p95_us":times[ceili(n*.95)-1],"max_us":times[-1]}
func run():
 root.disable_3d=true
 var b=setup(New)
 await process_frame
 var pointer:=Vector2(490,70)
 var anchor:Vector2=b.world_at(pointer)
 var max_error:=0.0
 for _i in 50:
  wheel(b,pointer,true)
  max_error=maxf(max_error,b.world_at(pointer).distance_to(anchor))
 note(is_equal_approx(b.span,10.0),"minimum clamp 10")
 var clamped_center:Vector2=b.center
 wheel(b,pointer,true)
 note(b.center==clamped_center,"min clamp does not move center")
 for _i in 50:
  wheel(b,pointer,false)
  max_error=maxf(max_error,b.world_at(pointer).distance_to(anchor))
 note(is_equal_approx(b.span,230.0),"maximum clamp 230")
 clamped_center=b.center
 wheel(b,pointer,false)
 note(b.center==clamped_center,"max clamp does not move center")
 note(max_error<.0002,"world anchor preserved at all scales (error="+str(max_error)+")")
 var before:Vector2=b.center
 right(b,true)
 drag(b,Vector2(13,-8));drag(b,Vector2(-13,8))
 right(b,false)
 note(b.center.distance_to(before)<.0002,"right-pan remains reversible at max zoom")
 var world:=Vector2(10,20)
 note(b.world_at(b.screen_at(world)).distance_to(world)<.0002,"marker mapping roundtrip")
 print("MAP_ZOOM_TESTS ",checks.size()," failures=",checks.count(false)," max_world_error=",max_error)
 quit(0 if checks.all(func(x):return x) else 1)
