extends RefCounted
const C=preload("res://editor/Candidates.gd")
const Composition=preload("res://editor/Composition.gd")
const Presets=preload("res://editor/CompositionPresets.gd")
const HeightProfile=preload("res://editor/MotionHeightProfile.gd")
const SCHEMA="kamito-camera-motion/1"
const STEP=0.10
const MAX_LENGTH=100.0
const MAX_POINTS=500
const CORNER_ANGLE=60.0
const TRIM_FRACTION=.45
const TRIM_MAX=.75
const TRIM_MIN=.005
const FLAT_STEP=.035
const FLAT_ERROR=.002
const FLAT_CAP=8192
const KEY_MIN_SPACING=.02
const MAX_DWELL=30.0
const MAX_DWELL_TOTAL=60.0
const DWELL_STEP=.1
static func flat(p:Vector3)->Vector2:return Vector2(p.x,p.z)
static func points(m:Dictionary)->Array[Vector2]:
 var out:Array[Vector2]=[]
 for p in m.points:out.append(Vector2(p[0],p[1]))
 return out
static func length(v:Array[Vector2])->float:
 var total:=0.0
 for i in range(1,v.size()):total+=v[i].distance_to(v[i-1])
 return total
# The point array is the original pen stroke; curves are derived separately.
# Per-corner values are lengths in metres along the adjacent raw segments.
static func trim_limit(a:Vector2,b:Vector2)->float:
 return minf(TRIM_MAX,a.distance_to(b)*TRIM_FRACTION)
static func eligible(v:Array[Vector2],i:int)->bool:
 if i<=0 or i>=v.size()-1:return false
 var a:=v[i]-v[i-1];var b:=v[i+1]-v[i]
 return a.length()>=TRIM_MIN/TRIM_FRACTION and b.length()>=TRIM_MIN/TRIM_FRACTION and absf(rad_to_deg(a.angle_to(b)))>=CORNER_ANGLE
static func automatic_corners(v:Array[Vector2])->Array:
 var result:Array=[]
 for i in range(1,v.size()-1):
  if eligible(v,i):
   result.append({"index":i,"in_trim":maxf(TRIM_MIN,minf(TRIM_MAX,v[i].distance_to(v[i-1])*.25)),"out_trim":maxf(TRIM_MIN,minf(TRIM_MAX,v[i].distance_to(v[i+1])*.25))})
 return result
static func handle(v:Array[Vector2],corner:Dictionary,incoming:bool)->Vector2:
 var i:int=corner.index
 var edge:=v[i-1] if incoming else v[i+1]
 return v[i]+(edge-v[i]).normalized()*float(corner.in_trim if incoming else corner.out_trim)
static func move_handle(m:Dictionary,index:int,incoming:bool,p:Vector2)->bool:
 if not p.is_finite():return false
 var v:=points(m)
 for corner in m.get("corners",[]):
  if int(corner.index)!=index:continue
  var edge:=v[index-1] if incoming else v[index+1]
  var d:=clampf((p-v[index]).dot((edge-v[index]).normalized()),TRIM_MIN,trim_limit(v[index],edge))
  corner["in_trim" if incoming else "out_trim"]=d
  return true
 return false
static func corner_error(m:Dictionary)->String:
 if not m.has("corners"):return ""
 if not m.corners is Array or m.corners.size()>MAX_POINTS-2:return "曲線ハンドル配列が不正です"
 var v:=points(m)
 var expected:=automatic_corners(v)
 if m.corners.size()!=expected.size():return "急角部分の曲線ハンドルが不足しています"
 for j in m.corners.size():
  var c=m.corners[j]
  if not c is Dictionary or not finite(c.get("index")) or int(c.index)!=c.index or int(c.index)!=int(expected[j].index):return "曲線ハンドルの位置が不正です"
  var i:=int(c.index)
  for field in ["in_trim","out_trim"]:
   var edge:=v[i-1] if field=="in_trim" else v[i+1]
   if not finite(c.get(field)) or float(c[field])<TRIM_MIN or float(c[field])>trim_limit(v[i],edge)+.00001:return "曲線ハンドルが隣の線分を越えています"
 return ""
static func push_unique(out:Array[Vector2],p:Vector2)->void:
 if out.is_empty() or out[-1].distance_squared_to(p)>1e-14:out.append(p)
