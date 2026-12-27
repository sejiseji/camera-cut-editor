extends SceneTree
const M=preload("res://editor/MotionPath.gd")
const H=preload("res://editor/MotionHeightProfile.gd")
const C=preload("res://editor/Candidates.gd")
class StairAdapter extends Node3D:
 var descending:=false
 var mountain:=false
 var hole:=false
 func ground_at(p:Vector2)->Dictionary:
  if hole and absf(p.x-2.5)<.055:return {"ok":false,"reason":"unsupported"}
  var y:=.18*clampi(floori(p.x),0,5)
  if mountain:
   var step_index:=clampi(floori(p.x),0,8)
   y=.15*mini(step_index,8-step_index)
  elif descending:y=.9-y
  return {"ok":true,"point":Vector3(p.x,y,p.y),"source":"synthetic stair"}
 func validate(eye:Vector3,_subject:Vector3,_fov:float,_gaze:Vector3)->Dictionary:
  var g:=ground_at(Vector2(eye.x,eye.z))
  if not g.ok:return g
  var clearance:float=eye.y-g.point.y
  if clearance<.5-1e-6 or clearance>10:return {"ok":false,"reason":"near-ground"}
  return {"ok":true,"reason":"synthetic geometry"}
var checks:=0
var failures:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
 checks+=1
 if not ok:failures+=1;printerr("FAIL ",label)
func motion(adapter:Node3D,height:float)->Dictionary:
 var path:Array[Vector2]=[Vector2(0,0),Vector2(8,0)]
 var source:Dictionary=adapter.ground_at(Vector2(2,1))
 var src2:Dictionary=adapter.ground_at(Vector2(6,1))
 var cut={"id":"k1","target_id":"t1","camera":[2,source.point.y+height,1],"look_at":[4,1,10],"fov":50,"preset":"fixture","composition_id":"center"}
 var m:=M.make(path,height,5)
 var a:=M.snapshot(cut,height);var b:=a.duplicate(true)
 b.id="k2";b.camera=[6,src2.point.y+height,1]
 m.keys=[a,b];m.key_fractions=[0.0,1.0];M.set_default_timing(m)
 return {"motion":m,"cut":cut}
func pose(a:Node3D,c:Dictionary,m:Dictionary,f:float,profile:Dictionary)->Dictionary:
 var route:=M.route_points(m)
 return M.pose(a,c,Vector3(4,1,10),M.at(route,M.length(route)*f),m.ground_height,m,f,profile)
