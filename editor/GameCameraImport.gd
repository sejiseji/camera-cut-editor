extends RefCounted
## No legacy camera importer for the sample/portable profile.
static func load_reference(_root_path:String="res://")->Dictionary:
 return {"ok":false,"error":"既存カメラ取込は対象ゲーム専用アダプタが必要です"}
static func compatible_legacy(_a:Dictionary,_b:Dictionary)->bool:return false
