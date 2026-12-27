extends Control
## Paint the cut name inside the lower-left of the actual icon; no input/cache mutation.
const C=preload("res://editor/Candidates.gd")
const Badge=preload("res://editor/ContextBadge.gd")
const Presets=preload("res://editor/CompositionPresets.gd")
const BG:=Color(.07,.10,.14,.90)
const INK:=Color("f5f7fa")
var list:ItemList
var host:Control
var previous_context:={}
func configure(owner_ui:Control,item_list:ItemList):
 host=owner_ui;list=item_list
 mouse_filter=Control.MOUSE_FILTER_IGNORE
 clip_contents=true
 set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 list.get_v_scroll_bar().value_changed.connect(func(_value):queue_redraw())
 list.resized.connect(queue_redraw)
func icon_rect(index:int)->Rect2:
 if list==null or index<0 or index>=list.item_count:return Rect2()
 var cell:=list.get_item_rect(index)
 var icon_size:=Vector2(list.fixed_icon_size)
 # Godot 4.8 draws empty-text ICON_MODE_TOP rows one text baseline
 # shorter, while get_item_rect() still reports the text-inclusive stride.
 # Only the uniformly compact, icon-only scope can use the adjusted stride.
 if not host.shared_candidate_composition.is_empty():
  var first_y:=list.get_item_rect(0).position.y
  var columns:=1
  for i in range(1,mini(list.item_count,list.max_columns)):
   if not is_equal_approx(list.get_item_rect(i).position.y,first_y):break
   columns+=1
  var row:=floori(float(index)/float(columns))
  cell.position.y=first_y+row*(icon_size.y+list.get_theme_constant("v_separation"))
 var scroll:=list.get_v_scroll_bar().value
 # ItemList item rectangles describe the unscrolled content grid.
 cell.position.y-=scroll
 return Rect2(cell.position+Vector2(maxf(0,(cell.size.x-icon_size.x)*.5),0),icon_size)
