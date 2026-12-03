"""The MotionBricks sit-down, cleaned up for the game, and exported as the men's SitDown.

    Blender -b --factory-startup --python tools/motionbricks/make_sitdown.py -- [--name sitdown] [--poses our_sitdown]
        [--clip SitDown] [--out GLB]
(the same for StandUp, and on a woman's rig: the names say which files)
Opens rig/sitdown_mb.blend (retarget.py's: the motion on crowd_m1), then:
  - lines it up with our own clip (the heading and place of the feet in its first frame against SitDown's)
  - the bones MotionBricks doesn't move (fingers, toes): our start pose to our end pose, eased
  - the first 4 frames eased from our exact start pose, the last 6 into our exact end pose (so Sit follows as before)
  - the feet pinned where they stand (both legs by two-bone IK, the knee kept on the side the motion bent it, each foot
    turned as our poses have it): a sit-down's feet don't move
and exports the armature with this one clip, "SitDown", and a hidden triangle (as story_morning.py does).
"""
import math
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OFF = Path("motionbricks_test/offline").resolve()
NAME = args[args.index("--name") + 1] if "--name" in args else "sitdown"          # (retarget.py's <name>_mb.blend)
POSES = args[args.index("--poses") + 1] if "--poses" in args else "our_sitdown"    # (our_poses.py's npz)
CLIP = args[args.index("--clip") + 1] if "--clip" in args else "SitDown"            # (the clip's name in the game)
OUT = Path(args[args.index("--out") + 1]).resolve() if "--out" in args else (OFF / "rig" / f"crowd_{NAME}_mb_m.glb")
bpy.ops.wm.open_mainfile(filepath=str(OFF / "rig" / f"{NAME}_mb.blend"))
arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
our = np.load(OFF / "out" / f"{POSES}.npz")
on = list(our["names"])
act = arm.animation_data.action
N = int(act.frame_range[1])
sc = bpy.context.scene
pbs = arm.pose.bones
MOVED = {"pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head", "clavicle_l", "upperarm_l", "lowerarm_l",
         "hand_l", "clavicle_r", "upperarm_r", "lowerarm_r", "hand_r", "thigh_l", "calf_l", "foot_l", "thigh_r",
         "calf_r", "foot_r"}


def M(tag, b):
    return Matrix(our[tag + "_mat"][on.index(b)].tolist())


def basis_of(tag, b):
    """matrix_basis of bone b in our pose `tag` (from its armature-space matrix and its parent's)."""
    bone = arm.data.bones[b]
    pm = M(tag, bone.parent.name) @ bone.parent.matrix_local.inverted() if bone.parent else Matrix.Identity(4)
    return (pm @ bone.matrix_local).inverted() @ M(tag, b)


def smooth(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3 - 2 * x)


# 1. lined up: the heading and place, from the feet and hips in frame 1 against our start
sc.frame_set(1)
got = [pbs[b].head.copy() for b in ("pelvis", "foot_l", "foot_r")]
want = [Vector(our["start_head"][on.index(b)]) for b in ("pelvis", "foot_l", "foot_r")]
gs = (got[1] - got[2])
ws = (want[1] - want[2])
yaw = math.atan2(ws.y, ws.x) - math.atan2(gs.y, gs.x)
rz = Matrix.Rotation(yaw, 4, 'Z')
gc = sum(got[1:], Vector()) / 2
wc = sum(want[1:], Vector()) / 2
shift = wc - rz @ gc
shift.z = 0.0
ALIGN = Matrix.Translation(shift) @ rz
print("SITDOWN lined up: turned %.1f°, moved (%.3f, %.3f) m" % (math.degrees(yaw), shift.x, shift.y))

# 2-3. per frame: MotionBricks' bones lined up, the rest from our poses, both ends eased into ours
start_b = {b.name: basis_of("start", b.name) for b in arm.data.bones}
end_b = {b.name: basis_of("end", b.name) for b in arm.data.bones}
base = {}
for f in range(1, N + 1):
    sc.frame_set(f)
    base[f] = {b.name: pbs[b.name].matrix_basis.copy() for b in arm.data.bones}
    base[f]["__pelvis_arm"] = ALIGN @ pbs["pelvis"].matrix
