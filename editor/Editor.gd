extends Control
const Locale = preload("res://editor/Localization.gd")
var language_selector: OptionButton
var editor_font:SystemFont
const Adapter = preload("res://editor/MapAdapter.gd")
const C = preload("res://editor/Candidates.gd")
const Document = preload("res://editor/Document.gd")
const Thumbnails = preload("res://editor/Thumbnails.gd")
const MapCanvas = preload("res://editor/MapCanvas.gd")
var trigger_workspace: Control
var tracking_workspace: Control
var motion_panel: Node
var motion_tab: Control
var adapter: Node3D
var document: RefCounted
var thumbs: Node
var map_view: SubViewport
var map_canvas: TextureRect
var preview: SubViewport
var preview_camera: Camera3D
var preview_image: TextureRect
var preview_hint: Label
var preview_recorder:Node
var character_preview:Node3D
var character_mode:OptionButton
var character_status:Label
var game_visuals=preload("res://editor/GameVisuals.gd").new()
var game_audio:Node
var audio_play:CheckButton
var audio_focused:=false
var visual_play:CheckButton
var visual_weather:OptionButton
var visual_attempted:=false
var candidates: Array = []
var candidate_rows: Array = []
var candidate_list: ItemList
var candidate_badges:Control
var candidate_stick:Control
var live_candidate_row:=-1
var candidate_refresh_age:=-1.0
var candidate_blank: Texture2D
var game_reference_toggle: CheckButton
var game_reference_layer: Control
var game_camera_workspace: Control
var game_camera_tabs: TabContainer
var actor_edit_tab: Control
var actor_mode_toggle: CheckButton
var actor_mode_hint: Label
var actor_add_button: Button
var height_hint:Label
var height_row: HFlowContainer
var advanced_toggle: Button
var advanced_row: HFlowContainer
var copy_button: Button
var timeline: ItemList
var targets: OptionButton
var only_valid: CheckButton
var status: Label
var candidate_summary: Label
var candidate_group: Label
var shared_candidate_shot := ""
var shared_candidate_composition := ""
var candidate_group_pending := false
var add_button: Button
var duration: SpinBox
var play_button: Button
var body: HSplitContainer
var workspace_mode := 1
var region_camera_pending := false
var sequence_controls:Array[Control]=[]
var cut_list_title:Label
var workspace_mode_buttons: Array[Button] = []
var workspace_tool_buttons: Array[Button] = []
var workspace_nav: HFlowContainer
var drawing_tools: VBoxContainer
var focus_toolbar: Control
var actor_choices: HFlowContainer
var key_scroll: ScrollContainer
var details_scroll: ScrollContainer
var selection_area: VBoxContainer
var adopted_area: VBoxContainer
var cut_bar: HFlowContainer
var selected_lists: HBoxContainer
var empty_timeline_hint: Label
var candidate_search: LineEdit
var key_strip: HBoxContainer
var key_strip_signature := ""
var actor_tools: Control
var search_refreshing := false
var selected_candidate := -1
var selected_cut := -1
var playing := false
var play_index := 0
var remaining := 0.0
var updating := false
var save_dialog: FileDialog
var load_dialog: FileDialog
var confirmation: ConfirmationDialog
var pending_action: Callable
var export_menu: MenuButton
var map_help: Label
var saved_snapshot := ""
const Composition = preload("res://editor/Composition.gd")
const Presets = preload("res://editor/CompositionPresets.gd")
const ActorLayout = preload("res://editor/ActorLayout.gd")
var actors: Node3D
var selected_actor := ""
var working_cut: Dictionary = {}
var base_cut: Dictionary = {}
var original_cut: Dictionary = {}
var preview_overlay: Control
const VisualCompositionPicker=preload("res://editor/CompositionPicker.gd")
const ToolGlyphs=preload("res://editor/ToolGlyphs.gd")
var composition: VisualCompositionPicker
var eye_lock: CheckButton
var yaw_control: SpinBox
var pitch_control: SpinBox
var fov_control: SpinBox
var actor_color: ColorPickerButton
var actor_height: SpinBox
var actor_profile: OptionButton
var actor_height_preset: OptionButton
const ACTOR_HEIGHT_PRESETS := [1.20,1.45,1.55,1.65,1.75,1.85,1.95]
var actor_elevation: SpinBox
var overlap_label: Label
var export_dialog: FileDialog
var export_thread: Thread
var export_output: Array = []
var export_destination := ""
var actor_refresh_age := -1.0
var renderer_warmup_ms := 0


func _ready() -> void:
	Locale.install()
	# Root does not draw the map. Only map snapshot, selected preview and one thumbnail do.
	get_viewport().disable_3d = true
	# The game uses a fixed integer-scaled viewport; the editor follows window pixels.
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_window().content_scale_size = Vector2i.ZERO
	if DisplayServer.get_name() != "headless":
		get_window().min_size = Vector2i(700, 650)
		get_window().size = Vector2i(1180, 850)
	var base_theme := Theme.new()
	editor_font = Locale.font_for(Locale.current)
	base_theme.default_font = editor_font
	base_theme.default_font_size = 15 if Locale.current=="ja" else 13
	theme = base_theme
	var loading := Label.new()
	loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	loading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	loading.text = "実マップを読み込んでいます…"
	add_child(loading)
	await get_tree().process_frame
	var background := ColorRect.new()
	background.color = Color("172129")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	move_child(loading, -1)
	adapter = Adapter.new()
	adapter.name = "MapAdapter"
	add_child(adapter)
	adapter.build_progress.connect(func(done: int, total: int): loading.text = "実マップの遮蔽形状を準備中… %d / %d" % [done, total])
	await adapter.build()
	document = Document.new(adapter.MAP_ID, adapter.revision)
	saved_snapshot = JSON.stringify(document.data)
	thumbs = Thumbnails.new()
	add_child(thumbs)
	thumbs.configure(adapter.get_world_3d(), adapter.revision)
	thumbs.ready_image.connect(thumbnail_ready)
	actors = ActorLayout.new()
	add_child(actors)
	actors.bind_adapter(adapter)
	build_ui()
	Locale.protect_dialogs(self)
	character_preview=preload("res://editor/PreviewCharacter.gd").new()
	add_child(character_preview)
	var visual_cameras:Array[Camera3D]=[map_view.get_camera_3d(),thumbs.camera,preview_camera,tracking_workspace.camera,game_camera_workspace.sample_camera]
	character_preview.bind(actors,visual_cameras,adapter,game_camera_workspace.sample_camera)
	loading.text = "初回描画を準備中…"
	loading.z_index = 100
	loading.mouse_filter = Control.MOUSE_FILTER_STOP
	move_child(loading,-1)
	await get_tree().physics_frame
	await get_tree().physics_frame
	await prewarm_render()
	loading.queue_free()
	actors.changed.connect(actors_changed)
	map_canvas.update_view()
	message("俯瞰図をクリックして焦点、ドラッグして視線方向を指定")
	if thumbs.unavailable:
		preview_hint.text = "描画不可: headless ドライバー（形状判定のみ利用可能）"

## Prime exact render targets and transient silhouette before enabling editor input.
## The map adapter supplies the verified support position. No project/document/cache
## record is created; the actual first user actor retains a1 and the default palette.
func prewarm_render() -> void:
	if thumbs.unavailable: return
	var started := Time.get_ticks_usec()
	var flat := Vector2(0.54,29.45)
	var target: Dictionary = adapter.target_at(flat)
	var support: Dictionary = adapter.ground_at(flat)
	if not target.get("ok", false) or not support.get("ok", false): return
	var candidate: Dictionary = {}
	for row: Dictionary in C.generate(adapter, {"id":"warmup","point":C.array3(target.point),"direction":[0,-1]}):
		if row.ok:
			candidate = row
			break
	if candidate.is_empty(): return
	actors.prepare_render_probe(support.point)
	Thumbnails.apply(preview_camera,candidate)
	Thumbnails.apply(thumbs.camera,candidate)
	preview.render_target_update_mode = SubViewport.UPDATE_ONCE
	thumbs.viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	# Warm real thumbnail texture transfer while loading, not while clicking.
	var discarded: Image = thumbs.viewport.get_texture().get_image()
	discarded = null
	actors.release_render_probe()
	preview.render_target_update_mode = SubViewport.UPDATE_DISABLED
	thumbs.viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	renderer_warmup_ms = int((Time.get_ticks_usec()-started)/1000)

func label(text_value: String, parent: Node) -> Label:
	var item := Label.new()
	item.text = text_value
	parent.add_child(item)
	return item

func button(text_value: String, callback: Callable, parent: Node) -> Button:
	var item := Button.new()
	item.text = text_value
	item.pressed.connect(callback)
	parent.add_child(item)
	return item

