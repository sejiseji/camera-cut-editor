extends SceneTree
const Map=preload("res://DemoGeometry.gd")
func _initialize():call_deferred("run")
func run():
 var map=Map.new();root.add_child(map);await map.build();await physics_frame
 print("GAMEPLAY_MAP "+JSON.stringify({"map_id":map.MAP_ID,"map_revision":map.revision}))
 quit()
