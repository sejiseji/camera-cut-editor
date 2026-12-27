extends Node3D
## Static collision shape adapter for Godot scenes. A trusted host explicitly
## supplies the world subtree; scripted/moving branches are not map support.
## Does not change the source collision layer/mask or instantiate gameplay.
const SUPPORT=1<<22
const OBSTACLES=1<<21
var revision=""
var legacy_revision=""
var stage:Node3D
var body_height=1.0
var walker_radius=.3
var walker_height=1.0
var walker_lift=.55
var proxy_count=0
# Every immutable shape is a support candidate; actual hit still requires a top-facing normal.
var support_count=0
signal build_progress(done:int,total:int)
func calculate_legacy_revision()->String:return ""
func shape_bytes(shape:Shape3D)->PackedByteArray:
 if shape is ConcavePolygonShape3D:return var_to_bytes([shape.get_faces(),shape.backface_collision])
 if shape is ConvexPolygonShape3D:return var_to_bytes(shape.points)
 if shape is BoxShape3D:return var_to_bytes(shape.size)
 if shape is SphereShape3D:return var_to_bytes(shape.radius)
 if shape is CapsuleShape3D or shape is CylinderShape3D:return var_to_bytes([shape.radius,shape.height])
 if shape is HeightMapShape3D:return var_to_bytes([shape.map_width,shape.map_depth,shape.map_data])
 return PackedByteArray()
func static_bodies(node:Node,out:Array[StaticBody3D])->void:
 if node.get_script()!=null:return
 if node is StaticBody3D:out.append(node)
 for child in node.get_children():static_bodies(child,out)
func register_static(world:Node3D,map_id:String)->bool:
 if not is_instance_valid(world) or proxy_count>0:return false
 var bodies:Array[StaticBody3D]=[];static_bodies(world,bodies)
 var digest=HashingContext.new();digest.start(HashingContext.HASH_SHA256);digest.update(("static-scene/1:"+map_id).to_utf8_buffer())
 var entries:Array=[]
 for body in bodies:
  if body.collision_layer==0:continue
  for owner in body.get_shape_owners():
   if body.is_shape_owner_disabled(owner):continue
   for index in body.shape_owner_get_shape_count(owner):
    var shape=body.shape_owner_get_shape(owner,index);var data=shape_bytes(shape)
    if data.is_empty():return false # never certify unsupported collider
    var tf=body.global_transform*body.shape_owner_get_transform(owner)
    var path=str(world.get_path_to(body))
    digest.update(var_to_bytes([path,owner,index,tf,body.collision_layer,shape.get_class()]));digest.update(data)
    entries.append([shape,tf])
 for entry in entries:
  var proxy=StaticBody3D.new();proxy.collision_layer=SUPPORT|OBSTACLES;proxy.collision_mask=0
  add_child(proxy);proxy.global_transform=entry[1]
  var owner=proxy.create_shape_owner(proxy);proxy.shape_owner_add_shape(owner,entry[0]);proxy_count+=1;support_count+=1
 if proxy_count==0:return false
 revision=digest.finish().hex_encode()
 build_progress.emit(proxy_count,proxy_count)
 return true
func ground_at(flat:Vector2)->Dictionary:
 if not flat.is_finite():return {"ok":false,"reason":"invalid ground"}
 var q=PhysicsRayQueryParameters3D.create(Vector3(flat.x,100,flat.y),Vector3(flat.x,-100,flat.y),SUPPORT)
 var hit=get_world_3d().direct_space_state.intersect_ray(q)
 if hit.is_empty() or hit.normal.y<.7:return {"ok":false,"reason":"unsupported ground"}
 return {"ok":true,"point":hit.position}
func sphere_blocked(point:Vector3,radius:float)->bool:
 var shape=SphereShape3D.new();shape.radius=radius
 var q=PhysicsShapeQueryParameters3D.new();q.shape=shape;q.transform=Transform3D(Basis.IDENTITY,point);q.collision_mask=OBSTACLES
 return not get_world_3d().direct_space_state.intersect_shape(q,1).is_empty()
