extends Control
## Explicit unavailable feature, not a simulated successful importer.
var active=false
var sample_camera:Camera3D
var sample_view:SubViewport
var sample_image:Control
var focus=Vector3.INF
var focus_valid=false
func bind(host:Control,tabs:TabContainer,_parent:Control):
 var label=Label.new();label.text="既存カメラ取込・編集は対象ゲーム専用アダプタが必要です";add_child(label)
 tabs.set_tab_disabled(get_index(),true)
 host.game_reference_toggle.disabled=true
 host.game_reference_toggle.tooltip_text=label.text
 host.visual_play.set_pressed_no_signal(false);host.visual_play.disabled=true
 host.visual_weather.disabled=true
 host.audio_play.disabled=true
 host.character_mode.set_item_disabled(1,true)
 host.character_mode.tooltip_text="サンプルは色影表示のみ。実キャラクターはゲーム専用アダプタが必要です"
 # Unavailable tools don't take up editing space. Keep a single explicit
 # capability note; the game-specific implementation is unaffected.
 tabs.set_tab_hidden(get_index(),true)
 host.game_reference_toggle.hide()
 host.visual_play.get_parent().hide()
 host.character_mode.hide()
 host.character_status.hide()
 var note:=Label.new()
 note.text="色影のみ・ゲーム機能未接続"
 note.tooltip_text="このサンプルには実キャラクター・音・固有演出・既存カメラ取込がありません。対応アダプタが必要です。"
 note.add_theme_font_size_override("font_size",12)
 note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 note.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 note.mouse_filter=Control.MOUSE_FILTER_PASS
 host.character_status.get_parent().add_child(note)

func reject_reference(_reason:String):pass
func accept_reference(_data:Dictionary):pass
func is_dirty()->bool:return false
func leave_for_static():pass
func set_focus_flat(_flat:Vector2)->bool:return false
func set_focus_target(_id:String)->bool:return false
