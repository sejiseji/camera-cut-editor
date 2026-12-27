extends RefCounted
## Independent XZ trigger region document and test evaluator.
## No game playback/physics authority. Cubics use bounded chord subdivision.
const SCHEMA := "kamito-camera-trigger-regions/1"
const FLATNESS := .005
const EPS := .0005
const MAX_VERTICES := 256
const MAX_REGIONS := 256
const CONDITIONS := ["enter","exit","within"]
var regions: Array=[]
var polygons: Dictionary={}
var states: Dictionary={}

static func number(v: Variant) -> bool:
	return (v is int or v is float) and is_finite(float(v)) and absf(float(v))<=100000

static func pair(v: Variant) -> bool:
	return v is Array and v.size()==2 and number(v[0]) and number(v[1])

static func point(v: Array) -> Vector2:
	return Vector2(v[0],v[1])

static func array(v: Vector2) -> Array:
	return [v.x,v.y]

static func rectangle(a: Vector2,b: Vector2) -> Dictionary:
	return {"kind":"rect","min":[minf(a.x,b.x),minf(a.y,b.y)],"max":[maxf(a.x,b.x),maxf(a.y,b.y)]}

static func knot(anchor: Vector2, handle: Vector2) -> Dictionary:
	return {"point":array(anchor),"in":array(anchor-(handle-anchor)),"out":array(handle)}

static func doc_for(scene: Dictionary) -> Dictionary:
	return {"schema":SCHEMA,"map_id":scene.map_id,"map_revision":scene.map_revision,"regions":[]}

static func cut_exists(scene: Dictionary,id: String) -> bool:
	for cut:Dictionary in scene.cuts:
		if cut.id==id:return true
	return false

static func flatten(a:Vector2,b:Vector2,c:Vector2,d:Vector2,out:Array[Vector2],depth:int=0) -> bool:
	var chord:=a.distance_to(d)
	var excess:=a.distance_to(b)+b.distance_to(c)+c.distance_to(d)-chord
	var flat:=maxf(b.distance_to(Geometry2D.get_closest_point_to_segment(b,a,d)),c.distance_to(Geometry2D.get_closest_point_to_segment(c,a,d)))
	if flat<=FLATNESS and excess<=FLATNESS:
		if out.size()>=MAX_VERTICES:return false
		out.append(d)
		return true
	if depth>=12:return false
	var ab:=(a+b)*.5
	var bc:=(b+c)*.5
	var cd:=(c+d)*.5
	var abc:=(ab+bc)*.5
	var bcd:=(bc+cd)*.5
	var middle:=(abc+bcd)*.5
	return flatten(a,ab,abc,middle,out,depth+1) and flatten(middle,bcd,cd,d,out,depth+1)

static func polygon(shape: Variant) -> Dictionary:
	if not shape is Dictionary:return {"ok":false,"error":"領域形式が不正"}
	var points:Array[Vector2]=[]
	if shape.get("kind")=="rect":
		if not pair(shape.get("min")) or not pair(shape.get("max")):return {"ok":false,"error":"矩形座標が不正"}
		var a:=point(shape.min)
		var b:=point(shape.max)
		if b.x-a.x<.2 or b.y-a.y<.2:return {"ok":false,"error":"矩形の幅・高さは0.2m以上"}
		points=[a,Vector2(b.x,a.y),b,Vector2(a.x,b.y)]
	elif shape.get("kind")=="bezier":
		var knots:Variant=shape.get("knots")
		if not knots is Array or knots.size()<3 or knots.size()>24:return {"ok":false,"error":"ベジェ点は3〜24個"}
		for k in knots:
			if not k is Dictionary or not pair(k.get("point")) or not pair(k.get("in")) or not pair(k.get("out")):return {"ok":false,"error":"ベジェ点・ハンドルが不正"}
		points.append(point(knots[0].point))
		for i in knots.size():
			var a:Dictionary=knots[i]
			var b:Dictionary=knots[(i+1)%knots.size()]
			if point(a.point).distance_to(point(b.point))<.02:return {"ok":false,"error":"ベジェ点が近すぎる"}
			if not flatten(point(a.point),point(a.out),point(b["in"]),point(b.point),points):return {"ok":false,"error":"近似精度または点数上限を超過"}
		points.pop_back()
	else:return {"ok":false,"error":"未知の領域形状"}
	var size:=points.size()
	var twice_area:=0.0
	for i in size:
		var a:Vector2=points[i]
		var b:Vector2=points[(i+1)%size]
		if a.distance_to(b)<EPS:return {"ok":false,"error":"近すぎる境界点"}
		twice_area+=a.cross(b)
		for j in range(i+2,size):
			if i==0 and j==size-1:continue
			var c:Vector2=points[j]
			var d:Vector2=points[(j+1)%size]
			if Geometry2D.segment_intersects_segment(a,b,c,d)!=null:
				return {"ok":false,"error":"境界が自己交差"}
			# Reject near-tangent / collinear touching of nonadjacent sampled edges.
			if minf(minf(a.distance_to(Geometry2D.get_closest_point_to_segment(a,c,d)),b.distance_to(Geometry2D.get_closest_point_to_segment(b,c,d))),minf(c.distance_to(Geometry2D.get_closest_point_to_segment(c,a,b)),d.distance_to(Geometry2D.get_closest_point_to_segment(d,a,b))))<EPS:
				return {"ok":false,"error":"境界が接触・退化"}
	if absf(twice_area)*.5<.04:return {"ok":false,"error":"領域面積が小さすぎる"}
	return {"ok":true,"points":PackedVector2Array(points)}