func run():
 var a:=StairAdapter.new();root.add_child(a)
 var data:=motion(a,1.6);var c:Dictionary=data.cut;var m:Dictionary=data.motion
 var legacy:=M.validate(a,c,Vector3(4,1,10),m)
 ck(legacy.ok and legacy.height_profile.mode=="ground","Legacy missing mode exact")
 var world:=m.duplicate(true);world.follow_ground=false
 var w:=M.validate(a,c,Vector3(4,1,10),world)
 ck(w.ok and w.height_profile.mode=="world","Absolute world accepted")
 ck(absf(pose(a,c,world,0,w.height_profile).camera[1]-1.6)<1e-5,"Actual key route ground not original candidate source")
 ck(absf(pose(a,c,world,.5,w.height_profile).camera[1]-2.05)<1e-5 and absf(pose(a,c,world,1,w.height_profile).camera[1]-2.5)<1e-5,"Absolute smoothstep endpoints and mid")
 ck(absf(pose(a,c,m,.5,legacy.height_profile).camera[1]-2.32)<1e-5,"Follow actual stair height")
 var dead:=m.duplicate(true);dead.ground_deadband=true;dead.ground_player_height=1.6
 var d:=M.validate(a,c,Vector3(4,1,10),dead)
 ck(d.ok and absf(d.height_profile.threshold-.4)<1e-6,"Player quarter threshold")
 var hp:Dictionary=d.height_profile
 ck(absf(H.deadband_y(hp,1.5/8))<1e-6 and absf(H.deadband_y(hp,2.5/8))<1e-6,"First two .18m steps (cumulative .36) suppressed")
 ck(H.deadband_y(hp,3.5/8)>.03 and H.deadband_y(hp,3.5/8)<.54,"Third cumulative step exceeds threshold and gradually follows")
 ck(H.deadband_y(hp,5.5/8)>.3 and H.deadband_y(hp,5.5/8)<.9,"Further staircase steps accumulate")
 ck(absf(H.deadband_y(hp,0))<1e-6 and absf(H.deadband_y(hp,1)-.9)<1e-6,"Exact authored anchors")
 var sample:Array=[]
 for i in 201:sample.append(pose(a,c,dead,float(i)/200,hp))
 var identical:=true
 for i in range(200,-1,-1):identical=identical and sample[i]==pose(a,c,dead,float(i)/200,hp)
 ck(identical,"Reversal/backtracking same profile, no history")
 var max_step:=0.
 for i in range(1,801):max_step=maxf(max_step,absf(H.deadband_y(hp,float(i)/800)-H.deadband_y(hp,float(i-1)/800)))
 ck(max_step<.03,"No raw .18m step snap")
 a.descending=true
 var desc:=motion(a,1.6);var down:Dictionary=desc.motion;down.ground_deadband=true;down.ground_player_height=1.6
 var dv:=M.validate(a,desc.cut,Vector3(4,1,10),down)
 ck(dv.ok,"Descending terrain valid")
 ck(absf(H.deadband_y(dv.height_profile,2.5/8)-.9)<1e-6 and H.deadband_y(dv.height_profile,3.5/8)<.87 and absf(H.deadband_y(dv.height_profile,1))<1e-6,"Descending cumulative and exact end")
 a.descending=false;a.mountain=true
 var closed:=motion(a,1.6);var closed_m:Dictionary=closed.motion
 closed_m.ground_deadband=true;closed_m.ground_player_height=1.6
 var closed_v:=M.validate(a,closed.cut,Vector3(4,1,10),closed_m)
 ck(closed_v.ok,"Closed 0/15/30/45/60/45/30/15/0cm stairs valid")
 var cp:Dictionary=closed_v.height_profile
 ck(absf(H.deadband_y(cp,0))<1e-6 and absf(H.deadband_y(cp,1))<1e-6 and H.deadband_y(cp,.55)>.02 and H.deadband_y(cp,.55)<.6,"Closed filtered height responds to excess and exactly closes")
 var closed_same:=true
 for i in 101:
  var elapsed:=float(i)/20.
  var forward:=M.fraction_at_time(closed_m,elapsed);var backward:=M.fraction_at_time(closed_m,10.-elapsed)
  var fy:float=pose(a,closed.cut,closed_m,forward,cp).camera[1];var by:float=pose(a,closed.cut,closed_m,backward,cp).camera[1]
  closed_same=closed_same and absf(fy-by)<1e-6
 ck(closed_same,"Closed staircase ping-pong uses the same height at each position")
 var before:=pose(a,closed.cut,closed_m,M.fraction_at_time(closed_m,10.-1./60.),cp)
 var end:=pose(a,closed.cut,closed_m,M.fraction_at_time(closed_m,10.),cp)
 var after:=pose(a,closed.cut,closed_m,M.fraction_at_time(closed_m,10.+1./60.),cp)
 ck(absf(before.camera[1]-end.camera[1])<.001 and absf(after.camera[1]-end.camera[1])<.001 and absf(end.camera[1]-1.6)<1e-6,"Closed stair loop has no hysteretic leftover jump")
 a.mountain=false
 var low:=motion(a,.55);var lowm:Dictionary=low.motion
 ck(M.validate(a,low.cut,Vector3(4,1,10),lowm).ok,"Low but valid legacy")
 var low_world:=lowm.duplicate(true);low_world.follow_ground=false
 var low_dead:=lowm.duplicate(true);low_dead.ground_deadband=true;low_dead.ground_player_height=1.6
 ck(not M.validate(a,low.cut,Vector3(4,1,10),low_world).ok,"World route near-ground rejected")
 ck(not M.validate(a,low.cut,Vector3(4,1,10),low_dead).ok,"Deadband near-ground rejected")
 a.hole=true
 ck(not M.validate(a,c,Vector3(4,1,10),world).ok and not M.validate(a,c,Vector3(4,1,10),dead).ok,"Unsupported intermediate never bypassed")
 a.hole=false
 var bad:=m.duplicate(true);bad.follow_ground="false";ck(not M.structure(bad).is_empty(),"Strict bool")
 bad=m.duplicate(true);bad.ground_deadband=true;bad.follow_ground=false;ck(not M.structure(bad).is_empty(),"Deadband disabled with OFF")
 bad=m.duplicate(true);bad.ground_deadband=true;bad.smooth_ground_seams=true;ck(not M.structure(bad).is_empty(),"Conflicting filters refused")
 bad=m.duplicate(true);bad.ground_deadband=true;bad.ground_player_height=INF;ck(not M.structure(bad).is_empty(),"Invalid player height rejected")
 print("HEIGHT_MATH ",checks," checks ",failures," failures; max filtered .01m sample step ",max_step)
 quit(1 if failures else 0)
