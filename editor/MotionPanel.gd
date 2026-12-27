extends Node
const M=preload("res://editor/MotionPath.gd")
const C=preload("res://editor/Candidates.gd")
const GazeGuide=preload("res://editor/MotionGazeGuide.gd")
var gaze_guide:=GazeGuide.new()
var gaze_pending:=false
var gaze_refresh_at:=0
var gaze_legend:Label
var gaze_label:="視線（光軸）"
const Thumbnails=preload("res://editor/Thumbnails.gd")
var ui:Control
const VisualModeStrip=preload("res://editor/MotionToolStrip.gd")
const VisualCompositionPicker=preload("res://editor/CompositionPicker.gd")
var mode:VisualModeStrip
var seconds:SpinBox
var playback:Button
var workflow: HFlowContainer
var apply_button:Button
var cancel_draft_button:Button
var delete_motion_button:Button
var status:Label
var drawing:=false
var running:=false
var points:Array[Vector2]=[]
var bad:Array=[]
var draft_cut:=""
var elapsed:=0.0
var playback_rate:=1.0
var speed_row:HBoxContainer
var speed_slider:HSlider
var speed_value:Label
var speed_reset:Button
var last_distance:=0.0
var active:Dictionary={}
var marker:=Vector2.INF
var source_invalid:=false
var key_mode:CheckButton
var pending_keys:Array=[]
var draft_motion:Dictionary={}
var key_composition:VisualCompositionPicker
const Presets=preload("res://editor/CompositionPresets.gd")
var key_note:Label
var timing_row:HBoxContainer
var timing_spins:Array[SpinBox]=[]
var timing_updating:=false
var handle_index:=-1
var handle_incoming:=true
var route_cache:Array[Vector2]=[]
var height_profile:Dictionary={}
var key_profile:Dictionary={}
var key_profile_hash:=""
var follow_ground:CheckButton
var ground_filter:OptionButton
var ground_player_height:SpinBox
var pending_fractions:Array=[]
var key_drag_index:=-1
var key_drag_motion:Dictionary={}
var key_drag_was_running:=false
var key_drag_pending:=false
var key_drag_last_pointer:=Vector2.INF
var key_sticks:Dictionary={}
var key_thumbnail_ids:Dictionary={}
var key_stick_edit:Dictionary={}
var key_stick_motion:Dictionary={}
var key_stick_pose:Dictionary={}
var key_stick_original:Dictionary={}
var key_preview_active:=false
const DwellControl=preload("res://editor/MotionDwellControl.gd")
var dwell_buttons:Dictionary={}
var dwell_popup:PanelContainer
var dwell_input:LineEdit
var dwell_message:Label
var dwell_edit_id:=""
var dwell_edit_cut:=""
var dwell_edit_pending:=false
var dwell_total_label:Label
const Stick=preload("res://editor/CandidateStick.gd")
const Badge=preload("res://editor/ContextBadge.gd")
func setup(owner_ui:Control,parent:Node):
 ui=owner_ui
 mode=VisualModeStrip.new();parent.add_child(mode)
 mode.item_selected.connect(func(_i):stop(true);drawing=false;bad=[];redraw())
 var row:=HFlowContainer.new();parent.add_child(row)
 ui.label("下書き片道",row)
 seconds=SpinBox.new();seconds.min_value=1;seconds.max_value=60;seconds.step=.5;seconds.value=4
 seconds.suffix="秒"
 seconds.tooltip_text="新規・下書き動線の片道移動秒数。確定済みの動線は区間秒数で調整。待機は別。"
 row.add_child(seconds)
 seconds.value_changed.connect(change_draft_duration)
 playback=ui.button("往復再生",toggle,row)
 delete_motion_button=ui.button("動線削除",clear,row)
 status=ui.label("採用カットを選び、ペンでドラッグ",parent)
 status.add_theme_font_size_override("font_size",12);status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 var height_row:=HFlowContainer.new();parent.add_child(height_row)
 follow_ground=CheckButton.new();follow_ground.text="地面高追従";follow_ground.button_pressed=true
 follow_ground.tooltip_text="OFF：実経路上の各画角キーの世界高さを結ぶ（足元の地面高に逐次追従しない）"
 height_row.add_child(follow_ground);follow_ground.toggled.connect(func(on:bool):change_height_mode(on,0,1.65))
 ground_filter=OptionButton.new()
 for t in ["補正なし","微小段差","身長1/4抑制"]:ground_filter.add_item(t)
 ground_filter.tooltip_text="追従ON時の段差補正。身長1/4は開始キーからの累積差をゆるやかに反映し、終点キーへ厳密に戻します"
 height_row.add_child(ground_filter);ground_filter.item_selected.connect(select_ground_filter)
 ground_player_height=SpinBox.new();ground_player_height.min_value=.5;ground_player_height.max_value=3.0;ground_player_height.step=.05;ground_player_height.value=1.65
 ground_player_height.suffix="m";ground_player_height.tooltip_text="代表人物身長。初回は選択仮人物、未選択なら1.65m。段差抑制閾値はその1/4。"
 ground_player_height.custom_minimum_size.x=76
 height_row.add_child(ground_player_height)
 # Commit only on text submission or arrow step; programmatic updates never mutate scene.
 ground_player_height.value_changed.connect(func(value:float):change_height_mode(true,2,value))
 var keyrow:=HFlowContainer.new();parent.add_child(keyrow)
 key_mode=CheckButton.new();key_mode.text="画角選択";keyrow.add_child(key_mode)
 key_mode.toggled.connect(func(on):stop(true);if_key_mode(on))
 key_composition=VisualCompositionPicker.new()
 key_composition.title_prefix="次の画角キー："
 keyrow.add_child(key_composition)
 apply_button=ui.button("キー適用・再生",apply_keys,keyrow)
 cancel_draft_button=ui.button("下書き取消",cancel_draft,keyrow)
 ui.button("最後を外す",remove_last,keyrow)
 key_note=ui.label("画角キー：未設定（同一注視点）",parent)
 key_note.add_theme_font_size_override("font_size",12)
 key_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 dwell_total_label=ui.label("",parent)
 dwell_total_label.add_theme_font_size_override("font_size",12)
 dwell_total_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 dwell_total_label.hide()
 ui.map_canvas.motion=self
 ui.preview_image.gui_input.connect(preview_input)
 var timing_scroll:=ScrollContainer.new();timing_scroll.custom_minimum_size.y=36;timing_scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;parent.add_child(timing_scroll)
 timing_row=HBoxContainer.new();timing_scroll.add_child(timing_row)
 gaze_legend=ui.label("→ 視線（光軸）・進行方向とは別",parent)
 gaze_legend.add_theme_font_size_override("font_size",12)
 gaze_legend.add_theme_color_override("font_color",GazeGuide.COLOR)
 setup_dwell_popup()
 workflow=HFlowContainer.new()
 ui.selection_area.add_child(workflow)
 ui.selection_area.move_child(workflow,ui.key_scroll.get_index())
 for control in [key_mode,apply_button,playback,cancel_draft_button]:control.reparent(workflow)
 refresh_height_controls()
 refresh_workflow()
