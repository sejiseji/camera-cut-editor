extends VBoxContainer
const R=preload("res://editor/TriggerRegions.gd")
const Tracking=preload("res://editor/TrackingCamera.gd")
const C=preload("res://editor/Candidates.gd")
const T=preload("res://editor/Thumbnails.gd")
const Choice=preload("res://editor/ChoiceStrip.gd")
const Hit=preload("res://editor/RegionHit.gd")
const Layer=preload("res://editor/TrackingLayer.gd")
var host:Control
var tabs:TabContainer
var active:=false
var doc:Dictionary={}
var saved_snapshot:=""
var cache:Dictionary={}
var region_status:Dictionary={}
var evaluator:=R.new()
var region_select:OptionButton
var position_mode:OptionButton
var gaze_mode:OptionButton
var tool_mode:OptionButton
var status:Label
var layer:Control
var baseline:Variant=null
var axis:Array=[]
var busy:=false
var pointer_down:=false
var player:=Vector2.ZERO
var player_valid:=false
var visual_epoch:=0
var winner:=""
var last_pose:Dictionary={}
var failure:=""
var attempted:=Vector2.INF
var sample:SubViewport
var camera:Camera3D
var picture:TextureRect
var caption:Label
var person:Label
var old_visible:=false
var old_render:=0
var old_hint:=""
var old_actor:=false
var save_dialog:FileDialog
var load_dialog:FileDialog
var confirmation:ConfirmationDialog
var pending:Callable
var gameplay_dialog:FileDialog
var gameplay_button:Button
var missing_dialog:ConfirmationDialog
var missing_list:ItemList
var gameplay_thread:Thread
var gameplay_busy:=false
var gameplay_output:Array=[]
var gameplay_destination:=""
var gameplay_input:=""
var position_strip:Control
var gaze_strip:Control
var tool_strip:Control
var commit_button:Button
var clear_draft_button:Button
var remove_button:Button
var loaded_region:=""
var form_snapshot:=""
var click_start:=Vector2.ZERO
var selection_down:=false

