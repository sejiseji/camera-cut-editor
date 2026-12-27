extends SceneTree
## Actual viewport pointer events on visible controls and map canvas, rather
## than changing hidden OptionButtons. Works with the included primitive map.
const M=preload("res://editor/MotionPath.gd")
const R=preload("res://editor/TriggerRegions.gd")
var failures=0
var checks=0
var ui:Control
func _initialize():call_deferred("run")
func ck(ok:bool,msg:String):
 checks+=1;print(("PASS " if ok else "FAIL ")+msg)
 if not ok:failures+=1
func event_at(p:Vector2,down:bool):
 var e:=InputEventMouseButton.new();e.button_index=MOUSE_BUTTON_LEFT;e.pressed=down;e.position=p;e.global_position=p
 e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
 root.push_input(e,true)
func move_at(a:Vector2,b:Vector2):
 var e:=InputEventMouseMotion.new();e.position=b;e.global_position=b;e.relative=b-a;e.button_mask=MOUSE_BUTTON_MASK_LEFT
 root.push_input(e,true)
func click(button:Control):
 var p:=button.get_global_rect().get_center()
 event_at(p,true);event_at(p,false);await process_frame
func map_position(p:Vector2)->Vector2:return ui.map_canvas.get_global_rect().position+ui.map_canvas.screen_at(p)
func map_click(p:Vector2):
 var at:=map_position(p)
 event_at(at,true);event_at(at,false);await process_frame
func map_drag(a:Vector2,b:Vector2):
 var x:=map_position(a);var y:=map_position(b)
 event_at(x,true);move_at(x,y);event_at(y,false);await process_frame
func fits(node:Control)->bool:
 if not node.is_visible_in_tree():return true
 var r:=node.get_global_rect()
 return r.position.x>=-1. and r.position.y>=-1. and r.end.x<=700.5 and r.end.y<=650.5
func all_buttons_fit(node:Node)->bool:
 if node is Button and not fits(node):
  printerr("OUTSIDE ",node.text," ",node.get_global_rect());return false
 for c in node.get_children():
  if not all_buttons_fit(c):return false
 return true
func visible_button(n:Node,title:String)->bool:
 if n is Button and n.visible and n.text==title:return true
 for ch in n.get_children():
  if visible_button(ch,title):return true
 return false
