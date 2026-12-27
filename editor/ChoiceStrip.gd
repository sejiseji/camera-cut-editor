extends HFlowContainer
## Small geometric toolbar over the same OptionButton state/indices. The
## hidden option remains the compatibility and model-control interface.
signal hint(text:String)
var option:OptionButton
var buttons:Array[Button]=[]
var icons:Array[Texture2D]=[]
var selected_icons:Array[Texture2D]=[]
var last_selected:=-99
var last_disabled:=false
const SYMBOLS={
 "select":"<path d='M5 3L18 13L12 14L9 20Z'/>",
 "rectangle":"<rect x='4' y='5' width='16' height='14' rx='1'/><path d='M4 5L20 19' stroke-dasharray='2 3'/>",
 "curve":"<path d='M4 16C4 4 19 4 20 13C20 20 7 20 4 16Z'/><circle cx='4' cy='16' r='2'/><circle cx='20' cy='13' r='2'/>",
 "person":"<circle cx='12' cy='6' r='3'/><path d='M12 9V16M6 12L12 11L18 12M9 21L12 16L15 21'/>",
 "enter":"<rect x='10' y='4' width='10' height='16'/><path d='M2 12H16M12 8L16 12L12 16'/>",
 "exit":"<rect x='4' y='4' width='10' height='16'/><path d='M8 12H22M18 8L22 12L18 16'/>",
 "within":"<rect x='4' y='4' width='16' height='16'/><circle cx='12' cy='12' r='3'/>",
 "fixed":"<rect x='3' y='5' width='13' height='10' rx='2'/><path d='M16 8L21 5V15L16 12M9 15V20M5 20H13'/>",
 "follow":"<rect x='2' y='6' width='9' height='8' rx='1'/><path d='M11 8L15 6V14L11 12M4 19H17M14 16L17 19L14 22'/><circle cx='19' cy='7' r='2'/><path d='M19 9V15'/>",
 "route":"<path d='M3 17C7 4 16 18 21 5' stroke-dasharray='3 2'/><circle cx='3' cy='17' r='2'/><circle cx='21' cy='5' r='2'/>",
 "focus":"<circle cx='12' cy='12' r='6'/><circle cx='12' cy='12' r='2'/><path d='M12 2V6M12 18V22M2 12H6M18 12H22'/>",
 "gaze":"<path d='M3 12Q12 4 21 12Q12 20 3 12Z'/><circle cx='12' cy='12' r='3'/>",
 "anchor":"<circle cx='12' cy='10' r='5'/><path d='M12 2V5M12 15V22M4 10H7M17 10H20'/><circle cx='12' cy='10' r='1'/>",
 "axis":"<circle cx='4' cy='18' r='2'/><circle cx='20' cy='6' r='2'/><path d='M6 16L18 8M13 8H18V13'/>"}
static func make_icon(key:String,chosen:bool)->Texture2D:
 var extra:="<path d='M15 2L18 5L23 0' stroke='#f7d777' stroke-width='2.5'/>" if chosen else ""
 var svg:String="<svg xmlns='http://www.w3.org/2000/svg' width='26' height='24' viewBox='0 0 26 24'><g fill='none' stroke='#e1ebef' stroke-width='1.7' stroke-linecap='round' stroke-linejoin='round'>"+SYMBOLS[key]+extra+"</g></svg>"
 var im:=Image.new()
 if im.load_svg_from_string(svg)!=OK:return null
 return ImageTexture.create_from_image(im)
func bind(control:OptionButton,specs:Array):
 option=control;option.hide()
 add_theme_constant_override("h_separation",4);add_theme_constant_override("v_separation",4)
 var chosen:=StyleBoxFlat.new();chosen.bg_color=Color("#544624");chosen.border_color=Color("#e8c56a");chosen.set_border_width_all(2);chosen.set_corner_radius_all(4)
 chosen.set_content_margin_all(4)
 var focus:=StyleBoxFlat.new();focus.bg_color=Color(0,0,0,0);focus.border_color=Color("#e8edf0");focus.set_border_width_all(1);focus.set_corner_radius_all(4)
 for i in specs.size():
  var spec:Array=specs[i];var b:=Button.new()
  b.text=spec[1];b.tooltip_text=spec[2];b.toggle_mode=true;b.custom_minimum_size=Vector2(70,34)
  b.add_theme_stylebox_override("pressed",chosen);b.add_theme_stylebox_override("hover_pressed",chosen)
  b.add_theme_stylebox_override("focus",focus)
  icons.append(make_icon(spec[0],false));selected_icons.append(make_icon(spec[0],true))
  b.icon=icons[i];b.expand_icon=false
  b.pressed.connect(func():choose(i));b.focus_entered.connect(func():hint.emit(spec[2]))
  buttons.append(b);add_child(b)
 sync()
func choose(i:int):
 if option.disabled or option.is_item_disabled(i):return
 if option.selected!=i:option.select(i);option.item_selected.emit(i)
 sync()
func sync():
 if option==null:return
 for i in buttons.size():
  var b:=buttons[i];var picked:=option.selected==i
  b.set_pressed_no_signal(picked);b.icon=selected_icons[i] if picked else icons[i]
  b.disabled=option.disabled or option.is_item_disabled(i)
 last_selected=option.selected;last_disabled=option.disabled
func _process(_dt:float):
 if is_visible_in_tree() and option!=null and (last_selected!=option.selected or last_disabled!=option.disabled):sync()
