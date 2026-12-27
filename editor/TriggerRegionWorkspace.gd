extends VBoxContainer
## Prototype UI for authoring and evaluating trigger proposals. No game changes.
const R=preload("res://editor/TriggerRegions.gd")
const Choice=preload("res://editor/ChoiceStrip.gd")
const Hit=preload("res://editor/RegionHit.gd")
const Layer=preload("res://editor/TriggerRegionLayer.gd")
var host:Control
var tabs:TabContainer
var overlay:Control
var active:=false
var document:Dictionary={}
var evaluator:=R.new()
var saved_snapshot:=""
var selected_id:=""
var busy:=false
var cut_select:OptionButton
var region_select:OptionButton
var condition:OptionButton
var mode:OptionButton
var priority:SpinBox
var dwell:SpinBox
var margin:SpinBox
var status:Label
var save_dialog:FileDialog
var load_dialog:FileDialog
var discard:ConfirmationDialog
var dragging:=false
var pointer_down:=false
var start:=Vector2.ZERO
var finish:=Vector2.ZERO
var knots:Array=[]
var test_point:=Vector2.ZERO
var test_valid:=false
var last_winner:=""
var last_event:=""
var old_actor_mode:=false
var mode_strip:Control
var condition_strip:Control
var close_button:Button
var delete_button:Button
var register_camera_button:Button
var click_start:=Vector2.ZERO
var selection_down:=false

func bind(editor:Control,tab_owner:TabContainer) -> void:
	host=editor
	tabs=tab_owner
	name="切替領域"
	document=R.doc_for(host.document.data)
	saved_snapshot=JSON.stringify(document)
	overlay=Layer.new()
	host.map_canvas.add_child(overlay)
	overlay.bind(host.map_canvas,self)
	overlay.hide()
	var line:=HFlowContainer.new()
	add_child(line)
	region_select=OptionButton.new()
	region_select.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	region_select.tooltip_text="領域選択（地図の領域クリックでも選択）"
	region_select.item_selected.connect(select_region)
	line.add_child(region_select)
	cut_select=OptionButton.new()
	cut_select.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	cut_select.tooltip_text="選択した領域が切り替えるカット"
	cut_select.item_selected.connect(func(_i:int):update_selected())
	line.add_child(cut_select)
	var delete:=Button.new();delete_button=delete
	delete.text="削除"
	delete.pressed.connect(remove_region)
	line.add_child(delete)
	var options:=VBoxContainer.new()
	add_child(options)
	mode=OptionButton.new()
	for s in ["矩形ドラッグ","ベジェ点・ドラッグ","仮player判定","領域を選択"]:mode.add_item(s)
	mode.item_selected.connect(func(index:int):
		cancel_drawing()
		reset_test()
		if index in [0,1]:
			region_select.select(0)
			select_region(0)
		update_tools())
	options.add_child(mode)
	mode.select(3)
	mode_strip=Choice.new();options.add_child(mode_strip)
	mode_strip.bind(mode,[["rectangle","矩形","ドラッグで矩形を作成"],["curve","曲線","点を順に置き、ドラッグで接線。閉じるで確定"],["person","試す","仮人物をドラッグして切替を検査"],["select","選択","地図の領域をクリック。重なりは繰返しクリックで選択"]])
	mode_strip.hint.connect(func(t:String):feedback(t))
	mode_strip.move_child(mode_strip.buttons[3],0)
	register_camera_button=Button.new();register_camera_button.text="＋ 画角を登録"
	register_camera_button.pressed.connect(func():host.begin_region_camera())
	mode_strip.add_child(register_camera_button);mode_strip.move_child(register_camera_button,0)
	condition=OptionButton.new()
	for s in ["入った時","出た時","領域内"]:condition.add_item(s)
	condition.item_selected.connect(func(_i:int):update_selected())
	options.add_child(condition)
	condition_strip=Choice.new();options.add_child(condition_strip)
	condition_strip.bind(condition,[["enter","入域","領域に入った時だけ"],["exit","退出","領域から出た時だけ"],["within","内側","領域内にいる間"]])
	condition_strip.hint.connect(func(t:String):feedback(t))
	var close:=Button.new();close_button=close
	close.text="閉じる"
	close.pressed.connect(close_curve)
	mode_strip.add_child(close)
	var controls:=HFlowContainer.new()
	add_child(controls)
	priority=spin(controls,"優先",0,1000,1,10)
	dwell=spin(controls,"待機秒",0,5,.05,.1)
	margin=spin(controls,"余裕m",0,.5,.05,.1)
	for input in [priority,dwell,margin]:input.value_changed.connect(func(_v:float):update_selected())
	var bar:=HFlowContainer.new()
	add_child(bar)
	var cancel:=Button.new()
	cancel.text="描画取消"
	cancel.pressed.connect(cancel_drawing)
	bar.add_child(cancel)
	var reset:=Button.new()
	reset.text="判定リセット"
	reset.pressed.connect(reset_test)
	bar.add_child(reset)
	var save:=Button.new()
	save.text="領域保存"
	save.tooltip_text="切替領域案をJSON保存（カット文書・追従設定とは別）"
	save.pressed.connect(func():save_dialog.popup_centered(Vector2i(650,400)))
	bar.add_child(save)
	var load:=Button.new()
	load.text="領域読込"
	load.tooltip_text="同じカット文書用の切替領域JSONを読み込み"
	load.pressed.connect(func():
		if dirty():discard.popup_centered(Vector2i(390,140))
		else:load_dialog.popup_centered(Vector2i(650,400)))
	bar.add_child(load)
	var copy:=Button.new()
	copy.text="AI JSON"
	copy.pressed.connect(copy_for_ai)
	bar.add_child(copy)
	status=Label.new()
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_font_size_override("font_size",12)
	add_child(status)
	save_dialog=FileDialog.new()
	save_dialog.access=FileDialog.ACCESS_FILESYSTEM
	save_dialog.file_mode=FileDialog.FILE_MODE_SAVE_FILE
	save_dialog.title="切替領域を保存"
	save_dialog.filters=PackedStringArray(["*.camera-triggers.json ; 切替領域案"])
	save_dialog.current_file="triggers.camera-triggers.json"
	save_dialog.file_selected.connect(func(path:String):save_to(path))
	add_child(save_dialog)
	load_dialog=FileDialog.new()
	load_dialog.access=FileDialog.ACCESS_FILESYSTEM
	load_dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE
	load_dialog.title="切替領域を読み込む"
	load_dialog.filters=save_dialog.filters
	load_dialog.file_selected.connect(func(path:String):load_from(path))
	add_child(load_dialog)
	discard=ConfirmationDialog.new()
	discard.dialog_text="未保存の領域案を破棄して読込みますか？"
	discard.confirmed.connect(func():load_dialog.popup_centered(Vector2i(650,400)))
	add_child(discard)
	tabs.tab_changed.connect(func(index:int):activate(tabs.get_tab_control(index)==self))
	refresh()
	set_process(false)

