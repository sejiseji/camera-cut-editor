extends SceneTree
func _initialize():call_deferred("run")
func key(code:Key,pressed:bool):
 var e=InputEventKey.new();e.physical_keycode=code;e.pressed=pressed;Input.parse_input_event(e)
func run():
 var game=load("res://scenes/main.tscn").instantiate();root.add_child(game);current_scene=game
 var player=game.get_node("Player");var view=game.get_node("View");var camera=view.get_node("Camera")
 for i in 30:await physics_frame
 if not view.cut_core.ready:printerr("core not ready");quit(1);return
 # Test entry position is on the original larger static island. This does not
 # edit the authored spawn or level, and traverses by original physical input.
 player.position=Vector3(-8.45,1.55,-.7);player.velocity=Vector3.ZERO
 for i in 20:await physics_frame
 var counts={};var bad=0;var initial:Vector3=player.position;var trace:Array=[]
 var rows={}
 for row in view.cut_core.rows:rows[row.id]=row
 for phase in [1,-1]:
  var keys=[KEY_D,KEY_S] if phase==1 else [KEY_A,KEY_W]
  for code in keys:key(code,true)
  for i in 39:
   await physics_frame
   var r:String=view.cut_core.applied_id
   var status:String=view.cut_core.status
   var label=r if not r.is_empty() else status
   counts[label]=counts.get(label,0)+1
   if not player.is_on_floor():bad+=1
   var p:Vector3=player.global_position
   if p.x>-7.98 and p.x<-6.02 and r.is_empty():bad+=1
   if r=="r1":
    var row:Dictionary=rows.r1;var eye=Vector3(row.camera[0],row.camera[1],row.camera[2])
    if camera.global_position.distance_to(eye)>.001:bad+=1
   if r=="r2":
    var row:Dictionary=rows.r2;var eye=Vector3(row.camera[0]+p.x-row.baseline[0],row.camera[1],row.camera[2]+p.z-row.baseline[1])
    if camera.global_position.distance_to(eye)>.02:bad+=1
   trace.append([phase,i,p.x,p.y,p.z,label])
  for code in keys:key(code,false)
  for i in 18:await physics_frame
 var valid=counts.get("r1",0)>0 and counts.get("r2",0)>0 and counts.get("existing",0)>0 and bad==0 and view.cut_core.invalid_frames==0 and player.position.distance_to(initial)<.15
 print("PLATFORMER_PLAY "+JSON.stringify({"pass":valid,"counts":counts,"bad":bad,"invalid":view.cut_core.invalid_frames,"start":str(initial),"end":str(player.position),"trace":trace}))
 quit(0 if valid else 1)
