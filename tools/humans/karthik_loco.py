"""
Karthik's walk and run (docs/HUMANS_AUDIT_2026-11-27.md, stage A0-A2): the five Loco clips (LocoSlow, LocoWalk,
LocoFast, LocoJog, LocoSprint) made with story_cast.py's foot paths (FOOT_PATH: each foot laid on the ground and the
leg reaching it, so the foot that carries him stays still), exported ALONE as story_morning.py does: the armature
with these clips and one hidden triangle, as godot/assets/people/story_karthik_loco.glb. scripts/gait.gd puts them in
place of the Loco clips inside story_karthik.glb (the model, face and clothes are not rebuilt or changed).

    Blender -b --python tools/humans/karthik_loco.py -- [--cache build/karthik_rig.blend] [--strip DIR] [--old]

--cache   build Karthik once and keep him there (MPFB's build takes ~15 min); later runs open it in seconds
--strip   pictures from the side, front and back at eight moments of each clip, the ground marked
--old     the old joint-angle clips (FOOT_PATH off), to compare: measures only, exports nothing
Prints LOCOPATH <clip> <metres a cycle> <stance slide m/s> <toe dip cm> <hips' range cm> for each clip.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import story_cast as SC  # noqa: E402
import mocap_walk as MW  # noqa: E402  (the walks from real motion capture: --handwalk for the hand-made ones)
MOCAP = "--handwalk" not in sys.argv

OUT = os.path.join(HERE, "..", "..", "godot", "assets", "people", "story_karthik_loco.glb")
CLIPS = [c[0] for c in SC.LOCO]


def rig(args):
    cache = os.path.abspath(args[args.index("--cache") + 1]) if "--cache" in args else None
    if cache and os.path.exists(cache):
        bpy.ops.wm.open_mainfile(filepath=cache)
        arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
        objs = [o for o in bpy.data.objects if o.type == 'MESH' and o.parent == arm]
        print("LOCO rig from", cache, flush=True)
        return arm, objs
    who = args[args.index("--who") + 1] if "--who" in args else "karthik"
    cast = [c for c in SC.CAST if c[0] == who]
    if not cast:                                      # (a crowd person: crowd_cast.py's list, its woven sarees)
        import crowd_cast as CC
        cast = [c for c in CC.CROWD if c[0] == who]
    c = cast[0]
    SC.clear()
    SC.stride = SC.STRIDE.get(c[9], 1.0)
    arm, objs = SC.build(c)
    if cache:
        os.makedirs(os.path.dirname(cache), exist_ok=True)
        if arm.animation_data:
            for tr in list(arm.animation_data.nla_tracks):
                arm.animation_data.nla_tracks.remove(tr)
        bpy.ops.wm.save_as_mainfile(filepath=cache, copy=True)
        print("LOCO rig saved", cache, flush=True)
    return arm, objs


def pose(arm, name, t):
    if name in CROUCH:
        SC.AMP_LEG, SC.AMP_ARM, SC.LEAN, SC.HAND_NOW = 1.0, 1.0, 0.0, "relaxed"   # (nothing left from a run)
        SC.rest(arm)
        SC.arms_down(arm)
        CROUCH[name][0](arm, t)
        bpy.context.view_layer.update()
        return
    entry = [c for c in SC.LOCO if c[0] == name][0]
    SC.AMP_LEG, SC.AMP_ARM, SC.LEAN = entry[2], entry[3], entry[4]
    SC.LOCO_NOW = name
    SC.HAND_NOW = "walk" if entry[1] == "walk" else "relaxed"
    SC.rest(arm)
    SC.arms_down(arm)
    if MOCAP and name in MW.PACES:
        MW.pose(arm, name, t)
    else:
        (SC.walk_phase if entry[1] == "walk" else SC.run_phase)(arm, t)
    bpy.context.view_layer.update()


def points(arm):
    out = {}
    for sd in ("l", "r"):
        out["heel_" + sd] = SC.head_of(arm, "foot_" + sd)
        out["ball_" + sd] = SC.head_of(arm, "ball_" + sd)
        out["toe_" + sd] = SC.tail_of(arm, "ball_" + sd)
    return out


def measure(arm):
    """Each clip played over the ground at its own pace (the body moving S metres a cycle along -Y): how still the
    foot that's down stays (the lowest of its heel, ball and toe while within 1.5 cm of where they rest), how far any
    toe goes under the ground, and how the hips rise and fall."""
    n = 48
    rest_pts = None
    SC.rest(arm)
    SC.arms_down(arm)
    bpy.context.view_layer.update()
    rest_pts = points(arm)
    res = {}
    names = os.environ.get("LOCOONLY", "").split(",") if os.environ.get("LOCOONLY") else CLIPS + (["CrouchWalk"] if SC.FOOT_PATH else [])
    for name in names:
        P = SC.PATHS[name] if SC.FOOT_PATH else None
        S = P["S"] if P else {"LocoSlow": 0.86, "LocoWalk": 1.27, "LocoFast": 1.61, "LocoJog": 2.86, "LocoSprint": 3.58}[name]
        raw, hips = [], []
        for k in range(n):
            pose(arm, name, k / float(n))
            raw.append(points(arm))
            hips.append(SC.head_of(arm, "pelvis").z)

        def at(j, key):                                   # over the ground: the body S metres on each cycle
            return raw[j % n][key] + Vector((0.0, -S * j / float(n), 0.0))
        slides, dip, dip_at = [], 0.0, ""
        for k in range(n):
            for sd in ("l", "r"):
                for part in ("heel", "ball", "toe"):
                    d = rest_pts[part + "_" + sd].z - raw[k][part + "_" + sd].z
                    if d > dip:
                        dip, dip_at = d, "%s_%s at %.2f" % (part, sd, k / float(n))
                down = [part + "_" + sd for part in ("heel", "ball", "toe")
                        if raw[k][part + "_" + sd].z - rest_pts[part + "_" + sd].z < 0.015]
                if down:                                  # (m a cycle: at the clip's own pace, a cycle is a second)
                    slides.append(min(((at(k + 1, key) - at(k - 1, key)) * (n / 2.0)).length for key in down))
        slides.sort()
        med = slides[len(slides) // 2] if slides else 0.0
        p90 = slides[int(len(slides) * 0.9)] if slides else 0.0
        res[name] = (S, med, p90, dip * 100.0, (max(hips) - min(hips)) * 100.0)
        print("LOCOPATH %-10s %.2f m/cycle  planted foot moves: median %.3f, 90%% %.3f m/cycle  toe under ground %.1f cm"
              "  hips rise and fall %.1f cm  (deepest: %s)" % (name, S, med, p90, dip * 100.0, (max(hips) - min(hips)) * 100.0, dip_at), flush=True)
    return res


def strip(arm, objs, out_dir):
    sc = bpy.context.scene
    if arm.animation_data:
        for tr in arm.animation_data.nla_tracks:
            tr.mute = True
    engines = [e.identifier for e in sc.render.bl_rna.properties["engine"].enum_items]
    sc.render.engine = 'BLENDER_EEVEE_NEXT' if 'BLENDER_EEVEE_NEXT' in engines else 'BLENDER_EEVEE'
    sc.render.resolution_x, sc.render.resolution_y = 420, 720
    sc.render.image_settings.file_format = 'JPEG'
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    cam.data.lens = 50
    sc.camera = cam
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", 'SUN'))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(50), 0, math.radians(60))
    sc.collection.objects.link(sun)
    floor = bpy.data.objects.new("Floor", bpy.data.meshes.new("Floor"))
    floor.data.from_pydata([(-3, -3, 0), (3, -3, 0), (3, 3, 0), (-3, 3, 0)], [], [(0, 1, 2, 3)])
    sc.collection.objects.link(floor)
    os.makedirs(out_dir, exist_ok=True)
    views = {"side": (4.2, 0.0, 0.9), "front": (0.0, -4.6, 1.0), "back": (0.0, 4.6, 1.0)}
    for name, (fn, nf, loop) in list(AIR.items()) + list(CROUCH.items()) + list(ACTIONS.items()):   # (from the side)
        cam.location = views["side"]
        cam.rotation_euler = (Vector((0, 0, 0.85)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
        for k in range(4):
            SC.rest(arm)
            SC.arms_down(arm)
            fn(arm, k / 4.0 if loop else k / 3.0)
            sc.render.filepath = os.path.join(out_dir, "%s_side_%d.jpg" % (name, k))
            bpy.ops.render.render(write_still=True)
    for name in ("LocoWalk", "LocoFast", "LocoJog", "LocoSprint"):
        for view, loc in views.items():
            if view != "side" and name == "LocoSprint":
                continue
            cam.location = loc
            cam.rotation_euler = (Vector((0, 0, 0.85)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
            for k in range(8):
                pose(arm, name, k / 8.0)
                sc.render.filepath = os.path.join(out_dir, "%s_%s_%d.jpg" % (name, view, k))
                bpy.ops.render.render(write_still=True)
    print("LOCOSTRIP", out_dir, flush=True)


# ---- in the air (the state machine's JUMP, FALL, LAND: scripts/gait.gd) ----
# Space lifts him at once (player.gd jump_velocity, no wind-up: the game answers the key), so Jump starts as the legs
# drive off the ground: straight, the feet pointed, the arms swung up and forward, then the knees come up a little in
# the air. Fall: the air held (looping), legs a little bent and apart front to back, arms out for balance, a slow
# reach. Land: the feet flat on the ground as he comes down, the knees and hips giving (the hips ~15 cm down at the
# deepest, the chest forward, the arms forward for balance), then up again by half a second.
def _feet(arm, sd, sg, ahead=0.0, lift=0.0, phi=0.0):
    """A foot `ahead` m in front of where it stands (on his track), `lift` m up, toes up by phi degrees (- pointed)."""
    G = SC._foot_geom(arm)[sd]
    A = Vector((sg * SC.TRACK, G["A"].y - ahead, G["A"].z + lift))
    B = A + SC._rot(phi) @ (G["B"] - G["A"])
    if phi < 0.0 and lift < 0.01:                    # (on the ball, the heel up: the ball stays on the ground)
        B = Vector((sg * SC.TRACK, G["B"].y - ahead, G["B"].z))
        A = B + SC._rot(phi) @ (G["A"] - G["B"])
    return A, B


def _legs(arm, drop, feet):
    SC.lower(arm, "pelvis", -drop)
    for sd, sg in (("l", 1.0), ("r", -1.0)):
        A, B = _feet(arm, sd, sg, *feet[sd])
        SC._leg_to(arm, sd, A, B, Vector((sg * 0.12, -1.0, 0.0)))


def _arms(arm, ahead, out, down):
    """Both hands placed (two-bone IK, the elbow toward a pole behind, below and out: it bends as an elbow does, no
    twist): `ahead` m in front of the shoulder, `out` m out to the side, `down` m below it; the hand on along the
    forearm."""
    for sd, sg in (("l", 1.0), ("r", -1.0)):
        sh = SC.head_of(arm, "upperarm_" + sd)
        el0, wr0 = SC.head_of(arm, "lowerarm_" + sd), SC.head_of(arm, "hand_" + sd)
        l1, l2 = (el0 - sh).length, (wr0 - el0).length
        wrist = sh + Vector((sg * out, -ahead, -down))
        d = wrist - sh
        if d.length > (l1 + l2) * 0.97:                  # (never a straight, locked arm)
            wrist = sh + d.normalized() * (l1 + l2) * 0.97
        elbow = SC.two_bone(sh, wrist, l1, l2, Vector((sg * 0.6, 0.5, -0.6)))
        SC.aim(arm, "upperarm_" + sd, lambda: SC.head_of(arm, "lowerarm_" + sd), elbow)
        SC.aim(arm, "lowerarm_" + sd, lambda: SC.head_of(arm, "hand_" + sd), wrist)


def jump(arm, k):
    """k: 0 the drive off the ground .. 1 the knees up in the air."""
    e = SC._ss(k)
    SC.turn(arm, "spine_01", 'X', 6.0 - 4.0 * e)
    SC.turn(arm, "neck_01", 'X', -4.0)
    _arms(arm, 0.32 - 0.06 * e, 0.06 + 0.04 * e, 0.22 + 0.06 * e)        # (swung up and forward, the elbows bent)
    _legs(arm, -0.02 - 0.0 * e, {"l": (0.04 * e, 0.12 * e, -35.0 + 30.0 * e), "r": (-0.02 * e, 0.07 * e, -40.0 + 30.0 * e)})


def fall(arm, k):
    """k in [0, 1): a slow sway of the arms and legs, held in the air."""
    w = math.sin(2.0 * math.pi * k)
    SC.turn(arm, "spine_01", 'X', 4.0)
    _arms(arm, 0.16 + 0.03 * w, 0.24 + 0.03 * w, 0.34)                   # (out a little for balance)
    _legs(arm, 0.0, {"l": (0.08 + 0.02 * w, 0.14, -12.0), "r": (-0.06 - 0.02 * w, 0.2, -18.0)})


def land(arm, k):
    """k: 0 touching down .. 1 standing; deepest at ~0.25."""
    d = 0.16 * math.sin(math.pi * min(k / 0.5, 1.0) ** 0.6) * (1.0 - SC._ss((k - 0.5) / 0.5)) if k < 1.0 else 0.0
    g = d / 0.16
    SC.turn(arm, "spine_01", 'X', 4.0 + 20.0 * g)
    SC.turn(arm, "neck_01", 'X', -10.0 * g)
    _arms(arm, 0.05 + 0.25 * g, 0.08 + 0.06 * g, 0.5 - 0.15 * g)         # (forward for balance as he gives)
    _legs(arm, d, {"l": (0.04 * (1.0 - k), 0.0, 0.0), "r": (-0.03 * (1.0 - k), 0.0, 0.0)})


AIR = {"Jump": (jump, 10, False), "Fall": (fall, 24, True), "Land": (land, 12, False)}


# ---- crouched (stage A4): low on the same foot paths ----
# The old Crouch / CrouchWalk turned the joints by angle (story_cast.crouch): the crouched step slid ~0.7 m/s against
# the ground. Here the feet are on paths over the ground as in the walk (a short step, 0.7 m a cycle, a long double
# support, the foot only skimming up), a little wider apart and turned out (knees over the toes), and the hips come
# down ~40 cm with the knees folding to suit; the chest leans over the knees, the head up, the hands loose in front.
SC.PATHS["CrouchWalk"] = dict(S=0.70, beta=0.72, yoff=0.02, phs=3.0, pto=-16.0, g1=0.10, g2=0.50, clr=0.05, base=0.30,
                              bob=0.02, track=0.12, toe_out=12.0, roll=True)
SC.PATHS["Crouch"] = SC.PATHS["CrouchWalk"]
CROUCH_S = SC.PATHS["CrouchWalk"]["S"]


def _crouch_body(a, sw, b=0.0, look=0.0):
    SC.turn(a, "spine_01", 'X', 26.0)                  # over the knees
    SC.turn(a, "spine_02", 'X', 8.0 - 1.5 * b)
    SC.turn(a, "neck_01", 'X', -24.0)                  # the head up, watching
    SC.turn(a, "head", 'X', -8.0)
    SC.turn(a, "head", 'Z', look)
    for side, sg in (("l", 1.0), ("r", -1.0)):              # (the hands up by the knees, the elbows bent)
        SC.turn(a, "upperarm_" + side, 'X', -24.0 + 7.0 * sg * sw)
        SC.turn(a, "upperarm_" + side, 'Y', sg * 8.0)
        SC.turn(a, "lowerarm_" + side, 'X', -62.0)


def crouch_walk(a, t):
    SC.LOCO_NOW = "CrouchWalk"
    _crouch_body(a, math.sin(2.0 * math.pi * (t - 0.05)))
    SC.turn(a, "pelvis", 'Z', 3.0 * math.sin(2.0 * math.pi * t))
    SC.legs_path(a, t)


def crouch_still(a, k):
    """k in [0, 1): the weight easing from one foot to the other and back, a breath; the feet still (the left a few cm
    ahead)."""
    SC.LOCO_NOW = "Crouch"
    P = SC.PATHS["Crouch"]
    b = math.sin(2.0 * math.pi * k)
    _crouch_body(a, 0.0, b, 4.0 * math.sin(2.0 * math.pi * k))
    SC._foot_geom(a)
    g = {"l": P["beta"] * 0.5 - 0.06 / P["S"], "r": P["beta"] * 0.5 + 0.04 / P["S"]}
    feet = {sd: SC._stance_foot(P, sd, sg, g[sd]) for sd, sg in (("l", 1.0), ("r", -1.0))}
    m = a.matrix_world @ a.pose.bones["pelvis"].matrix          # (the hips easing over one foot, then the other)
    m.translation.x += 0.025 * math.sin(2.0 * math.pi * k)
    a.pose.bones["pelvis"].matrix = a.matrix_world.inverted() @ m
    bpy.context.view_layer.update()
    drop = SC._hip_drop(a, P, feet, 0.0, {"l": -g["l"], "r": -g["r"]}) + P["base"] + 0.006 * b
    SC.lower(a, "pelvis", -drop)
    for sd, sg in (("l", 1.0), ("r", -1.0)):
        A, B, Tp, phi, toe = feet[sd]
        SC._leg_to(a, sd, A, B, Vector((sg * 0.25, -1.0, 0.0)), Tp)


CROUCH = {"Crouch": (crouch_still, 48, True), "CrouchWalk": (crouch_walk, 24, True)}


# ---- actions (stage A6) ----
def _hand_to(a, sd, wrist, pole, fingers=None):
    """One hand's wrist to `wrist` (two-bone IK, the elbow toward `pole`), the hand on along the forearm (or toward
    `fingers`)."""
    sh = SC.head_of(a, "upperarm_" + sd)
    el0, wr0 = SC.head_of(a, "lowerarm_" + sd), SC.head_of(a, "hand_" + sd)
    l1, l2 = (el0 - sh).length, (wr0 - el0).length
    d = wrist - sh
    if d.length > (l1 + l2) * 0.98:
        wrist = sh + d.normalized() * (l1 + l2) * 0.98
    elbow = SC.two_bone(sh, wrist, l1, l2, pole)
    SC.aim(a, "upperarm_" + sd, lambda: SC.head_of(a, "lowerarm_" + sd), elbow)
    SC.aim(a, "lowerarm_" + sd, lambda: SC.head_of(a, "hand_" + sd), wrist)
    if fingers is not None and "middle_01_" + sd in a.pose.bones:
        SC.aim(a, "hand_" + sd, lambda: SC.head_of(a, "middle_01_" + sd), fingers)


def pick_up(a, k):
    """k 0..1 over 1.6 s: down (to 0.4), the hand at the ground ~40 cm ahead (0.4-0.6: the grip, the game's IK puts it
    on the thing itself), up again (to 1). The feet stay planted, the right a little back; the hips go down ~42 cm and
    back, the chest leans over the thing, the eyes on it; the left hand on the left knee."""
    e = SC._ss(k / 0.4) * (1.0 - SC._ss((k - 0.6) / 0.4))
    SC.turn(a, "pelvis", 'X', 40.0 * e)                  # (folding at the hips: the whole trunk over)
    SC.turn(a, "spine_01", 'X', 26.0 * e)
    SC.turn(a, "spine_02", 'X', 16.0 * e)
    SC.turn(a, "neck_01", 'X', -16.0 * e)
    SC.turn(a, "head", 'X', 6.0 * e)
    m = a.matrix_world @ a.pose.bones["pelvis"].matrix   # (the hips back over the heels as they go down)
    m.translation.y += 0.16 * e
    a.pose.bones["pelvis"].matrix = a.matrix_world.inverted() @ m
    bpy.context.view_layer.update()
    _legs(a, 0.50 * e, {"l": (0.04, 0.0, 0.0), "r": (-0.06, 0.0, 0.0)})
    bpy.context.view_layer.update()
    rest_w = SC.head_of(a, "upperarm_r") + Vector((0.0, -0.05, -0.55))
    ground = Vector((-0.14, -0.36, 0.07))                 # (his right, ahead, just over the ground)
    _hand_to(a, "r", rest_w.lerp(ground, e), Vector((-0.6, 0.6, 0.2)), ground + Vector((0.0, -0.12, -0.02)) if e > 0.3 else None)
    kn = SC.head_of(a, "calf_l") + Vector((0.02, -0.06, 0.08))
    lw = SC.head_of(a, "upperarm_l") + Vector((0.04, -0.05, -0.55))
    _hand_to(a, "l", lw.lerp(kn, e), Vector((0.6, 0.6, 0.0)))


def surprise(a, k):
    """k 0..1 over 0.9 s: a start: in the first tenth the shoulders up, the hands up before the chest, the head and
    chest drawn back; held a moment; then easing down to standing."""
    e = SC._ss(k / 0.12) * (1.0 - SC._ss((k - 0.35) / 0.65))
    SC.turn(a, "spine_02", 'X', -7.0 * e)
    SC.turn(a, "neck_01", 'X', -8.0 * e)
    SC.turn(a, "head", 'X', -6.0 * e)
    for sd, sg in (("l", 1.0), ("r", -1.0)):
        SC.turn(a, "clavicle_" + sd, 'X', -10.0 * e)     # (the shoulders up)
        chest = SC.head_of(a, "spine_03") + Vector((sg * 0.14, -0.26, 0.02))
        hang = SC.head_of(a, "upperarm_" + sd) + Vector((sg * 0.06, -0.02, -0.55))
        _hand_to(a, sd, hang.lerp(chest, e), Vector((sg * 0.7, 0.5, -0.5)))
    _legs(a, 0.015 * e, {"l": (0.0, 0.0, 0.0), "r": (0.0, 0.0, 0.0)})


ACTIONS = {"PickUp": (pick_up, 38, False), "Surprise": (surprise, 22, False)}


def clip(arm, name, frames):
    """story_cast.clip, but each pose built with no action on the armature and only then keyed: with the clip's own
    action assigned, every update while posing re-applied the keys already made at the scene's frame, so a pose came
    out depending on what had run before it (the forearms twisted up to 160° in the air clips, 27° in the walk)."""
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    arm.animation_data_create()
    for tr in arm.animation_data.nla_tracks:
        tr.mute = True
    for f, fn in frames:
        arm.animation_data.action = None
        SC.rest(arm)
        SC.arms_down(arm)
        fn(arm)
        bpy.context.view_layer.update()
        vals = [(pb, pb.rotation_quaternion.copy(), pb.location.copy()) for pb in arm.pose.bones]
        arm.animation_data.action = act
        for pb, q, loc in vals:
            pb.rotation_quaternion = q
            pb.location = loc
            pb.keyframe_insert("rotation_quaternion", frame=f)
            pb.keyframe_insert("location", frame=f)
    arm.animation_data.action = None
    tr = arm.animation_data.nla_tracks.new()
    tr.name = name
    tr.strips.new(name, int(frames[0][0]), act)


def export(arm):
    if arm.animation_data:
        for tr in list(arm.animation_data.nla_tracks):
            arm.animation_data.nla_tracks.remove(tr)
    global_hands = SC.HAND_NOW
    for name in CLIPS:
        entry = [c for c in SC.LOCO if c[0] == name][0]
        SC.AMP_LEG, SC.AMP_ARM, SC.LEAN = entry[2], entry[3], entry[4]
        SC.LOCO_NOW = name
        SC.HAND_NOW = "walk" if entry[1] == "walk" else "relaxed"
        fn = SC.walk_phase if entry[1] == "walk" else SC.run_phase
        if MOCAP and name in MW.PACES:
            fn = (lambda nm: (lambda a, tt: MW.pose(a, nm, tt)))(name)
            print("LOCO %s from motion capture (%s)" % (name, MW.info()), flush=True)
        clip(arm, name, [(1 + k, (lambda kk, f: (lambda a: f(a, (kk % 24) / 24.0)))(k, fn)) for k in range(25)])
    SC.AMP_LEG, SC.AMP_ARM, SC.LEAN, SC.LOCO_NOW, SC.HAND_NOW = 1.0, 1.0, 0.0, "LocoWalk", "relaxed"
    for name, (fn, frames, loop) in list(AIR.items()) + list(CROUCH.items()) + list(ACTIONS.items()):
        clip(arm, name, [(1 + k, (lambda kk, f, nf, lp: (lambda a: f(a, (kk % nf) / float(nf) if lp else kk / float(nf))))(k, fn, frames, loop))
                            for k in range(frames + 1)])
    def shift(i):                                     # standing (as story_cast.animate: 8 s, the weight leg to leg, a
        c = math.cos(math.pi * 2.0 * i / 16.0)        #  breath every 4 s), re-made here so his standing is upright too
        return -math.copysign(abs(c) ** 0.5, c)       #  (the user 2026-12-20: "make him straight")
    clip(arm, "Idle", [(1 + 12 * i, (lambda ii: (lambda a: SC.idle(a, shift(ii), math.sin(math.pi * 2.0 * ii / 8.0))))(i))
                       for i in range(17)])
    clip(arm, "IdlePocket", [(1 + 12 * i, (lambda ii: (lambda a: SC.idle_pocket(a, shift(ii) * 0.8,
                                                                                  math.sin(math.pi * 2.0 * ii / 8.0))))(i))
                             for i in range(17)])
    for pose in ("relaxed", "open", "point", "phone", "papers", "fist", "grip"):   # (his hands alone, laid over any clip by
        SC.HAND_NOW = pose                                                        #  gait.gd; made with the corrected
        clip(arm, "Hand" + pose.capitalize(), [(1, lambda a: None), (2, lambda a: None)])   #  curl: they were claws)
    SC.HAND_NOW = "relaxed"
    for tr in arm.animation_data.nla_tracks:
        tr.mute = False
    SC.rest(arm)
    SC.arms_down(arm)
    _export_alone(arm, OUT)


def _export_alone(arm, out):
    """The armature and its clips, with one hidden triangle (so Godot makes a Skeleton3D of it), keyed from 0."""
    for o in bpy.data.objects:                        # (only the armature goes out, with one hidden triangle)
        if o != arm:
            o.select_set(False)
    me = bpy.data.meshes.new("loco_anchor")
    me.from_pydata([(0, 0, 1.0), (0.001, 0, 1.0), (0, 0.001, 1.0)], [], [(0, 1, 2)])
    o = bpy.data.objects.new("loco_anchor", me)
    bpy.context.scene.collection.objects.link(o)
    o.parent = arm
    o.vertex_groups.new(name="pelvis").add([0, 1, 2], 1.0, 'REPLACE')
    o.modifiers.new("Armature", 'ARMATURE').object = arm
    bpy.ops.object.select_all(action='DESELECT')
    arm.select_set(True)
    o.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(out), export_format='GLB', use_selection=True,
                              export_yup=True, export_skins=True, export_animations=True,
                              export_animation_mode='NLA_TRACKS', export_anim_slide_to_zero=True)   # (from 0: no held
    print("LOCO", os.path.abspath(out), "%.2f MB" % (os.path.getsize(os.path.abspath(out)) / 1e6), flush=True)


# ---- the NPCs' walk (stage A7): one set on a crowd man (m1) and one on a crowd woman (w1), mapped onto every
# person of the rig at runtime (scripts/people/npc_loco.gd: turns only, the hips' height scaled to each one's legs,
# the stride by the same ratio). Walk and Run are Karthik's foot paths; WalkShort the short steps of a saree or a
# veshti (0.72 of the stride, a little quicker, the same rolling foot).
SC.PATHS["WalkShort"] = dict(SC.PATHS["LocoWalk"], S=SC.PATHS["LocoWalk"]["S"] * 0.72, clr=0.05)
NPC = [("Walk", "LocoWalk", "walk", 1.0, 1.0, 0.0), ("WalkShort", "WalkShort", "walk", 0.8, 0.8, 0.0),
       ("Run", "LocoJog", "run", 1.0, 1.0, 0.0)]


def export_npc(arm, out):
    if arm.animation_data:
        for tr in list(arm.animation_data.nla_tracks):
            arm.animation_data.nla_tracks.remove(tr)
    for name, path, kind, leg, arm_amp, lean in NPC:
        def fn(a, t, path=path, kind=kind, leg=leg, arm_amp=arm_amp, lean=lean):
            SC.AMP_LEG, SC.AMP_ARM, SC.LEAN = leg, arm_amp, lean
            SC.LOCO_NOW = path
            SC.HAND_NOW = "walk" if kind == "walk" else "relaxed"
            (SC.walk_phase if kind == "walk" else SC.run_phase)(a, t)
        clip(arm, name, [(1 + k, (lambda kk, f: (lambda a: f(a, (kk % 24) / 24.0)))(k, fn)) for k in range(25)])
        print("NPCLOCO %s: %.2f m a cycle" % (name, SC.PATHS[path]["S"]), flush=True)
    import crowd_clips as CCL                         # walking on the phone, walking with a bag: crowd_clips.py's arms
    for name, fn in (("WalkPhone", CCL.walk_phone), ("WalkCarry", CCL.walk_carry)):   # over the foot-path walk
        def f2(a, t, fn=fn):
            SC.AMP_LEG, SC.AMP_ARM, SC.LEAN, SC.LOCO_NOW, SC.HAND_NOW = 1.0, 1.0, 0.0, "LocoWalk", "walk"
            fn(a, t)
        clip(arm, name, [(1 + k, (lambda kk, f: (lambda a: f(a, (kk % 24) / 24.0)))(k, f2)) for k in range(25)])
        print("NPCLOCO %s: %.2f m a cycle" % (name, SC.PATHS["LocoWalk"]["S"]), flush=True)
    def f3(a, t):                                     # stepping round on the spot (story_cast.step_turn), for turning
        SC.AMP_LEG, SC.AMP_ARM, SC.LEAN, SC.LOCO_NOW, SC.HAND_NOW = 1.0, 1.0, 0.0, "LocoWalk", "relaxed"   # in place
        SC.step_turn(a, t)
    clip(arm, "StepTurn", [(1 + k, (lambda kk: (lambda a: f3(a, (kk % 24) / 24.0)))(k)) for k in range(25)])
    SC.AMP_LEG, SC.AMP_ARM, SC.LEAN, SC.LOCO_NOW, SC.HAND_NOW = 1.0, 1.0, 0.0, "LocoWalk", "relaxed"
    for tr in arm.animation_data.nla_tracks:
        tr.mute = False
    SC.rest(arm)
    SC.arms_down(arm)
    _export_alone(arm, out)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "--npc" in args:                               # (the NPCs' set: --who m1|w1 --npc out.glb)
        SC.FOOT_PATH = True
        arm, objs = rig(args)
        SC._foot_geom.cache = None
        for o in objs:
            o.hide_viewport = True
        export_npc(arm, os.path.abspath(args[args.index("--npc") + 1]))
        return
    SC.FOOT_PATH = "--old" not in args
    arm, objs = rig(args)
    SC._foot_geom.cache = None
    shown = {o.name: o.hide_viewport for o in objs}
    for o in objs:                                    # (the meshes out of the way while poses are worked out:
        o.hide_viewport = True                        #  every update re-evaluated his clothes and body)
    measure(arm)
    for o in objs:
        o.hide_viewport = shown[o.name]
    if "--strip" in args:
        strip(arm, objs, os.path.abspath(args[args.index("--strip") + 1]))
    if "--old" not in args and "--noexport" not in args:
        for o in objs:
            o.hide_viewport = True
        export(arm)


if __name__ == "__main__":
    main()