## Preview-only rate. Authored key times and camera paths stay untouched.
func change_draft_duration(value:float):
 if status==null:return
 if not draft_motion.is_empty():
  draft_motion.duration=value
  if bad.is_empty():update_draft_status()
  refresh_dwell_total()
  return
 status.text="次の下書き片道 %.1f秒（移動）"%value
 if picked().has("motion"):status.text+=" ・ 確定動線は変更なし"
func update_draft_status():
 if draft_motion.is_empty():return
 status.text="下書き %.1fm / 片道%.1f秒（移動）・キー2件以上を適用"%[M.length(M.route_points(draft_motion)),draft_motion.duration]
func bind_preview_speed(parent:Control):
 speed_row=HBoxContainer.new();parent.add_child(speed_row)
 var caption:=Label.new();caption.text="プレビュー速度";caption.add_theme_font_size_override("font_size",13);speed_row.add_child(caption)
 speed_slider=HSlider.new();speed_slider.min_value=.25;speed_slider.max_value=2.0;speed_slider.step=.05;speed_slider.value=1.0
 speed_slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL;speed_slider.custom_minimum_size.x=70
 speed_slider.tooltip_text="再生だけの速度（待機も同率）。キー間秒数・待機設定は変更しません"
 speed_row.add_child(speed_slider)
 speed_value=Label.new();speed_value.text="1.00×";speed_value.custom_minimum_size.x=44;speed_row.add_child(speed_value)
 speed_reset=ui.button("1×",func():speed_slider.value=1.0,speed_row)
 speed_reset.tooltip_text="通常速度へ戻す"
 speed_slider.value_changed.connect(func(value:float):
  playback_rate=clampf(value,.25,2.0)
  speed_value.text="%.2f×"%playback_rate)
 refresh_speed_row()
func refresh_speed_row():
 if speed_row==null or ui==null or ui.game_camera_tabs==null:return
 var visible_now:bool=ui.game_camera_tabs.get_current_tab_control()==ui.motion_tab
 if speed_row.visible!=visible_now:speed_row.visible=visible_now
 var cut:=picked()
 var enabled:bool=visible_now and cut.has("motion") and draft_motion.is_empty()
 if speed_slider.editable!=enabled:speed_slider.editable=enabled
 if speed_reset.disabled==enabled:speed_reset.disabled=not enabled

func refresh_height_controls():
 if follow_ground==null or ground_filter==null:return
 var cut:=picked()
 var m:Dictionary=cut.get("motion",{})
 var enabled:bool=not m.is_empty() and draft_motion.is_empty() and not drawing and key_drag_index<0 and key_stick_edit.is_empty() and not key_mode.button_pressed
 var following:bool=m.get("follow_ground",true)
 var filter:=2 if m.get("ground_deadband",false) else (1 if m.get("smooth_ground_seams",false) else 0)
 if follow_ground.button_pressed!=following:follow_ground.set_pressed_no_signal(following)
 if ground_filter.selected!=filter:ground_filter.select(filter)
 follow_ground.disabled=not enabled
 ground_filter.disabled=not enabled or not following
 ground_player_height.visible=following and filter==2
 ground_player_height.editable=enabled and following and filter==2
 if not is_equal_approx(ground_player_height.value,float(m.get("ground_player_height",1.65))):ground_player_height.set_value_no_signal(float(m.get("ground_player_height",1.65)))
func select_ground_filter(index:int):
 var m:Dictionary=picked().get("motion",{})
 var height:float=m.get("ground_player_height",1.65)
 if index==2 and not m.has("ground_player_height") and not ui.selected_actor.is_empty():
  var person:Dictionary=ui.actors.get_actor(ui.selected_actor)
  if not person.is_empty():height=float(person.height)
 change_height_mode(true,index,height)
func change_height_mode(follow:bool,filter:int,heights:float=1.65)->bool:
 if filter not in [0,1,2] or (not follow and filter!=0):
  status.text="高さ方式不採用: 指定が不正です";refresh_height_controls();return false
 var cut:=picked()
 if not cut.has("motion") or not draft_motion.is_empty() or drawing or key_drag_index>=0 or not key_stick_edit.is_empty() or key_mode.button_pressed:
  refresh_height_controls();return false
 var proposal:Dictionary=cut.motion.duplicate(true)
 proposal.follow_ground=follow
 proposal.smooth_ground_seams=follow and filter==1
 proposal.ground_deadband=follow and filter==2
 if proposal.ground_deadband:proposal.ground_player_height=heights
 else:proposal.erase("ground_player_height")
 var verdict:=M.validate(ui.adapter,cut,ui.document.subject_for(cut),proposal)
 if not verdict.ok:
  status.text="高さ方式不採用: "+verdict.reason
  refresh_height_controls()
  return false
 var was_running:=running
 stop(true)
 cut.motion=proposal;ui.working_cut.motion=proposal;ui.base_cut.motion=proposal;ui.original_cut.motion=proposal
 refresh_height_controls();update_key_note()
 status.text="高さ方式: "+("キー間の世界高さ" if not follow else ("地面高追従・段差%.2fm抑制"%(heights*.25) if filter==2 else ("地面高追従＋微小段差補間" if filter==1 else "地面高追従")))
 if was_running:start_loop()
 redraw()
 return true
func copy_height_mode(from:Dictionary,to:Dictionary):
 for k in ["follow_ground","smooth_ground_seams","ground_deadband","ground_player_height"]:
  if from.has(k):to[k]=from[k]
func has_draft()->bool:
 return not draft_motion.is_empty()

func refresh_workflow():
 if workflow==null:return
 var cut:=picked()
 workflow.visible=ui.game_camera_tabs.get_current_tab_control()==ui.motion_tab
 var draft:=has_draft()
 key_mode.text="画角選択 %d/2+"%pending_keys.size() if draft or key_mode.button_pressed else "画角選択"
 # Chinese UI fonts use proportional digits (0 → 1 changes width). Reserve
 # the count slot, so selecting a key never moves its own control.
 key_mode.custom_minimum_size.x=148.0 if TranslationServer.get_locale()=="zh_CN" else 0.0
 key_mode.disabled=not draft and not cut.has("motion")
 apply_button.disabled=pending_keys.size()<2 or (not draft and not key_mode.button_pressed)
 apply_button.visible=draft or key_mode.button_pressed
 cancel_draft_button.visible=draft
 delete_motion_button.disabled=draft or not cut.has("motion")
 playback.visible=not draft
 playback.disabled=not cut.has("motion")

func cancel_draft():
 stop(true)
 draft_motion={};pending_keys=[];pending_fractions=[];bad=[];points=[];drawing=false;draft_cut=""
 key_mode.set_pressed_no_signal(false);mode.select(0)
 update_key_note()
 status.text="下書きを取消。確定済みの動線は変更なし"
 redraw()

func if_key_mode(on:bool):
 if on:
  if draft_motion.is_empty() and not picked().has("motion"):
   status.text="先に採用カットへ動線を描いてください";key_mode.set_pressed_no_signal(false)
  else:status.text="候補タイルから画角を2件以上選び、キー適用・再生"
 elif has_draft():status.text="下書き保持中。画角選択をONにして続きを選ぶ"
 update_key_note();redraw()
