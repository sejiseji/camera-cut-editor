extends HBoxContainer
## Always-visible tool modes; selection is exclusive and keyboard accessible.
const Glyphs=preload("res://editor/ToolGlyphs.gd")
signal item_selected(index:int)
var selected:=0
var buttons:Array[Button]=[]
const KEYS=["select","map_pen","view_pen"]
const LABELS=["選択","俯瞰ペン","画角ペン"]
const TIPS=["動線ペンOFF：既存カット・キー・人物などの選択","俯瞰図をドラッグしてカメラ動線を描く","プレビュー画面をドラッグして地面上にカメラ動線を描く"]
func _ready()->void:
 # Do not inherit the width of unrelated, horizontally scrollable key rows.
 size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
 var group:=ButtonGroup.new()
 for i in KEYS.size():
  var button:=Button.new();buttons.append(button);add_child(button)
  button.text=LABELS[i];button.tooltip_text=TIPS[i];button.toggle_mode=true;button.button_group=group
  button.size_flags_horizontal=Control.SIZE_EXPAND_FILL;Glyphs.style_toggle(button)
  button.pressed.connect(func():select(i);item_selected.emit(i))
 select(selected)
func select(index:int)->void:
 if index<0 or index>=KEYS.size():return
 selected=index
 for i in buttons.size():
  buttons[i].set_pressed_no_signal(i==selected)
  buttons[i].icon=Glyphs.tool(KEYS[i],i==selected)
