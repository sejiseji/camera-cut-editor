extends SceneTree
const T = preload("res://editor/Thumbnails.gd")
var failures:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
 print(("PASS " if ok else "FAIL ")+label);failures+=int(not ok)
func drain(thumb:Node):
 while not thumb.cache_writes.is_empty():
  await process_frame;thumb.reap_cache_writes()
func run():
 var thumb:=T.new();root.add_child(thumb);thumb.set_process(false)
 thumb.configure(root.world_3d,"test-map")
 var dir:=OS.get_environment("DEMO_OUT").path_join("thumbnail-cache")
 ck(DirAccess.make_dir_recursive_absolute(dir)==OK,"new test cache directory")
 thumb.cache_dir=dir
 var image:=Image.create(256,144,false,Image.FORMAT_RGBA8)
 for y in 144:
  for x in 256:
   image.set_pixel(x,y,Color8((x*31+y*19)%256,(x*x+y)%256,(y*y+x)%256,255))
 var reference:=dir.path_join("reference.png")
 ck(image.save_png(reference)==OK,"sync reference")
 for i in 12:
  var key:="async_%03d"%i
  ck(thumb.queue_cache_write(key,image),"enqueue distinct immutable image")
  await drain(thumb)
  ck(FileAccess.get_sha256(reference)==FileAccess.get_sha256(dir.path_join(key+".png")),"async PNG exact bytes")
 var cut:={"camera":[1,2,3],"look_at":[0,1,5],"fov":55.}
 thumb.actor_revision="layout-A";var key_a:=thumb.key_for(cut)
 ck(thumb.queue_cache_write(key_a,image),"cache old generation")
 await drain(thumb)
 thumb.actor_revision="layout-B";var key_b:=thumb.key_for(cut)
 ck(key_a!=key_b and not FileAccess.file_exists(dir.path_join(key_b+".png")),"separate actor generation key")
 ck(thumb.queue_cache_write(key_b,image),"cache new generation")
 await drain(thumb)
 # No native render: exercise only disk hit in headless, with processing disabled.
 thumb.unavailable=false
 ck(thumb.request(cut)==key_b and thumb.cache.has(key_b) and thumb.pending.is_empty(),"disk hit for current generation")
 thumb.actor_revision="layout-A"
 ck(thumb.request(cut)==key_a and thumb.cache.has(key_a) and thumb.pending.is_empty(),"old generation can be safely reused")
 var accepted:=0
 for i in 40:
  accepted+=int(thumb.queue_cache_write("burst_%03d"%i,image))
  ck(thumb.cache_writes.size()<=T.MAX_CACHE_WRITES,"bounded pending writes")
 ck(accepted>=1,"burst queues optional cache jobs")
 thumb.queue_free();await process_frame
 ck(not is_instance_valid(thumb),"exit joined cache workers")
 var temps:=0
 for f in DirAccess.open(dir).get_files():temps+=int(f.ends_with(".tmp"))
 ck(temps==0,"no partial PNG files after exit")
 print("THUMB_CACHE_WORKER failures=",failures," accepted=",accepted)
 quit(1 if failures else 0)
