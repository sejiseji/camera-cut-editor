extends SceneTree
const S=preload("res://editor/ShotClassification.gd")
var checks:=0
var failures:=0
func ck(ok:bool,msg:String):
 checks+=1
 if not ok:failures+=1
 print("SHOT ", "PASS " if ok else "FAIL ",msg)
func actor(h:float,id:="a1")->Dictionary:
 return {"id":id,"point":[0,0,0],"height":h,"elevation":0.0,"color":"#FFFFFF"}
func shot(h:float,d:float,fov:float,eye_y:float,aim_y:float)->Dictionary:
 return S.classify({"camera":[0,eye_y,d],"look_at":[0,aim_y,0],"fov":fov},Vector3(0,1,0),[actor(h)])
func _initialize():
 var short:=shot(1.55,3,30,.8,.8)
 var tall:=shot(1.85,3,30,.8,.8)
 print(short,tall)
 ck(short.kind=="fs" and tall.kind!="fs","same distance/FOV: stature changes frame fit")
 ck(shot(1.65,8,50,1.5,1.5).kind in ["els","ls"],"wide full body small")
 ck(shot(1.65,2,60,1.5,1.5).name.ends_with("目線"),"eye-level relative to actor")
 ck(shot(1.65,3,60,3.8,1.0).name.ends_with("ハイ"),"high angle relative to actor")
 ck(shot(1.65,3,60,.4,1.0).name.ends_with("ロー"),"low angle relative to actor")
 ck(shot(1.65,1,35,1.4,1.4).kind in ["mcu","cu"],"tight upper body crop")
 var cut={"camera":[0,1,3],"look_at":[0,1,0],"fov":55.0}
 ck(S.classify(cut,Vector3(0,1,0),[]).kind=="landscape","no actor neutral landscape")
 ck(S.classify(cut,Vector3(0,1,0),[actor(1.65),actor(1.7,"a2")]).kind=="landscape","ambiguous subjects not portrait")
 cut.look_at=[10,1,3]
 ck(S.classify(cut,Vector3(0,1,0),[actor(1.65)]).kind in ["partial","off"],"off-axis cannot claim full")
 print("SHOT_MATH ",checks," checks ",failures," failures")
 quit(1 if failures else 0)
