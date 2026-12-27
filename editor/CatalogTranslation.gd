extends Translation
## Display-only TranslationServer adapter. Exact strings first, then interpolated
## source templates, then longest-first UI fragments for existing composite labels.
## Never writes localized strings into documents, candidate IDs or exported JSON.
var catalog_rows:Dictionary={}
var templates:Array=[]
var fragments:RegEx
var japanese:RegEx
var tokens:RegEx
var cache:Dictionary={}
var untranslated:Dictionary={}
# Only these arguments are generated presentation phrases, never user paths,
# authored IDs, filenames or error diagnostics.
const UI_ARGUMENTS={
 "%02d  %s  %.1f秒":[2],
 "%d:%s・%.0f°/%.1fm%s":[2,5],
 "カメラ基準で%sへ %.2fm移動":[1],
 "主人公 約%.2fm / %s（構図判定は色影）":[2],
 "動線往復 · %.1f / %.1f秒 · FOV %.1f° · 地上高%.1fm%s":[5]
}

static func escaped(value:String)->String:
 var result:=""
 for c in value:
  if c in "\\.^$|?*+()[]{}":result+="\\"
  result+=c
 return result

func setup(language:String,rows:Dictionary)->void:
 locale=language
 tokens=RegEx.create_from_string("%(?:[0-9]+)?(?:\\.[0-9]+)?[sdfx]")
 japanese=RegEx.create_from_string("[\\x{3040}-\\x{30ff}\\x{3400}-\\x{9fff}]")
 if language=="ja":return
 var alternatives:Array[String]=[]
 for source:String in rows:
  var destination:String=str(rows[source].get(language,""))
  if destination.is_empty():continue
  catalog_rows[source]=destination
  var source_tokens:=tokens.search_all(source)
  if not source_tokens.is_empty():
   var expression:="";var start:=0
   for token in source_tokens:
    expression+=escaped(source.substr(start,token.get_start()-start))
    expression+="(.*?)" if token.get_string().ends_with("s") else "([-+]?\\d+(?:\\.\\d+)?)"
    start=token.get_end()
   expression+=escaped(source.substr(start))
   var pattern:=RegEx.create_from_string(expression)
   var whole:=RegEx.create_from_string("^"+expression+"$")
   templates.append({"whole":whole,"pattern":pattern,"source":source,"destination":destination})
  elif japanese.search(source)!=null and source.length()>1:
   alternatives.append(source)
 templates.sort_custom(func(a,b):return a.source.length()>b.source.length())
 alternatives.sort_custom(func(a,b):return a.length()>b.length())
 if not alternatives.is_empty():
  var expanded:Array[String]=[]
  for source in alternatives:expanded.append(escaped(source))
  fragments=RegEx.create_from_string("|".join(expanded))

func interpolate(row:Dictionary,m:RegExMatch)->String:
 var target:String=row.destination
 var target_tokens:=tokens.search_all(target)
 if target_tokens.size()!=m.get_group_count():return m.get_string()
 for i in range(target_tokens.size()-1,-1,-1):
  var token:RegExMatch=target_tokens[i]
  var captured:=m.get_string(i+1)
  # Opaque captured paths, file names, diagnostics and IDs remain verbatim.
  if i+1 in UI_ARGUMENTS.get(row.source,[]):captured=display(captured)
  target=target.substr(0,token.get_start())+captured+target.substr(token.get_end())
 return target

func display(value:String)->String:
 if locale=="ja" or value.is_empty():return value
 if catalog_rows.has(value):return catalog_rows[value]
 if cache.has(value):return cache[value]
 if japanese.search(value)==null:return value
 for row in templates:
  var matched:RegExMatch=row.whole.search(value)
  if matched!=null:
   var converted:=interpolate(row,matched)
   if cache.size()<4096:cache[value]=converted
   return converted
 # Don't partially translate paths and raw filenames. Exact UI format templates
 # above can still translate their surrounding explanation.
 if value.contains("res://") or value.contains("user://") or value.contains(".json") or value.contains(".mp4") or value.begins_with("/") or value.contains(":\\"):return value
 # Collect non-overlapping source spans. This covers labels assembled
 # from several formatted values without translating translated Chinese text.
 var spans:Array=[]
 for row in templates:
  for m:RegExMatch in row.pattern.search_all(value):
   var lo:=m.get_start();var hi:=m.get_end()
   if not spans.any(func(span):return lo<span.hi and hi>span.lo):
    spans.append({"lo":lo,"hi":hi,"text":interpolate(row,m)})
 if fragments!=null:
  for m:RegExMatch in fragments.search_all(value):
   var lo:=m.get_start();var hi:=m.get_end()
   if not spans.any(func(span):return lo<span.hi and hi>span.lo):
    spans.append({"lo":lo,"hi":hi,"text":catalog_rows[m.get_string()]})
 spans.sort_custom(func(a,b):return a.lo>b.lo)
 var translated:=value
 for span in spans:
  translated=translated.substr(0,span.lo)+str(span.text)+translated.substr(span.hi)
 if japanese.search(translated)!=null and translated==value and untranslated.size()<128:untranslated[value]=true
 if cache.size()<4096:cache[value]=translated
 return translated

func _get_message(src_message:StringName,_context:StringName)->StringName:
 return StringName(display(String(src_message)))
