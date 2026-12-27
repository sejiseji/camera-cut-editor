extends RefCounted
## Generic Godot 4 gameplay camera consumer.
## Map-specific authority is injected: ground_at(Vector2) -> {ok,point},
## validate(eye,subject,fov,gaze,aspect) -> {ok,reason}.
## Called once per physics tick after native camera policy; restore_stock()
## before the native camera policy next tick. No own input, scene, audio, clock.
const Composition=preload("res://GameplayCameraComposition.gd")
const SCHEMA="kamito-gameplay-camera-regions/1"
const BUNDLE_SCHEMA="kamito-gameplay-camera-bundle/1"
const MAX_ROWS=256
const MAX_BYTES=1048576
const FIELDS=["id","cut_id","min","max","priority","margin","dwell","position","gaze","camera","look_at","focus","baseline","height","fov","uv","yaw","pitch"]
var rows:Array=[]
var states:Dictionary={}
# Region geometry is immutable between configure() calls. Keep the exact
# Vector2 quantization of signed_distance; callers should reconfigure edits.
var region_lows:=PackedVector2Array()
var region_highs:=PackedVector2Array()
var geometry:Node3D
var map_id:=""
var map_revision:=""
var ready:=false
var initial:=true
var winner_id:=""
var applied_id:=""
var status:="existing"
var reason:=""
var last_good:Dictionary={}
var stock:Dictionary={}
var stock_camera:Camera3D
var transitions:=0
var applied_frames:=0
var held_frames:=0
var invalid_frames:=0
var outside_frames:=0
var last_tick_usec:=0
var near_plane:=.15
var far_plane:=2000.
var last_proposal:Dictionary={}
static func finite(v:Variant)->bool:return (v is int or v is float) and is_finite(float(v)) and absf(float(v))<=100000.
static func tuple(v:Variant,count:int)->bool:
 if not v is Array or v.size()!=count:return false
 for x in v:
  if not finite(x):return false
 return true
static func v2(v:Array)->Vector2:return Vector2(v[0],v[1])
static func v3(v:Array)->Vector3:return Vector3(v[0],v[1],v[2])
static func hex64(s:Variant)->bool:
 if not s is String or s.length()!=64:return false
 for c in s:
  if not "0123456789abcdef".contains(c):return false
 return true
static func id_ok(s:Variant)->bool:
 if not s is String or s.strip_edges()!=s or s.is_empty() or s.length()>64:return false
 for i in s.length():
  if s.unicode_at(i)<32 or s.unicode_at(i)==127:return false
 return true
static func keys_exact(d:Dictionary,keys:Array)->bool:
 if d.size()!=keys.size():return false
 for key in keys:
  if not d.has(key):return false
 return true
static func bounded(v:Variant,lo:float,hi:float)->bool:return finite(v) and float(v)>=lo and float(v)<=hi
static func signed_distance(p:Vector2,row:Dictionary)->float:
 var a:=v2(row.min);var b:=v2(row.max)
 var q:=Vector2(maxf(maxf(a.x-p.x,p.x-b.x),0.),maxf(maxf(a.y-p.y,p.y-b.y),0.))
 return -q.length() if q.length_squared()>0. else minf(minf(p.x-a.x,b.x-p.x),minf(p.y-a.y,b.y-p.y))
