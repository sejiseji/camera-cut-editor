extends Node
## Capture raw SubViewport texture AFTER actual rendering. No UI pixels/audio.
## A bounded queue keeps JPEG I/O and encoding off the editor thread.
const FPS:=20
const MAX_SECONDS:=60
const MAX_QUEUE:=6
const CAPTURE_SIZE:=Vector2i(640,360)
enum State { IDLE, RECORDING, FLUSHING, READY, ENCODING }
var state:=State.IDLE
var host:Control
var record_button:Button
var discard_button:Button
var dialog:FileDialog
var spool:=""
var started_us:=0
var last_slot:=-1
var total_slots:=0
var captured:=0
var dropped:=0
var readback_usec:Array[float]=[]
var queue:Array[Dictionary]=[]
var mutex:=Mutex.new()
var available:=Semaphore.new()
var writer:Thread
var closing:=false
var encoder:Thread
var encoder_log:Array=[]
var output:=""
var open_dialog_on_ready:=true
var last_result:Dictionary={}
func configure(owner:Control,parent:Control):
 host=owner
 record_button=host.button("録画開始",toggle,parent)
 record_button.tooltip_text="プレビュー画像だけを640×360・20fps・無音MP4で保存（最大60秒）"
 discard_button=host.button("破棄",discard,parent);discard_button.hide()
 dialog=FileDialog.new();dialog.access=FileDialog.ACCESS_FILESYSTEM;dialog.file_mode=FileDialog.FILE_MODE_SAVE_FILE
 dialog.filters=PackedStringArray(["*.mp4 ; MP4動画"]);dialog.current_file="camera-preview.mp4"
 var movies:=OS.get_system_dir(OS.SYSTEM_DIR_MOVIES)
 if not movies.is_empty() and DirAccess.dir_exists_absolute(movies):dialog.current_dir=movies
 dialog.file_selected.connect(func(path:String):save(path))
 dialog.canceled.connect(func():host.message("録画は保持しています。「保存」または「破棄」を選択"))
 add_child(dialog)
 RenderingServer.frame_post_draw.connect(on_frame)
func supported()->bool:
 return DisplayServer.get_name()!="headless" and OS.get_name()!="Web"
func toggle():
 match state:
  State.IDLE:start()
  State.RECORDING:stop()
  State.READY:dialog.popup_centered(Vector2i(650,400))
func capture_source()->SubViewport:
 return host.preview_capture_source()
func start()->bool:
 if state!=State.IDLE:return false
 if not supported():
  host.message("動画保存はネイティブ描画環境で利用できます");return false
 if capture_source()==null:
  host.message("先に有効なカメラプレビューを表示してください");return false
 spool=ProjectSettings.globalize_path("user://preview-recordings/%s-%s"%[Time.get_ticks_usec(),randi()])
 if DirAccess.make_dir_recursive_absolute(spool)!=OK:
  host.message("録画用一時フォルダを作成できません");return false
 queue=[];closing=false;available=Semaphore.new()
 captured=0;dropped=0;last_slot=-1;total_slots=0;readback_usec=[]
 writer=Thread.new()
 if writer.start(writer_loop)!=OK:
  writer=null;clean_spool();host.message("録画スレッドを開始できません");return false
 started_us=Time.get_ticks_usec();state=State.RECORDING;last_result={}
 host.message("録画中：プレビューのみ・20fps・最大60秒")
 refresh_buttons()
 return true
func writer_loop()->int:
 var error:=OK
 while true:
  available.wait()
  mutex.lock()
  var item:Dictionary=queue.pop_front() if not queue.is_empty() else {}
  var done:bool=closing and queue.is_empty()
  mutex.unlock()
  if not item.is_empty() and error==OK:
   var path:=spool.path_join("frame_%06d.jpg"%item.slot)
   error=item.image.save_jpg(path,.92)
  if done:return error
 return error
