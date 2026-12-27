extends SceneTree
var checks:=0
var failures:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
 checks+=1
 if not ok:failures+=1;printerr("FAIL ",label)
func run():
 var ui=load("res://editor/Editor.tscn").instantiate()
 root.add_child(ui);root.size=Vector2i(700,650)
 for i in 500:
  if ui.status!=null and ui.status.text.contains("俯瞰図"):break
  await process_frame
 await process_frame
 ck(not ui.game_reference_toggle.visible and ui.game_reference_toggle.disabled,"unavailable existing-camera overlay hidden and disabled")
 ck(not ui.visual_play.get_parent().visible and ui.visual_play.disabled and ui.audio_play.disabled,"unavailable game effect/audio row hidden and disabled")
 ck(not ui.character_mode.visible and ui.character_mode.is_item_disabled(1),"unsupported character choice hidden, color silhouette retained")
 var idx:int=ui.game_camera_workspace.get_index()
 ck(ui.game_camera_tabs.is_tab_hidden(idx) and ui.game_camera_tabs.is_tab_disabled(idx),"unsupported adapter tab hidden and disabled")
 var labels=ui.character_status.get_parent().find_children("*","Label",false,false)
 var visible_notes=0
 for n in labels:
  if n.visible and n.text.contains("未接続") and not n.tooltip_text.is_empty():visible_notes+=1
 ck(visible_notes==1,"one explanatory capability note remains")
 ck(ui.game_camera_tabs.get_current_tab_control()!=ui.game_camera_workspace,"normal tabs remain active")
 print("CAPABILITY_VISIBILITY ",checks," checks ",failures," failures")
 quit(1 if failures else 0)
