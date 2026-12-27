extends SceneTree
## Actual editor entrypoint and GUI events; native offscreen or headless.
var ui:Control
var surface:Viewport
var failures:=0
var checks:=0
var native:=false
var out:=""
func _initialize():call_deferred("run")
func ck(ok:bool,note:String):
 checks+=1;failures+=int(not ok);print(("PASS " if ok else "FAIL ")+note)
func tick(n:int=6):
 for i in n:
  await process_frame
  if native:RenderingServer.force_draw(false)
func snap(name:String):
 await tick(30)
 if native and not out.is_empty():surface.get_texture().get_image().save_png(out.path_join(name+".png"))
func click(p:Vector2):
 for down in [true,false]:
  var e:=InputEventMouseButton.new();e.button_index=MOUSE_BUTTON_LEFT;e.pressed=down;e.position=p;e.global_position=p;e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
  surface.push_input(e,true);await tick(2)
 await tick()
func control(c:Control):await click(c.get_global_rect().get_center())
func world(p:Vector2)->Vector2:return ui.map_canvas.global_position+ui.map_canvas.screen_at(p)
func drag(a:Vector2,b:Vector2):
 var e:=InputEventMouseButton.new();e.button_index=MOUSE_BUTTON_LEFT;e.pressed=true;e.position=a;e.global_position=a;surface.push_input(e,true);await tick(2)
 for i in range(1,12):
  var m:=InputEventMouseMotion.new();m.position=a.lerp(b,float(i)/11.);m.global_position=m.position;m.relative=(b-a)/11.;m.button_mask=MOUSE_BUTTON_MASK_LEFT;surface.push_input(m,true);await tick(1)
 e=e.duplicate();e.position=b;e.global_position=b;e.pressed=false;surface.push_input(e,true);await tick()
func row_id(id:String)->int:
 for i in ui.candidate_rows.size():
  if ui.candidate_rows[i].candidate.id==id:return i
 return -1
func pick(id:String):
 var index:=row_id(id)
 if index<0:ck(false,"candidate missing "+id);return
 var box:Rect2=ui.candidate_badges.icon_rect(index)
 var p:Vector2=ui.candidate_list.get_global_rect().position+box.position+Vector2(10,18)
 await click(p)
func badges()->Array:
 if ui.candidate_badges.has_method("visible_context_badges"):return ui.candidate_badges.visible_context_badges()
 return ui.candidate_badges.visible_target_badges()
func marks()->Dictionary:
 var d={}
 for b in badges():
  var id:String=ui.candidate_rows[b.index].candidate.id
  d[id]=[b.get("kind","target"),b.text]
 return d
func motion_marks(ids:Array,note:String):
 var wanted={}
 for i in ids.size():wanted[ids[i]]=["motion",str(i+1)]
 var actual=marks()
 ck(actual==wanted,note+" actual="+str(actual)+" expected="+str(wanted))
func region_marks(id:String,candidate:String,note:String):
 var actual=marks();var wanted={}
 if not id.is_empty():wanted[candidate]=["region",id]
 ck(actual==wanted,note+" actual="+str(actual)+" expected="+str(wanted))
func expect_empty(note:String):ck(marks().is_empty(),note+" actual="+str(marks()))
func resize(v:Vector2i):
 surface.size=v;await tick(30)
func type_text(s:String):
 await control(ui.candidate_search)
 for c in s:
  var e:=InputEventKey.new();e.unicode=c.unicode_at(0);e.pressed=true;surface.push_input(e,true);await tick(1)
 await tick(10)
