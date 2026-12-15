"""Fight moves from real motion capture, fitted to our rig.

Source: ACCAD Open Motion Project, The Ohio State University (Male2 martial arts), CC BY 3.0
(https://accad.osu.edu/research/motion-lab/system-data). The motions are modified here: re-timed, mirrored where
the side didn't match, turned to face the man in front, the stepping taken out, and fitted to our proportions.

How: tools/humans/mocap_sample.py samples each recording's joint positions once (tools/humans/mocap/*.json). Here
the rig is posed from those positions, not by copying bone rotations (their rest pose and bone rolls differ from
ours, which is where copied rotations go wrong): the hips and chest turned to the recorded hips and chest, each arm
and leg brought by two-bone IK to the recorded wrist/ankle (scaled to our limb lengths), the elbow/knee toward the
recorded one, the hand and foot laid along the recorded ones.
"""
import json
import math
import os

import bpy
from mathutils import Matrix, Quaternion, Vector

import story_cast as SC
import story_morning as SM

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "mocap", "accad_male2.json")

# our move: (recording, mirror?, the limb that strikes (after mirroring), how it's turned to face the man:
#  "line": the blow's own line at contact onto -Y (kicks, straight punches); "stance": his feet onto our stance's (hooks,
#  which land across the body))
# The actor stands either way round; we stand left foot forward (jab, hook: left; cross, uppercut, kicks: right).
MOVES = {
    "Jab": ("E1_JabLeft", False, "LeftHand", "line"),
    "Cross": ("E4_CrossRight", False, "RightHand", "line"),
    "Punch": ("E4_CrossRight", False, "RightHand", "line"),
    "JabR": ("E3_CrossLeft", True, "RightHand", "line"),         # (a quick straight right: his left cross, mirrored)
    "Hook": ("E6_HookRight", True, "LeftHand", "stance"),
    "HookR": ("E5_HookLeft", True, "RightHand", "stance"),
    "Uppercut": ("E7_UppercutLeft", True, "RightHand", "stance"),
    "FrontKick": ("G18_PushKickRight", True, "LeftFoot", "line"),  # (the lead leg's push kick: moves.gd hits with ball_l)
    "SideKick": ("G1_SidekickLeadingLeft", False, "LeftFoot", "line"),   # (the lead leg: moves.gd foot_l)
    "BodyKick": ("G15_RoundhouseBodyRight", False, "RightFoot", "line"),
    "LowKick": ("G9_RoundhouseRight", False, "RightFoot", "line", 0.4),  # (the roundhouse brought down to the thigh)
}

_cache = {}
STANCE_LINE = (0.19, -0.32)


def _load():
    if "raw" not in _cache:
        _cache["raw"] = json.load(open(DATA))
    return _cache["raw"]


def _swap(name):
    if name.startswith("Left"):
        return "Right" + name[4:]
    if name.startswith("Right"):
        return "Left" + name[5:]
    return name


def _hz(v):
    return Vector((v.x, v.y, 0.0))