func spin(parent:Node,label_value:String,lo:float,hi:float,step:float,value:float)->SpinBox:
	var group:=HBoxContainer.new();parent.add_child(group)
	var label:=Label.new()
	label.text=label_value
	group.add_child(label)
	var item:=SpinBox.new()
	item.min_value=lo
	item.max_value=hi
	item.step=step
	item.value=value
	item.custom_minimum_size.x=54
	group.add_child(item)
	return item

func activate(on:bool):
	if active==on:return
	active=on
	if on:
		host.stop_playback()
		old_actor_mode=host.map_canvas.actor_mode
		host.map_canvas.actor_mode=false
		host.copy_button.disabled=true
		host.add_button.disabled=true
		refresh()
		overlay.show()
		update_tools()
	else:
		host.map_canvas.actor_mode=old_actor_mode
		host.map_canvas.mouse_default_cursor_shape=Control.CURSOR_CROSS
		overlay.hide()
		cancel_drawing()
		reset_test()
		host.copy_button.disabled=host.current_handoff_cut().is_empty()
		host.add_button.disabled=not (host.selected_candidate>=0 and host.selected_candidate<host.candidate_rows.size() and not host.working_cut.is_empty())
	set_process(on)

func leave_for_static():
	if active:
		tabs.current_tab=0
		activate(false)

func reset_for_scene():
	# Called only after the host has accepted a different scene document.
	selected_id=""
	cancel_drawing();reset_test()
	document=R.doc_for(host.document.data)
	saved_snapshot=JSON.stringify(document)
	refresh()
	if overlay!=null:overlay.queue_redraw()

func dirty()->bool:
	return JSON.stringify(document)!=saved_snapshot

func feedback(text:String):
	var message:=text+" ／ 領域案・本番未反映"+("・未保存" if dirty() else "")
	if status!=null and status.text!=message:
		status.text=message
		if overlay!=null:overlay.queue_redraw()

