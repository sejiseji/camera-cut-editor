extends SceneTree
## Real UI input and visual state; same test can make six native SubViewport PNGs.
var ui:Control
var display:Viewport
var checks:=0
var failures:=0
var screenshot_dir:=OS.get_environment("LOCALE_SCREEN_DIR")
const LOCALES=["ja","en","zh_CN","pt_BR","es","ru"]
const EXPECTED=["カット新規","New cut","新建镜头","Novo corte","Nuevo corte","Новый кадр"]
func _initialize():call_deferred("run")
func ck(ok:bool,note:String):
 checks+=1;failures+=int(not ok);print(("PASS " if ok else "FAIL ")+note)
func tick():
 for i in 5:await process_frame
func click(p:Vector2):
 for down in [true,false]:
  var e:=InputEventMouseButton.new()
  e.button_index=MOUSE_BUTTON_LEFT;e.pressed=down;e.position=p;e.global_position=p;e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
  display.push_input(e,true);await process_frame
 await tick()
func inside(c:Control)->bool:
 return c.is_visible_in_tree() and Rect2(Vector2.ZERO,display.get_visible_rect().size+Vector2.ONE).encloses(c.get_global_rect())
func resize_to(p:Vector2i):
 if display is Window:display.size=p
 else:display.size=p
 await tick()
func first_button(node:Node,source:String)->Button:
 if node is Button and node.text==source:return node
 for child in node.get_children():
  var found:=first_button(child,source)
  if found!=null:return found
 return null
func translated_surface(node:Node,rows:Array[String]):
 if node is Control and node.is_visible_in_tree():
  if node is Button or node is Label:rows.append(str(node.tr(node.text)))
  if node is LineEdit:rows.append(str(node.tr(node.placeholder_text)))
  if node is ItemList:
   for i in node.item_count:rows.append(str(node.tr(node.get_item_text(i))))
 for child in node.get_children():translated_surface(child,rows)
func file_lists(n:Node,output:Array):
 if n is ItemList:output.append(n)
 for child in n.get_children(true):file_lists(child,output)

func test_dialog_names(localization:Script):
 var tmp:=OS.get_temp_dir().path_join("camera-filenames-"+str(OS.get_process_id()))
 DirAccess.make_dir_recursive_absolute(tmp.path_join("構図"))
 var user_file:=tmp.path_join("新規.json")
 var fixture:=FileAccess.open(user_file,FileAccess.WRITE);fixture.store_string("{}");fixture.close()
 var dialog:=FileDialog.new();dialog.access=FileDialog.ACCESS_FILESYSTEM;dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE
 display.add_child(dialog)
 localization.protect_dialogs(dialog)
 dialog.current_dir=tmp;dialog.current_file="新規.json"
 dialog.invalidate()
 if DisplayServer.get_name()=="headless":
  dialog.popup_centered(Vector2i(500,300));await tick()
 var lists:Array=[];file_lists(dialog,lists)
 ck(not lists.is_empty() and lists.all(func(l):return l.auto_translate_mode==Node.AUTO_TRANSLATE_MODE_DISABLED),"real FileDialog lists never auto-translate user file names")
 ck(dialog.current_file=="新規.json" and dialog.current_dir==tmp,"real FileDialog retains Japanese current file and directory")
 if DisplayServer.get_name()=="headless":
  var names:Array=[]
  for listing:ItemList in lists:
   for index in listing.item_count:names.append(listing.get_item_text(index))
  ck("構図" in names and "新規.json" in names,"actual FileDialog directory rows retain exact Japanese names")
 else:
  # Native minimized screenshot run avoids opening a file dialog; the same
  # controls are checked for their disabled translation mode and raw fields.
  print("SKIP native FileDialog row enumeration; verified in headless fixture")
 dialog.hide();dialog.queue_free();await tick()
 DirAccess.remove_absolute(user_file);DirAccess.remove_absolute(tmp.path_join("構図"));DirAccess.remove_absolute(tmp)