func shown_keys()->Array:
 if key_mode!=null and (key_mode.button_pressed or has_draft()):return pending_keys
 var cut:=picked()
 return cut.get("motion",{}).get("keys",[])
func update_key_note():
 refresh_workflow()
 var keys:=shown_keys()
 if ui.candidate_list!=null:
  ui.candidate_list.allow_reselect=key_mode!=null and key_mode.button_pressed
  for row in ui.candidate_rows.size():
   var candidate:Dictionary=ui.candidate_rows[row].candidate
   var effective:Dictionary=ui.working_cut if row==ui.live_candidate_row and row==ui.selected_candidate and not ui.working_cut.is_empty() else candidate
   var key_number:=0
   if key_mode.button_pressed or has_draft() or key_sticks_visible():
    for i in keys.size():
     if keys[i].id==candidate.id:key_number=i+1;break
   ui.update_candidate_tile_label(row,effective,key_number)
  if ui.candidate_badges!=null:ui.candidate_badges.queue_redraw()
 refresh_key_thumbnails()
 var names:Array=[]
 for i in keys.size():
  var title:="画角キー"
  for row in ui.candidate_rows:
   if row.candidate.id==keys[i].id:title=row.get("shot",title);break
  names.append("%d:%s・%.0f°/%.1fm%s" %[i+1,title,keys[i].fov,M.key_height(keys[i]),(" / 待機%.1f秒"%M.dwell(keys[i])) if i>0 and i<keys.size()-1 and M.dwell(keys[i])>0 else ""])
 key_note.text="画角キー "+(" → ".join(names) if not names.is_empty() else "未設定")
 refresh_dwell_total()
 ui.refresh_key_strip()
func pick_key(index:int)->bool:
 if key_mode==null:return false
 if not key_mode.button_pressed:
  if has_draft():
   if index>=0 and index<ui.candidate_rows.size():
    var candidate:Dictionary=ui.candidate_rows[index].candidate
    if candidate.ok:
     stop(true)
     if ui.show_cut(candidate):key_preview_active=true
    status.text="候補を確認中。画角選択をONにすると下書きの続きを選べます"
   return true
  if key_sticks_visible() and index>=0 and index<ui.candidate_rows.size():
   var m:=visible_key_motion();var id:String=ui.candidate_rows[index].candidate.id
   for i in m.get("keys",[]).size():
    if m.keys[i].id==id:
     stop(true);preview_key(m,i);return true
  return false
 var cut:=picked()
 if (draft_motion.is_empty() and not cut.has("motion")) or index<0 or index>=ui.candidate_rows.size():return true
 var k:Dictionary=ui.candidate_rows[index].candidate
 if not k.ok or k.target_id!=cut.target_id:status.text="無効または別注視点の画角です";return true
 for i in pending_keys.size():
  if pending_keys[i].id==k.id:pending_keys.remove_at(i);pending_fractions=M.uniform_fractions(pending_keys.size());update_key_note();redraw();return true
 if pending_keys.size()>=12:status.text="画角キーは最大12件";return true
 var source_ground:Dictionary=ui.adapter.ground_at(M.flat(C.vector3(k.camera)))
 if not source_ground.ok:status.text="画角キーの元地面が未確認です";return true
 var key:=M.snapshot(k,float(k.camera[1])-float(source_ground.point.y))
 key.composition_id=Presets.by_index(key_composition.selected).id
 key.manual_yaw=0.0;key.manual_pitch=0.0
 pending_keys.append(key);pending_fractions=M.uniform_fractions(pending_keys.size());update_key_note();redraw()
 status.text="あと1件選択" if pending_keys.size()<2 else "キー%d件：キー適用・再生"%pending_keys.size()
 return true
func remove_last():
 if not pending_keys.is_empty():pending_keys.pop_back()
 pending_fractions=M.uniform_fractions(pending_keys.size());update_key_note();redraw()
func apply_keys():
 var cut:=picked()
 if (draft_motion.is_empty() and not cut.has("motion")) or pending_keys.size()<2:status.text="有効な画角キーを2件以上指定してください";return
 var m:Dictionary=(draft_motion if not draft_motion.is_empty() else cut.motion).duplicate(true)
 m.keys=pending_keys.duplicate(true)
 M.clear_endpoint_dwells(m)
 m.key_fractions=pending_fractions.duplicate() if pending_fractions.size()==pending_keys.size() else M.uniform_fractions(pending_keys.size())
 if cut.has("motion"):copy_height_mode(cut.motion,m)
 M.set_default_timing(m)
 var r:=M.validate(ui.adapter,cut,ui.document.subject_for(cut),m)
 if not r.ok:
  bad=r.bad
  status.text="画角キー不採用: "+r.reason
  redraw();return
 cut.motion=m;ui.working_cut.motion=m;ui.base_cut.motion=m;ui.original_cut.motion=m
 draft_motion={};bad=[]
 refresh_timing()
 var v:=M.route_points(m);var max_gap:=0.0
 for i in m.keys.size():
  var p:=M.at(v,M.length(v)*float(M.fractions(m)[i]))
  max_gap=maxf(max_gap,p.distance_to(M.flat(C.vector3(m.keys[i].camera))))
 key_mode.set_pressed_no_signal(false);pending_keys=[];pending_fractions=[]
 update_key_note()
 status.text="キー%d件・距離等間隔 / 元の眼位置との差 最大%.1fm（同一画角は非保証）"%[m.keys.size(),max_gap]
 start_loop()
func refresh_timing():
 if timing_row==null:return
 timing_updating=true
 for child in timing_row.get_children():timing_row.remove_child(child);child.queue_free()
 timing_spins.clear()
 var cut:=picked()
 if cut.has("motion") and cut.motion.has("segment_seconds"):
  for i in cut.motion.segment_seconds.size():
   var spin:=ui.spin(timing_row,"%d→%d 秒"%[i+1,i+2],.1,60,.1,cut.motion.segment_seconds[i]) as SpinBox
   timing_spins.append(spin)
   spin.value_changed.connect(func(v):change_segment_time(i,v))
 timing_updating=false
 refresh_dwell_total()
func change_segment_time(index:int,value:float):
 if timing_updating:return
 var cut:=picked()
 if not cut.has("motion") or not M.finite(value):return
 var motion:Dictionary=cut.motion.duplicate(true)
 if index<0 or index>=motion.segment_seconds.size():return
 motion.segment_seconds[index]=value
 var total:=0.0
 for v in motion.segment_seconds:total+=float(v)
 motion.duration=total
 var err:=M.structure(motion)
 if not err.is_empty():
  status.text=err;refresh_timing();return
 var was_running=running
 stop(true)
 cut.motion=motion;ui.working_cut.motion=motion;ui.base_cut.motion=motion;ui.original_cut.motion=motion
 status.text="片道 %.1f秒 / 往復 %.1f秒（区間速度調整・待機含む）"%[M.one_way_seconds(motion),M.cycle_seconds(motion)]
 refresh_dwell_total()
 if was_running:start_loop()