func build_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)
	var toolbar := HFlowContainer.new()
	root.add_child(toolbar)
	var title := label("カメラカット", toolbar)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text=true
	title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	button("カット新規", func(): confirm_scene_switch(reset_document), toolbar).tooltip_text = "新規カット文書。関連する切替領域・追従案は閉じます。"
	button("カット読込", func(): confirm_scene_switch(func(): load_dialog.popup_centered(Vector2i(700, 450))), toolbar).tooltip_text = "カットJSONを読込。関連する領域・追従案は別途読み込みます。"
	export_menu = MenuButton.new()
	export_menu.text = "出力…"
	export_menu.tooltip_text = "静止カットの演出用出力、ゲーム内カメラの出力、動画保存の違い"
	toolbar.add_child(export_menu)
	var menu := export_menu.get_popup()
	menu.add_item("静止カット（演出用JSON）", 0)
	menu.add_item("ゲーム内カメラ（領域・追従）", 1)
	menu.add_separator()
	menu.add_item("動画保存の方法", 2)
	menu.about_to_popup.connect(refresh_export_menu)
	menu.id_pressed.connect(choose_export)
	button("カット文書保存", func(): save_dialog.popup_centered(Vector2i(700, 450)), toolbar).tooltip_text = "カット・注視点・仮人物をJSON保存。切替領域タブの「領域保存」、追従タブの「追従保存」は別ファイルです。"
	language_selector=OptionButton.new()
	language_selector.tooltip_text="表示言語"
	language_selector.fit_to_longest_item=false
	language_selector.name="LanguageSelector"
	for i in Locale.NAMES.size():language_selector.add_item(Locale.NAMES[i],i)
	language_selector.select(Locale.LOCALES.find(Locale.current))
	language_selector.item_selected.connect(change_language)
	toolbar.add_child(language_selector)
	body = HSplitContainer.new()
	body.add_theme_constant_override("separation", 12)
	var divider := StyleBoxFlat.new()
	divider.bg_color = Color("35434e")
	body.add_theme_stylebox_override("split_bar_background", divider)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(left)
	var modes := HBoxContainer.new()
	left.add_child(modes)
	for caption in ["ゲーム内領域", "画角動線"]:
		var b := Button.new()
		b.text = caption
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ToolGlyphs.style_toggle(b)
		var index := workspace_mode_buttons.size()
		b.pressed.connect(func(): set_workspace_mode(index))
		workspace_mode_buttons.append(b)
		modes.add_child(b)
	workspace_nav = HFlowContainer.new()
	left.add_child(workspace_nav)
	drawing_tools = VBoxContainer.new()
	left.add_child(drawing_tools)
	var map_toolbar := HFlowContainer.new()
	focus_toolbar = map_toolbar
	left.add_child(map_toolbar)
	targets = OptionButton.new()
	targets.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	targets.item_selected.connect(func(index: int): select_target(document.data.targets[index].id))
	map_toolbar.add_child(targets)
	button("点を削除", confirm_remove_target, map_toolbar)
	map_view = SubViewport.new()
	map_view.world_3d = adapter.get_world_3d()
	map_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(map_view)
	var map_camera := Camera3D.new()
	map_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	map_camera.far = 500
	map_camera.current = true
	map_view.add_child(map_camera)
	map_canvas = MapCanvas.new()
	map_canvas.camera = map_camera
	map_canvas.texture = map_view.get_texture()
	map_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_canvas.marked.connect(mark_target)
	map_canvas.focused.connect(mark_focus_target)
	map_canvas.target_selected.connect(select_target)
	map_canvas.view_changed.connect(func():
		if not thumbs.unavailable: map_view.render_target_update_mode = SubViewport.UPDATE_ONCE)
	left.add_child(map_canvas)
	game_reference_toggle = CheckButton.new()
	game_reference_toggle.text = "既存カメラ"
	game_reference_toggle.tooltip_text = "実線=入域 / 破線=維持 / 緑=階段補間 / 白=初期基準（追従前）"
	map_toolbar.add_child(game_reference_toggle)
	game_reference_layer = preload("res://editor/GameCameraLayer.gd").new()
	map_canvas.add_child(game_reference_layer)
	game_reference_layer.configure(map_canvas, {})
	game_reference_layer.hide()
	game_reference_toggle.toggled.connect(toggle_game_reference)
	map_canvas.actor_place.connect(place_actor_with_focus)
	map_canvas.actor_direction.connect(place_actor_with_direction)
	map_canvas.actor_select.connect(select_actor)
	map_canvas.actor_move.connect(func(id: String, flat: Vector2):
		if not actors.move_actor(id, flat): message("移動先の地面を確認できません"))
	selection_area = VBoxContainer.new()
	selection_area.add_theme_constant_override("separation", 3)
	left.add_child(selection_area)
	actor_choices = HFlowContainer.new()
	selection_area.add_child(actor_choices)
	actor_choices.hide()
	key_scroll = ScrollContainer.new()
	key_scroll.custom_minimum_size.y = 48
	key_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	selection_area.add_child(key_scroll)
	key_strip = HBoxContainer.new()
	key_scroll.add_child(key_strip)
	key_scroll.hide()
	adopted_area = VBoxContainer.new()
	selection_area.add_child(adopted_area)
	details_scroll = ScrollContainer.new()
	details_scroll.size_flags_vertical = Control.SIZE_FILL
	details_scroll.custom_minimum_size.y = 150
	details_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	details_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	details_scroll.follow_focus = true
	left.add_child(details_scroll)
	build_edit_controls(details_scroll)
	# Motion controls belong to a dedicated tab, so the map remains usable
	# even on narrow windows and long key sequences can scroll.
	motion_tab = ScrollContainer.new()
	motion_tab.name = "動線"
	motion_tab.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# The motion editor is a clipped, vertical workspace; horizontal rows wrap.
	motion_tab.clip_contents = true
	motion_tab.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	motion_tab.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	motion_tab.follow_focus = true
	game_camera_tabs.add_child(motion_tab)
	var motion_holder := VBoxContainer.new()
	motion_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	motion_tab.add_child(motion_holder)
	map_help = label("クリック: 焦点のみ　ドラッグ: 視線方向　ホイール: 拡大　右ドラッグ: 移動", left)
	map_help.add_theme_font_size_override("font_size", 12)
	map_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.move_child(map_help, map_canvas.get_index()+1)
	game_camera_tabs.tab_changed.connect(func(_index: int):
		if status != null: message("")
		update_map_help()
		resize_motion_workspace.call_deferred())
	var right_shell := VBoxContainer.new()
	right_shell.custom_minimum_size.x = 280
	right_shell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_shell.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(right_shell)
	var right_scroll := ScrollContainer.new()
	right_scroll.name = "RightPaneScroll"
	right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	right_scroll.follow_focus = true
	right_shell.add_child(right_scroll)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_scroll.add_child(right)
	preview = SubViewport.new()
	preview.size = Vector2i(640, 360)
	preview.world_3d = adapter.get_world_3d()
	preview.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(preview)
	preview_camera = Camera3D.new()
	preview_camera.near = 0.15
	preview_camera.far = 2000
	preview_camera.current = true
	preview.add_child(preview_camera)
	var aspect := AspectRatioContainer.new()
	aspect.ratio = 16.0 / 9.0
	aspect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	aspect.stretch_mode = AspectRatioContainer.STRETCH_FIT
	right.add_child(aspect)
	preview_image = TextureRect.new()
	preview_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview_image.texture = preview.get_texture()
	preview_image.visible = false
	aspect.add_child(preview_image)
	preview_overlay = preload("res://editor/PreviewOverlay.gd").new()
	preview_overlay.camera = preview_camera
	preview_overlay.actors = actors
	preview_image.add_child(preview_overlay)
	motion_panel = preload("res://editor/MotionPanel.gd").new()
	add_child(motion_panel)
	motion_panel.setup(self,motion_holder)
	game_camera_tabs.tab_changed.connect(func(index: int):
		if game_camera_tabs.get_tab_control(index) != motion_tab:
			motion_panel.stop(true)
			motion_panel.mode.select(0)
			motion_panel.key_mode.set_pressed_no_signal(false)
			motion_panel.drawing = false
			motion_panel.cancel_key_stick()
		motion_panel.update_key_note()
	)
	preview_hint = label("候補を選ぶと実マップのプレビューを表示", right)
	var preview_bar := HFlowContainer.new()
	right.add_child(preview_bar)
	preview_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	copy_button = button("AI用にコピー", copy_current_for_ai, preview_bar)
	copy_button.disabled = true
	copy_button.tooltip_text = "選択したカメラ・注視点・仮人物の現在のJSONをコピー"
	preview_recorder=preload("res://editor/PreviewRecorder.gd").new()
	add_child(preview_recorder)
	preview_recorder.configure(self,preview_bar)
	motion_panel.bind_preview_speed(right)
	var visual_row:=HFlowContainer.new()
	right.add_child(visual_row)
	visual_play=CheckButton.new()
	visual_play.text="ゲーム演出再生"
	visual_play.button_pressed=true
	visual_play.tooltip_text="実ゲームの波・泡・濡れ砂・海と空を再生。OFFは現在の演出を一時停止（地形判定は不変）"
	visual_row.add_child(visual_play)
	visual_weather=OptionButton.new()
	for caption in game_visuals.LABELS:visual_weather.add_item(caption)
	visual_weather.tooltip_text="実ゲームの時刻・天候プリセット（即時切替）。サムネイルは取得時の静止画"
	visual_weather.item_selected.connect(func(i:int):
		game_visuals.select_preset(i)
		var source:=preview_capture_source()
		if source!=null and source.render_target_update_mode==SubViewport.UPDATE_DISABLED:source.render_target_update_mode=SubViewport.UPDATE_ONCE
	)
	visual_row.add_child(visual_weather)
	game_audio=preload("res://editor/GameAudio.gd").new()
	add_child(game_audio)
	audio_focused=get_window().has_focus()
	audio_play=CheckButton.new()
	audio_play.text="ゲーム音"
	audio_play.button_pressed=false
	audio_play.tooltip_text="BGMと波音（元ゲームの距離・音量調整）。OFFで停止。フォーカスを失うと一時停止。MP4は無音。"
	visual_row.add_child(audio_play)
	audio_play.toggled.connect(set_game_audio)
	if thumbs.unavailable:
		visual_play.disabled=true
		visual_weather.disabled=true
	var character_row:=HFlowContainer.new()
	right.add_child(character_row)
	character_mode=OptionButton.new()
	character_mode.add_item("色影")
	character_mode.add_item("実キャラクター")
	character_mode.tooltip_text="選択中の仮人物1体（追従中は試験人物）を実ゲームの主人公で再現。場面データは変更しません。"
	character_mode.item_selected.connect(select_character_mode)
	character_row.add_child(character_mode)
	character_status=label("配置・構図は色影の設計値",character_row)
	character_status.add_theme_font_size_override("font_size",12)
	character_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	character_status.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if thumbs.unavailable:character_mode.disabled=true
	candidate_search = LineEdit.new()
	candidate_search.placeholder_text = "候補を検索（画角・構図・人数）"
	candidate_search.clear_button_enabled = true
	candidate_search.text_changed.connect(func(_t: String): filter_candidate_tiles())
	right.add_child(candidate_search)
	var candidate_bar := HFlowContainer.new()
	right.add_child(candidate_bar)
	candidate_summary = label("注視点を指定してください", candidate_bar)
	candidate_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	candidate_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	only_valid = CheckButton.new()
	only_valid.text = "棄却も表示"
	only_valid.toggled.connect(func(_on: bool): rebuild_candidates())
	candidate_bar.add_child(only_valid)
	candidate_group = label("", right)
	candidate_group.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	candidate_group.hide()
	candidate_list = ItemList.new()
	candidate_list.custom_minimum_size.y = 145
	candidate_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	candidate_list.icon_mode = ItemList.ICON_MODE_TOP
	candidate_list.max_columns = 2
	candidate_list.same_column_width = true
	candidate_list.fixed_column_width = 120
	candidate_list.fixed_icon_size = Vector2i(112, 63)
	candidate_list.max_text_lines = 1
	candidate_list.add_theme_font_size_override("font_size", 13)
	candidate_list.add_theme_constant_override("h_separation", 6)
	candidate_list.add_theme_constant_override("v_separation", 6)
	candidate_list.add_theme_constant_override("icon_margin", 3)
	var empty_image := Image.create(16, 9, false, Image.FORMAT_RGB8)
	empty_image.fill(Color("24333d"))
	candidate_blank = ImageTexture.create_from_image(empty_image)
	candidate_list.resized.connect(update_candidate_tiles)
	candidate_list.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	candidate_list.item_selected.connect(choose_candidate)
	candidate_list.item_activated.connect(func(index: int): choose_candidate(index); adopt_selected())
	right.add_child(candidate_list)
	candidate_badges = preload("res://editor/CandidateBadges.gd").new()
	candidate_list.add_child(candidate_badges)
	candidate_badges.configure(self,candidate_list)
	candidate_stick=preload("res://editor/CandidateStick.gd").new()
	candidate_badges.add_child(candidate_stick)
	candidate_stick.configure(self,candidate_badges)
	add_button = button("＋ 選択画角を採用", adopt_selected, right_shell)
	add_button.disabled = true
	game_camera_workspace.bind(self, game_camera_tabs, aspect)
	trigger_workspace = preload("res://editor/TriggerRegionWorkspace.gd").new()
	trigger_workspace.name = "切替領域"
	game_camera_tabs.add_child(trigger_workspace)
	trigger_workspace.bind(self, game_camera_tabs)
	map_canvas.trigger_regions = trigger_workspace
	tracking_workspace = preload("res://editor/TrackingWorkspace.gd").new()
	tracking_workspace.name = "追従"
	game_camera_tabs.add_child(tracking_workspace)
	tracking_workspace.bind(self, game_camera_tabs, aspect)
	map_canvas.tracking = tracking_workspace
	game_camera_tabs.tab_changed.connect(func(_index: int): sync_actor_map_mode())
	empty_timeline_hint = label("カット未登録", adopted_area)
	cut_bar = HFlowContainer.new()
	adopted_area.add_child(cut_bar)
	cut_list_title=label("カット順", cut_bar)
	var move_up:=button("↑", func(): reorder(-1), cut_bar);move_up.tooltip_text="選択カットを前へ"
	var move_down:=button("↓", func(): reorder(1), cut_bar);move_down.tooltip_text="選択カットを後へ"
	sequence_controls.append_array([move_up,move_down])
	button("削除", remove_cut, cut_bar)
	sequence_controls.append(label("尺（秒）", cut_bar))
	duration = SpinBox.new()
	duration.min_value = 0.1
	duration.max_value = 600
	duration.step = 0.1
	duration.value = 2
	duration.editable = false
	duration.value_changed.connect(change_duration)
	cut_bar.add_child(duration)
	sequence_controls.append(duration)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cut_bar.add_child(spacer)
	play_button = button("▶ 再生", toggle_playback, cut_bar)
	sequence_controls.append(play_button)
	timeline = ItemList.new()
	timeline.custom_minimum_size.y = 86
	timeline.item_selected.connect(select_cut)
	timeline.icon_mode = ItemList.ICON_MODE_LEFT
	timeline.fixed_icon_size = Vector2i(56,32)
	adopted_area.add_child(timeline)
	# Both selected-object lists belong to the left pane. Share one bounded
	# row so the key strip cannot steal vertical map space on its first key.
	selected_lists=HBoxContainer.new()
	adopted_area.add_child(selected_lists)
	timeline.reparent(selected_lists)
	timeline.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	key_scroll.reparent(selected_lists)
	key_scroll.custom_minimum_size=Vector2(110,44)
	key_scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	update_timeline_visibility()
	# Reuse the existing tools above the map; never duplicate their signals/state.
	motion_panel.mode.reparent(drawing_tools)
	trigger_workspace.mode_strip.reparent(drawing_tools)
	tracking_workspace.tool_strip.reparent(drawing_tools)
	actor_tools.reparent(drawing_tools)
	trigger_workspace.condition_strip.reparent(selection_area)
	tracking_workspace.position_strip.get_parent().get_parent().reparent(selection_area)
	for i in game_camera_tabs.get_tab_count():
		var b := Button.new()
		b.text = ["焦点・構図","人物（色影）","既存カメラ","動線","領域","固定／追従"][i]
		b.toggle_mode = true
		ToolGlyphs.style_toggle(b)
		b.pressed.connect(func(): game_camera_tabs.current_tab = i)
		workspace_tool_buttons.append(b)
		workspace_nav.add_child(b)
	game_camera_tabs.tabs_visible = false
	game_camera_tabs.tab_changed.connect(func(_i:int): sync_workspace_tools())
	set_workspace_mode(1)
	status = label("", root)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_font_size_override("font_size", 13)
	status.custom_minimum_size.y = 17
	save_dialog = FileDialog.new()
	save_dialog.access = FileDialog.ACCESS_FILESYSTEM
	save_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	save_dialog.filters = PackedStringArray(["*.json ; カット JSON"])
	save_dialog.current_dir = ProjectSettings.globalize_path("res://")
	save_dialog.current_file = "cuts.json"
	save_dialog.file_selected.connect(save_to)
	add_child(save_dialog)
	load_dialog = FileDialog.new()
	load_dialog.access = FileDialog.ACCESS_FILESYSTEM
	load_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	load_dialog.filters = save_dialog.filters
	load_dialog.current_dir = save_dialog.current_dir
	load_dialog.file_selected.connect(load_from)
	add_child(load_dialog)
	confirmation = ConfirmationDialog.new()
	confirmation.title = "変更の確認"
	confirmation.ok_button_text = "続行"
	confirmation.cancel_button_text = "キャンセル"
	confirmation.confirmed.connect(func():
		var action := pending_action
		pending_action = Callable()
		# Let the confirmation close before another exclusive picker appears.
		if action.is_valid(): action.call_deferred())
	confirmation.canceled.connect(func(): pending_action = Callable())
	add_child(confirmation)
	get_tree().auto_accept_quit = false
	export_dialog = FileDialog.new()
	export_dialog.access = FileDialog.ACCESS_FILESYSTEM
	export_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	export_dialog.current_dir = ProjectSettings.globalize_path("res://")
	export_dialog.dir_selected.connect(export_to_game)
	add_child(export_dialog)
	resized.connect(responsive)
	responsive()
	refresh_targets()

