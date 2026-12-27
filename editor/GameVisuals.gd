extends RefCounted
const LABELS=["未対応"]
var available=false
var reason="ゲーム固有演出アダプタ未登録"
var swell:RefCounted
func initialize(_adapter:Node3D)->bool:return false
func select_preset(_index:int):pass
func advance(_delta:float)->int:return 0