func picked()->Dictionary:
 if ui.selected_cut<0 or ui.selected_cut>=ui.document.data.cuts.size():return {}
 return ui.document.data.cuts[ui.selected_cut]
func start(p:Vector2):
 if has_draft():status.text="下書きを適用するか、下書き取消で描き直す";return
 stop(true)
 var cut:=picked()
 if cut.is_empty():
  status.text="先にカットを採用してください"
  return
 ui.stop_playback()
 draft_cut=cut.id;points=[p];bad=[];drawing=true;source_invalid=false
 draft_motion={};pending_keys=[];pending_fractions=[];update_key_note()
 redraw()
func append(p:Vector2):
 if not drawing:return
 if points.size()>=M.MAX_POINTS:source_invalid=true;return
 if points[-1].distance_to(p)>.035:points.append(p)
 redraw()
func finish(p:Vector2):
 if not drawing:return
 append(p);drawing=false
 var cut:=picked()
 if cut.is_empty() or cut.id!=draft_cut:return
 if source_invalid:
  status.text="画角から地面への変換不能区間あり：採用しません"
  for i in range(points.size()-1):bad.append(i)
  redraw();return
 if points.size()<2 or M.length(points)<.1:
  status.text="ペンで押したままドラッグ：0.1m以上の線を描く"
  points=[];redraw();return
 var support:Dictionary=ui.adapter.ground_at(M.flat(C.vector3(cut.camera)))
 if not support.ok:status.text=support.reason;return
 var m:=M.make(points,float(cut.camera[1])-float(support.point.y),seconds.value)
 draft_motion=m
 var r:=M.validate(ui.adapter,cut,ui.document.subject_for(cut),m,false)
 bad=r.bad
 if not r.ok:
  status.text="不採用: "+r.reason
  if bad.is_empty():
   for i in range(maxi(0,M.route_points(m).size()-1)):bad.append(i)
  redraw();return
 draft_motion=m
 pending_keys=[];pending_fractions=[]
 key_mode.set_pressed_no_signal(true);mode.select(0)
 update_draft_status()
 update_key_note();redraw()
func visible_key_motion()->Dictionary:
 if not key_stick_motion.is_empty():return key_stick_motion
 if key_drag_index>=0:return key_drag_motion
 if key_mode!=null and (key_mode.button_pressed or has_draft()) and pending_keys.size()>=2:
  var cut:=picked()
  if not draft_motion.is_empty() or cut.has("motion"):
   var m:Dictionary=(draft_motion if not draft_motion.is_empty() else cut.motion).duplicate(true)
   m.keys=pending_keys.duplicate(true);M.clear_endpoint_dwells(m);m.key_fractions=pending_fractions.duplicate()
   if cut.has("motion"):copy_height_mode(cut.motion,m)
   M.set_default_timing(m)
   return m
 if not draft_motion.is_empty():return {}
 var cut:=picked()
 return cut.get("motion",{})
func key_position(m:Dictionary,i:int)->Vector2:
 var v:=M.route_points(m)
 return M.at(v,M.length(v)*float(M.fractions(m)[i]))
func find_key(pixel:Vector2)->int:
 var m:=visible_key_motion()
 if m.is_empty():return -1
 var result:=-1;var closest:=10.0
 var path:=M.route_points(m);var l:=M.length(path);var keys:=M.fractions(m)
 for i in range(m.keys.size()):
  var d:=pixel.distance_to(ui.map_canvas.screen_at(M.at(path,l*float(keys[i]))))
  if d<=closest:closest=d;result=i
 return result
func start_key_drag(index:int,pointer:Vector2):
 key_drag_was_running=running
 key_drag_pending=(key_mode.button_pressed or has_draft()) and pending_keys.size()>=2
 var m:=visible_key_motion()
 stop(true)
 key_drag_motion=m.duplicate(true);key_drag_index=index;key_drag_last_pointer=pointer
func update_key_drag(p:Vector2,finish_drag:bool):
 if key_drag_index<0:return
 var path:=M.route_points(key_drag_motion)
 var prior:float=M.fractions(key_drag_motion)[key_drag_index]
 var travel:=p.distance_to(key_drag_last_pointer) if key_drag_last_pointer.is_finite() else 0.0
 var fraction:=M.nearest_fraction_near(path,p,prior,travel*2.0)
 key_drag_last_pointer=p
 M.move_key(key_drag_motion,key_drag_index,fraction)
 status.text="中間キー %d：経路 %.1f%%"%[key_drag_index+1,float(M.fractions(key_drag_motion)[key_drag_index])*100]
 if finish_drag:
  var cut:=picked()
  var verdict:=M.validate(ui.adapter,cut,ui.document.subject_for(cut),key_drag_motion)
  if verdict.ok:
   if key_drag_pending:
    pending_fractions=M.fractions(key_drag_motion).duplicate()
    status.text="中間キー位置を調整：キー適用で確定"
   else:
    cut.motion=key_drag_motion;ui.working_cut.motion=key_drag_motion;ui.base_cut.motion=key_drag_motion;ui.original_cut.motion=key_drag_motion
    pending_fractions=M.fractions(key_drag_motion).duplicate()
    status.text="中間キー位置を更新（区間秒数維持）"
  else:
   status.text="中間キー移動不採用: "+verdict.reason
  key_drag_index=-1;key_drag_motion={}
  if key_drag_was_running and not key_drag_pending:start_loop()
  update_key_note()
 redraw()
## Selected motion key tiles get their own direct manipulation controls.
## The original candidate source is unchanged; actual path key poses provide
## the rendered image. Only a fully validated release changes saved motion.
func key_sticks_visible()->bool:
 return ui!=null and ui.game_camera_tabs!=null and ui.game_camera_tabs.get_current_tab_control()==ui.motion_tab and ui.selected_cut>=0 and (not has_draft() or key_mode.button_pressed) and not ui.playing and not (ui.game_camera_workspace!=null and ui.game_camera_workspace.active) and not (ui.trigger_workspace!=null and ui.trigger_workspace.active)
func key_stick_row(id:String)->int:
 if not key_sticks_visible():return -1
 var m:=visible_key_motion()
 if m.is_empty() or m.get("keys",[]).size()<2:return -1
 var found:=false
 for key in m.keys:
  if key.id==id:found=true;break
 if not found:return -1
 for i in ui.candidate_rows.size():
  if ui.candidate_rows[i].candidate.id==id:return i
 return -1
func key_frame(m:Dictionary,index:int)->Dictionary:
 var cut:=picked()
 if cut.is_empty() or index<0 or index>=m.get("keys",[]).size():return {}
 var path:=M.route_points(m)
 var fraction:float=M.fractions(m)[index]
 var stamp:=JSON.stringify(m,"",true,true).sha256_text()
 if key_profile_hash!=stamp:
  key_profile=M.prepare_height_profile(ui.adapter,m,path);key_profile_hash=stamp
 if not key_profile.ok:return {}
 var pose:=M.pose(ui.adapter,cut,ui.document.subject_for(cut),M.at(path,M.length(path)*fraction),m.ground_height,m,fraction,key_profile)
 if not pose.ok:return {}
 var frame:Dictionary=cut.duplicate(false)
 frame.camera=pose.camera;frame.look_at=pose.look_at;frame.fov=pose.fov
 return {"frame":frame,"pose":pose}
