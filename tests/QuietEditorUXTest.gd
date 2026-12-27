extends SceneTree
var ui:Control
var checks:=0
var failures:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
 checks+=1;failures+=int(not ok);print(("PASS " if ok else "FAIL ")+label)
func tick():
 for i in 4:await process_frame
func click(c:Control):
 await click_at(c.get_global_rect().get_center())
func click_at(p:Vector2):
 for pressed in [true,false]:
  var e:=InputEventMouseButton.new();e.button_index=MOUSE_BUTTON_LEFT;e.position=p;e.global_position=p;e.pressed=pressed;e.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
  root.push_input(e,true);await process_frame
 await tick()
func run():
 root.size=Vector2i(1180,850)
 ui=load("res://editor/Editor.tscn").instantiate();root.add_child(ui)
 for i in 500:
  if ui.status!=null and ui.status.text.contains("俯瞰図"):break
  await process_frame
 await physics_frame;await physics_frame;await tick()
 ck(ui.empty_timeline_hint.is_visible_in_tree() and not ui.cut_bar.is_visible_in_tree() and not ui.timeline.is_visible_in_tree(),"empty timeline collapsed")
 ck(not ui.height_row.is_visible_in_tree() and not ui.advanced_row.is_visible_in_tree(),"fixed height and advanced defaults collapsed")
 await click(ui.workspace_tool_buttons[3]);await click(ui.motion_panel.mode.buttons[1]);await click(ui.map_canvas)
 ck(not ui.motion_panel.has_draft() and not ui.motion_panel.drawing and ui.motion_panel.shown_keys().is_empty() and not ui.key_scroll.is_visible_in_tree(),"current motion contract rejects keys without an adopted cut")
 await click(ui.workspace_tool_buttons[0])
 await click(ui.workspace_mode_buttons[0])
 ck(ui.status.text.contains("画角を登録"),"game mode has relevant guidance")
 await click(ui.workspace_mode_buttons[1])
 ck(ui.status.text.is_empty(),"cinematic mode clears unrelated status")
 ui.mark_target(Vector2(-1.5,12),Vector2(0,1));await tick()
 ck(ui.candidate_rows.size()>2 and ui.candidate_group.visible,"real generated group has shared metadata")
 ck(not ui.shared_candidate_composition.is_empty() and ui.candidate_list.get_item_text(0).strip_edges().is_empty(),"common composition appears only once")
 ck(ui.candidate_rows[0].has("shot") and not ui.candidate_list.get_item_tooltip(0).is_empty(),"per-candidate diagnostics retained")
 var first:=0
 for i in ui.candidate_rows.size():
  if ui.candidate_rows[i].candidate.ok:first=i;break
 ui.choose_candidate(first);await tick()
 ck(not ui.preview_hint.text.contains("秒"),"unregistered candidate has no timeline duration")
 ck(ui.working_cut.duration==2.0,"default internal candidate duration unchanged")
 var snapshot:=JSON.stringify(ui.document.data)
 await click(ui.eye_lock)
 ck(ui.height_row.is_visible_in_tree() and not ui.eye_lock.button_pressed,"actual position unlock reveals height")
 await click(ui.eye_lock)
 ck(not ui.height_row.is_visible_in_tree() and ui.eye_lock.button_pressed,"position lock collapses height again")
 await click(ui.advanced_toggle)
 ck(ui.advanced_row.is_visible_in_tree() and ui.fov_control.is_visible_in_tree(),"fine-tuning disclosure opens all numerical controls")
 ck(ui.fov_control.value==ui.working_cut.fov,"precise FOV retains actual candidate value")
 await click(ui.advanced_toggle)
 ck(not ui.advanced_row.is_visible_in_tree() and JSON.stringify(ui.document.data)==snapshot,"disclosure alone never alters scene")
 # Real classifier mixed values rather than changing document: apply a different
 # composition to one candidate, exercise grouping and verify it remains visible.
 var candidate:Dictionary=ui.candidate_rows[first].candidate.duplicate(true)
 preload("res://editor/CompositionPresets.gd").stamp(candidate,preload("res://editor/CompositionPresets.gd").by_index(1))
 ui.update_candidate_tile_label(first,candidate);await tick()
 ck(ui.shared_candidate_composition.is_empty() and not ui.candidate_list.get_item_text(first).is_empty(),"mixed composition remains on individual cards")
 ui.update_candidate_tile_label(first,ui.candidate_rows[first].candidate);await tick()
 ck(not ui.shared_candidate_composition.is_empty(),"common composition recollapses")
 var second_row:int=ui.candidate_list.max_columns
 var hit:Rect2=ui.candidate_badges.icon_rect(second_row)
 await click_at(ui.candidate_list.global_position+hit.get_center())
 ck(ui.selected_candidate==second_row,"second compact thumbnail row receives matching actual pointer input")
 await click(ui.add_button)
 ck(ui.document.data.cuts.size()==1 and ui.timeline.is_visible_in_tree() and ui.cut_bar.is_visible_in_tree() and not ui.empty_timeline_hint.is_visible_in_tree(),"actual adopt expands timeline")
 ck(ui.preview_hint.text.contains("2.0秒") and ui.duration.editable,"registered cut displays editable duration")
 ui.duration.value=3.5;await tick()
 ck(ui.document.data.cuts[0].duration==3.5 and ui.timeline.get_item_text(0).contains("3.5") and ui.preview_hint.text.contains("3.5秒"),"actual accepted duration changes document and timeline")
 ui.reset_camera();await tick()
 ck(ui.document.data.cuts[0].duration==3.5 and ui.preview_hint.text.contains("3.5秒"),"camera reset does not undo accepted duration")
 root.size=Vector2i(700,650);await tick()
 ck(Rect2(Vector2.ZERO,Vector2(root.size)).encloses(ui.add_button.get_global_rect()),"sticky adoption remains accessible in narrow viewport")
 ui.remove_cut();await tick()
 ck(ui.document.data.cuts.is_empty() and not ui.timeline.is_visible_in_tree() and ui.empty_timeline_hint.is_visible_in_tree(),"remove last cut collapses timeline")
 print("QUIET_EDITOR_UX ",checks," checks ",failures," failures")
 quit(1 if failures else 0)
