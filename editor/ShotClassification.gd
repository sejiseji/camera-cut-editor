extends RefCounted
## Derived presentation only. Never changes a camera candidate, document or identity.
const C=preload("res://editor/Candidates.gd")
const Actors=preload("res://editor/ActorLayout.gd")
const ASSOC_RADIUS=0.35
const ANGLE_LIMIT=8.0
const ASPECT=16.0/9.0
static func project(p:Vector3,eye:Vector3,f:Vector3,r:Vector3,u:Vector3,t:float,aspect:float)->Vector2:
 var relative:=p-eye
 var d:=relative.dot(f)
 if d<=0.05:return Vector2.INF
 return Vector2(.5+relative.dot(r)/(2*d*t*aspect),.5-relative.dot(u)/(2*d*t))
static func classify(cut:Dictionary,target:Vector3,actors:Array,aspect:float=ASPECT,blocked:Callable=Callable())->Dictionary:
 var result:Dictionary={"name":"画角未成立","detail":"画角未成立","subject":"","kind":"invalid"}
 if not cut.get("camera") is Array or not cut.get("look_at") is Array or not cut.has("fov"):return result
 var eye:=C.vector3(cut.camera);var f:Vector3=(C.vector3(cut.look_at)-eye).normalized()
 var r:=f.cross(Vector3.UP).normalized();var u:=r.cross(f).normalized()
 var fov:float=cut.fov
 if r.length_squared()<.5 or not eye.is_finite() or not f.is_finite() or not is_finite(fov) or fov<=0 or fov>=180 or aspect<=0:return result
 var t:=tan(deg_to_rad(fov*.5))
 var optical_angle:=rad_to_deg(asin(clampf(f.y,-1,1)))
 var angle:="俯瞰" if optical_angle < -ANGLE_LIMIT else ("仰角" if optical_angle > ANGLE_LIMIT else "水平")
 var angle_full:="俯角" if optical_angle < -ANGLE_LIMIT else ("仰角" if optical_angle > ANGLE_LIMIT else "水平")
 var visible:=visible_actors(actors,eye,f,r,u,t,aspect,blocked)
 if visible.size()>=2:
  var group_name:="ツーショット" if visible.size()==2 else ("スリーショット" if visible.size()==3 else "グループ")
  var relation:=group_relation(visible)
  var mean_angle:=0.0
  for entry in visible:mean_angle+=float(entry.eye_angle)
  mean_angle/=visible.size()
  angle="ハイ" if mean_angle < -ANGLE_LIMIT else ("ロー" if mean_angle > ANGLE_LIMIT else "目線")
  angle_full="ハイアングル" if angle=="ハイ" else ("ローアングル" if angle=="ロー" else "アイレベル")
  var label:="ツーショット" if visible.size()==2 else ("スリーショット" if visible.size()==3 else "グループ")
  return {"name":label+"・"+angle,"detail":group_name+"（"+str(visible.size())+"人確認） / "+angle_full+" / "+relation+"（仮人物・可視点サンプル推定）","subject":"","kind":"group","count":visible.size(),"relation":relation}
 # Only a uniquely associated placed actor near the original target is a subject.
 var nearby:Array=[]
 if target.is_finite():
  for actor in actors:
   var p:=C.vector3(actor.point)
   if Vector2(p.x-target.x,p.z-target.z).length()<=ASSOC_RADIUS and absf(p.y-(target.y-1.0))<.35:nearby.append(actor)
 if nearby.size()!=1:
  var reason:="対象人物なし" if nearby.is_empty() else "対象人物が複数"
  return {"name":"景観・"+angle,"detail":"景観ショット / "+angle_full+"（"+reason+"。人物のサイズ分類なし）","subject":"","kind":"landscape"}
 var actor:Dictionary=nearby[0]
 if blocked.is_valid() and visible.all(func(a):return a.id!=actor.id):
  return {"name":"景観・"+angle,"detail":"景観ショット / "+angle_full+"（対象人物の可視点を確認できない）","subject":"","kind":"landscape"}
 var foot:=C.vector3(actor.point)+Vector3.UP*float(actor.get("elevation",0))
 var h:float=actor.height
 var half_width:float=h*Actors.width_ratio(actor.get("profile","neutral"))*.5
 var head:=project(foot+Vector3.UP*h,eye,f,r,u,t,aspect)
 var base:=project(foot,eye,f,r,u,t,aspect)
 var eye_delta:=foot+Vector3.UP*h*.93-eye
 var view_angle:=rad_to_deg(atan2(eye_delta.y,Vector2(eye_delta.x,eye_delta.z).length()))
 angle="ハイ" if view_angle < -ANGLE_LIMIT else ("ロー" if view_angle > ANGLE_LIMIT else "目線")
 angle_full="ハイアングル" if angle=="ハイ" else ("ローアングル" if angle=="ロー" else "アイレベル")
 var kind:="partial";var name:="部分";var full:="部分カット（体の切れ方が定型外）"
 if head.is_finite() and base.is_finite():
  var bounds:=Rect2(head,Vector2.ZERO)
  for height in [0.0,h]:
   for side in [-1.0,1.0]:
    var corner:=project(foot+Vector3.UP*height+r*half_width*side,eye,f,r,u,t,aspect)
    if corner.is_finite():bounds=bounds.expand(corner)
  if not bounds.intersects(Rect2(0,0,1,1)):
   name="画面外";full="対象人物が画面外";kind="off"
  elif head.y>=0 and head.y<=1 and head.x>=0 and head.x<=1:
   var head_left:=project(foot+Vector3.UP*h*.91-r*h*.11,eye,f,r,u,t,aspect)
   var head_right:=project(foot+Vector3.UP*h*.91+r*h*.11,eye,f,r,u,t,aspect)
   if not head_left.is_finite() or not head_right.is_finite() or head_left.x<0 or head_right.x>1:
    return {"name":"部分・"+angle,"detail":full+" / "+angle_full+"（頭部の左右が切れているため推定なし）","subject":str(actor.id),"kind":"partial"}
   if base.y<=1 and base.y>=0 and bounds.position.x>=-.02 and bounds.end.x<=1.02:
    var size:=absf(base.y-head.y)
    if size<.20:name="大遠景";full="大遠景（ELS）";kind="els"
    elif size<.55:name="ロング";full="ロングショット（LS）";kind="ls"
    else:name="フル";full="フルショット（FS）";kind="fs"
   elif base.y>1:
    # Determine actual body centerline crossing, perspective-correct.
    var low:=0.0;var high:=1.0
    for i in 18:
     var mid:=(low+high)*.5
     var p:=project(foot+Vector3.UP*h*mid,eye,f,r,u,t,aspect)
     if p.y>1:low=mid
     else:high=mid
    if high>=.18 and high<.43:name="ニー";full="ニーショット（MLS）";kind="mls"
    elif high>=.43 and high<.65:name="ウエスト";full="ウエストショット（MS）";kind="ms"
    elif high>=.65 and high<.83:name="バスト";full="バストショット（MCU）";kind="mcu"
    elif high>=.83 and high<.96:name="アップ";full="クローズアップ（CU・頭部目安）";kind="cu"
 return {"name":name+"・"+angle,"detail":full+" / "+angle_full+"（仮人物の投影推定・遮蔽未判定）","subject":str(actor.id),"kind":kind}