def prepare(rec, mirror, limb, align):
    """The recording as frames of {joint: (head, tail)} in our axes (he faces -Y, up +Z), mirrored if asked, turned
    so the blow goes out along -Y, the planted foot pinned; plus the window (start, contact, end) of the blow."""
    key = (rec, mirror, limb, align)
    if key in _cache:
        return _cache[key]
    raw = _load()[rec]
    frames = []
    for fr in raw:
        d = {}
        for n, v in fr.items():
            h, t = Vector(v[:3]), Vector(v[3:])
            if mirror:
                h.x, t.x = -h.x, -t.x
                n = _swap(n)
            d[n] = (h, t)
        frames.append(d)
    hip_of = {"Hand": "Arm", "Foot": "UpLeg"}
    side = "Left" if limb.startswith("Left") else "Right"
    base = side + hip_of["Hand" if limb.endswith("Hand") else "Foot"]
    p0 = frames[0][limb][0]
    disp = [(f[limb][0] - p0).length for f in frames]
    # contact: the limb's fastest moment, then the most reach just after it (a hook is fastest as it lands; its
    # furthest from the shoulder is out wide in the load)
    sp = [0.0] + [(frames[i][limb][0] - frames[i - 1][limb][0]).length for i in range(1, len(frames))]
    k = max(range(len(frames)), key=lambda i: sp[i])
    if limb.endswith("Foot"):                           # (a kick: the foot furthest out and up from its hip; the
        k = max(range(len(frames)), key=lambda i:       #  fastest moment of a push kick was its step in)
                (frames[i][limb][0] - frames[i][base][0]).length + 0.5 * frames[i][limb][0].z)
    # the window: from the last still moment before the blow to the first moment back near the guard after it
    s = 0
    for i in range(k, -1, -1):
        if disp[i] < 0.08 * disp[k]:
            s = i
            break
    e = len(frames) - 1
    for i in range(k, len(frames)):
        if disp[i] < 0.3 * disp[k]:
            e = i
            break
    # the contact refined: for a hook the hand is furthest out early; take the moment of most reach from its root
    reach = [(f[limb][0] - f[base][0]).length for f in frames]
    if not limb.endswith("Foot"):
        k = max(range(k, min(k + 5, e)), key=lambda i: reach[i])
    # turn: his stance onto ours (the line from the back foot to the front one, as in _stance: the left ~0.32 m
    # ahead of the right and ~0.19 m to its left), so the start matches our guard and the blow goes where ours goes.
    # (By the blow's own line the hook came out with the body side-on to the camera: a hook lands across the body.)
    if align == "stance":
        line = _hz(frames[s]["LeftFoot"][0] - frames[s]["RightFoot"][0])
        ang = math.atan2(line.x, -line.y) - math.atan2(STANCE_LINE[0], -STANCE_LINE[1])
    else:
        line = _hz(frames[k][limb][0] - frames[k]["Spine1" if limb.endswith("Hand") else "Hips"][0])
        ang = math.atan2(line.x, -line.y)
    R = Matrix.Rotation(-ang, 3, 'Z')
    # pin the foot that moves least through the window
    def travel(n):
        return sum((_hz(frames[i][n][0]) - _hz(frames[s][n][0])).length for i in range(s, e + 1))
    pin = "LeftFoot" if travel("LeftFoot") < travel("RightFoot") else "RightFoot"
    origin = (_hz(frames[s]["LeftFoot"][0]) + _hz(frames[s]["RightFoot"][0])) / 2
    out = []
    for i, f in enumerate(frames):
        drift = _hz(f[pin][0]) - _hz(frames[s][pin][0])
        o = origin + drift
        out.append({n: (R @ (h - o), R @ (t - o)) for n, (h, t) in f.items()})
    if align == "stance":                               # (a hook lands as the fist crosses in front of him, not
        k = max(range(max(s, k - 2), min(k + 5, e)),    #  out at its side: the most forward and least to the side)
                key=lambda i: -out[i][limb][0].y - 1.5 * abs(out[i][limb][0].x - out[i]["Spine1"][0].x))
    ank = min(out[s]["LeftFoot"][0].z, out[s]["RightFoot"][0].z)
    res = dict(frames=out, s=s, k=k, e=e, ankle_z=ank, pin=pin)
    _cache[key] = res
    return res


def _len(f, a, b):
    return (f[b][0] - f[a][0]).length


def _basis(x, up):
    x = x.normalized()
    z = (up - x * up.dot(x)).normalized()
    y = z.cross(x)
    return Matrix((x, y, z)).transposed()


def _sample(M, u, c):
    """The recording at the clip's u: the start..contact stretched onto 0..c, contact..end onto c..1."""
    s, k, e = M["s"], M["k"], M["e"]
    f = s + (k - s) * (u / c) if u <= c else k + (e - k) * ((u - c) / (1.0 - c))
    i = int(math.floor(f))
    j = min(i + 1, len(M["frames"]) - 1)
    t = f - i
    A, B = M["frames"][i], M["frames"][j]
    P = {n: (A[n][0].lerp(B[n][0], t), A[n][1].lerp(B[n][1], t)) for n in A}
    # the last quarter settles back into his starting guard (a roundhouse lands with the kicking foot in front: the
    # clip must end where the next one, the guard, begins)
    if u > 0.75:
        w = (u - 0.75) / 0.25
        w = w * w * (3.0 - 2.0 * w)
        S0 = M["frames"][s]
        P = {n: (P[n][0].lerp(S0[n][0], w), P[n][1].lerp(S0[n][1], w)) for n in P}
    return P


def _chest(a):
    x = SC.head_of(a, "upperarm_l") - SC.head_of(a, "upperarm_r")
    return _basis(x, SC.head_of(a, "neck_01") - SC.head_of(a, "spine_03"))


def _pelvis_basis(a):
    return _basis(SC.head_of(a, "thigh_l") - SC.head_of(a, "thigh_r"), SC.head_of(a, "spine_01") - SC.head_of(a, "pelvis"))


