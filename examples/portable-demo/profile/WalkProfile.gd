extends RefCounted
## Compatibility entrypoint for the editor's walkability interface.
func walkable(adapter:Node3D,point:Vector2)->bool:return adapter.walkable(point)
