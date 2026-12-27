extends RefCounted
## Editor-only rules. Trigger and scene snapshots are pinned; no game camera mutations.
const R=preload("res://editor/TriggerRegions.gd")
const M=preload("res://editor/MotionPath.gd")
const C=preload("res://editor/Candidates.gd")
const P=preload("res://editor/CompositionPresets.gd")
const Composition=preload("res://editor/Composition.gd")
const SCHEMA="kamito-camera-tracking/1"
const POS=["fixed","relative","route"]
const GAZE=["focus","player"]
const MAX_STEP=.1
const MAX_SUBSTEPS=20

## Godot JSON parses integral tokens as floats. Hash the same numeric representation
## both in memory and after saved JSON has been read. The map semantic revision
## gates old pre-change snapshots instead of accepting stale fingerprints.
static func hash_value(v:Variant)->String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(v,"",true,true)),"",true,true).sha256_text()
static func doc_for(scene:Dictionary,trigger:Dictionary)->Dictionary:
	return {"schema":SCHEMA,"map_id":scene.map_id,"map_revision":scene.map_revision,"trigger_sha256":hash_value(trigger),"rules":[]}
static func cut_for(scene:Dictionary,id:String)->Dictionary:
	for c:Dictionary in scene.cuts:
		if c.id==id:return c
	return {}
static func target_for(scene:Dictionary,cut:Dictionary)->Dictionary:
	for t:Dictionary in scene.targets:
		if t.id==cut.get("target_id"):return t
	return {}
static func region_for(trigger:Dictionary,id:String)->Dictionary:
	for r:Dictionary in trigger.regions:
		if r.id==id:return r
	return {}
static func pin(scene:Dictionary,cut:Dictionary)->String:
	# The player-progress route has no temporal dwell. Ignore only that field
	# in its pin; all old no-dwell pins and geometric edit detection remain intact.
	var relevant:=cut.duplicate(true)
	for key in relevant.get("motion",{}).get("keys",[]):key.erase("dwell_seconds")
	return hash_value({"cut":relevant,"target":target_for(scene,cut)})
static func make(scene:Dictionary,region:Dictionary,position:String,gaze:String,baseline:Variant,axis:Variant)->Dictionary:
	var cut:=cut_for(scene,region.cut_id)
	return {"region_id":region.id,"cut_id":cut.id,"cut_sha256":pin(scene,cut),"position":position,"gaze":gaze,"baseline":baseline if position=="relative" else null,"axis":axis if position=="route" else null}
static func inside_anchor(p:Vector2,poly:PackedVector2Array,margin:float)->bool:
	return R.signed_distance(p,poly)>=margin
static func validate(doc:Variant,scene:Dictionary,trigger:Dictionary,adapter:Node3D)->Dictionary:
	if not doc is Dictionary or doc.get("schema")!=SCHEMA or doc.get("map_id")!=scene.map_id or doc.get("map_revision")!=scene.map_revision:return {"ok":false,"reason":"追従案・マップ版が不一致"}
	if doc.get("trigger_sha256")!=hash_value(trigger):return {"ok":false,"reason":"切替領域が変更されました。追従案を作り直してください"}
	var tr:=R.validate(trigger,scene)
	if not tr.ok:return {"ok":false,"reason":tr.error}
	if not doc.get("rules") is Array or doc.rules.size()>R.MAX_REGIONS:return {"ok":false,"reason":"追従ルール配列が不正"}
	var cache:Dictionary={}
	for row in doc.rules:
		if not row is Dictionary or not row.get("region_id") is String or cache.has(row.region_id):return {"ok":false,"reason":"領域IDが不正・重複"}
		var region:=region_for(trigger,row.region_id)
		if region.is_empty() or region.condition!="within" or row.get("cut_id")!=region.cut_id:return {"ok":false,"reason":"滞在中の領域・カット参照が不正"}
		var cut:=cut_for(scene,row.cut_id)
		var target:=target_for(scene,cut)
		if target.is_empty() or row.get("cut_sha256")!=pin(scene,cut):return {"ok":false,"reason":"参照カット・注視点が変更されました"}
		if row.get("position") not in POS or row.get("gaze") not in GAZE:return {"ok":false,"reason":"追従方式が不正"}
		var eye:=C.vector3(cut.camera)
		var ground:Dictionary=adapter.ground_at(M.flat(eye))
		if not ground.ok:return {"ok":false,"reason":ground.reason}
		var record:={"row":row.duplicate(true),"cut":cut.duplicate(true),"target":C.vector3(target.point),"height":eye.y-ground.point.y,"route":[],"length":0.0}
		if row.position=="relative":
			if not R.pair(row.get("baseline")) or not inside_anchor(R.point(row.baseline),tr.polygons[region.id],float(region.margin)):return {"ok":false,"reason":"基準人物位置を領域内で指定"}
			var baseline:Dictionary=adapter.target_at(R.point(row.baseline))
			if not baseline.ok:return {"ok":false,"reason":baseline.reason}
		elif row.get("baseline")!=null:return {"ok":false,"reason":"不要な基準位置"}
		if row.position=="route":
			if not cut.has("motion"):return {"ok":false,"reason":"動線付きカットが必要"}
			var a:Variant=row.get("axis")
			if not a is Array or a.size()!=2 or not R.pair(a[0]) or not R.pair(a[1]):return {"ok":false,"reason":"人物進行軸の始点・終点を指定"}
			var p0:=R.point(a[0]);var p1:=R.point(a[1])
			if p0.distance_to(p1)<.5:return {"ok":false,"reason":"進行軸は0.5m以上"}
			for p in [p0,p1]:
				if not inside_anchor(p,tr.polygons[region.id],float(region.margin)):return {"ok":false,"reason":"進行軸の両端を領域内で指定"}
				var t:Dictionary=adapter.target_at(p)
				if not t.ok:return {"ok":false,"reason":t.reason}
			var error:=M.structure(cut.motion)
			if not error.is_empty():return {"ok":false,"reason":error}
			var route:=M.route_points(cut.motion)
			record.route=route
			record.length=M.length(route)
			record.height_profile=M.prepare_height_profile(adapter,cut.motion,route)
			if not record.height_profile.ok:return record.height_profile
		elif row.get("axis")!=null:return {"ok":false,"reason":"不要な進行軸"}
		cache[row.region_id]=record
	return {"ok":true,"cache":cache}
