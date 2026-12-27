extends SceneTree
const M=preload("res://editor/MotionPath.gd")
const C=preload("res://editor/Candidates.gd")
var checks:=0
var failures:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
 checks+=1;failures+=int(not ok);print(("PASS " if ok else "FAIL ")+label)
func pointer(p:Vector2,button:int,down:bool):
 var e:=InputEventMouseButton.new();e.position=p;e.global_position=p;e.button_index=button;e.pressed=down
 root.push_input(e);await process_frame
func click(p:Vector2):
 await pointer(p,MOUSE_BUTTON_LEFT,true);await pointer(p,MOUSE_BUTTON_LEFT,false)
func drag(a:Vector2,b:Vector2):
 await pointer(a,MOUSE_BUTTON_LEFT,true)
 for i in range(1,7):
  var e:=InputEventMouseMotion.new();e.position=a.lerp(b,float(i)/6.);e.global_position=e.position;e.relative=(b-a)/6.;e.button_mask=MOUSE_BUTTON_MASK_LEFT
  root.push_input(e);await process_frame
 await pointer(b,MOUSE_BUTTON_LEFT,false)
func wheel(p:Vector2,button:int):
 await pointer(p,button,true);await pointer(p,button,false)
func layout(ui:Control,dimensions:Vector2i):
 root.size=dimensions;await process_frame;await process_frame;await process_frame
 var tab:ScrollContainer=ui.motion_tab;var bar:=tab.get_v_scroll_bar()
 ck(tab.clip_contents and tab.horizontal_scroll_mode==ScrollContainer.SCROLL_MODE_DISABLED and tab.follow_focus,"vertical clipped/focus-aware workspace %s"%dimensions)
 ck(ui.timeline.get_global_rect().end.y<=ui.details_scroll.get_global_rect().position.y and ui.details_scroll.get_global_rect().end.y<=dimensions.y and ui.status.get_global_rect().end.y<=dimensions.y,"timeline above clipped details and footer inside window %s"%dimensions)
 ck(ui.map_canvas.size.y>=ui.map_canvas.get_combined_minimum_size().y and tab.size.y>=140,"map and editor retain useful height %s"%dimensions)
 ck(bar.visible and bar.max_value>bar.page,"visible scroll affordance %s"%dimensions)
 tab.scroll_vertical=0;await process_frame
 var tool:Control=ui.motion_panel.mode
 ck(ui.drawing_tools.get_global_rect().encloses(tool.get_global_rect()) and tool.get_global_rect().end.y<=ui.map_canvas.global_position.y,"drawing tools initially reachable above map %s"%dimensions)
 ck(Rect2(tab.global_position,tab.size).encloses(ui.motion_panel.status.get_global_rect()),"status initially visible %s"%dimensions)
 var point:=tab.global_position+Vector2(8,tab.size.y-14)
 for i in 10:await wheel(point,MOUSE_BUTTON_WHEEL_DOWN)
 ck(tab.scroll_vertical>0,"real wheel scrolls settings %s"%dimensions)
 ck(Rect2(tab.global_position,tab.size).encloses(ui.motion_panel.gaze_legend.get_global_rect()),"last setting is reachable via wheel %s"%dimensions)
 tab.scroll_vertical=0;await process_frame
 ck(Rect2(tab.global_position,tab.size).encloses(ui.motion_panel.seconds.get_global_rect()),"duration returns into view %s"%dimensions)
