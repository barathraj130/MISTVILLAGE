"""
Climbing (the user, 2027-01-02: "make him climb the wall", "climbing should be realistic"): clips on the crowd's
rig (the same man, m1, as crowd_clips.py), exported alone as godot/assets/people/crowd_climb_m.glb and merged into
the "crowd" library by scripts/city/crowd_clips.gd (OVERRIDE: new names are appended, the 76 others untouched).
    ClimbHigh  a compound wall 1.8 m high, 0.25 thick, its face 0.55 m before his toes: a crouch, the jump, both
               hands onto the top, the pull (a foot pushing on the wall), the mantle over straight arms, a knee and
               then both feet on the top, down the far side and up again, 1.35 m on from where he stood
    Vault      a waist wall 1.0 m high: both hands on the top, the knees tucked up between them, over, land, up
Conventions (crowd_clips.py): he faces -Y, his left is +X, up +Z; 24 frames a second. The game (player.gd _climb)
plays them with the hips' travel as authored and moves his body along with them, the wall's own height and
thickness made up for by the model's offset, so the hands stay on its edge.
    Blender -b --python tools/humans/climb_clips.py -- [--probe] [--strip DIR]
"""
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import story_cast as SC  # noqa: E402
import story_morning as SM  # noqa: E402
import crowd_cast as CC  # noqa: E402
import crowd_clips as CL  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "godot", "assets", "people", "crowd_climb_m.glb")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


FPS = 24
P0 = Vector((0.0, -0.006, 0.981))                       # the hips at rest (--probe)
ANK = {"l": Vector((0.207, -0.014, 0.074)), "r": Vector((-0.207, -0.014, 0.074))}
BALL = Vector((0.004, -0.134, -0.066))                  # the ball from the ankle, at rest


def _smooth(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3.0 - 2.0 * x)


def _at(track, u):
    """A control's value at u: eased between the keys [(u, value), ...] either side."""
    if u <= track[0][0]:
        return track[0][1]
    for (u0, v0), (u1, v1) in zip(track, track[1:]):
        if u <= u1:
            e = _smooth((u - u0) / max(u1 - u0, 1e-6))
            if isinstance(v0, (int, float)):
                return v0 + (v1 - v0) * e
            if v0 is None or v1 is None:
                return v1 if e > 0.5 else v0
            return Vector(v0).lerp(Vector(v1), e)
    return track[-1][1]


def _v(x, y, z):
    return Vector((x, y, z))


