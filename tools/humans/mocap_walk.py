"""Karthik's walk from real motion capture, fitted to our rig (the user, 2026-12-21, of the hand-made walk: "i am
not satisfied").

Source: ACCAD Open Motion Project, The Ohio State University, "Male2" B3_Walk, CC BY 3.0
(https://accad.osu.edu/research/motion-lab/system-data; tools/humans/mocap/CREDITS.txt). The recording is modified
here: one step cycle cut from its steady middle, made to loop, taken in place, re-timed, its stride scaled and its
forward lean taken down, and fitted to our proportions.

Sampled once: Blender -b --python tools/humans/mocap_sample.py -- build/mocap_src/accad/x \\
    tools/humans/mocap/accad_male2_walk.json B3_Walk

The game's contract for a pace (gait.gd POINTS_PATH, story_cast.walk_phase): a 1 s cycle keyed at 25 frames, the
left heel down at t = 0.25 and the right at 0.75, in place (the foot he stands on slides back under him at the pace's
speed, S metres a cycle, so gait.gd's cadence keeps it still on the ground); he faces -Y. The cycle here: left strike
to the next left strike, each half re-timed onto its half of the clip (a real man's steps aren't exactly even); the
hips' travel taken out along the straight line from the cycle's start to its end, the little left over spread across
it so the last frame is the first again; turned so that line runs along -Y; the fore-and-aft scaled so a cycle
covers S on our legs. The chest is turned to the recorded chest, the arms and legs reach the recorded wrists and
ankles by two-bone IK (mocap_clips.pose's way: positions, not copied rotations).
"""
import json
import math
import os

from mathutils import Matrix, Quaternion, Vector

import bpy
import story_cast as SC
import story_morning as SM

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "mocap", "accad_male2_walk.json")
TAKE = "B3_Walk"
L0, R1, L1 = 199, 262, 322            # the steady cycle: left heel down, right heel down, left heel down again (120 fps)
PHASE = 0.104                          # (the frames above are where each foot comes to rest; the heel lands ~0.1 of a
                                       #  cycle before: measured, the left foot furthest ahead at t 0.146 unshifted)
# the hips a little lower than the recording's through the step, so the leg he lands on is a little bent at the
# knee (the user, 2026-12-30: "front leg too straight"); the feet stay on the floor (the legs reach them by IK)
HIP_DROP = {"LocoSlow": 0.04, "LocoWalk": 0.04, "LocoFast": 0.035}
LEAN_OFF = 7.0                         # degrees taken off his recorded forward lean (hips to head ~9: read as a stoop)
# our pace → (stride a cycle on our legs, S: gait.gd POINTS_PATH; how much of the recorded arm swing)
PACES = {"LocoSlow": (1.12, 0.7), "LocoWalk": (1.45, 1.0), "LocoFast": (1.80, 1.15)}

_cache = {}


def _cycle():
    """The cycle in our axes, in place and looping: [frame] of {joint: (head, tail)}, plus the recorded travel a
    cycle (m) and the ankle's lowest height."""
    if "cyc" in _cache:
        return _cache["cyc"]
    raw = json.load(open(DATA))[TAKE]
    fr = [{n: (Vector(v[:3]), Vector(v[3:])) for n, v in f.items()} for f in raw[L0:L1 + 1]]
    n = len(fr) - 1
    h0 = fr[0]["Hips"][0].copy()
    h1 = fr[n]["Hips"][0].copy()
    trav = Vector((h1.x - h0.x, h1.y - h0.y, 0.0))
    D = trav.length
    ang = math.atan2(trav.x, -trav.y)                  # (the travel onto -Y)
    Rz = Matrix.Rotation(-ang, 3, 'Z')
    out = []
    for i, f in enumerate(fr):
        o = Vector((h0.x, h0.y, 0.0)) + trav * (i / n)
        out.append({k: (Rz @ (h - o), Rz @ (t - o)) for k, (h, t) in f.items()})
    for k in out[0]:                                   # (what's left of the last frame against the first, spread out)
        dh = out[0][k][0] - out[n][k][0]
        dt = out[0][k][1] - out[n][k][1]
        for i in range(n + 1):
            w = i / n
            out[i][k] = (out[i][k][0] + dh * w, out[i][k][1] + dt * w)
    ank = min(min(f["LeftFoot"][0].z, f["RightFoot"][0].z) for f in out)
    _cache["low"] = {s_: min(f[s_ + "Foot"][0].z for f in out) for s_ in ("Left", "Right")}   # (each ankle's own
    _cache["cyc"] = (out, D, ank)                                                              #  lowest: the markers differ)
    return _cache["cyc"]


