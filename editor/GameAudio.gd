extends Node
var enabled=false
var reason="ゲーム音アダプタ未登録"
func set_enabled(on:bool)->bool:return not on
func suspend():pass
func tick(_a:Node3D,_listener:Vector3,_focused:bool,_delta:float,_swell:Variant)->bool:return false