# Existing game camera rules are a separate read-only layer, not editor cuts.
func toggle_game_reference(on: bool) -> void:
	if not on:
		game_reference_layer.hide()
		return
	var importer = preload("res://editor/GameCameraImport.gd")
	var ref_data: Dictionary = importer.load_reference()
	var source_root := OS.get_environment("CUT_EDITOR_GAME_SOURCE")
	var original_verified := false
	if ref_data.get("ok", false) and DirAccess.dir_exists_absolute(source_root):
		var original: Dictionary = importer.load_reference(source_root)
		original_verified = importer.compatible_legacy(ref_data,original)
		if original_verified:
			ref_data=original
		else:
			ref_data = {"ok":false,"error":"現行ゲームとエディタの参照版が一致しません。再取り込みが必要です。"}
	if not ref_data.get("ok", false):
		game_reference_toggle.set_pressed_no_signal(false)
		game_reference_layer.set_reference({})
		game_reference_layer.hide()
		if game_camera_workspace != null: game_camera_workspace.reject_reference(ref_data.get("error", "既存カメラを確認できません"))
		message(ref_data.get("error", "既存カメラを確認できません"))
		return
	game_reference_layer.set_reference(ref_data)
	game_reference_layer.show()
	if game_camera_workspace != null: game_camera_workspace.accept_reference(ref_data)
	message("既存カメラ条件: 実線=入域、破線=維持" if original_verified else "既存カメラ条件: 作業コピーの版のみ確認済み")

func change_language(index:int)->void:
	if index<0 or index>=Locale.LOCALES.size():return
	Locale.set_language(Locale.LOCALES[index])
	editor_font=Locale.font_for(Locale.current)
	theme.default_font=editor_font
	theme.default_font_size=15 if Locale.current=="ja" else 13
	responsive()
	if motion_panel!=null:motion_panel.refresh_workflow()
	redraw_localized(self)

func redraw_localized(node:Node)->void:
	if node is CanvasItem:node.queue_redraw()
	for child in node.get_children():redraw_localized(child)

func update_candidate_tiles() -> void:
	if candidate_list == null or candidate_list.size.x < 20:
		return
	# Reserve room for the scrollbar and theme margins to avoid an accidental wrap.
	var available := maxi(1, floori(candidate_list.size.x) - 34)
	var columns := 3 if available >= 420 else 2
	var tile_width := maxi(64, floori(float(available - (columns - 1) * 6) / columns))
	var icon_width := mini(176, maxi(48, tile_width - 10))
	candidate_list.max_columns = columns
	candidate_list.fixed_column_width = tile_width
	candidate_list.fixed_icon_size = Vector2i(icon_width, roundi(icon_width * 9.0 / 16.0))
	if candidate_badges != null: candidate_badges.queue_redraw()

func responsive() -> void:
	if body != null:
		var desired_font_size:=15 if Locale.current=="ja" else (12 if size.x<850 else 13)
		if theme.default_font_size!=desired_font_size:theme.default_font_size=desired_font_size
		if map_canvas!=null:map_canvas.custom_minimum_size.y=140 if Locale.current!="ja" and size.y<720 else 170
		# A stacked map + preview + candidates cannot fit a 650px window.
		# Keep both work areas visible, reduce list minimums and wrap hints instead.
		if candidate_list != null:
			candidate_list.custom_minimum_size.y = 110 if size.x < 900 else 145
			update_candidate_tiles()
		if timeline != null:
			timeline.custom_minimum_size.y = 44 if size.x < 900 or size.y < 720 else 86
	resize_motion_workspace.call_deferred()

func resize_motion_workspace() -> void:
	if game_camera_tabs == null or details_scroll == null: return
	var motion_now := game_camera_tabs.get_current_tab_control() == motion_tab
	# The motion tool strip, selected timeline, and stable footer need a
	# compact map at low heights. Other workspaces retain the 170px map.
	if map_canvas != null:
		map_canvas.custom_minimum_size.y = 130 if motion_now and size.y < 720 else (140 if Locale.current != "ja" and size.y < 720 else 170)
	var desired := 112.0 if not motion_now and Locale.current!="ja" and size.y<720 else 150.0
	if size.y >= 800: desired = 192.0 if motion_now else 172.0
	details_scroll.custom_minimum_size.y = desired
	# Motion owns its vertical scrollbar; avoid two competing focus-scroll handlers.
	details_scroll.follow_focus = not motion_now
	details_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED if motion_now else ScrollContainer.SCROLL_MODE_AUTO
	game_camera_tabs.custom_minimum_size.y = desired - 6.0

func begin_region_camera() -> void:
	if motion_panel!=null and motion_panel.has_draft():
		message("動線の下書きを適用または取消してから画角を登録");return
	region_camera_pending=true
	workspace_mode=0
	game_camera_tabs.current_tab=0
	sync_workspace_tools()
	update_map_help()
	message("画角登録：地図で焦点を指定 → 候補を選ぶ → 採用")

func set_workspace_mode(index: int) -> void:
	var previous:=workspace_mode
	if previous != index and status != null: message("")
	workspace_mode = index
	if game_camera_tabs == null: return
	var current := game_camera_tabs.current_tab
	if index==0 and previous!=0:
		# Explicit gameplay entry lands at region authoring, except a user-
		# initiated camera registration which is already in progress.
		game_camera_tabs.current_tab=0 if region_camera_pending else trigger_workspace.get_index()
		if not region_camera_pending:
			trigger_workspace.mode.select(3);trigger_workspace.update_tools()
			if status!=null:message("画角を登録してから領域を作成" if document.data.cuts.is_empty() else "領域を選択、または矩形で追加")
	elif (index == 0 and current == motion_tab.get_index()) or (index == 1 and current in [game_camera_workspace.get_index(), trigger_workspace.get_index(), tracking_workspace.get_index()]):
		game_camera_tabs.current_tab = 0
	sync_workspace_tools()
	update_map_help()

func sync_workspace_tools() -> void:
	if workspace_tool_buttons.is_empty(): return
	var current := game_camera_tabs.current_tab
	if current == motion_tab.get_index(): workspace_mode = 1
	elif current in [game_camera_workspace.get_index(), trigger_workspace.get_index(), tracking_workspace.get_index()]: workspace_mode = 0
	for i in workspace_mode_buttons.size(): workspace_mode_buttons[i].set_pressed_no_signal(i == workspace_mode)
	for i in workspace_tool_buttons.size():
		var b := workspace_tool_buttons[i]
		b.visible = not game_camera_tabs.is_tab_hidden(i) and (i in [0,1] or (workspace_mode == 0 and i in [2,4,5]) or (workspace_mode == 1 and i == 3))
		b.disabled = game_camera_tabs.is_tab_disabled(i)
		b.set_pressed_no_signal(i == current)
		if i==1:b.icon=ToolGlyphs.tool("person",i==current)
	motion_panel.mode.visible = current == motion_tab.get_index()
	trigger_workspace.mode_strip.visible = current == trigger_workspace.get_index()
	tracking_workspace.tool_strip.visible = current == tracking_workspace.get_index()
	actor_tools.visible = current == actor_edit_tab.get_index()
	drawing_tools.visible = actor_tools.visible or motion_panel.mode.visible or trigger_workspace.mode_strip.visible or tracking_workspace.tool_strip.visible
	focus_toolbar.visible = current == 0 or current == game_camera_workspace.get_index()
	adopted_area.visible = current in [0,motion_tab.get_index()]
	for control in sequence_controls:control.visible=workspace_mode==1
	cut_list_title.text="カット順" if workspace_mode==1 else "登録画角"
	update_timeline_visibility()
	add_button.text="＋ 画角登録して領域へ" if workspace_mode==0 and region_camera_pending and current==0 else "＋ 選択画角を採用"
	refresh_cut_labels()
	actor_choices.visible = current == actor_edit_tab.get_index()
	trigger_workspace.condition_strip.visible = current == trigger_workspace.get_index() and not document.data.cuts.is_empty()
	tracking_workspace.position_strip.get_parent().get_parent().visible = current == tracking_workspace.get_index()
	refresh_actor_choices()
	refresh_key_strip()
	resize_motion_workspace.call_deferred()

func refresh_key_strip() -> void:
	if key_strip == null or motion_panel == null: return
	var keys: Array = motion_panel.shown_keys()
	var visible_now: bool = game_camera_tabs.get_current_tab_control() == motion_tab and (motion_panel.has_draft() or not keys.is_empty())
	key_scroll.visible = visible_now
	update_timeline_visibility()
	if not visible_now: return
	var signature := JSON.stringify(keys)
	if signature == key_strip_signature: return
	key_strip_signature = signature
	for node in key_strip.get_children():
		key_strip.remove_child(node);node.queue_free()
	if keys.is_empty():label("選択した画角が順に並びます",key_strip)
	for i in keys.size():
		var key: Dictionary = keys[i]
		var name := "画角"
		if key.has("id"):
			for row in candidate_rows:
				if row.candidate.id == key.id: name = str(row.get("shot",name)); break
		var b := Button.new()
		b.text = name
		b.set_meta("motion_key_order",i+1)
		var tex:Texture2D = candidate_blank
		var cache_key := ""
		for row in candidate_rows:
			if row.candidate.id == key.get("id",""):
				cache_key = row.key
				tex = thumbs.cache.get(cache_key,candidate_blank)
				break
		b.icon = tex
		b.add_theme_constant_override("icon_max_width",70)
		b.set_meta("thumb_key",cache_key)
		b.pressed.connect(func():
			for row in candidate_rows.size():
				if candidate_rows[row].candidate.id == key.id: choose_candidate(row); return)
		key_strip.add_child(b)
		preload("res://editor/ContextBadge.gd").new().attach_to_key(b,i+1)

func refresh_actor_choices() -> void:
	if actor_choices == null or not actor_choices.visible or document == null: return
	for n in actor_choices.get_children(): actor_choices.remove_child(n); n.queue_free()
	for actor in document.data.actors:
		var b := Button.new()
		var id: String = actor.id
		var im := Image.create(18,18,false,Image.FORMAT_RGBA8)
		im.fill(Color.TRANSPARENT)
		for x in 18:
			for y in 18:
				if Vector2(x-8.5,y-8.5).length() <= 8.0: im.set_pixel(x,y,Color(actor.color))
		b.icon = ImageTexture.create_from_image(im)
		b.text = "%s  %dcm" % [id, roundi(float(actor.height)*100)]
		b.toggle_mode = true
		ToolGlyphs.style_toggle(b)
		b.set_pressed_no_signal(id==selected_actor)
		b.pressed.connect(func(): select_actor(id))
		actor_choices.add_child(b)

