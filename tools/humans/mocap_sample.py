# Blender -b --python tools/humans/mocap_sample.py -- BVH_DIR OUT_JSON E1_JabLeft ...  (ACCAD Male2 recordings: see mocap/CREDITS.txt)
import bpy, sys, json, os
argv = sys.argv[sys.argv.index("--") + 1:]
src, out, names = argv[0], argv[1], argv[2:]
res = {}
for n in names:
    p = os.path.join(src, "Male2_%s.bvh" % n)
    bpy.ops.object.select_all(action='DESELECT')
    bpy.ops.import_anim.bvh(filepath=p, global_scale=0.01, update_scene_fps=False, update_scene_duration=False)
    arm = bpy.context.selected_objects[0]
    act = arm.animation_data.action
    f0, f1 = [int(x) for x in act.frame_range]
    frames = []
    for f in range(f0, f1 + 1):
        bpy.context.scene.frame_set(f)
        d = {}
        for pb in arm.pose.bones:
            h = arm.matrix_world @ pb.head; t = arm.matrix_world @ pb.tail
            d[pb.name] = [round(h.x, 4), round(h.y, 4), round(h.z, 4), round(t.x, 4), round(t.y, 4), round(t.z, 4)]
        frames.append(d)
    res[n] = frames
    bpy.data.objects.remove(arm); bpy.data.actions.remove(act)
json.dump(res, open(out, "w"))
print("SAMPLED", len(res))