# ---- ClimbHigh: the wall's face at y -0.60 (from his ankles), its top at z 1.80, 0.25 thick (far face -0.85) ----
H, FACE, FAR = 1.80, -0.60, -0.85
TOP_Y = FACE - 0.07                                      # (the hands' place on the top: just behind its edge)
HIGH = {
    "u":      [0.0, 0.10, 0.20, 0.30, 0.45, 0.58, 0.70, 0.78, 0.86, 0.93, 1.0],
    "hips":   [P0, _v(0, 0.02, 0.80), _v(0, -0.16, 1.14), _v(0, -0.27, 1.20), _v(0, -0.32, 1.52), _v(0, -0.44, 1.84),
               _v(0, -0.70, 2.30), _v(0, -0.80, 2.42), _v(0, -1.18, 1.62), _v(0, -1.42, 0.72), _v(0, -1.406, 0.981)],
    "pitch":  [0.0, 18.0, 4.0, -6.0, 10.0, 28.0, 22.0, 32.0, 10.0, 24.0, 0.0],
    "spine":  [0.0, 10.0, 0.0, 0.0, 16.0, 20.0, 10.0, 8.0, 0.0, 10.0, 0.0],
    "look":   [0.0, -8.0, -22.0, -18.0, -6.0, 6.0, 10.0, 14.0, 20.0, 10.0, 0.0],   # (+ down, the eyes on the top, then the ground)
    # feet: (ankle, ball) world, None where they stand at rest (shifted by the key's own "stand" y)
    "foot_r": [None, None, (_v(-0.18, -0.40, 0.46), _v(-0.18, -0.52, 0.42)), (_v(-0.12, -0.49, 0.62), _v(-0.12, -0.60, 0.60)),
               (_v(-0.12, -0.50, 0.98), _v(-0.12, -0.60, 0.96)), (_v(-0.12, -0.70, 1.88), _v(-0.12, -0.83, 1.82)),
               (_v(-0.13, -0.70, 1.88), _v(-0.13, -0.83, 1.82)), (_v(-0.13, -0.72, 1.88), _v(-0.13, -0.85, 1.82)),
               (_v(-0.14, -1.10, 1.05), _v(-0.14, -1.22, 1.00)), "land", "land"],
    "foot_l": [None, None, (_v(0.18, -0.08, 0.28), _v(0.18, -0.20, 0.22)), (_v(0.13, -0.33, 0.36), _v(0.13, -0.44, 0.30)),
               (_v(0.13, -0.42, 0.74), _v(0.13, -0.53, 0.70)), (_v(0.13, -0.50, 1.08), _v(0.13, -0.60, 1.04)),
               (_v(0.15, -0.66, 1.88), _v(0.15, -0.79, 1.82)), (_v(0.15, -0.68, 1.88), _v(0.15, -0.81, 1.82)),
               (_v(0.14, -1.10, 1.05), _v(0.14, -1.22, 1.00)), "land", "land"],
    # wrists: None down at the sides; "top" on the edge; else a world point
    "hands":  [None, None, "top", "top", "top", "top", "front", "air", "air", "land", None],
}
LAND_Y = -1.40


def _pose(a, T, u, land_y):
    hips = _at(list(zip(T["u"], T["hips"])), u)
    CL._pelvis(a, d=hips - P0, pitch=_at(list(zip(T["u"], T["pitch"])), u))
    SC.turn(a, "spine_01", 'X', _at(list(zip(T["u"], T["spine"])), u))
    tot = _at(list(zip(T["u"], T["pitch"])), u) + _at(list(zip(T["u"], T["spine"])), u)
    SC.turn(a, "neck_01", 'X', -0.8 * tot + _at(list(zip(T["u"], T["look"])), u))
    for side in ("l", "r"):
        keys = []
        for uu, f in zip(T["u"], T["foot_" + side]):
            if f is None:
                f = (ANK[side], ANK[side] + BALL)
            elif f == "land":
                f = (ANK[side] + Vector((0, land_y, 0)), ANK[side] + Vector((0, land_y, 0)) + BALL)
            keys.append((uu, f))
        ank = _at([(k[0], k[1][0]) for k in keys], u)
        ball = _at([(k[0], k[1][1]) for k in keys], u)
        pole = ank + Vector((0.0, -0.7, 0.45))
        SC._leg_to(a, side, ank, ball, pole)
    hk = list(zip(T["u"], T["hands"]))
    for side, sx in (("l", 1.0), ("r", -1.0)):
        keys = []
        for uu, h in hk:
            if h is None:
                sh = SC.head_of(a, "upperarm_" + side)
                w = sh + Vector((0.03 * sx, -0.03, -0.53))            # (hanging, by the thigh)
            elif h == "top":
                w = Vector((0.24 * sx, T.get("TOP_Y", TOP_Y), T.get("H", H) + 0.03))
            elif h == "air":                                           # (in the air: both arms out before him,
                sh = SC.head_of(a, "upperarm_" + side)                 #  a little apart, for balance)
                w = sh + Vector((0.06 * sx, -0.46, -0.10))
            elif h == "land":                                          # (landing: down before the knees, reaching
                sh = SC.head_of(a, "upperarm_" + side)                 #  for the ground, elbows soft)
                w = sh + Vector((0.08 * sx, -0.38, -0.42))
            elif h == "front":
                w = Vector((0.22 * sx, T.get("FAR", FAR) + 0.02, T.get("H", H) + 0.05))   # (on the top ahead, steadying)
            else:
                w = Vector((h.x + 0.25 * sx, h.y, h.z))
            keys.append((uu, w))
        w = _at(keys, u)
        on_top = any(h in ("top", "front") for uu, h in hk if abs(uu - u) < 1e-3) or _pinned(hk, u)
        w = CL._reach(a, side, w, 0.995)
        pole = w + Vector((0.45 * sx, 0.35, -0.35))
        SM.arm_to(a, side, w, pole, w + Vector((0.0, -0.15, -0.03 if on_top else -0.12)))
        SC.curl_fingers(a, side, 62.0 if on_top else 25.0, 30.0)


