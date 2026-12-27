extends SceneTree
var ui:Control
var checks=0
var failures=0
func _initialize():call_deferred("run")
func ck(v:bool,m:String):
 checks+=1
 print(("PASS " if v else "FAIL ")+m)
 if not v:failures+=1
func click_at(p:Vector2):
 for down in [true,false]:
  var e=InputEventMouseButton.new()
  e.button_index=MOUSE_BUTTON_LEFT;e.pressed=down;e.position=p;e.global_position=p
  root.push_input(e,true);await process_frame
func click(c:Control):await click_at(c.get_global_rect().get_center())
func key(k:Key):
 for down in [true,false]:
  var e=InputEventKey.new()
  e.keycode=k;e.physical_keycode=k;e.pressed=down
  root.push_input(e);await process_frame
func tab(i:int):
 await click(ui.workspace_tool_buttons[i])
func map_click(p:Vector2):await click_at(ui.map_canvas.get_global_rect().position+ui.map_canvas.screen_at(p))
func find(n:Node,t:String)->Control:
 if n is Button and n.text==t:return n
 for c in n.get_children():
  var r=find(c,t)
  if r!=null:return r
 return null
func fit(c:Control):
 var r=c.get_global_rect()
 return Rect2(Vector2.ZERO,Vector2(root.size)+Vector2.ONE).encloses(r)
func run():
 ui=load("res://editor/Editor.tscn").instantiate();root.size=Vector2i(1180,850);root.add_child(ui)
 for i in 500:
  if ui.status!=null and ui.status.text.contains("俯瞰図"):break
  await process_frame
 await physics_frame;await physics_frame
 ui.mark_target(Vector2(-1.5,12),Vector2(0,1))
 var chosen=-1
 for i in ui.candidate_rows.size():
  if ui.candidate_rows[i].candidate.ok:chosen=i;break
 if chosen<0:quit(2);return
 ui.choose_candidate(chosen)
 await click(ui.add_button)
 ck(ui.document.data.cuts.size()==1,"actual add button adopted cut")
 var count=ui.document.data.targets.size()
 ck(ui.workspace_tool_buttons[1].text=="人物（色影）" and ui.workspace_tool_buttons[1].icon!=null,"person workspace label and icon")
 ck(ui.eye_lock.button_pressed and not ui.height_row.is_visible_in_tree() and ui.eye_lock.tooltip_text.contains("解除"),"position lock collapses height controls and preserves discoverable hint")
 await click(ui.eye_lock)
 ck(not ui.eye_lock.button_pressed and ui.height_row.is_visible_in_tree() and not find(ui,"低位置").disabled,"actual unlock immediately enables height controls")
 await click(ui.eye_lock)
 ck(ui.eye_lock.button_pressed and not ui.height_row.is_visible_in_tree() and find(ui,"低位置").disabled,"locking restores height guard")
 for width in [1180,700]:
  root.size=Vector2i(width,850 if width==1180 else 650)
  await process_frame;await process_frame
  ck(fit(ui.composition) and fit(ui.add_button) and fit(ui.map_canvas),"composition, add, map fit "+str(width))
  ck(fit(ui.workspace_nav),"workspace tools fit "+str(width))
  await click(ui.composition)
  await process_frame
  ck(ui.composition.palette.visible and ui.composition.tiles.size()==19,"19-glyph popup opens "+str(width))
  var old=ui.composition.selected
  await key(KEY_ESCAPE)
  ck(not ui.composition.palette.visible and ui.composition.selected==old,"escape dismisses without mutation "+str(width))
  ui.composition.grab_focus()
  await key(KEY_SPACE)
  ck(ui.composition.palette.visible,"keyboard opens picker "+str(width))
  # Popup window routes key input directly in headless.
  ui.composition.palette.hide()
  await process_frame
  await tab(1)
  ck(ui.game_camera_tabs.current_tab==1,"actor tab actual click "+str(width))
  var mode=find(ui,"地図で配置・移動")
  ck(mode!=null and fit(mode),"actor mode visible fits "+str(width))
  if mode.button_pressed:await click(mode)
  var targets_before:int=ui.document.data.targets.size()
  var actors_before:int=ui.document.data.actors.size()
  await map_click(Vector2(1.5,12))
  ck(ui.document.data.targets.size()==targets_before and ui.document.data.actors.size()==actors_before and not ui.map_canvas.actor_mode,"inactive person tool cannot add focus or actor "+str(width))
  if not mode.button_pressed:await click(find(ui,"人物を追加"))
  ck(ui.map_canvas.actor_mode and mode.button_pressed and ui.actor_add_button.icon!=null and ui.actor_mode_hint.text.contains("地図クリック"),"actor add arms placement with visible state "+str(width))
  if width==1180:
   await map_click(Vector2(1.5,12))
   ck(ui.document.data.actors.size()==1,"actual map creates actor")
   await tab(0)
   ck(ui.game_camera_tabs.current_tab==0,"composition tab click")
   var ac=ui.document.data.actors.size()
   await map_click(Vector2(4.,12))
   ck(ui.document.data.actors.size()==ac,"hidden actor mode must not create actor in composition")
   ck(not ui.map_canvas.actor_mode,"composition mode deactivated")
   await tab(1)
   ck(ui.map_canvas.actor_mode,"actor tab restores armed state")
   ui.game_camera_tabs.current_tab=ui.trigger_workspace.get_index()
   await process_frame
   ck(not ui.map_canvas.actor_mode,"region tab deactivates actor")
   await tab(0)
   ck(not ui.map_canvas.actor_mode,"region to composition cannot restore hidden actor")
   await tab(1)
   ck(ui.map_canvas.actor_mode,"actor returns armed after region")
   ui.game_camera_tabs.current_tab=ui.tracking_workspace.get_index()
   await process_frame
   ck(not ui.map_canvas.actor_mode,"tracking mode deactivates actor")
   await tab(0)
   ck(not ui.map_canvas.actor_mode,"tracking to composition cannot restore hidden actor")
  else:
   if mode.button_pressed:await click(mode)
   await tab(0)
 print("INDEPENDENT ",checks," checks ",failures," failures")
 quit(1 if failures else 0)
