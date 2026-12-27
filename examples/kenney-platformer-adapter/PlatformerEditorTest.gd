extends SceneTree
const R=preload("res://editor/TriggerRegions.gd")
const T=preload("res://editor/TrackingCamera.gd")
var failures=0
func _initialize():call_deferred("run")
func ck(ok:bool,msg:String):
 print(("PASS " if ok else "FAIL ")+msg)
 if not ok:failures+=1
func run():
 var ui=load("res://editor/Editor.tscn").instantiate();root.add_child(ui);root.size=Vector2i(1180,850)
 for i in 500:
  if ui.status!=null and ui.status.text.contains("俯瞰図"):break
  await process_frame
 if ui.status==null:quit(1);return
 await physics_frame;await physics_frame
 ck(ui.adapter.MAP_ID=="kenney/3d-platformer","same Editor scene loads actual public platformer")
 ui.map_canvas.center=Vector2(-11,0);ui.map_canvas.span=32.;ui.map_canvas.update_view()
 ui.mark_target(Vector2(-7.,-.7),Vector2(0,1))
 var chosen=-1
 for i in ui.candidate_rows.size():
  var candidate=ui.candidate_rows[i].candidate
  if candidate.ok and candidate.id.ends_with("_0_1_0"):chosen=i;break
 ck(chosen>=0,"geometry-generated candidate")
 if chosen<0:quit(1);return
 ui.choose_candidate(chosen);ui.adopt_selected()
 ck(ui.document.data.cuts.size()==1,"actual candidate adoption")
 var regions=ui.trigger_workspace
 ui.game_camera_tabs.current_tab=regions.get_index();await process_frame
 regions.refresh();regions.cut_select.select(0);regions.condition.select(R.CONDITIONS.find("within"));regions.margin.value=0.;regions.dwell.value=0.
 ck(regions.create_shape(R.rectangle(Vector2(-8.,-.95),Vector2(-6.95,-.45))),"actual fixed rectangle")
 regions.priority.value=1.
 ck(regions.create_shape(R.rectangle(Vector2(-7.05,-.95),Vector2(-6.,-.45))),"actual follow rectangle")
 var track=ui.tracking_workspace
 ui.game_camera_tabs.current_tab=track.get_index();await process_frame
 track.reset_doc();track.region_select.select(0);track.load_form();track.position_mode.select(0);track.gaze_mode.select(0);track.commit_form()
 track.region_select.select(1);track.load_form();track.position_mode.select(1);track.gaze_mode.select(1);track.baseline=[-6.5,-.7];track.commit_form()
 ck(track.doc.rules.size()==2,"actual tracking forms: fixed/focus and relative/player")
 var path=OS.get_environment("DEMO_OUT")
 for pair in [["scene.json",ui.document.data],["triggers.json",regions.document],["tracking.json",track.doc]]:
  var f=FileAccess.open(path.path_join(pair[0]),FileAccess.WRITE);f.store_string(JSON.stringify(pair[1],"",true,true));f.close()
 var ok=await track.export_gameplay(path)
 ck(ok,"actual UI gameplay export starts")
 while track.gameplay_busy:await process_frame
 ck(FileAccess.file_exists(track.gameplay_destination.path_join("manifest.json")),"actual UI verified bundle exists")
 print("DEMO_BUNDLE "+track.gameplay_destination)
 print("DEMO_MAP "+ui.adapter.revision)
 quit(1 if failures else 0)
