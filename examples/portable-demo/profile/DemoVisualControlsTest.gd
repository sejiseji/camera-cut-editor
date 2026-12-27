extends SceneTree
const P=preload("res://editor/CompositionPresets.gd")
const C=preload("res://editor/Candidates.gd")
var failures:=0
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,msg:String):
 checks+=1;print(("PASS " if ok else "FAIL ")+msg);failures+=int(not ok)
func click(btn:Button):
 btn.pressed.emit();await process_frame
func accept(btn:Button):
 btn.grab_focus()
 var vp:=btn.get_viewport()
 var key:=InputEventKey.new();key.keycode=KEY_SPACE;key.pressed=true
 vp.push_input(key);await process_frame
 key=InputEventKey.new();key.keycode=KEY_SPACE;key.pressed=false
 vp.push_input(key);await process_frame
func run():
 var ui=load("res://editor/Editor.tscn").instantiate();root.add_child(ui);root.size=Vector2i(1180,850)
 for i in 500:
  if ui.status!=null and ui.status.text.contains("俯瞰図"):break
  await process_frame
 await physics_frame;await physics_frame
 ui.mark_target(Vector2(-1.5,12),Vector2(0,1))
 var chosen:=-1
 for i in ui.candidate_rows.size():
  var c:Dictionary=ui.candidate_rows[i].candidate
  if c.ok and c.id.ends_with("_2_1_0"):chosen=i;break
 ck(chosen>=0,"real candidate")
 if chosen<0:quit(1);return
 ui.choose_candidate(chosen);ui.adopt_selected()
 var picker=ui.composition
 ck(picker.item_count==19 and picker.icon!=null,"19 registry presets and selected icon")
 await click(picker)
 ck(picker.palette.visible and picker.tiles.size()==19,"real visual palette opens with all 19 choices")
 for id in picker.tiles:
  var tile:Button=picker.tiles[id]
  ck(tile.icon!=null and not tile.tooltip_text.is_empty() and tile.focus_mode==Control.FOCUS_ALL,"glyph, tooltip and focus for preset %d"%id)
 ck(picker.tiles[0].button_pressed and not picker.tiles[1].button_pressed,"single selected marker")
 var eye:=C.vector3(ui.document.data.cuts[0].camera)
 await accept(picker.tiles[1])
 ck(not picker.palette.visible,"choosing a tile closes popup")
 ck(picker.selected==1 and ui.document.data.cuts[0].composition_id=="thirds-left" and C.vector3(ui.document.data.cuts[0].camera)==eye,"visual choice uses existing geometry and fixed eye")
 var subject=ui.document.subject_for(ui.document.data.cuts[0]);var uv=ui.preview_camera.unproject_position(subject)/ui.preview_camera.get_viewport().get_visible_rect().size
 ck(uv.distance_to(Vector2(1./3.,.5))<.001,"actual Camera3D projects to selected anchor")
 await click(picker)
 ck(picker.tiles[1].button_pressed and not picker.tiles[0].button_pressed,"selected check restored on next open")
 picker.palette.hide();await process_frame
 ui.reset_camera()
 ck(picker.selected==0 and P.for_cut(ui.document.data.cuts[0]).id=="center","existing reset synchronizes graphic chooser")
 ui.game_camera_tabs.current_tab=ui.motion_tab.get_index();await process_frame
 var mode=ui.motion_panel.mode
 ck(mode.buttons.size()==3 and mode.selected==0 and mode.buttons[0].button_pressed,"visual modes available and default off")
 await click(mode.buttons[1]);ck(mode.selected==1 and mode.buttons[1].button_pressed and not mode.buttons[0].button_pressed,"map pen direct selection")
 await accept(mode.buttons[2]);ck(mode.selected==2 and mode.buttons[2].button_pressed and not mode.buttons[1].button_pressed,"view pen direct selection")
 await click(mode.buttons[0]);ck(mode.selected==0 and mode.buttons[0].button_pressed and not mode.buttons[2].button_pressed,"return to select mode")
 var key_picker=ui.motion_panel.key_composition
 await click(key_picker);ck(key_picker.palette.visible and key_picker.tiles.size()==19,"shared key composition palette")
 var document_before:=JSON.stringify(ui.document.data)
 await click(key_picker.tiles[14]);ck(key_picker.selected==14 and JSON.stringify(ui.document.data)==document_before,"next key composition does not mutate accepted scene")
 ui.game_camera_tabs.current_tab=1;await process_frame
 ui.place_actor(Vector2(-1.5,12));var actor_id:String=ui.selected_actor
 ck(not actor_id.is_empty(),"actual actor placement")
 var arrows:Array[Button]=[]
 for child in ui.game_camera_tabs.get_tab_control(1).find_children("*","Button",true,false):
  if child.tooltip_text.begins_with("カメラ基準で"):arrows.append(child)
 ck(arrows.size()==6,"six direct directional controls")
 if arrows.size()==6 and not actor_id.is_empty():
  var before:Dictionary=ui.actors.get_actor(actor_id)
  await click(arrows[4]);var raised:Dictionary=ui.actors.get_actor(actor_id)
  ck(is_equal_approx(float(raised.elevation),float(before.elevation)+.1),"vertical glyph increments actor elevation")
  await click(arrows[5]);ck(is_equal_approx(float(ui.actors.get_actor(actor_id).elevation),float(before.elevation)),"vertical glyph reverses actor elevation")
  await click(arrows[1]);var right:Dictionary=ui.actors.get_actor(actor_id)
  ck(C.vector3(right.point).distance_to(C.vector3(before.point))>.10,"horizontal arrow moves actor in real camera coordinates")
  await click(arrows[0]);ck(C.vector3(ui.actors.get_actor(actor_id).point).distance_to(C.vector3(before.point))<.001,"reverse horizontal arrow restores actor position")
 root.size=Vector2i(700,650);await process_frame;await process_frame
 for index in [0,1,ui.motion_tab.get_index()]:
  ui.game_camera_tabs.current_tab=index;await process_frame
  var tab:Control=ui.game_camera_tabs.get_current_tab_control()
  ck(tab.get_global_rect().end.x<=root.size.x+1.,"700px tab %d does not overflow"%index)
  for child in tab.find_children("*","Button",true,false):
   if child.is_visible_in_tree() and (child==picker or child in mode.buttons or child in arrows or child==key_picker):
    ck(child.get_global_rect().end.x<=tab.get_global_rect().end.x+1.,"visible direct control fits tab %d: %s end %.0f vs %.0f"%[index, child.text, child.get_global_rect().end.x,tab.get_global_rect().end.x])
 ui.game_camera_tabs.current_tab=0;await process_frame
 await click(picker)
 ck(picker.palette.visible and picker.palette.position.x>=0 and picker.palette.position.x+picker.palette.size.x<=root.size.x+1,"700px popup fits viewport")
 picker.palette.hide()
 print("DEMO_VISUAL_CONTROLS checks=",checks," failures=",failures)
 quit(1 if failures else 0)