static func progress(axis:Array,p:Vector2)->float:
	var a:=R.point(axis[0]);var b:=R.point(axis[1]);var v:=b-a
	return clampf((p-a).dot(v)/v.length_squared(),0,1)
static func pose(adapter:Node3D,record:Dictionary,player:Vector2)->Dictionary:
	var row:Dictionary=record.row
	var cut:Dictionary=record.cut
	var player_target:Dictionary=adapter.target_at(player)
	if not player_target.ok:return player_target
	var subject:Vector3=player_target.point if row.gaze=="player" else record.target
	var eye:=C.vector3(cut.camera)
	var f:=0.0
	var settings:Dictionary=M.settings(cut,{},0)
	if row.position=="relative":
		var flat:=M.flat(eye)+player-R.point(row.baseline)
		var ground:Dictionary=adapter.ground_at(flat)
		if not ground.ok:return ground
		eye=ground.point+Vector3.UP*float(record.height)
	elif row.position=="route":
		# Player progress, unlike loop elapsed time, does not use temporal dwell.
		f=progress(row.axis,player)
		var flat:=M.at(record.route,float(record.length)*f)
		var route_pose:=M.pose(adapter,cut,subject,flat,cut.motion.ground_height,cut.motion,f,record.height_profile)
		if not route_pose.ok:return route_pose
		route_pose["subject"]=C.array3(subject)
		route_pose["player"]=C.array3(player_target.point)
		route_pose["progress"]=f
		return route_pose
	var gaze:=C.vector3(cut.look_at)
	if row.position!="fixed" or row.gaze!="focus":
		var solved:=Composition.solve(eye,subject,settings.fov,settings.uv)
		if not solved.ok:return solved
		var adjusted:=Composition.adjust(eye,solved.look_at,settings.yaw,settings.pitch)
		if not adjusted.ok:return adjusted
		gaze=adjusted.look_at
	var check:Dictionary=adapter.validate(eye,subject,settings.fov,gaze)
	if not check.ok:return check
	return {"ok":true,"camera":C.array3(eye),"look_at":C.array3(gaze),"fov":settings.fov,"subject":C.array3(subject),"player":C.array3(player_target.point),"progress":f,"uv":[settings.uv.x,settings.uv.y]}
# Sequentially verify intermediate player progression and eye displacement.
# Sampled checks, not a continuous collision proof.
static func advance(adapter:Node3D,record:Dictionary,previous:Dictionary,player:Vector2)->Dictionary:
	if previous.is_empty():return pose(adapter,record,player)
	var old:=M.flat(C.vector3(previous.player))
	var required:=old.distance_to(player)
	if record.row.position=="route":
		var new_progress:=progress(record.row.axis,player)
		required=maxf(required,absf(new_progress-float(previous.progress))*float(record.length))
		required=maxf(required,M.vertical_step_bound(record.height_profile,float(previous.progress),new_progress))
	var n:=maxi(1,ceili(required/MAX_STEP))
	if n>MAX_SUBSTEPS:return {"ok":false,"reason":"移動が大きすぎます。仮人物を置き直してください"}
	var result:Dictionary={}
	for i in range(1,n+1):
		result=pose(adapter,record,old.lerp(player,float(i)/n))
		if not result.ok:return result
	return result
