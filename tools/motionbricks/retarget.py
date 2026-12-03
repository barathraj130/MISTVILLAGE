"""MotionBricks SOMA motion onto our crowd rig (53 bones, A-pose, Z up, facing -Y), by bone directions.

    Blender -b --factory-startup --python motionbricks_test/offline/retarget.py -- <motion.npz> <out dir>
Each of our bones is turned so it points where the SOMA bone points (joint to child), with a second direction for its
twist (the knee from the foot's forward, the arm from the thumb, the body from side to side); the hips' path scaled
to our height. Writes <name>.blend, <name>.glb (rig and clip), <name>_NN.png (frames) and prints the planted-foot slide
measured on our rig (as tests/npc_walk_test.gd does: the stillest of heel, ball and toe within 2.5 cm of the ground).
"""
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

a = sys.argv[sys.argv.index("--") + 1:]
src, out = Path(a[0]), Path(a[1])
name = src.stem
d = np.load(src)
names = list(d["names"])
par = d["parents"]
frames = d["poses"]

bpy.ops.wm.read_factory_settings(use_empty=True)
RIG = a[a.index("--rig") + 1] if "--rig" in a else "godot/assets/people/crowd_m1.glb"   # (the body it goes on)
bpy.ops.import_scene.gltf(filepath=str(Path(RIG).resolve()))
arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
bones = arm.data.bones


def fk(local):
    pos, rot = [None] * len(names), [None] * len(names)
    for j in range(len(names)):
        q = Quaternion((local[j, 6], local[j, 3], local[j, 4], local[j, 5]))
        p = Vector(local[j, :3])
        if par[j] < 0:
            pos[j], rot[j] = p, q
        else:
            pos[j] = pos[par[j]] + rot[par[j]] @ p
            rot[j] = rot[par[j]] @ q
    return {n: pos[i] for i, n in enumerate(names)}


def H(b):                                   # (our bone's rest head / tail, armature space)
    return bones[b].head_local.copy()


def T(b):
    return bones[b].tail_local.copy()


def mid(p, q):
    return (p + q) * 0.5


# bone: (SOMA primary from, to), (SOMA secondary from, to), our primary (from, to), our secondary (from, to)
def spec(s):
    o = "l" if s == "Left" else "r"
    return {
        f"clavicle_{o}": ((f"{s}Shoulder", f"{s}Arm"), ("Chest", "Neck1"), (H(f"clavicle_{o}"), H(f"upperarm_{o}")), (H("spine_03"), H("neck_01"))),
        f"upperarm_{o}": ((f"{s}Arm", f"{s}ForeArm"), (f"{s}Hand", f"{s}HandThumbEnd"), (H(f"upperarm_{o}"), H(f"lowerarm_{o}")), (H(f"hand_{o}"), T(f"thumb_03_{o}"))),
        f"lowerarm_{o}": ((f"{s}ForeArm", f"{s}Hand"), (f"{s}Hand", f"{s}HandThumbEnd"), (H(f"lowerarm_{o}"), H(f"hand_{o}")), (H(f"hand_{o}"), T(f"thumb_03_{o}"))),
        f"hand_{o}": ((f"{s}Hand", f"{s}HandMiddleEnd"), (f"{s}Hand", f"{s}HandThumbEnd"), (H(f"hand_{o}"), T(f"middle_03_{o}")), (H(f"hand_{o}"), T(f"thumb_03_{o}"))),
        f"thigh_{o}": ((f"{s}Leg", f"{s}Shin"), (f"{s}Foot", f"{s}ToeBase"), (H(f"thigh_{o}"), H(f"calf_{o}")), (H(f"foot_{o}"), H(f"ball_{o}"))),
        f"calf_{o}": ((f"{s}Shin", f"{s}Foot"), (f"{s}Foot", f"{s}ToeBase"), (H(f"calf_{o}"), H(f"foot_{o}")), (H(f"foot_{o}"), H(f"ball_{o}"))),
        f"foot_{o}": ((f"{s}Foot", f"{s}ToeBase"), (f"{s}Foot", f"{s}Shin"), (H(f"foot_{o}"), H(f"ball_{o}")), (H(f"foot_{o}"), H(f"calf_{o}"))),
    }


SIDE_S = ("RightLeg", "LeftLeg")
SH_S = ("RightShoulder", "LeftShoulder")
MAP = {
    "pelvis": (("Hips", "Spine1"), SIDE_S, (H("pelvis"), H("spine_01")), (H("thigh_r"), H("thigh_l"))),
    "spine_01": (("Spine1", "Spine2"), SIDE_S, (H("spine_01"), H("spine_02")), (H("thigh_r"), H("thigh_l"))),
    "spine_02": (("Spine2", "Chest"), SH_S, (H("spine_02"), H("spine_03")), (H("clavicle_r"), H("clavicle_l"))),
    "spine_03": (("Chest", "Neck1"), SH_S, (H("spine_03"), H("neck_01")), (H("clavicle_r"), H("clavicle_l"))),
    "neck_01": (("Neck1", "Head"), SH_S, (H("neck_01"), H("head")), (H("clavicle_r"), H("clavicle_l"))),
    "head": (("RightEye", "LeftEye"), ("Head", "EYES"), (H("clavicle_r"), H("clavicle_l")), (H("head"), H("head") + Vector((0, -1, 0)))),
}
_ref0 = fk(d["reference"])                 # (the head's "to the eyes" as SOMA's rest has it, in our frame: Y up facing +Z
_e = (_ref0["LeftEye"] + _ref0["RightEye"]) * 0.5 - _ref0["Head"]   #  there, Z up facing -Y here)
MAP["head"] = (MAP["head"][0], MAP["head"][1], MAP["head"][2], (H("head"), H("head") + Vector((_e.x, -_e.z, _e.y))))
MAP.update(spec("Left"))
MAP.update(spec("Right"))
ORDER = ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head", "clavicle_l", "upperarm_l", "lowerarm_l",
         "hand_l", "clavicle_r", "upperarm_r", "lowerarm_r", "hand_r", "thigh_l", "calf_l", "foot_l", "thigh_r", "calf_r", "foot_r"]