func target_at(flat:Vector2)->Dictionary:
 var ground=ground_at(flat)
 if not ground.ok:return ground
 var aim:Vector3=ground.point+Vector3.UP
 if sphere_blocked(aim,.28):return {"ok":false,"reason":"subject inside obstacle"}
 return {"ok":true,"point":aim}
func walkable(flat:Vector2)->bool:
 var ground=ground_at(flat)
 if not ground.ok:return false
 for offset in [Vector2(walker_radius,0),Vector2(-walker_radius,0),Vector2(0,walker_radius),Vector2(0,-walker_radius)]:
  var edge=ground_at(flat+offset)
  if not edge.ok or absf(edge.point.y-ground.point.y)>.12:return false
 var shape=CapsuleShape3D.new();shape.radius=walker_radius;shape.height=walker_height
 var q=PhysicsShapeQueryParameters3D.new();q.shape=shape;q.transform=Transform3D(Basis.IDENTITY,ground.point+Vector3.UP*walker_lift);q.collision_mask=OBSTACLES
 return get_world_3d().direct_space_state.intersect_shape(q,1).is_empty()
func validate(camera:Vector3,aim:Vector3,fov:float,optical_aim:Vector3=Vector3.INF,aspect:float=16./9.)->Dictionary:
 if not camera.is_finite() or not aim.is_finite() or not is_finite(fov) or fov<15 or fov>100 or aspect<=0:return {"ok":false,"reason":"invalid pose"}
 var target=target_at(Vector2(aim.x,aim.z));var support=ground_at(Vector2(camera.x,camera.z))
 if not target.ok or not support.ok:return {"ok":false,"reason":"missing support"}
 if aim.distance_to(target.point)>.12 or camera.y-support.point.y<.5 or camera.y-support.point.y>10:return {"ok":false,"reason":"invalid height"}
 var space=get_world_3d().direct_space_state
 var mount=PhysicsRayQueryParameters3D.create(support.point+Vector3.UP*.3,camera,OBSTACLES);mount.hit_from_inside=true
 if sphere_blocked(camera,.24) or not space.intersect_ray(mount).is_empty():return {"ok":false,"reason":"camera obstruction"}
 for offset in [Vector2(.24,0),Vector2(-.24,0),Vector2(0,.24),Vector2(0,-.24)]:
  if not ground_at(Vector2(camera.x,camera.z)+offset).ok:return {"ok":false,"reason":"edge support"}
 var gaze=aim if optical_aim==Vector3.INF else optical_aim
 if not gaze.is_finite():return {"ok":false,"reason":"invalid gaze"}
 var toward=(gaze-camera).normalized()
 if toward.length()<.9 or absf(toward.y)>.98:return {"ok":false,"reason":"invalid axis"}
 var right=toward.cross(Vector3.UP).normalized();var up=right.cross(toward).normalized()
 var near_height=tan(deg_to_rad(fov*.5))*.15
 var box=BoxShape3D.new();box.size=Vector3(2*near_height*aspect+.12,2*near_height+.12,.12)
 var q=PhysicsShapeQueryParameters3D.new();q.shape=box;q.transform=Transform3D(Basis(right,up,-toward),camera+toward*.15);q.collision_mask=OBSTACLES
 if not space.intersect_shape(q,1).is_empty():return {"ok":false,"reason":"near plane obstructed"}
 for offset in [Vector3.ZERO,Vector3.UP*.8,Vector3.DOWN*.8,right*.3,-right*.3]:
  var relative:Vector3=aim+offset-camera;var depth=relative.dot(toward);var half=tan(deg_to_rad(fov*.5))*depth
  if depth<=.2 or absf(relative.dot(up))>half or absf(relative.dot(right))>half*aspect:return {"ok":false,"reason":"subject outside frame"}
  var ray=PhysicsRayQueryParameters3D.create(camera,aim+offset,OBSTACLES);ray.hit_from_inside=true
  if not space.intersect_ray(ray).is_empty():return {"ok":false,"reason":"subject occluded"}
 return {"ok":true,"reason":"support, near plane, subject visibility checked"}
