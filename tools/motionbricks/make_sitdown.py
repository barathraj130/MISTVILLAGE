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
HYBRID = "--hybrid" in args       # (the hips and legs as our own clip moves them; MotionBricks' lean; hands on thighs)
HAND_UP = 0.09                    # (--hybrid: a hand rests this far over the thigh bone: the thigh, then the cloth)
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

LEGS = {"pelvis", "thigh_l", "calf_l", "foot_l", "ball_l", "thigh_r", "calf_r", "foot_r", "ball_r"}
OLD = our["all_mat"] if "all_mat" in our.files else None


def old_at(u):
    """Our clip's armature-space matrices at u (0..1 of it), between its frames."""
    x = u * (len(OLD) - 1)
    i = min(int(x), len(OLD) - 2)
    k = x - i
    out = {}
    for j, n in enumerate(on):
        a, b = Matrix(OLD[i][j].tolist()), Matrix(OLD[i + 1][j].tolist())
        out[n] = Matrix.LocRotScale(a.to_translation().lerp(b.to_translation(), k),
                                    a.to_quaternion().slerp(b.to_quaternion(), k), None)
    return out


def basis_in(mats, b):
    bone = arm.data.bones[b]
    pm = mats[bone.parent.name] @ bone.parent.matrix_local.inverted() if bone.parent else Matrix.Identity(4)
    return (pm @ bone.matrix_local).inverted() @ mats[b]


def two_bone(up, lo, end, T):
    """The chain up → lo turned so end's head reaches T, the middle joint kept on the side it bends now."""
    A = pbs[up].head.copy()
    K = pbs[lo].head.copy()
    l1 = (arm.data.bones[lo].head_local - arm.data.bones[up].head_local).length
    l2 = (arm.data.bones[end].head_local - arm.data.bones[lo].head_local).length
    AT = T - A
    d = min(max(AT.length, abs(l1 - l2) + 1e-4), l1 + l2 - 1e-4)
    dirv = AT.normalized()
    pole = (K - A) - dirv * (K - A).dot(dirv)
    pole = pole.normalized() if pole.length > 1e-5 else Vector((0, -1, 0))
    a = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
    K2 = A + dirv * a + pole * math.sqrt(max(l1 * l1 - a * a, 0.0))
    for pb_, to, child in ((pbs[up], K2, lo), (pbs[lo], T, end)):
        cur = pb_.matrix.copy()
        head = cur.translation
        rot = (pbs[child].head - head).normalized().rotation_difference((to - head).normalized()).to_matrix().to_4x4()
        m = rot @ cur.to_3x3().to_4x4()
        m.translation = head
        pb_.matrix = m
        bpy.context.view_layer.update()


# 2-3. per frame: MotionBricks' bones lined up, the rest from our poses, both ends eased into ours
start_b = {b.name: basis_of("start", b.name) for b in arm.data.bones}
end_b = {b.name: basis_of("end", b.name) for b in arm.data.bones}
base = {}
for f in range(1, N + 1):
    sc.frame_set(f)
    base[f] = {b.name: pbs[b.name].matrix_basis.copy() for b in arm.data.bones}
    base[f]["__pelvis_arm"] = ALIGN @ pbs["pelvis"].matrix
    base[f]["__arm"] = {b: ALIGN @ pbs[b].matrix for b in ("spine_01", "hand_l", "hand_r", "thigh_l", "thigh_r", "calf_l", "calf_r")}
for f in range(1, N + 1):
    u = (f - 1) / (N - 1)
    ws_ = 1.0 - smooth((f - 1) / 4.0)
    we_ = smooth((f - (N - 6)) / 6.0)
    sc.frame_set(f)
    om = old_at(u) if HYBRID else None
    for b in arm.data.bones:
        n = b.name
        if HYBRID and n in LEGS:
            pbs[n].matrix_basis = basis_in(om, n)            # (ours exactly: the ends are ours already)
            continue
        if HYBRID and n == "spine_01":                       # (MotionBricks' lean, on our hips)
            chain = om["pelvis"] @ arm.data.bones["pelvis"].matrix_local.inverted() @ b.matrix_local
            D = base[f]["__arm"]["spine_01"].to_3x3().to_4x4()
            D.translation = chain.translation
            mb = chain.inverted() @ D
        elif n == "pelvis":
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
    if HYBRID:                                           # (the hands where MotionBricks has them on its thighs: on ours,
        for s_ in "lr":                                  #  on top, over the cloth)
            mb_ = base[f]["__arm"]
            h = mb_["hand_" + s_].translation
            a0, a1 = mb_["thigh_" + s_].translation, mb_["calf_" + s_].translation
            t = min(max((h - a0).dot(a1 - a0) / max((a1 - a0).length_squared, 1e-6), 0.0), 1.0)
            dist = (h - a0.lerp(a1, t)).length
            w = smooth((0.20 - dist) / 0.08) * smooth((t - 0.1) / 0.15) * (1.0 - ws_) * (1.0 - we_)   # (only once
            #  its hand is on its way along the thigh: standing, hands at the hips, the thigh's middle is out of reach)
            if "--handdebug" in args:
                print("HAND f%d %s dist %.2f t %.2f w %.2f" % (f, s_, dist, t, w))
            if w <= 0.0:
                continue
            b0, b1 = pbs["thigh_" + s_].head.copy(), pbs["calf_" + s_].head.copy()
            axis = (b1 - b0).normalized()
            top = Vector((0, -0.7, 1.0))                     # (the top and front of the thigh: he faces -Y)
            up = top - axis * axis.dot(top)
            up = up.normalized() if up.length > 1e-4 else Vector((0, 0, 1))
            T = b0.lerp(b1, min(max(t, 0.55), 0.85)) + up * HAND_UP   # (toward the knee, as people rest them)
            hand_rot = pbs["hand_" + s_].matrix.to_3x3().copy()
            two_bone("upperarm_" + s_, "lowerarm_" + s_, "hand_" + s_, pbs["hand_" + s_].head.lerp(T, w))
            hm = hand_rot.to_4x4()
            hm.translation = pbs["hand_" + s_].head.copy()
            pbs["hand_" + s_].matrix = hm
            bpy.context.view_layer.update()
            if "--handdebug" in args:
                want_ = b0.lerp(b1, 0) * 0 + T
                print("HANDIK f%d %s off target %.3f m (w %.2f), hand at %s, target %s" % (f, s_, (pbs["hand_" + s_].head - T).length, w,
                      tuple(round(x, 2) for x in pbs["hand_" + s_].head), tuple(round(x, 2) for x in T)))
    # 4. the feet pinned (two-bone IK), turned as our poses turn them
    for s in ("" if HYBRID else "lr"):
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
                          export_skins=True, export_animations=True, export_animation_mode='ACTIONS',
                          export_optimize_animation_size=False,               # (every bone's track, held ones too:
                          export_optimize_animation_keep_anim_armature=True)  #  left out, Godot can show the bone
                                                                              #  as another clip left it)
bpy.ops.wm.save_as_mainfile(filepath=str(OFF / "rig" / f"{NAME}_clean.blend"))
print("SITDOWN exported", OUT)