func preview_key(m:Dictionary,index:int)->bool:
 var result:=key_frame(m,index)
 if result.is_empty():return false
 Thumbnails.apply(ui.preview_camera,result.frame)
 key_preview_active=true
 ui.preview_overlay.motion_anchor=Vector2(result.pose.uv[0],result.pose.uv[1])
 ui.preview_overlay.queue_redraw()
 ui.preview_image.visible=not ui.thumbs.unavailable
 if not ui.thumbs.unavailable:ui.preview.render_target_update_mode=SubViewport.UPDATE_ALWAYS
 ui.preview_hint.text="画角キー %d · FOV %.1f° · 高さ%.2fm"%[index+1,result.pose.fov,result.pose.ground_height]
 return true
func refresh_key_thumbnails():
 if ui==null or ui.candidate_list==null or ui.candidate_badges==null or ui.thumbs==null:return
 var m:=visible_key_motion() if key_sticks_visible() else {}
 var fresh:Dictionary={}
 var rendered:Dictionary={}
 if not m.is_empty() and m.get("keys",[]).size()>=2:
  for i in m.keys.size():
   var id:String=m.keys[i].id
   var row:=key_stick_row(id)
   if row<0:continue
   fresh[id]=true
   if not key_sticks.has(id):
    var stick:=Stick.new();stick.motion_key_id=id
    ui.candidate_badges.add_child(stick);stick.configure(ui,ui.candidate_badges)
    stick.tooltip_text="画角キー：左右で経路上の中間位置、上下で高さ ／ クリックで復元"
    key_sticks[id]=stick
   # The source candidate image stays stable while choosing draft keys.
   # Actual path-pose rendering belongs to preview and committed key editing.
   if has_draft():continue
   rendered[id]=true
   var result:=key_frame(m,i)
   if result.is_empty():
    ui.candidate_rows[row].key=""
    ui.candidate_list.set_item_icon(row,ui.candidate_blank)
    ui.update_candidate_tile_label(row,m.keys[i],i+1,false,"経路上の画角キー未成立")
    continue
   ui.update_candidate_tile_label(row,m.keys[i],i+1,true,"",result.frame)
   var cache_key:String=ui.thumbs.request(result.frame,true)
   ui.candidate_rows[row].key=cache_key
   ui.candidate_list.set_item_icon(row,ui.thumbs.cache.get(cache_key,ui.candidate_blank))
 for id in key_sticks.keys():
  if not fresh.has(id):
   key_sticks[id].hide();key_sticks[id].queue_free();key_sticks.erase(id)
 for id in key_thumbnail_ids.keys():
  if rendered.has(id):continue
  for row in ui.candidate_rows.size():
   var entry:Dictionary=ui.candidate_rows[row]
   if entry.candidate.id!=id:continue
   entry.key=ui.thumbs.request(entry.candidate)
   var number:=0
   if key_mode.button_pressed:
    for i in pending_keys.size():
     if pending_keys[i].id==id:number=i+1;break
   ui.update_candidate_tile_label(row,entry.candidate,number)
   ui.candidate_list.set_item_icon(row,ui.thumbs.cache.get(entry.key,ui.candidate_blank))
 key_thumbnail_ids=rendered
 refresh_dwell_buttons()
func begin_key_stick(id:String)->Dictionary:
 if key_stick_row(id)<0 or not key_stick_edit.is_empty():return {}
 var m:=visible_key_motion()
 var index:=-1
 for i in m.keys.size():
  if m.keys[i].id==id:index=i;break
 if index<0:return {}
 var was_running:=running
 stop(true)
 key_stick_original=m.duplicate(true)
 key_stick_motion=m.duplicate(true)
 key_stick_edit={"id":id,"index":index,"pending":key_mode.button_pressed or has_draft(),"was_running":was_running,"cut_id":picked().id}
 key_stick_pose={}
 preview_key(key_stick_motion,index)
 return {"id":id,"index":index,"motion":m.duplicate(true)}
func move_key_stick(origin:Dictionary,offset:Vector2)->bool:
 if key_stick_edit.is_empty() or origin.id!=key_stick_edit.id or not offset.is_finite():return false
 var m:Dictionary=origin.motion.duplicate(true);var index:int=origin.index
 var before:float=M.fractions(m)[index]
 var length:=M.length(M.route_points(m))
 if index>0 and index<m.keys.size()-1:M.move_key(m,index,before+offset.x/length)
 m.keys[index].height_offset=float(m.keys[index].get("height_offset",0))+offset.y
 return propose_key_stick(m,index)
func reset_key_stick(origin:Dictionary)->bool:
 if key_stick_edit.is_empty() or origin.id!=key_stick_edit.id:return false
 var m:Dictionary=origin.motion.duplicate(true);var i:int=origin.index
 M.move_key(m,i,float(M.uniform_fractions(m.keys.size())[i]))
 m.keys[i].erase("height_offset")
 return propose_key_stick(m,i)
func propose_key_stick(m:Dictionary,index:int)->bool:
 var err:=M.structure(m)
 if not err.is_empty():status.text=err;return false
 var result:=key_frame(m,index)
 if result.is_empty():status.text="画角キー位置を検査できません";return false
 key_stick_motion=m;key_stick_pose=result
 preview_key(m,index)
 var row:=key_stick_row(str(m.keys[index].id))
 if row>=0 and not has_draft():
  ui.update_candidate_tile_label(row,m.keys[index],index+1,true,"",result.frame)
 if row>=0 and not has_draft() and not ui.thumbs.unavailable:
  ui.candidate_rows[row].key=""
  ui.candidate_list.set_item_icon(row,ui.preview.get_texture())
 status.text="キー%d：経路 %.1f%% ／ 地上高 %.2fm（全経路は離した時に検査）"%[index+1,float(M.fractions(m)[index])*100,M.key_height(m.keys[index])]
 redraw()
 return true
func finish_key_stick():
 if key_stick_edit.is_empty():return
 var edit:=key_stick_edit.duplicate(true)
 var m:=key_stick_motion.duplicate(true)
 var cut:=picked()
 var valid:bool=not cut.is_empty() and cut.id==edit.cut_id and key_sticks_visible()
 var verdict:Dictionary=M.validate(ui.adapter,cut,ui.document.subject_for(cut),m) if valid else {"ok":false,"reason":"選択が変わりました"}
 if verdict.ok:
  if edit.pending:
   pending_keys=m.keys.duplicate(true);pending_fractions=M.fractions(m).duplicate()
  else:
   cut.motion=m;ui.working_cut.motion=m;ui.base_cut.motion=m;ui.original_cut.motion=m
  status.text="キー%dを調整（経路・区間秒数を維持）"%[edit.index+1]
 else:
  status.text="画角キー調整不採用: "+verdict.reason
  m=key_stick_original.duplicate(true)
 cancel_key_stick()
 if valid:
  preview_key(m,edit.index)
  update_key_note()
  if edit.was_running and not edit.pending:start_loop()
 redraw()
