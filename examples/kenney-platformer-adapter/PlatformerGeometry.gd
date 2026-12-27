extends "res://StaticSceneGeometry.gd"
const MAP_ID="kenney/3d-platformer"
func build()->void:
 var scene=load("res://scenes/main.tscn").instantiate()
 stage=scene.get_node("World");scene.remove_child(stage);stage.owner=null
 # Keep only immutable scene pieces; source scripts are never attached to
 # the editor world. Original scene remains off-tree and is freed.
 for child in stage.get_children():
  if child.get_script()!=null:
   stage.remove_child(child);child.free()
 add_child(stage)
 for label in ["Sun","Environment"]:
  var child=scene.get_node(label);scene.remove_child(child);child.owner=null;add_child(child)
 scene.free()
 if not register_static(stage,MAP_ID):push_error("static map could not be certified")
 await get_tree().physics_frame
func attach_existing(world:Node3D)->bool:
 stage=world
 return register_static(world,MAP_ID)