for f in range(1, N + 1):
    u = (f - 1) / (N - 1)
    ws_ = 1.0 - smooth((f - 1) / 4.0)
    we_ = smooth((f - (N - 6)) / 6.0)
    sc.frame_set(f)
    for b in arm.data.bones:
        n = b.name
        if n == "pelvis":
            pb = pbs[n]
            pb.matrix = base[f]["__pelvis_arm"]
            mb = pb.matrix_basis.copy()
        elif n in MOVED:
            mb = base[f][n]
        else:
            mb = start_b[n].lerp(end_b[n], smooth(u)) if False else None
            q = start_b[n].to_quaternion().slerp(end_b[n].to_quaternion(), smooth(u))
            mb = Matrix.LocRotScale(start_b[n].to_translation().lerp(end_b[n].to_translation(), smooth(u)), q, None)
        q = mb.to_quaternion()
        t = mb.to_translation()
        if ws_ > 0:
            q = q.slerp(start_b[n].to_quaternion(), ws_)
            t = t.lerp(start_b[n].to_translation(), ws_)
        if we_ > 0:
            q = q.slerp(end_b[n].to_quaternion(), we_)
            t = t.lerp(end_b[n].to_translation(), we_)
        pbs[n].matrix_basis = Matrix.LocRotScale(t, q, None)
    bpy.context.view_layer.update()
    # 4. the feet pinned (two-bone IK), turned as our poses turn them
    for s in "lr":
        th, ca, fo = pbs["thigh_" + s], pbs["calf_" + s], pbs["foot_" + s]
        tgt_m = M("start", "foot_" + s)
        end_m = M("end", "foot_" + s)
        tq = tgt_m.to_quaternion().slerp(end_m.to_quaternion(), smooth(u))
        T = tgt_m.translation.lerp(end_m.translation, smooth(u))
        A = th.head.copy()
        K = ca.head.copy()
        l1 = (arm.data.bones["calf_" + s].head_local - arm.data.bones["thigh_" + s].head_local).length
        l2 = (arm.data.bones["foot_" + s].head_local - arm.data.bones["calf_" + s].head_local).length
        AT = T - A
        d = min(max(AT.length, abs(l1 - l2) + 1e-4), l1 + l2 - 1e-4)
        dirv = AT.normalized()
        pole = (K - A) - dirv * (K - A).dot(dirv)
        if pole.length < 1e-5:
            pole = Vector((0, -1, 0)) - dirv * dirv.y * -1
        pole.normalize()
        a = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
        h = math.sqrt(max(l1 * l1 - a * a, 0.0))
        K2 = A + dirv * a + pole * h
        for pbone, frm, to in ((th, A, K2), (ca, None, T)):
            cur = pbone.matrix.copy()
            head = cur.translation
            child = pbs["calf_" + s].head if pbone == th else pbs["foot_" + s].head
            v0 = (child - head).normalized()
            v1 = (to - head).normalized()
            rot = v0.rotation_difference(v1).to_matrix().to_4x4()
            m = rot @ cur.to_3x3().to_4x4()
            m.translation = head
            pbone.matrix = m
            bpy.context.view_layer.update()
        fm = tq.to_matrix().to_4x4()
        fm.translation = fo.head.copy()
        fo.matrix = fm
        bpy.context.view_layer.update()
    for b in arm.data.bones:
        pbs[b.name].keyframe_insert("rotation_quaternion", frame=f)
        pbs[b.name].keyframe_insert("location", frame=f)

# checks: the feet, the hips' path, the ends against ours
slide = []
prev = None
for f in range(1, N + 1):
    sc.frame_set(f)
    now = {s: pbs["foot_" + s].head.copy() for s in "lr"}
    if prev:
        slide += [((now[s] - prev[s]).xy.length) * 30.0 for s in "lr"]
    prev = now
for tag, f in (("start", 1), ("end", N)):
    sc.frame_set(f)
    err = max((pbs[n].head - Vector(our[tag + "_head"][on.index(n)])).length for n in on)
    print("SITDOWN %s frame against our %s pose: worst joint %.2f cm" % (tag, tag, err * 100))
sc.frame_set(N)
print("SITDOWN %d frames (%.2f s); feet move at most %.4f m/s; hips end at %s"
      % (N, N / 30.0, max(slide), tuple(round(x, 3) for x in pbs["pelvis"].head)))

# export: the armature and this clip only
act.name = CLIP
for x in list(bpy.data.actions):
    if x != act:
        bpy.data.actions.remove(x)
for o in list(bpy.data.objects):
    if o.type != "ARMATURE":
        bpy.data.objects.remove(o, do_unlink=True)
sc.render.fps = 30
sc.frame_start, sc.frame_end = 1, N
me = bpy.data.meshes.new("sitdown_anchor")
me.from_pydata([(0, 0, 1.0), (0.001, 0, 1.0), (0, 0.001, 1.0)], [], [(0, 1, 2)])
o = bpy.data.objects.new("sitdown_anchor", me)
sc.collection.objects.link(o)
o.parent = arm
o.vertex_groups.new(name="pelvis").add([0, 1, 2], 1.0, 'REPLACE')
o.modifiers.new("Armature", 'ARMATURE').object = arm
bpy.ops.object.select_all(action='DESELECT')
arm.select_set(True)
o.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.export_scene.gltf(filepath=str(OUT), export_format='GLB', use_selection=True, export_yup=True,
                          export_skins=True, export_animations=True, export_animation_mode='ACTIONS')
bpy.ops.wm.save_as_mainfile(filepath=str(OFF / "rig" / f"{NAME}_clean.blend"))
print("SITDOWN exported", OUT)