static func route_points(m:Dictionary)->Array[Vector2]:
 var v:=points(m)
 if not m.has("corners") or m.corners.is_empty():return v
 var corners:Dictionary={}
 for c in m.corners:corners[int(c.index)]=c
 var out:Array[Vector2]=[v[0]]
 for i in range(1,v.size()-1):
  if not corners.has(i):
   push_unique(out,v[i]);continue
  var k:Dictionary=corners[i]
  var a:=handle(v,k,true);var b:=v[i];var c:=handle(v,k,false)
  push_unique(out,a)
  # Quadratic derivative maximum <= 2*max(control-edge length).
  # On a uniform chord, deviation <= |a-2b+c|/(4*n*n).
  var n:=maxi(2,maxi(ceili(2*maxf(a.distance_to(b),b.distance_to(c))/FLAT_STEP),ceili(sqrt((a-2*b+c).length()/(4*FLAT_ERROR)))))
  if out.size()+n+1>FLAT_CAP:return []
  for j in range(1,n+1):
   var t:=float(j)/n
   push_unique(out,a.lerp(b,t).lerp(b.lerp(c,t),t))
 push_unique(out,v[-1])
 return out if out.size()<=FLAT_CAP else []
static func make(v:Array[Vector2],height:float,seconds:float)->Dictionary:
 var p:Array=[]
 for x in v:p.append([x.x,x.y])
 return {"schema":SCHEMA,"points":p,"ground_height":height,"duration":seconds,"loop":"pingpong","interpolation":"piecewise-linear-arc-length-cosine-ease","gaze":"track-subject-composition","units":"m","corners":automatic_corners(v)}
static func finite(v:Variant)->bool:return (v is float or v is int) and is_finite(float(v))
static func structure(m:Variant,require_keys:bool=true)->String:
 if not m is Dictionary or m.get("schema")!=SCHEMA:return "動線形式が不正です"
 if m.get("loop")!="pingpong" or m.get("gaze")!="track-subject-composition" or m.get("interpolation")!="piecewise-linear-arc-length-cosine-ease" or m.get("units")!="m":return "動線方式が不正です"
 if not finite(m.get("duration")) or m.duration<1 or m.duration>60:return "動線の片道尺は1〜60秒です"
 if not finite(m.get("ground_height")) or m.ground_height<.5 or m.ground_height>10:return "動線の地上高が不正です"
 if not m.get("points") is Array or m.points.size()<2 or m.points.size()>MAX_POINTS:return "動線の点数が不正です"
 for p in m.points:
  if not p is Array or p.size()!=2 or not finite(p[0]) or not finite(p[1]) or absf(p[0])>100000 or absf(p[1])>100000:return "動線座標が不正です"
 var ce:=corner_error(m)
 if not ce.is_empty():return ce
 if route_points(m).size()<2:return "曲線展開上限を超えています"
 if height_mode(m).is_empty():return "地面高追従・段差抑制の指定が不正です"
 if (require_keys or height_mode(m)!="ground") and not m.has("keys"):return "動線確定には画角キーが2件必要です"
 if m.has("key_fractions") and not m.has("keys"):return "画角キー位置だけを保存できません"
 if m.has("keys"):
  if not m.keys is Array or m.keys.size()<2 or m.keys.size()>12:return "画角キーは2〜12件です"
  if not m.get("segment_seconds") is Array or m.segment_seconds.size()!=m.keys.size()-1:return "画角キー間時間が不正です"
  var sum:=0.0
  for seconds in m.segment_seconds:
   if not finite(seconds) or seconds<.1 or seconds>60:return "画角キー間時間は0.1〜60秒です"
   sum+=float(seconds)
  if absf(sum-float(m.duration))>.00001:return "画角キー間時間の合計が一致しません"
  var fraction_issue:=fraction_error(m)
  if not fraction_issue.is_empty():return fraction_issue
  var ids:={}
  var dwell_total:=0.0
  for i in m.keys.size():
   var k=m.keys[i]
   if not k is Dictionary:return "画角キーIDが不正です"
   var wait:Variant=k.get("dwell_seconds",0.0)
   if not finite(wait) or wait<0 or wait>MAX_DWELL or not is_equal_approx(float(wait),snappedf(float(wait),DWELL_STEP)):return "中間キー待機は0〜30秒（0.1秒刻み）です"
   if (i==0 or i==m.keys.size()-1) and float(wait)!=0:return "始点・終点には待機を設定できません"
   dwell_total+=float(wait)
   if not k is Dictionary or not k.get("id") is String or ids.has(k.id) or not k.get("target_id") is String:return "画角キーIDが不正です"
   ids[k.id]=true
   if not finite(k.get("ground_height")) or k.ground_height<.5 or k.ground_height>10:return "キー地上高が不正です"
   if not finite(k.get("height_offset",0.0)) or key_height(k)<.5 or key_height(k)>10:return "キー調整後地上高が不正です"
   if not finite(k.get("fov")) or k.fov<15 or k.fov>100 or not finite(k.get("manual_yaw")) or not finite(k.get("manual_pitch")):return "画角キー角度が不正です"
   if Presets.by_id(str(k.get("composition_id",""))).is_empty():return "画角キー構図が不正です"
   for field in ["camera","look_at"]:
    if not k.get(field) is Array or k[field].size()!=3:return "画角キー座標が不正です"
    for value in k[field]:
     if not finite(value):return "画角キー座標が不正です"
  if dwell_total>MAX_DWELL_TOTAL+1e-6:return "中間キー待機の片道合計は60秒までです"
 var l=length(points(m))
 if l<.1 or l>MAX_LENGTH:return "動線長は0.1〜100mです"
 return ""