func prepare_registered_camera(cut_id:String):
	# Authoring a camera never creates or edits a region on the user's behalf.
	select_region(0)
	for i in cut_select.item_count:
		if cut_select.get_item_metadata(i)==cut_id:cut_select.select(i);break
	condition.select(R.CONDITIONS.find("within"))
	mode.select(3)
	update_tools()
	feedback("画角登録済み：矩形を選んで地図をドラッグ")

func selected_cut_id()->String:
	return str(cut_select.get_selected_metadata()) if cut_select.selected>=0 else ""

func refresh():
	busy=true
	var old:=selected_cut_id()
	cut_select.clear()
	for cut:Dictionary in host.document.data.cuts:
		cut_select.add_item(cut.id+(" 動線" if cut.has("motion") else " 静止"))
		cut_select.set_item_metadata(cut_select.item_count-1,cut.id)
		if cut.id==old:cut_select.select(cut_select.item_count-1)
	region_select.clear()
	region_select.add_item("新規")
	for i in document.regions.size():
		var row:Dictionary=document.regions[i]
		region_select.add_item(row.id+" "+row.cut_id)
		if row.id==selected_id:region_select.select(i+1)
	busy=false
	var error:=evaluator.configure(document,host.document.data)
	if not error.is_empty():
		evaluator.regions.clear();evaluator.polygons.clear();evaluator.states.clear()
		feedback(error);return
	if region_select.selected>0:select_region(region_select.selected)
	else:feedback("画角を登録してから領域を作成" if cut_select.item_count==0 else "矩形・曲線で作成。ゲーム内カメラには「矩形」「内側」を選択")
	update_tools()

func select_region(index:int):
	if busy:return
	region_select.select(index)
	selected_id="" if index<=0 else document.regions[index-1].id
	if index<=0:
		feedback("画角を登録してから領域を作成" if cut_select.item_count==0 else "新規領域")
		update_tools();overlay.queue_redraw()
		return
	var row:Dictionary=document.regions[index-1]
	busy=true
	for i in cut_select.item_count:
		if cut_select.get_item_metadata(i)==row.cut_id:cut_select.select(i)
	condition.select(R.CONDITIONS.find(row.condition))
	priority.value=row.priority
	dwell.value=row.dwell
	margin.value=row.margin
	busy=false
	feedback(row.id+" を編集中")
	update_tools();overlay.queue_redraw()

func commit(proposal:Dictionary)->bool:
	var error:=evaluator.configure(proposal,host.document.data)
	if not error.is_empty():
		feedback(error)
		return false
	document=proposal
	reset_test()
	overlay.queue_redraw()
	return true

func update_selected():
	if busy or selected_id.is_empty():return
	var new_doc:=document.duplicate(true)
	for row:Dictionary in new_doc.regions:
		if row.id!=selected_id:continue
		row.cut_id=selected_cut_id()
		row.condition=R.CONDITIONS[condition.selected]
		row.priority=priority.value
		row.dwell=dwell.value
		row.margin=margin.value
	if not commit(new_doc):
		var error_text:=status.text
		busy=false
		# Keep the old valid document; restore the controls too.
		select_region(region_select.selected)
		status.text=error_text
		return
	feedback("領域条件を変更")

func create_shape(shape:Dictionary)->bool:
	var new_doc:=document.duplicate(true)
	var n:=1
	var existing:Dictionary={}
	for row:Dictionary in new_doc.regions:existing[row.id]=true
	while existing.has("r%d"%n):n+=1
	var id:="r%d"%n
	var row={"id":id,"cut_id":selected_cut_id(),"condition":R.CONDITIONS[condition.selected],"priority":priority.value,"dwell":dwell.value,"margin":margin.value,"shape":shape}
	new_doc.regions.append(row)
	if not commit(new_doc):return false
	selected_id=id
	refresh()
	feedback("領域 %s 作成 → 固定／追従で画角を設定"%id)
	return true

func remove_region():
	if selected_id.is_empty():return
	var proposed:=document.duplicate(true)
	proposed.regions=proposed.regions.filter(func(row):return row.id!=selected_id)
	if commit(proposed):
		selected_id=""
		refresh()

func cancel_drawing():
	selection_down=false
	dragging=false
	pointer_down=false
	knots.clear()
	if overlay!=null:overlay.queue_redraw()
	update_tools()

