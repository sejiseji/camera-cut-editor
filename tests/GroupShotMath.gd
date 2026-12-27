extends SceneTree
const S=preload("res://editor/ShotClassification.gd")
var checks:=0
var fails:=0
func a(id:String,x:float,z:float,h:=1.65)->Dictionary:
 return {"id":id,"point":[x,0,z],"height":h,"elevation":0,"color":"#FFFFFF"}
func ck(ok:bool,what:String):
 checks+=1
 if not ok:fails+=1
 print("GROUP ", "PASS " if ok else "FAIL ",what)
func _initialize():
 var cut={"camera":[0,1.4,4],"look_at":[0,1.4,0],"fov":55.0}
 var target=Vector3(0,1,0)
 var pair=[a("a1",-.85,0),a("a2",.85,0)]
 var r=S.classify(cut,target,pair)
 ck(r.kind=="group" and r.count==2 and r.relation=="左右並び","two side by side")
 r=S.classify(cut,target,pair+[a("a3",0,-1.5)])
 ck(r.kind=="group" and r.count==3,"three visible actors")
 r=S.classify(cut,target,pair+[a("a3",0,-1.5),a("a4",2.4,-1.0)])
 ck(r.kind=="group" and r.count==4,"group 4")
 r=S.classify(cut,target,pair+[a("a3",100,0),a("a4",0,5)])
 ck(r.count==2,"off-frame and behind camera omitted")
 r=S.classify(cut,target,[a("a1",0,1.0),a("a2",0,-2)])
 ck(r.kind!="group","near larger figure fully covers far figure")
 r=S.classify(cut,target,[a("a1",0,1.0),a("a2",1.2,-2)])
 ck(r.kind=="group","partially separated far figure confirmed")
 r=S.classify(cut,target,pair,16.0/9.0,func(_eye:Vector3,p:Vector3):return p.x>0)
 ck(r.kind!="group","blocked actor omitted")
 r=S.classify(cut,target,pair,16.0/9.0,func(_eye:Vector3,_p:Vector3):return true)
 ck(r.kind=="landscape","all blocked actors no group")
 r=S.classify(cut,target,[a("a1",0,0),a("a2",0,0)])
 ck(r.kind=="landscape","ambiguous coincident figures not counted twice")
 r=S.classify(cut,target,[a("a1",0,0),a("a2",3.70,0)])
 ck(r.kind=="group" and r.count==2,"partly cropped actor with confirmed visible samples counted")
 r=S.classify(cut,target,[a("a1",0,0),a("a2",4.2,0)])
 ck(r.kind!="group","fully outside edge not counted")
 print("GROUP_MATH ",checks," checks ",fails," failures")
 quit(1 if fails else 0)
