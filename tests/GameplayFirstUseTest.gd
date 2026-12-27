extends SceneTree
const R=preload("res://editor/TriggerRegions.gd")
var ui:Control
var failures:=0
var checks:=0
func _initialize():call_deferred("run")
func check(ok:bool,note:String):
 checks+=1;failures+=int(not ok);print(("PASS " if ok else "FAIL ")+note)
func tick():
 for i in 4:await process_frame
func click(p:Vector2):
 for down in [true,false]:
  var e:=InputEventMouseButton.new();e.button_index=MOUSE_BUTTON_LEFT;e.pressed=down;e.position=p;e.global_position=p;e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
  root.push_input(e,true);await process_frame
 await tick()
func click_control(c:Control):
 await click(c.get_global_rect().get_center())
func map_point(p:Vector2)->Vector2:return ui.map_canvas.global_position+ui.map_canvas.screen_at(p)
func drag(a:Vector2,b:Vector2):
 var e:=InputEventMouseButton.new();e.button_index=MOUSE_BUTTON_LEFT;e.pressed=true;e.position=a;e.global_position=a;e.button_mask=MOUSE_BUTTON_MASK_LEFT
 root.push_input(e,true);await process_frame
 for i in range(1,7):
  var ev:=InputEventMouseMotion.new();ev.position=a.lerp(b,float(i)/6.);ev.global_position=ev.position;ev.relative=(b-a)/6.;ev.button_mask=MOUSE_BUTTON_MASK_LEFT
  root.push_input(ev,true);await process_frame
 e=InputEventMouseButton.new();e.button_index=MOUSE_BUTTON_LEFT;e.pressed=false;e.position=b;e.global_position=b;root.push_input(e,true);await tick()
func choose_card(index:int):
 var listing:ItemList=ui.candidate_list
 var pane:ScrollContainer=ui.body.get_child(1).get_node("RightPaneScroll")
 pane.ensure_control_visible(listing);await tick()
 listing.select(index);listing.ensure_current_is_visible();await tick();listing.deselect_all()
 var local:=listing.get_item_rect(index).get_center()-Vector2(0,listing.get_v_scroll_bar().value)
 await click(listing.get_global_rect().position+local)
func visible_inside(c:Control)->bool:
 return c.is_visible_in_tree() and Rect2(Vector2.ZERO,Vector2(root.size)).encloses(c.get_global_rect())
