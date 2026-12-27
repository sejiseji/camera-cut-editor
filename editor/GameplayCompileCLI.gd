extends SceneTree
## Compile actual editor scene/region/tracking inputs with the real copied map.
## Usage: Godot --headless --audio-driver Dummy --path runtime --script ... -- scene trigger tracking output [lane_paths]
const Export=preload("res://editor/GameplayExport.gd")
func _initialize():call_deferred("run")
func read_json(path:String)->Variant:
 if not FileAccess.file_exists(path):return null
 var f:=FileAccess.open(path,FileAccess.READ)
 if f==null or f.get_length()>4000000:return null
 return JSON.parse_string(f.get_as_text())
func run():
 var args:=OS.get_cmdline_user_args()
 if args.size()<4 or args.size()>5:printerr("usage: scene trigger tracking output [lane_paths]");quit(2);return
 if FileAccess.file_exists(args[3]) or DirAccess.dir_exists_absolute(args[3]):printerr("output exists");quit(2);return
 var scene=read_json(args[0]);var trigger=read_json(args[1]);var tracking=read_json(args[2]);var lanes:Array=[]
 if args.size()==5:
  var l=read_json(args[4]);if not l is Array:printerr("invalid lanes");quit(2);return
  lanes=l
 if not scene is Dictionary or not trigger is Dictionary or not tracking is Dictionary:printerr("invalid input");quit(2);return
 var adapter=load("res://editor/MapAdapter.gd").new();root.add_child(adapter);await adapter.build();await physics_frame;await physics_frame
 var profile=load("res://editor/WalkProfile.gd").new()
 var result:=await Export.compile(adapter,scene,trigger,tracking,profile.walkable,lanes)
 if not result.ok:printerr(JSON.stringify(result));quit(1);return
 var out:=FileAccess.open(args[3],FileAccess.WRITE)
 if out==null:printerr("output unavailable");quit(1);return
 out.store_string(JSON.stringify(result.gameplay,"",true,true));out.close();print("GAMEPLAY_COMPILED "+JSON.stringify(result.report));quit(0)