func bind(editor:Control,tab_owner:TabContainer,preview_parent:Control):
	host=editor;tabs=tab_owner;name="追従"
	doc=Tracking.doc_for(host.document.data,host.trigger_workspace.document)
	saved_snapshot=Tracking.hash_value(doc)
	layer=Layer.new();host.map_canvas.add_child(layer);layer.bind(self,host.map_canvas);layer.hide()
	var row:=HFlowContainer.new();add_child(row)
	region_select=OptionButton.new();region_select.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(region_select)
	region_select.tooltip_text="地図の領域をクリックするか、一覧から選択"
	region_select.item_selected.connect(request_region)
	position_mode=OptionButton.new()
	for s in ["位置固定","人物と移動","動線上"]:position_mode.add_item(s)
	position_mode.tooltip_text="動線上は人物の進行位置で画角を決めます。中間キーの時間待機は適用しません"
	row.add_child(position_mode);position_mode.item_selected.connect(func(i:int):
		if i==1:tool_mode.select(1)
		elif i==2:tool_mode.select(2)
		else:tool_mode.select(3)
		update_tools();layer.queue_redraw()
		if i==1 and baseline==null:feedback("基準点を領域内の地図でクリック → 設定")
		elif i==2 and axis.size()!=2:feedback("進行軸 A→B を領域内の地図で指定 → 設定"))
	gaze_mode=OptionButton.new()
	for s in ["既存注視点","人物を追う"]:gaze_mode.add_item(s)
	row.add_child(gaze_mode)
	var modes:=HFlowContainer.new();add_child(modes)
	var positions:=HBoxContainer.new();modes.add_child(positions)
	var position_label:=Label.new();position_label.text="位置";positions.add_child(position_label)
	position_strip=Choice.new();position_strip.custom_minimum_size.x=222;positions.add_child(position_strip)
	position_strip.bind(position_mode,[["fixed","固定","カメラ位置を固定"],["follow","追従","人物の移動に合わせてカメラ位置も移動"],["route","動線","人物の進行軸上の位置でカメラ動線を進める"]])
	position_strip.hint.connect(func(t:String):feedback(t))
	var gazes:=HBoxContainer.new();modes.add_child(gazes)
	var gaze_label:=Label.new();gaze_label.text="視線";gazes.add_child(gaze_label)
	gaze_strip=Choice.new();gaze_strip.custom_minimum_size.x=148;gazes.add_child(gaze_strip)
	gaze_strip.bind(gaze_mode,[["focus","焦点","カットの元の注視点を維持"],["gaze","人物","仮人物へカメラの視線を向ける"]])
	gaze_strip.hint.connect(func(t:String):feedback(t))
	gaze_mode.item_selected.connect(func(_i:int):update_tools();layer.queue_redraw())
	var tools:=HFlowContainer.new();add_child(tools)
	tool_mode=OptionButton.new()
	for s in ["仮人物をドラッグ","基準点をクリック","進行軸 A→B","領域を選択"]:tool_mode.add_item(s)
	tools.add_child(tool_mode);tool_mode.item_selected.connect(func(i:int):
		if i!=0 and player_valid:reset_test()
		if i==2 and axis.size()<2:axis.clear()
		update_tools();layer.queue_redraw())
	tool_mode.select(3)
	tool_strip=Choice.new();add_child(tool_strip);move_child(tool_strip,tools.get_index())
	tool_strip.bind(tool_mode,[["person","試す","仮人物をドラッグしてプレビュー"],["anchor","基準点","領域内で追従の基準位置を指定"],["axis","A→B","領域内で進行軸の始点と終点を指定"],["select","選択","地図で領域をクリック。重なりは再クリック"]])
	tool_strip.hint.connect(func(t:String):feedback(t))
	tool_strip.move_child(tool_strip.buttons[3],0)
	commit_button=button(tools,"設定",commit_form)
	clear_draft_button=button(tools,"取消",load_form)
	clear_draft_button.tooltip_text="未確定入力だけを取り消し、保存済みの設定に戻す"
	button(tools,"判定リセット",reset_test)
	remove_button=button(tools,"解除",remove_rule)
	var actions:=HFlowContainer.new();add_child(actions)
	button(actions,"追従保存",func():save_dialog.popup_centered(Vector2i(650,400))).tooltip_text="追従設定をJSON保存（領域とカット文書は別）"
	button(actions,"追従読込",func():confirm_then(func():load_dialog.popup_centered(Vector2i(650,400)))).tooltip_text="同じカット文書・切替領域用の追従JSONを読み込み"
	button(actions,"AI JSON",copy_ai)
	button(actions,"案初期化",func():confirm_then(reset_doc))
	var gameplay_row:=HFlowContainer.new();add_child(gameplay_row)
	gameplay_button=Button.new();gameplay_button.text="ゲーム内カメラ出力";gameplay_button.tooltip_text="固定/人物相対追従・矩形領域だけを実マップで検証し、別フォルダーへ出力します。編集用JSONの保存とは別です。元ゲームは変更しません。";gameplay_row.add_child(gameplay_button)
	var gameplay_eligible:=Label.new();gameplay_eligible.text="静止・矩形・内側／固定・追従";gameplay_eligible.add_theme_font_size_override("font_size",12);gameplay_row.add_child(gameplay_eligible)
	gameplay_dialog=FileDialog.new();gameplay_dialog.access=FileDialog.ACCESS_FILESYSTEM;gameplay_dialog.file_mode=FileDialog.FILE_MODE_OPEN_DIR;gameplay_dialog.title="ゲーム内カメラの出力先を選択";add_child(gameplay_dialog)
	gameplay_button.pressed.connect(open_gameplay_export)
	gameplay_dialog.dir_selected.connect(func(path:String):export_gameplay(path))
	missing_dialog=ConfirmationDialog.new();missing_dialog.title="出力前に確認";missing_dialog.ok_button_text="選択した領域へ";add_child(missing_dialog)
	missing_list=ItemList.new();missing_list.custom_minimum_size=Vector2(320,200);missing_dialog.add_child(missing_list)
	missing_dialog.confirmed.connect(jump_missing)
	status=Label.new();status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;status.add_theme_font_size_override("font_size",12);add_child(status)
	save_dialog=FileDialog.new();save_dialog.access=FileDialog.ACCESS_FILESYSTEM;save_dialog.file_mode=FileDialog.FILE_MODE_SAVE_FILE;save_dialog.title="追従設定を保存"
	save_dialog.filters=PackedStringArray(["*.camera-tracking.json ; 追従案"]);save_dialog.current_file="proposal.camera-tracking.json"
	save_dialog.file_selected.connect(func(path:String):feedback(save_to(path)));add_child(save_dialog)
	load_dialog=FileDialog.new();load_dialog.access=FileDialog.ACCESS_FILESYSTEM;load_dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE;load_dialog.title="追従設定を読み込む"
	load_dialog.filters=save_dialog.filters;load_dialog.file_selected.connect(func(path:String):feedback(load_from(path)));add_child(load_dialog)
	confirmation=ConfirmationDialog.new();confirmation.dialog_text="未保存の追従案を破棄しますか？";confirmation.confirmed.connect(func():pending.call());add_child(confirmation)
	sample=SubViewport.new();sample.size=Vector2i(640,360);sample.world_3d=host.adapter.get_world_3d();sample.render_target_update_mode=SubViewport.UPDATE_DISABLED;add_child(sample)
	camera=Camera3D.new();camera.current=true;camera.near=.15;camera.far=250;sample.add_child(camera)
	picture=TextureRect.new();picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;picture.texture=sample.get_texture();picture.mouse_filter=Control.MOUSE_FILTER_IGNORE;picture.clip_contents=true;preview_parent.add_child(picture);picture.hide()
	caption=Label.new();caption.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE);caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;caption.add_theme_color_override("font_outline_color",Color.BLACK);caption.add_theme_constant_override("outline_size",5);caption.add_theme_font_size_override("font_size",12);caption.mouse_filter=Control.MOUSE_FILTER_IGNORE;picture.add_child(caption)
	person=Label.new();person.text="● 仮人物";person.add_theme_color_override("font_color",Color("#f6bd62"));person.add_theme_color_override("font_outline_color",Color.BLACK);person.add_theme_constant_override("outline_size",5);person.mouse_filter=Control.MOUSE_FILTER_IGNORE;picture.add_child(person);person.hide();picture.resized.connect(update_person_marker)
	tabs.tab_changed.connect(func(i:int):activate(tabs.get_tab_control(i)==self))
	set_physics_process(false)