static func validate(doc: Variant, scene: Dictionary) -> Dictionary:
	if not doc is Dictionary or doc.get("schema")!=SCHEMA or doc.get("map_id")!=scene.get("map_id") or doc.get("map_revision")!=scene.get("map_revision"):
		return {"ok":false,"error":"領域形式・実マップ版が不一致"}
	if not doc.get("regions") is Array or doc.regions.size()>MAX_REGIONS:return {"ok":false,"error":"領域数上限"}
	var polys:Dictionary={}
	for row in doc.regions:
		if not row is Dictionary:return {"ok":false,"error":"領域行が不正"}
		var id:Variant=row.get("id")
		if not id is String or id.strip_edges().is_empty() or id.length()>64 or polys.has(id):return {"ok":false,"error":"領域IDが不正・重複"}
		if not row.get("cut_id") is String or not cut_exists(scene,row.cut_id):return {"ok":false,"error":"未定義カット: "+str(row.get("cut_id",""))}
		if row.get("condition") not in CONDITIONS:return {"ok":false,"error":"未知の条件"}
		var p:Variant=row.get("priority")
		var d:Variant=row.get("dwell")
		var h:Variant=row.get("margin")
		if not number(p) or float(p)!=float(int(p)) or p<0 or p>1000:return {"ok":false,"error":"優先度は整数0〜1000"}
		if not number(d) or d<0 or d>5:return {"ok":false,"error":"待機時間は0〜5秒"}
		if not number(h) or h<0 or h>.5:return {"ok":false,"error":"境界余裕は0〜0.5m"}
		var result:=polygon(row.get("shape"))
		if not result.ok:return {"ok":false,"error":id+": "+result.error}
		if row.shape.kind=="rect":
			var extent:Vector2=point(row.shape.max)-point(row.shape.min)
			if minf(extent.x,extent.y)<=2.0*float(h):return {"ok":false,"error":id+"：境界余裕で矩形の入域が消えます"}
		polys[id]=result.points
	return {"ok":true,"polygons":polys}

func configure(doc: Dictionary,scene: Dictionary) -> String:
	var result:=validate(doc,scene)
	if not result.ok:return result.error
	regions=doc.regions.duplicate(true)
	polygons=result.polygons
	states.clear()
	for row:Dictionary in regions:
		states[row.id]={"inside":false,"pending":false,"age":0.0}
	return ""

static func signed_distance(p:Vector2,poly:PackedVector2Array) -> float:
	var shortest:=INF
	for i in poly.size():
		shortest=minf(shortest,p.distance_to(Geometry2D.get_closest_point_to_segment(p,poly[i],poly[(i+1)%poly.size()])))
	return shortest if Geometry2D.is_point_in_polygon(p,poly) else -shortest

func step(p:Vector2,delta:float) -> Dictionary:
	if not p.is_finite() or not is_finite(delta) or delta<0 or delta>1:return {"ok":false,"error":"テスト位置・時間が不正"}
	var events:Array=[]
	var eligible:Array=[]
	for row:Dictionary in regions:
		var state:Dictionary=states[row.id]
		var sd:=signed_distance(p,polygons[row.id])
		var desired:bool=sd>=-float(row.margin) if state.inside else sd>=float(row.margin)
		var transition:=""
		if desired==state.inside:
			state.pending=desired
			state.age=0.0
		else:
			if desired!=state.pending:
				state.pending=desired
				state.age=0.0
			else:state.age+=delta
			if state.age+0.000000001>=float(row.dwell):
				state.inside=desired
				state.age=0.0
				transition="enter" if desired else "exit"
				events.append({"id":row.id,"cut_id":row.cut_id,"event":transition})
		if (row.condition=="within" and state.inside) or transition==row.condition:
			eligible.append(row)
	eligible.sort_custom(func(a:Dictionary,b:Dictionary):return a.priority>b.priority if a.priority!=b.priority else String(a.id)<String(b.id))
	var winner:Dictionary={} if eligible.is_empty() else eligible[0]
	return {"ok":true,"winner_id":winner.get("id",""),"cut_id":winner.get("cut_id",""),"events":events,"states":states.duplicate(true)}