func update_map_help() -> void:
	if map_help == null or game_camera_tabs == null: return
	var tab := game_camera_tabs.get_tab_control(game_camera_tabs.current_tab)
	var instructions := {
		"構図": "クリック: 焦点のみ　ドラッグ: 視線方向　ホイール: 拡大　右ドラッグ: 移動",
		"仮人物": "配置・移動を有効にして地図をクリックまたはドラッグ",
		"既存カメラ編集": "既存カメラの条件を選択し、変更案をプレビュー",
		"動線": "ペンで描く → 画角2件以上 → 適用・再生",
		"切替領域": "静止カットを先に採用 → カットを選択 →「矩形」で地図をドラッグ →「内側」",
		"追従": "領域を選択 → 固定／追従（基準点を地図で指定）→ 設定 → 試す"
	}
	map_help.text = instructions.get(String(tab.name), instructions["構図"]) if tab != null else instructions["構図"]
	if tab==trigger_workspace:
		map_help.text="「画角を登録」から静止画角を作る" if not document.data.cuts.any(func(c):return not c.has("motion")) else "矩形を選び地図をドラッグ → 固定／追従"
	if workspace_mode==0 and region_camera_pending and tab==game_camera_tabs.get_tab_control(0):
		map_help.text="地図で焦点指定 → 候補選択 → 画角登録して領域へ"

func workspace_busy_reason() -> String:
	if tracking_workspace != null and tracking_workspace.gameplay_busy: return "ゲーム内カメラの出力中"
	if export_thread != null: return "静止カットの出力中"
	if preview_recorder != null and preview_recorder.state != preview_recorder.State.IDLE: return "録画・動画保存中"
	return ""

func confirm_scene_switch(action: Callable) -> void:
	var busy_reason := workspace_busy_reason()
	if not busy_reason.is_empty(): message(busy_reason + "です。完了してから操作してください。"); return
	var names: Array[String] = []
	if JSON.stringify(document.data) != saved_snapshot: names.append("カット")
	if motion_panel!=null and motion_panel.has_draft():names.append("動線下書き")
	if trigger_workspace != null and trigger_workspace.dirty(): names.append("切替領域案")
	if tracking_workspace != null and tracking_workspace.dirty(): names.append("追従案")
	var dependent: bool = (trigger_workspace != null and not trigger_workspace.document.regions.is_empty()) or (tracking_workspace != null and not tracking_workspace.doc.rules.is_empty())
	if names.is_empty() and not dependent: action.call(); return
	stop_playback()
	pending_action = action
	var text := "現在のカット文書を閉じます。"
	if not names.is_empty(): text += "\n未保存: " + "、".join(names) + "。続行すると破棄します。"
	if dependent: text += "\n関連する切替領域・追従案も閉じます。保存済みファイルは残ります。"
	confirmation.dialog_text = text
	confirmation.popup_centered(Vector2i(480, 185))

func static_export_reason() -> String:
	if motion_panel!=null and motion_panel.has_draft():return "動線下書きを適用または取消"
	var busy_reason := workspace_busy_reason()
	if not busy_reason.is_empty(): return busy_reason
	if OS.get_name() == "Web": return "ローカル環境が必要"
	if document.data.cuts.is_empty(): return "カット未登録"
	for cut: Dictionary in document.data.cuts:
		if cut.has("motion"): return "動線付きカットは動画録画を使用"
	return ""

func refresh_export_menu() -> void:
	if export_menu == null: return
	var menu := export_menu.get_popup()
	var reasons := [static_export_reason(), tracking_workspace.gameplay_export_reason() if tracking_workspace != null else "領域案未設定"]
	var labels := ["静止カット（演出用JSON）", "ゲーム内カメラ（領域・追従）"]
	for i in 2:
		var reason: String = reasons[i]
		menu.set_item_disabled(i, not reason.is_empty() and not (i==1 and tracking_workspace!=null and tracking_workspace.can_review_export()))
		menu.set_item_text(i, labels[i] + (" · " + reason if not reason.is_empty() else ""))
		menu.set_item_tooltip(i, reason if not reason.is_empty() else "元ゲームを変更せず新規出力フォルダーを作成")
	# Video guidance is useful even before a preview is selected.

func choose_export(id: int) -> void:
	if id == 0:
		var reason := static_export_reason()
		if not reason.is_empty():message("静止カット出力: " + reason);return
		leave_authoring_tab()
		export_dialog.popup_centered(Vector2i(700, 450))
	elif id == 1:
		var reason: String = tracking_workspace.gameplay_export_reason()
		if not reason.is_empty() and not tracking_workspace.can_review_export():message("ゲーム内カメラ出力: " + reason);return
		game_camera_tabs.current_tab = game_camera_tabs.get_tab_idx_from_control(tracking_workspace)
		tracking_workspace.open_gameplay_export()
	elif id == 2:
		message("再現窓の「録画開始」から映像を保存できます。静止・動線・追従のプレビューに対応します。")

func confirm_discard(action: Callable) -> void:
	if JSON.stringify(document.data) == saved_snapshot and not (motion_panel!=null and motion_panel.has_draft()):
		action.call()
		return
	stop_playback()
	pending_action = action
	confirmation.dialog_text = "未保存の変更を破棄して続けますか？"
	confirmation.popup_centered(Vector2i(380, 140))

func confirm_remove_target() -> void:
	if (trigger_workspace != null and trigger_workspace.active) or (tracking_workspace != null and tracking_workspace.active):
		message("静止カットの編集タブで操作してください")
		return
	if game_camera_workspace != null and game_camera_workspace.active:
		message("静止カットの編集タブで操作してください")
		return
	var id: String = map_canvas.selected
	if id.is_empty(): return
	var count := 0
	for cut in document.data.cuts:
		if cut.target_id == id: count += 1
	if count == 0:
		remove_target()
		return
	stop_playback()
	pending_action = remove_target
	confirmation.dialog_text = "注視点と、この点を参照する%dカットを削除しますか？" % count
	confirmation.popup_centered(Vector2i(420, 140))

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		audio_focused=false
		if game_audio!=null:game_audio.suspend()
	elif what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		audio_focused=true
	if what == NOTIFICATION_WM_CLOSE_REQUEST and document != null:
		if (tracking_workspace!=null and tracking_workspace.gameplay_busy) or export_thread!=null:
			message("出力の検査が終わってから終了してください")
			return
		if preview_recorder!=null and preview_recorder.state!=preview_recorder.State.IDLE:
			message("録画を停止して保存または破棄してから終了してください")
			return
		if (trigger_workspace != null and trigger_workspace.dirty()) or (tracking_workspace != null and tracking_workspace.dirty()):
			stop_playback()
			pending_action = func(): get_tree().quit()
			confirmation.dialog_text = "未保存の切替領域・追従案があります。他の未保存編集も含めて破棄し、閉じますか？"
			confirmation.popup_centered(Vector2i(420,140))
			return
		if game_camera_workspace != null and game_camera_workspace.is_dirty():
			stop_playback()
			pending_action = func(): get_tree().quit()
			confirmation.dialog_text = "既存カメラの未保存編集案があります。破棄して閉じますか？"
			confirmation.popup_centered(Vector2i(420,140))
		else:
			confirm_discard(func(): get_tree().quit())

func preview_capture_source()->SubViewport:
	if tracking_workspace!=null and tracking_workspace.active and tracking_workspace.picture!=null and tracking_workspace.picture.is_visible_in_tree():
		return tracking_workspace.sample
	if game_camera_workspace!=null and game_camera_workspace.active and game_camera_workspace.sample_image!=null and game_camera_workspace.sample_image.is_visible_in_tree():
		return game_camera_workspace.sample_view
	if preview_image!=null and preview_image.is_visible_in_tree():return preview
	return null

func clear_preview(hint := "候補を選ぶと実マップのプレビューを表示") -> void:
	if game_audio!=null:game_audio.suspend()
	restore_candidate_thumbnail()
	working_cut.clear()
	base_cut.clear()
	if copy_button != null: copy_button.disabled = true
	preview.render_target_update_mode = SubViewport.UPDATE_DISABLED
	preview_image.visible = false
	preview_hint.text = hint + (" · 描画不可（headless）" if thumbs != null and thumbs.unavailable else "")

func clear_cut_selection() -> void:
	selected_cut = -1
	if motion_panel != null: motion_panel.selection_changed()
	timeline.deselect_all()
	duration.editable = false

func message(text_value: String) -> void:
	status.text = text_value
	# Reserve one line so status clearing cannot move map and click targets.

func refresh_targets() -> void:
	targets.clear()
	targets.tooltip_text = ""
	for index in document.data.targets.size():
		var target: Dictionary = document.data.targets[index]
		targets.add_item("%s %d" % ["焦点" if target.get("focus_only",false) else "注視点", index + 1])
		targets.get_popup().set_item_tooltip(index, "X %.1f / Z %.1f m" % [target.point[0], target.point[2]])
	if document.data.targets.is_empty():
		targets.add_item("俯瞰図で注視点を指定")
		targets.disabled = true
	else:
		targets.disabled = false
	map_canvas.targets = document.data.targets
	map_canvas.queue_redraw()

func new_focus_allowed() -> bool:
	if (trigger_workspace != null and trigger_workspace.active) or (tracking_workspace != null and tracking_workspace.active): return false
	if game_camera_tabs != null and game_camera_tabs.get_current_tab_control() == motion_tab: return false
	return true

func mark_focus_target(flat:Vector2) -> void:
	if not new_focus_allowed(): return
	mark_target(flat,Vector2(0,-1),true)

func mark_target(flat: Vector2, direction: Vector2, focus_only:bool=false) -> void:
	if trigger_workspace!=null and trigger_workspace.active:return
	if motion_panel!=null and motion_panel.has_draft():message("下書きを適用するか下書き取消してから焦点を変更");return
	if tracking_workspace != null and tracking_workspace.active: return
	if game_camera_workspace != null and game_camera_workspace.active:
		game_camera_workspace.set_focus_flat(flat)
		return
	stop_playback()
	var result: Dictionary = adapter.target_at(flat)
	if not result.ok:
		message(result.reason)
		return
	var target: Dictionary = document.mark(result.point, direction, focus_only)
	refresh_targets()
	select_target(target.id)
	if focus_only: message("焦点のみ：周囲の4方向から候補を表示します")

func select_target(id: String) -> void:
	if motion_panel!=null and motion_panel.has_draft():message("下書きを適用するか下書き取消してから焦点を変更");return
	if tracking_workspace != null: tracking_workspace.leave_for_static()
	if game_camera_workspace != null and game_camera_workspace.active:
		game_camera_workspace.set_focus_target(id)
		return
	stop_playback()
	message("")
	clear_cut_selection()
	clear_preview()
	map_canvas.selected = id
	for index in document.data.targets.size():
		var target: Dictionary = document.data.targets[index]
		if target.id == id:
			targets.select(index)
			targets.tooltip_text = targets.get_popup().get_item_tooltip(index)
			candidates = C.generate(adapter, target)
			break
	selected_candidate = -1
	add_button.disabled = true
	rebuild_candidates()
	map_canvas.queue_redraw()

func rebuild_candidates() -> void:
	if selected_candidate >= 0: clear_preview()
	selected_candidate = -1
	add_button.disabled = true
	filter_candidate_tiles()
	if motion_panel!=null: motion_panel.update_key_note()

func candidate_matches(candidate: Dictionary, query: String) -> bool:
	if query.strip_edges().is_empty(): return true
	var preset := Presets.for_cut(candidate)
	var data := shot_type(candidate) if candidate.ok else {"name":"画角未成立","detail":candidate.get("reason","")}
	var raw_terms := [C.display_name(candidate.preset),preset.get("label",""),data.name,data.detail]
	var terms := " ".join(raw_terms).to_lower()
	match int(data.get("count",0)):
		2: terms += " 2人 二人 two shot"
		3: terms += " 3人 三人 three shot"
		_: pass
	terms += " 1人 一人 single shot" if data.get("kind","") not in ["group","landscape","invalid","off"] else ""
	if "ロー" in terms or "仰角" in terms: terms += " ローアングル low angle"
	if "ハイ" in terms or "俯瞰" in terms or "俯角" in terms: terms += " ハイアングル high angle"
	for part in raw_terms:terms+=" "+Locale.aliases(str(part)).to_lower()
	for token in query.to_lower().replace("　"," ").split(" ",false):
		if not token in terms: return false
	return true

