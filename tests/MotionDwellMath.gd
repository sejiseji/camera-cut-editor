extends SceneTree
const M=preload("res://editor/MotionPath.gd")
const T=preload("res://editor/TrackingCamera.gd")
var n:=0
var fail:=0
func ck(ok:bool,label:String):
 n+=1
 if not ok:fail+=1
 print("DWELL_MATH ","PASS " if ok else "FAIL ",label)
func _initialize():
 var v:Array[Vector2]=[Vector2.ZERO,Vector2(4,0)]
 var m=M.make(v,1.8,4)
 var key={"id":"a","target_id":"t1","camera":[0,1.8,0],"look_at":[4,1,0],"ground_height":1.8,"fov":55.0,"manual_yaw":0.0,"manual_pitch":0.0,"composition_id":"center"}
 m.keys=[key.duplicate(),key.duplicate(),key.duplicate()]
 m.keys[1].id="b";m.keys[2].id="c";m.segment_seconds=[1.0,3.0];m.key_fractions=[0.0,.6,1.0]
 ck(M.structure(m).is_empty() and M.one_way_seconds(m)==4 and M.cycle_seconds(m)==8,"legacy no-wait timing unchanged")
 ck(M.set_dwell(m,1,2.0) and M.structure(m).is_empty() and M.one_way_seconds(m)==6 and M.cycle_seconds(m)==12,"optional wait extends actual time only")
 ck(m.duration==4 and m.segment_seconds==[1.0,3.0],"movement timestamps unchanged")
 ck(M.fraction_at_time(m,1.1)==.6 and M.fraction_at_time(m,2.9)==.6,"forward wait exact intermediate fraction")
 ck(M.fraction_at_time(m,9.1)==.6 and M.fraction_at_time(m,10.9)==.6,"reverse wait exact intermediate fraction")
 ck(is_equal_approx(M.fraction_at_time(m,4.5),.8) and is_equal_approx(M.fraction_at_time(m,6),1) and is_equal_approx(M.fraction_at_time(m,12),0),"continue movement and no endpoint double dwell")
 var longer=m.duplicate(true);M.set_dwell(longer,1,4.0)
 for t in [.5,2.0,4.0,6.0,7.0,10.0,11.5]:
  var adjusted:=M.remap_elapsed(m,longer,t)
  ck(is_equal_approx(M.fraction_at_time(m,t),M.fraction_at_time(longer,adjusted)),"phase continuity at "+str(t))
 ck(not M.set_dwell(m,0,2.0) and not M.set_dwell(m,2,2.0) and not M.set_dwell(m,1,NAN) and not M.set_dwell(m,1,-1) and not M.set_dwell(m,1,31),"invalid wait/endpoint rejected")
 var invalid=m.duplicate(true);invalid.keys[0].dwell_seconds=.1
 ck(not M.structure(invalid).is_empty(),"old JSON validation catches nonzero endpoint")
 invalid=m.duplicate(true);invalid.keys[1].dwell_seconds="1"
 ck(not M.structure(invalid).is_empty(),"string wait invalid")
 var saved=JSON.parse_string(JSON.stringify(m))
 ck(M.structure(saved).is_empty() and M.dwell(saved.keys[1])==2 and M.set_dwell(saved,1,0) and not saved.keys[1].has("dwell_seconds") and M.cycle_seconds(saved)==8,"JSON roundtrip optional zero omission")
 var old_cut={"id":"c1","target_id":"t1","motion":m.duplicate(true)}
 var scene={"targets":[{"id":"t1","point":[0,1,0]}]}
 var no_wait=old_cut.duplicate(true);M.set_dwell(no_wait.motion,1,0)
 ck(T.pin(scene,old_cut)==T.pin(scene,no_wait) and T.pin(scene,no_wait)==T.hash_value({"cut":no_wait,"target":scene.targets[0]}),"tracking pin ignores waits while preserving legacy hash")
 var changed=old_cut.duplicate(true);M.move_key(changed.motion,1,.4)
 ck(T.pin(scene,changed)!=T.pin(scene,old_cut),"tracking pin still invalidates changed geometry")
 ck(M.settings(old_cut,m,.6)==M.settings(no_wait,no_wait.motion,.6),"player-progress pose settings independent of dwell")
 print("DWELL_MATH_END ",n," checks ",fail," failures")
 quit(1 if fail else 0)
