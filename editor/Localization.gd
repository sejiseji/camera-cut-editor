extends RefCounted
const Catalog=preload("res://editor/CatalogTranslation.gd")
const LOCALES=["ja","en","zh_CN","pt_BR","es","ru"]
const NAMES=["日本語","English","简体中文","Português BR","Español","Русский"]
const CONFIG="user://camera-editor-language.cfg"
const CATALOG="res://editor/locales.json"
static var translations:Dictionary={}
static var current:="ja"
static var initialized:=false
static var fonts:Dictionary={}

static func normalize(value:String)->String:
 var code:=value.replace("-","_").to_lower()
 if code.begins_with("zh") and not ("tw" in code or "hk" in code or "hant" in code):return "zh_CN"
 var lang:=code.get_slice("_",0)
 if lang=="pt":return "pt_BR"
 if lang in ["ja","en","es","ru"]:return lang
 return "en"

static func install()->String:
 if initialized:return current
 var rows:Variant=JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
 if not rows is Dictionary:
  push_error("Missing editor language catalog")
  rows={}
 for language:String in LOCALES:
  var resource:=Catalog.new()
  resource.setup(language,rows)
  translations[language]=resource
  TranslationServer.add_translation(resource)
 initialized=true
 var test_locale:=OS.get_environment("CAMERA_EDITOR_TEST_LOCALE")
 if not test_locale.is_empty():
  set_language(normalize(test_locale),false);return current
 set_language(read_preference(CONFIG,OS.get_locale()),false)
 return current

static func read_preference(path:String,os_locale:String)->String:
 var config:=ConfigFile.new()
 var preferred:=os_locale
 if config.load(path)==OK:preferred=str(config.get_value("editor","language",preferred))
 return normalize(preferred)

static func save_preference(path:String,language:String)->Error:
 var config:=ConfigFile.new()
 config.set_value("editor","language",language if language in LOCALES else "en")
 return config.save(path)

static func set_language(language:String,persist:=true)->void:
 current=language if language in LOCALES else "en"
 TranslationServer.set_locale(current)
 if persist and OS.get_environment("CAMERA_EDITOR_TEST_LOCALE").is_empty():
  var err:=save_preference(CONFIG,current)
  if err!=OK:push_warning("Editor language could not be saved: "+error_string(err))

static func display(value:String)->String:
 return str(translations[current].display(value)) if translations.has(current) else value

static func aliases(value:String)->String:
 var result:=value
 for language:String in LOCALES:
  if language!="ja" and translations.has(language):
   result+=" "+translations[language].display(value)
 return result

## Godot 4.8 FileDialog currently disables auto translation on its file
## lists itself. Keep it explicit for user names/paths and future engine builds.
static func protect_dialogs(node:Node,in_dialog:=false)->void:
 var file_context:bool=in_dialog or node is FileDialog
 if file_context and (node is ItemList or node is Tree or node is LineEdit):
  node.auto_translate_mode=Node.AUTO_TRANSLATE_MODE_DISABLED
 for child in node.get_children(true):protect_dialogs(child,file_context)

static func font_for(language:String)->SystemFont:
 var group:="zh" if language=="zh_CN" else ("ja" if language=="ja" else "latin")
 if fonts.has(group):return fonts[group]
 var font:=SystemFont.new()
 font.font_names=PackedStringArray(["PingFang SC","Noto Sans CJK SC","Microsoft YaHei","Hiragino Sans GB","sans-serif"] if group=="zh" else (["Hiragino Sans","Noto Sans CJK JP","sans-serif"] if group=="ja" else ["Arial","Helvetica","DejaVu Sans","sans-serif"]))
 var symbols:=SystemFont.new()
 symbols.font_names=PackedStringArray(["Apple Symbols","Segoe UI Symbol","Noto Sans Symbols 2","DejaVu Sans"])
 var latin:=SystemFont.new()
 latin.font_names=PackedStringArray(["Arial","Helvetica","DejaVu Sans","sans-serif"])
 var cjk:=SystemFont.new()
 cjk.font_names=PackedStringArray(["PingFang SC","Noto Sans CJK SC","Hiragino Sans GB","Microsoft YaHei","sans-serif"])
 var jp:=SystemFont.new()
 jp.font_names=PackedStringArray(["Hiragino Sans","Noto Sans CJK JP","Meiryo","sans-serif"])
 font.fallbacks=[symbols] if group=="ja" else [symbols,latin,cjk,jp]
 fonts[group]=font
 return font