func button(row:Control,title:String,cb:Callable)->Button:
	var b:=Button.new();b.text=title;b.pressed.connect(cb);row.add_child(b);return b
func region_id()->String:
	return str(region_select.get_selected_metadata()) if region_select.selected>=0 else ""
func dirty()->bool:return Tracking.hash_value(doc)!=saved_snapshot or form_dirty()
func confirm_then(cb:Callable):
	if dirty():pending=cb;confirmation.popup_centered(Vector2i(390,140))
	else:cb.call()
func feedback(s:String):
	var next:=s+" ／ エディタ試作・本番未反映"+("・未保存" if dirty() else "")
	if status.text!=next:status.text=next
func region_state(r:Dictionary)->String:
	return region_status.get(r.id,"○ 未設定")

func calculate_region_status()->Dictionary:
	var result:Dictionary={}
	var trigger:Dictionary=host.trigger_workspace.document
	var current:bool=doc.get("trigger_sha256")==Tracking.hash_value(trigger)
	var rules:Dictionary={}
	for rule:Dictionary in doc.rules:rules[rule.region_id]=rule
	for r:Dictionary in trigger.regions:
		if not rules.has(r.id):
			result[r.id]="○ 未設定";continue
		var cut:=Tracking.cut_for(host.document.data,str(r.cut_id))
		var rule:Dictionary=rules[r.id]
		result[r.id]="更新必要" if not current or cut.is_empty() or rule.cut_id!=cut.id or rule.cut_sha256!=Tracking.pin(host.document.data,cut) else "✓ 設定済"
	return result

func export_issues()->Array[Dictionary]:
	var result:Array[Dictionary]=[]
	var states:=calculate_region_status()
	for r:Dictionary in host.trigger_workspace.document.regions:
		var cut:=Tracking.cut_for(host.document.data,str(r.cut_id))
		var reason:String=states.get(r.id,"○ 未設定")
		var area_problem:bool=r.condition!="within" or r.shape.kind!="rect" or cut.is_empty() or cut.has("motion")
		if area_problem:reason="矩形・内側・静止カットを確認"
		if area_problem or reason!="✓ 設定済":result.append({"id":r.id,"reason":reason,"area":area_problem})
	return result

func can_review_export()->bool:
	return not form_dirty() and host.workspace_busy_reason().is_empty() and not export_issues().is_empty()

func jump_missing():
	var selected:=missing_list.get_selected_items()
	if selected.is_empty():return
	var issue:Dictionary=missing_list.get_item_metadata(selected[0])
	if issue.area:
		tabs.current_tab=host.trigger_workspace.get_index()
		for i in host.trigger_workspace.document.regions.size():
			if host.trigger_workspace.document.regions[i].id==issue.id:host.trigger_workspace.select_region(i+1);break
	else:
		tabs.current_tab=get_index()
		for i in region_select.item_count:
			if region_select.get_item_metadata(i)==issue.id:request_region(i);break