func update_tools():
	if mode_strip==null:return
	var has_cut:=cut_select.item_count>0
	var static_available:bool=host.document.data.cuts.any(func(c):return not c.has("motion"))
	register_camera_button.visible=not static_available
	for i in [0,1,2]:mode.set_item_disabled(i,not has_cut)
	if not has_cut:mode.select(3)
	cut_select.disabled=not has_cut
	condition.disabled=not has_cut
	mode_strip.sync();condition_strip.sync()
	close_button.visible=mode.selected==1
	close_button.disabled=mode.selected!=1 or knots.size()<3
	delete_button.disabled=selected_id.is_empty()
	if active:host.map_canvas.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if mode.selected==3 else (Control.CURSOR_DRAG if mode.selected==2 else Control.CURSOR_CROSS)

func close_curve()->bool:
	if mode.selected!=1:
		feedback("ベジェモードで点を指定してください")
		return false
	if create_shape({"kind":"bezier","knots":knots.duplicate(true)}):
		cancel_drawing()
		return true
	return false

func map_input(event:InputEvent)->bool:
	if not active:return false
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		var point:Vector2=host.map_canvas.world_at(event.position)
		if mode.selected==3:
			if event.pressed:click_start=event.position;selection_down=true
			elif selection_down and click_start.distance_to(event.position)<=6.:
				var id:=Hit.pick(point,document.regions,evaluator.polygons,selected_id)
				var index:=0
				for i in document.regions.size():
					if document.regions[i].id==id:index=i+1;break
				select_region(index)
			if not event.pressed:selection_down=false
			return true
		pointer_down=event.pressed
		if mode.selected==2:
			test_point=point;test_valid=true;overlay.queue_redraw()
			return true
		if event.pressed:
			start=point;finish=point;dragging=true
		elif dragging:
			finish=point;dragging=false
			if mode.selected==0:create_shape(R.rectangle(start,finish))
			elif knots.size()<24:knots.append(R.knot(start,finish))
			else:feedback("ベジェ点は24個まで")
		update_tools();overlay.queue_redraw();return true
	if event is InputEventMouseMotion and pointer_down:
		var point:Vector2=host.map_canvas.world_at(event.position)
		if mode.selected==2:test_point=point;test_valid=true
		elif dragging:finish=point
		overlay.queue_redraw();return true
	return false

func reset_test():
	test_valid=false
	last_winner=""
	last_event=""
	for state:Dictionary in evaluator.states.values():
		state.inside=false;state.pending=false;state.age=0.0
	if overlay!=null:overlay.queue_redraw()

func _process(delta:float):
	if not active or not test_valid or mode.selected!=2:return
	var result:=evaluator.step(test_point,minf(delta,.25))
	if not result.ok:return
	if not result.winner_id.is_empty():last_winner=result.winner_id
	if not result.events.is_empty():
		var descriptions:Array[String]=[]
		for item:Dictionary in result.events:descriptions.append(item.id+" "+("入域" if item.event=="enter" else "退出"))
		last_event=", ".join(descriptions)
	feedback("仮player %.1f,%.1f / 判定 %s / 最終 %s%s" % [test_point.x,test_point.y,result.cut_id if not result.cut_id.is_empty() else "なし", last_winner if not last_winner.is_empty() else "なし"," / "+last_event if not last_event.is_empty() else ""])

func save_to(path:String)->String:
	var checked:=R.validate(document,host.document.data)
	if not checked.ok:feedback(checked.error);return checked.error
	if not path.ends_with(".camera-triggers.json"):path+=".camera-triggers.json"
	if FileAccess.file_exists(path):return "既存ファイルは上書きしません"
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f==null:return "保存失敗"
	f.store_string(JSON.stringify(document,"  ",true,true))
	f.flush()
	var err:=f.get_error()
	f.close()
	if err!=OK:return "保存失敗"
	saved_snapshot=JSON.stringify(document)
	feedback("領域案JSON保存")
	return ""

func load_from(path:String)->String:
	var f:=FileAccess.open(path,FileAccess.READ)
	if f==null or f.get_length()>2_000_000:return "読込不可"
	var data:Variant=JSON.parse_string(f.get_as_text())
	var checked:=R.validate(data,host.document.data)
	if not checked.ok:feedback(checked.error);return checked.error
	if not commit(data):return "領域案検査失敗"
	saved_snapshot=JSON.stringify(document)
	selected_id=""
	refresh()
	return ""

func copy_for_ai():
	var checked:=R.validate(document,host.document.data)
	if not checked.ok:feedback(checked.error);return
	if DisplayServer.get_name()!="headless":DisplayServer.clipboard_set(JSON.stringify(document))
	feedback("AI用領域案JSON"+("（headless未コピー）" if DisplayServer.get_name()=="headless" else "をコピー"))
