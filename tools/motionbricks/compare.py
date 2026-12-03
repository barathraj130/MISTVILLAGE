"""Old SitDown (crowd_clips_m.glb) against the new (crowd_sitdown_mb_m.glb), on crowd_m1, from the side: 8 frames each.
    Blender -b --factory-startup --python motionbricks_test/offline/compare.py -- <out dir>
"""
import sys
from pathlib import Path

import bpy
import numpy as np

A = sys.argv[sys.argv.index("--") + 1:]
out = Path(A[0]).resolve()
CLIP = A[A.index("--clip") + 1] if "--clip" in A else "SitDown"
OLD = A[A.index("--old") + 1] if "--old" in A else "godot/assets/people/crowd_clips_m.glb"
NEW = A[A.index("--new") + 1] if "--new" in A else "motionbricks_test/offline/rig/crowd_sitdown_mb_m.glb"
RIG = A[A.index("--rig") + 1] if "--rig" in A else "godot/assets/people/crowd_m1.glb"
out.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)


def action_from(glb, name):
    before = set(bpy.data.actions)
    keep = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=glb)
    a = [x for x in bpy.data.actions if x not in before and x.name.startswith(name)][0]
    a.use_fake_user = True
    for o in list(bpy.data.objects):
        if o not in keep:
            bpy.data.objects.remove(o, do_unlink=True)
    return a


old = action_from(OLD, CLIP)
new = action_from(NEW, CLIP)
bpy.ops.import_scene.gltf(filepath=RIG)
arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
sc = bpy.context.scene
sc.render.engine = "BLENDER_WORKBENCH"
sc.render.resolution_x, sc.render.resolution_y = 420, 600
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
sc.camera = cam
if "--front" in A:                               # (three-quarters from the front: the hands on the thighs)
    cam.location = (2.6, -3.0, 1.2)
    cam.rotation_euler = (np.radians(84), 0, np.radians(41))
else:
    cam.location = (4.2, 0.2, 0.95)
    cam.rotation_euler = (np.radians(90), 0, np.radians(90))
bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0.62, 0.22), scale=(0.45, 0.4, 0.44))   # (a seat behind him)
bpy.ops.mesh.primitive_plane_add(size=8)
arm.animation_data_create()
for tag, a in (("old", old), ("new", new)):
    arm.animation_data.action = a
    f0, f1 = a.frame_range
    for i, f in enumerate(np.linspace(f0, f1, 8)):
        sc.frame_set(int(round(f)))
        sc.render.filepath = str(out / f"{tag}_{i:02d}.png")
        bpy.ops.render.render(write_still=True)
print("COMPARE old %d frames, new %d frames" % (old.frame_range[1], new.frame_range[1]))