func trial_hint(line:String)->String:
	# The trial player's winning region and the edit selection are independent.
	var editing:=region_id()
	return line+(" ／ 編集中 "+editing if not editing.is_empty() and (editing!=winner or form_dirty()) else "")+("・未確定入力" if form_dirty() else "")

func show_edit_reference():
	if not active or tool_mode.selected!=3:return
	var r:=Tracking.region_for(host.trigger_workspace.document,region_id())
	if r.is_empty():
		picture.hide();sample.render_target_update_mode=SubViewport.UPDATE_DISABLED;return
	var cut:=Tracking.cut_for(host.document.data,str(r.cut_id))
	if cut.is_empty():return
	# Reference preview only. Do not move the trial player or commit a rule.
	T.apply(camera,cut)
	person.hide()
	caption.text="登録画角 "+r.id
	if DisplayServer.get_name()!="headless":
		picture.show();sample.render_target_update_mode=SubViewport.UPDATE_ONCE

func update_region_preview_hint():
	if not active:return
	if tool_mode.selected==0 and player_valid:
		if winner.is_empty():host.preview_hint.text=trial_hint("試用中：領域外・元のカット")
		elif not cache.has(winner):host.preview_hint.text=trial_hint("試用中 "+winner+" 未設定／要更新・元のカット")
		elif not failure.is_empty():host.preview_hint.text=trial_hint("試用中 "+winner+" 不成立")
		else:host.preview_hint.text=trial_hint("試用中 "+winner+" ✓ 設定済")
		return
	var r:=Tracking.region_for(host.trigger_workspace.document,region_id())
	host.preview_hint.text="追従プレビュー（仮人物）" if r.is_empty() else "編集中 "+r.id+" "+region_state(r)+("・未確定入力" if form_dirty() else "")+("・登録画角" if tool_mode.selected==3 else "")

func refresh_region_labels():
	region_status=calculate_region_status()
	for i in region_select.item_count:
		var r:=Tracking.region_for(host.trigger_workspace.document,str(region_select.get_item_metadata(i)))
		if r.is_empty():continue
		var c:=Tracking.cut_for(host.document.data,r.cut_id)
		region_select.set_item_text(i,r.id+" "+region_state(r)+" → "+r.cut_id+(" 動線" if c.has("motion") else " 静止"))
	update_region_preview_hint()

func refresh():
	region_status=calculate_region_status()
	var prior:=region_id()
	region_select.clear()
	for r:Dictionary in host.trigger_workspace.document.regions:
		if r.condition!="within":continue
		var c:=Tracking.cut_for(host.document.data,r.cut_id)
		if c.is_empty():continue
		region_select.add_item(r.id+" "+region_state(r)+" → "+r.cut_id+(" 動線" if c.has("motion") else " 静止"))
		region_select.set_item_metadata(region_select.item_count-1,r.id)
		if r.id==prior:region_select.select(region_select.item_count-1)
	if region_select.item_count==0:
		region_select.add_item("切替領域で作成" if host.trigger_workspace.document.regions.is_empty() else "切替領域で「内側」に変更");region_select.set_item_metadata(0,"")
	region_select.disabled=region_id().is_empty()
	if region_id()==loaded_region and form_dirty():update_tools();layer.queue_redraw()
	else:load_form()
func load_form():
	baseline=null;axis=[]
	position_mode.select(0);gaze_mode.select(0);tool_mode.select(3)
	for r:Dictionary in doc.rules:
		if r.region_id!=region_id():continue
		position_mode.select(Tracking.POS.find(r.position));gaze_mode.select(Tracking.GAZE.find(r.gaze));baseline=r.baseline
		if r.axis!=null:axis=r.axis.duplicate(true)
		break
	loaded_region=region_id();form_snapshot=form_key()
	update_tools();layer.queue_redraw()
func form_key()->String:
	return JSON.stringify([position_mode.selected,gaze_mode.selected,baseline,axis])
func form_dirty()->bool:
	return not form_snapshot.is_empty() and form_key()!=form_snapshot
func request_region(index:int):
	if index<0 or index>=region_select.item_count:return
	var id:=str(region_select.get_item_metadata(index))
	if id==loaded_region:
		region_select.select(index);return
	if form_dirty():
		for j in region_select.item_count:
			if str(region_select.get_item_metadata(j))==loaded_region:region_select.select(j);break
		feedback("未確定の設定があります。設定または取消")
		return
	region_select.select(index);load_form();feedback(id+" を編集中")