func visible_badges()->Array[Dictionary]:
 var result:Array[Dictionary]=[]
 if list==null or host==null:return result
 var font:=get_theme_default_font()
 var limit:=Rect2(Vector2.ZERO,list.size)
 var bar:=list.get_v_scroll_bar()
 if bar.visible:limit.size.x-=bar.size.x
 for index in mini(list.item_count,host.candidate_rows.size()):
  var icon:=icon_rect(index)
  if not icon.intersects(limit):continue
  var raw_name: String = host.candidate_rows[index].get("shot","画角未成立")
  if not host.shared_candidate_shot.is_empty() and raw_name==host.shared_candidate_shot:continue
  var name:String=tr(raw_name)
  # Keep text below the centered stick at compact view sizes.
  var font_size:=10 if icon.size.y<70 else 12
  var reserved:float=28 if host.motion_panel!=null and host.motion_panel.dwell_row(str(host.candidate_rows[index].candidate.id))==index else 0
  var available:=maxf(12,icon.size.x-8-reserved)
  if reserved>0 and font.get_string_size(name,HORIZONTAL_ALIGNMENT_LEFT,-1,9).x>available-8:name=name.replace("ショット","")
  while font_size>9 and font.get_string_size(name,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x>available-8:font_size-=1
  var width:=font.get_string_size(name,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
  var height:=font_size+5 if icon.size.y<70 else font_size+7
  var box:=Rect2(Vector2(icon.position.x+3,icon.end.y-height-3),Vector2(minf(width+8,available),height))
  if not box.intersects(limit):continue
  result.append({"index":index,"name":name,"font_size":font_size,"rect":box,"icon":icon})
 return result
## An ID is only meaningful in the current editing workspace. The focus
## target and adopted cut numbers are not candidate-tile context badges.
func context_marks()->Dictionary:
 if host==null or host.game_camera_tabs==null or host.document==null:return {}
 var tab:Control=host.game_camera_tabs.get_current_tab_control()
 if host.workspace_mode==1 and tab==host.motion_tab and host.motion_panel!=null and host.selected_cut>=0:
  var result:Dictionary={}
  var keys:Array=host.motion_panel.shown_keys()
  for i in keys.size():result[str(keys[i].id)]={"kind":"motion","text":str(i+1),"number":i+1}
  return result
 if host.workspace_mode!=0 or host.trigger_workspace==null:return {}
 var region_id:=""
 if tab==host.trigger_workspace:region_id=host.trigger_workspace.selected_id
 elif tab==host.tracking_workspace:region_id=host.tracking_workspace.region_id()
 if region_id.is_empty():return {}
 var cut_id:=""
 for region:Dictionary in host.trigger_workspace.document.get("regions",[]):
  if region.id==region_id:cut_id=region.cut_id;break
 if cut_id.is_empty():return {}
 var cut:Dictionary={}
 for row:Dictionary in host.document.data.cuts:
  if row.id==cut_id:cut=row;break
 if cut.is_empty():return {}
 # Adoption replaces a candidate ID with a cut ID. Match the actual
 # registered camera, not merely its common target or its former array index.
 # A manually changed/adopted camera with no exact candidate has no badge.
 var ids:Array[String]=[]
 for candidate:Dictionary in host.candidates:
  if same_camera(candidate,cut):ids.append(str(candidate.id))
 if ids.size()!=1:return {}
 return {ids[0]:{"kind":"region","text":region_id}}

static func same_camera(candidate:Dictionary,cut:Dictionary)->bool:
 return candidate.get("ok",false) and candidate.target_id==cut.target_id and candidate.preset==cut.preset and C.vector3(candidate.camera).is_equal_approx(C.vector3(cut.camera)) and C.vector3(candidate.look_at).is_equal_approx(C.vector3(cut.look_at)) and is_equal_approx(float(candidate.fov),float(cut.fov)) and Presets.for_cut(candidate).id==Presets.for_cut(cut).id and is_equal_approx(float(candidate.get("manual_yaw",0)),float(cut.get("manual_yaw",0))) and is_equal_approx(float(candidate.get("manual_pitch",0)),float(cut.get("manual_pitch",0)))

func context_candidate_ids()->Array:
 return context_marks().keys()

func _process(_delta:float):
 # Region selections and mode switches can change without rebuilding the
 # candidate list. Update overlays and search pins only on actual changes.
 var current:=context_marks()
 if current==previous_context:return
 var pins_changed:=current.keys()!=previous_context.keys()
 previous_context=current
 queue_redraw()
 if pins_changed and host!=null and host.candidate_search!=null and not host.candidate_search.text.strip_edges().is_empty():
  host.filter_candidate_tiles.call_deferred()

func visible_context_badges()->Array[Dictionary]:
 var result:Array[Dictionary]=[]
 if list==null or host==null:return result
 var context:=context_marks()
 var font:=get_theme_default_font()
 var limit:=Rect2(Vector2.ZERO,list.size)
 var bar:=list.get_v_scroll_bar()
 if bar.visible:limit.size.x-=bar.size.x
 for i in mini(list.item_count,host.candidate_rows.size()):
  var id:String=host.candidate_rows[i].candidate.id
  if not context.has(id):continue
  var info:Dictionary=context[id]
  var icon:=icon_rect(i)
  var rect:=Rect2(icon.end.x-24,icon.position.y+3,21,21) if info.kind=="motion" else Badge.region_rect(font,info.text,icon)
  if rect.has_area() and icon.encloses(rect) and rect.intersects(limit):
   var badge:=info.duplicate();badge.index=i;badge.rect=rect;badge.icon=icon
   result.append(badge)
 return result

func _draw():
 var font:=get_theme_default_font()
 for badge in visible_badges():
  var r:Rect2=badge.rect
  draw_rect(r,BG)
  draw_string(font,r.position+Vector2(4,badge.font_size+1),badge.name,HORIZONTAL_ALIGNMENT_LEFT,r.size.x-8,badge.font_size,INK)
 for badge in visible_context_badges():
  if badge.kind=="motion":Badge.paint_motion(self,font,badge.rect.get_center(),badge.number)
  else:Badge.paint_region(self,font,badge.rect,badge.text)
