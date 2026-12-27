extends SceneTree
var ui:Control
var checks:=0
var failures:=0
func _initialize(): call_deferred("run")
func ck(ok:bool,desc:String):
 checks+=1;failures+=int(not ok);print(("PASS " if ok else "FAIL ")+desc)
func tick():
 await process_frame
 await process_frame
func click(p:Vector2):
 for down in [true,false]:
  var e:=InputEventMouseButton.new()
  e.button_index=MOUSE_BUTTON_LEFT;e.pressed=down;e.position=p;e.global_position=p
  root.push_input(e,true);await process_frame
func drag(a:Vector2,b:Vector2):
 var e:=InputEventMouseButton.new()
 e.button_index=MOUSE_BUTTON_LEFT;e.pressed=true;e.position=a;e.global_position=a;e.button_mask=MOUSE_BUTTON_MASK_LEFT;root.push_input(e,true);await process_frame
 for i in range(1,11):
  var ev:=InputEventMouseMotion.new();ev.position=a.lerp(b,float(i)/10.0);ev.global_position=ev.position;ev.relative=(b-a)/10.;ev.button_mask=MOUSE_BUTTON_MASK_LEFT;root.push_input(ev,true);await process_frame
 e=InputEventMouseButton.new();e.button_index=MOUSE_BUTTON_LEFT;e.pressed=false;e.position=b;e.global_position=b;root.push_input(e,true);await tick()
func type_text(s:String):
 for c in s:
  var ev:=InputEventKey.new();ev.unicode=c.unicode_at(0);ev.pressed=true;root.push_input(ev,true);await process_frame
