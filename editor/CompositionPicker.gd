extends Button
## Visual preset chooser. Stable registry indices/signals match the prior selector.
const Presets=preload("res://editor/CompositionPresets.gd")
const Glyphs=preload("res://editor/ToolGlyphs.gd")
signal item_selected(index:int)
var selected:=0
var item_count:int:
 get:return Presets.all().size()
var palette:PopupPanel
var tiles:Dictionary={}
var rows:Array=[]
var title_prefix:=""
func _ready()->void:
 rows=Presets.all()
 text="構図 ▾"
 icon_alignment=HORIZONTAL_ALIGNMENT_LEFT
 custom_minimum_size=Vector2(112,38)
 tooltip_text="構図を図で選択"
 pressed.connect(open_palette)
 # Build lazily on first open. The current button is already a visual cue.
 select(selected)
func select(index:int)->void:
 if rows.is_empty():rows=Presets.all()
 if index<0 or index>=rows.size():return
 selected=index
 var row:Dictionary=rows[index]
 icon=Glyphs.composition(row)
 text=("中央" if row.group=="center" else str(row.label).get_slice("（",0))+" ▾"
 tooltip_text=title_prefix+row.label+"（クリックで構図一覧）"
 for id in tiles:
  var tile:Button=tiles[id]
  tile.set_pressed_no_signal(id==selected)
  tile.icon=Glyphs.composition(rows[id],id==selected)
func _choose(index:int)->void:
 select(index)
 palette.hide()
 item_selected.emit(index)
func make_section(parent:Node,title:String,ids:Array)->void:
 var group:=VBoxContainer.new();parent.add_child(group)
 var label:=Label.new();label.text=title;label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;group.add_child(label)
 var grid:=GridContainer.new();grid.columns=3;grid.add_theme_constant_override("h_separation",3);grid.add_theme_constant_override("v_separation",3);group.add_child(grid)
 for id in ids:
  if id<0:
   var placeholder:=Control.new();placeholder.custom_minimum_size=Vector2(58,38);grid.add_child(placeholder);continue
  var row:=Presets.by_index(id)
  var tile:=Button.new();tile.icon=Glyphs.composition(row,id==selected);tile.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER;tile.toggle_mode=true;tile.custom_minimum_size=Vector2(58,38)
  tile.tooltip_text=row.label
  tile.set_pressed_no_signal(id==selected);Glyphs.style_toggle(tile)
  grid.add_child(tile);tiles[id]=tile
  tile.pressed.connect(func():_choose(id))
func build_palette()->void:
 palette=PopupPanel.new();add_child(palette)
 palette.popup_hide.connect(func():
  if is_visible_in_tree():grab_focus())
 var margin:=MarginContainer.new();palette.add_child(margin)
 margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 for side in ["left","right","top","bottom"]:margin.add_theme_constant_override("margin_"+side,8)
 var holder:=VBoxContainer.new();margin.add_child(holder)
 var groups:=HBoxContainer.new();holder.add_child(groups)
 make_section(groups,"中央・三分割",[5,3,6,1,0,2,7,4,8])
 make_section(groups,"黄金分割",[13,11,14,9,-1,10,15,12,16])
 make_section(holder,"左右寄せ",[17,-1,18])
func open_palette()->void:
 if palette==null:build_palette()
 select(selected)
 var bounds:=get_viewport_rect().size
 var wanted:=Vector2i(390,238)
 var available:=Vector2i(bounds)
 wanted.x=mini(wanted.x,available.x);wanted.y=mini(wanted.y,available.y)
 var at:=Vector2i(get_global_rect().position+Vector2(0,size.y))
 at.x=clampi(at.x,0,maxi(0,available.x-wanted.x))
 if at.y+wanted.y>available.y:at.y=maxi(0,int(get_global_rect().position.y)-wanted.y)
 palette.popup(Rect2i(at,wanted))
 if tiles.has(selected):tiles[selected].grab_focus.call_deferred()