static func uniform_fractions(n:int)->Array:
 var result:Array=[]
 for i in n:result.append(float(i)/(n-1) if n>1 else 0.0)
 return result
static func fractions(m:Dictionary)->Array:
 return m.get("key_fractions",uniform_fractions(m.keys.size()))
static func fraction_error(m:Dictionary)->String:
 if not m.has("key_fractions"):return ""
 var v=m.key_fractions
 if not v is Array or not m.has("keys") or v.size()!=m.keys.size():return "画角キー位置配列が不正です"
 for i in v.size():
  if not finite(v[i]) or v[i]<0 or v[i]>1:return "画角キー位置が不正です"
  if i>0 and float(v[i])-float(v[i-1])<KEY_MIN_SPACING-1e-8:return "画角キーの間隔が不足しています"
 if v[0]!=0 or v[-1]!=1:return "始点と終点キーは固定です"
 return ""
static func nearest_fraction(v:Array[Vector2],p:Vector2)->float:
 var total:=length(v);var traversed:=0.0;var best:=INF;var best_distance:=0.0
 for i in range(1,v.size()):
  var edge:=v[i]-v[i-1];var d:=edge.length()
  if d<1e-7:continue
  var t:=clampf((p-v[i-1]).dot(edge)/(d*d),0,1)
  var error:=p.distance_squared_to(v[i-1]+edge*t)
  if error<best:
   best=error;best_distance=traversed+t*d
  traversed+=d
 return best_distance/total if total>0 else 0.0
static func nearest_fraction_near(v:Array[Vector2],p:Vector2,prior:float,max_shift_m:float)->float:
 var total:=length(v)
 if total<=0 or not p.is_finite():return prior
 var lower:=maxf(0,prior*total-maxf(0,max_shift_m))
 var upper:=minf(total,prior*total+maxf(0,max_shift_m))
 var traversed:=0.0;var best:=INF;var best_distance:=prior*total
 for i in range(1,v.size()):
  var edge:=v[i]-v[i-1];var d:=edge.length()
  if d<1e-7:continue
  if traversed>upper:break
  if traversed+d>=lower:
   var lo:=clampf((lower-traversed)/d,0,1)
   var hi:=clampf((upper-traversed)/d,0,1)
   var t:=clampf((p-v[i-1]).dot(edge)/(d*d),lo,hi)
   var error:=p.distance_squared_to(v[i-1]+edge*t)
   if error<best:
    best=error;best_distance=traversed+t*d
  traversed+=d
 return best_distance/total
static func move_key(m:Dictionary,index:int,fraction:float)->bool:
 if not finite(fraction):return false
 var v:=fractions(m).duplicate()
 if index<=0 or index>=v.size()-1:return false
 v[index]=clampf(fraction,float(v[index-1])+KEY_MIN_SPACING,float(v[index+1])-KEY_MIN_SPACING)
 m.key_fractions=v
 return true
static func set_default_timing(m:Dictionary)->void:
 m.segment_seconds=[]
 for i in m.keys.size()-1:m.segment_seconds.append(float(m.duration)/(m.keys.size()-1))
static func dwell(key:Dictionary)->float:
 return float(key.get("dwell_seconds",0.0))