func run():
 root.size=Vector2i(1180,850)
 ui=load("res://editor/Editor.tscn").instantiate();root.add_child(ui)
 for i in 500:
  if ui.status!=null and ui.status.text.contains("俯瞰図"):break
  await process_frame
 await physics_frame;await physics_frame;await tick()
 ck(ui.body is HSplitContainer and ui.workspace_mode_buttons.size()==2,"two modes and native resizable split")
 ck(ui.workspace_tool_buttons[3].visible and not ui.workspace_tool_buttons[4].visible,"cinematic tools only")
 var frozen:=JSON.stringify(ui.document.data)
 await click(ui.workspace_mode_buttons[0].get_global_rect().get_center())
 ck(ui.workspace_mode==0 and ui.workspace_tool_buttons[4].visible and ui.workspace_tool_buttons[5].visible and not ui.workspace_tool_buttons[3].visible,"gameplay mode available tools only")
 ck(JSON.stringify(ui.document.data)==frozen,"mode change does not mutate document")
 await click(ui.workspace_mode_buttons[1].get_global_rect().get_center())
 var old:float=ui.map_canvas.size.x
 var left:Control=ui.body.get_child(0)
 var split:=Vector2(left.get_global_rect().end.x+6,ui.body.get_global_rect().get_center().y)
 await drag(split,split+Vector2(100,0))
 ck(ui.map_canvas.size.x>old+30,"actual divider drag increases map width")
 print("WIDTH ",old," -> ",ui.map_canvas.size.x)
 await drag(split+Vector2(100,0),split)
 ck(absf(ui.map_canvas.size.x-old)<5,"actual divider reverse drag restores width")
 ui.mark_target(Vector2(-1.5,12),Vector2(0,1))
 await tick()
 var count:int=ui.candidate_rows.size()
 ck(count>2,"real candidate grid generated")
 ui.choose_candidate(0)
 var id:String=ui.candidate_rows[ui.selected_candidate].candidate.id
 var cut:=JSON.stringify(ui.working_cut)
 await click(ui.candidate_search.get_global_rect().get_center())
 await type_text("遠景")
 ck(ui.candidate_search.text=="遠景","real text entry in search")
 ck(ui.candidate_rows.size()<count and ui.candidate_rows.size()>0,"search actually filters cards")
 ck(ui.selected_candidate>=0 and ui.candidate_rows[ui.selected_candidate].candidate.id==id and JSON.stringify(ui.working_cut)==cut,"nonmatching selected candidate stays visible and draft unchanged")
 ui.candidate_search.text="該当なしxyz";ui.candidate_search.text_changed.emit(ui.candidate_search.text);await tick()
 ck(ui.candidate_rows.size()==1 and ui.candidate_rows[0].candidate.id==id,"empty result preserves only selected candidate")
 # Reproduce the first-use failure: expand map, retain a no-match query, shrink window.
 var split_now:=Vector2(left.get_global_rect().end.x+6,ui.body.get_global_rect().get_center().y)
 await drag(split_now,split_now+Vector2(265,0))
 ui.candidate_search.text="該当しない非常に長い検索文字列xyz".repeat(12);ui.candidate_search.text_changed.emit(ui.candidate_search.text)
 for dims in [Vector2i(780,650),Vector2i(700,650)]:
  root.size=dims;await tick();await tick()
  print("NARROW ",dims," right=",ui.body.get_child(1).size," adopt=",ui.add_button.get_global_rect())
  ck(ui.add_button.get_global_rect().end.y<=dims.y and ui.add_button.get_global_rect().end.x<=dims.x and ui.add_button.is_visible_in_tree(),"adopt remains reachable after long search/divider/resize "+str(dims))
  ck(ui.candidate_rows.size()==1 and ui.candidate_rows[0].candidate.id==id and JSON.stringify(ui.working_cut)==cut,"pinned candidate/working cut survive resize "+str(dims))
 var right_scroll:ScrollContainer=ui.body.get_child(1).get_node("RightPaneScroll")
 right_scroll.ensure_control_visible(ui.candidate_search);await tick()
 ck(right_scroll.get_global_rect().intersects(ui.candidate_search.get_global_rect()),"search is reachable in narrow scroll pane")
 right_scroll.ensure_control_visible(ui.candidate_list);await tick()
 ck(right_scroll.get_global_rect().intersects(ui.candidate_list.get_global_rect()),"candidate cards are reachable in narrow scroll pane")
 await click(ui.add_button.get_global_rect().get_center())
 ck(ui.timeline.item_count==1,"actual sticky Adopt works while no-match search remains")
 root.size=Vector2i(1180,850);await tick()
 ui.candidate_search.text="";ui.candidate_search.text_changed.emit("");await tick()
 ck(ui.candidate_rows.size()==count,"clearing restores all candidates")
 await tick()
 ck(ui.timeline.item_count==1 and ui.timeline.get_parent().get_parent()==ui.adopted_area,"adopted shots and key list remain in left selection area")
 await click(ui.workspace_tool_buttons[3].get_global_rect().get_center())
 ck(ui.motion_panel.mode.get_parent()==ui.drawing_tools and ui.motion_panel.mode.is_visible_in_tree(),"motion drawing tools above map")
 var previous:=JSON.stringify(ui.document.data)
 await click(ui.workspace_mode_buttons[0].get_global_rect().get_center())
 ck(not ui.motion_panel.mode.is_visible_in_tree() and JSON.stringify(ui.document.data)==previous,"switch from motion preserves authored cut")
 await click(ui.workspace_tool_buttons[4].get_global_rect().get_center())
 ck(ui.trigger_workspace.mode_strip.get_parent()==ui.drawing_tools and ui.trigger_workspace.condition_strip.get_parent()==ui.selection_area,"region tools above map and contextual conditions below")
 await click(ui.workspace_tool_buttons[5].get_global_rect().get_center())
 ck(ui.tracking_workspace.tool_strip.get_parent()==ui.drawing_tools,"tracking tools above map")
 for dimensions in [Vector2i(1180,850),Vector2i(700,650)]:
  root.size=dimensions;await tick()
  ck(ui.map_canvas.size.y>=170 and ui.candidate_list.size.y>=110,"useful map and candidate heights "+str(dimensions))
  ck(ui.body.get_global_rect().end.x<=dimensions.x and ui.body.get_global_rect().end.y<=dimensions.y,"split inside window "+str(dimensions))
 print("TWO_PANE_UX ",checks," checks ",failures," failures")
 quit(1 if failures else 0)
