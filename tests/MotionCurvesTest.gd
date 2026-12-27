extends SceneTree
const M=preload("res://editor/MotionPath.gd")
var checks:=0
var fails:=0
func _initialize():call_deferred("run")
func ck(ok:bool,n:String):
 checks+=1
 if not ok:fails+=1
 print("CURVE ","PASS " if ok else "FAIL ",n)
func run():
 var straight:Array[Vector2]=[Vector2(0,0),Vector2(1,0),Vector2(2,0)]
 var m:=M.make(straight,1.8,2)
 ck(m.corners.is_empty() and M.route_points(m)==straight,"straight unchanged")
 var sharp:Array[Vector2]=[Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(2,1)]
 m=M.make(sharp,1.8,2)
 var v:=M.route_points(m)
 ck(m.corners.size()==2 and M.points(m)==sharp and v.size()>sharp.size(),"both turn signs rounded, raw unchanged")
 ck(v[0]==sharp[0] and v[-1]==sharp[-1],"endpoints unchanged")
 ck(M.structure(m,false).is_empty(),"new draft valid")
 var p:=M.handle(sharp,m.corners[0],true)
 ck(p.is_equal_approx(Vector2(.75,0)),"initial handle trim")
 var prior:=v.duplicate()
 ck(M.move_handle(m,1,true,Vector2(-100,42)) and absf(m.corners[0].in_trim-.45)<.00001 and M.points(m)==sharp and M.route_points(m)!=prior,"handle projected/clamped, raw unchanged")
 var saved=JSON.parse_string(JSON.stringify(m,"",true,true))
 ck(M.structure(saved,false).is_empty() and M.route_points(saved)==M.route_points(m),"serialized curve deterministic")
 saved.corners[0].in_trim=.9
 ck(not M.structure(saved,false).is_empty(),"reject overlapping/out of bounds trim")
 var near:Array[Vector2]=[Vector2.ZERO,Vector2(.00001,0),Vector2(0,.00001),Vector2(1,1)]
 m=M.make(near,1.8,2)
 ck(m.corners.is_empty() and M.structure(m,false).is_empty(),"near duplicate handled without singularity")
 var legacy:=M.make(sharp,1.8,2);legacy.erase("corners")
 ck(M.route_points(legacy)==sharp and M.structure(legacy,false).is_empty(),"legacy motion remains exact polyline")
 var keyed:=M.make(sharp,1.8,4)
 var k={"id":"a","target_id":"t1","camera":[0.,2.,0.],"look_at":[1.,1.,1.],"ground_height":1.8,"fov":45.,"manual_yaw":0.,"manual_pitch":0.,"composition_id":"center"}
 keyed.keys=[k,k.duplicate(true),k.duplicate(true)]
 keyed.keys[1].id="b";keyed.keys[2].id="c";keyed.keys[1].fov=60;keyed.keys[2].fov=80;keyed.segment_seconds=[1.,3.]
 ck(M.fractions(keyed)==[0.,.5,1.] and M.structure(keyed).is_empty(),"legacy keys uniform")
 ck(M.move_key(keyed,1,.72) and absf(M.fraction_at_time(keyed,1)-.72)<1e-6 and absf(M.fraction_at_time(keyed,7)-.72)<1e-6,"slide changes key distance while timing fixed")
 ck(absf(M.settings({},keyed,.72).fov-60)<.00001,"moved key preserves exact FOV")
 ck(not M.move_key(keyed,0,.5) and not M.move_key(keyed,2,.5),"endpoints immovable")
 ck(M.move_key(keyed,1,1.) and absf(M.fractions(keyed)[1]-.98)<.00001,"neighbor spacing clamp")
 var arc:=M.route_points(keyed)
 var x:=M.at(arc,M.length(arc)*.37)
 ck(absf(M.nearest_fraction(arc,x)-.37)<.00001,"curve nearest point arc fraction")
 var roundtrip=JSON.parse_string(JSON.stringify(keyed,"",true,true))
 ck(M.structure(roundtrip).is_empty() and M.fractions(roundtrip)==M.fractions(keyed),"key fractions roundtrip")
 var hairpin:Array[Vector2]=[Vector2(0,0),Vector2(4,0),Vector2(4,.2),Vector2(0,.2)]
 var hair_len:=M.length(hairpin)
 var prior_fraction:=2.0/hair_len
 var global:=M.nearest_fraction(hairpin,Vector2(2,.11))
 var local:=M.nearest_fraction_near(hairpin,Vector2(2,.11),prior_fraction,.04)
 ck(absf(global*hair_len-6.2)<.001 and absf(local*hair_len-2.0)<.05,"hairpin nearest avoids wrong parallel leg")
 var traveller:=3.95/hair_len
 traveller=M.nearest_fraction_near(hairpin,Vector2(4,.08),traveller,.3)
 ck(traveller*hair_len>4.0 and traveller*hair_len<4.2,"adjacent turn follows path branch")
 print("CURVE ",checks," checks, ",fails," failures")
 quit(1 if fails else 0)