static func dwell_total(m:Dictionary)->float:
 var total:=0.0
 var keys:Array=m.get("keys",[])
 for i in range(1,keys.size()-1):total+=dwell(keys[i])
 return total
static func one_way_seconds(m:Dictionary)->float:return float(m.duration)+dwell_total(m)
static func cycle_seconds(m:Dictionary)->float:return 2*one_way_seconds(m)
static func clear_endpoint_dwells(m:Dictionary):
 var keys:Array=m.get("keys",[])
 if not keys.is_empty():keys[0].erase("dwell_seconds");keys[-1].erase("dwell_seconds")
static func set_dwell(m:Dictionary,index:int,value:float)->bool:
 if not finite(value) or value<0 or value>MAX_DWELL or not is_equal_approx(value,snappedf(value,DWELL_STEP)):return false
 var keys:Array=m.get("keys",[])
 if index<=0 or index>=keys.size()-1:return false
 if dwell_total(m)-dwell(keys[index])+value>MAX_DWELL_TOTAL+1e-6:return false
 if value==0:keys[index].erase("dwell_seconds")
 else:keys[index].dwell_seconds=value
 return true
## Forward-coordinate time state; reverse is reflected around the actual endpoint.
## A dwell occurs once at each intermediate arrival, on either pass.
static func time_state(m:Dictionary,elapsed:float)->Dictionary:
 var total:=one_way_seconds(m)
 var wrapped:=fposmod(maxf(0,elapsed),2*total)
 var reverse:=wrapped>total
 var t:=2*total-wrapped if reverse else wrapped
 if not m.has("keys"):
  return {"kind":"move","index":0,"part":clampf(t/total,0,1),"reverse":reverse}
 for i in m.segment_seconds.size():
  var travel:float=m.segment_seconds[i]
  if t<=travel:return {"kind":"move","index":i,"part":clampf(t/travel,0,1),"reverse":reverse}
  t-=travel
  var wait:=dwell(m.keys[i+1]) if i+1<m.keys.size()-1 else 0.0
  if wait>0 and t<=wait:return {"kind":"dwell","index":i+1,"part":clampf(t/wait,0,1),"reverse":reverse}
  t-=wait
 return {"kind":"move","index":m.segment_seconds.size()-1,"part":1.0,"reverse":reverse}
static func fraction_at_time(m:Dictionary,elapsed:float)->float:
 var state:=time_state(m,elapsed)
 var local:=.5*(1-cos(PI*float(state.part)))
 if not m.has("keys"):return local
 var keys:=fractions(m)
 if state.kind=="dwell":return float(keys[state.index])
 return lerpf(keys[state.index],keys[state.index+1],local)
## Used only for changing waits on the same ordered keys/unchanged travel seconds.
## The moving pose, or the exact held key, and direction survive the edit.
static func remap_elapsed(old:Dictionary,m:Dictionary,elapsed:float)->float:
 var state:=time_state(old,elapsed)
 var t:=0.0
 for i in state.index:
  t+=float(m.segment_seconds[i])
  if i+1<m.keys.size()-1 and not (state.kind=="dwell" and i+1==state.index):t+=dwell(m.keys[i+1])
 if state.kind=="dwell":t+=dwell(m.keys[state.index])*float(state.part)
 else:t+=float(m.segment_seconds[state.index])*float(state.part)
 return cycle_seconds(m)-t if state.reverse else t
static func at(v:Array[Vector2],dist:float)->Vector2:
 for i in range(1,v.size()):
  var d:=v[i].distance_to(v[i-1])
  if dist<=d and d>0:return v[i-1].lerp(v[i],dist/d)
  dist-=d
 return v[-1]
static func snapshot(cut:Dictionary,ground_height:float)->Dictionary:
 return {"id":cut.id,"label":str(cut.get("preset",cut.id)),"ground_height":ground_height,"target_id":cut.target_id,"camera":cut.camera.duplicate(),"look_at":cut.look_at.duplicate(),"fov":cut.fov,"composition_id":Presets.for_cut(cut).id,"manual_yaw":float(cut.get("manual_yaw",0)),"manual_pitch":float(cut.get("manual_pitch",0))}
## Source height stays intact for provenance/support validation. Offset is
## applied only on the drawn path, and absence is backward-compatible zero.
static func key_height(key:Dictionary)->float:
 return float(key.ground_height)+float(key.get("height_offset",0))
