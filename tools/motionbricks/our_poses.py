"""Our own poses out of a clip: each bone's posed head, tail and matrix (armature space) at its first and last frame,
and every frame's matrices (all_mat).

    Blender -b --factory-startup --python motionbricks_test/offline/our_poses.py -- <glb> <clip> <out.npz>
"""
import sys

import bpy
import numpy as np

a = sys.argv[sys.argv.index("--") + 1:]
glb, clip, out = a
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb)
arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
act = bpy.data.actions.get(clip) or next(x for x in bpy.data.actions if x.name.startswith(clip))
arm.animation_data.action = act
f0, f1 = (int(round(x)) for x in act.frame_range)
print("POSES", act.name, f0, f1, "fps", bpy.context.scene.render.fps)
names = [b.name for b in arm.data.bones]
data = {"names": np.array(names), "frames": np.array([f0, f1]), "fps": bpy.context.scene.render.fps}
for tag, f in (("start", f0), ("end", f1)):
    bpy.context.scene.frame_set(f)
    data[tag + "_head"] = np.array([list(arm.pose.bones[n].head) for n in names])
    data[tag + "_tail"] = np.array([list(arm.pose.bones[n].tail) for n in names])
    data[tag + "_mat"] = np.array([np.array(arm.pose.bones[n].matrix) for n in names])
all_m = []                                             # (every frame: a hybrid keeps some bones as our clip moves them)
for f in range(f0, f1 + 1):
    bpy.context.scene.frame_set(f)
    all_m.append([np.array(arm.pose.bones[n].matrix) for n in names])
data["all_mat"] = np.array(all_m)
data["rest_head"] = np.array([list(arm.data.bones[n].head_local) for n in names])
data["rest_tail"] = np.array([list(arm.data.bones[n].tail_local) for n in names])
data["rest_mat"] = np.array([np.array(arm.data.bones[n].matrix_local) for n in names])
np.savez(out, **data)
for tag in ("start", "end"):
    h = data[tag + "_head"][names.index("pelvis")]
    fl = data[tag + "_head"][names.index("foot_l")]
    print("POSES %s pelvis %s foot_l %s" % (tag, np.round(h, 3), np.round(fl, 3)))