static func validate_data(d:Variant,expected_id:String,expected_revision:="")->String:
 if not id_ok(expected_id):return "検査側map_id不正"
 if not d is Dictionary or not keys_exact(d,["schema","map_id","map_revision","fallback","regions"]):return "カメラ設定の構造が不正"
 if d.schema!=SCHEMA or d.map_id!=expected_id or not hex64(d.map_revision) or (not expected_revision.is_empty() and d.map_revision!=expected_revision) or d.fallback!="existing_game_camera":return "カメラ設定のマップ・版・形式不一致"
 if not d.regions is Array or d.regions.is_empty() or d.regions.size()>MAX_ROWS:return "カメラ領域数が範囲外"
 var seen:Dictionary={}
 for r in d.regions:
  if not r is Dictionary or not keys_exact(r,FIELDS):return "領域行の構造不正"
  if not id_ok(r.id) or not id_ok(r.cut_id) or seen.has(r.id):return "領域ID不正・重複"
  seen[r.id]=true
  if not tuple(r.min,2) or not tuple(r.max,2):return "矩形座標不正"
  var size:=v2(r.max)-v2(r.min)
  if size.x<.2 or size.y<.2:return "矩形の幅・高さが不足"
  if not bounded(r.priority,0,1000) or float(r.priority)!=float(int(r.priority)) or not bounded(r.margin,0,.5) or not bounded(r.dwell,0,5):return "領域条件不正"
  if minf(size.x,size.y)<=2.*float(r.margin):return "境界余裕で入域消失"
  if r.position not in ["fixed","relative"] or r.gaze not in ["focus","player"]:return "位置・注視方式が不正"
  if not tuple(r.camera,3) or not tuple(r.look_at,3) or not tuple(r.focus,3) or not bounded(r.height,.5,10.) or not bounded(r.fov,15.,100.):return "カメラ座標・高さ・画角不正"
  if v3(r.camera).distance_to(v3(r.look_at))<.001:return "視線不正"
  if not tuple(r.uv,2) or not bounded(r.uv[0],0.,1.) or not bounded(r.uv[1],0.,1.) or not bounded(r.yaw,-15.,15.) or not bounded(r.pitch,-15.,15.):return "構図・微調整不正"
  if r.position=="relative":
   if not tuple(r.baseline,2) or signed_distance(v2(r.baseline),r)<float(r.margin):return "人物基準点が領域内にない"
  elif r.baseline!=null:return "固定カメラの不要な基準点"
 return ""
static func file_valid(path:String)->bool:
 var f:=FileAccess.open(path,FileAccess.READ)
 if f==null:return false
 var n:=f.get_length();f.close()
 return n>0 and n<=MAX_BYTES
static func checked_json(path:String)->Variant:
 var parser:=JSON.new()
 return parser.data if parser.parse(FileAccess.get_file_as_string(path))==OK else null
static func read_bundle(folder:String,expected_id:String)->Dictionary:
 var manifest_path:=folder.path_join("manifest.json")
 var game_path:=folder.path_join("gameplay.json")
 var lean_path:=folder.path_join("Gameplay.lean")
 if not FileAccess.file_exists(manifest_path) and not FileAccess.file_exists(game_path) and not FileAccess.file_exists(lean_path):return {"ok":false,"absent":true,"reason":""}
 for p in [manifest_path,game_path,lean_path]:
  if not file_valid(p):return {"ok":false,"reason":"カメラ設定ファイル不足・サイズ不正"}
 var m:Variant=checked_json(manifest_path)
 if not m is Dictionary or not keys_exact(m,["schema","map_id","map_revision","gameplay_sha256","lean_sha256"]) or m.schema!=BUNDLE_SCHEMA or m.map_id!=expected_id or not hex64(m.map_revision) or not hex64(m.gameplay_sha256) or not hex64(m.lean_sha256):
  return {"ok":false,"reason":"カメラ設定manifest不正"}
 if FileAccess.get_sha256(game_path)!=m.gameplay_sha256 or FileAccess.get_sha256(lean_path)!=m.lean_sha256:return {"ok":false,"reason":"カメラ設定hash不一致"}
 var d:Variant=checked_json(game_path)
 var error:=validate_data(d,expected_id,m.map_revision)
 if not error.is_empty():return {"ok":false,"reason":error}
 return {"ok":true,"data":d}
func configure(data:Dictionary,map_geometry:Node3D,expected_id:String,actual_revision:String,camera_near:=.15,camera_far:=2000.)->String:
 if not hex64(actual_revision):return "実地形署名未確認"
 if not bounded(camera_near,.01,10.) or not bounded(camera_far,camera_near+.01,100000.):return "カメラ検査クリップ範囲不正"
 var err:=validate_data(data,expected_id,actual_revision)
 if not err.is_empty():return err
 if not is_instance_valid(map_geometry) or not map_geometry.has_method("ground_at") or not map_geometry.has_method("validate"):return "カメラ検査アダプタ不正"
 geometry=map_geometry;map_id=expected_id;map_revision=actual_revision;near_plane=camera_near;far_plane=camera_far
 rows=data.regions.duplicate(true)
 rows.sort_custom(func(a:Dictionary,b:Dictionary):return a.priority>b.priority if a.priority!=b.priority else String(a.id)<String(b.id))
 states.clear();region_lows.clear();region_highs.clear()
 for r in rows:
  states[r.id]={"inside":false,"pending":false,"age":0.}
  region_lows.append(v2(r.min));region_highs.append(v2(r.max))
 initial=true;ready=true;winner_id="";applied_id="";last_good={};stock={};stock_camera=null;status="existing";reason=""
 return ""