func update_tools():
	if tool_strip==null:return
	if active and tool_mode.selected!=0 and player_valid:reset_test()
	var r:=Tracking.region_for(host.trigger_workspace.document,region_id())
	var cut:=Tracking.cut_for(host.document.data,str(r.get("cut_id","")))
	position_mode.disabled=r.is_empty();gaze_mode.disabled=r.is_empty()
	position_mode.set_item_disabled(2,not cut.has("motion"))
	tool_mode.set_item_disabled(1,r.is_empty() or position_mode.selected!=1)
	tool_mode.set_item_disabled(2,r.is_empty() or position_mode.selected!=2)
	tool_strip.buttons[1].visible=position_mode.selected==1
	tool_strip.buttons[2].visible=position_mode.selected==2
	commit_button.disabled=r.is_empty() or (position_mode.selected==1 and baseline==null) or (position_mode.selected==2 and (axis.size()!=2 or not cut.has("motion")))
	clear_draft_button.disabled=not form_dirty()
	remove_button.disabled=not doc.rules.any(func(row):return row.region_id==region_id())
	position_strip.sync();gaze_strip.sync();tool_strip.sync();show_edit_reference();update_region_preview_hint()
	if active:
		host.map_canvas.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if tool_mode.selected==3 else (Control.CURSOR_DRAG if tool_mode.selected==0 else Control.CURSOR_CROSS)
		host.map_help.text="試す：仮人物をドラッグ ／ 別領域の編集は「選択」" if tool_mode.selected==0 else ("基準点を地図で指定 → 設定" if tool_mode.selected==1 else ("進行軸 A→B を地図で指定 → 設定" if tool_mode.selected==2 else "地図で領域を選択 → 固定／追従を設定"))
func activate(on:bool):
	if active==on:return
	active=on
	if on:
		host.stop_playback();old_actor=host.map_canvas.actor_mode;host.map_canvas.actor_mode=false
		old_visible=host.preview_image.visible;old_render=host.preview.render_target_update_mode;old_hint=host.preview_hint.text
		host.preview_hint.text="追従プレビュー（仮人物）"
		host.preview_image.hide();host.preview.render_target_update_mode=SubViewport.UPDATE_DISABLED
		host.copy_button.disabled=true;host.add_button.disabled=true;host.only_valid.disabled=true;host.duration.editable=false
		if doc.rules.is_empty() and not dirty():doc=Tracking.doc_for(host.document.data,host.trigger_workspace.document);saved_snapshot=Tracking.hash_value(doc)
		refresh();var err:=reconfigure();layer.show()
		if err.is_empty():
			if not region_id().is_empty():feedback("領域を選択して追従設定")
			elif host.trigger_workspace.document.regions.is_empty():feedback("切替領域タブで静止カットを選び、矩形を作成")
			else:feedback("切替領域タブで地図の領域を選び、条件を「内側」に変更")
	else:
		reset_test();layer.hide();host.map_canvas.actor_mode=old_actor
		host.map_canvas.mouse_default_cursor_shape=Control.CURSOR_CROSS
		host.preview_image.visible=old_visible;host.preview.render_target_update_mode=old_render;host.preview_hint.text=old_hint
		host.only_valid.disabled=false;host.duration.editable=host.selected_cut>=0
		host.copy_button.disabled=host.current_handoff_cut().is_empty()
		host.add_button.disabled=not (host.selected_candidate>=0 and host.selected_candidate<host.candidate_rows.size() and not host.working_cut.is_empty())
	set_physics_process(on)
func leave_for_static():
	if active:tabs.current_tab=0;activate(false)
func reconfigure()->String:
	refresh_region_labels()
	reset_test()
	cache.clear()
	var error:=evaluator.configure(host.trigger_workspace.document,host.document.data)
	if not error.is_empty():
		evaluator.regions.clear();evaluator.states.clear();evaluator.polygons.clear();feedback(error);return error
	var result:=Tracking.validate(doc,host.document.data,host.trigger_workspace.document,host.adapter)
	if not result.ok:feedback(result.reason);return result.reason
	cache=result.cache
	show_edit_reference();update_region_preview_hint()
	return ""
func reset_for_scene():
	# Scene IDs may be reused; reset only after successful host new/load action.
	doc=Tracking.doc_for(host.document.data,host.trigger_workspace.document)
	saved_snapshot=Tracking.hash_value(doc);form_snapshot=""
	refresh();reconfigure();feedback("新しいカット文書。領域案から設定")

