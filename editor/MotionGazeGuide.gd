extends RefCounted
## This cache represents actual validated optical gaze, never path tangent.
## One incremental build is bounded by MAX_SAMPLES and never runs from draw.
const Motion=preload("res://editor/MotionPath.gd")
const Candidates=preload("res://editor/Candidates.gd")
const MAX_SAMPLES:=96
const BATCH:=6
const SCREEN_SPACING:=44.0
const ARROW_LENGTH:=19.0
const COLOR:=Color("ff9b86")
var points:Array[Dictionary]=[]
var job:Dictionary={}
var index:=0
var evaluated:=0
var completed_builds:=0
var omitted:=0
func clear():
 points=[];job={};index=0;omitted=0
func begin(cut:Dictionary,subject:Vector3,motion:Dictionary):
 clear()
 if cut.is_empty() or motion.is_empty() or not subject.is_finite() or not Motion.structure(motion,false).is_empty():return
 var path:=Motion.route_points(motion)
 var length:=Motion.length(path)
 if path.size()<2 or length<=0:return
 var count:=clampi(ceili(length/.25)+1,7,MAX_SAMPLES)
 job={"cut":cut.duplicate(true),"subject":subject,"motion":motion.duplicate(true),"path":path,"length":length,"count":count}
func sample(adapter:Node3D)->bool:
 if job.is_empty():return true
 var m:Dictionary=job.motion
 if not job.has("height_profile"):
  job.height_profile=Motion.prepare_height_profile(adapter,m,job.path)
  if not job.height_profile.ok:
   omitted=int(job.count);job={};completed_builds+=1;return true
 var until:=mini(index+BATCH,int(job.count))
 while index<until:
  var fraction:=float(index)/(int(job.count)-1)
  var at:=Motion.at(job.path,float(job.length)*fraction)
  var pose:=Motion.pose(adapter,job.cut,job.subject,at,m.ground_height,m,fraction,job.height_profile)
  evaluated+=1
  var row:=optical_row(pose)
  if not row.is_empty():
   row.fraction=fraction;points.append(row)
  else:omitted+=1
  index+=1
 if index>=int(job.count):
  job={};completed_builds+=1;return true
 return false
static func optical_row(pose:Dictionary)->Dictionary:
 if not pose.get("ok",false):return {}
 var eye:=Candidates.vector3(pose.camera)
 var look:=Candidates.vector3(pose.look_at)
 if not eye.is_finite() or not look.is_finite():return {}
 var gaze:=look-eye
 if gaze.length()<.001:return {}
 var flat:=Motion.flat(gaze)
 if flat.length()/gaze.length()<.05:return {}
 return {"point":Motion.flat(eye),"direction":flat.normalized()}
func screen_arrows(canvas:Control,exclusions:Array[Vector2]=[])->Array[Dictionary]:
 var result:Array[Dictionary]=[]
 var occupied:Array[Vector2]=[]
 var clip:=Rect2(Vector2.ZERO,canvas.size).grow(-5)
 for row in points:
  var start:Vector2=canvas.screen_at(row.point)
  var projected:Vector2=canvas.screen_at(row.point+row.direction)-start
  if not projected.is_finite() or projected.length()<.001:continue
  var end:=start+projected.normalized()*ARROW_LENGTH
  if not clip.has_point(start) or not clip.has_point(end):continue
  var blocked:=false
  for ex in exclusions:
   if Geometry2D.get_closest_point_to_segment(ex,start,end).distance_to(ex)<15:
    blocked=true;break
  if blocked:continue
  for other in occupied:
   if start.distance_to(other)<SCREEN_SPACING:
    blocked=true;break
  if blocked:continue
  result.append({"start":start,"end":end})
  occupied.append(start)
 return result