def _at(t):
    """The cycle at clip time t (0..1): left heel down at 0.25, right at 0.75."""
    cyc, D, ank = _cycle()
    u = (t - 0.25 - PHASE) % 1.0
    n_half1 = R1 - L0
    n = L1 - L0
    f = u / 0.5 * n_half1 if u < 0.5 else n_half1 + (u - 0.5) / 0.5 * (n - n_half1)
    i = min(int(math.floor(f)), n - 1)
    w = f - i
    A, B = cyc[i], cyc[i + 1]
    return {k: (A[k][0].lerp(B[k][0], w), A[k][1].lerp(B[k][1], w)) for k in A}, D, ank


UPPER = ("Spine", "Spine1", "Neck", "Head", "LeftShoulder", "RightShoulder", "LeftArm", "RightArm", "LeftForeArm",
         "RightForeArm", "LeftHand", "RightHand", "ToSpine")


def _len(f, a, b):
    return (f[b][0] - f[a][0]).length


def _basis(x, up):
    x = x.normalized()
    z = (up - x * up.dot(x)).normalized()
    y = z.cross(x)
    return Matrix((x, y, z)).transposed()


def _chest(a):
    return _basis(SC.head_of(a, "upperarm_l") - SC.head_of(a, "upperarm_r"),
                  SC.head_of(a, "neck_01") - SC.head_of(a, "spine_03"))


def _pelvis_basis(a):
    return _basis(SC.head_of(a, "thigh_l") - SC.head_of(a, "thigh_r"),
                  SC.head_of(a, "spine_01") - SC.head_of(a, "pelvis"))