func on_frame():
 if state!=State.RECORDING:return
 var slot:=int((Time.get_ticks_usec()-started_us)*FPS/1000000)
 if slot>=FPS*MAX_SECONDS:
  stop();return
 if slot<=last_slot:return
 var viewport:=capture_source()
 if viewport==null:
  stop()
  return
 var skipped:=maxi(0,slot-last_slot-1)
 last_slot=slot;dropped+=skipped
 mutex.lock()
 var full:=queue.size()>=MAX_QUEUE
 mutex.unlock()
 if full:dropped+=1;return
 var began:=Time.get_ticks_usec()
 var image:=viewport.get_texture().get_image()
 readback_usec.append(float(Time.get_ticks_usec()-began))
 if image==null or image.is_empty() or image.get_size()!=CAPTURE_SIZE:
  dropped+=1;return
 mutex.lock();queue.append({"slot":slot,"image":image});mutex.unlock()
 available.post();captured+=1
func stop(show_save:=true):
 if state!=State.RECORDING:return
 total_slots=clampi(maxi(last_slot+1,ceili((Time.get_ticks_usec()-started_us)*FPS/1000000.0)),1,FPS*MAX_SECONDS)
 state=State.FLUSHING;open_dialog_on_ready=show_save
 mutex.lock();closing=true;mutex.unlock();available.post()
 host.message("録画フレームを保存中…")
 refresh_buttons()
func save(path:String)->bool:
 if state!=State.READY:return false
 if not path.is_absolute_path() or not path.to_lower().ends_with(".mp4") or FileAccess.file_exists(path):
  host.message("新しいMP4ファイル名を指定してください（上書きしません）");return false
 output=path;encoder_log=[];encoder=Thread.new()
 state=State.ENCODING
 var helper:=ProjectSettings.globalize_path("res://tools/preview_encode.py")
 var arguments:=PackedStringArray([helper,spool,output,str(total_slots)])
 if encoder.start(func():return OS.execute("python3",arguments,encoder_log,true))!=OK:
  state=State.READY;encoder=null;host.message("MP4書出しを開始できません");refresh_buttons();return false
 host.message("MP4をバックグラウンドで生成中…")
 refresh_buttons()
 return true
func discard():
 if state!=State.READY:return
 clean_spool();state=State.IDLE;host.message("録画を破棄しました");refresh_buttons()
func clean_spool():
 if spool.is_empty():return
 # Only our own uniquely created recording folder; no recursive arbitrary paths.
 for name in DirAccess.get_files_at(spool):
  if name.begins_with("frame_") and name.ends_with(".jpg"):DirAccess.remove_absolute(spool.path_join(name))
 DirAccess.remove_absolute(spool);spool=""
func refresh_buttons():
 if record_button==null:return
 var title:String=["録画開始","停止して保存","処理中…","保存","書出中…"][state]
 if state==State.RECORDING:title="停止して保存 %.0f秒"%[float(Time.get_ticks_usec()-started_us)/1000000.0]
 if record_button.text!=title:record_button.text=title
 record_button.disabled=state in [State.FLUSHING,State.ENCODING] or (state==State.IDLE and (not supported() or capture_source()==null))
 discard_button.visible=state==State.READY
func _process(_delta:float):
 if host==null:return
 if state==State.FLUSHING and writer!=null and not writer.is_alive():
  var error:int=writer.wait_to_finish();writer=null
  if error!=OK or captured<1:
   clean_spool();state=State.IDLE;host.message("有効な録画フレームを保存できません")
  else:
   state=State.READY;host.message("録画 %.1f秒：保存先を指定してください"%[float(total_slots)/FPS])
   if open_dialog_on_ready:dialog.popup_centered(Vector2i(650,400))
 if state==State.ENCODING and encoder!=null and not encoder.is_alive():
  var code:int=encoder.wait_to_finish();encoder=null
  var log:=str(encoder_log[0]).strip_edges() if not encoder_log.is_empty() else ""
  if code==0 and FileAccess.file_exists(output):
   last_result={"ok":true,"output":output,"frames":total_slots,"captured":captured,"held":total_slots-captured,"readback_usec":readback_usec.duplicate(),"details":log}
   clean_spool();state=State.IDLE;host.message(log+" ／ "+output.get_file())
  else:
   last_result={"ok":false,"details":log}
   state=State.READY;host.message("MP4保存失敗：録画は保持しています。"+(log.left(220) if not log.is_empty() else "Python 3 と FFmpeg または macOS開発ツールを確認してください"))
 refresh_buttons()
func _exit_tree():
 if writer!=null:
  mutex.lock();closing=true;mutex.unlock();available.post();writer.wait_to_finish();writer=null
 if encoder!=null:encoder.wait_to_finish();encoder=null
 clean_spool()