func gameplay_export_reason()->String:
	if form_dirty():return "未確定の追従設定を設定または取消"
	var busy_reason:String=host.workspace_busy_reason()
	if not busy_reason.is_empty():return busy_reason
	if OS.get_name()=="Web":return "ローカル環境が必要"
	var trigger:Dictionary=host.trigger_workspace.document
	if trigger.regions.is_empty():return "切替領域タブで矩形・内側を設定"
	if trigger.regions.any(func(r):return r.condition!="within" or r.shape.kind!="rect"):return "切替領域タブで矩形・内側に設定（曲線・入域／退出は非対応）"
	if doc.get("trigger_sha256")!=Tracking.hash_value(trigger):return "領域変更後に追従設定を更新"
	var cuts:Dictionary={};var rules:Dictionary={}
	for cut:Dictionary in host.document.data.cuts:cuts[cut.id]=cut
	for region:Dictionary in trigger.regions:
		if cuts.has(region.cut_id) and cuts[region.cut_id].has("motion"):return "動線付きカットは非対応。静止カットを領域に指定"
	if doc.rules.size()!=trigger.regions.size():return "全領域で固定／追従を設定"
	for rule:Dictionary in doc.rules:rules[rule.region_id]=rule
	for region:Dictionary in trigger.regions:
		if not cuts.has(region.cut_id) or not rules.has(region.id):return "カット／領域参照を更新"
		var cut:Dictionary=cuts[region.cut_id];var rule:Dictionary=rules[region.id]
		if cut.has("motion") or rule.position not in ["fixed","relative"]:return "動線付きカットは非対応。静止カットで固定／追従を設定"
		if rule.cut_id!=cut.id or rule.cut_sha256!=Tracking.pin(host.document.data,cut):return "画角変更後に追従設定を更新"
	return ""

func open_gameplay_export():
	var reason:=gameplay_export_reason()
	if not reason.is_empty():
		feedback("ゲーム内カメラ出力: "+reason)
		if can_review_export():
			missing_list.clear()
			for issue in export_issues():
				missing_list.add_item(issue.id+"  "+issue.reason)
				missing_list.set_item_metadata(missing_list.item_count-1,issue)
			missing_list.select(0);missing_dialog.popup_centered(Vector2i(360,290))
		return
	gameplay_dialog.popup_centered(Vector2i(650,400))

func reset_doc():
	doc=Tracking.doc_for(host.document.data,host.trigger_workspace.document);form_snapshot="";refresh();reconfigure();feedback("追従案を初期化")
func commit_form():
	var r:=Tracking.region_for(host.trigger_workspace.document,region_id())
	if r.is_empty():feedback("領域内条件の領域を選択");return
	var row:=Tracking.make(host.document.data,r,Tracking.POS[position_mode.selected],Tracking.GAZE[gaze_mode.selected],baseline,axis if axis.size()==2 else null)
	var proposal:=doc.duplicate(true)
	proposal.rules=proposal.rules.filter(func(other):return other.region_id!=r.id)
	proposal.rules.append(row)
	var checked:=Tracking.validate(proposal,host.document.data,host.trigger_workspace.document,host.adapter)
	if not checked.ok:feedback(checked.reason);return
	doc=proposal;reconfigure();load_form();refresh_region_labels();tool_mode.select(3);update_tools();feedback("設定完了。別領域を選択／試すで動作確認")
func remove_rule():
	var id:=region_id()
	doc.rules=doc.rules.filter(func(r):return r.region_id!=id)
	if doc.rules.is_empty():doc=Tracking.doc_for(host.document.data,host.trigger_workspace.document)
	reconfigure();load_form();refresh_region_labels();feedback("追従設定を解除")
func reset_test():
	selection_down=false
	visual_epoch+=1
	player_valid=false;pointer_down=false;winner="";failure="";attempted=Vector2.INF;last_pose.clear()
	for state:Dictionary in evaluator.states.values():state.inside=false;state.pending=false;state.age=0.0
	if picture!=null:picture.hide();sample.render_target_update_mode=SubViewport.UPDATE_DISABLED
	if active:host.preview_image.hide();host.preview.render_target_update_mode=SubViewport.UPDATE_DISABLED
	if layer!=null:layer.queue_redraw()
func anchor_allowed(p:Vector2)->bool:
	var r:=Tracking.region_for(host.trigger_workspace.document,region_id())
	var poly:PackedVector2Array=evaluator.polygons.get(region_id(),PackedVector2Array())
	if r.is_empty() or poly.size()<3 or not Tracking.inside_anchor(p,poly,float(r.margin)):
		feedback("選択領域の内側を指定");return false
	var target:Dictionary=host.adapter.target_at(p)
	if not target.ok:feedback(str(target.reason));return false
	return true
