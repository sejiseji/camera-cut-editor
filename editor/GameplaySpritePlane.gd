extends RefCounted
## Foot-pivot perspective sprite framing, no changes to player physics or camera.
## Keep projected size/aspect at the natural screen-plane target whenever safe;
## choose a more upright plane for actual nearby world obstacles.
const MIXES=[1.,.8,.6,.4,.2,0.]
const SIZES=[1.,.9,.8,.7,.6]
const MAX_LENGTH=2.4
const MIN_RENDER_HEIGHT=20.
static func candidate(camera:Camera3D,foot:Vector3,h:float,w:float,mix:float,size:float,full_frame:bool=true,pivot_fraction:float=0.)->Dictionary:
 var right:=camera.global_basis.x.normalized();var up:=camera.global_basis.y.normalized();var toward:=-camera.global_basis.z.normalized()
 var axis:=Vector3.UP.lerp(up,mix).normalized()
 var rel:=foot-camera.global_position;var depth:=rel.dot(toward);var y:=rel.dot(up)
 var a:=axis.dot(up);var b:=axis.dot(toward);var goal:=h*size
 var den:=a*depth-y*b-goal*b
 if depth<=camera.near or den<=.000001:return {}
 var max_length:=MAX_LENGTH if full_frame else minf(MAX_LENGTH,h*2.)
 var length:=goal*depth/den
 if absf(pivot_fraction)>.000001:
  # The source offset may put the actual nominal bottom below its pivot
  # (e.g. beach dog, 2 transparent pixels). Solve exact screen height about
  # that existing pivot, without moving the world actor.
  var lo:=0.;var hi:=max_length
  for i in 24:
   var m:float=(lo+hi)*.5
   var d0:=depth-pivot_fraction*m*b;var d1:=depth+(1.-pivot_fraction)*m*b
   if d0<=camera.near or d1<=camera.near:hi=m;continue
   var projected:=m*(a*depth-y*b)*depth/(d0*d1)
   if projected<goal:lo=m
   else:hi=m
  length=(lo+hi)*.5
 var bottom_depth:=depth-pivot_fraction*length*b
 var head_depth:=depth+(1.-pivot_fraction)*length*b
 if length<=0. or length>max_length or bottom_depth<=camera.near or head_depth<=camera.near:return {}
 var width_factor:=size*2.*bottom_depth*head_depth/(depth*(bottom_depth+head_depth))
 if width_factor<=0. or width_factor>1.6:return {}
 var across:=right*w*.5*width_factor;var rise:=axis*length
 var bottom:=foot-rise*pivot_fraction
 var fl:=camera.unproject_position(bottom-across);var fr:=camera.unproject_position(bottom+across)
 var hl:=camera.unproject_position(bottom+rise-across);var hr:=camera.unproject_position(bottom+rise+across)
 var rect:=camera.get_viewport().get_visible_rect()
 for p in [fl,fr,hl,hr]:
  if not p.is_finite() or (full_frame and not rect.has_point(p)):return {}
 var screen_height:=absf((hl.y+hr.y-fl.y-fr.y)*.5)
 var screen_width:=(fl.distance_to(fr)+hl.distance_to(hr))*.5
 if (full_frame and screen_height<MIN_RENDER_HEIGHT*rect.size.y/540.) or screen_width<=.000001 or absf(screen_height/screen_width-h/w)>.001:return {}
 var baseline_height:=absf(camera.unproject_position(foot+up*goal).y-camera.unproject_position(foot).y)
 if absf(screen_height-baseline_height)>maxf(.005,baseline_height*.001):return {}
 return {"basis":Basis(right*width_factor,axis*length/h,right.cross(axis).normalized()),"foot":bottom,"up":rise,"across":across,"mix":mix,"size":size,"length":length,"width_factor":width_factor,"height_px":screen_height,"ratio":screen_height/screen_width}
static func clear_pose(camera:Camera3D,p:Dictionary,geometry:Node3D,exclude:Array[RID],visible_fraction:float=1.)->bool:
 if p.is_empty():return false
 if not is_instance_valid(geometry):return false
 for fraction in [.75,.95]:
  for side in [-.85,0.,.85]:
   var q:Vector3=p.foot+p.up*fraction*visible_fraction+p.across*side
   if geometry.sphere_blocked(q,.02):return false
   var ray:=PhysicsRayQueryParameters3D.create(camera.global_position,q,geometry.OBSTACLES,exclude)
   if not geometry.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():return false
 return true
static func choose(camera:Camera3D,foot:Vector3,h:float,w:float,geometry:Node3D,exclude:Array[RID],previous:Dictionary={},full_frame:bool=true,visible_fraction:float=1.,pivot_fraction:float=0.)->Dictionary:
 # Retain the last valid shape within a continuous camera region. This avoids
 # rapid oscillation as the actor brushes a rail/building boundary. A camera cut
 # starts a new choice. No interpolation passes through an unchecked pose.
 if not previous.is_empty():
  var old:=candidate(camera,foot,h,w,previous.mix,previous.size,full_frame,pivot_fraction)
  if clear_pose(camera,old,geometry,exclude,visible_fraction):return old
 for size in SIZES:
  for mix in MIXES:
   if not previous.is_empty() and previous.mix==mix and previous.size==size:continue
   var p:=candidate(camera,foot,h,w,mix,size,full_frame,pivot_fraction)
   if clear_pose(camera,p,geometry,exclude,visible_fraction):return p
 return {}
