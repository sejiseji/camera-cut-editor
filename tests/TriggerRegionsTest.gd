extends SceneTree
const R=preload("res://editor/TriggerRegions.gd")
var checks:=0
var failures:=0
func _initialize():call_deferred("run")
func check(ok:bool,label:String):
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",label)
func row(id:String,cut:String,condition:String,p:int,d:float=.1,h:float=.1)->Dictionary:
	return {"id":id,"cut_id":cut,"condition":condition,"priority":p,"dwell":d,"margin":h,"shape":R.rectangle(Vector2.ZERO,Vector2(5,5))}
func run():
	var scene={"map_id":"test","map_revision":"r1","cuts":[{"id":"c1"},{"id":"c2","motion":{}}]}
	var d:=R.doc_for(scene)
	d.regions=[row("r1","c1","enter",10),row("r2","c2","within",20)]
	check(R.validate(d,scene).ok,"Static and motion cut references")
	var invalid:=d.duplicate(true)
	invalid.regions[0].cut_id="missing"
	check(not R.validate(invalid,scene).ok,"Unknown cut refused")
	invalid=d.duplicate(true);invalid.map_revision="wrong"
	check(not R.validate(invalid,scene).ok,"Map revision refused")
	check(not R.polygon(R.rectangle(Vector2.ZERO,Vector2(.1,5))).ok,"Degenerate rect refused")
	var knots=[R.knot(Vector2(0,0),Vector2(1,0)),R.knot(Vector2(5,0),Vector2(5,1)),R.knot(Vector2(5,5),Vector2(4,5)),R.knot(Vector2(0,5),Vector2(0,4))]
	var curve={"kind":"bezier","knots":knots}
	var result:=R.polygon(curve)
	check(result.ok and result.points.size()>4,"Real cubic flatten")
	var crossed={"kind":"bezier","knots":[R.knot(Vector2(0,0),Vector2(0,0)),R.knot(Vector2(5,5),Vector2(5,5)),R.knot(Vector2(0,5),Vector2(0,5)),R.knot(Vector2(5,0),Vector2(5,0))]}
	check(not R.polygon(crossed).ok,"Self-crossing rejected")
	var evaluator:=R.new()
	check(evaluator.configure(d,scene).is_empty(),"Configure")
	check(evaluator.step(Vector2(-1,1),.2).cut_id=="","Outside")
	check(evaluator.step(Vector2(1,1),.05).cut_id=="","First inside awaits dwell")
	check(evaluator.step(Vector2(1,1),.05).cut_id=="","Still dwell")
	var entered:=evaluator.step(Vector2(1,1),.05)
	check(entered.cut_id=="c2" and entered.events.size()==2,"Priority deterministic winner")
	check(evaluator.step(Vector2(-.05,1),.2).cut_id=="c2","Hysteresis prevents edge chatter")
	check(evaluator.step(Vector2(-1,1),.1).cut_id=="c2","Exit dwell")
	check(evaluator.step(Vector2(-1,1),.1).cut_id=="","Exit completes")
	d.regions=[row("exit","c1","exit",10,0,.1)]
	evaluator.configure(d,scene)
	check(evaluator.step(Vector2(1,1),.1).cut_id=="","Exit rule not enter")
	check(evaluator.step(Vector2(-1,1),.1).cut_id=="c1","Exit fires once")
	check(evaluator.step(Vector2(-1,1),.1).cut_id=="","Exit not repeated")
	d.regions=[row("z","c1","within",10,0),row("a","c2","within",10,0)]
	evaluator.configure(d,scene)
	check(evaluator.step(Vector2(1,1),.1).winner_id=="a","Stable equal-priority tie")
	print("TRIGGER_REGIONS ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
