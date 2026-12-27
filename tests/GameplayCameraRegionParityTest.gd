extends SceneTree
## Differential test against the original state-machine loop. No native module,
## private map, renderer or third-party project is required.
const K=preload("res://GameplayCameraRegions.gd")
class Geo extends Node3D:
 func ground_at(p:Vector2)->Dictionary:return {"ok":true,"point":Vector3(p.x,0.,p.y)}
 func validate(_eye:Vector3,_subject:Vector3,_fov:float,_gaze:Vector3,_aspect:float)->Dictionary:return {"ok":true}
const MAP="test/selection"
const REV="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
var failures:=0
var samples:=0
func _initialize():call_deferred("run")
func row(i:int)->Dictionary:
 var inset=float(i%8)*.005
 return {"id":"r%03d"%i,"cut_id":"c1","min":[-2.+inset,-2.+inset],"max":[2.-inset,2.-inset],"priority":i%11,"margin":float(i%4)*.1,"dwell":float(i%7)/60.,"position":"fixed","gaze":"focus","camera":[-1.,1.5,3.],"look_at":[1.,1.,0.],"focus":[1.,1.,0.],"baseline":null,"height":1.5,"fov":55.,"uv":[.5,.5],"yaw":0.,"pitch":0.}
func reference(rows:Array,states:Dictionary,p:Vector2,dt:float,initial:bool)->Dictionary:
 var winner:Dictionary={}
 for r:Dictionary in rows:
  var s:Dictionary=states[r.id]
  var sd:=K.signed_distance(p,r)
  if initial:
   s.inside=sd>=float(r.margin);s.pending=s.inside;s.age=0.
  else:
   var desired:bool=sd>=-float(r.margin) if s.inside else sd>=float(r.margin)
   if desired==s.inside:s.pending=desired;s.age=0.
   else:
    if desired!=s.pending:s.pending=desired;s.age=0.
    else:s.age+=dt
    if s.age+1e-9>=float(r.dwell):s.inside=desired;s.age=0.
  if winner.is_empty() and s.inside:winner=r
 return winner
func trial(core,data:Dictionary,geo:Node3D,points:Array[Vector2],steps:Array[float]):
 var err:String=core.configure(data,geo,MAP,REV)
 if not err.is_empty():printerr(err);failures+=1;return
 var expected:Dictionary=core.states.duplicate(true)
 for i in points.size():
  var got:Dictionary=core.select_region(points[i],steps[i])
  var want:Dictionary=reference(core.rows,expected,points[i],steps[i],i==0)
  samples+=1
  if got!=want or core.states!=expected or core.initial:
   failures+=1
   if failures<5:printerr("Mismatch i=",i," p=",points[i]," dt=",steps[i]," expected=",want.get("id")," got=",got.get("id"))
func run():
 var geo=Geo.new();root.add_child(geo);var core=K.new()
 var data={"schema":K.SCHEMA,"map_id":MAP,"map_revision":REV,"fallback":"existing_game_camera","regions":[]}
 for i in 256:data.regions.append(row(i))
 data.regions.reverse() # configure must retain priority/id ordering
 var points:Array[Vector2]=[];var steps:Array[float]=[];var rng=RandomNumberGenerator.new();rng.seed=7129
 for i in 2400:
  if i%10<4:points.append(Vector2(-2+(float(i%8)*.005)+(float(i%4)*.1),rng.randf_range(-2,2)))
  elif i%10<7:points.append(Vector2(2+rng.randf_range(-.5,.5),2+rng.randf_range(-.5,.5)))
  else:points.append(Vector2(rng.randf_range(-2.5,2.5),rng.randf_range(-2.5,2.5)))
  steps.append([0.,1./60.,.05,.2][i%4])
 trial(core,data,geo,points,steps)
 # Reconfigure a different map layout, at origin & exact/tiny exterior margins.
 var r:=row(0);r.min=[0.,0.];r.max=[1.,1.];r.margin=0.;r.dwell=.12
 data.regions=[r]
 points=[Vector2(-1e-30,0),Vector2.ZERO,Vector2.ZERO,Vector2(1,1),Vector2(1.000001,1),Vector2(1.000001,1),Vector2(1,1),Vector2(-1e-30,0)]
 steps=[0.,.1,.2,.0,.2,.2,.2,.3]
 trial(core,data,geo,points,steps)
 # Spawn directly inside and repeated valid reload, no prior dwell delay.
 points=[Vector2(.5,.5),Vector2(-1e-30,0),Vector2(-.1,-.1),Vector2(.5,.5)]
 steps=[0.,.06,.12,.2]
 trial(core,data,geo,points,steps)
 print("REGION_PARITY samples=",samples," failures=",failures)
 quit(1 if failures else 0)