func cancel_key_stick():
 key_stick_edit={};key_stick_motion={};key_stick_pose={};key_stick_original={}
func find_handle(pixel:Vector2)->Dictionary:
 if draft_motion.is_empty() or not draft_motion.has("corners"):return {}
 var v:=M.points(draft_motion)
 var closest:=12.0
 var result:Dictionary={}
 for k in draft_motion.corners:
  for incoming in [true,false]:
   var distance:=pixel.distance_to(ui.map_canvas.screen_at(M.handle(v,k,incoming)))
   if distance<=closest:
    closest=distance;result={"index":int(k.index),"incoming":incoming}
 return result
func update_handle(p:Vector2,finish_drag:bool):
 if handle_index<0 or draft_motion.is_empty():return
 if M.move_handle(draft_motion,handle_index,handle_incoming,p):
  bad=[]
  if finish_drag:
   var cut:=picked()
   if not cut.is_empty():
    var r:=M.validate(ui.adapter,cut,ui.document.subject_for(cut),draft_motion,false)
    bad=r.bad
    status.text="曲線ハンドル調整済み：キーを適用" if r.ok else "曲線不採用: "+r.reason
    if r.ok:key_mode.set_pressed_no_signal(true)
  else:status.text="曲線ハンドル調整中（未検査）"
 if finish_drag:handle_index=-1;refresh_key_thumbnails()
 redraw()
func map_input(event:InputEvent)->bool:
 if ui.game_camera_workspace!=null and ui.game_camera_workspace.active:return false
 if mode==null:return false
 var editing_visible:=mode.is_visible_in_tree()
 if mode.selected!=1 and not editing_visible and key_drag_index<0 and handle_index<0:return false
 if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
  if event.pressed:
   var key:=find_key(event.position) if editing_visible and mode.selected==0 and (not has_draft() or key_mode.button_pressed) else -1
   if key>=0:
    var km:=visible_key_motion()
    if key==0 or key==km.keys.size()-1:
     status.text="始点・終点キーは固定です";return true
    start_key_drag(key,ui.map_canvas.world_at(event.position));return true
   var hit:=find_handle(event.position) if editing_visible and mode.selected==0 else {}
   if not hit.is_empty():
    handle_index=hit.index;handle_incoming=hit.incoming
    return true
   if mode.selected!=1:return false
   start(ui.map_canvas.world_at(event.position))
  elif key_drag_index>=0:update_key_drag(ui.map_canvas.world_at(event.position),true)
  elif handle_index>=0:update_handle(ui.map_canvas.world_at(event.position),true)
  elif mode.selected==1 or drawing:finish(ui.map_canvas.world_at(event.position))
  else:return false
  return true
 if event is InputEventMouseMotion and key_drag_index>=0:
  update_key_drag(ui.map_canvas.world_at(event.position),false);return true
 if event is InputEventMouseMotion and handle_index>=0:
  update_handle(ui.map_canvas.world_at(event.position),false);return true
 if event is InputEventMouseMotion and drawing:
  append(ui.map_canvas.world_at(event.position));return true
 return false
func preview_input(event:InputEvent):
 if ui.game_camera_workspace!=null and ui.game_camera_workspace.active:return
 if mode==null or mode.selected!=2:return
 if not (event is InputEventMouseMotion and drawing or event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT):return
 var cut:=picked()
 if cut.is_empty():status.text="先にカットを採用してください";return
 if event is InputEventMouseButton and event.pressed:stop(true)
 var y:float=ui.document.subject_for(cut).y-1
 var r:=M.project_on_plane(ui.preview_camera,event.position/ui.preview_image.size*Vector2(ui.preview.size),y)
 if not r.ok:
  source_invalid=true; status.text=r.reason
  if event is InputEventMouseButton and not event.pressed:
   drawing=false
   for i in range(points.size()-1):bad.append(i)
   redraw()
  return
 if event is InputEventMouseButton:
  if event.pressed:start(r.point)
  else:finish(r.point)
 else:append(r.point)
func redraw(refresh_gaze:bool=true):
 if refresh_gaze:
  # Never leave old arrows over changed geometry. Rebuild after edit settles;
  # playback/redraw, pan and zoom never query physics for this overlay.
  gaze_guide.clear();gaze_pending=true;gaze_refresh_at=Time.get_ticks_msec()+80
  if gaze_legend!=null:gaze_legend.text="→ 視線（光軸）：更新待ち"
 ui.map_canvas.queue_redraw()
func _process(_delta:float):
 if ui==null:return
 refresh_height_controls()
 refresh_speed_row()
 refresh_workflow()
 if dwell_popup!=null and dwell_popup.visible:
  if not dwell_context_valid():close_dwell()
 if gaze_pending:
  if drawing or handle_index>=0 or key_drag_index>=0 or not key_stick_edit.is_empty():return
  if Time.get_ticks_msec()<gaze_refresh_at:return
  gaze_pending=false
  var cut:=picked()
  var m:=visible_key_motion()
  if m.is_empty() and not draft_motion.is_empty():m=draft_motion
  if cut.is_empty() or m.is_empty():
   gaze_label="視線（光軸）・進行方向とは別"
   if gaze_legend!=null:gaze_legend.text="→ "+gaze_label
   return
  gaze_label="視線（光軸・下書き基準構図）" if not m.has("keys") else ("視線（光軸・下書きキー）" if not draft_motion.is_empty() or (key_mode.button_pressed and pending_keys.size()>=2) else "視線（光軸）")
  gaze_guide.begin(cut,ui.document.subject_for(cut),m)
  if gaze_guide.job.is_empty() and gaze_legend!=null:gaze_legend.text="→ 視線（光軸）：有効な動線なし"
 if not gaze_guide.job.is_empty():
  var done:=gaze_guide.sample(ui.adapter)
  if done:
   if gaze_legend!=null:gaze_legend.text="→ "+gaze_label+(" · 無効%d点を非表示"%gaze_guide.omitted if gaze_guide.omitted>0 else "")
   redraw(false)
func shown_path()->Array[Vector2]:
 if drawing:return points
 if not draft_motion.is_empty():return M.route_points(draft_motion)
 if not bad.is_empty():return points
 if running and not route_cache.is_empty():return route_cache
 var cut:=picked()
 if cut.has("motion"):return M.route_points(cut.motion)
 return []