func filter_candidate_tiles() -> void:
	if search_refreshing or candidate_list == null: return
	search_refreshing = true
	var selected_id := ""
	if selected_candidate >= 0 and selected_candidate < candidate_rows.size(): selected_id = candidate_rows[selected_candidate].candidate.id
	var live_id := ""
	if live_candidate_row >= 0 and live_candidate_row < candidate_rows.size(): live_id = candidate_rows[live_candidate_row].candidate.id
	var pinned := [selected_id]
	# An adopted cut lives in the left timeline and remains visible independently.
	# Only source candidate and motion keys need pinning in the filtered grid.
	if candidate_badges != null:
		pinned.append_array(candidate_badges.context_candidate_ids())
	var query := candidate_search.text if candidate_search != null else ""
	thumbs.cancel_pending()
	candidate_list.clear()
	candidate_rows.clear()
	selected_candidate = -1
	live_candidate_row = -1
	var valid := 0
	var matched := 0
	for candidate in candidates:
		if candidate.ok: valid += 1
		if not candidate.ok and not only_valid.button_pressed: continue
		var matches := candidate_matches(candidate, query)
		if matches: matched += 1
		if not matches and candidate.id not in pinned: continue
		var live: bool = candidate.id == live_id and not working_cut.is_empty()
		var effective: Dictionary = working_cut if live else candidate
		var key: String = thumbs.request(effective) if candidate.ok else ""
		candidate_list.add_item("", thumbs.cache.get(key, candidate_blank))
		var row := candidate_list.item_count - 1
		candidate_rows.append({"candidate": candidate, "key": key})
		if live: live_candidate_row = row
		if candidate.id == selected_id:
			selected_candidate = row
			candidate_list.select(row)
		update_candidate_tile_label(row,effective)
	if candidate_badges != null: candidate_badges.queue_redraw()
	if query.strip_edges().is_empty():
		candidate_summary.text = "有効 %d / 棄却 %d" % [valid,candidates.size()-valid] if valid != candidates.size() else "有効 %d" % valid
	else:
		candidate_summary.text = "%d件" % matched
		if candidate_rows.size()>matched: candidate_summary.text += " ・選択済み%d件" % (candidate_rows.size()-matched)
		if matched==0: candidate_summary.text = "一致なし" + (" ・選択済みを表示" if candidate_rows.size()>0 else "")
	if motion_panel != null: motion_panel.update_key_note()
	search_refreshing = false
	refresh_candidate_group()

func thumbnail_ready(key: String, texture_value: Texture2D) -> void:
	for index in candidate_rows.size():
		if candidate_rows[index].key == key:
			candidate_list.set_item_icon(index, texture_value)
	if key_strip != null:
		for button in key_strip.get_children():
			if button.get_meta("thumb_key","") == key: button.icon = texture_value
	if timeline != null:
		for i in timeline.item_count:
			if str(timeline.get_item_metadata(i)) == key: timeline.set_item_icon(i,texture_value)

func choose_candidate(index: int) -> void:
	if trigger_workspace != null: trigger_workspace.leave_for_static()
	if tracking_workspace != null: tracking_workspace.leave_for_static()
	if game_camera_workspace != null: game_camera_workspace.leave_for_static()
	if motion_panel != null and motion_panel.pick_key(index): return
	stop_playback()
	restore_candidate_thumbnail()
	clear_cut_selection()
	selected_candidate = index
	var cut: Dictionary = candidate_rows[index].candidate
	add_button.disabled = not cut.ok
	if cut.ok:
		begin_camera_edit(cut)
	else:
		clear_preview("棄却された候補です")
		message(cut.reason)

func current_handoff_cut() -> Dictionary:
	if (trigger_workspace != null and trigger_workspace.active) or (tracking_workspace != null and tracking_workspace.active): return {}
	if game_camera_workspace != null and game_camera_workspace.active: return {}
	if document == null or playing:
		return {}
	if selected_cut >= 0 and selected_cut < document.data.cuts.size():
		return document.data.cuts[selected_cut]
	if selected_candidate >= 0 and selected_candidate < candidate_rows.size():
		if candidate_rows[selected_candidate].candidate.get("ok", false) and working_cut.get("ok", false):
			return working_cut
	return {}

# Pure data constructor: uses the persisted V2 field names and distinguishes
# a read-only selection snapshot from cutctl.py's command-batch schema.
static func build_ai_handoff(data: Dictionary, cut: Dictionary, kind: String) -> Dictionary:
	if kind not in ["candidate", "adopted"] or cut.is_empty():
		return {}
	if kind == "candidate" and not cut.get("ok", false):
		return {}
	var target: Dictionary = {}
	for entry: Dictionary in data.get("targets", []):
		if entry.id == cut.get("target_id"):
			target = entry
			break
	if target.is_empty():
		return {}
	# The same JSON invariants as a regular camera document, even for a candidate.
	var snapshot := {"schema":Document.SCHEMA, "map_id":data.get("map_id"), "map_revision":data.get("map_revision"),
		"targets":[target], "cuts":[cut], "actors":data.get("actors", [])}
	if not Document.structure(snapshot).is_empty():
		return {}
	var camera_cut := cut.duplicate(true)
	camera_cut.erase("ok")
	camera_cut.erase("reason")
	Presets.stamp(camera_cut, Presets.for_cut(cut))
	camera_cut["manual_yaw"] = float(cut.get("manual_yaw", 0))
	camera_cut["manual_pitch"] = float(cut.get("manual_pitch", 0))
	return {"schema":"kamito-cut-handoff/1", "selection":kind, "map_id":data.map_id, "map_revision":data.map_revision,
		"target":target.duplicate(true), "cut":camera_cut,
		"camera_model":{"projection":"perspective","fov_axis":"vertical","angle_unit":"degrees","aspect_ratio":[16,9],"up":[0,1,0],"coordinate_unit":"m"},
		"actors":data.get("actors", []).duplicate(true)}

func current_handoff_payload() -> Dictionary:
	var cut := current_handoff_cut()
	if cut.is_empty(): return {}
	var check: Dictionary = adapter.validate(C.vector3(cut.camera), document.subject_for(cut), cut.fov, C.vector3(cut.look_at), float(preview.size.x) / preview.size.y)
	if not check.ok: return {}
	return build_ai_handoff(document.data, cut, "adopted" if selected_cut >= 0 else "candidate")

func copy_current_for_ai() -> void:
	var payload := current_handoff_payload()
	if payload.is_empty():
		message("コピーできる有効なカットを選択してください")
		return
	if DisplayServer.get_name() == "headless":
		message("描画なし検証ではクリップボードを変更しません")
		return
	DisplayServer.clipboard_set(JSON.stringify(payload))
	message("AI用カメラ指定JSONをコピーしました")

func show_cut(cut: Dictionary) -> bool:
	var check: Dictionary = adapter.validate(C.vector3(cut.camera), document.subject_for(cut), cut.fov, C.vector3(cut.look_at), float(preview.size.x) / preview.size.y)
	if not check.ok:
		message(check.reason)
		return false
	Thumbnails.apply(preview_camera, cut)
	preview_overlay.motion_anchor = Vector2.INF
	preview_overlay.preset_id = str(Presets.for_cut(cut).get("id","center"))
	preview_overlay.queue_redraw()
	preview_image.visible = not thumbs.unavailable
	if not thumbs.unavailable:
		preview.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	update_preview_hint(cut)
	return true

func update_preview_hint(cut: Dictionary) -> void:
	var registered: bool = document.data.cuts.any(func(row): return row.id == cut.id)
	preview_hint.text = shot_type(cut).name + (" · %.1f秒 · %.0f°" % [cut.duration, cut.fov] if workspace_mode==1 and registered else " · %.0f°" % cut.fov) + (" · 描画不可（headless）" if thumbs.unavailable else "")

func adopt_selected() -> void:
	if motion_panel!=null and motion_panel.has_draft():message("下書きを適用するか下書き取消してから画角を採用");return
	if (trigger_workspace != null and trigger_workspace.active) or (tracking_workspace != null and tracking_workspace.active): return
	if game_camera_workspace != null and game_camera_workspace.active: return
	if selected_candidate < 0 or selected_candidate >= candidate_rows.size():
		return
	var candidate: Dictionary = working_cut if not working_cut.is_empty() else candidate_rows[selected_candidate].candidate
	if not candidate.get("ok", true) or not show_cut(candidate):
		return
	candidate["ok"] = true
	document.adopt(candidate)
	selected_cut = document.data.cuts.size() - 1
	refresh_timeline()
	select_cut(selected_cut)
	if workspace_mode==0 and region_camera_pending:
		var cut_id:String=document.data.cuts[selected_cut].id
		region_camera_pending=false
		game_camera_tabs.current_tab=trigger_workspace.get_index()
		trigger_workspace.prepare_registered_camera(cut_id)
		message("画角登録済み。矩形を選んで地図をドラッグ")
	else:message("画角を登録しました" if workspace_mode==0 else "カットを追加しました。順序と尺を調整できます")

func cut_list_label(index:int,cut:Dictionary)->String:
	return "%02d  %s  %.1f秒" % [index+1,shot_type(cut).name,cut.duration] if workspace_mode==1 else "%s  %s" % [cut.id,shot_type(cut).name]

func refresh_cut_labels():
	if timeline==null or document==null:return
	for i in mini(timeline.item_count,document.data.cuts.size()):
		var text_value:=cut_list_label(i,document.data.cuts[i])
		if timeline.get_item_text(i)!=text_value:timeline.set_item_text(i,text_value)

func update_timeline_visibility() -> void:
	if cut_bar == null or selected_lists == null or document == null: return
	var has_cuts: bool = not document.data.cuts.is_empty()
	cut_bar.visible = has_cuts
	timeline.visible = has_cuts
	# Do not let the timeline collapse hide an independently visible key strip.
	selected_lists.visible = has_cuts or key_scroll.visible
	empty_timeline_hint.text = "カット未登録" if workspace_mode == 1 else "画角未登録"
	empty_timeline_hint.visible = not has_cuts

func refresh_timeline() -> void:
	timeline.clear()
	for index in document.data.cuts.size():
		var cut: Dictionary = document.data.cuts[index]
		var key: String = thumbs.request(cut)
		timeline.add_item(cut_list_label(index,cut),thumbs.cache.get(key,candidate_blank))
		timeline.set_item_metadata(index,key)
	if selected_cut >= 0 and selected_cut < timeline.item_count:
		timeline.select(selected_cut)
	duration.editable = selected_cut >= 0 and selected_cut < timeline.item_count
	play_button.disabled = timeline.item_count == 0
	update_timeline_visibility()

func select_cut(index: int) -> void:
	if motion_panel!=null and motion_panel.has_draft() and index!=selected_cut:
		timeline.select(selected_cut);message("下書きを適用するか下書き取消してから別のカットを選択");return
	if trigger_workspace != null: trigger_workspace.leave_for_static()
	if tracking_workspace != null: tracking_workspace.leave_for_static()
	if game_camera_workspace != null: game_camera_workspace.leave_for_static()
	stop_playback()
	restore_candidate_thumbnail()
	selected_candidate = -1
	candidate_list.deselect_all()
	add_button.disabled = true
	selected_cut = index
	if index < 0 or index >= document.data.cuts.size():
		return
	sync_cut_controls(index)
	begin_camera_edit(document.data.cuts[index])
	if motion_panel != null: motion_panel.selection_changed()

func sync_cut_controls(index: int) -> void:
	selected_cut = index
	timeline.select(index)
	updating = true
	duration.value = document.data.cuts[index].duration
	duration.editable = not playing
	updating = false

func change_duration(value: float) -> void:
	if (trigger_workspace != null and trigger_workspace.active) or (tracking_workspace != null and tracking_workspace.active):
		message("静止カットの編集タブで操作してください")
		return
	if game_camera_workspace != null and game_camera_workspace.active:
		message("静止カットの編集タブで操作してください")
		return
	if not updating and selected_cut >= 0 and selected_cut < document.data.cuts.size():
		stop_playback()
		document.data.cuts[selected_cut].duration = value
		var accepted: Dictionary = document.data.cuts[selected_cut]
		# Camera reset or fine tuning must not revert the explicit timeline edit.
		for draft in [working_cut,base_cut,original_cut]:
			if draft.get("id","") == accepted.id: draft.duration = value
		refresh_timeline()
		update_preview_hint(accepted)

func reorder(step: int) -> void:
	if motion_panel!=null and motion_panel.has_draft():message("下書きを適用するか下書き取消してから並替");return
	if (trigger_workspace != null and trigger_workspace.active) or (tracking_workspace != null and tracking_workspace.active):
		message("静止カットの編集タブで操作してください")
		return
	if game_camera_workspace != null and game_camera_workspace.active:
		message("静止カットの編集タブで操作してください")
		return
	stop_playback()
	selected_cut = document.move_cut(selected_cut, step)
	refresh_timeline()

