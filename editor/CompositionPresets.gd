extends RefCounted
## Stable single-subject anchor presets shared by GUI, CLI and handoff.
## The JSON order preserves the original 0,1,2 index contract.
const PATH := "res://editor/composition_presets.json"
static var cache: Array = []

static func _rows() -> Array:
	if cache.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if not parsed is Dictionary or parsed.get("schema") != "kamito-composition-presets/1" or not parsed.get("presets") is Array:
			push_error("Composition preset registry invalid")
			return []
		var ids: Dictionary = {}
		for i in parsed.presets.size():
			var row: Variant=parsed.presets[i]
			if not row is Dictionary or int(row.get("index",-1))!=i or not row.get("id") is String or ids.has(row.id) or not row.get("uv") is Array or row.uv.size()!=2:
				push_error("Composition preset entry invalid")
				return []
			ids[row.id]=true
		cache=parsed.presets
	return cache

static func all() -> Array:
	return _rows().duplicate(true)

static func by_index(index: int) -> Dictionary:
	var rows:=_rows()
	return rows[index].duplicate(true) if index>=0 and index<rows.size() else {}

static func by_id(id: String) -> Dictionary:
	for row: Dictionary in _rows():
		if row.id==id:return row.duplicate(true)
	return {}

static func for_cut(cut: Dictionary) -> Dictionary:
	if cut.has("composition_id"):
		return by_id(str(cut.composition_id))
	return by_index(int(cut.get("composition_index",0)))

static func anchor(row: Dictionary) -> Vector2:
	return Vector2(row.uv[0],row.uv[1])

static func stamp(cut: Dictionary, row: Dictionary) -> void:
	cut.composition_index=int(row.index)
	cut.composition_id=row.id
	cut.composition=row.label
	# Nominal subject point only; manual yaw/pitch can move the actual projection.
	cut.composition_uv=row.uv.duplicate()

static func metadata_valid(cut: Dictionary) -> bool:
	if cut.has("composition_index"):
		var value: Variant=cut.composition_index
		if not (value is int or value is float) or not is_finite(float(value)) or float(value)!=float(int(value)) or by_index(int(value)).is_empty():return false
	if cut.has("composition_id"):
		if not cut.composition_id is String or by_id(cut.composition_id).is_empty():return false
		if cut.has("composition_index") and int(cut.composition_index)!=int(by_id(cut.composition_id).index):return false
	if cut.has("composition_uv"):
		var row:=for_cut(cut)
		var uv: Variant=cut.composition_uv
		if row.is_empty() or not uv is Array or uv.size()!=2:return false
		for j in 2:
			if not (uv[j] is int or uv[j] is float) or not is_finite(float(uv[j])) or absf(float(uv[j])-float(row.uv[j]))>0.0000001:return false
	return true