func map_input(event:InputEvent)->bool:
	if not active:return false
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		var p:Vector2=host.map_canvas.world_at(event.position)
		if tool_mode.selected==3:
			if event.pressed:click_start=event.position;selection_down=true
			elif selection_down and click_start.distance_to(event.position)<=6.:
				var id:=Hit.pick(p,host.trigger_workspace.document.regions,evaluator.polygons,region_id(),true)
				if id.is_empty():feedback("領域内をクリック")
				else:
					for i in region_select.item_count:
						if str(region_select.get_item_metadata(i))==id:request_region(i);break
			if not event.pressed:selection_down=false
			return true
		pointer_down=event.pressed
		if event.pressed:
			if tool_mode.selected==1:
				if anchor_allowed(p):baseline=R.array(p);feedback("基準点を指定。設定を押してください")
			elif tool_mode.selected==2:
				if anchor_allowed(p):
					if axis.size()==1 and R.point(axis[0]).distance_to(p)<.5:feedback("進行軸は0.5m以上")
					else:
						if axis.size()>=2:axis.clear()
						axis.append(R.array(p));feedback("終点 B を指定" if axis.size()==1 else "進行軸を指定。設定を押してください")
			else:
				# Clicking places the test marker anew; no unverified teleport interpolation.
				reset_test();pointer_down=true;player=p;player_valid=true
		elif tool_mode.selected==0:player=p;player_valid=true
		update_tools();layer.queue_redraw();return true
	if event is InputEventMouseMotion and pointer_down and tool_mode.selected==0:
		player=host.map_canvas.world_at(event.position);player_valid=true;layer.queue_redraw();return true
	return false
func _physics_process(delta:float):
	if not active or not player_valid:return
	var result:=evaluator.step(player,minf(delta,.25))
	if not result.ok:return
	if winner!=result.winner_id:
		visual_epoch+=1
		winner=result.winner_id;last_pose.clear();attempted=Vector2.INF
		picture.hide();sample.render_target_update_mode=SubViewport.UPDATE_DISABLED
	var record:Dictionary=cache.get(winner,{})
	if record.is_empty():
		failure="";last_pose.clear();picture.hide();sample.render_target_update_mode=SubViewport.UPDATE_DISABLED
		host.preview_image.visible=old_visible;host.preview.render_target_update_mode=old_render
		update_region_preview_hint()
		feedback("追従対象なし・元のカット表示" if winner.is_empty() else winner+" は追従設定なし・元のカット表示");layer.queue_redraw();return
	if attempted==player:
		host.refresh_tracked_character(delta)
		return
	attempted=player
	host.preview_image.hide();host.preview.render_target_update_mode=SubViewport.UPDATE_DISABLED
	var next:=Tracking.advance(host.adapter,record,last_pose,player)
	if not next.ok:
		failure=str(next.get("reason","追従位置不成立"))
		caption.text="不成立・最終有効画面保持: "+failure
		update_region_preview_hint()
		feedback(failure)
		host.refresh_tracked_character(delta)
		layer.queue_redraw();return
	failure="";last_pose=next;update_region_preview_hint()
	T.apply(camera,next)
	if DisplayServer.get_name()!="headless":
		picture.show();sample.render_target_update_mode=SubViewport.UPDATE_ONCE
	host.refresh_tracked_character(delta)
	update_person_marker()
	caption.text="追従 "+winner+" → "+record.row.cut_id+" / "+person_label()+" "+str(roundi(next.progress*100))+"%"
	feedback(winner+" → "+record.row.cut_id+" / 進行 "+str(roundi(next.progress*100))+"%")
	layer.queue_redraw()
func person_label()->String:
	return "実キャラ" if host.character_preview!=null and host.character_preview.is_present() and host.character_preview.role=="track" else "仮人物"
func update_person_marker():
	if not last_pose.is_empty() and failure.is_empty() and caption.text.contains(" / "):
		var prefix:=caption.text.split(" / ")[0]
		caption.text=prefix+" / "+person_label()+" "+str(roundi(last_pose.progress*100))+"%"
	if person_label()=="実キャラ":
		person.hide();return
	if last_pose.is_empty():person.hide();return
	var p:=C.vector3(last_pose.player)
	person.position=camera.unproject_position(p)*picture.size/Vector2(sample.size)-Vector2(5,10)
	person.visible=not camera.is_position_behind(p) and Rect2(Vector2.ZERO,picture.size).has_point(person.position)