def _pinned(hk, u):
    for (u0, h0), (u1, h1) in zip(hk, hk[1:]):
        if u0 <= u <= u1:
            return h0 == "top" and h1 == "top"
    return False


def _clip_of(T, secs, land_y):
    n = int(round(secs * FPS))
    frames = []
    for f in range(0, n + 1, 2):
        u = f / n
        frames.append((1 + f, (lambda uu: (lambda a: _pose(a, T, uu, land_y)))(u)))
    return frames


def _check(a, T, name, secs, land_y):
    """The hands on the edge while they're meant to be: the worst distance (m) over the clip."""
    n = int(round(secs * FPS))
    worst = 0.0
    hk = list(zip(T["u"], T["hands"]))
    for f in range(0, n + 1):
        u = f / n
        if not _pinned(hk, u):
            continue
        SC.rest(a)
        SC.arms_down(a)
        _pose(a, T, u, land_y)
        for side, sx in (("l", 1.0), ("r", -1.0)):
            want = Vector((0.24 * sx, TOP_Y if T is HIGH else T["TOP_Y"], T.get("H", H) + 0.03))
            e = (SC.head_of(a, "hand_" + side) - want).length
            if e > 0.05 and "--why" in ARGS:
                print("CLIMBWHY %s u %.2f %s off %.3f shoulder %s" % (name, u, side, e, tuple(round(v, 2) for v in SC.head_of(a, "upperarm_" + side))))
            worst = max(worst, e)
    print("CLIMBCHECK %s: the hands at most %.3f m off the edge while holding it" % (name, worst), flush=True)


# ---- Vault: a waist wall 1.0 m high, its face -0.55, 0.25 thick ----
VAULT = {
    "H": 1.0, "FAR": -0.80, "TOP_Y": -0.62,
    "u":      [0.0, 0.16, 0.34, 0.52, 0.74, 1.0],
    "hips":   [P0, _v(0, -0.12, 0.86), _v(0, -0.42, 1.16), _v(0, -0.88, 1.30), _v(0, -1.30, 0.76), _v(0, -1.306, 0.981)],
    "pitch":  [0.0, 30.0, 50.0, 8.0, 22.0, 0.0],
    "spine":  [0.0, 10.0, 4.0, 0.0, 8.0, 0.0],
    "look":   [0.0, 10.0, 16.0, 14.0, 6.0, 0.0],
    "foot_r": [None, None, (_v(-0.12, -0.42, 1.12), _v(-0.12, -0.54, 1.08)), (_v(-0.12, -1.05, 0.84), _v(-0.12, -1.17, 0.80)), "land", "land"],
    "foot_l": [None, None, (_v(0.12, -0.42, 1.12), _v(0.12, -0.54, 1.08)), (_v(0.12, -1.05, 0.84), _v(0.12, -1.17, 0.80)), "land", "land"],
    "hands":  [None, "top", "top", "air", "land", None],   # (pushed off as the hips go over, out before him, down to land)
}
VAULT_LAND = -1.30

# ---- ClimbUp: as ClimbHigh to the crouch on the top, then up on his feet there (a deep top: a platform, a roof) ----
UP = dict(HIGH)
UP["u"] = [0.0, 0.10, 0.20, 0.30, 0.45, 0.58, 0.72, 1.0]
for k in ("hips", "pitch", "spine", "look", "foot_r", "foot_l", "hands"):
    UP[k] = HIGH[k][:7] + [None]
