extends RefCounted
## Hit testing in actual map coordinates. The list is ordered exactly by
## priority, then ID, with explicit repeated-click cycling for overlaps.
static func pick(p:Vector2,rows:Array,polygons:Dictionary,current:String,within_only:=false)->String:
 var hits:Array=[]
 for r:Dictionary in rows:
  if within_only and r.condition!="within":continue
  var poly:PackedVector2Array=polygons.get(r.id,PackedVector2Array())
  if poly.size()>=3 and Geometry2D.is_point_in_polygon(p,poly):hits.append(r)
 hits.sort_custom(func(a:Dictionary,b:Dictionary):return a.priority>b.priority if a.priority!=b.priority else String(a.id)<String(b.id))
 if hits.is_empty():return ""
 for i in hits.size():
  if hits[i].id==current:return hits[(i+1)%hits.size()].id
 return hits[0].id
