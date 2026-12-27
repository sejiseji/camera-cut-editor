extends RefCounted
## Compile editor state into an explicit free-play-only, map-bound contract.
## Real geometry queries run on the physics thread (call from main / physics frame).
const Regions=preload("res://editor/TriggerRegions.gd")
const Tracking=preload("res://editor/TrackingCamera.gd")
const Document=preload("res://editor/Document.gd")
const C=preload("res://editor/Candidates.gd")
const M=preload("res://editor/MotionPath.gd")
const SCHEMA="kamito-gameplay-camera-regions/1"
const MAX_ROWS=256
const STEP=.5
const MAX_SAMPLES=200000

static func fail(reason:String)->Dictionary:return {"ok":false,"reason":reason}
static func test_pose(adapter:Node3D,record:Dictionary,p:Vector2)->Dictionary:
 var pose:=Tracking.pose(adapter,record,p)
 if not pose.ok:return pose
 # A fixed focal point alone is insufficient for free play: player is also visible.
 var player:Vector3=C.vector3(pose.player)
 var test:Dictionary=adapter.validate(C.vector3(pose.camera),player,pose.fov,C.vector3(pose.look_at))
 return pose if test.ok else test

static func compile(adapter:Node3D,scene:Dictionary,trigger:Dictionary,tracking:Dictionary,walkable:Callable,lanes:Array=[])->Dictionary:
 if not walkable.is_valid():return fail("マップ歩行判定が未登録")
 if scene.get("map_id")!=adapter.MAP_ID or scene.get("map_revision")!=adapter.revision:return fail("実マップ版が不一致")
 var structural:=Document.structure(scene)
 if not structural.is_empty():return fail(structural)
 var check:=Regions.validate(trigger,scene)
 if not check.ok:return fail(check.error)
 if trigger.regions.is_empty() or trigger.regions.size()>MAX_ROWS:return fail("領域は1〜256件")
 var tr:=Tracking.validate(tracking,scene,trigger,adapter)
 if not tr.ok:return fail(tr.reason)
 if tr.cache.size()!=trigger.regions.size():return fail("すべての領域に固定または相対追従を設定してください")
 var rows:Array=[];var reports:Array=[];var budget:=0
 for region:Dictionary in trigger.regions:
  if region.condition!="within" or region.shape.kind!="rect":return fail(region.id+": ゲーム用は矩形・領域内のみ")
  var rec:Dictionary=tr.cache.get(region.id,{})
  if rec.is_empty() or rec.cut.has("motion") or rec.row.position not in ["fixed","relative"]:return fail(region.id+": 静止画角の固定または人物相対位置のみ")
  var cut:Dictionary=rec.cut;var gs:=M.settings(cut,{},0)
  var eye:=C.vector3(cut.camera);var focus:Vector3=rec.target
  var static_check:Dictionary=adapter.validate(eye,focus,cut.fov,C.vector3(cut.look_at))
  if not static_check.ok:return fail(region.id+": 元画角が不成立: "+static_check.reason)
  rows.append({"id":region.id,"cut_id":cut.id,"min":Regions.array(Regions.point(region.shape.min)),"max":Regions.array(Regions.point(region.shape.max)),"priority":int(region.priority),"margin":float(region.margin),"dwell":float(region.dwell),"position":rec.row.position,"gaze":rec.row.gaze,"camera":C.array3(eye),"look_at":C.array3(C.vector3(cut.look_at)),"focus":C.array3(focus),"baseline":Regions.array(Regions.point(rec.row.baseline)) if rec.row.position=="relative" else null,"height":rec.height,"fov":gs.fov,"uv":[gs.uv.x,gs.uv.y],"yaw":gs.yaw,"pitch":gs.pitch})
  # Probe the complete inclusive rectangular grid including hysteresis hold area.
  # This is sampled, not proof over a continuous walkable region.
  var a:=Regions.point(region.shape.min)-Vector2.ONE*float(region.margin)
  var b:=Regions.point(region.shape.max)+Vector2.ONE*float(region.margin)
  var nx:=maxi(1,ceili((b.x-a.x)/STEP));var nz:=maxi(1,ceili((b.y-a.y)/STEP))
  budget+=(nx+1)*(nz+1)
  if budget>MAX_SAMPLES:return fail("領域検査点が上限を超過")
  var samples:=0;var rejected:=0;var processed:=0
  for ix in range(nx+1):
   for iz in range(nz+1):
    var p:=Vector2(lerpf(a.x,b.x,float(ix)/nx),lerpf(a.y,b.y,float(iz)/nz))
    processed+=1
    if processed%128==0:await adapter.get_tree().physics_frame
    if Regions.signed_distance(p,check.polygons[region.id])< -float(region.margin)-.00001:continue
    if not walkable.call(adapter,p):rejected+=1;continue
    var posed:=test_pose(adapter,rec,p)
    if not posed.ok:return fail("%s / (%0.2f,%0.2f): %s"%[region.id,p.x,p.y,posed.get("reason","画角不成立")])
    samples+=1
  if samples==0:return fail(region.id+": 歩行可能な検査点なし")
  reports.append({"id":region.id,"valid":samples,"not_walkable":rejected})
 # Optional surveyed lane polylines verify continuity through the actual state machine;
 # lane paths do not become runtime execution fields. Evaluate forward and reverse.
 var route_report:Array=[];var route_budget:=0
 if lanes.size()>MAX_ROWS:return fail("経路検査数が上限を超過")
 for lane in lanes:
  if not lane is Dictionary or not lane.get("points") is Array or lane.points.size()<2:return fail("路地経路形式が不正")
  var samples:Array[Vector2]=[]
  for i in range(lane.points.size()-1):
   if not Regions.pair(lane.points[i]) or not Regions.pair(lane.points[i+1]):return fail("路地経路座標が不正")
   var a:=Regions.point(lane.points[i]);var b:=Regions.point(lane.points[i+1]);var n:=maxi(1,ceili(a.distance_to(b)/.1))
   if samples.size()+n>MAX_SAMPLES:return fail("経路検査点が上限を超過")
   for j in range(n):samples.append(a.lerp(b,float(j)/n))
  samples.append(Regions.point(lane.points[-1]))
  route_budget+=2*samples.size()
  if route_budget>MAX_SAMPLES:return fail("全経路検査点が上限を超過")
  for reverse in [false,true]:
   var ev:=Regions.new();ev.configure(trigger,scene)
   var count:=0;var switches:=0;var last:=""
   for i in samples.size():
    var p:Vector2=samples[samples.size()-1-i] if reverse else samples[i]
    if i%128==0:await adapter.get_tree().physics_frame
    if not walkable.call(adapter,p):return fail("経路は歩行不能: "+str(p))
    var result:=ev.step(p,.1)
    if result.winner_id.is_empty():return fail("経路に未定義の間隙: "+str(p))
    var posed:=test_pose(adapter,tr.cache[result.winner_id],p)
    if not posed.ok:return fail("経路画角不成立: "+str(p)+" / "+posed.reason)
    if result.winner_id!=last:switches+=1;last=result.winner_id
    count+=1
   route_report.append({"id":lane.get("id",""),"reverse":reverse,"samples":count,"switches":switches})
 return {"ok":true,"gameplay":{"schema":SCHEMA,"map_id":scene.map_id,"map_revision":scene.map_revision,"fallback":"existing_game_camera","regions":rows},"report":{"regions":reports,"lane_paths":route_report,"step_m":STEP,"finite_samples_only":true}}