UP["hips"][-1] = _v(0, -0.86, H + 0.981)
UP["pitch"][-1] = 0.0
UP["spine"][-1] = 0.0
UP["look"][-1] = 0.0
UP["foot_r"][-1] = (_v(-0.207, -0.87, H + 0.074), _v(-0.203, -1.0, H + 0.008))
UP["foot_l"][-1] = (_v(0.207, -0.87, H + 0.074), _v(0.211, -1.0, H + 0.008))
UP["hands"][-1] = None


def probe(a):
    SC.rest(a)
    SC.arms_down(a)
    for b in ("pelvis", "spine_03", "neck_01", "head", "upperarm_l", "lowerarm_l", "hand_l", "thigh_l", "calf_l", "foot_l", "ball_l"):
        if b in a.pose.bones:
            print("PROBE %s %s" % (b, tuple(round(v, 3) for v in SC.head_of(a, b))))


def main():
    c = [c for c in CC.CROWD if c[0] == "m1"][0]
    SC.clear()
    SC.stride = SC.STRIDE.get(c[9], 1.0)
    arm, objs = SC.build(c)
    if "--probe" in ARGS:
        probe(arm)
        return
    for o in objs:
        if o.name in bpy.data.objects and o != arm:
            o.hide_render = True
    VAULT["TOP_Y"] = -0.62
    if "--strip" in ARGS:
        for o in objs:
            if o.name in bpy.data.objects:
                o.hide_render = False
        strip(arm, os.path.abspath(ARGS[ARGS.index("--strip") + 1]))
        return
    _check(arm, HIGH, "ClimbHigh", 2.6, LAND_Y)
    _check(arm, VAULT, "Vault", 1.4, VAULT_LAND)
    SC.clip(arm, "ClimbHigh", _clip_of(HIGH, 2.6, LAND_Y))
    SC.clip(arm, "ClimbUp", _clip_of(UP, 2.4, 0.0))
    SC.clip(arm, "Vault", _clip_of(VAULT, 1.4, VAULT_LAND))
    SM.OUT = OUT
    SM.export(arm)
    print("CLIMBCLIPS done", flush=True)


def strip(arm, out_dir):
    """Side views of each clip's poses, a wall in them (not exported)."""
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_EEVEE_NEXT' if 'BLENDER_EEVEE_NEXT' in [e.identifier for e in sc.render.bl_rna.properties["engine"].enum_items] else 'BLENDER_EEVEE'
    sc.render.resolution_x, sc.render.resolution_y = 420, 560
    sc.render.image_settings.file_format = 'JPEG'
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    cam.data.lens = 28
    cam.location = (4.2, -0.9, 1.5)
    cam.rotation_euler = (Vector((0, -0.9, 1.2)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    sc.camera = cam
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", 'SUN'))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(50), 0, math.radians(60))
    sc.collection.objects.link(sun)
    os.makedirs(out_dir, exist_ok=True)
    for name, T, secs, land, h, face, far in (("high", HIGH, 2.6, LAND_Y, H, FACE, FAR), ("vault", VAULT, 1.4, VAULT_LAND, 1.0, -0.55, -0.80)):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, (face + far) / 2, h / 2))
        wall = bpy.context.active_object
        wall.scale = (3.0, far - face, h)
        wall.scale = (3.0, abs(far - face), h)
        for u in (0.0, 0.1, 0.2, 0.3, 0.38, 0.45, 0.52, 0.58, 0.65, 0.7, 0.78, 0.86, 0.93, 1.0) if name == "high" else (0.0, 0.16, 0.25, 0.34, 0.43, 0.52, 0.63, 0.74, 0.87, 1.0):
            SC.rest(arm)
            SC.arms_down(arm)
            if arm.animation_data:
                arm.animation_data.action = None
            _pose(arm, T, u, land)
            sc.render.filepath = os.path.join(out_dir, "%s_%03d.jpg" % (name, int(u * 100)))
            bpy.ops.render.render(write_still=True)
        bpy.data.objects.remove(wall)


if __name__ == "__main__":
    main()