static func settings(cut:Dictionary,m:Dictionary,fraction:float)->Dictionary:
 if not m.has("keys"):return {"ground_height":m.get("ground_height",0.0),"fov":cut.fov,"uv":Presets.anchor(Presets.for_cut(cut)),"yaw":float(cut.get("manual_yaw",0)),"pitch":float(cut.get("manual_pitch",0))}
 var key_fractions:=fractions(m)
 var f:=clampf(fraction,0,1)
 var index:=key_fractions.size()-2
 for i in range(key_fractions.size()-1):
  if f<=float(key_fractions[i+1]):index=i;break
 var a:Dictionary=m.keys[index];var b:Dictionary=m.keys[index+1]
 var t:=smoothstep(0,1,(f-float(key_fractions[index]))/(float(key_fractions[index+1])-float(key_fractions[index])))
 return {"ground_height":lerpf(key_height(a),key_height(b),t),"fov":lerpf(a.fov,b.fov,t),"uv":Presets.anchor(Presets.by_id(a.composition_id)).lerp(Presets.anchor(Presets.by_id(b.composition_id)),t),"yaw":lerpf(a.manual_yaw,b.manual_yaw,t),"pitch":lerpf(a.manual_pitch,b.manual_pitch,t)}
static func height_mode(m:Dictionary)->String:
 if not m.get("follow_ground",true) is bool or not m.get("smooth_ground_seams",false) is bool or not m.get("ground_deadband",false) is bool:return ""
 var smooth:bool=m.get("smooth_ground_seams",false);var deadband:bool=m.get("ground_deadband",false)
 if m.has("ground_player_height") and (not deadband or not finite(m.ground_player_height) or m.ground_player_height<.5 or m.ground_player_height>3.0):return ""
 if smooth and deadband:return ""
 if not m.get("follow_ground",true):return "" if smooth or deadband else "world"
 if deadband:return "deadband-ground"
 return "smooth-ground" if smooth else "ground"
static func prepare_height_profile(adapter:Node3D,m:Dictionary,v:Array[Vector2]=[])->Dictionary:
 var mode:=height_mode(m)
 if mode.is_empty():return {"ok":false,"reason":"高さ方式が不正です"}
 var follow:bool=m.get("follow_ground",true);var smooth:bool=m.get("smooth_ground_seams",false)
 if mode=="ground":return {"ok":true,"mode":"ground"}
 if not m.has("keys"):return {"ok":false,"reason":"高さ方式には画角キーが必要です"}
 var route:Array[Vector2]=route_points(m) if v.is_empty() else v
 var heights:Array=[]
 for key:Dictionary in m.keys:heights.append(key_height(key))
 return HeightProfile.build(adapter,route,length(route),fractions(m),heights,follow,smooth,m.get("ground_deadband",false),float(m.get("ground_player_height",1.65)))
static func pose(adapter:Node3D,cut:Dictionary,subject:Vector3,p:Vector2,h:float,m:Dictionary={},fraction:float=0,profile:Dictionary={})->Dictionary:
 var ground:Dictionary=adapter.ground_at(p)
 if not ground.ok:return ground
 var setting:=settings(cut,m,fraction)
 var height:float=setting.ground_height if m.has("keys") else h
 var evaluated:Dictionary=profile if not profile.is_empty() else prepare_height_profile(adapter,m)
 if not evaluated.ok:return evaluated
 if evaluated.mode!=height_mode(m):return {"ok":false,"reason":"高さ方式と準備データが一致しません"}
 var eye:Vector3=ground.point+Vector3.UP*height
 match evaluated.mode:
  "ground":pass
  "world":eye.y=HeightProfile.world_y(evaluated,fraction)
  "smooth-ground":eye.y+=HeightProfile.correction(evaluated,fraction,float(ground.point.y))
  "deadband-ground":eye.y=HeightProfile.deadband_y(evaluated,fraction)+height
  _:return {"ok":false,"reason":"高さ方式が不正です"}
 var solved:=Composition.solve(eye,subject,setting.fov,setting.uv)
 if not solved.ok:return solved
 var gaze:=Composition.adjust(eye,solved.look_at,setting.yaw,setting.pitch)
 if not gaze.ok:return gaze
 var check:Dictionary=adapter.validate(eye,subject,setting.fov,gaze.look_at)
 if not check.ok:return check
 return {"ok":true,"camera":C.array3(eye),"look_at":C.array3(gaze.look_at),"fov":setting.fov,"ground_height":height if evaluated.mode=="ground" else eye.y-float(ground.point.y),"world_height":eye.y,"uv":[setting.uv.x,setting.uv.y]}
