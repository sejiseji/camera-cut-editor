extends SceneTree
func _initialize():call_deferred("run")
func key(code:Key,pressed:bool):
 var event=InputEventKey.new();event.physical_keycode=code;event.pressed=pressed;Input.parse_input_event(event)
func run():
 var game=load("res://Main.tscn").instantiate();root.add_child(game)
 for i in 120:
  if game.ready_for_input:break
  await physics_frame
 var counts={};var bad=0;var initial=game.player.position
 var expected={}
 for row in game.core.rows:expected[row.id]=row
 # Test intention is independent of the input bundle's claims.
 var modes:Dictionary={"r1":expected.get("r1",{}).get("position","missing"),"r2":expected.get("r2",{}).get("position","missing")}
 var intended:bool=modes=={"r1":"fixed","r2":"relative"}
 var range_by_id:Dictionary={"r1":Vector2(INF,-INF),"r2":Vector2(INF,-INF)}
 for phase in [KEY_D,KEY_A]:
  key(phase,true)
  for i in 300:
   await physics_frame
   var region:String=game.core.applied_id
   var status:String=game.core.status
   counts[region if not region.is_empty() else status]=counts.get(region if not region.is_empty() else status,0)+1
   var x:float=game.player.position.x
   if range_by_id.has(region):
    var bounds:Vector2=range_by_id[region]
    range_by_id[region]=Vector2(minf(bounds.x,x),maxf(bounds.y,x))
   if x>=-3. and x<=3. and region.is_empty():bad+=1
   if region=="r1":
    var row:Dictionary=expected.r1
    var eye=Vector3(row.camera[0],row.camera[1],row.camera[2])
    if game.camera.global_position.distance_to(eye)>.001:bad+=1
   if region=="r2":
    var row:Dictionary=expected.r2
    var eye=Vector3(row.camera[0]+x-row.baseline[0],row.height,row.camera[2]+game.player.position.z-row.baseline[1])
    if game.camera.global_position.distance_to(eye)>.001:bad+=1
   if region.is_empty() and game.camera.global_position.distance_to(game.player.position+Vector3(0,6,-7))>.001:bad+=1
  key(phase,false)
 var spans:Dictionary={}
 for id in range_by_id:
  var bounds:Vector2=range_by_id[id]
  spans[id]=bounds.y-bounds.x if bounds.is_finite() else 0.
 var valid=game.core.ready and intended and counts.get("r1",0)>0 and counts.get("r2",0)>0 and counts.get("existing",0)>0 and spans.r1>1.0 and spans.r2>1.0 and bad==0 and game.core.invalid_frames==0 and game.player.position.distance_to(initial)<.15
 print("DEMO_PLAY "+JSON.stringify({"pass":valid,"counts":counts,"bad":bad,"end":str(game.player.position),"initial":str(initial),"invalid":game.core.invalid_frames,"intent_modes":modes,"intent_match":intended,"player_span_m":spans}))
 quit(0 if valid else 1)