func run():
 ui=load("res://editor/Editor.tscn").instantiate();root.size=Vector2i(700,650);root.add_child(ui)
 for i in 500:
  if ui.status!=null and ui.status.text.contains("俯瞰図"):break
  await process_frame
 await physics_frame;await physics_frame
 ck(visible_button(ui,"カット文書保存") and visible_button(ui,"カット読込"),"document save/load scope is labelled explicitly")
 ui.game_camera_tabs.current_tab=ui.tracking_workspace.get_index();await process_frame;await process_frame
 ck(ui.tracking_workspace.status.text.contains("切替領域タブ") and ui.tracking_workspace.status.text.contains("矩形"),"empty tracking tab has a direct first-step instruction")
 ui.game_camera_tabs.current_tab=0;await process_frame
 ui.mark_target(Vector2(-1.5,12),Vector2(0,1))
 var chosen=-1
 for i in ui.candidate_rows.size():
  var candidate=ui.candidate_rows[i].candidate
  if candidate.ok and candidate.id.ends_with("_2_1_0"):chosen=i;break
 if chosen<0:printerr("No map candidate");quit(1);return
 ui.choose_candidate(chosen);ui.adopt_selected()
 var regions=ui.trigger_workspace
 ui.game_camera_tabs.current_tab=regions.get_index();await process_frame;await process_frame
 ck(regions.mode.selected==3 and not regions.mode.visible and regions.mode_strip.buttons[3].button_pressed,"default map selection; option compatibility remains internal")
 ck(all_buttons_fit(regions) and root.size.x<=700 and root.size.y<=650,"region visible controls fit at 700×650")
 await click(regions.mode_strip.buttons[0]);await click(regions.condition_strip.buttons[0])
 ck(regions.mode.selected==0 and regions.condition.selected==0 and regions.mode_strip.buttons[0].button_pressed,"actual rectangular drawing and entry condition buttons")
 regions.margin.value=0.;regions.dwell.value=0.
 await map_drag(Vector2(-3.,11.5),Vector2(.1,12.5))
 ck(regions.document.regions.size()==1,"actual viewport pointer drag creates first rectangle")
 ck(visible_button(regions,"領域保存") and visible_button(regions,"領域読込"),"region documents explicitly identified")
 ui.game_camera_tabs.current_tab=ui.tracking_workspace.get_index();await process_frame;await process_frame
 ck(ui.tracking_workspace.region_select.disabled and ui.tracking_workspace.status.text.contains("内側") and ui.tracking_workspace.gameplay_export_reason().contains("内側"),"entry-only region gives actionable empty state and gameplay gate")
 ck(regions.document.regions[0].condition=="enter","visiting tracking does not silently convert entry rule")
 ui.game_camera_tabs.current_tab=regions.get_index();await process_frame;await process_frame
 await click(regions.mode_strip.buttons[3]);await map_click(Vector2(-1.5,12));await click(regions.condition_strip.buttons[2])
 ck(regions.document.regions[0].condition=="within","explicit within repair via map selection")

 # New region on explicit draw tool; overlap remains genuine.
 await click(regions.mode_strip.buttons[3]);await click(regions.mode_strip.buttons[0])
 await map_drag(Vector2(-.1,11.5),Vector2(3.,12.5))
 ck(regions.document.regions.size()==2,"second overlapping rectangle")
 await click(regions.mode_strip.buttons[3]);await map_click(Vector2(-1.5,12))
 ck(regions.selected_id=="r1" and regions.region_select.selected==1 and regions.document.regions.size()==2,"map hit selects existing r1 instead of drawing")
 await map_click(Vector2(0,12));var first:String=regions.selected_id
 await map_click(Vector2(0,12))
 ck(first!=regions.selected_id and regions.selected_id in ["r1","r2"],"same overlap click cycles stable selection")
 var before:String=regions.selected_id
 await click(regions.mode_strip.buttons[2]);await map_click(Vector2(2.,12))
 ck(regions.test_valid and regions.selected_id==before and regions.document.regions.size()==2,"test player input has precedence, no accidental region selection")
 await click(regions.mode_strip.buttons[1])
 ck(regions.close_button.visible and regions.close_button.disabled,"curve close disabled before enough points")
 await map_click(Vector2(-4,15));await map_click(Vector2(-3,15));await map_click(Vector2(-3.5,16))
 ck(regions.knots.size()==3 and not regions.close_button.disabled,"three map curve points enable close")
 await click(regions.close_button)
 ck(regions.document.regions.size()==3 and regions.document.regions[-1].shape.kind=="bezier","actual curve close commits shape")
 await click(regions.delete_button)
 ck(regions.document.regions.size()==2,"selected curve removal leaves two rectangles")
 var path=OS.get_environment("UX_OUT")
 var own_output:=path.is_empty()
 if own_output:
  path=ProjectSettings.globalize_path("user://visual-region-ux-"+str(Time.get_ticks_usec()))
  if DirAccess.make_dir_absolute(path)!=OK:printerr("Cannot create test folder");quit(2);return
 var trigger_path:String=path.path_join("test.camera-triggers.json")
 var trigger_before=JSON.stringify(regions.document)
 var save_message:String=regions.save_to(trigger_path)
 ck(FileAccess.file_exists(trigger_path) and regions.load_from(trigger_path).is_empty() and JSON.stringify(regions.document)==trigger_before,"trigger JSON save/load exact roundtrip")
 var track=ui.tracking_workspace
 ui.game_camera_tabs.current_tab=track.get_index();await process_frame;await process_frame
 ck(all_buttons_fit(track),"tracking visible controls fit at 700×650")
 ck(visible_button(track,"追従保存") and visible_button(track,"追従読込") and visible_button(track,"ゲーム内カメラ出力"),"tracking document and verified gameplay export explicitly differentiated")
 await click(track.tool_strip.buttons[3]);await map_click(Vector2(-1.5,12))
 ck(track.region_id()=="r1" and not track.commit_button.disabled,"tracking chooses existing region from map")
 ck(track.region_select.get_item_text(0).contains("未設定") and ui.preview_hint.text.contains("未設定"),"unconfigured region visible in list and preview")
 track.open_gameplay_export();await process_frame
 ck(track.missing_dialog.visible and track.missing_list.item_count==2 and track.missing_list.get_item_text(1).contains("r2"),"export opens missing ID list, not output dialog")
 track.missing_list.select(1);track.missing_dialog.hide();track.jump_missing()
 ck(track.region_id()=="r2" and track.doc.rules.is_empty(),"jump to missing region never commits settings")
 await click(track.tool_strip.buttons[3]);await map_click(Vector2(-1.5,12))
 await click(track.position_strip.buttons[0]);await click(track.gaze_strip.buttons[0]);await click(track.commit_button)
 ck(track.doc.rules.size()==1 and track.doc.rules[0].position=="fixed","explicit fixed/focus commit")
 ck(track.region_select.get_item_text(0).contains("設定済") and track.region_select.get_item_text(1).contains("未設定") and ui.preview_hint.text.contains("設定済"),"confirmed and unconfigured distinct")
 await click(track.tool_strip.buttons[3]);await map_click(Vector2(1.5,12))
 await click(track.position_strip.buttons[1]);await click(track.gaze_strip.buttons[1])
 ck(track.region_id()=="r2" and track.tool_mode.selected==1 and track.commit_button.disabled and track.tool_strip.buttons[1].visible and not track.tool_strip.buttons[2].visible,"follow mode exposes only required baseline and blocks premature commit")
 ck(ui.map_help.text.contains("基準点") and visible_button(track.tool_strip,"基準点"),"required map baseline is explicitly signposted")
 await map_click(Vector2(-8.,12))
 ck(track.baseline==null and track.commit_button.disabled,"outside baseline rejected before commit")
 await map_click(Vector2(1.5,12))
 ck(track.baseline!=null and not track.commit_button.disabled and track.form_dirty(),"map anchor is a draft until explicit commit")
 await click(track.tool_strip.buttons[3]);await map_click(Vector2(-1.5,12))
 ck(track.region_id()=="r2" and track.form_dirty() and track.doc.rules.size()==1,"map switch protects pending tracking form")
 ck(not track.gameplay_export_reason().is_empty(),"pending input blocks gameplay export")
 ui.game_camera_tabs.current_tab=regions.get_index();await process_frame
 ui.game_camera_tabs.current_tab=track.get_index();await process_frame
 ck(track.region_id()=="r2" and track.form_dirty() and track.baseline!=null,"tab roundtrip preserves draft on same region")
 await click(track.commit_button)
 ck(track.doc.rules.size()==2 and not track.form_dirty() and track.doc.rules[-1].position=="relative" and track.doc.rules[-1].gaze=="player","explicit follow/player commit")
 await click(track.tool_strip.buttons[0]);await map_drag(Vector2(-1.5,12),Vector2(1.5,12))
 ck(track.player_valid and track.region_id()=="r2","test marker drag does not alter selected region")
 await click(track.tool_strip.buttons[3]);await map_click(Vector2(-1.5,12));await click(track.gaze_strip.buttons[1])
 ck(track.form_dirty(),"changing gaze remains uncommitted")
 await click(track.clear_draft_button)
 ck(not track.form_dirty() and track.gaze_mode.selected==0,"cancel restores committed gaze")
 var tracking_path:String=path.path_join("test.camera-tracking.json");var track_before=JSON.stringify(track.doc)
 ck(track.save_to(tracking_path).contains("保存") and track.load_from(tracking_path).contains("読込") and JSON.stringify(track.doc)==track_before,"tracking JSON roundtrip exact")
 ck(all_buttons_fit(track),"tracking controls fit after state changes")
 # Motion fixture uses an actual supported camera of this demo map; route
 # control selection and both A/B markers below are real viewport operations.
 var cut:Dictionary=ui.document.data.cuts[0].duplicate(true);cut.id="route1";var eye=Vector3(cut.camera[0],cut.camera[1],cut.camera[2])
 var route:Array[Vector2]=[Vector2(eye.x,eye.z),Vector2(eye.x+1.,eye.z)]
 var motion:=M.make(route,eye.y,2.)
 var k={"id":"a","target_id":cut.target_id,"camera":cut.camera,"look_at":cut.look_at,"ground_height":eye.y,"fov":cut.fov,"manual_yaw":0.,"manual_pitch":0.,"composition_id":"center"}
 motion.keys=[k,k.duplicate(true)];motion.keys[1].id="b";motion.keys[1].camera=[eye.x+1.,eye.y,eye.z];motion.segment_seconds=[2.]
 cut.motion=motion;ui.document.data.cuts.append(cut);ui.refresh_timeline()
 ui.game_camera_tabs.current_tab=regions.get_index();await process_frame
 await click(regions.mode_strip.buttons[0])
 regions.cut_select.select(regions.cut_select.item_count-1)
 await map_drag(Vector2(-1.,14),Vector2(2.,16))
 ck(regions.document.regions.size()==3 and regions.document.regions[-1].cut_id=="route1","map rectangle assigned to motion cut")
 ui.game_camera_tabs.current_tab=track.get_index();await process_frame
 track.reset_doc()
 await click(track.tool_strip.buttons[3]);await map_click(Vector2(0.,15))
 ck(track.region_id()=="r3" and not track.position_strip.buttons[2].disabled,"route mode enabled only for motion cut")
 await click(track.position_strip.buttons[2])
 ck(track.tool_mode.selected==2 and track.commit_button.disabled and track.tool_strip.buttons[2].visible,"route mode waits for A/B")
 await map_click(Vector2(-.5,15));await map_click(Vector2(-.4,15))
 ck(track.axis.size()==1 and track.commit_button.disabled,"short axis cannot be committed")
 await map_click(Vector2(1.5,15))
 ck(track.axis.size()==2 and not track.commit_button.disabled,"map A and B define axis")
 await click(track.commit_button)
 ck(track.doc.rules.size()==1 and track.doc.rules[0].position=="route" and track.doc.rules[0].axis.size()==2,"route A/B explicitly committed")
 ck(not track.gameplay_export_reason().is_empty(),"motion route excluded from gameplay output")
 if own_output:
  DirAccess.remove_absolute(trigger_path);DirAccess.remove_absolute(tracking_path);DirAccess.remove_absolute(path)
 print("VISUAL_REGION_UX ",checks," checks ",failures," failures root=",root.size," map=",ui.map_canvas.get_global_rect())
 quit(1 if failures else 0)