static func validate(adapter:Node3D,cut:Dictionary,subject:Vector3,m:Variant,require_keys:bool=true)->Dictionary:
 var reason=structure(m,require_keys)
 if not reason.is_empty():return {"ok":false,"reason":reason,"bad":[]}
 var v=route_points(m)
 var bad:Array=[]
 var first:=""
 var count:=0
 var total:=length(v)
 var travelled:=0.0
 var profile:=prepare_height_profile(adapter,m,v)
 if not profile.ok:return {"ok":false,"reason":profile.reason,"bad":[]}
 if m.has("keys"):
  for k in m.keys:
   if k.target_id!=cut.target_id:return {"ok":false,"reason":"同一注視点の画角のみ登録できます","bad":[]}
   var original_ground:Dictionary=adapter.ground_at(flat(C.vector3(k.camera)))
   if not original_ground.ok or absf(float(k.camera[1])-float(original_ground.point.y)-float(k.ground_height))>.01:
    return {"ok":false,"reason":"画角キーの元支持面と高さが一致しません","bad":[]}
 if m.has("keys"):
  for f in fractions(m):
   var exact:=pose(adapter,cut,subject,at(v,total*float(f)),m.ground_height,m,float(f),profile)
   count+=1
   if not exact.ok:return {"ok":false,"reason":"画角キー: "+exact.reason,"bad":[],"samples":count}
  if profile.mode!="ground":
   var fs:=fractions(m)
   for i in range(fs.size()-1):
    var bound:=1.5*absf(key_height(m.keys[i+1])-key_height(m.keys[i]))
    if profile.mode=="world":bound=1.5*absf(profile.ys[i+1]-profile.ys[i])
    elif profile.mode=="deadband-ground":bound=profile.slopes[i]*(float(fs[i+1])-float(fs[i]))
    var vertical_steps:=maxi(1,ceili(bound/STEP))
    for j in range(1,vertical_steps):
     var f:=lerpf(fs[i],fs[i+1],float(j)/vertical_steps)
     var sample:=pose(adapter,cut,subject,at(v,total*f),m.ground_height,m,f,profile)
     count+=1
     if not sample.ok:
      return {"ok":false,"reason":"世界高さ区間: "+sample.reason,"bad":[],"samples":count}
 for i in range(1,v.size()):
  var step:float=HeightProfile.GRID if profile.mode in ["smooth-ground","deadband-ground"] else STEP
  var n:=maxi(1,ceili(v[i].distance_to(v[i-1])/step))
  for j in range(0,n+1):
   var p:=v[i-1].lerp(v[i],float(j)/n)
   var r:=pose(adapter,cut,subject,p,m.ground_height,m,(travelled+v[i-1].distance_to(p))/total,profile)
   count+=1
   if not r.ok:
    if first.is_empty():first=r.reason
    if not bad.has(i-1):bad.append(i-1)
  travelled+=v[i-1].distance_to(v[i])
 return {"ok":bad.is_empty(),"reason":first,"bad":bad,"samples":count,"height_profile":profile}
static func vertical_step_bound(profile:Dictionary,a:float,b:float)->float:
 if profile.get("mode") not in ["world","deadband-ground"]:return 0.
 var low:=minf(a,b);var high:=maxf(a,b);var slope:=0.
 for i in range(profile.fractions.size()-1):
  var f0:float=profile.fractions[i];var f1:float=profile.fractions[i+1]
  if high<f0 or low>f1:continue
  slope=maxf(slope,float(profile.slopes[i]) if profile.mode=="deadband-ground" else 1.5*absf(profile.ys[i+1]-profile.ys[i])/(f1-f0))
 return slope*(high-low)
static func project_on_plane(camera:Camera3D,pixel:Vector2,y:float)->Dictionary:
 var o=camera.project_ray_origin(pixel)
 var d=camera.project_ray_normal(pixel)
 if absf(d.y)<.001:return {"ok":false,"reason":"水平線では地面と交差しません"}
 var t=(y-o.y)/d.y
 if t<0 or t>200:return {"ok":false,"reason":"地面の交点が画角の背後または範囲外です"}
 return {"ok":true,"point":flat(o+d*t)}