def pose(a, pace, t):
    S, arm_k = PACES[pace]
    P, D, ank0 = _at(t)
    f0 = _cycle()[0][0]
    our_leg = (SC.head_of(a, "calf_l") - SC.head_of(a, "thigh_l")).length + \
        (SC.head_of(a, "foot_l") - SC.head_of(a, "calf_l")).length
    ls = our_leg / (_len(f0, "LeftUpLeg", "LeftLeg") + _len(f0, "LeftLeg", "LeftFoot"))
    our_arm = (SC.head_of(a, "lowerarm_l") - SC.head_of(a, "upperarm_l")).length + \
        (SC.head_of(a, "hand_l") - SC.head_of(a, "lowerarm_l")).length
    As = our_arm / (_len(f0, "LeftArm", "LeftForeArm") + _len(f0, "LeftForeArm", "LeftHand"))
    k = S / (D * ls)                                   # (fore-and-aft: a cycle covers S on our legs)
    hipP = P["Hips"][0].copy()
    # the upper body tipped back about the hips (his recorded lean less LEAN_OFF), then fore-and-aft scaled
    Rx = Matrix.Rotation(math.radians(-LEAN_OFF), 3, 'X')   # (he faces -Y: a turn about +X by - tips the top back
    Q = {}                                                  #  towards +Y)
    for j, (h, tl) in P.items():
        if j in UPPER:
            h = hipP + Rx @ (h - hipP)
            tl = hipP + Rx @ (tl - hipP)
        Q[j] = (Vector((h.x, h.y * k, h.z)), Vector((tl.x, tl.y * k, tl.z)))
    P = Q
    # the hips placed and turned as recorded, over his feet, the ankles on our floor
    pb = a.pose.bones["pelvis"]
    H0 = SC.head_of(a, "pelvis")
    our_ank = SC.head_of(a, "foot_l").z
    hip = P["Hips"][0]
    feet0 = (SC.head_of(a, "foot_l") + SC.head_of(a, "foot_r")) / 2
    tgt = Vector((feet0.x + hip.x * ls, feet0.y + hip.y * ls, our_ank + (hip.z - ank0) * ls))
    Rm = _basis(P["LeftUpLeg"][0] - P["RightUpLeg"][0], P["Spine"][0] - P["Hips"][0])
    R = Rm @ _pelvis_basis(a).inverted()
    m = a.matrix_world @ pb.matrix
    m = Matrix.Translation(tgt) @ R.to_4x4() @ Matrix.Translation(-H0) @ m
    pb.matrix = a.matrix_world.inverted() @ m
    bpy.context.view_layer.update()
    # the hips down (or up) so the lower foot stands on our floor (the recorded hips sit in his pelvis otherwise than
    # ours: by the recorded hip height alone his feet floated ~5 cm); the rise and fall over the standing leg kept
    low = min(SC.head_of(a, "thigh_" + sd).z + (P[S_ + "Foot"][0].z - P[S_ + "UpLeg"][0].z) * ls
              - (_cache["low"][S_] - ank0) * ls for sd, S_ in (("l", "Left"), ("r", "Right")))
    m = a.matrix_world @ pb.matrix
    m = Matrix.Translation(Vector((0.0, 0.0, our_ank - low - HIP_DROP.get(pace, 0.0)))) @ m
    pb.matrix = a.matrix_world.inverted() @ m
    bpy.context.view_layer.update()
    # the chest to the recorded chest, a third at each joint
    Cm = _basis(P["LeftArm"][0] - P["RightArm"][0], P["Neck"][0] - P["Spine1"][0])
    for bone, part in (("spine_01", 1.0 / 3.0), ("spine_02", 0.5), ("spine_03", 1.0)):
        Dq = (Cm @ _chest(a).inverted()).to_quaternion()
        SC.qturn(a, bone, Quaternion().slerp(Dq, part))
    # the neck and head along the recorded neck (the head level: looking where he goes)
    nk = SC.head_of(a, "neck_01")
    hd = P["Head"][0] - P["Neck"][0]
    SC.aim(a, "neck_01", lambda: SC.head_of(a, "head"), nk + hd.normalized() * (SC.head_of(a, "head") - nk).length)
    # the arms: the recorded swing (scaled for the pace about the arm hanging straight down)
    for sd, S_ in (("l", "Left"), ("r", "Right")):
        sh = SC.head_of(a, "upperarm_" + sd)
        rel = (P[S_ + "Hand"][0] - P[S_ + "Arm"][0]) * As
        down = Vector((0.0, 0.0, -rel.length))
        rel = down.lerp(rel, arm_k) if arm_k <= 1.0 else down + (rel - down) * arm_k
        w = sh + rel
        el = P[S_ + "ForeArm"][0] - (P[S_ + "Arm"][0] + P[S_ + "Hand"][0]) / 2
        hand_dir = P[S_ + "Hand"][1] - P[S_ + "Hand"][0]
        SM.arm_to(a, sd, w, el, w + hand_dir.normalized() * 0.1)
        SC.hand_pose(a, sd, "walk", 3.0 if sd == "l" else 0.0)
    # the legs: each ankle where the recording has it from its hip, the foot laid along the recorded foot
    for sd, S_ in (("l", "Left"), ("r", "Right")):
        hj = SC.head_of(a, "thigh_" + sd)
        ank = hj + (P[S_ + "Foot"][0] - P[S_ + "UpLeg"][0]) * ls
        ank.z -= (_cache["low"][S_] - ank0) * ls       # (both feet down on the same floor)
        foot_len = (SC.head_of(a, "ball_" + sd) - SC.head_of(a, "foot_" + sd)).length if "ball_" + sd in a.pose.bones else 0.13
        fd = P[S_ + "ToeBase"][0] - P[S_ + "Foot"][0]
        ball = ank + fd.normalized() * foot_len
        kn = P[S_ + "Leg"][0] - (P[S_ + "UpLeg"][0] + P[S_ + "Foot"][0]) / 2
        SC._leg_to(a, sd, ank, ball, kn)


def info():
    cyc, D, ank = _cycle()
    return "cycle %d frames, travel %.2f m, ankle low %.3f" % (len(cyc) - 1, D, ank)
