extends Node3D
const Map=preload("res://DemoGeometry.gd")
const Core=preload("res://GameplayCameraRegions.gd")
var map:Node3D
var player:CharacterBody3D
var camera:Camera3D
var core=Core.new()
var ready_for_input=false
func _ready():
 map=Map.new();add_child(map);await map.build()
 player=CharacterBody3D.new();player.collision_layer=2;player.collision_mask=1;add_child(player);player.position=Vector3(-5,.02,12)
 var shape=CapsuleShape3D.new();shape.height=1.8;shape.radius=.28
 var hit=CollisionShape3D.new();hit.shape=shape;hit.position.y=.9;player.add_child(hit)
 var mesh=MeshInstance3D.new();var capsule=CapsuleMesh.new();capsule.height=1.8;capsule.radius=.28;mesh.mesh=capsule;mesh.position.y=.9
 var mat=StandardMaterial3D.new();mat.albedo_color=Color("cc651f");mesh.material_override=mat;player.add_child(mesh)
 camera=Camera3D.new();add_child(camera);camera.current=true
 var data=Core.read_bundle("res://camera/gameplay",map.MAP_ID)
 if data.ok:
  var error=core.configure(data.data,map,map.MAP_ID,map.revision,.15,200.)
  if not error.is_empty():push_warning(error)
 ready_for_input=true
func _physics_process(_delta):
 if not ready_for_input:return
 core.restore_stock(camera)
 var direction=Vector3(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),0,float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
 player.velocity=direction.normalized()*2.;player.velocity.y=-2.
 player.move_and_slide()
 var foot=player.global_position
 camera.look_at_from_position(foot+Vector3(0,6,-7),foot+Vector3.UP)
 camera.fov=55.
 core.step(foot,1.,camera,_delta)
