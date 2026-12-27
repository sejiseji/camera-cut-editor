#!/usr/bin/env python3
"""Add a scoped camera hook to audited upstream example view; never run implicitly."""
import argparse
from pathlib import Path
import hashlib
import os
import tempfile

def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('game',type=Path);a=p.parse_args()
    game=a.game.expanduser().absolute()
    scripts=game/'scripts';view=scripts/'view.gd';project=game/'project.godot'
    if game.is_symlink() or scripts.is_symlink() or view.is_symlink() or project.is_symlink() or not project.is_file() or not view.is_file():p.error('choose a real disposable Godot game copy, not links')
    original=view.read_bytes()
    if hashlib.sha256(original).hexdigest()!='092d594548dfc67f028de64ccd15bba35aaebd9fb14b78550e75102df5d60312': p.error('upstream view.gd bytes do not match trusted revision')
    s=original.decode()
    before='func _physics_process(delta):\n'
    after='\thandle_input(delta)\n'
    init='\tcamera_rotation = rotation_degrees # Initial rotation\n'
    if any(s.count(x)!=1 for x in [before,after,init]):p.error('unexpected view structure')
    s=s.replace(init,init+'\tcall_deferred("setup_cut_camera")\n')
    s=s.replace(before,before+'\tcut_core.restore_stock(camera)\n')
    s=s.replace(after,after+'\tif cut_core.ready and target.is_on_floor():\n\t\tcut_core.step(target.global_position,1.0,camera,delta)\n\telif cut_core.ready:\n\t\tcut_core.applied_id=""\n\t\tcut_core.last_good={}\n\t\tcut_core.status="existing_airborne"\n')
    s+='''

# Optional Camera Cut Editor gameplay integration. Original controls and
# native camera rig above remain unchanged, including movement view rotation.
const CutCore=preload("res://GameplayCameraRegions.gd")
const CutGeometry=preload("res://PlatformerGeometry.gd")
var cut_core=CutCore.new()
var cut_geometry:Node3D
func setup_cut_camera():
	var bundle=CutCore.read_bundle("res://camera/gameplay",CutGeometry.MAP_ID)
	if not bundle.ok:return
	cut_geometry=CutGeometry.new()
	get_parent().add_child(cut_geometry)
	if not cut_geometry.attach_existing(get_parent().get_node("World")):return
	var reason=cut_core.configure(bundle.data,cut_geometry,CutGeometry.MAP_ID,cut_geometry.revision,.15,200.)
	if not reason.is_empty():push_warning(reason)
	print("PLATFORMER_CAMERA "+JSON.stringify({"ready":cut_core.ready,"revision":cut_geometry.revision,"static_shapes":cut_geometry.proxy_count}))
'''
    backup=view.with_suffix('.gd.original')
    if backup.exists() or backup.is_symlink():p.error('backup already exists')
    with tempfile.TemporaryDirectory(prefix='.camera-hook-',dir=scripts) as d:
        staged=Path(d)/'view.gd';staged.write_text(s)
        if view.is_symlink() or view.read_bytes()!=original:p.error('source changed during preparation')
        with backup.open('xb') as f:f.write(original)
        if view.is_symlink() or view.read_bytes()!=original:p.error('source changed; backup retained')
        os.replace(staged,view)
if __name__=='__main__':main()