def pose(a, move, u, c):
    M = prepare(*MOVES[move][:4])
    lower = MOVES[move][4] if len(MOVES[move]) > 4 else 1.0
    kick_side = MOVES[move][2][:-4] if MOVES[move][2].endswith("Foot") else None
    P = _sample(M, u, c)
    f0 = M["frames"][M["s"]]
    # scales: legs by leg length, arms by arm length
    our_leg = (SC.head_of(a, "calf_l") - SC.head_of(a, "thigh_l")).length + (SC.head_of(a, "foot_l") - SC.head_of(a, "calf_l")).length
    their_leg = _len(f0, "LeftUpLeg", "LeftLeg") + _len(f0, "LeftLeg", "LeftFoot")
    ls = our_leg / their_leg
    our_arm = (SC.head_of(a, "lowerarm_l") - SC.head_of(a, "upperarm_l")).length + (SC.head_of(a, "hand_l") - SC.head_of(a, "lowerarm_l")).length
    their_arm = _len(f0, "LeftArm", "LeftForeArm") + _len(f0, "LeftForeArm", "LeftHand")
    As = our_arm / their_arm
    # the hips: placed and turned as recorded (the planted ankle on our floor)
    pb = a.pose.bones["pelvis"]
    H0 = SC.head_of(a, "pelvis")
    our_ank = SC.head_of(a, "foot_l").z
    hip = P["Hips"][0]
    feet0 = (SC.head_of(a, "foot_l") + SC.head_of(a, "foot_r")) / 2
    tgt = Vector((feet0.x + hip.x * ls, feet0.y + hip.y * ls, our_ank + (hip.z - M["ankle_z"]) * ls))
    Rm = _basis(P["LeftUpLeg"][0] - P["RightUpLeg"][0], P["Spine"][0] - P["Hips"][0])
    R = Rm @ _pelvis_basis(a).inverted()
    m = a.matrix_world @ pb.matrix
    m = Matrix.Translation(tgt) @ R.to_4x4() @ Matrix.Translation(-H0) @ m
    pb.matrix = a.matrix_world.inverted() @ m
    bpy.context.view_layer.update()
    # the spine: the chest turned to the recorded chest, a third at each joint
    Cm = _basis(P["LeftArm"][0] - P["RightArm"][0], P["Neck"][0] - P["Spine1"][0])
    for bone, part in (("spine_01", 1.0 / 3.0), ("spine_02", 0.5), ("spine_03", 1.0)):
        D = (Cm @ _chest(a).inverted()).to_quaternion()
        SC.qturn(a, bone, Quaternion().slerp(D, part))
    # the neck and head along the recorded neck
    nk = SC.head_of(a, "neck_01")
    hd = P["Head"][0] - P["Neck"][0]
    SC.aim(a, "neck_01", lambda: SC.head_of(a, "head"), nk + hd.normalized() * (SC.head_of(a, "head") - nk).length)
    # the arms
    for sd, S in (("l", "Left"), ("r", "Right")):
        sh = SC.head_of(a, "upperarm_" + sd)
        w = sh + (P[S + "Hand"][0] - P[S + "Arm"][0]) * As
        el = P[S + "ForeArm"][0] - (P[S + "Arm"][0] + P[S + "Hand"][0]) / 2
        hand_dir = (P[S + "Hand"][1] - P[S + "Hand"][0])
        SM.arm_to(a, sd, w, el, w + hand_dir.normalized() * 0.1)
        SC.curl_fingers(a, sd, 86.0, 48.0)
    # the legs
    for sd, S in (("l", "Left"), ("r", "Right")):
        hj = SC.head_of(a, "thigh_" + sd)
        ank = hj + (P[S + "Foot"][0] - P[S + "UpLeg"][0]) * ls
        if S == kick_side and lower != 1.0:            # (the kick's height scaled down, its reach kept)
            ank.z = our_ank + (ank.z - our_ank) * lower
        foot_len = (SC.head_of(a, "ball_" + sd) - SC.head_of(a, "foot_" + sd)).length if "ball_" + sd in a.pose.bones else 0.13
        fd = P[S + "ToeBase"][0] - P[S + "Foot"][0]
        ball = ank + fd.normalized() * foot_len
        kn = P[S + "Leg"][0] - (P[S + "UpLeg"][0] + P[S + "Foot"][0]) / 2
        SC._leg_to(a, sd, ank, ball, kn)