def basis(p, s):
    p = p.normalized()
    s = (s - p * s.dot(p)).normalized()
    return Matrix((p, s, p.cross(s))).transposed()


rest_basis = {b: basis(MAP[b][2][1] - MAP[b][2][0], MAP[b][3][1] - MAP[b][3][0]) for b in ORDER}
ref = fk(d["reference"])
scale = H("pelvis").z / ref["Hips"].y      # (the SOMA reference stands Y up)

act = bpy.data.actions.new(name)
arm.animation_data_create()
arm.animation_data.action = act
bpy.context.scene.render.fps = 30
for pb in arm.pose.bones:
    pb.rotation_mode = "QUATERNION"
for f, local in enumerate(frames):
    P = fk(local)
    P["EYES"] = mid(P["LeftEye"], P["RightEye"])
    pose = {"Root": bones["Root"].matrix_local.copy()}
    for b in ORDER:
        (pa, pb_), (sa, sb), _, _ = MAP[b]
        tb = basis(P[pb_] - P[pa], P[sb] - P[sa])
        rw = tb @ rest_basis[b].inverted() @ bones[b].matrix_local.to_3x3()
        parent = bones[b].parent.name
        chain = pose[parent] @ bones[parent].matrix_local.inverted() @ bones[b].matrix_local
        head = chain.translation if b != "pelvis" else Vector((P["Hips"].x, P["Hips"].y, P["Hips"].z)) * scale
        D = rw.to_4x4()
        D.translation = head
        pose[b] = D
        pbone = arm.pose.bones[b]
        pbone.matrix_basis = chain.inverted() @ D
        pbone.keyframe_insert("rotation_quaternion", frame=f + 1)
        if b == "pelvis":
            pbone.keyframe_insert("location", frame=f + 1)
bpy.context.scene.frame_start, bpy.context.scene.frame_end = 1, len(frames)

# the planted foot's slide on our rig: heel, ball, toe tip; within 2.5 cm of the lowest they get in the clip
pts = []
for f in range(1, len(frames) + 1):
    bpy.context.scene.frame_set(f)
    row = {}
    for s in "lr":
        row["heel" + s] = arm.matrix_world @ arm.pose.bones["foot_" + s].head
        row["ball" + s] = arm.matrix_world @ arm.pose.bones["ball_" + s].head
        row["tip" + s] = arm.matrix_world @ arm.pose.bones["ball_" + s].tail
    pts.append(row)
ground = min(v.z for r in pts for v in r.values())
rest_h = {k: v for k, v in {"heel": H("foot_l").z, "ball": H("ball_l").z, "tip": T("ball_l").z}.items()}
sl = []
for f in range(1, len(pts)):
    best = None
    for k, v in pts[f].items():
        if v.z - ground - rest_h[k[:-1]] < 0.025 + 0.02:
            dv = v - pts[f - 1][k]
            sp = (dv.x ** 2 + dv.y ** 2) ** 0.5 * 30.0
            best = sp if best is None else min(best, sp)
    if best is not None:
        sl.append(best)
print("RETARGET %s: %d frames, planted foot slide on our rig mean %.3f m/s, worst %.3f m/s (%d of %d frames with a foot down)"
      % (name, len(frames), np.mean(sl) if sl else -1, np.max(sl) if sl else -1, len(sl), len(frames) - 1))

if "--compare" in a:                       # (the round trip: frames 0 and 1 against our_poses.py's start and end)
    ours = np.load(a[a.index("--compare") + 1])
    on = list(ours["names"])
    for f, tag in ((1, "start"), (2, "end")):
        bpy.context.scene.frame_set(f)
        got = np.array([list(arm.matrix_world @ arm.pose.bones[n].head) for n in on])
        want = ours[tag + "_head"]
        gc, wc = got - got.mean(0), want - want.mean(0)  # (best fit turn between them: Kabsch, the heading differs)
        u, _, vt = np.linalg.svd(gc.T @ wc)
        dd = np.sign(np.linalg.det(u @ vt))
        rot = u @ np.diag([1, 1, dd]) @ vt
        err = np.linalg.norm(gc @ rot - wc, axis=1)
        worst = np.argsort(err)[-3:][::-1]
        print("ROUNDTRIP %s: joints off by mean %.1f cm, worst %s" % (tag, err.mean() * 100,
              ", ".join("%s %.1f cm" % (on[i], err[i] * 100) for i in worst)))

out.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=str((out / f"{name}.blend").resolve()))
bpy.ops.export_scene.gltf(filepath=str((out / f"{name}.glb").resolve()), export_animations=True)
# frames: a side camera, Workbench
sc = bpy.context.scene
sc.render.engine = "BLENDER_WORKBENCH"
sc.render.resolution_x, sc.render.resolution_y = 480, 540
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
sc.camera = cam
c = Vector((P["Hips"].x, P["Hips"].y, 0)) * scale * 0.5
cam.location = c + Vector((0.5, -6.0, 1.3))
cam.rotation_euler = (np.radians(85), 0, np.radians(5))
bpy.ops.mesh.primitive_plane_add(size=12, location=(c.x, c.y, 0))
n = len(frames)
for i, f in enumerate(np.linspace(1, n, 8).astype(int)):
    sc.frame_set(int(f))
    sc.render.filepath = str((out / f"{name}_{i:02d}.png").resolve())
    bpy.ops.render.render(write_still=True)
