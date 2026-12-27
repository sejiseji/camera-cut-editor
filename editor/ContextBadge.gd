extends Control
## The same motion-key glyph is painted on the map, candidate tile, and
## selected-key strip. Region tags are deliberately a different shape and ID.
const MOTION_RADIUS:=10.0
const MOTION_BG:=Color("241c35")
const MOTION_BORDER:=Color("cfb1ff")
const MOTION_INK:=Color("eaddff")
const REGION_COLOR:=Color("f6bd62")
const REGION_BG:=Color("243439")
var order:=0

static func paint_motion(canvas:Control,font:Font,center:Vector2,number:int):
 var text:=str(number)
 var font_size:=12
 var width:=font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
 canvas.draw_circle(center,MOTION_RADIUS-1.,MOTION_BG,true,-1,true)
 canvas.draw_circle(center,MOTION_RADIUS,MOTION_BORDER,false,1.5,true)
 var baseline:=(font.get_ascent(font_size)-font.get_descent(font_size))*.5
 canvas.draw_string(font,center+Vector2(-width*.5,baseline),text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,MOTION_INK)

static func region_rect(font:Font,text:String,icon:Rect2)->Rect2:
 var width:=maxf(22.,font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x+10.)
 if width>icon.size.x-6 or icon.size.y<25:return Rect2()
 return Rect2(icon.end.x-width-3,icon.position.y+3,width,20)

static func paint_region(canvas:Control,font:Font,rect:Rect2,text:String):
 canvas.draw_rect(rect,REGION_BG)
 canvas.draw_rect(rect,REGION_COLOR,false,1.5)
 var width:=font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x
 var baseline:=(font.get_ascent(12)-font.get_descent(12))*.5
 canvas.draw_string(font,rect.get_center()+Vector2(-width*.5,baseline),text,HORIZONTAL_ALIGNMENT_LEFT,-1,12,REGION_COLOR)

func attach_to_key(button:Button,number:int):
 order=number
 mouse_filter=Control.MOUSE_FILTER_IGNORE
 size=Vector2.ONE*(MOTION_RADIUS*2+2)
 # The button's icon begins at its stylebox content margin and has a 70px cap.
 var left:=button.get_theme_stylebox("normal").get_margin(SIDE_LEFT)
 var top:=button.get_theme_stylebox("normal").get_margin(SIDE_TOP)
 position=Vector2(left+70-size.x-1,top+1)
 button.add_child(self)
 queue_redraw()

func _draw():
 if order>0:paint_motion(self,get_theme_default_font(),size*.5,order)