func select_region(p:Vector2,dt:float)->Dictionary:
 var selected:Dictionary={}
 for i in rows.size():
  var row:Dictionary=rows[i]
  var state:Dictionary=states[row.id]
  var a:=region_lows[i];var b:=region_highs[i]
  # Outside a rectangle the signed distance is strictly negative; margin is
  # nonnegative. An already-empty state remains empty, even on initial load.
  # Never skip pending/inside states (they may need dwell/exit updates).
  if not state.inside and not state.pending and state.age==0. and (p.x<a.x or p.x>b.x or p.y<a.y or p.y>b.y):continue
  var q:=Vector2(maxf(maxf(a.x-p.x,p.x-b.x),0.),maxf(maxf(a.y-p.y,p.y-b.y),0.))
  var sd:float=-q.length() if q.length_squared()>0. else minf(minf(p.x-a.x,b.x-p.x),minf(p.y-a.y,b.y-p.y))
  if initial:
   # First loaded/spawned point is already a state, not an entry event.
   # This avoids a false legacy frame before dwell on spawn.
   state.inside=sd>=float(row.margin);state.pending=state.inside;state.age=0.
  else:
   var desired:bool=sd>=-float(row.margin) if state.inside else sd>=float(row.margin)
   if desired==state.inside:
    state.pending=desired;state.age=0.
   else:
    if desired!=state.pending:
     state.pending=desired;state.age=0.
    else:state.age+=dt
    if state.age+1e-9>=float(row.dwell):
     state.inside=desired;state.age=0.
  if selected.is_empty() and state.inside:selected=row
 initial=false
 return selected
static func failure(text:String)->Dictionary:return {"ok":false,"reason":text}
func valid_pose(eye:Vector3,look:Vector3,subject:Vector3,fov:float,aspect:float,focus:Vector3=Vector3.INF)->Dictionary:
 if not eye.is_finite() or not look.is_finite() or not subject.is_finite() or not bounded(fov,15.,100.) or not bounded(aspect,.01,100.) or eye.distance_to(look)<.001 or absf((look-eye).normalized().y)>.98:return failure("安全な光軸・画角が不成立")
 var check:Dictionary=geometry.validate(eye,subject,fov,look,aspect)
 if not check.get("ok",false):return failure(str(check.get("reason","人物の画角検査不成立")))
 if focus.is_finite() and focus.distance_to(subject)>.001:
  var fc:Dictionary=geometry.validate(eye,focus,fov,look,aspect)
  if not fc.get("ok",false):return failure(str(fc.get("reason","固定注視点検査不成立")))
 return {"ok":true}
func proposal(row:Dictionary,foot:Vector3,target_height:float,aspect:float)->Dictionary:
 var p:=Vector2(foot.x,foot.z)
 var ground:Dictionary=geometry.ground_at(p)
 if not ground.get("ok",false):return failure(str(ground.get("reason","人物の地面未確認")))
 if absf(ground.point.y-foot.y)>.12:return failure("実人物と検査地面の高さ不一致")
 var subject:=foot+Vector3.UP*target_height
 var eye:=v3(row.camera)
 var original:Dictionary=geometry.ground_at(Vector2(eye.x,eye.z))
 if not original.get("ok",false) or absf(eye.y-original.point.y-float(row.height))>.02:return failure("元カメラ高さと検査地面不一致")
 if row.position=="relative":
  var at:=Vector2(eye.x,eye.z)+p-v2(row.baseline)
  var support:Dictionary=geometry.ground_at(at)
  if not support.get("ok",false):return failure(str(support.get("reason","相対位置の地面未確認")))
  eye=support.point+Vector3.UP*float(row.height)
 var focus:=v3(row.focus)
 var optical:=v3(row.look_at)
 if row.position!="fixed" or row.gaze!="focus":
  var aim:=subject if row.gaze=="player" else focus
  var solution:=Composition.solve(eye,aim,float(row.fov),v2(row.uv),aspect)
  if not solution.ok:return solution
  var fine:=Composition.adjust(eye,solution.look_at,float(row.yaw),float(row.pitch))
  if not fine.ok:return fine
  optical=fine.look_at
 var check:=valid_pose(eye,optical,subject,float(row.fov),aspect,focus if row.gaze=="focus" else Vector3.INF)
 if not check.ok:return check
 return {"ok":true,"id":row.id,"camera":eye,"look_at":optical,"fov":float(row.fov)}