func draw_map(canvas:Control):
 var v=shown_path()
 var raw_motion:Dictionary=draft_motion if not draft_motion.is_empty() else picked().get("motion",{})
 if raw_motion.has("corners") and not raw_motion.corners.is_empty():
  var raw_path:=M.points(raw_motion)
  for i in range(1,raw_path.size()):canvas.draw_line(canvas.screen_at(raw_path[i-1]),canvas.screen_at(raw_path[i]),Color(.4,.45,.5,.55),1,true)
 for i in range(1,v.size()):
  var color:=Color("ff6c6c") if bad.has(i-1) else Color("6ee7ff")
  canvas.draw_line(canvas.screen_at(v[i-1]),canvas.screen_at(v[i]),Color("18252d"),5,true)
  canvas.draw_line(canvas.screen_at(v[i-1]),canvas.screen_at(v[i]),color,3,true)
 var excludes:Array[Vector2]=[]
 for target in canvas.targets:
  excludes.append(canvas.screen_at(Vector2(target.point[0],target.point[2])))
 for actor in canvas.actors:
  excludes.append(canvas.screen_at(Vector2(actor.point[0],actor.point[2])))
 var key_motion:=visible_key_motion()
 var key_positions:Array[Vector2]=[]
 var context_keys:=shown_keys() if ui.game_camera_tabs.get_current_tab_control()==ui.motion_tab else []
 if not v.is_empty() and context_keys.size()==1:
  key_positions.append(canvas.screen_at(v.front()))
 elif not key_motion.is_empty() and not v.is_empty() and context_keys.size()>=2:
  var total:=M.length(v)
  for f in M.fractions(key_motion):
   var kp:Vector2=canvas.screen_at(M.at(v,total*float(f)))
   key_positions.append(kp)
 if not key_positions.is_empty():
  # Intermediate key discs are foreground masks, not arrow exclusion zones.
  # Keep the endpoint protection; draw numbered keys after the optical guides.
  excludes.append(key_positions.front())
  if key_positions.size()>1:excludes.append(key_positions.back())
 if not draft_motion.is_empty() and draft_motion.has("corners"):
  var raw:=M.points(draft_motion)
  for k in draft_motion.corners:
   for incoming in [true,false]:excludes.append(canvas.screen_at(M.handle(raw,k,incoming)))
 if not v.is_empty():
  var arrows:=gaze_guide.screen_arrows(canvas,excludes)
  for a in arrows:
   var line:Vector2=a.end-a.start
   var back:=line.normalized()*6
   var left:Vector2=a.end-back.rotated(.5)
   var right:Vector2=a.end-back.rotated(-.5)
   for pair in [[a.start,a.end],[a.end,left],[a.end,right]]:
    canvas.draw_line(pair[0],pair[1],Color("18252d"),3,true)
    canvas.draw_line(pair[0],pair[1],GazeGuide.COLOR,1.6,true)
  if not arrows.is_empty():
   var text:=gaze_label
   var font:=canvas.get_theme_default_font()
   var label_width:=font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x
   var origin:=Vector2(8,canvas.size.y-10)
   canvas.draw_rect(Rect2(origin+Vector2(-3,-16),Vector2(label_width+31,20)),Color(.08,.12,.15,.83))
   canvas.draw_line(origin+Vector2(1,-5),origin+Vector2(18,-5),GazeGuide.COLOR,1.7,true)
   canvas.draw_line(origin+Vector2(18,-5),origin+Vector2(13,-9),GazeGuide.COLOR,1.7,true)
   canvas.draw_line(origin+Vector2(18,-5),origin+Vector2(13,-1),GazeGuide.COLOR,1.7,true)
   canvas.draw_string(font,origin+Vector2(23,0),tr(text),HORIZONTAL_ALIGNMENT_LEFT,-1,12,GazeGuide.COLOR)
 if not v.is_empty():
  canvas.draw_circle(canvas.screen_at(v[0]),5,Color.WHITE)
  canvas.draw_circle(canvas.screen_at(v[-1]),5,Color("6ee7ff"))
 if not draft_motion.is_empty() and draft_motion.has("corners"):
  var raw:=M.points(draft_motion)
  for k in draft_motion.corners:
   var corner:Vector2=canvas.screen_at(raw[int(k.index)])
   for incoming in [true,false]:
    var at:Vector2=canvas.screen_at(M.handle(raw,k,incoming))
    canvas.draw_line(corner,at,Color("d6b574"),1,true)
    canvas.draw_circle(at,5,Color("18252d"))
    canvas.draw_circle(at,6,Color("ffdb75"),false,1.5,true)
   canvas.draw_circle(corner,3,Color("ffdb75"),false,1,true)
 for i in key_positions.size():
  var kpos:Vector2=key_positions[i]
  Badge.paint_motion(canvas,canvas.get_theme_default_font(),kpos,i+1)
 if marker.is_finite():canvas.draw_circle(canvas.screen_at(marker),7,Color("ffdb75"))
func start_loop():
 var cut:=picked()
 if not draft_motion.is_empty():status.text="下書きはキー2件以上を適用するまで再生できません";return
 if not cut.has("motion"):return
 ui.stop_playback()
 var r:=M.validate(ui.adapter,cut,ui.document.subject_for(cut),cut.motion)
 if not r.ok:status.text=r.reason;return
 active=cut.duplicate(true);route_cache=M.route_points(active.motion);height_profile=r.height_profile;elapsed=0;last_distance=0;running=true;key_preview_active=false;playback.text="停止";marker=Vector2.INF
 redraw()
func stop(restore:bool):
 if (running or key_preview_active) and restore and not picked().is_empty():ui.show_cut(picked())
 key_preview_active=false
 running=false;marker=Vector2.INF;route_cache=[];height_profile={}
 if ui!=null and ui.preview_overlay!=null:
  ui.preview_overlay.motion_anchor=Vector2.INF
  ui.preview_overlay.queue_redraw()
 if playback!=null:playback.text="往復再生"
 if ui!=null:redraw()
func toggle():
 if running:stop(true)
 else:start_loop()
func clear():
 if has_draft():cancel_draft();return
 stop(true);drawing=false;handle_index=-1;key_drag_index=-1;key_drag_motion={};bad=[];points=[];draft_motion={};pending_keys=[];pending_fractions=[];update_key_note()
 var cut:=picked()
 cut.erase("motion")
 ui.working_cut.erase("motion");ui.base_cut.erase("motion");ui.original_cut.erase("motion")
 refresh_timing();redraw()
func selection_changed():
 if has_draft() and picked().get("id","")==draft_cut:update_key_note();return
 cancel_key_stick()
 if key_mode!=null:key_mode.set_pressed_no_signal(false);pending_keys=[];pending_fractions=[];update_key_note()
 stop(false);drawing=false;handle_index=-1;key_drag_index=-1;key_drag_motion={};bad=[];points=[];draft_motion={}
 var cut:=picked()
 if cut.has("motion"):seconds.set_value_no_signal(cut.motion.duration)
 refresh_timing();redraw()
