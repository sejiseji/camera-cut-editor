extends SceneTree
const Adapter=preload("res://PlatformerGeometry.gd")
func _initialize():call_deferred("run")
func run():
 var map=Adapter.new();root.add_child(map);await map.build();await physics_frame
 if map.revision.is_empty():quit(1);return
 print("GAMEPLAY_MAP "+JSON.stringify({"map_id":map.MAP_ID,"map_revision":map.revision}))
 quit()