func remove_cut() -> void:
	if motion_panel!=null and motion_panel.has_draft():message("下書き取消してからカットを削除");return
	if (trigger_workspace != null and trigger_workspace.active) or (tracking_workspace != null and tracking_workspace.active):
		message("静止カットの編集タブで操作してください")
		return
	if game_camera_workspace != null and game_camera_workspace.active:
		message("静止カットの編集タブで操作してください")
		return
	stop_playback()
	if selected_cut >= 0 and selected_cut < document.data.cuts.size():
		document.data.cuts.remove_at(selected_cut)
		selected_cut = mini(selected_cut, document.data.cuts.size() - 1)
		refresh_timeline()
		if selected_cut >= 0: select_cut(selected_cut)
		else: clear_preview()

func remove_target() -> void:
	if motion_panel!=null and motion_panel.has_draft():message("下書き取消してから焦点を削除");return
	if (trigger_workspace != null and trigger_workspace.active) or (tracking_workspace != null and tracking_workspace.active):
		message("静止カットの編集タブで操作してください")
		return
	if game_camera_workspace != null and game_camera_workspace.active:
		message("静止カットの編集タブで操作してください")
		return
	stop_playback()
	var id: String = map_canvas.selected
	if id.is_empty(): return
	document.data.targets = document.data.targets.filter(func(target: Dictionary): return target.id != id)
	document.data.cuts = document.data.cuts.filter(func(cut: Dictionary): return cut.target_id != id)
	map_canvas.selected = ""
	candidates.clear()
	selected_cut = -1
	clear_preview()
	refresh_targets()
	rebuild_candidates()
	refresh_timeline()
	message("注視点と、その点を参照するカットを削除しました")

func leave_authoring_tab() -> void:
	if trigger_workspace != null: trigger_workspace.leave_for_static()
	if tracking_workspace != null: tracking_workspace.leave_for_static()
	if game_camera_workspace != null: game_camera_workspace.leave_for_static()
	if motion_panel != null: motion_panel.selection_changed()
	if game_camera_tabs != null: game_camera_tabs.current_tab = 0
	stop_playback()

# New scene means new cut/region ID namespace. Saved proposal files are not modified.
func reset_dependent_proposals() -> void:
	if trigger_workspace != null: trigger_workspace.reset_for_scene()
	if tracking_workspace != null: tracking_workspace.reset_for_scene()

func reset_document() -> void:
	region_camera_pending=false
	if motion_panel!=null and motion_panel.has_draft():motion_panel.cancel_draft()
	leave_authoring_tab()
	document = Document.new(adapter.MAP_ID, adapter.revision)
	reset_dependent_proposals()
	select_actor("")
	actors.clear()
	saved_snapshot = JSON.stringify(document.data)
	candidates.clear()
	map_canvas.selected = ""
	selected_cut = -1
	clear_preview()
	refresh_targets()
	rebuild_candidates()
	refresh_timeline()
	message("新規ドキュメントを作成しました")

func save_to(path: String) -> void:
	var error: String = document.save_file(path)
	if error.is_empty(): saved_snapshot = JSON.stringify(document.data)
	message((("保存しました: %s（動線下書きは未保存）" if motion_panel!=null and motion_panel.has_draft() else "保存しました: %s") % path) if error.is_empty() else error)

func load_from(path: String) -> void:
	# Validate before touching current scene, selection or dependent drafts.
	var staged := Document.new(adapter.MAP_ID, adapter.revision)
	var error: String = staged.load_file(path, adapter)
	if not error.is_empty():
		message("読込失敗（現在の編集内容は保持）: " + error)
		return
	if motion_panel!=null and motion_panel.has_draft():motion_panel.cancel_draft()
	region_camera_pending=false
	leave_authoring_tab()
	document = staged
	reset_dependent_proposals()
	clear_preview()
	select_actor("")
	actors.replace(document.data.actors)
	saved_snapshot = JSON.stringify(document.data)
	selected_cut = -1
	map_canvas.selected = ""
	candidates.clear()
	clear_preview()
	refresh_targets()
	rebuild_candidates()
	refresh_timeline()
	if not document.data.targets.is_empty(): select_target(document.data.targets[0].id)
	message("カットJSONを読込。切替領域・追従案は各タブで読み込めます。")

func toggle_playback() -> void:
	if trigger_workspace != null: trigger_workspace.leave_for_static()
	if tracking_workspace != null: tracking_workspace.leave_for_static()
	if game_camera_workspace != null: game_camera_workspace.leave_for_static()
	if motion_panel != null: motion_panel.stop(true)
	for item in document.data.cuts:
		if item.has("motion"):
			message("動線付きは選択カットの往復再生で確認してください")
			return
	if playing:
		stop_playback()
		return
	if document.data.cuts.is_empty(): return
	playing = true
	play_index = 0
	remaining = document.data.cuts[0].duration
	play_button.text = "■ 停止"
	restore_candidate_thumbnail()
	selected_candidate = -1
	candidate_list.deselect_all()
	add_button.disabled = true
	sync_cut_controls(0)
	if not show_cut(document.data.cuts[0]): stop_playback()

func stop_playback() -> void:
	playing = false
	if play_button != null: play_button.text = "▶ 再生"
	if duration != null:
		duration.editable = selected_cut >= 0 and selected_cut < document.data.cuts.size()

func set_game_audio(on:bool)->void:
	if game_audio==null:return
	if not game_audio.set_enabled(on):
		audio_play.set_pressed_no_signal(false)
		message("ゲーム音を利用できません: "+game_audio.reason)
		return
	update_game_audio(0.0)
	if game_audio.enabled:message("ゲーム音ON: 実ゲームのBGM・波音（プレビュー時）")
	elif not on:message("ゲーム音OFF")

func preview_audio_listener()->Vector3:
	var source:=preview_capture_source()
	if source==null:return Vector3.INF
	if tracking_workspace!=null and tracking_workspace.active and source==tracking_workspace.sample:
		if tracking_workspace.last_pose.is_empty() or not tracking_workspace.failure.is_empty():return Vector3.INF
		return C.vector3(tracking_workspace.last_pose.player)
	if game_camera_workspace!=null and game_camera_workspace.active and source==game_camera_workspace.sample_view:
		return game_camera_workspace.focus if game_camera_workspace.focus_valid else Vector3.INF
	if source!=preview:return Vector3.INF
	# Original game's sound follows the player, not a swinging camera. A fixed
	# cut represents the player by its declared focus (same XZ as a placed actor).
	var cut:Dictionary={}
	if playing and play_index>=0 and play_index<document.data.cuts.size():cut=document.data.cuts[play_index]
	elif motion_panel!=null and motion_panel.running:cut=motion_panel.active
	elif selected_cut>=0 and selected_cut<document.data.cuts.size():cut=document.data.cuts[selected_cut]
	elif selected_candidate>=0 and not working_cut.is_empty():cut=working_cut
	if cut.is_empty():return Vector3.INF
	return document.subject_for(cut)

func update_game_audio(delta:float)->void:
	if game_audio==null or not game_audio.enabled:return
	var focused:bool=audio_focused and is_visible_in_tree() and get_window().mode!=Window.MODE_MINIMIZED
	var swell:Variant=game_visuals.swell if game_visuals.available else null
	if not game_audio.tick(adapter,preview_audio_listener(),focused,delta,swell):
		audio_play.set_pressed_no_signal(false)
		message("ゲーム音を利用できません: "+game_audio.reason)

func select_character_mode(index:int)->void:
	if character_preview==null:return
	if not character_preview.set_mode(index==1):
		character_mode.select(0)
		message(character_preview.reason)
	refresh_character_preview(0.)
	if tracking_workspace!=null:tracking_workspace.update_person_marker()
	var source:=preview_capture_source()
	if source!=null and source.render_target_update_mode==SubViewport.UPDATE_DISABLED:source.render_target_update_mode=SubViewport.UPDATE_ONCE

func refresh_tracked_character(delta:float)->void:
	if tracking_workspace!=null and tracking_workspace.active:refresh_character_preview(delta)

func refresh_character_preview(delta:float)->void:
	if character_preview==null:return
	var source:=preview_capture_source()
	var entry:Dictionary=actors.get_actor(selected_actor)
	var id:=selected_actor if not entry.is_empty() else ""
	var presented:=false
	if character_preview.mode=="real" and source!=null:
		var cam:=source.get_camera_3d()
		if tracking_workspace.active and source==tracking_workspace.sample and not tracking_workspace.last_pose.is_empty():
			var point:=C.vector3(tracking_workspace.last_pose.player)-Vector3.UP
			presented=character_preview.present_tracking(point,cam,id,tracking_workspace.visual_epoch,delta)
		elif source!=tracking_workspace.sample:
			presented=character_preview.present_static(entry,cam)
	if not presented:character_preview.hide_preview()
	var overlay_id:=id if presented and character_preview.role=="static" and source==preview else ""
	if preview_overlay.real_actor!=overlay_id:
		preview_overlay.real_actor=overlay_id
		preview_overlay.queue_redraw()
	var hint:="配置・構図は色影の設計値"
	if character_preview.mode=="real":
		if presented:
			hint="主人公 約%.2fm / %s（構図判定は色影）"%[character_preview.game_height,"追従" if character_preview.role=="track" else id]
		else:hint=character_preview.reason if not character_preview.reason.is_empty() else "実表示: 仮人物を選択"
	if character_status.text!=hint:character_status.text=hint
	if presented and source!=null and source.render_target_update_mode==SubViewport.UPDATE_DISABLED:source.render_target_update_mode=SubViewport.UPDATE_ONCE

func _process(delta: float) -> void:
	refresh_character_preview(0.)
	update_game_audio(delta)
	var visual_source:SubViewport=preview_capture_source() if visual_play!=null and not thumbs.unavailable else null
	if visual_source!=null and visual_play.is_visible_in_tree():
		if not visual_attempted:
			visual_attempted=true
			if not game_visuals.initialize(adapter):
				visual_play.disabled=true
				visual_weather.disabled=true
				visual_play.tooltip_text=game_visuals.reason
				visual_weather.tooltip_text=game_visuals.reason
		if visual_play.button_pressed and game_visuals.advance(delta)>0 and visual_source.render_target_update_mode==SubViewport.UPDATE_DISABLED:
			visual_source.render_target_update_mode=SubViewport.UPDATE_ONCE
	if candidate_refresh_age >= 0:
		candidate_refresh_age += delta
		if candidate_refresh_age >= .12:
			candidate_refresh_age = -1
			settle_candidate_thumbnail()
	if copy_button != null:
		copy_button.disabled = current_handoff_cut().is_empty()
	if actor_refresh_age >= 0:
		actor_refresh_age += delta
		if actor_refresh_age >= 0.2:
			actor_refresh_age = -1
			for i in candidate_rows.size():
				if candidate_rows[i].candidate.ok:
					candidate_rows[i].key = thumbs.request(working_cut if i==live_candidate_row and not working_cut.is_empty() else candidate_rows[i].candidate)
					candidate_list.set_item_icon(i, thumbs.cache.get(candidate_rows[i].key, preview.get_texture() if i==live_candidate_row and not thumbs.unavailable else candidate_blank))
					update_candidate_tile_label(i,working_cut if i==live_candidate_row and not working_cut.is_empty() else candidate_rows[i].candidate)
			if motion_panel!=null:motion_panel.update_key_note()
			if candidate_search != null and not candidate_search.text.strip_edges().is_empty(): filter_candidate_tiles()
			refresh_timeline()
	if export_thread != null and export_thread.is_started() and not export_thread.is_alive():
		var result: int = export_thread.wait_to_finish()
		export_thread = null
		message("ゲーム用JSONとLean証明を出力・検証しました: %s" % export_destination if result == 0 else "出力失敗: %s" % str(export_output))
	if not playing: return
	remaining -= delta
	while playing and remaining <= 0:
		play_index += 1
		if play_index >= document.data.cuts.size():
			stop_playback()
			message("再生が終了しました")
			break
		remaining += document.data.cuts[play_index].duration
		sync_cut_controls(play_index)
		if not show_cut(document.data.cuts[play_index]): stop_playback()


func spin(parent: Node, title_value: String, minimum: float, maximum: float, step_value: float, value: float) -> SpinBox:
	label(title_value, parent)
	var item := SpinBox.new()
	item.min_value = minimum
	item.max_value = maximum
	item.step = step_value
	item.value = value
	item.custom_minimum_size.x = 65
	parent.add_child(item)
	return item