func run():
 var ui=load("res://editor/Editor.tscn").instantiate();root.add_child(ui);root.size=Vector2i(1152,648)
 for i in 500:
  if ui.status!=null and ui.status.text.contains("俯瞰図"):break
  await process_frame
 await physics_frame;await physics_frame
 ui.mark_target(Vector2(-1.5,12),Vector2(0,1))
 var chosen:=-1
 for i in ui.candidate_rows.size():
  var c:Dictionary=ui.candidate_rows[i].candidate
  if c.ok and c.id.ends_with("_2_1_0"):chosen=i;break
 ck(chosen>=0,"real static candidate")
 if chosen<0:quit(1);return
 ui.choose_candidate(chosen);ui.adopt_selected()
 ui.game_camera_tabs.current_tab=ui.motion_tab.get_index();await process_frame;await process_frame
 await layout(ui,Vector2i(1152,648));await layout(ui,Vector2i(700,650))
 var panel=ui.motion_panel;var cut:Dictionary=ui.document.data.cuts[0]
 ck(panel.seconds.suffix=="秒" and panel.seconds.tooltip_text.contains("下書き"),"duration has units and draft scope")
 await click(panel.mode.buttons[1].get_global_rect().get_center())
 ck(panel.mode.selected==1,"actual pen button click")
 var eye:=M.flat(C.vector3(cut.camera));var subject=ui.document.subject_for(cut)
 var support:Dictionary=ui.adapter.ground_at(eye);var height:float=float(cut.camera[1])-float(support.point.y)
 var valid_route:Array[Vector2]=[]
 for direction in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
  var v:Array[Vector2]=[eye,eye+direction*.75]
  if M.validate(ui.adapter,cut,subject,M.make(v,height,4.),false).ok:valid_route=v;break
 ck(not valid_route.is_empty(),"valid ground and visibility for real test route")
 if valid_route.is_empty():quit(1);return
 ui.map_canvas.center=eye;ui.map_canvas.span=8.;ui.map_canvas.update_view();await process_frame
 var a:Vector2=ui.map_canvas.global_position+ui.map_canvas.screen_at(valid_route[0])
 var b:Vector2=ui.map_canvas.global_position+ui.map_canvas.screen_at(valid_route[1])
 var saved:=JSON.stringify(ui.document.data)
 await click(a)
 ck(panel.draft_motion.is_empty() and panel.status.text.contains("ドラッグ") and JSON.stringify(ui.document.data)==saved,"single click yields guidance, not invalid route or mutation")
 await drag(a,b)
 ck(not panel.draft_motion.is_empty() and panel.draft_motion.duration==4.0 and panel.status.text.contains("片道4.0秒"),"actual map drag forms 4-second draft")
 if panel.draft_motion.is_empty():quit(1);return
 var line:LineEdit=panel.seconds.get_line_edit();line.grab_focus();line.text="4.5";var ev:=InputEventKey.new();ev.keycode=KEY_ENTER;ev.pressed=true;root.push_input(ev);await process_frame
 ev=InputEventKey.new();ev.keycode=KEY_ENTER;ev.pressed=false;root.push_input(ev);await process_frame
 ck(is_equal_approx(panel.seconds.value,4.5) and is_equal_approx(panel.draft_motion.duration,4.5) and panel.status.text.contains("片道4.5秒"),"actual enter submits draft duration and updates visible status")
 ck(JSON.stringify(ui.document.data)==saved,"draft edit does not modify accepted cut or static duration")
 # Existing candidate UI commits two distinct keys, keeping the new duration.
 var keys:Array[int]=[]
 for i in ui.candidate_rows.size():
  if ui.candidate_rows[i].candidate.ok:keys.append(i)
  if keys.size()==2:break
 ck(keys.size()==2,"two valid camera keys")
 if keys.size()==2:
  var listing:ItemList=ui.candidate_list
  var pane_scroll:ScrollContainer=ui.body.get_child(1).get_node("RightPaneScroll")
  pane_scroll.ensure_control_visible(listing);await process_frame;await process_frame
  var first_id:String=ui.candidate_rows[keys[0]].candidate.id
  var second_id:String=ui.candidate_rows[keys[1]].candidate.id
  var first_thumb:String=ui.candidate_rows[keys[0]].key
  var control_before:Rect2=panel.key_mode.get_global_rect()
  var map_before:Rect2=ui.map_canvas.get_global_rect()
  var list_before:Rect2=listing.get_global_rect()
  await click(listing.get_global_rect().position+listing.get_item_rect(keys[0]).get_center())
  ck(panel.key_mode.get_global_rect().is_equal_approx(control_before) and ui.map_canvas.get_global_rect().is_equal_approx(map_before) and listing.get_global_rect().is_equal_approx(list_before),"first key does not move map, mode control, or candidate grid")
  ck(panel.pending_keys.size()==1 and panel.pending_keys[0].id==first_id,"actual candidate click adds first key")
  # Repeat first-key change at the original wider window, with the left
  # key strip sharing the adopted-list row rather than consuming height.
  root.size=Vector2i(1180,850);await process_frame;await process_frame;await process_frame
  pane_scroll.ensure_control_visible(listing);await process_frame;await process_frame
  await click(listing.get_global_rect().position+listing.get_item_rect(keys[0]).get_center())
  ck(panel.pending_keys.is_empty(),"first key can be explicitly deselected")
  control_before=panel.key_mode.get_global_rect();map_before=ui.map_canvas.get_global_rect();list_before=listing.get_global_rect()
  await click(listing.get_global_rect().position+listing.get_item_rect(keys[0]).get_center())
  ck(panel.pending_keys.size()==1 and panel.key_mode.get_global_rect().is_equal_approx(control_before) and ui.map_canvas.get_global_rect().is_equal_approx(map_before) and listing.get_global_rect().is_equal_approx(list_before),"first key does not move controls at 1180x850")
  ck(ui.key_scroll.is_visible_in_tree() and ui.key_scroll.get_parent()==ui.timeline.get_parent(),"selected key strip remains alongside adopted shots on the left")
  root.size=Vector2i(700,650);await process_frame;await process_frame;await process_frame
  pane_scroll.ensure_control_visible(listing);await process_frame;await process_frame
  var draft_before:=JSON.stringify(panel.draft_motion);var keys_before:=JSON.stringify(panel.pending_keys)
  await click(panel.key_mode.get_global_rect().get_center())
  ck(not panel.key_mode.button_pressed and JSON.stringify(panel.pending_keys)==keys_before,"toggle off keeps pending key")
  await click(ui.workspace_tool_buttons[0].get_global_rect().get_center())
  await click(ui.workspace_tool_buttons[3].get_global_rect().get_center())
  ck(JSON.stringify(panel.draft_motion)==draft_before and JSON.stringify(panel.pending_keys)==keys_before,"tab roundtrip retains unfinished path and key order")
  pane_scroll.ensure_control_visible(listing);await process_frame;await process_frame
  await click(listing.get_global_rect().position+listing.get_item_rect(keys[1]).get_center())
  ck(ui.selected_cut==0 and JSON.stringify(panel.draft_motion)==draft_before and JSON.stringify(panel.pending_keys)==keys_before and JSON.stringify(ui.document.data)==saved,"candidate inspection with mode off preserves draft/selection/accepted cut")
  await click(panel.key_mode.get_global_rect().get_center())
  await click(listing.get_global_rect().position+listing.get_item_rect(keys[1]).get_center())
  ck(panel.pending_keys.size()==2 and panel.pending_keys[0].id==first_id and panel.pending_keys[1].id==second_id and ui.candidate_rows[keys[0]].key==first_thumb,"reselect second key preserves key order, identity and cached thumbnail")
  ck(panel.apply_button.is_visible_in_tree() and not panel.apply_button.disabled and panel.apply_button.get_global_rect().end.y<=root.size.y,"visible ready apply control")
  await click(panel.apply_button.get_global_rect().get_center())
  ck(cut.has("motion") and is_equal_approx(cut.motion.duration,4.5) and panel.draft_motion.is_empty(),"draft duration becomes adopted motion duration")
  ck(panel.running,"accepted route begins actual preview loop")
  var prior:Vector3=ui.preview_camera.global_position
  panel._physics_process(.75);await process_frame
  ck(panel.running and ui.preview_camera.global_position.distance_to(prior)>.01,"runtime preview advances along validated route")
  var adopted:=JSON.stringify(ui.document.data);panel.seconds.value=5.0
  ck(JSON.stringify(ui.document.data)==adopted and panel.status.text.contains("確定動線は変更なし"),"editing next draft never silently modifies adopted path")
  if not panel.timing_spins.is_empty():
   var tab:ScrollContainer=ui.motion_tab
   tab.scroll_vertical=0;await process_frame
   var line_edit:LineEdit=panel.timing_spins[0].get_line_edit();line_edit.grab_focus();await process_frame;await process_frame
   ck(tab.scroll_vertical>0 and tab.get_global_rect().encloses(line_edit.get_global_rect()),"focusing lower timing control scrolls it into view")
 if cut.has("motion"):
  var accepted:=JSON.stringify(ui.document.data)
  panel.stop(true)
  await click(panel.mode.buttons[1].get_global_rect().get_center())
  await drag(a,b)
  ck(panel.has_draft() and panel.cancel_draft_button.is_visible_in_tree(),"new draft has a visible explicit cancel")
  await click(panel.cancel_draft_button.get_global_rect().get_center())
  ck(not panel.has_draft() and panel.pending_keys.is_empty() and JSON.stringify(ui.document.data)==accepted,"cancel new draft leaves committed motion byte-identical")
 ui.timeline.deselect_all();await process_frame
 await click(ui.timeline.get_global_rect().position+Vector2(20,16))
 ck(ui.timeline.get_selected_items().has(0),"timeline receives real click above details")
 print("DEMO_MOTION_VIEWPORT checks=",checks," failures=",failures)
 quit(1 if failures else 0)