func run():
 root.size=Vector2i(1180,850)
 ui=load("res://editor/Editor.tscn").instantiate();root.add_child(ui)
 for i in 500:
  if ui.status!=null and ui.status.text.contains("俯瞰図"):break
  await process_frame
 await physics_frame;await physics_frame;await tick()
 check(ui.document.data.cuts.is_empty() and ui.document.data.targets.is_empty(),"fresh scene is empty")
 await click_control(ui.workspace_mode_buttons[0])
 print("BASELINE mode=",ui.workspace_mode," tab=",ui.game_camera_tabs.current_tab," region=",ui.trigger_workspace.get_index()," timeline_play_visible=",ui.play_button.is_visible_in_tree()," duration_visible=",ui.duration.is_visible_in_tree())
 check(ui.game_camera_tabs.get_current_tab_control()==ui.trigger_workspace,"game mode enters its region workspace, not cinematic composition")
 check(not ui.play_button.is_visible_in_tree() and not ui.duration.is_visible_in_tree(),"game mode excludes cinematic duration/play actions")
 var before:=JSON.stringify(ui.document.data)
 await click(map_point(Vector2(-1.5,12)))
 print("BASELINE map click targets=",ui.document.data.targets.size()," cuts=",ui.document.data.cuts.size()," regions=",ui.trigger_workspace.document.regions.size())
 check(JSON.stringify(ui.document.data)==before and ui.trigger_workspace.document.regions.is_empty(),"click before deliberate camera creation does not mutate document or regions")
 if failures>0:
  print("GAMEPLAY_FIRST_USE ",checks," checks ",failures," failures");quit(1);return
 var regions=ui.trigger_workspace
 var track=ui.tracking_workspace
 check(visible_inside(regions.register_camera_button) and not regions.register_camera_button.disabled,"explicit camera-registration entry is visible without tooltip")
 check(ui.map_help.text.contains("画角を登録") and ui.status.text.contains("画角を登録"),"initial map and footer guidance agree with actual registration action")
 check(regions.mode_strip.buttons[0].disabled and regions.mode_strip.buttons[1].disabled,"empty region workspace prevents drawing without a camera")
 await click_control(regions.register_camera_button)
 check(ui.workspace_mode==0 and ui.game_camera_tabs.current_tab==0 and ui.region_camera_pending,"explicit camera-registration action opens focus/composition inside gameplay")
 check(not ui.play_button.is_visible_in_tree() and not ui.duration.is_visible_in_tree() and ui.document.data.targets.is_empty(),"registration begins without cinematic controls or auto-created focus")
 await drag(map_point(Vector2(-1.5,12)),map_point(Vector2(-1.5,15)))
 check(ui.document.data.targets.size()==1 and ui.candidate_rows.size()>0 and ui.document.data.cuts.is_empty(),"deliberate map drag creates focus and real camera candidates only")
 var chosen:=-1
 for i in ui.candidate_rows.size():
  var camera:Dictionary=ui.candidate_rows[i].candidate
  if camera.ok and camera.id.ends_with("_2_1_0"):chosen=i;break
 check(chosen>=0,"real valid camera candidate exists")
 if chosen<0:quit(1);return
 var expected_id:String=ui.candidate_rows[chosen].candidate.id
 await choose_card(chosen)
 check(ui.selected_candidate==chosen and ui.working_cut.id==expected_id and not ui.add_button.disabled,"actual card click selects geometry-validated camera")
 if ui.selected_candidate!=chosen:quit(1);return
 var before_choice:=JSON.stringify(ui.working_cut)
 await click_control(ui.workspace_mode_buttons[1]);await click_control(ui.workspace_mode_buttons[0])
 check(ui.region_camera_pending and ui.game_camera_tabs.current_tab==0 and JSON.stringify(ui.working_cut)==before_choice,"mode switch preserves deliberate registration and selected camera")
 check(visible_inside(ui.add_button),"camera registration action reachable")
 await click_control(ui.add_button)
 check(ui.document.data.cuts.size()==1 and regions.active and not ui.region_camera_pending,"actual adoption returns directly to region authoring")
 if not regions.active:quit(1);return
 check(ui.map_help.text.contains("矩形") and not ui.map_help.text.contains("画角を登録") and ui.status.text.contains("矩形"),"adoption advances map and footer guidance to rectangle editing")
 check(regions.document.regions.is_empty() and track.doc.rules.is_empty() and regions.selected_cut_id()==ui.document.data.cuts[0].id and regions.condition.selected==R.CONDITIONS.find("within"),"registered static camera selected; visible within condition; no implicit region or rule")
 await click_control(regions.mode_strip.buttons[0])
 await drag(map_point(Vector2(-3.,11.5)),map_point(Vector2(.1,12.5)))
 check(regions.document.regions.size()==1 and regions.document.regions[0].condition=="within","explicit rectangle drag creates first within-region")
 # Select the drawing tool again explicitly to create another region.
 await click_control(regions.mode_strip.buttons[3]);await click_control(regions.mode_strip.buttons[0])
 regions.priority.value=1.
 await drag(map_point(Vector2(-.1,11.5)),map_point(Vector2(3.,12.5)))
 check(regions.document.regions.size()==2 and regions.selected_id=="r2","second explicit region created")
 var region_before:=JSON.stringify(regions.document)
 await click_control(ui.workspace_mode_buttons[1]);await click_control(ui.workspace_mode_buttons[0])
 check(regions.active and regions.selected_id=="r2" and JSON.stringify(regions.document)==region_before,"game mode resumes selected region with no change to geometry")
 await click_control(ui.workspace_tool_buttons[5])
 await click_control(track.tool_strip.buttons[3]);await click(map_point(Vector2(-1.5,12)))
 check(track.region_id()=="r1" and track.doc.rules.is_empty(),"fixed/follow workspace selects first region without auto rule")
 await click_control(track.position_strip.buttons[0]);await click_control(track.gaze_strip.buttons[0])
 ui.details_scroll.ensure_control_visible(track.commit_button);await tick()
 await click_control(track.commit_button)
 check(track.doc.rules.size()==1 and track.doc.rules[0].position=="fixed","fixed camera explicitly confirmed")
 check(track.tool_mode.selected==3 and not track.player_valid,"confirming a rule leaves map in explicit selection mode")
 await click(map_point(Vector2(1.5,12)))
 print("POST_COMMIT_SELECTION selected=",track.region_id()," test_mode=",track.tool_mode.selected," active_trial=",track.player_valid)
 check(track.region_id()=="r2" and not track.player_valid and track.doc.rules.size()==1 and track.doc.rules[0].position=="fixed","next map click selects r2 without redirecting input or overwriting r1")
 if track.region_id()!="r2":
  print("GAMEPLAY_FIRST_USE ",checks," checks ",failures," failures");quit(1);return
 await click_control(track.position_strip.buttons[1]);await click_control(track.gaze_strip.buttons[1])
 check(track.commit_button.disabled and track.baseline==null,"follow cannot confirm before explicit baseline")
 await click(map_point(Vector2(1.5,12)))
 ui.details_scroll.ensure_control_visible(track.commit_button);await tick()
 await click_control(track.commit_button)
 check(track.doc.rules.size()==2 and track.doc.rules[-1].position=="relative" and track.doc.rules[-1].gaze=="player","follow camera explicitly confirmed")
 check(track.gameplay_export_reason().is_empty(),"both real rules satisfy existing export gate")
 # Editing selection and trial-player winner are independent concepts.
 await click_control(track.tool_strip.buttons[3]);await click(map_point(Vector2(-1.5,12)))
 check(track.region_id()=="r1" and track.region_select.get_selected_metadata()=="r1" and ui.preview_hint.text.contains("r1"),"actual selection syncs dropdown and selected preview heading")
 await click_control(track.tool_strip.buttons[0]);await click(map_point(Vector2(1.5,12)))
 for i in 15:await physics_frame
 await tick()
 print("SELECTION_REPRO selected=",track.region_id()," winner=",track.winner," preview=",ui.preview_hint.text)
 check(track.region_id()=="r1" and track.winner=="r2" and track.player_valid and not track.last_pose.is_empty(),"test avatar can enter r2 without changing edit selection r1")
 check(ui.preview_hint.text.contains("r1") and ui.preview_hint.text.contains("r2"),"trial heading distinguishes active r2 from editing r1")
 await click_control(track.tool_strip.buttons[3]);await click(map_point(Vector2(1.5,12)))
 await tick()
 print("SELECTION_REPRO after select selected=",track.region_id()," winner=",track.winner," player_valid=",track.player_valid," preview=",ui.preview_hint.text)
 check(track.region_id()=="r2" and track.region_select.get_selected_metadata()=="r2" and not track.player_valid and track.winner.is_empty() and track.last_pose.is_empty() and track.camera.global_position.distance_to(Vector3(ui.document.data.cuts[0].camera[0],ui.document.data.cuts[0].camera[1],ui.document.data.cuts[0].camera[2]))<.001,"returning to selection clears prior trial and shows the selected registered reference")
 check(ui.preview_hint.text.contains("r2") and not ui.preview_hint.text.contains("試用中"),"selection preview heading is no longer a trial indication")
 var accepted:=JSON.stringify([ui.document.data,regions.document,track.doc])
 await click_control(ui.workspace_mode_buttons[1])
 check(ui.duration.is_visible_in_tree() and ui.play_button.is_visible_in_tree(),"cinematic mode restores duration and play")
 await click_control(ui.workspace_mode_buttons[0])
 check(regions.active and JSON.stringify([ui.document.data,regions.document,track.doc])==accepted,"mode switch preserves committed camera, regions and rules exactly")
 root.size=Vector2i(700,650);await tick();await tick()
 check(visible_inside(ui.map_canvas) and visible_inside(ui.workspace_tool_buttons[5]) and ui.body.get_global_rect().end.y<=650,"700x650 gameplay map and navigation reachable")
 print("GAMEPLAY_FIRST_USE ",checks," checks ",failures," failures")
 quit(1 if failures>0 else 0)