func run():
 # Native runs use a minimized empty host plus an independent 2D target.
 # No ordinary game/editor window is presented and audio uses Dummy.
 display=root
 if DisplayServer.get_name()=="headless":root.size=Vector2i(1180,850)
 else:
  root.unfocusable=true;root.mode=Window.MODE_MINIMIZED
  var isolated:=SubViewport.new()
  isolated.size=Vector2i(1180,850);isolated.render_target_update_mode=SubViewport.UPDATE_ALWAYS
  root.add_child(isolated);display=isolated
 ui=load("res://editor/Editor.tscn").instantiate()
 display.add_child(ui)
 if DisplayServer.get_name()!="headless":root.mode=Window.MODE_MINIMIZED
 for i in 4000:
  if ui.status!=null and ui.status.text.contains("俯瞰図"):break
  await process_frame
 await physics_frame;await tick()
 var selector:Variant=ui.get("language_selector")
 ck(selector is OptionButton and inside(selector),"visible language selector on actual initial UI")
 ck(str(TranslationServer.translate("カット新規"))==EXPECTED[0],"Japanese default test locale")
 if not selector is OptionButton:
  print("LOCALE_UI ",checks," checks ",failures," failures");quit(1);return
 # Click the real selector. Popup item_selected is then emitted via standard
 # OptionButton signal: native menu hit testing is intentionally not simulated.
 await click(selector.get_global_rect().get_center())
 ck(selector.get_popup().visible,"pointer opens the actual language popup")
 var popup:PopupMenu=selector.get_popup()
 # Native PopupMenu's item activation signal, after genuine pointer open.
 # Hidden host windows do not receive OS keyboard focus reliably.
 popup.index_pressed.emit(1);await tick()
 ck(selector.selected==1 and TranslationServer.get_locale()=="en","actual popup activation signal changes editor language")
 selector.select(0);selector.item_selected.emit(0);await tick()
 if popup.visible:popup.hide()
 ck(selector.item_count==6,"six native names offered")
 var localization:Script=load("res://editor/Localization.gd")
 var temporary:=OS.get_temp_dir().path_join("camera-translation-test-"+str(OS.get_process_id())+".cfg")
 ck(localization.read_preference(temporary,"ja_JP")=="ja" and localization.read_preference(temporary,"fr_FR")=="en" and localization.read_preference(temporary,"zh_TW")=="en","OS language and unsupported locale fallback")
 ck(localization.save_preference(temporary,"pt_BR")==OK and localization.read_preference(temporary,"ja_JP")=="pt_BR","saved preference wins across fresh config load")
 DirAccess.remove_absolute(temporary)
 selector.select(1);selector.item_selected.emit(1);await tick()
 await test_dialog_names(localization)
 selector.select(0);selector.item_selected.emit(0);await tick()
 var source_button:=first_button(ui,"カット新規")
 ck(source_button!=null,"canonical Japanese label kept as source key")
 ui.mark_target(Vector2(-1.5,12),Vector2(0,1))
 var chosen:=-1
 for i in ui.candidate_rows.size():
  if ui.candidate_rows[i].candidate.ok:chosen=i;break
 if chosen<0:quit(2);return
 ui.choose_candidate(chosen);await tick()
 var before:=JSON.stringify(ui.document.data)
 var selected:String=ui.working_cut.id
 var candidate_keys:Array=[]
 for row in ui.candidate_rows:candidate_keys.append(row.candidate.id)
 if not screenshot_dir.is_empty() and DisplayServer.get_name()!="headless":
  for elapsed in 180:
   if ui.thumbs.pending.is_empty() and not ui.thumbs.active:break
   RenderingServer.force_draw(false);await process_frame
 var baseline_cuts:=0
 for i in LOCALES.size():
  if not selector.get_popup().visible:
   await click(selector.get_global_rect().get_center())
  selector.get_popup().index_pressed.emit(i);await tick()
  if selector.get_popup().visible:selector.get_popup().hide()
  await tick()
  var lang:String=LOCALES[i]
  ck(TranslationServer.get_locale()==lang,"language switch "+lang)
  ck(str(source_button.tr(source_button.text))==EXPECTED[i],"localized visible New cut "+lang)
  var caption:=str(TranslationServer.translate("有効 7 / 棄却 3"))
  ck(caption.contains("7") and caption.contains("3") and (lang=="ja" or not caption.contains("棄却")),"interpolated counts "+lang)
  var composite:=str(TranslationServer.translate("有効 7 / 棄却 3 ・選択済み2件"))
  ck(composite.contains("7") and composite.contains("3") and composite.contains("2") and (lang=="ja" or not composite.contains("棄却")),"composite counts "+lang)
  ck(str(TranslationServer.translate("/tmp/遠景.json"))=="/tmp/遠景.json","opaque filename remains unchanged "+lang)
  var source:="動線往復 · 1.0 / 4.0秒 · FOV 55.0° · 地上高1.8m"
  var motion_caption:=str(TranslationServer.translate(source))
  ck(motion_caption.contains("1.0") and motion_caption.contains("4.0") and (lang=="ja" or motion_caption!=source),"optional empty motion suffix translates "+lang)
  var raw_name:="/tmp/構図/新規.json"
  var saved:=str(TranslationServer.translate("保存しました: "+raw_name))
  ck(saved.contains(raw_name) and (lang=="ja" or not saved.begins_with("保存しました")),"saved status translates without changing path "+lang)
  var raw_diagnostic:="構図"
  var diagnostic:=str(TranslationServer.translate("出力失敗: "+raw_diagnostic))
  ck(diagnostic.ends_with(raw_diagnostic),"opaque diagnostic capture preserved "+lang)
  var shot:="01  景観・俯瞰  2.0秒"
  var shot_label:=str(TranslationServer.translate(shot))
  ck((lang=="ja" or not shot_label.contains("景観")) and shot_label.contains("2.0"),"composite shot display translated "+lang)

  var started:=Time.get_ticks_usec()
  var aliases:=str(TranslationServer.translate("近景")).to_lower()
  for row in ui.candidate_rows:ui.candidate_matches(row.candidate,aliases)
  var first_us:=Time.get_ticks_usec()-started
  started=Time.get_ticks_usec()
  for sweep in 10:
   for row in ui.candidate_rows:ui.candidate_matches(row.candidate,aliases)
  print("LOCALE_SEARCH ",lang," candidates=",ui.candidate_rows.size()," first_us=",first_us," warm_us_per_sweep=",float(Time.get_ticks_usec()-started)/10.)

  ck(ui.candidate_rows.any(func(r):return ui.candidate_matches(r.candidate,aliases)),"localized camera search "+lang)
  ck(JSON.stringify(ui.document.data)==before and ui.working_cut.id==selected and candidate_keys==ui.candidate_rows.map(func(r):return r.candidate.id),"locale does not alter data or candidate identity "+lang)
  await resize_to(Vector2i(700,650))
  ck(inside(selector) and inside(ui.map_canvas) and inside(ui.add_button) and inside(ui.workspace_nav),"700x650 key actions and canvas fit "+lang)
  print("NARROW ",lang," root=",display.get_visible_rect()," nav=",ui.workspace_nav.get_global_rect()," map=",ui.map_canvas.get_global_rect()," adopt=",ui.add_button.get_global_rect())
  var strings:Array[String]=[];translated_surface(ui,strings)
  var font:Font=ui.get_theme_default_font()
  var missing:={}
  for st in strings:
   for c in st:
    var cp:=c.unicode_at(0)
    if cp>=32 and not font.has_char(cp):missing[c]=true
  ck(missing.is_empty(),"visible font glyphs "+lang+" "+str(missing.keys()))
  if not screenshot_dir.is_empty() and DisplayServer.get_name()!="headless":
   RenderingServer.force_draw(false)
   await process_frame
   var narrow:Image=display.get_texture().get_image()
   if lang in ["pt_BR","ru"]:narrow.save_png(screenshot_dir.path_join("narrow-"+lang+".png"))
   await resize_to(Vector2i(1180,850))
   RenderingServer.force_draw(false)
   await process_frame
   var im:Image=display.get_texture().get_image()
   im.save_png(screenshot_dir.path_join("locale-"+lang+".png"))
  await click(ui.workspace_mode_buttons[0].get_global_rect().get_center())
  ck(ui.workspace_mode==0 and ui.trigger_workspace.active,"game mode remains reachable "+lang)
  await click(ui.workspace_mode_buttons[1].get_global_rect().get_center())
  ck(ui.workspace_mode==1,"cinematic mode remains reachable "+lang)
  baseline_cuts+=int(ui.document.data.cuts.size())
 ck(baseline_cuts==0 and JSON.stringify(ui.document.data)==before,"mode switches do not create an implicit camera")
 selector.select(0);selector.item_selected.emit(0);await tick()
 ck(str(source_button.tr(source_button.text))==EXPECTED[0],"return to Japanese")
 print("LOCALE_UI ",checks," checks ",failures," failures")
 quit(int(failures>0))