func build_edit_controls(parent: Node) -> void:
	var tabs := TabContainer.new()
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.custom_minimum_size.y = 145
	parent.add_child(tabs)
	var camera_tab := VBoxContainer.new()
	camera_tab.name = "構図"
	tabs.add_child(camera_tab)
	var row := HFlowContainer.new()
	camera_tab.add_child(row)
	composition = VisualCompositionPicker.new()
	composition.item_selected.connect(func(_i: int):
		if not compose_camera() and not working_cut.is_empty():
			composition.select(int(Presets.for_cut(working_cut).get("index",0))))
	row.add_child(composition)
	eye_lock = CheckButton.new()
	eye_lock.text = "カメラ位置固定"
	eye_lock.button_pressed = true
	row.add_child(eye_lock)
	eye_lock.tooltip_text = "カメラの位置を固定します。解除すると高さを変更できます。"
	advanced_toggle = button("詳細調整", func(): advanced_row.visible = advanced_toggle.button_pressed, row)
	advanced_toggle.toggle_mode = true
	ToolGlyphs.style_toggle(advanced_toggle)
	button("元に戻す", reset_camera, row)
	height_row = HFlowContainer.new()
	camera_tab.add_child(height_row)
	height_hint=label("高さ",height_row)
	height_hint.add_theme_font_size_override("font_size",12)
	var height_buttons: Array[Button] = [
		button("低位置", func(): change_eye_height(0.65), height_row),
		button("目線", func(): change_eye_height(1.0), height_row),
		button("高位置", func(): change_eye_height(3.8), height_row)]
	eye_lock.tooltip_text = "カメラの位置を固定します。解除すると高さを変更できます。"
	for height_button in height_buttons:
		height_button.disabled = eye_lock.button_pressed
		height_button.tooltip_text = "位置固定を解除すると高さを変更できます"
	height_row.hide()
	eye_lock.toggled.connect(func(locked: bool):
		height_row.visible = not locked
		for height_button in height_buttons:
			height_button.disabled = locked
			height_button.tooltip_text = "位置固定を解除すると高さを変更できます" if locked else "カメラの高さを変更")
	advanced_row = HFlowContainer.new()
	camera_tab.add_child(advanced_row)
	yaw_control = spin(advanced_row, "左右°", -15, 15, 1, 0)
	pitch_control = spin(advanced_row, "上下°", -15, 15, 1, 0)
	fov_control = spin(advanced_row, "画角°", 15, 100, 1, 50)
	advanced_row.hide()
	for control in [yaw_control, pitch_control, fov_control]:
		control.value_changed.connect(func(_v: float): compose_camera())
	var actor_tab := VBoxContainer.new()
	actor_tab.name = "仮人物"
	actor_edit_tab = actor_tab
	tabs.add_child(actor_tab)
	var actor_row := HFlowContainer.new()
	actor_tools = actor_row
	actor_tab.add_child(actor_row)
	var mode := CheckButton.new()
	mode.text = "地図で配置・移動"
	actor_mode_toggle = mode
	mode.toggled.connect(func(on: bool): sync_actor_map_mode(); message("仮人物モード: 地図で追加、色丸をドラッグ" if on else "注視点モード"))
	actor_row.add_child(mode)
	actor_add_button=button("人物を追加", func():
		select_actor("")
		actor_mode_toggle.button_pressed = true
		sync_actor_map_mode()
		message("地図をクリックして人物を配置（ドラッグで視線方向）"), actor_row)
	actor_add_button.icon=ToolGlyphs.tool("person_add")
	actor_mode_hint=label("追加で配置を開始",actor_row)
	actor_mode_hint.add_theme_font_size_override("font_size",12)
	button("削除", func(): actors.remove_actor(selected_actor); select_actor(""), actor_row)
	var templates := HFlowContainer.new()
	actor_tab.add_child(templates)
	label("体格", templates)
	actor_profile = OptionButton.new()
	for title in ActorLayout.PROFILE_LABELS: actor_profile.add_item(title)
	templates.add_child(actor_profile)
	actor_profile.item_selected.connect(func(index: int):
		if not updating and not selected_actor.is_empty(): actors.set_actor_profile(selected_actor, ActorLayout.PROFILES[index]))
	label("身長目安", templates)
	actor_height_preset = OptionButton.new()
	actor_height_preset.add_item("自由")
	for h in ACTOR_HEIGHT_PRESETS: actor_height_preset.add_item("%d cm" % roundi(h * 100))
	templates.add_child(actor_height_preset)
	actor_height_preset.select(ACTOR_HEIGHT_PRESETS.find(1.65)+1)
	actor_height_preset.item_selected.connect(func(index: int):
		if not updating and index > 0: actor_height.value = ACTOR_HEIGHT_PRESETS[index-1])
	var properties := HFlowContainer.new()
	actor_tab.add_child(properties)
	actor_color = ColorPickerButton.new()
	actor_color.custom_minimum_size = Vector2(30, 24)
	actor_color.color = Color(ActorLayout.PALETTE[0])
	actor_color.color_changed.connect(func(color: Color):
		if not updating: actors.set_actor_color(selected_actor, "#" + color.to_html(false)))
	properties.add_child(actor_color)
	actor_height = spin(properties, "身長", 0.5, 3, 0.05, 1.65)
	actor_elevation = spin(properties, "浮上", 0, 3, 0.05, 0)
	actor_height.value_changed.connect(func(v: float):
		if not updating:
			sync_actor_height_preset(v)
			actors.set_actor_height(selected_actor, v))
	actor_elevation.value_changed.connect(func(v: float):
		if not updating: actors.set_actor_elevation(selected_actor, v))
	var nudges := HFlowContainer.new()
	actor_tab.add_child(nudges)
	for entry in [["左", -0.15, 0.0, 0.0, "left"], ["右", 0.15, 0.0, 0.0, "right"], ["奥", 0.0, 0.15, 0.0, "depth_away"], ["手前", 0.0, -0.15, 0.0, "depth_near"], ["上", 0.0, 0.0, 0.1, "up"], ["下", 0.0, 0.0, -0.1, "down"]]:
		var arrow:=button("" if entry[4] in ["left","right","up","down"] else entry[0], func(): nudge_actor(entry[1], entry[2], entry[3]), nudges)
		arrow.icon=ToolGlyphs.tool(entry[4])
		arrow.tooltip_text="カメラ基準で%sへ %.2fm移動"%[entry[0],maxf(absf(entry[1]),maxf(absf(entry[2]),absf(entry[3])))]
		arrow.custom_minimum_size=Vector2(33,32)
	overlap_label = label("矩形の重なり: 未測定（遮蔽とは別）", actor_tab)
	overlap_label.add_theme_font_size_override("font_size", 12)
	game_camera_workspace = preload("res://editor/GameCameraEditWorkspace.gd").new()
	game_camera_tabs = tabs
	game_camera_workspace.name = "既存カメラ編集"
	tabs.add_child(game_camera_workspace)

func sync_actor_map_mode() -> void:
	if not is_instance_valid(map_canvas) or not is_instance_valid(actor_mode_toggle) or not is_instance_valid(game_camera_tabs): return
	var in_actor_tab := game_camera_tabs.get_current_tab_control() == actor_edit_tab
	var enabled := in_actor_tab and actor_mode_toggle.button_pressed
	map_canvas.actor_edit_context=in_actor_tab
	if actor_mode_hint!=null:actor_mode_hint.text="地図クリック：追加／ドラッグ：移動" if enabled else "追加で配置を開始"
	if map_canvas.actor_mode and not enabled:
		map_canvas.dragging_actor = ""
		map_canvas.drawing_actor = false
		map_canvas.queue_redraw()
	map_canvas.actor_mode = enabled

func begin_camera_edit(cut: Dictionary) -> void:
	if motion_panel != null: motion_panel.selection_changed()
	working_cut = cut.duplicate(true)
	base_cut = cut.duplicate(true)
	original_cut = cut.duplicate(true)
	updating = true
	composition.select(int(Presets.for_cut(cut).get("index",0)))
	yaw_control.value = float(cut.get("manual_yaw", 0))
	pitch_control.value = float(cut.get("manual_pitch", 0))
	fov_control.value = cut.fov
	updating = false
	show_cut(cut)
	update_overlap()

func compose_camera() -> bool:
	if motion_panel != null: motion_panel.stop(false)
	if updating or base_cut.is_empty(): return false
	stop_playback()
	var eye := C.vector3(base_cut.camera)
	var preset := Presets.by_index(composition.selected)
	if preset.is_empty(): message("構図が未定義です"); return false
	var uv := Presets.anchor(preset)
	var solved := Composition.solve(eye, document.subject_for(base_cut), fov_control.value, uv, float(preview.size.x) / preview.size.y)
	if not solved.ok: message(solved.reason); return false
	var adjusted := Composition.adjust(eye, solved.look_at, yaw_control.value, pitch_control.value)
	if not adjusted.ok: message(adjusted.reason); return false
	var edited := base_cut.duplicate(true)
	edited.look_at = C.array3(adjusted.look_at)
	edited.fov = fov_control.value
	Presets.stamp(edited, preset)
	edited.manual_yaw = yaw_control.value
	edited.manual_pitch = pitch_control.value
	if edited.has("motion"):
		var verdict = preload("res://editor/MotionPath.gd").validate(adapter,edited,document.subject_for(edited),edited.motion)
		if not verdict.ok: message("動線に対して構図変更不可: " + verdict.reason); return false
	if not show_cut(edited): return false
	working_cut = edited
	if selected_candidate >= 0:
		show_live_candidate_thumbnail()
		finish_candidate_position()
	if selected_cut >= 0:
		document.data.cuts[selected_cut] = edited.duplicate(true)
		refresh_timeline()
	update_overlap()
	return true

func change_eye_height(height: float) -> bool:
	if base_cut.is_empty(): return false
	if eye_lock.button_pressed: message("位置固定を解除すると実際のカメラ高さを変えられます"); return false
	var before := base_cut.duplicate(true)
	var previous_working := working_cut.duplicate(true)
	var eye := C.vector3(base_cut.camera)
	var support: Dictionary = adapter.ground_at(Vector2(eye.x, eye.z))
	if not support.ok: return false
	eye.y = support.point.y + height
	base_cut.camera = C.array3(eye)
	if compose_camera():
		message("カメラの高さを %.2fm に変更しました" % height)
		return true
	base_cut = before
	working_cut = previous_working
	show_cut(previous_working)
	return false

func reset_camera() -> void:
	if original_cut.is_empty(): return
	var restored := original_cut.duplicate(true)
	begin_camera_edit(restored)
	if selected_candidate>=0:
		show_live_candidate_thumbnail()
		finish_candidate_position()
	if selected_cut >= 0:
		document.data.cuts[selected_cut] = restored
		refresh_timeline()

## Static candidate position editing. Motion keys intentionally keep their
## own selection and validation semantics; this never changes their order.
func candidate_stick_index() -> int:
	if selected_candidate < 0 or selected_candidate >= candidate_rows.size() or selected_cut >= 0 or playing or working_cut.is_empty(): return -1
	if motion_panel != null and motion_panel.key_mode != null and motion_panel.key_mode.button_pressed:return -1
	if game_camera_workspace != null and game_camera_workspace.active:return -1
	if (trigger_workspace != null and trigger_workspace.active) or (tracking_workspace != null and tracking_workspace.active):return -1
	if not candidate_rows[selected_candidate].candidate.ok:return -1
	return selected_candidate

func candidate_position_origin() -> Dictionary:
	if candidate_stick_index()<0:return {}
	var eye:=C.vector3(working_cut.camera)
	var support:Dictionary=adapter.ground_at(Vector2(eye.x,eye.z))
	if not support.ok:return {}
	var forward:=C.vector3(working_cut.look_at)-eye
	var right:=forward.cross(Vector3.UP).normalized()
	if right.length()<.9:return {}
	return {"id":working_cut.id,"eye":eye,"right":right,"height":eye.y-support.point.y}

func move_candidate_position(origin:Dictionary,offset:Vector2) -> bool:
	if candidate_stick_index()<0 or origin.is_empty() or origin.id!=working_cut.id or not offset.is_finite():return false
	var eye:Vector3=origin.eye+origin.right*offset.x
	var ground:Dictionary=adapter.ground_at(Vector2(eye.x,eye.z))
	if not ground.ok:
		message("カメラ位置を変更できません：地面を確認できません")
		return false
	eye.y=ground.point.y+origin.height+offset.y
	eye_lock.button_pressed=false
	return apply_candidate_position(eye)

func reset_candidate_position() -> bool:
	if candidate_stick_index()<0 or original_cut.is_empty():return false
	return apply_candidate_position(C.vector3(original_cut.camera))