func _physics_process(delta:float):
 if not running:return
 var cut:=picked()
 if cut.is_empty() or cut.id!=active.id or cut!=active or ui.playing:stop(false);return
 var m:Dictionary=active.motion
 var v:=route_cache
 var l:=M.length(v)
 elapsed=fmod(elapsed+delta*playback_rate,M.cycle_seconds(m))
 var dist:=l*M.fraction_at_time(m,elapsed)
 var n:=maxi(1,ceili(maxf(absf(dist-last_distance),M.vertical_step_bound(height_profile,last_distance/l,dist/l))/M.STEP))
 var pose:Dictionary
 for i in range(1,n+1):
  marker=M.at(v,lerpf(last_distance,dist,float(i)/n))
  pose=M.pose(ui.adapter,active,ui.document.subject_for(active),marker,m.ground_height,m,lerpf(last_distance,dist,float(i)/n)/l,height_profile)
  if not pose.ok:
   status.text="再生停止: "+pose.reason
   stop(false);return
 last_distance=dist
 var frame:=active.duplicate(false)
 frame.camera=pose.camera;frame.look_at=pose.look_at;frame.fov=pose.fov
 Thumbnails.apply(ui.preview_camera,frame)
 ui.preview_overlay.motion_anchor=Vector2(pose.uv[0],pose.uv[1])
 var state:=M.time_state(m,elapsed)
 ui.preview_hint.text="動線往復 · %.1f / %.1f秒 · FOV %.1f° · 地上高%.1fm%s" % [elapsed,M.cycle_seconds(m),pose.fov,pose.ground_height,(" · キー%d待機"%(state.index+1)) if state.kind=="dwell" else ""]
 ui.preview_overlay.queue_redraw()
 redraw(false)

func dwell_row(id:String)->int:
 if not key_sticks_visible():return -1
 var keys:=shown_keys()
 var found:=false
 for i in range(1,keys.size()-1):
  if keys[i].id==id:found=true;break
 if not found:return -1
 for i in ui.candidate_rows.size():
  if ui.candidate_rows[i].candidate.id==id:return i
 return -1
func key_dwell(id:String)->float:
 var keys:=shown_keys()
 for i in range(1,keys.size()-1):
  if keys[i].id==id:return M.dwell(keys[i])
 return 0.0
func refresh_dwell_buttons():
 if ui==null or ui.candidate_badges==null:return
 var fresh:Dictionary={}
 if key_sticks_visible():
  var keys:=shown_keys()
  for i in range(1,keys.size()-1):
   var id:String=keys[i].id
   if dwell_row(id)<0:continue
   fresh[id]=true
   if not dwell_buttons.has(id):
    var button:=DwellControl.new();ui.candidate_badges.add_child(button);button.configure(self,ui.candidate_badges,id)
    dwell_buttons[id]=button
 for id in dwell_buttons.keys():
  if not fresh.has(id):
   dwell_buttons[id].hide();dwell_buttons[id].queue_free();dwell_buttons.erase(id)
 ui.candidate_badges.queue_redraw()
func setup_dwell_popup():
 dwell_popup=PanelContainer.new();dwell_popup.name="MotionDwellInput";ui.add_child(dwell_popup)
 dwell_popup.z_index=100;dwell_popup.mouse_filter=Control.MOUSE_FILTER_STOP
 var theme_box:=StyleBoxFlat.new();theme_box.bg_color=Color("202b35");theme_box.border_color=Color("9eabb7");theme_box.set_border_width_all(1);theme_box.content_margin_left=10;theme_box.content_margin_right=10;theme_box.content_margin_top=9;theme_box.content_margin_bottom=9
 dwell_popup.add_theme_stylebox_override("panel",theme_box)
 var box:=VBoxContainer.new();dwell_popup.add_child(box)
 ui.label("中間キーの待機（秒）",box)
 dwell_input=LineEdit.new();dwell_input.placeholder_text="0〜30（0.1秒刻み）";box.add_child(dwell_input)
 dwell_input.text_submitted.connect(func(_text):submit_dwell())
 dwell_input.gui_input.connect(func(event):if event.is_action_pressed("ui_cancel"):close_dwell();dwell_input.accept_event())
 dwell_message=ui.label("片道・復路で各1回",box)
 dwell_message.add_theme_font_size_override("font_size",12)
 var row:=HBoxContainer.new();box.add_child(row)
 ui.button("適用",submit_dwell,row);ui.button("取消",close_dwell,row)
 dwell_popup.hide()
func dwell_context_valid()->bool:
 var cut:=picked()
 return not cut.is_empty() and cut.id==dwell_edit_cut and dwell_edit_pending==key_mode.button_pressed and dwell_row(dwell_edit_id)>=0
func open_dwell(id:String,anchor:Control):
 if dwell_row(id)<0:return
 dwell_edit_id=id;dwell_edit_cut=picked().id;dwell_edit_pending=key_mode.button_pressed
 dwell_message.text="片道・復路で各1回（0はなし）"
 dwell_input.text="%.1f"%key_dwell(id)
 dwell_popup.show();dwell_popup.size=Vector2(244,108)
 var local:=anchor.global_position-ui.global_position
 dwell_popup.position=Vector2(clampf(local.x-dwell_popup.size.x+anchor.size.x,0,maxf(0,ui.size.x-dwell_popup.size.x)),clampf(local.y-anchor.size.y-dwell_popup.size.y,0,maxf(0,ui.size.y-dwell_popup.size.y)))
 dwell_input.grab_focus();dwell_input.select_all()
func close_dwell():
 if dwell_popup!=null:dwell_popup.hide()
 dwell_edit_id="";dwell_edit_cut=""
func submit_dwell():
 if not dwell_context_valid():close_dwell();return
 var input:=dwell_input.text.strip_edges()
 if not input.is_valid_float():dwell_message.text="0〜30の数値を入力";return
 if not change_dwell(dwell_edit_id,input.to_float()):
  dwell_message.text="0〜30秒・0.1刻み・合計60秒";return
 close_dwell()
func change_dwell(id:String,value:float)->bool:
 if dwell_row(id)<0 or not M.finite(value) or not key_stick_edit.is_empty() or key_drag_index>=0:return false
 var cut:=picked()
 var m:=visible_key_motion().duplicate(true)
 var index:=-1
 for i in m.get("keys",[]).size():
  if m.keys[i].id==id:index=i;break
 if not M.set_dwell(m,index,value) or not M.structure(m).is_empty():return false
 if key_mode.button_pressed:
  pending_keys=m.keys.duplicate(true)
  status.text="中間キー%d 待機%.1f秒（キー適用で確定）"%[index+1,value]
 else:
  var old:Dictionary=cut.motion
  var next_elapsed:=M.remap_elapsed(old,m,elapsed) if running else elapsed
  cut.motion=m;ui.working_cut.motion=m;ui.base_cut.motion=m;ui.original_cut.motion=m
  if running:
   active=cut.duplicate(true);elapsed=fposmod(next_elapsed,M.cycle_seconds(m))
  status.text="中間キー%d 待機%.1f秒 / 片道%.1f秒・往復%.1f秒"%[index+1,value,M.one_way_seconds(m),M.cycle_seconds(m)]
 update_key_note()
 refresh_dwell_total()
 return true
func refresh_dwell_total():
 if dwell_total_label==null:return
 var m:=visible_key_motion()
 if m.is_empty():dwell_total_label.text="";dwell_total_label.hide();return
 dwell_total_label.show()
 dwell_total_label.text="移動%.1f＋待機%.1f＝片道%.1f秒 / 往復%.1f秒"%[m.duration,M.dwell_total(m),M.one_way_seconds(m),M.cycle_seconds(m)]
