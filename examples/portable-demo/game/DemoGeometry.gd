extends Node3D
## Original primitive map, shared by the editor and actual demo game.
const MAP_ID="example/primitive-courtyard"
const SUPPORT=1<<22
const OBSTACLES=1<<21
const BODY_HEIGHT=1.0
var body_height:float=BODY_HEIGHT
var revision=""
var legacy_revision=""
var stage:Node3D
var proxy_count:int=0
var support_count:int=0
signal build_progress(done:int,total:int)
const BOXES=[
 ["Grass",[0,-.25,12],[36,.5,36],"9bac91",true],
 ["PavilionWest",[-10,1.5,11],[4,3,6],"c9a281",false],
 ["PavilionEast",[10,1.5,11],[4,3,6],"8b9eb2",false],
 ["WallNorth",[0,.75,23],[14,1.5,1],"b6aaa0",false],
 ["Pillar",[6,1,2],[1,2,1],"b6aaa0",false]]
func build()->void:
 stage=Node3D.new();stage.name="PrimitiveCourtyard";add_child(stage)
 proxy_count=0;support_count=0
 var digest=HashingContext.new();digest.start(HashingContext.HASH_SHA256)
 digest.update("primitive-courtyard/1".to_utf8_buffer())
 for row in BOXES:
  var body=StaticBody3D.new();body.name=row[0];body.collision_layer=1|(SUPPORT if row[4] else OBSTACLES);body.collision_mask=0
  stage.add_child(body);body.position=Vector3(row[1][0],row[1][1],row[1][2])
  var dimensions=Vector3(row[2][0],row[2][1],row[2][2])
  var mesh=MeshInstance3D.new();var box=BoxMesh.new();box.size=dimensions;mesh.mesh=box
  var mat=StandardMaterial3D.new();mat.albedo_color=Color(row[3]);mesh.material_override=mat;body.add_child(mesh)
  var collision=CollisionShape3D.new();var shape=BoxShape3D.new();shape.size=dimensions;collision.shape=shape;body.add_child(collision)
  digest.update(JSON.stringify([body.name,row[1],row[2],body.collision_layer]).to_utf8_buffer())
  proxy_count+=1
  if row[4]:support_count+=1
 var light=DirectionalLight3D.new();light.rotation_degrees=Vector3(-55,-30,0);light.shadow_enabled=true;stage.add_child(light)
 var ambient=WorldEnvironment.new();ambient.environment=Environment.new();ambient.environment.background_mode=Environment.BG_COLOR;ambient.environment.background_color=Color("b3cdde");ambient.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;ambient.environment.ambient_light_color=Color("c0d5df");ambient.environment.ambient_light_energy=.7;stage.add_child(ambient)
 revision=digest.finish().hex_encode()
 build_progress.emit(BOXES.size(),BOXES.size())
 await get_tree().physics_frame
func calculate_legacy_revision()->String:return ""
func ground_at(flat:Vector2)->Dictionary:
 if not flat.is_finite():return {"ok":false,"reason":"invalid ground"}
 var q=PhysicsRayQueryParameters3D.create(Vector3(flat.x,20,flat.y),Vector3(flat.x,-10,flat.y),SUPPORT)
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
 var shape=CapsuleShape3D.new();shape.radius=.28;shape.height=1.8
 var q=PhysicsShapeQueryParameters3D.new();q.shape=shape;q.transform=Transform3D(Basis.IDENTITY,ground.point+Vector3.UP*.9);q.collision_mask=OBSTACLES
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