func save_to(path:String)->String:
	if form_dirty():return "未確定の設定を設定または取消"
	var checked:=Tracking.validate(doc,host.document.data,host.trigger_workspace.document,host.adapter)
	if not checked.ok:return checked.reason
	if not path.ends_with(".camera-tracking.json"):path+=".camera-tracking.json"
	if FileAccess.file_exists(path):return "既存ファイルは上書きしません"
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f==null:return "保存失敗"
	f.store_string(JSON.stringify(doc,"  ",true,true));f.flush();var err:=f.get_error();f.close()
	if err!=OK:return "保存失敗"
	saved_snapshot=Tracking.hash_value(doc);return "案を保存"
func load_from(path:String)->String:
	var f:=FileAccess.open(path,FileAccess.READ)
	if f==null or f.get_length()>2_000_000:return "読込不可"
	var proposal:Variant=JSON.parse_string(f.get_as_text())
	var checked:=Tracking.validate(proposal,host.document.data,host.trigger_workspace.document,host.adapter)
	if not checked.ok:return checked.reason
	doc=proposal;saved_snapshot=Tracking.hash_value(doc);form_snapshot="";refresh();reconfigure();return "案を読込"
func copy_ai():
	if form_dirty():feedback("未確定の設定を設定または取消");return
	var checked:=Tracking.validate(doc,host.document.data,host.trigger_workspace.document,host.adapter)
	if not checked.ok:feedback(checked.reason);return
	if DisplayServer.get_name()!="headless":DisplayServer.clipboard_set(JSON.stringify(doc))
	feedback("AI用追従案JSON")

func export_gameplay(parent:String)->bool:
	if form_dirty():feedback("未確定の設定を設定または取消");return false
	if gameplay_busy or OS.get_name()=="Web":feedback("ゲーム内カメラ出力はローカルでのみ利用できます（処理中は待ってください）");return false
	gameplay_busy=true;gameplay_button.disabled=true
	feedback("矩形領域の歩行・カメラを実マップで検査中…")
	var scene:Dictionary=host.document.data.duplicate(true)
	var trigger:Dictionary=host.trigger_workspace.document.duplicate(true)
	var tracking:Dictionary=doc.duplicate(true)
	var compiler=load("res://editor/GameplayExport.gd")
	var profile=load("res://editor/WalkProfile.gd").new()
	await get_tree().physics_frame
	var result:Dictionary=await compiler.compile(host.adapter,scene,trigger,tracking,profile.walkable)
	if not result.ok:
		feedback("ゲーム内カメラ出力拒否: "+result.reason);gameplay_busy=false;gameplay_button.disabled=false;return false
	var stamp:=str(Time.get_unix_time_from_system()).replace(".","-")
	gameplay_input=ProjectSettings.globalize_path("user://.gameplay-input-"+stamp+".json")
	var f:=FileAccess.open(gameplay_input,FileAccess.WRITE)
	if f==null:feedback("一時ファイル作成失敗");gameplay_busy=false;gameplay_button.disabled=false;return false
	f.store_string(JSON.stringify(result.gameplay,"",true,true));f.close()
	gameplay_destination=parent.path_join("gameplay-"+stamp)
	var helper:=ProjectSettings.globalize_path("res://tools/export_gameplay.py")
	var args=PackedStringArray([helper,"export",gameplay_input,gameplay_destination,"--map-id",scene.map_id,"--map-revision",scene.map_revision])
	gameplay_output.clear();gameplay_thread=Thread.new();gameplay_thread.start(func():return OS.execute("python3",args,gameplay_output,true))
	feedback("実マップ検査合格、Lean検証中…");return true
func _process(_delta:float):
	if gameplay_thread!=null and gameplay_thread.is_started() and not gameplay_thread.is_alive():
		var status_code:int=gameplay_thread.wait_to_finish();gameplay_thread=null
		DirAccess.remove_absolute(gameplay_input);gameplay_busy=false;gameplay_button.disabled=false
		feedback("ゲーム内カメラ出力 完了: %s"%gameplay_destination if status_code==0 else "ゲーム内カメラ出力失敗: %s"%str(gameplay_output))
func _exit_tree():
	if gameplay_thread!=null and gameplay_thread.is_started():gameplay_thread.wait_to_finish()
	if not gameplay_input.is_empty() and FileAccess.file_exists(gameplay_input):DirAccess.remove_absolute(gameplay_input)
