extends Node3D
var mode="proxy"
var role=""
var reason="実キャラクターアダプタ未登録"
var game_height=0.
func bind(_actors:Node,_cameras:Array[Camera3D],_adapter:Node3D,_sample:Camera3D):pass
func set_mode(real:bool)->bool:return not real
func is_present()->bool:return false
func hide_preview():pass
func present_tracking(_point:Vector3,_cam:Camera3D,_id:String,_epoch:Variant,_delta:float)->bool:return false
func present_static(_entry:Dictionary,_cam:Camera3D)->bool:return false