func run():
 native=DisplayServer.get_name()!="headless"
 out=OS.get_environment("BADGE_CAPTURE_DIR")
 if native:
  root.unfocusable=true;root.mode=Window.MODE_MINIMIZED
  var vp:=SubViewport.new();vp.size=Vector2i(1180,850);vp.own_world_3d=true;vp.gui_embed_subwindows=true;vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
  root.add_child(vp);surface=vp
 else:root.size=Vector2i(1180,850);surface=root
 ui=load("res://editor/Editor.tscn").instantiate();surface.add_child(ui)
 for i in 600:
  if ui.status!=null and ui.status.text.begins_with("俯瞰図を"):break
  await tick(1)
 await tick(25)
 await control(ui.workspace_tool_buttons[1])
 await control(ui.actor_add_button)
 await click(world(Vector2(.3,12.3)))
 await control(ui.workspace_tool_buttons[0])
 ck(ui.document.data.actors.size()==1 and ui.candidate_rows.size()>=3,"actual actor placement generates usable candidates")
 if ui.candidate_rows.size()<3:quit(2);return
 var ids:Array=[]
 for row in ui.candidate_rows:
  if row.candidate.ok and ids.size()<3:ids.append(row.candidate.id)
 if ids.size()<3:quit(2);return
 await pick(ids[0])
 expect_empty("focus mode must not show unrelated target number")
 await control(ui.add_button)
 ck(ui.document.data.cuts.size()==1,"actual adoption creates c1")
 await control(ui.workspace_tool_buttons[3])
 expect_empty("motion mode without path has no context number")
 await control(ui.motion_panel.mode.buttons[1])
 await drag(world(Vector2(3,14)),world(Vector2(3,5)))
 ck(ui.motion_panel.has_draft() and ui.motion_panel.key_mode.button_pressed,"actual drawn path enters key sequence")
 await pick(ids[0])
 motion_marks([ids[0]],"first selected key is one purple circle")
 await snap("motion-one")
 await pick(ids[1])
 ck(ui.motion_panel.shown_keys().size()==2,"real two selected motion keys")
 motion_marks([ids[0],ids[1]],"two keys use key order instead of shared target number")
 await snap("motion-two")
 # Locale switches must not change pending key order, candidate identity,
 # committed JSON, or the geometry-independent badge numbers.
 var locale_before:=JSON.stringify(ui.document.data)
 var draft_before:=JSON.stringify(ui.motion_panel.draft_motion)
 for index in [2,5,0]:
  ui.language_selector.select(index);ui.language_selector.item_selected.emit(index);await tick(18)
  motion_marks([ids[0],ids[1]],"motion badge order survives locale "+str(index))
 ck(JSON.stringify(ui.document.data)==locale_before and JSON.stringify(ui.motion_panel.draft_motion)==draft_before,"language changes do not rewrite draft or committed camera")

 if not ui.candidate_badges.has_method("visible_context_badges"):
  print("RED reproduced target badge IDs; intended context API absent")
  print("MOTION_KEY_BADGES ",checks," checks ",failures," failures")
  quit(1);return
 await control(ui.motion_panel.key_mode)
 motion_marks([ids[0],ids[1]],"inspection OFF retains motion key order")
 await pick(ids[2])
 motion_marks([ids[0],ids[1]],"unrelated inspected candidate has no number")
 await control(ui.motion_panel.key_mode)
 await pick(ids[0])
 motion_marks([ids[1]],"deselect compacts remaining key numbering")
 await pick(ids[0])
 motion_marks([ids[1],ids[0]],"reselection reorders both keys")
 await type_text("zzzz")
 ck(ui.candidate_search.text=="zzzz","real search input")
 motion_marks([ids[1],ids[0]],"search pins current motion keys")
 var frozen:=JSON.stringify(ui.document.data)
 await resize(Vector2i(700,650))
 motion_marks([ids[1],ids[0]],"narrow viewport preserves badge order")
 for badge in badges():
  ck(badge.icon.encloses(badge.rect),"badge contained within thumbnail")
 await snap("motion-narrow")
 await resize(Vector2i(1180,850))
 ui.candidate_search.clear();ui.candidate_search.text_changed.emit("");await tick(15)
 ck(JSON.stringify(ui.document.data)==frozen,"filter, resize, inspection and key selection do not alter committed document")
 await control(ui.motion_panel.apply_button)
 ck(ui.document.data.cuts[0].has("motion") and ui.motion_panel.running,"actual apply starts validated playback")
 motion_marks([ids[1],ids[0]],"committed motion order agrees with draft")
 await snap("motion-applied")
 await control(ui.motion_panel.playback)
 await control(ui.workspace_tool_buttons[0])
 expect_empty("focus mode hides all motion numbers even with committed motion")
 # Gameplay regions use a second static camera; the motion c1 is not relevant.
 await pick(ids[2])
 await control(ui.add_button)
 ck(ui.document.data.cuts.size()==2 and not ui.document.data.cuts[1].has("motion"),"second static cut adopted")
 await control(ui.workspace_mode_buttons[0])
 var r=ui.trigger_workspace
 expect_empty("gameplay without selected region has no context number")
 # Choose c2 in region input using real OptionButton popup (down arrow + Enter in headless can be platform-specific).
 r.cut_select.select(1);r.cut_select.item_selected.emit(1);await tick()
 ck(r.selected_cut_id()=="c2","explicit fixture links static camera c2")
 await control(r.condition_strip.buttons[2])
 await control(r.mode_strip.buttons[0])
 await drag(world(Vector2(-3,11.5)),world(Vector2(-.1,12.5)))
 ck(r.selected_id=="r1","actual first region created")
 region_marks("r1",ids[2],"selected region badge labels only its linked camera")
 await snap("region-one")
 var region_before:=JSON.stringify(r.document)
 for index in [3,4,0]:
  ui.language_selector.select(index);ui.language_selector.item_selected.emit(index);await tick(18)
  region_marks("r1",ids[2],"region context badge survives locale "+str(index))
 ck(JSON.stringify(r.document)==region_before,"language changes preserve exact region data")

 await type_text("zzzz")
 region_marks("r1",ids[2],"region search pins only its linked camera")
 ck(ui.candidate_rows.size()==1,"no hidden motion key pins leak into gameplay filter")
 ui.candidate_search.clear();ui.candidate_search.text_changed.emit("");await tick(10)
 await control(r.mode_strip.buttons[3]);await control(r.mode_strip.buttons[0])
 await drag(world(Vector2(.1,11.5)),world(Vector2(3,12.5)))
 ck(r.selected_id=="r2","actual second region created")
 region_marks("r2",ids[2],"second region sharing camera shows only its own ID")
 await control(r.mode_strip.buttons[3])
 await click(world(Vector2(-1.5,12)))
 region_marks("r1",ids[2],"map reselect restores only first region ID")
 await control(ui.workspace_tool_buttons[5])
 # Tracking selection may default to r1, then actual click selects r2.
 await control(ui.tracking_workspace.tool_strip.buttons[3])
 await click(world(Vector2(1.5,12)))
 ck(ui.tracking_workspace.region_id()=="r2","actual fixed/follow map selection is r2")
 region_marks("r2",ids[2],"fixed/follow workspace tracks its selected region")
 await snap("tracking-two")
 await control(ui.workspace_tool_buttons[4])
 r.select_region(0);await tick()
 expect_empty("cleared region selection hides all candidate numbers")
 await control(ui.workspace_mode_buttons[1]);await control(ui.workspace_tool_buttons[0])
 expect_empty("mode switch returns to no candidate context badges")
 print("MOTION_KEY_BADGES ",checks," checks ",failures," failures")
 quit(1 if failures else 0)
