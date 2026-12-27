extends RefCounted
## Runtime-derived, never serialized. Modes share real support + final pose validation.
## Follow without smoothing is the exact legacy behavior; world height is pinned
## at actual route key locations (not the candidate camera's source position).
const GRID=.025
const RADIUS=.12
const LIMIT=.025
const LOCAL_SPAN=.04
static func at(v:Array[Vector2],dist:float)->Vector2:
 for i in range(1,v.size()):
  var d:=v[i].distance_to(v[i-1])
  if dist<=d and d>0:return v[i-1].lerp(v[i],dist/d)
  dist-=d
 return v[-1]
static func build(adapter:Node3D,v:Array[Vector2],length:float,fractions:Array,key_heights:Array,follow:bool,smooth:bool,deadband:bool=false,player_height:float=1.65)->Dictionary:
 if follow and not smooth and not deadband:return {"ok":true,"mode":"ground"}
 if v.size()<2 or length<=0 or fractions.size()<2 or key_heights.size()!=fractions.size():return {"ok":false,"reason":"高さ方式には有効な経路・画角キーが必要です"}
 if not follow:
  var ys:=PackedFloat64Array()
  for i in fractions.size():
   var p:=at(v,length*float(fractions[i]))
   var support:Dictionary=adapter.ground_at(p)
   if not support.ok:return {"ok":false,"reason":"画角キーの経路支持面: "+support.reason}
   ys.append(float(support.point.y)+float(key_heights[i]))
  return {"ok":true,"mode":"world","fractions":fractions.duplicate(),"ys":ys}
 if deadband:return build_deadband(adapter,v,length,fractions,key_heights,player_height)
 var count:=maxi(1,ceili(length/GRID))
 var heights:=PackedFloat64Array()
 # Monotone arc grid traversal: O(vertices + samples), no repeated path search.
 var segment:=1
 var traversed:=0.0
 var span:=v[0].distance_to(v[1])
 for i in count+1:
  var d:=length*float(i)/count
  while segment<v.size()-1 and d>traversed+span:
   traversed+=span;segment+=1;span=v[segment-1].distance_to(v[segment])
  var p:=v[segment] if span<=1e-8 else v[segment-1].lerp(v[segment],clampf((d-traversed)/span,0,1))
  var g:Dictionary=adapter.ground_at(p)
  if not g.ok:return {"ok":false,"reason":"微小段差補間の支持面: "+g.reason}
  heights.append(float(g.point.y))
 return {"ok":true,"mode":"smooth-ground","length":length,"count":count,"heights":heights,"fractions":fractions.duplicate()}
static func interpolate(profile:Dictionary,s:float)->float:
 var x:=clampf(s/float(profile.length),0,1)*int(profile.count)
 var i:=mini(floori(x),int(profile.count)-1)
 return lerpf(profile.heights[i],profile.heights[i+1],x-i)
static func world_y(profile:Dictionary,fraction:float)->float:
 var fs:Array=profile.fractions
 var f:=clampf(fraction,0,1)
 var index:=fs.size()-2
 for i in fs.size()-1:
  if f<=float(fs[i+1]):index=i;break
 var t:=smoothstep(0,1,(f-float(fs[index]))/(float(fs[index+1])-float(fs[index])))
 return lerpf(profile.ys[index],profile.ys[index+1],t)
static func correction(profile:Dictionary,fraction:float,raw_y:float)->float:
 var s:=clampf(fraction,0,1)*float(profile.length)
 var nearest:=INF
 for k in profile.fractions:nearest=minf(nearest,absf(s-float(k)*float(profile.length)))
 if nearest<1e-6:return 0.
 var lo:=INF;var hi:=-INF;var weighted:=0.;var weights:=0.
 for j in range(-2,3):
  var h:=interpolate(profile,s+float(j)*RADIUS*.5)
  lo=minf(lo,h);hi=maxf(hi,h)
  var w:float=3-absf(j)
  weighted+=h*w;weights+=w
 # Intentional limited micro-seam filter: never bridge substantial terrain.
 if hi-lo>LOCAL_SPAN:return 0.
 var bias:=weighted/weights-raw_y
 if absf(bias)>LIMIT:return 0.
 return bias*smoothstep(0,RADIUS,nearest)

## Forward-authored spatial filter, never an evolving playback state. Each key
## interval has exact supports at its boundaries, so crossing back uses the
## same Y at the same route fraction. Excess above deadband follows gradually.
## The terminal ramp reconciles the filtered support with the exact next key.
static func build_deadband(adapter:Node3D,v:Array[Vector2],length:float,fractions:Array,key_heights:Array,player_height:float)->Dictionary:
 var distances:=PackedFloat64Array([0.0])
 var anchors:Array[int]=[0]
 for i in fractions.size()-1:
  var a:=float(fractions[i])*length
  var b:=float(fractions[i+1])*length
  var n:=maxi(1,ceili((b-a)/GRID))
  for j in range(1,n+1):distances.append(lerpf(a,b,float(j)/n))
  anchors.append(distances.size()-1)
 var raw:=PackedFloat64Array()
 var segment:=1;var traversed:=0.0;var span:=v[0].distance_to(v[1])
 for d in distances:
  while segment<v.size()-1 and d>traversed+span:
   traversed+=span;segment+=1;span=v[segment-1].distance_to(v[segment])
  var p:=v[segment] if span<=1e-8 else v[segment-1].lerp(v[segment],clampf((d-traversed)/span,0,1))
  var g:Dictionary=adapter.ground_at(p)
  if not g.ok:return {"ok":false,"reason":"段差抑制の支持面: "+g.reason}
  raw.append(float(g.point.y))
 var filtered:=PackedFloat64Array()
 filtered.resize(raw.size())
 var threshold:=player_height*.25
 var slopes:=PackedFloat64Array()
 for i in anchors.size()-1:
  var first:=anchors[i];var last:=anchors[i+1]
  var reference:=raw[first]
  filtered[first]=reference
  var interval:=distances[last]-distances[first]
  var ramp:=minf(.60,interval*.35)
  var key_slope:=1.5*absf(float(key_heights[i+1])-float(key_heights[i]))/(float(fractions[i+1])-float(fractions[i]))
  for j in range(first+1,last+1):
   var ds:=distances[j]-distances[j-1]
   var excess:=raw[j]-reference
   if absf(excess)>threshold:
    var desired:=raw[j]-signf(excess)*threshold
    reference=lerpf(reference,desired,1-exp(-ds/.20))
   var blend:=smoothstep(distances[last]-ramp,distances[last],distances[j])
   filtered[j]=raw[last] if j==last else lerpf(reference,raw[last],blend)
  var flat_slope:=0.
  for j in range(first+1,last+1):
   flat_slope=maxf(flat_slope,absf(filtered[j]-filtered[j-1])/(distances[j]-distances[j-1])*length)
  slopes.append(flat_slope+key_slope)
 return {"ok":true,"mode":"deadband-ground","length":length,"distances":distances,"heights":filtered,"fractions":fractions.duplicate(),"threshold":threshold,"slopes":slopes}
static func deadband_y(profile:Dictionary,fraction:float)->float:
 var s:=clampf(fraction,0,1)*float(profile.length)
 var distances:PackedFloat64Array=profile.distances
 var a:=0;var b:=distances.size()-1
 while b-a>1:
  var mid:=int((a+b)/2)
  if distances[mid]>s:b=mid
  else:a=mid
 return lerpf(profile.heights[a],profile.heights[b],clampf((s-distances[a])/(distances[b]-distances[a]),0,1))