func apply_candidate_position(eye:Vector3) -> bool:
	if candidate_stick_index()<0:return false
	var previous:=working_cut
	var edited:=previous.duplicate(true)
	edited.camera=C.array3(eye)
	var preset:=Presets.for_cut(previous)
	var solved:=Composition.solve(eye,document.subject_for(previous),previous.fov,Presets.anchor(preset),float(preview.size.x)/preview.size.y)
	if not solved.ok:message(solved.reason);return false
	var adjusted:=Composition.adjust(eye,solved.look_at,float(previous.get("manual_yaw",0)),float(previous.get("manual_pitch",0)))
	if not adjusted.ok:message(adjusted.reason);return false
	edited.look_at=C.array3(adjusted.look_at)
	if not show_cut(edited):return false
	working_cut=edited
	base_cut.camera=edited.camera.duplicate()
	show_live_candidate_thumbnail()
	update_overlap()
	var support:Dictionary=adapter.ground_at(Vector2(eye.x,eye.z))
	message("カメラ位置：X %.2f / Z %.2f ／ 地上高 %.2f m" % [eye.x,eye.z,eye.y-support.point.y])
	return true

func show_live_candidate_thumbnail() -> void:
	if candidate_stick_index()<0:return
	live_candidate_row=selected_candidate
	candidate_rows[live_candidate_row].key=""
	candidate_refresh_age=-1
	update_candidate_tile_label(live_candidate_row,working_cut)
	if not thumbs.unavailable:candidate_list.set_item_icon(live_candidate_row,preview.get_texture())

func finish_candidate_position() -> void:
	if live_candidate_row==selected_candidate and live_candidate_row>=0:
		candidate_refresh_age=0

func settle_candidate_thumbnail() -> void:
	if live_candidate_row<0 or live_candidate_row!=selected_candidate or live_candidate_row>=candidate_rows.size() or working_cut.is_empty():return
	var key:String=thumbs.request(working_cut,true)
	candidate_rows[live_candidate_row].key=key
	if thumbs.cache.has(key):candidate_list.set_item_icon(live_candidate_row,thumbs.cache[key])

func restore_candidate_thumbnail() -> void:
	candidate_refresh_age=-1
	if live_candidate_row>=0 and live_candidate_row<candidate_rows.size():
		var row:Dictionary=candidate_rows[live_candidate_row]
		row.key=thumbs.request(row.candidate)
		update_candidate_tile_label(live_candidate_row,row.candidate)
		candidate_list.set_item_icon(live_candidate_row,thumbs.cache.get(row.key,candidate_blank))
	live_candidate_row=-1

## Label the composition of the displayed pose, not a processing status.
## Keep original candidate identity and FOV/validation details in the tooltip.
func shot_type(cut:Dictionary)->Dictionary:
	return preload("res://editor/ShotClassification.gd").classify(cut,document.subject_for(cut),document.data.actors,float(preview.size.x)/preview.size.y,shot_blocked)

func shot_blocked(eye:Vector3,point:Vector3)->bool:
	var ray:=PhysicsRayQueryParameters3D.create(eye,point,adapter.OBSTACLES|adapter.SUPPORT)
	ray.hit_from_inside=true
	var hit:Dictionary=adapter.get_world_3d().direct_space_state.intersect_ray(ray)
	return not hit.is_empty() and eye.distance_to(hit.position)<eye.distance_to(point)-.02

func update_candidate_tile_label(index:int,cut:Dictionary,_key_number:=0,valid_override:Variant=null,reason:="",rendered_pose:Dictionary={}) -> void:
	var preset:=Presets.for_cut(cut)
	var composition_name:String=preset.get("label","構図未定義")
	var valid:bool=cut.get("ok",true) if valid_override==null else valid_override
	candidate_list.set_item_text(index,("" if valid else "⚠ ")+composition_name)
	candidate_list.set_item_custom_fg_color(index,Color("e8edf0") if valid else Color("cf8b83"))
	var source:Dictionary=candidate_rows[index].candidate
	var pose_cut:=rendered_pose if not rendered_pose.is_empty() else cut
	var shot:Dictionary=preload("res://editor/ShotClassification.gd").classify(pose_cut,document.subject_for(source),document.data.actors,float(preview.size.x)/preview.size.y,shot_blocked) if valid else {"name":"画角未成立","detail":"棄却"}
	candidate_rows[index].shot=shot.name
	candidate_rows[index].composition_label=composition_name
	candidate_rows[index].display_valid=valid
	queue_candidate_group_update()
	if candidate_badges!=null:candidate_badges.queue_redraw()
	var validation:String=("確認済み（headless描画不可）" if thumbs.unavailable else "確認済み") if valid else "棄却: "+(reason if not reason.is_empty() else str(cut.get("reason","画角キー未成立")))
	var metrics:=""
	if valid and pose_cut.get("camera") is Array:
		var eye:=C.vector3(pose_cut.camera)
		var subject:Vector3=document.subject_for(source)
		var support:Dictionary=adapter.ground_at(Vector2(eye.x,eye.z))
		metrics=" / 距離%.2fm"%Vector2(eye.x-subject.x,eye.z-subject.z).length()
		if support.ok:metrics+=" / 地上高%.2fm"%(eye.y-support.point.y)
	candidate_list.set_item_tooltip(index,shot.detail+"\n元の候補: "+C.display_name(source.preset)+" / "+composition_name+" / FOV %.0f°"%cut.fov+metrics+"\n"+validation)

# Collapse metadata only when every displayed candidate is valid and agrees.
# Invalid candidates, mixed classifications and selected context badges remain explicit.
func queue_candidate_group_update() -> void:
	if candidate_group_pending: return
	candidate_group_pending = true
	refresh_candidate_group.call_deferred()

func refresh_candidate_group() -> void:
	candidate_group_pending = false
	if candidate_group == null or candidate_list == null: return
	shared_candidate_shot = ""
	shared_candidate_composition = ""
	if candidate_rows.size() > 1 and candidate_rows.all(func(row): return row.get("display_valid", false)):
		var first_shot: String = candidate_rows[0].get("shot", "")
		var first_comp: String = candidate_rows[0].get("composition_label", "")
		if candidate_rows.all(func(row): return row.get("shot","") == first_shot): shared_candidate_shot = first_shot
		if candidate_rows.all(func(row): return row.get("composition_label","") == first_comp): shared_candidate_composition = first_comp
	var parts := PackedStringArray()
	if not shared_candidate_shot.is_empty(): parts.append(shared_candidate_shot)
	if not shared_candidate_composition.is_empty(): parts.append(shared_candidate_composition)
	candidate_group.text = " · ".join(parts)
	candidate_group.visible = not parts.is_empty()
	for index in mini(candidate_rows.size(),candidate_list.item_count):
		var row: Dictionary = candidate_rows[index]
		var title: String = row.get("composition_label","")
		if row.get("display_valid",false) and not shared_candidate_composition.is_empty() and title == shared_candidate_composition:
			title = ""
		elif not row.get("display_valid", false):
			title = "⚠ " + title
		if candidate_list.get_item_text(index) != title: candidate_list.set_item_text(index,title)
	if candidate_badges != null: candidate_badges.queue_redraw()

func place_actor_with_direction(flat:Vector2,direction:Vector2) -> void:
	if game_camera_workspace != null and game_camera_workspace.active: return
	var entry: Dictionary = actors.add_actor(flat, actor_height.value, "", ActorLayout.PROFILES[actor_profile.selected])
	if entry.is_empty(): message("仮人物を配置できません: 地面・建物を確認してください"); return
	select_actor(entry.id)
	mark_target(flat,direction)

func place_actor_with_focus(flat:Vector2) -> void:
	if not new_focus_allowed() or (game_camera_workspace != null and game_camera_workspace.active): return
	var entry: Dictionary = actors.add_actor(flat, actor_height.value, "", ActorLayout.PROFILES[actor_profile.selected])
	if entry.is_empty(): message("仮人物を配置できません: 地面・建物を確認してください"); return
	select_actor(entry.id)
	mark_focus_target(flat)

func place_actor(flat: Vector2) -> void:
	var entry: Dictionary = actors.add_actor(flat, actor_height.value, "", ActorLayout.PROFILES[actor_profile.selected])
	if entry.is_empty(): message("仮人物を配置できません: 地面・建物を確認してください"); return
	select_actor(entry.id)

func sync_actor_height_preset(height: float) -> void:
	var index := 0
	for i in ACTOR_HEIGHT_PRESETS.size():
		if is_equal_approx(height, ACTOR_HEIGHT_PRESETS[i]): index = i+1
	actor_height_preset.select(index)

func select_actor(id: String) -> void:
	selected_actor = id
	refresh_actor_choices()
	preview_overlay.selected_actor = id
	refresh_actor_choices()
	preview_overlay.queue_redraw()
	map_canvas.selected_actor = id
	map_canvas.queue_redraw()
	var entry: Dictionary = actors.get_actor(id)
	if entry.is_empty(): return
	updating = true
	actor_height.value = entry.height
	sync_actor_height_preset(entry.height)
	actor_profile.select(ActorLayout.PROFILES.find(entry.get("profile", "neutral")))
	actor_elevation.value = entry.elevation
	actor_color.color = Color(entry.color)
	updating = false
	map_canvas.queue_redraw()

func nudge_actor(horizontal: float, depth: float, vertical: float) -> bool:
	if working_cut.is_empty(): message("先にカメラ候補またはカットを選択してください"); return false
	var ok: bool = actors.nudge_in_camera(selected_actor, preview_camera, horizontal, depth, vertical)
	if ok: select_actor(selected_actor)
	else: message("仮人物の移動先・高さを確認できません")
	return ok

func actors_changed() -> void:
	if document == null: return
	document.data.actors = actors.snapshot()
	refresh_actor_choices()
	map_canvas.actors = document.data.actors
	map_canvas.queue_redraw()
	actor_refresh_age = 0
	for i in candidate_list.item_count: candidate_list.set_item_icon(i, candidate_blank)
	thumbs.actor_revision = actors.revision_key()
	thumbs.cancel_pending()
	if not thumbs.unavailable: map_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	if not working_cut.is_empty(): show_cut(working_cut)
	update_overlap()

func update_overlap() -> void:
	if overlap_label == null: return
	if working_cut.is_empty():
		overlap_label.text = "投影矩形の重なり: カメラ未選択"
		return
	var count := 0
	var rows: Array = actors.snapshot()
	var frame := preview_camera.get_viewport().get_visible_rect()
	var projected: Array[Rect2] = []
	for row: Dictionary in rows:
		var bounds: Dictionary = actors.screen_bounds(row.id, preview_camera)
		if bounds.get("ok", false):
			var rect: Rect2 = bounds.rect.intersection(frame)
			if rect.get_area() > 0: projected.append(rect)
	for i in projected.size():
		for j in range(i + 1, projected.size()):
			if projected[i].intersection(projected[j]).get_area() > 0: count += 1
	overlap_label.text = "投影矩形の重なり %d組（遮蔽とは別）" % count

func export_to_game(parent_dir: String) -> bool:
	if document.data.cuts.is_empty(): message("静止カット出力: カット未登録"); return false
	if tracking_workspace != null and tracking_workspace.active:
		message("追従は別形式です。追従タブの「ゲーム内カメラ出力」を使用してください")
		return false
	for item in document.data.cuts:
		if item.has("motion"): message("動線のゲーム適用は未実装。静止出力を拒否しました"); return false
	if OS.get_name() == "Web":
		message("WebではPython・Leanを実行できません。ローカルの書き出しCLIを使ってください")
		return false
	if export_thread != null: message("出力処理中です"); return false
	var staged := Document.new(adapter.MAP_ID, adapter.revision)
	var error: String = staged.replace(document.data, adapter)
	if not error.is_empty(): message(error); return false
	var source := ProjectSettings.globalize_path("res://.export-input.json")
	if not staged.save_file(source).is_empty(): return false
	var output := parent_dir.path_join("scene-" + str(Time.get_unix_time_from_system()).replace(".", "-"))
	export_destination = output
	var helper := ProjectSettings.globalize_path("res://tools/export_scene.py")
	export_output.clear()
	export_thread = Thread.new()
	export_thread.start(func(): return OS.execute("python3", PackedStringArray([helper, "export", source, output, "--map-id", adapter.MAP_ID, "--map-revision", adapter.revision]), export_output, true))
	message("ゲーム用JSONとLean制約を生成・検証しています…")
	return true

func _exit_tree() -> void:
	if export_thread != null and export_thread.is_started():
		export_thread.wait_to_finish()