## Conservative screen visibility samples. Depth-ordered full nearer rectangles
## suppress potentially hidden samples (alpha holes may cause under-counts).
## A minimum of two samples confirms a visible figure; tiny slivers aren't counted.
static func visible_actors(actors:Array,eye:Vector3,f:Vector3,r:Vector3,u:Vector3,t:float,aspect:float,blocked:Callable)->Array:
 var frame:=Rect2(0,0,1,1)
 var projected:Array=[]
 for actor in actors:
  var foot:=C.vector3(actor.point)+Vector3.UP*float(actor.get("elevation",0))
  var h:float=actor.height
  var half_width:float=h*Actors.width_ratio(actor.get("profile","neutral"))*.5
  var depth:float=(foot+Vector3.UP*h*.5-eye).dot(f)
  if depth<=.05:continue
  var rect:=Rect2();var first:=true
  for height in [0.0,h]:
   for side in [-1.0,1.0]:
    var p:=project(foot+Vector3.UP*height+r*half_width*side,eye,f,r,u,t,aspect)
    if not p.is_finite():continue
    rect=Rect2(p,Vector2.ZERO) if first else rect.expand(p)
    first=false
  if first or not rect.intersects(frame):continue
  projected.append({"id":actor.id,"depth":depth,"rect":rect,"foot":foot,"h":h})
 projected.sort_custom(func(a,b):return a.depth<b.depth)
 var result:Array=[]
 for i in projected.size():
  var a:Dictionary=projected[i];var hits:=0
  var sample_bounds:=Rect2();var first:=true
  for fraction in [.12,.28,.46,.62,.78,.91]:
   for offset in [0.0,-.10,.10] if fraction>=.46 and fraction<=.78 else [0.0]:
    var point:Vector3=a.foot+Vector3.UP*a.h*fraction+r*a.h*offset
    var sample:=project(point,eye,f,r,u,t,aspect)
    if not frame.has_point(sample):continue
    if blocked.is_valid() and blocked.call(eye,point):continue
    var obscured:=false
    for j in i:
     var near:Dictionary=projected[j]
     if near.depth<=a.depth+.05 and near.rect.has_point(sample):
      obscured=true;break
    if obscured:continue
    hits+=1
    sample_bounds=Rect2(sample,Vector2.ZERO) if first else sample_bounds.expand(sample)
    first=false
    if hits>=2:break
   if hits>=2:break
  if hits>=2:
   var eye_delta:Vector3=a.foot+Vector3.UP*a.h*.93-eye
   var eye_angle:=rad_to_deg(atan2(eye_delta.y,Vector2(eye_delta.x,eye_delta.z).length()))
   result.append({"id":a.id,"depth":a.depth,"rect":a.rect.intersection(frame),"sample_bounds":sample_bounds,"hits":hits,"eye_angle":eye_angle})
 return result

static func group_relation(visible:Array)->String:
 var depth_min:=INF;var depth_max:=0.0;var x_min:=1.0;var x_max:=0.0
 var overlapping:=false
 for i in visible.size():
  var a:Dictionary=visible[i]
  depth_min=minf(depth_min,a.depth);depth_max=maxf(depth_max,a.depth)
  var x:float=a.rect.get_center().x
  x_min=minf(x_min,x);x_max=maxf(x_max,x)
  for j in i:
   if a.rect.intersects(visible[j].rect):overlapping=true
 var depth_apart:=depth_max-depth_min>=.5 and depth_max/maxf(depth_min,.05)>=1.3
 if depth_apart and (overlapping or x_max-x_min<.10):return "前後配置"
 if not depth_apart and not overlapping and x_max-x_min>=.10:return "左右並び"
 return "複数位置"
