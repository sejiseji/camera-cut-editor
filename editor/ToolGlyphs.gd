extends RefCounted
## Small vector cues, generated once per distinct glyph. No external assets/fonts.
static var textures: Dictionary = {}
static func texture(key: String, svg: String, width: int, height: int) -> Texture2D:
 if not textures.has(key):
  var img:=Image.new()
  var code:=img.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">%s</svg>' % [width,height,width,height,svg])
  if code!=OK:return null
  textures[key]=ImageTexture.create_from_image(img)
 return textures[key]
static func composition(row: Dictionary, checked:=false) -> Texture2D:
 var group:String=row.group
 var body:='<rect x="2" y="2" width="48" height="28" rx="1" fill="#263741" stroke="#b7c8d1" stroke-width="1.2"/>'
 var grid:float=.382 if group=="golden" else 1./3.
 if group in ["thirds","golden"]:
  for x in [grid,1.-grid]:body+='<path d="M%.3f 3V29" stroke="#8498a4" stroke-width=".65"/>'%(2.+48.*x)
  for y in [grid,1.-grid]:body+='<path d="M3 %.3fH49" stroke="#8498a4" stroke-width=".65"/>'%(2.+28.*y)
 elif group=="off-center":
  body+='<path d="M14 3V29M38 3V29" stroke="#8498a4" stroke-width=".65" stroke-dasharray="2 2"/>'
 var x:float=2.+48.*float(row.uv[0]);var y:float=2.+28.*float(row.uv[1])
 body+='<circle cx="%.3f" cy="%.3f" r="3.2" fill="#fce5a2" stroke="#10191e" stroke-width="1.2"/>'%[x,y]
 if checked:body+='<path d="M39 7l3 3 5-6" fill="none" stroke="#fff3bd" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>'
 return texture("comp:%s:%s"%[row.id,checked],body,52,32)
static func tool(id:String, checked:=false)->Texture2D:
 var path:Dictionary={
  "select":"M5 3L16 14 11 14 10 20 7 15 4 18Z",
  "person":"M12 3a3 3 0 1 0 .01 0Z M5 20v-3a7 7 0 0 1 14 0v3Z",
  "person_add":"M9 3a3 3 0 1 0 .01 0Z M2 20v-3a7 7 0 0 1 14 0v3Z M17 9h6 M20 6v6",
  "map_pen":"M2 5H21V20H2Z M2 10H21M8 5V20 M7 17L11 12 15 14 19 7",
  "view_pen":"M2 4H21V19H2Z M3 16L8 11 12 14 20 6 M17 6H20V9",
  "left":"M20 12H4M10 6L4 12 10 18",
  "right":"M4 12H20M14 6L20 12 14 18",
  "depth_away":"M3 19L8 12H15L21 19Z M12 15V3M8 7L12 3 16 7",
  "depth_near":"M3 19L8 12H15L21 19Z M12 3V15M8 11L12 15 16 11",
  "up":"M6 20H18M12 16V3M7 8L12 3 17 8",
  "down":"M6 20H18M12 3V16M7 11L12 16 17 11"
 }
 var body:='<path d="%s" fill="none" stroke="#dbe8ed" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round"/>'%path.get(id,"")
 if checked:body+='<path d="M16 3l2 2 4-4" fill="none" stroke="#fff3bd" stroke-width="1.6" stroke-linecap="round"/>'
 return texture("tool:%s:%s"%[id,checked],body,24,24)
static func selected_style()->StyleBoxFlat:
 var style:=StyleBoxFlat.new();style.bg_color=Color("534b2e");style.border_color=Color("f1d884")
 style.set_border_width_all(2);style.set_corner_radius_all(4)
 for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:style.set_content_margin(side,4)
 return style
static func style_toggle(button:Button)->void:
 var style:=selected_style()
 button.add_theme_stylebox_override("pressed",style)
 button.add_theme_stylebox_override("hover_pressed",style)