static func snapshot(camera:Camera3D)->Dictionary:
 return {"transform":camera.global_transform,"projection":camera.projection,"fov":camera.fov,"size":camera.size,"near":camera.near,"far":camera.far,"v_offset":camera.v_offset,"h_offset":camera.h_offset,"keep_aspect":camera.keep_aspect,"frustum_offset":camera.frustum_offset,"cull_mask":camera.cull_mask}
static func restore(camera:Camera3D,data:Dictionary)->void:
 camera.projection=data.projection;camera.fov=data.fov;camera.size=data.size
 camera.near=data.near;camera.far=data.far;camera.v_offset=data.v_offset;camera.h_offset=data.h_offset
 camera.keep_aspect=data.keep_aspect;camera.frustum_offset=data.frustum_offset;camera.cull_mask=data.cull_mask;camera.global_transform=data.transform
func restore_stock(camera:Camera3D)->void:
 if not stock.is_empty() and is_instance_valid(stock_camera) and stock_camera==camera:
  restore(camera,stock)
 stock={};stock_camera=null
func apply(camera:Camera3D,pose:Dictionary)->void:
 stock=snapshot(camera);stock_camera=camera
 camera.projection=Camera3D.PROJECTION_PERSPECTIVE;camera.keep_aspect=Camera3D.KEEP_HEIGHT
 camera.fov=pose.fov;camera.near=near_plane;camera.far=far_plane;camera.v_offset=0.;camera.h_offset=0.
 camera.look_at_from_position(pose.camera,pose.look_at,Vector3.UP)
func step(player_foot:Vector3,target_height:float,camera:Camera3D,delta:float)->bool:
 var started:=Time.get_ticks_usec()
 if not ready:return false
 if not player_foot.is_finite() or not bounded(target_height,.1,4.) or not is_instance_valid(camera) or not bounded(delta,0.,1.):
  status="fallback_invalid";reason="人物・カメラ時刻の入力不正";applied_id="";last_good={};invalid_frames+=1;return false
 var rect:=camera.get_viewport().get_visible_rect()
 if rect.size.y<=0 or rect.size.x<=0:
  status="fallback_invalid";reason="表示範囲不正";applied_id="";last_good={};invalid_frames+=1;return false
 var aspect:=rect.size.x/rect.size.y
 var row:=select_region(Vector2(player_foot.x,player_foot.z),delta)
 var previous_status:=status;var previous_id:=winner_id
 winner_id=str(row.get("id",""));last_proposal={}
 if row.is_empty():
  status="existing";reason="";applied_id="";last_good={};outside_frames+=1
 else:
  var pose:=proposal(row,player_foot,target_height,aspect)
  last_proposal=pose.duplicate(true)
  if pose.ok:
   apply(camera,pose);last_good=pose;status="applied";reason="";applied_id=pose.id;applied_frames+=1
  else:
   reason=pose.reason;status="fallback_invalid";applied_id="";invalid_frames+=1
   # Retaining a previous good pose is safe only if it still passes for the
   # player's CURRENT location. Never hold through a wall or crop on failure.
   if not last_good.is_empty():
    var prior:=valid_pose(last_good.camera,last_good.look_at,player_foot+Vector3.UP*target_height,last_good.fov,aspect)
    if prior.ok:
     apply(camera,last_good);status="held";applied_id=last_good.id;held_frames+=1
    else:last_good={}
 if previous_status!=status or previous_id!=winner_id:
  transitions+=1
  print("GAMEPLAY_CAMERA ",status," winner=",winner_id," applied=",applied_id," reason=",reason)
 last_tick_usec=Time.get_ticks_usec()-started
 return status in ["applied","held"]
