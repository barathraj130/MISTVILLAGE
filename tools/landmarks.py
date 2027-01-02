"""
Coimbatore's well-known buildings as the city sees them from the street, each designed on its own real footprint
(OpenStreetMap, the same outlines the city tiles hold: tools/landmark_lots.py finds them). Public places carry their
real names; privately owned ones (businesses, trusts, associations) a name of the story's own. Lettering in Tamil and Hindi is not made here (Blender
cannot shape those scripts): it is listed with the landmark in godot/assets/landmarks/landmarks.json "labels" and
drawn by the game (Label3D).

Each design: origin on its footprint at ground level, its front (the street side) towards -Y.

    Blender -b --factory-startup --python tools/landmarks.py -- [names...] [--preview DIR] [--no-export]

Writes godot/assets/landmarks/<name>.glb; city_streamer.gd puts each in place of the plain blocks on its lots.
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import story_rooms as R  # noqa: E402  (box / cyl / text / mat / dome)
from hotel_grand import palm  # noqa: E402

OUT = os.path.join(HERE, "..", "godot", "assets", "landmarks")
BUS = os.path.join(HERE, "..", "godot", "assets", "vehicles", "fleet_bus.glb")
RAIL_YELLOW = (1.0, 0.78, 0.0)


def bus(x, y, yaw):
    """A city bus (godot/assets/vehicles/fleet_bus.glb: 10.9 m along its X) parked at x, y."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=BUS)
    new = set(bpy.data.objects) - before
    pivot = R._link(bpy.data.objects.new("BusPivot", None))        # the whole bus turns about one point
    for o in new:
        if o.parent is None:
            o.parent = pivot
    pivot.location = (x, y, 0.0)
    pivot.rotation_euler = (0, 0, yaw)
    bpy.context.view_layer.update()


def arcade(x0, x1, y, h, bay, pier, arch_m, wall_m):
    """A colonnade along a front: square piers every `bay` metres, round arches between them (a verandah)."""
    n = max(1, int(round((x1 - x0) / bay)))
    step = (x1 - x0) / n
    for k in range(n + 1):
        R.box((x0 + k * step, y, h / 2), (pier, pier, h), wall_m, 0.01)
    for k in range(n):                                   # each opening's arch: a band round its top (a half ring)
        cx = x0 + (k + 0.5) * step
        r = step / 2 - pier / 2
        for j in range(9):
            a = math.pi * j / 8
            R.box((cx + math.cos(a) * r, y, h - r * 0.55 + math.sin(a) * r * 0.55), (0.35, pier, 0.35), arch_m,
                  rot=(0, -a, 0))
    R.box(((x0 + x1) / 2, y, h + 0.35), (x1 - x0 + pier, pier, 0.7), wall_m, 0.01)


def windows_row(x0, x1, y, z, w, h, n, glass, frame, arched=False):
    for k in range(n):
        cx = x0 + (k + 0.5) * (x1 - x0) / n
        R.box((cx, y - 0.02, z), (w + 0.16, 0.06, h + 0.16), frame)
        R.box((cx, y - 0.05, z), (w, 0.04, h), glass)
        if arched:
            R.cyl((cx, y - 0.05, z + h / 2), w / 2, 0.04, glass, 16, rot=(math.pi / 2, 0, 0))
            R.cyl((cx, y - 0.02, z + h / 2), w / 2 + 0.08, 0.06, frame, 16, rot=(math.pi / 2, 0, 0))


# ---- Coimbatore Junction ----------------------------------------------------------------------------------------
def station():
    """Coimbatore Junction as it stands today (the user, 2027-01-02: "design good junction", "rebuild station in
    game"; from the station's photographs on Wikimedia Commons): the long two-floor building beside platform 1
    (124 m), white pilasters with glass between them, an orange band sloping out over the ground floor and a deep
    orange fascia along the top; name boards on legs along the roof (English in blue, Tamil in red, Hindi in green);
    the entrance block standing forward with the porch for cars and autos, its orange fascia carrying the three
    blue boards; the clock tower over the entrance (a glass base, an orange band, the yellow tiled shaft with a clock
    on each face, an orange cornice and the curved top); the tall yellow drum with its round window to the west;
    behind, the platform under its long roof on steel columns, and the tracks."""
    L, Dp = 124.0, 13.7
    white = R.mat("rail_white", (0.9, 0.9, 0.87), 0.6)
    orange = R.mat("rail_orange", (0.78, 0.17, 0.03), 0.85)
    orange_d = R.mat("rail_orange_joint", (0.5, 0.1, 0.02), 0.5, 0.1)
    yellow_t = R.mat("rail_tower_yellow", (0.9, 0.58, 0.06), 0.45)
    tile_line = R.mat("rail_tile_line", (0.62, 0.38, 0.04), 0.5)
    glass = R.mat("rail_glass_blue", (0.16, 0.3, 0.44), 0.08, 0.6)
    shop = R.mat("rail_shopfront", (0.12, 0.15, 0.17), 0.2, 0.4)
    blue_b = R.mat("rail_board_blue", (0.04, 0.05, 0.26), 0.5)
    letters_w = R.mat("letters_white", (0.97, 0.97, 0.97), 0.4)
    letters_b = R.mat("rail_letters_blue", (0.1, 0.18, 0.5), 0.4)
    roof = R.mat("platform_roof", (0.45, 0.47, 0.5), 0.5, 0.4)
    steel = R.mat("rail_steel", (0.3, 0.32, 0.35), 0.4, 0.8)
    yellow = R.mat("rail_board_yellow", RAIL_YELLOW, 0.5)
    H = 11.6                                                        # the roof line (two floors and the fascia)

    def front(x0, x1, yf, bays):
        """One face towards -Y at y = yf: glass between white pilasters on both floors, the orange band sloping out
        over the ground floor, the deep orange fascia leaning out along the top, its joints."""
        w = x1 - x0
        R.box(((x0 + x1) / 2, yf - 0.02, 2.2), (w - 0.4, 0.06, 3.6), shop)          # ground floor: shops, doors
        R.box(((x0 + x1) / 2, yf - 0.02, 7.0), (w - 0.4, 0.06, 3.0), glass)         # first floor: blue glass
        for k in range(bays + 1):
            x = x0 + k * w / bays
            R.box((x, yf - 0.2, 4.5), (0.75, 0.4, 9.0), white, 0.01)
        R.box(((x0 + x1) / 2, yf - 0.2, 4.4), (w, 0.4, 0.5), white)                 # the floor line
        R.box(((x0 + x1) / 2, yf - 0.85, 4.95), (w, 0.2, 1.3), orange, 0.01, rot=(math.radians(-35), 0, 0))
        R.box(((x0 + x1) / 2, yf - 0.75, 10.2), (w + 0.4, 0.25, 2.9), orange, 0.01, rot=(math.radians(-10), 0, 0))
        for k in range(int(w / 3.0)):                                                # the fascia's panel joints
            x = x0 + 1.5 + k * 3.0
            R.box((x, yf - 0.9, 10.2), (0.06, 0.05, 2.8), orange_d, rot=(math.radians(-10), 0, 0))
        R.box(((x0 + x1) / 2, yf - 0.5, H + 0.15), (w + 0.6, 1.2, 0.3), white)

    # the long body
    R.box((0, 0, H / 2), (L, Dp, H), white, 0.02)
    front(-L / 2, L / 2, -Dp / 2, 30)
    for s in (-1, 1):                                               # its ends: the fascia round the corners
        R.box((s * (L / 2 + 0.6), 0, 10.2), (0.25, Dp, 2.9), orange, 0.01)
    # the yellow drum to the west: full height, a slit window and the round window near its top
    dx = -40.0
    R.cyl((dx, -Dp / 2, (H + 1.2) / 2), 3.6, H + 1.2, yellow_t, 40)
    R.cyl((dx, -Dp / 2, H + 1.4), 3.8, 0.45, orange, 40)
    R.box((dx, -Dp / 2 - 3.62, 5.0), (1.3, 0.08, 6.0), glass)
    R.cyl((dx, -Dp / 2 - 3.62, 10.4), 1.3, 0.1, glass, 28, rot=(math.pi / 2, 0, 0))
    R.cyl((dx, -Dp / 2 - 3.6, 10.4), 1.6, 0.08, orange, 28, rot=(math.pi / 2, 0, 0))
    # the entrance block, forward of the body
    ex, ew, ed = 11.0, 23.0, 11.0
    ey = -Dp / 2 - ed / 2
    R.box((ex, ey, H / 2), (ew, ed, H), white, 0.02)
    front(ex - ew / 2, ex + ew / 2, -Dp / 2 - ed, 6)
    for s in (-1, 1):
        R.box((ex + s * (ew / 2 + 0.6), ey, 10.2), (0.25, ed + 1.2, 2.9), orange, 0.01)
        R.box((ex + s * (ew / 2 + 0.05), ey, 7.0), (0.06, ed - 1.0, 3.0), glass)
    # the porch for cars and autos: its slab on round white pillars, the orange fascia with the three blue boards
    pz = -Dp / 2 - ed
    pd, pw = 11.5, ew - 2.0
    R.box((ex, pz - pd / 2, 4.7), (pw, pd, 0.4), white, 0.02)
    R.box((ex, pz - pd - 0.1, 4.6), (pw + 0.4, 0.3, 1.9), orange, 0.01)
    for s in (-1, 1):
        R.box((ex + s * (pw / 2 + 0.05), pz - pd / 2, 4.6), (0.3, pd, 1.9), orange, 0.01)
    for sx in (-1, 0, 1):
        for yy in (pz - pd + 0.6, pz - 3.0):
            if sx == 0 and yy > pz - 4:
                continue
            R.cyl((ex + sx * (pw / 2 - 0.8), yy, 2.0), 0.35, 4.0, white, 20)
    for k, bx in enumerate((-6.4, 0.0, 6.4)):                      # Tamil, Hindi (labels), English
        R.box((ex + bx, pz - pd - 0.3, 4.6), (5.8, 0.1, 1.4), blue_b)
    R.text("COIMBATORE", (ex + 6.4, pz - pd - 0.37, 4.6), 0.78, letters_w, "-y")
    # the clock tower over the entrance block
    tx, ty = ex, ey + 1.0
    bt = H + 6.0                                                     # its glass base above the roof
    R.box((tx, ty, (H + bt) / 2), (6.6, 6.6, bt - H), white, 0.01)
    for f in range(4):
        a = f * math.pi / 2
        nx, ny = -math.sin(a), -math.cos(a)
        fy = abs(ny) > 0.5
        R.box((tx + nx * 3.32, ty + ny * 3.32, (H + bt) / 2 + 0.2), (5.6 if fy else 0.06, 0.06 if fy else 5.6, bt - H - 1.0), glass)
        R.box((tx + nx * 3.34, ty + ny * 3.34, (H + bt) / 2 + 0.2), (0.25 if fy else 0.06, 0.06 if fy else 0.25, bt - H - 1.0), white)
    R.box((tx, ty, bt + 0.3), (7.3, 7.3, 0.6), orange, 0.02)          # the orange band (stepped out)
    R.box((tx, ty, bt + 0.8), (7.9, 7.9, 0.45), orange, 0.02)
    sh0, sh1 = bt + 1.05, bt + 8.2                                    # the yellow tiled shaft
    R.box((tx, ty, (sh0 + sh1) / 2), (5.6, 5.6, sh1 - sh0), yellow_t, 0.01)
    for f in range(4):
        a = f * math.pi / 2
        nx, ny = -math.sin(a), -math.cos(a)
        fy = abs(ny) > 0.5
        ux, uy = math.cos(a), -math.sin(a)                           # along the face
        c = Vector((tx + nx * 2.81, ty + ny * 2.81, 0))
        for j in range(1, 7):                                        # the tile lines
            z = sh0 + j * (sh1 - sh0) / 7
            R.box((c.x, c.y, z), (5.5 if fy else 0.03, 0.03 if fy else 5.5, 0.05), tile_line)
        for j in (-1, 1):
            R.box((c.x + ux * j * 1.4, c.y + uy * j * 1.4, (sh0 + sh1) / 2), (0.05 if fy else 0.03, 0.03 if fy else 0.05, sh1 - sh0), tile_line)
        cz = sh1 - 1.7                                               # its clock
        R.cyl((c.x + nx * 0.03, c.y + ny * 0.03, cz), 1.2, 0.08, R.mat("clock_rim", (0.15, 0.15, 0.17), 0.4), 32,
              rot=(math.pi / 2, 0, -a))
        R.cyl((c.x + nx * 0.08, c.y + ny * 0.08, cz), 1.05, 0.06, R.mat("clock_face", (0.97, 0.96, 0.9), 0.4), 32,
              rot=(math.pi / 2, 0, -a))
        for ang, ln in ((math.radians(-60), 0.62), (math.radians(40), 0.88)):
            R.box((c.x + nx * 0.13 + ux * math.sin(ang) * ln / 2, c.y + ny * 0.13 + uy * math.sin(ang) * ln / 2,
                   cz + math.cos(ang) * ln / 2), (0.07, 0.03, ln), R.mat("clock_hand", (0.05, 0.05, 0.05), 0.4),
                  rot=(0, ang, -a))
    R.box((tx, ty, sh1 + 0.3), (6.5, 6.5, 0.6), orange, 0.02)       # the orange cornice
    n = 15                                                           # the curved top, its orange edge
    for k in range(n):
        u = -1 + (k + 0.5) * 2 / n
        h = 1.9 * math.sqrt(max(0.0, 1 - u * u * 0.92))
        R.box((tx + u * 2.9, ty, sh1 + 0.6 + h / 2), (5.8 / n + 0.01, 5.4, h), yellow_t)
        R.box((tx + u * 3.05, ty, sh1 + 0.6 + h + 0.12), (6.1 / n + 0.02, 5.9, 0.26), orange)
    R.cyl((tx, ty, sh1 + 3.3), 0.05, 1.2, steel, 8)
    # the name boards on legs along the roof: English in blue here, Tamil and Hindi drawn by the game (labels)
    for bx, bw, kind in ROOF_BOARDS:
        R.box((bx, -Dp / 2 + 0.9, H + 1.45), (bw, 0.14, 1.7), white, 0.01)
        for s in (-1, 1):
            R.box((bx + s * (bw / 2 - 0.6), -Dp / 2 + 1.0, H + 0.45), (0.1, 0.1, 0.6), steel)
        if kind == "en":
            R.text("COIMBATORE JUNCTION", (bx, -Dp / 2 + 0.82, H + 1.45), 1.0, letters_b, "-y")
    # the platform: its roof on steel columns, the platform edge, two tracks
    py = Dp / 2 + 5.5
    R.box((0, py, 0.45), (L + 40, 11.0, 0.9), R.mat("platform_slab", (0.62, 0.6, 0.56), 0.8))
    R.box((0, py + 5.3, 0.88), (L + 40, 0.4, 0.04), yellow)
    R.box((0, py, 6.0), (L + 40, 10.0, 0.25), roof)
    for k in range(28):
        R.cyl((-L / 2 - 20 + 2 + k * (L + 36) / 27, py, 3.4), 0.15, 5.2, steel, 12)
    ballast = R.mat("ballast", (0.36, 0.34, 0.32), 0.95)
    rail = R.mat("rail_steel_top", (0.55, 0.55, 0.56), 0.3, 0.9)
    sleeper = R.mat("sleeper", (0.42, 0.4, 0.38), 0.8)
    for ty2 in (py + 9.0, py + 14.0):
        R.box((0, ty2, 0.15), (L + 40, 3.6, 0.3), ballast)
        for k in range(110):
            R.box((-L / 2 - 20 + k * (L + 40) / 109, ty2, 0.33), (0.25, 2.6, 0.08), sleeper)
        for s in (-1, 1):
            R.box((0, ty2 + s * 0.84, 0.44), (L + 40, 0.08, 0.15), rail)
    # the forecourt: red and grey paving in bands, two palms
    R.box((ex, pz - 9.0, 0.06), (ew + 30, 20.0, 0.12), R.mat("forecourt", (0.5, 0.49, 0.47), 0.8))
    for k in range(9):
        R.box((ex - 24 + k * 6.0, pz - 9.0, 0.125), (3.0, 20.0, 0.01), R.mat("forecourt_red", (0.55, 0.3, 0.25), 0.8))
    for x in (ex - 20, ex + 20):
        palm(x, pz - 15.0, 5.0)


# the roof's name boards: [x, width, language] (Tamil and Hindi lettering in landmarks.json labels)
ROOF_BOARDS = [(-14.0, 14.0, "en"), (-54.0, 12.0, "ta"), (30.0, 12.0, "ta"), (-27.0, 9.0, "hi"),
               (46.0, 14.0, "en")]

# ---- Gandhipuram bus stands --------------------------------------------------------------------------------------
def bus_shed(length, width, h, roof_m, col_m):
    """A bus stand's platform: a raised island, a long butterfly roof on a row of concrete columns, benches."""
    R.box((0, 0, 0.15), (width * 0.45, length, 0.3), R.mat("bus_platform", (0.6, 0.58, 0.54), 0.8))
    for s in (-1, 1):
        R.box((s * width / 4, 0, h + 0.35 * s * 0 + 0.3), (width / 2 + 0.1, length, 0.25), roof_m, 0.01,
              rot=(0, s * math.radians(-6), 0))
    for k in range(int(length / 6) + 1):
        y = -length / 2 + k * length / int(length / 6)
        R.box((0, y, h / 2), (0.6, 0.6, h), col_m, 0.01)
        if k % 2:
            R.box((0, y + 1.5, 0.75), (0.5, 2.2, 0.08), R.mat("bench_steel", (0.6, 0.62, 0.64), 0.3, 0.7))


def bus_central():
    """Gandhipuram Central Bus Stand (mofussil buses): the long island platform under its butterfly roof, the office
    and enquiry block at the south end with the stand's name, buses angled in the bays both sides."""
    Ln = 78.0
    concrete = R.mat("bus_concrete", (0.78, 0.76, 0.72), 0.85)
    roof = R.mat("bus_roof_green", (0.15, 0.42, 0.3), 0.6)
    bus_shed(Ln, 14.0, 4.6, roof, concrete)
    R.box((0, -Ln / 2 - 4.0, 3.5), (9.0, 8.0, 7.0), concrete, 0.02)               # the office and enquiry
    R.box((0, -Ln / 2 - 8.05, 2.0), (6.0, 0.1, 2.4), R.mat("enquiry_glass", (0.2, 0.25, 0.28), 0.2, 0.3))
    R.box((0, -Ln / 2 - 8.1, 5.6), (8.6, 0.12, 1.8), R.mat("bus_board_green", (0.05, 0.35, 0.2), 0.5))
    R.text("GANDHIPURAM CENTRAL BUS STAND", (0, -Ln / 2 - 8.18, 5.25), 0.42, R.mat("letters_white", (0.97, 0.97, 0.97), 0.4), "-y")
    for k in range(5):
        for s in (-1, 1):
            bus(s * 7.0, -Ln / 2 + 12 + k * 14.0, math.pi / 2 + s * math.radians(20))


def bus_town():
    """Gandhipuram Town Bus Stand: the four-floor shops-and-offices block along the road with the stand's name,
    an arched passage through to the bays; behind it the long platform under its roof, the city buses at it."""
    W, D, H = 92.0, 13.0, 14.0
    plaster = R.mat("town_plaster", (0.85, 0.82, 0.74), 0.85)
    band = R.mat("town_band_blue", (0.12, 0.3, 0.55), 0.6)
    glass = R.mat("rail_glass", (0.18, 0.22, 0.24), 0.2, 0.3)
    frame = R.mat("rail_frame", (0.92, 0.9, 0.85), 0.5)
    R.box((0, 0, H / 2), (W, D, H), plaster, 0.03)
    for f in range(1, 4):
        R.box((0, -D / 2 - 0.1, f * 3.5), (W, 0.25, 0.35), band)
        windows_row(-W / 2 + 1, W / 2 - 1, -D / 2 - 0.02, f * 3.5 + 1.7, 1.6, 1.5, 24, glass, frame)
    for k in range(18):                                             # shop shutters on the ground floor
        x = -W / 2 + 3 + k * (W - 6) / 17
        if abs(x) < 6:
            continue
        R.box((x, -D / 2 - 0.03, 1.4), (3.6, 0.05, 2.6), R.mat("shutter_grey", (0.55, 0.56, 0.57), 0.5, 0.6))
        R.box((x, -D / 2 - 0.4, 3.1), (4.6, 0.8, 0.12), R.mat("shop_awning", (0.75, 0.25, 0.15), 0.7))
    R.box((0, -D / 2 - 0.05, 2.2), (9.0, 0.1, 4.4), R.mat("passage_dark", (0.1, 0.1, 0.1), 0.9))      # the passage
    R.cyl((0, -D / 2 - 0.06, 4.4), 4.5, 0.1, R.mat("passage_dark", (0.1, 0.1, 0.1), 0.9), 24, rot=(math.pi / 2, 0, 0))
    R.box((0, -D / 2 - 0.15, H - 1.2), (30.0, 0.15, 2.0), R.mat("bus_board_green", (0.05, 0.35, 0.2), 0.5))
    R.text("GANDHIPURAM TOWN BUS STAND", (0, -D / 2 - 0.25, H - 1.0), 0.75, R.mat("letters_white", (0.97, 0.97, 0.97), 0.4), "-y")
    R.box((0, 0, H + 0.4), (W + 0.4, D + 0.4, 0.8), band)
    # the platform behind (its footprint: 70 m x 6.5 m, 19.3 m back, 12 m along)
    R.box((12.0, 19.3, 0.15), (70.0, 6.5, 0.3), R.mat("bus_platform", (0.6, 0.58, 0.54), 0.8))
    R.box((12.0, 19.3, 4.8), (72.0, 13.0, 0.25), R.mat("bus_roof_green", (0.15, 0.42, 0.3), 0.6))
    for k in range(13):
        R.box((12.0 - 35 + k * 70 / 12, 19.3, 2.4), (0.5, 0.5, 4.8), R.mat("bus_concrete", (0.78, 0.76, 0.72), 0.85))
    for k in range(5):
        bus(12.0 - 28 + k * 14.0, 19.3 + 7.5, math.radians(-70))


# ---- the malls (names of the story's own) ------------------------------------------------------------------------
def mall(W, D, H, name, panel, accent, forecourt):
    """A modern Coimbatore mall: a big box in aluminium-composite panels of two tones with glazed bands, a full-height
    glass atrium at the middle of the front under a steel canopy with the name lit above it, a multiplex block on
    the roof, side entrances, palms and bollards on the forecourt (`forecourt` metres deep, in front of -D/2)."""
    glass = R.mat("mall_glass", (0.2, 0.32, 0.4), 0.05, 0.8)
    lit = R.mat("mall_lit", (1.0, 0.95, 0.85), 0.3, emit=(1.0, 0.92, 0.75), strength=2.5)
    steel = R.mat("mall_steel", (0.75, 0.76, 0.78), 0.3, 0.9)
    paving = R.mat("mall_paving", (0.62, 0.58, 0.52), 0.7)
    y0 = -D / 2
    R.box((0, 0, H / 2), (W, D, H), panel, 0.05)
    for z in (H * 0.33, H * 0.66):                                       # glazed bands round the box
        R.box((0, y0 - 0.05, z), (W - 0.5, 0.1, 1.6), glass)
        for sx in (-1, 1):
            R.box((sx * (W / 2 + 0.05), 0, z), (0.1, D - 0.5, 1.6), glass)
    for k in range(int(W / 6)):                                          # panel joints in the accent tone
        x = -W / 2 + 3 + k * 6.0
        R.box((x, y0 - 0.06, H / 2), (0.3, 0.12, H), accent)
    aw = min(40.0, W * 0.4)                                              # the atrium
    R.box((0, y0 - 1.5, (H + 6) / 2), (aw, 3.0, H + 6), glass)
    for k in range(9):
        R.box((-aw / 2 + k * aw / 8, y0 - 3.05, (H + 6) / 2), (0.25, 0.25, H + 6), steel)
    for z in range(5, int(H + 6), 5):
        R.box((0, y0 - 3.05, z), (aw, 0.2, 0.2), steel)
    R.box((0, y0 - 7.0, 5.2), (aw + 6, 8.0, 0.5), steel, 0.02)          # the canopy
    for sx in (-1, 1):
        R.cyl((sx * (aw / 2 + 2), y0 - 10.5, 2.6), 0.25, 5.2, steel, 16)
    R.box((0, y0 - 3.4, H + 3.5), (aw - 2, 0.3, 4.0), accent)            # the name over the atrium
    R.text(name, (0, y0 - 3.6, H + 3.0), min(2.6, (aw - 3) / (len(name) * 0.62)), lit, "-y")
    mw, md = W * 0.38, D * 0.35                                          # the multiplex on the roof
    R.box((W / 2 - mw / 2 - 2, D / 2 - md / 2 - 2, H + 5), (mw, md, 10), accent, 0.05)
    R.text("MULTIPLEX", (W / 2 - mw / 2 - 2, D / 2 - md - 2.1, H + 6), 1.6, lit, "-y")
    for sx in (-1, 1):                                                   # side entrances
        R.box((sx * (W / 2 + 0.1), -D / 6, 3.0), (0.2, 10.0, 6.0), glass)
        R.box((sx * (W / 2 + 2.5), -D / 6, 6.2), (5.0, 12.0, 0.4), steel)
    R.box((0, y0 - forecourt / 2, 0.06), (W + 10, forecourt, 0.12), paving)
    for k in range(-3, 4):
        if k:
            palm(k * W / 8, y0 - forecourt + 3.0, 6.0)
    for k in range(14):
        R.cyl((-W / 2 + 4 + k * (W - 8) / 13, y0 - forecourt + 0.6, 0.45), 0.12, 0.9, steel, 10)
    R.text("FOOD COURT", (-W / 4, y0 - 0.1, H * 0.66 + 1.6), 1.0, lit, "-y")


def mall_avinashi():
    """The Noyyal Galleria on Avinashi Road (where Fun Republic stands): 62 m along the road, 104 m deep."""
    mall(62.0, 104.0, 18.0, "THE NOYYAL GALLERIA", R.mat("acp_silver", (0.72, 0.73, 0.75), 0.35, 0.6),
         R.mat("acp_red", (0.62, 0.08, 0.1), 0.4, 0.3), 10.0)


def mall_sathy():
    """Kongu Mall on Sathy Road, Saravanampatti (where Prozone stands): 170 m along the road, 100 m deep."""
    mall(170.0, 100.0, 22.0, "KONGU MALL", R.mat("acp_sand", (0.78, 0.7, 0.58), 0.4, 0.4),
         R.mat("acp_teal", (0.05, 0.38, 0.42), 0.4, 0.4), 15.0)


LANDMARKS = {"station": station, "bus_central": bus_central, "bus_town": bus_town, "mall_avinashi": mall_avinashi,
             "mall_sathy": mall_sathy}


# ---- civic and heritage ------------------------------------------------------------------------------------------
def gable(cx, cy, w, d, z, rise, m):
    """A pitched roof over a w (x) by d (y) block whose eaves are at z, ridge along y."""
    ang = math.atan2(rise, w / 2)
    ln = math.hypot(rise, w / 2)
    for s in (-1, 1):
        R.box((cx + s * w / 4, cy, z + rise / 2), (ln + 0.3, d + 0.6, 0.25), m, rot=(0, s * ang, 0))


def pointed_window(x, y, z, w, h, glass, frame, facing_y=True):
    """A tall window with a pointed (gothic) head, on a face looking -y (facing_y) or -x."""
    if facing_y:
        R.box((x, y, z), (w, 0.06, h), glass)
        R.box((x, y, z + h / 2), (w * 0.72, 0.06, w * 0.72), glass, rot=(0, math.radians(45), 0))
        R.box((x, y + 0.02, z - h / 2 - 0.1), (w + 0.3, 0.1, 0.12), frame)
    else:
        R.box((x, y, z), (0.06, w, h), glass)
        R.box((x, y, z + h / 2), (0.06, w * 0.72, w * 0.72), glass, rot=(math.radians(45), 0, 0))


def india_flag(x, y, top):
    """The national flag's pole: the flag is the game's, flown 6 AM to 6 PM (landmarks.json "flag": [x, y, top])."""
    from hotel_grand import flagpole
    flagpole(x, y, top)


def _arch_row(x0, x1, y, z0, spring, n, pier, depth, wall, trim, top=None):
    """A row of round arches on square piers (a verandah's face): the piers from z0 to the springing, each bay's
    spandrel (the wall between the arch and the band over it) as one mesh with its soffit, a cream keyline round each
    arch and its keystone. Returns the height of the band's top."""
    import bmesh
    step = (x1 - x0) / n
    r = step / 2 - pier / 2
    top = top if top is not None else spring + r + 0.45
    for k in range(n + 1):
        x = x0 + k * step
        R.box((x, y, (z0 + spring) / 2), (pier, depth, spring - z0), wall)
        R.box((x, y - depth / 2 - 0.03, spring - 0.12), (pier + 0.12, 0.08, 0.24), trim)   # the impost
        R.box((x, y, z0 + 0.2), (pier + 0.14, depth + 0.14, 0.4), trim)                    # the base
    segs = 12
    for k in range(n):
        cx = x0 + (k + 0.5) * step
        bm = bmesh.new()
        arc = [(cx - r * math.cos(math.pi * i / segs), spring + r * math.sin(math.pi * i / segs)) for i in range(segs + 1)]
        f = [bm.verts.new((ax, y - depth / 2, az)) for ax, az in arc]
        b = [bm.verts.new((ax, y + depth / 2, az)) for ax, az in arc]
        ft = [bm.verts.new((ax, y - depth / 2, top)) for ax, _ in arc]
        bt = [bm.verts.new((ax, y + depth / 2, top)) for ax, _ in arc]
        for i in range(segs):
            bm.faces.new((f[i], f[i + 1], ft[i + 1], ft[i]))
            bm.faces.new((b[i + 1], b[i], bt[i], bt[i + 1]))
            bm.faces.new((b[i], b[i + 1], f[i + 1], f[i]))
        bm.normal_update()
        R._uv_box(bm, wall.get("uv_scale", 1.0))
        me = bpy.data.meshes.new("Arch")
        bm.to_mesh(me)
        bm.free()
        me.materials.append(wall)
        R._link(bpy.data.objects.new("Arch", me))
        bm = bmesh.new()                                     # the keyline: a cream band round the arch's face
        yk = y - depth / 2 - 0.025
        inner = [bm.verts.new((cx - r * math.cos(math.pi * i / segs), yk, spring + r * math.sin(math.pi * i / segs)))
                 for i in range(segs + 1)]
        outer = [bm.verts.new((cx - (r + 0.2) * math.cos(math.pi * i / segs), yk,
                               spring + (r + 0.2) * math.sin(math.pi * i / segs))) for i in range(segs + 1)]
        for i in range(segs):
            bm.faces.new((inner[i], inner[i + 1], outer[i + 1], outer[i]))
        bm.normal_update()
        R._uv_box(bm, 1.0)
        me = bpy.data.meshes.new("Keyline")
        bm.to_mesh(me)
        bm.free()
        me.materials.append(trim)
        R._link(bpy.data.objects.new("Keyline", me))
        R.box((cx, yk - 0.03, spring + r + 0.05), (0.3, 0.08, 0.42), trim)                  # the keystone
    R.box(((x0 + x1) / 2, y, top + 0.15), (x1 - x0 + pier, depth + 0.1, 0.3), trim)          # the band over it
    return top + 0.3


def _balustrade(x0, x1, y, z, m, h=0.9, along_x=True):
    """A parapet of short balusters between a plinth course and a handrail."""
    ln = x1 - x0
    mid = (x0 + x1) / 2
    size = (ln, 0.32, 0.16) if along_x else (0.32, ln, 0.16)
    c = (mid, y) if along_x else (y, mid)
    R.box((c[0], c[1], z + 0.08), size, m)
    R.box((c[0], c[1], z + h - 0.07), (size[0] + (0.06 if along_x else 0.1), size[1] + (0.06 if not along_x else 0.1), 0.14), m)
    n = int(ln / 0.34)
    for k in range(n):
        t = x0 + (k + 0.5) * ln / n
        p = (t, y) if along_x else (y, t)
        R.cyl((p[0], p[1], z + h / 2), 0.07, h - 0.3, m, 6)


def _chhatri(x, y, z, s, cream, red, brass):
    """A chhatri: a small domed kiosk on four posts, as the Indo-Saracenic builders set on a roof's corners."""
    R.box((x, y, z + 0.12 * s), (1.5 * s, 1.5 * s, 0.24 * s), cream)
    for dx in (-1, 1):
        for dy in (-1, 1):
            R.box((x + dx * 0.58 * s, y + dy * 0.58 * s, z + 0.24 * s + 0.75 * s), (0.16 * s, 0.16 * s, 1.5 * s), cream)
    R.box((x, y, z + 1.86 * s), (1.7 * s, 1.7 * s, 0.24 * s), red)
    R.dome((x, y, z + 1.98 * s), 0.72 * s, 0.9 * s, cream, segs=16)
    R.cyl((x, y, z + 3.05 * s), 0.05 * s, 0.5 * s, brass, 6)


def collectorate():
    """The District Collectorate, Coimbatore (the user, 2027-01-02: "redesign collectorate"): a Madras Presidency
    government office as the Indo-Saracenic builders left them, painted the terracotta red the State's old offices
    wear, trimmed in cream. A long two-floor front range behind a verandah of round arches on both floors (the upper
    one behind its balustrade), its offices' tall doors with green shutters folded back; a pavilion at each end with a
    chhatri on its roof. In the middle the entrance pavilion comes forward: the great arched doorway, three arched
    windows over it on their balcony, the name board, and the tower rising from it with a clock on three faces, an
    eight-sided drum and the dome, chhatris at its corners. The porte-cochère on four pairs of columns shelters the
    officials' cars at the door. Behind, round a courtyard, the two wings and the new annexe in cream concrete and
    glass (the offices the district grew into). In front the forecourt: the drive, the lawns with the flag on its
    pedestal, the visitors' two-wheelers, and the compound wall along the road with its gate."""
    red = R.mat("coll_red", (0.6, 0.17, 0.1), 0.85, tex=_plaster_tex("coll_red_plaster", (0.6, 0.17, 0.1), 21), scale=2.5)
    cream = R.mat("coll_cream", (0.9, 0.83, 0.66), 0.7, tex=_plaster_tex("coll_cream_plaster", (0.9, 0.83, 0.66), 22), scale=2.0)
    annexe = R.mat("coll_annexe", (0.86, 0.84, 0.78), 0.75, tex=_plaster_tex("coll_annexe_plaster", (0.86, 0.84, 0.78), 23), scale=2.5)
    stone = R.mat("coll_plinth", (0.45, 0.43, 0.4), 0.85)
    roof = R.mat("coll_roof", (0.5, 0.46, 0.42), 0.9)
    glass = R.mat("coll_glass", (0.07, 0.09, 0.1), 0.15, 0.3)
    inside = R.mat("coll_inside", (0.18, 0.14, 0.1), 0.9, emit=(0.5, 0.42, 0.3), strength=0.25)
    shutter = R.mat("coll_shutter_green", (0.08, 0.26, 0.15), 0.6)
    teak = R.mat("coll_teak", (0.3, 0.16, 0.07), 0.55)
    brass = R.mat("brass", (0.8, 0.6, 0.25), 0.3, 1.0)
    face = R.mat("coll_clock_face", (0.95, 0.94, 0.88), 0.5, emit=(1.0, 0.97, 0.88), strength=0.25)
    black = R.mat("coll_clock_black", (0.03, 0.03, 0.03), 0.5)
    paving = R.mat("coll_paving", (0.52, 0.5, 0.47), 0.85)
    drive = R.mat("coll_drive", (0.28, 0.28, 0.29), 0.85)
    grass = R.mat("coll_lawn", (0.2, 0.37, 0.11), 0.95)
    leaf = R.mat("coll_hedge", (0.13, 0.32, 0.09), 0.85)
    board = R.mat("coll_board", (0.95, 0.93, 0.86), 0.5, emit=(1.0, 0.97, 0.9), strength=0.15)
    maroon = R.mat("letters_maroon", (0.4, 0.05, 0.05), 0.5)
    rail = R.mat("coll_railing", (0.1, 0.1, 0.1), 0.5, 0.4)
    tin = R.mat("coll_shed_roof", (0.5, 0.53, 0.55), 0.45, 0.6)
    lamp = R.mat("coll_lamp", (1.0, 0.97, 0.88), 0.3, emit=(1.0, 0.93, 0.78), strength=4.0)

    PL, G, F1 = 0.9, 5.0, 4.6
    Z1 = PL + G                      # the first floor
    TOP = Z1 + F1                    # the roof
    X0, X1 = -43.0, 43.0
    YW, YB = -16.0, -4.0             # the front range's wall and back
    YV = -19.0                       # the verandah's arcade
    PX = 10.0                        # the entrance pavilion's half width
    PY = -23.0                       # its front (the door)

    # ---- the front range
    R.box((0, (YW + YB) / 2, TOP / 2), (X1 - X0, YB - YW, TOP), red)
    R.box((0, (YV + YB) / 2, PL / 2), (X1 - X0 + 0.4, YB - YV + 0.4, PL), stone)
    R.box((0, (YV + YW) / 2, PL + 0.01), (X1 - X0, YW - YV, 0.02), R.mat("coll_verandah_floor", (0.62, 0.55, 0.45), 0.5))
    R.box((0, (YV + YW) / 2, Z1), (X1 - X0, YW - YV, 0.35), cream)            # the upper verandah's floor
    R.box((0, (YV + YB) / 2, TOP + 0.1), (X1 - X0 + 0.3, YB - YV + 0.3, 0.2), roof)
    for side in (-1, 1):                                          # the two arcades, pavilion to end pavilion
        a, b = (X0 + 8.0, -PX) if side < 0 else (PX, X1 - 8.0)
        n = int(round((b - a) / 3.6))
        _arch_row(a, b, YV, PL, PL + 3.1, n, 0.75, 0.75, red, cream, top=Z1 - 0.15)
        _arch_row(a, b, YV, Z1 + 0.15, Z1 + 2.6, n, 0.6, 0.6, red, cream, top=TOP - 0.15)
        _balustrade(a, b, YV - 0.05, Z1 + 0.15, cream)
        _balustrade(a, b, YV - 0.05, TOP + 0.2, cream)
        step = (b - a) / n
        for k in range(n):                                        # the offices' doors behind the arches
            cx = a + (k + 0.5) * step
            for z, h in ((PL, 3.0), (Z1 + 0.2, 2.6)):
                R.box((cx, YW - 0.04, z + h / 2), (1.5, 0.06, h), inside)
                R.box((cx, YW - 0.08, z + h + 0.12), (1.8, 0.1, 0.24), cream)
                for s in (-1, 1):                                 # the green shutters, folded back to the wall
                    R.box((cx + s * 1.05, YW - 0.1, z + h / 2), (0.6, 0.05, h - 0.1), shutter)
                    for j in range(6):
                        R.box((cx + s * 1.05, YW - 0.13, z + 0.3 + j * (h - 0.6) / 5), (0.56, 0.02, 0.05), teak)
    R.box((0, YW - 0.1, Z1 - 0.6), (X1 - X0, 0.2, 0.25), cream)    # the cornice under the upper floor, inside
    for side in (-1, 1):                                          # the end pavilions: forward, taller, a chhatri
        ex = side * (X1 - 4.0)
        R.box((ex, (YV - 1.5 + YB) / 2, (TOP + 2.0) / 2), (8.0, YB - YV + 1.5, TOP + 2.0), red)
        R.box((ex, YV - 1.5 - 0.02, PL / 2), (8.4, 0.5, PL), stone)
        for z, h in ((PL + 0.6, 3.4), (Z1 + 0.5, 3.0)):           # a tall arched window on each floor, shuttered
            R.box((ex, YV - 1.55, z + h / 2), (1.8, 0.06, h), glass)
            R.cyl((ex, YV - 1.55, z + h), 0.9, 0.06, glass, 16, rot=(math.pi / 2, 0, 0))
            R.cyl((ex, YV - 1.58, z + h), 1.08, 0.04, cream, 16, rot=(math.pi / 2, 0, 0))
            R.box((ex, YV - 1.6, z + h / 2), (2.16, 0.04, h), cream)
            R.box((ex, YV - 1.62, z + h / 2), (1.7, 0.04, h - 0.1), shutter)
            R.box((ex, YV - 1.8, z - 0.1), (2.6, 0.6, 0.16), cream)
        for z in (Z1, TOP + 1.0):
            R.box((ex, (YV - 1.5 + YB) / 2, z), (8.3, YB - YV + 1.8, 0.35), cream)
        for dx in (-3.8, 3.8):                                    # its corner pilasters
            R.box((ex + dx, YV - 1.6, (TOP + 2.0) / 2), (0.6, 0.2, TOP + 2.0), cream)
        _balustrade(ex - 3.9, ex + 3.9, YV - 1.5, TOP + 2.0, cream, 0.8)
        _chhatri(ex, YV + 2.5, TOP + 2.0, 1.4, cream, red, brass)
    # the range's back (to the courtyard) and the wings and their windows
    for side in (-1, 1):
        wx = side * 38.0
        R.box((wx, 7.0, TOP / 2), (10.0, 22.0, TOP), red)
        R.box((wx, 7.0, PL / 2), (10.4, 22.4, PL), stone)
        R.box((wx, 7.0, TOP + 0.5), (10.3, 22.3, 1.0), cream)
        R.box((wx, 7.0, Z1), (10.3, 22.3, 0.3), cream)
        fx = wx + side * 5.0
        for y in [-1.0 + k * 3.6 for k in range(6)]:
            for z in (PL + 1.0, Z1 + 0.8):
                _win(fx, y, z + 1.1, 1.2, 2.0, "+x" if side > 0 else "-x", glass, cream, shutter, chajja=cream)
    # ---- the annexe: the new block behind, cream concrete and glass, four floors
    R.box((0, 14.0, 8.0), (52.0, 10.0, 16.0), annexe)
    for f in range(4):
        z = 1.0 + f * 3.75
        R.box((0, 8.95, z + 1.5), (50.0, 0.1, 1.6), glass)
        R.box((0, 8.6, z + 2.6), (52.4, 0.8, 0.14), annexe)          # its sunshades
    for k in range(14):
        R.box((-25 + k * 50 / 13, 8.7, 8.0), (0.3, 0.6, 16.0), annexe)   # the fins
    R.box((0, 14.0, 16.2), (52.3, 10.3, 0.4), roof)
    R.box((18.0, 14.0, 17.6), (4.0, 4.0, 2.8), annexe)                    # the lift machine room
    R.box((0, 14.0, 0.45), (52.4, 10.4, 0.9), stone)
    # ---- the entrance pavilion and its tower
    PH = TOP + 3.5
    R.box((0, (PY + YB) / 2, PH / 2), (2 * PX, YB - PY, PH), red)
    R.box((0, PY - 0.2, PL / 2), (2 * PX + 0.6, 0.8, PL), stone)
    for dx in (-PX + 0.35, -3.6, 3.6, PX - 0.35):                 # pilasters on its face
        R.box((dx, PY - 0.12, PH / 2), (0.7, 0.24, PH), cream)
    for z in (Z1, TOP + 0.2):
        R.box((0, PY - 0.15, z), (2 * PX + 0.4, 0.5, 0.35), cream)
    R.box((0, (PY + YB) / 2, PH + 0.2), (2 * PX + 0.4, YB - PY + 0.4, 0.4), cream)
    _balustrade(-PX, PX, PY - 0.1, PH + 0.4, cream, 0.8)
    for dx in (-PX + 0.4, PX - 0.4):                              # small domes on its front corners
        R.cyl((dx, PY + 0.2, PH + 1.5), 0.45, 1.4, cream, 8)
        R.dome((dx, PY + 0.2, PH + 2.2), 0.5, 0.7, cream, segs=12)
        R.cyl((dx, PY + 0.2, PH + 3.1), 0.04, 0.4, brass, 6)
    # the great doorway: a deep arch, the teak doors folded back, the hall's light inside
    R.box((0, PY - 0.03, PL + 2.0), (3.2, 0.06, 4.0), inside)
    R.cyl((0, PY - 0.03, PL + 4.0), 1.6, 0.06, inside, 20, rot=(math.pi / 2, 0, 0))
    R.cyl((0, PY - 0.08, PL + 4.0), 2.0, 0.06, cream, 20, rot=(math.pi / 2, 0, 0))
    R.box((0, PY - 0.06, PL + 2.0), (4.0, 0.05, 4.0), cream)
    R.box((0, PY - 0.1, PL + 2.0), (3.2, 0.05, 4.0), inside)
    R.cyl((0, PY - 0.1, PL + 4.0), 1.6, 0.05, inside, 20, rot=(math.pi / 2, 0, 0))
    for s in (-1, 1):
        R.box((s * 1.9, PY - 0.45, PL + 1.9), (0.08, 0.8, 3.8), teak)
    for dx in (-6.8, 6.8):                                        # a window either side of it
        R.box((dx, PY - 0.05, PL + 2.0), (1.6, 0.06, 2.8), glass)
        R.cyl((dx, PY - 0.05, PL + 3.4), 0.8, 0.06, glass, 14, rot=(math.pi / 2, 0, 0))
        R.cyl((dx, PY - 0.08, PL + 3.4), 0.98, 0.04, cream, 14, rot=(math.pi / 2, 0, 0))
        R.box((dx, PY - 0.1, PL + 2.0), (1.5, 0.04, 2.7), shutter)
    # over the porch: three arched windows on their balcony
    for dx in (-2.4, 0.0, 2.4):
        R.box((dx, PY - 0.05, Z1 + 1.9), (1.5, 0.06, 2.6), glass)
        R.cyl((dx, PY - 0.05, Z1 + 3.2), 0.75, 0.06, glass, 14, rot=(math.pi / 2, 0, 0))
        R.cyl((dx, PY - 0.08, Z1 + 3.2), 0.93, 0.04, cream, 14, rot=(math.pi / 2, 0, 0))
        R.box((dx, PY - 0.1, Z1 + 1.9), (1.4, 0.04, 2.5), shutter)
    for dx in (-6.8, 6.8):
        R.box((dx, PY - 0.05, Z1 + 1.9), (1.5, 0.06, 2.4), glass)
        R.box((dx, PY - 0.1, Z1 + 1.9), (1.4, 0.04, 2.3), shutter)
        R.box((dx, PY - 0.3, Z1 + 3.3), (2.0, 0.6, 0.1), cream)
    # the name board over them (the Tamil line above it: landmarks.json)
    R.box((0, PY - 0.2, TOP + 1.45), (12.0, 0.12, 1.5), board)
    R.box((0, PY - 0.16, TOP + 1.45), (12.3, 0.08, 1.8), maroon)
    R.text("DISTRICT COLLECTORATE", (0, PY - 0.27, TOP + 0.95), 0.56, maroon, "-y")
    # the tower: the clock on three faces, the drum, the dome, chhatris at its corners
    ty, tw = -14.0, 7.0
    T0, T1 = PH + 0.4, PH + 8.5
    R.box((0, ty, (T0 + T1) / 2), (tw, tw, T1 - T0), red)
    for dx in (-tw / 2 + 0.3, tw / 2 - 0.3):
        for dy in (-tw / 2 + 0.3, tw / 2 - 0.3):
            R.box((dx, ty + dy, (T0 + T1) / 2), (0.7, 0.7, T1 - T0), cream)
    R.box((0, ty, T0 + 2.4), (tw + 0.3, tw + 0.3, 0.3), cream)
    R.box((0, ty, T1), (tw + 0.5, tw + 0.5, 0.45), cream)
    cz = T0 + 5.2
    for fc, rot, off in (("-y", (math.pi / 2, 0, 0), (0, -tw / 2 - 0.04)), ("+x", (0, math.pi / 2, 0), (tw / 2 + 0.04, 0)),
                         ("-x", (0, math.pi / 2, 0), (-tw / 2 - 0.04, 0))):
        px, py = off[0], ty + off[1]
        R.cyl((px, py, cz), 1.75, 0.06, cream, 28, rot=rot)
        s = 1.0 if fc != "-x" else -1.0
        ox, oy = (0, -0.03) if fc == "-y" else (0.03 * s, 0)
        R.cyl((px + ox, py + oy, cz), 1.5, 0.06, face, 28, rot=rot)
        ox2, oy2 = (0, -0.07) if fc == "-y" else (0.07 * s, 0)
        for k in range(12):                                       # the hour marks
            a = k * math.pi / 6
            u, v = math.cos(a) * 1.3, math.sin(a) * 1.3
            p = (px + (u if fc == "-y" else 0) + ox2, py + (0 if fc == "-y" else u) + oy2, cz + v)
            R.box(p, (0.08, 0.08, 0.2) if fc == "-y" else (0.08, 0.08, 0.2), black, rot=(0, -a + math.pi / 2, 0) if fc == "-y" else (a - math.pi / 2, 0, 0))
        hand = (0.09, 0.06, 0.95) if fc == "-y" else (0.06, 0.09, 0.95)
        R.box((px + ox2 + (0.0 if fc != "-y" else 0.0), py + oy2, cz + 0.45), hand, black)            # ten to two
        R.box((px + ox2, py + oy2, cz), hand, black, rot=(0, math.radians(-60), 0) if fc == "-y" else (math.radians(60), 0, 0))
    R.cyl((0, ty, T1 + 1.3), 2.9, 2.2, cream, 8)                  # the eight-sided drum
    for k in range(8):
        a = (k + 0.5) * math.pi / 4
        R.box((math.cos(a) * 2.72, ty + math.sin(a) * 2.72, T1 + 1.3), (0.5, 0.5, 1.4), inside, rot=(0, 0, a))
    R.cyl((0, ty, T1 + 2.5), 3.1, 0.25, red, 8)
    R.dome((0, ty, T1 + 2.6), 2.8, 3.4, cream, segs=24)
    R.cyl((0, ty, T1 + 6.0), 0.35, 0.3, cream, 12)
    R.cyl((0, ty, T1 + 6.8), 0.06, 1.4, brass, 8)
    R.dome((0, ty, T1 + 6.15), 0.3, 0.5, brass, segs=10)
    for dx in (-tw / 2 + 0.6, tw / 2 - 0.6):
        for dy in (-tw / 2 + 0.6, tw / 2 - 0.6):
            _chhatri(dx, ty + dy, T1 + 0.22, 0.7, cream, red, brass)
    # ---- the porte-cochère: four pairs of round columns, its flat roof with the balustrade
    QY0, QY1 = -30.0, PY
    for x in (-4.6, 4.6):
        for y in (QY0 + 0.5, QY1 - 0.5):
            for dx in (-0.35, 0.35):
                R.cyl((x + dx, y, PL / 2 + 0.1), 0.34, 0.2, cream, 14)
                R.cyl((x + dx, y, (0.2 + Z1) / 2), 0.24, Z1 - 0.2, cream, 14)
                R.box((x + dx, y, Z1 - 0.1), (0.6, 0.6, 0.2), cream)
    R.box((0, (QY0 + QY1) / 2, Z1 + 0.3), (10.4, QY1 - QY0 + 0.4, 0.6), red)
    R.box((0, (QY0 + QY1) / 2, Z1 + 0.65), (10.6, QY1 - QY0 + 0.6, 0.15), cream)
    _balustrade(-5.2, 5.2, QY0 - 0.1, Z1 + 0.72, cream, 0.8)
    for x in (-5.2, 5.2):
        _balustrade(QY0 - 0.1, QY1, x, Z1 + 0.72, cream, 0.8, along_x=False)
    R.box((0, QY0 - 0.15, Z1 + 0.3), (10.0, 0.06, 0.4), maroon)
    R.box((0, (QY0 + QY1) / 2, Z1 - 0.02), (9.6, QY1 - QY0 - 0.4, 0.04), R.mat("coll_soffit", (0.88, 0.84, 0.74), 0.8))
    for x in (-2.5, 2.5):
        R.box((x, (QY0 + QY1) / 2, Z1 - 0.08), (1.2, 0.12, 0.06), lamp)
    for k in range(3):                                            # the steps up to the doorway
        y0, top = PY - 1.05 + 0.35 * k, 0.3 * (k + 1)
        R.box((0, (y0 + PY) / 2, top / 2), (7.0 - k * 0.3, PY - y0, top), stone)
    # ---- the forecourt: the drive, the lawns, the flag, hedges, the wall along the road and its gate
    R.box((0, -25.5, 0.03), (94.0, 11.0, 0.06), paving)
    R.box((0, -26.5, 0.05), (12.0, 9.0, 0.04), drive)
    for s in (-1, 1):
        lx = s * 25.0
        R.box((lx, -25.0, 0.08), (28.0, 8.0, 0.06), grass)
        R.box((lx, -29.05, 0.1), (28.0, 0.12, 0.16), cream)
        R.box((lx, -20.95, 0.1), (28.0, 0.12, 0.16), cream)
        for k in range(9):
            R.dome((lx - 12.5 + k * 3.1, -28.5, 0.1), 0.6, 0.8, leaf, segs=10)
    fx, fy = -17.0, -25.0
    for k, (r, h) in enumerate(((1.5, 0.25), (1.15, 0.25), (0.8, 0.25))):
        R.cyl((fx, fy, 0.12 + 0.25 * k + h / 2), r, h, cream if k % 2 == 0 else red, 24)
    india_flag(fx, fy, 12.0)
    for x in (-34.0, 34.0):
        palm(x, -24.0, 8.0)
    # the visitors' two-wheelers under their shed, the officials' cars under the porch
    R.box((30.0, -22.0, 2.6), (14.0, 3.6, 0.08), tin)
    for x in (23.5, 36.5):
        for y in (-23.6, -20.4):
            R.cyl((x, y, 1.3), 0.05, 2.6, rail, 8)
    bikes = ["bike_scooter_0.glb", "bike_motorcycle_1.glb", "bike_scooter_2.glb", "bike_motorcycle_3.glb",
             "bike_scooter_1.glb", "bike_motorcycle_0.glb"]
    for k, fn in enumerate(bikes):
        _import_vehicle(fn, (24.5 + k * 2.2, -22.0, 0.06), math.pi / 2, thin=0.2)
    _import_vehicle("car_kovira_sereno.glb", (0.0, -26.2, 0.06), 0.0, thin=0.15)
    # the compound wall: cream piers, red panels, a black railing; the gate open in the middle
    YR = -30.8
    for a, b in ((-47.0, -7.5), (7.5, 47.0)):
        mid, ln = (a + b) / 2, b - a
        R.box((mid, YR, 0.45), (ln, 0.3, 0.9), red)
        R.box((mid, YR, 0.95), (ln + 0.05, 0.38, 0.1), cream)
        R.box((mid, YR, 1.95), (ln, 0.05, 0.05), rail)
        k = 0
        while a + 0.2 * k < b:
            R.box((a + 0.2 * k, YR, 1.45), (0.025, 0.025, 1.0), rail)
            k += 1
        n = int(round(ln / 3.0))
        for j in range(n + 1):
            R.box((a + j * ln / n, YR, 1.1), (0.45, 0.45, 2.2), cream)
    for x in (-7.9, 7.9):
        R.box((x, YR, 1.6), (0.9, 0.9, 3.2), cream, 0.02)
        R.box((x, YR, 3.3), (1.05, 1.05, 0.2), red)
        R.dome((x, YR, 3.4), 0.3, 0.5, lamp, segs=12)


def clock_tower():
    """The Town Hall clock tower: a stepped base, a cream shaft banded in maroon, the clock stage with a face on
    each side, a cornice, an open cupola and its finial (about 20 m)."""
    cream = R.mat("tower_cream", (0.9, 0.84, 0.68), 0.7)
    maroon = R.mat("tower_maroon", (0.45, 0.1, 0.08), 0.6)
    face = R.mat("clock_face", (0.97, 0.96, 0.9), 0.4)
    hand = R.mat("clock_hand", (0.05, 0.05, 0.05), 0.4)
    R.box((0, 0, 0.5), (6.5, 6.5, 1.0), maroon, 0.02)
    R.box((0, 0, 1.4), (5.5, 5.5, 0.8), cream, 0.02)
    R.box((0, 0, 7.15), (4.2, 4.2, 10.8), cream, 0.03)
    for z in (4.0, 8.0, 12.0):
        R.box((0, 0, z), (4.5, 4.5, 0.35), maroon)
    R.box((0, 0, 14.3), (4.8, 4.8, 3.6), cream, 0.03)
    for a in range(4):
        ang = a * math.pi / 2
        dx, dy = -math.sin(ang), -math.cos(ang)
        fx, fy = dx * 2.42, dy * 2.42
        R.cyl((fx, fy, 14.3), 1.35, 0.1, face, 32, rot=(math.pi / 2, 0, ang))
        R.cyl((fx, fy, 14.3), 1.5, 0.06, maroon, 32, rot=(math.pi / 2, 0, ang))
        for h_ang, ln in ((math.radians(-60), 0.8), (math.radians(60), 1.1)):
            R.box((fx + dx * 0.08 + math.cos(ang) * math.sin(h_ang) * ln / 2, fy + dy * 0.08 - math.sin(ang) * math.sin(h_ang) * ln / 2,
                   14.3 + math.cos(h_ang) * ln / 2), (0.08, 0.08, ln), hand, rot=(0, h_ang, -ang))
    R.box((0, 0, 16.3), (5.4, 5.4, 0.5), maroon, 0.02)
    for sx in (-1, 1):
        for sy in (-1, 1):
            R.cyl((sx * 1.7, sy * 1.7, 17.6), 0.22, 2.2, cream, 12)
    R.box((0, 0, 18.8), (4.4, 4.4, 0.35), maroon)
    R.dome((0, 0, 18.95), 2.0, 2.2, cream, segs=24)
    R.cyl((0, 0, 21.6), 0.1, 1.4, R.mat("brass", (0.8, 0.6, 0.25), 0.3, 1.0), 8)


def church():
    """Christ the King church: a white nave under a pitched roof with pointed windows, side aisles, a tall bell
    tower over the entrance with a spire and cross, a rose window, steps up to the doors, a cross on the gable."""
    white = R.mat("church_white", (0.94, 0.93, 0.9), 0.6)
    blue = R.mat("church_blue", (0.35, 0.55, 0.75), 0.5)
    roof = R.mat("church_roof", (0.55, 0.22, 0.15), 0.7)
    glass = R.mat("church_glass", (0.25, 0.35, 0.55), 0.1, 0.3)
    L, W, H = 52.0, 18.0, 13.0
    R.box((0, 6, H / 2), (W, L, H), white, 0.03)
    gable(0, 6, W, L, H, 6.5, roof)
    for s in (-1, 1):                                                     # side aisles
        R.box((s * (W / 2 + 3), 8, 3.5), (6.0, L - 6, 7.0), white, 0.02)
        gable(s * (W / 2 + 3), 8, 6.0, L - 6, 7.0, 1.5, roof)
        for k in range(8):
            pointed_window(s * (W / 2 + 0.05), -12 + k * 6.0, 10.0, 1.6, 3.6, glass, blue, facing_y=False)
            pointed_window(s * (W / 2 + 6.05), -10 + k * 6.0, 3.4, 1.2, 3.0, glass, blue, facing_y=False)
    y0 = 6 - L / 2                                                        # the front and the bell tower
    R.box((0, y0 - 1.0, 11.0), (W + 1.0, 2.0, 22.0), white, 0.03)
    ty = y0 + 2.5                                                         # the tower stands on the front wall
    R.box((0, ty, 23.0), (7.0, 7.0, 10.0), white, 0.03)
    R.box((0, ty, 28.2), (7.6, 7.6, 0.5), blue)
    R.cyl((0, ty, 33.5), 3.8, 10.0, white, 4, rot=(0, 0, math.pi / 4), r2=0.2)
    gold = R.mat("cross_gold", (0.85, 0.65, 0.2), 0.3, 1.0)
    R.box((0, ty, 40.0), (0.25, 0.25, 3.2), gold)
    R.box((0, ty, 40.7), (1.6, 0.25, 0.25), gold)
    for a in range(4):                                                    # its belfry openings
        ang = a * math.pi / 2
        R.box((-math.sin(ang) * 3.52, ty - math.cos(ang) * 3.52, 24.5), (2.0 if a % 2 == 0 else 0.06, 0.06 if a % 2 == 0 else 2.0, 3.6),
              R.mat("passage_dark", (0.1, 0.1, 0.1), 0.9))
    R.cyl((0, y0 - 2.05, 15.0), 2.4, 0.1, glass, 32, rot=(math.pi / 2, 0, 0))             # the rose window
    R.cyl((0, y0 - 2.0, 15.0), 2.7, 0.12, blue, 32, rot=(math.pi / 2, 0, 0))
    pointed_window(0, y0 - 2.06, 3.2, 3.2, 5.0, R.mat("church_door", (0.35, 0.2, 0.1), 0.6), blue)
    for s in (-1, 1):
        pointed_window(s * 5.5, y0 - 2.06, 9.0, 1.6, 4.0, glass, blue)
        R.box((s * (W / 2 + 0.3), y0 - 1.0, 11.0), (1.2, 2.4, 22.0), blue, 0.02)
    for k in range(4):
        R.box((0, y0 - 3.0 - k * 0.5, 0.15 + k * 0.15), (10.0 - k * 0.6, 0.6, 0.3), white)
    R.box((0, y0 - 14.0, 0.06), (40.0, 22.0, 0.12), R.mat("forecourt", (0.5, 0.49, 0.47), 0.8))


def hospital():
    """Coimbatore Medical College Hospital (the Government Hospital): the long three-floor main block with a corridor
    verandah on every floor behind its parapets, cream with red-oxide bands, the entrance porch for ambulances, the
    name over it in English (and Tamil, by the game), the wings behind."""
    W, D, H = 62.0, 15.0, 12.0
    cream = R.mat("gh_cream", (0.9, 0.86, 0.74), 0.8)
    oxide = R.mat("gh_oxide", (0.55, 0.22, 0.14), 0.7)
    shade = R.mat("verandah_shade", (0.3, 0.28, 0.26), 0.9)
    R.box((0, 0, H / 2), (W, D, H), cream, 0.03)
    for f in range(3):                                                    # corridor verandahs: shade, parapet, piers
        z0 = f * 4.0
        R.box((0, -D / 2 - 0.02, z0 + 2.4), (W - 1, 0.05, 2.4), shade)
        R.box((0, -D / 2 - 0.15, z0 + 0.6), (W, 0.3, 1.0), cream if f else oxide)
        R.box((0, -D / 2 - 0.15, z0 + 3.85), (W, 0.3, 0.3), oxide)
        for k in range(21):
            R.box((-W / 2 + 0.5 + k * (W - 1) / 20, -D / 2 - 0.15, z0 + 2.4), (0.4, 0.3, 2.4), cream)
    for s in (-1, 1):                                                     # the wings behind (12 m: the block's street
        R.box((s * (W / 2 - 15), D / 2 + 6, H / 2), (12.0, 12.0, H), cream, 0.03)   # behind, 24 m ran over it)
    R.box((0, -D / 2 - 5.0, 4.2), (16.0, 10.0, 0.4), cream, 0.02)        # the porch
    R.box((0, -D / 2 - 6.0, 0.04), (17.0, 12.0, 0.08), R.mat("gh_drive", (0.52, 0.51, 0.49), 0.9))   # its paved drive,
    #  the door to the road's kerb (a lawn under it had him step out of the door onto grass)
    for sx in (-1, 1):
        for yy in (-D / 2 - 9.4, -D / 2 - 1.0):
            R.box((sx * 7.4, yy, 2.0), (0.5, 0.5, 4.0), oxide)
    R.box((0, -D / 2 - 10.05, 4.5), (15.0, 0.1, 1.2), R.mat("gh_board_blue", (0.08, 0.2, 0.5), 0.5))
    R.text("COIMBATORE MEDICAL COLLEGE HOSPITAL", (0, -D / 2 - 10.12, 4.3), 0.42, R.mat("letters_white", (0.97, 0.97, 0.97), 0.4), "-y")
    R.box((0, 0, H + 0.4), (W + 0.4, D + 0.4, 0.8), oxide)


def stadium():
    """Jawaharlal Nehru Stadium: the football ground inside the red running track, concrete stands down both long
    sides (the west one under a canopy), floodlight masts at the corners, a perimeter wall round the oval and
    the gate at the north end with its name."""
    Wd, Ld = 150.0, 228.0
    grass = R.mat("stadium_grass", (0.18, 0.45, 0.15), 0.9)
    track = R.mat("stadium_track", (0.6, 0.22, 0.15), 0.85)
    concrete = R.mat("stadium_concrete", (0.72, 0.7, 0.66), 0.85)
    steel = R.mat("rail_steel", (0.3, 0.32, 0.35), 0.4, 0.8)
    for rx, ry, z, m in ((Wd * 0.36, Ld * 0.42, 0.05, track), (Wd * 0.28, Ld * 0.36, 0.08, grass)):   # track, ground
        R.cyl((0, 0, z), 1.0, 0.06, m, 64).scale = (rx, ry, 1.0)
    for k in range(4):                                                    # the pitch's lines
        R.box((0, (k - 1.5) * Ld * 0.24, 0.12), (Wd * 0.5, 0.15, 0.02), R.mat("line_white", (0.95, 0.95, 0.95), 0.5))
    for s in (-1, 1):                                                     # the stands: twelve tiers
        for t in range(12):
            R.box((s * (Wd * 0.38 + t * 0.9), 0, (t + 1) * 0.55 / 2), (0.9, Ld * 0.62, (t + 1) * 0.55), concrete)
        R.box((s * (Wd * 0.38 + 11.5), 0, 4.0), (1.0, Ld * 0.62, 8.0), concrete)
    R.box((-(Wd * 0.38 + 6.0), 0, 10.5), (13.0, Ld * 0.5, 0.3), R.mat("stand_roof", (0.85, 0.85, 0.87), 0.4, 0.5),
          rot=(0, math.radians(-8), 0))
    for k in range(9):
        R.cyl((-(Wd * 0.38 + 11.8), -Ld * 0.25 + k * Ld * 0.5 / 8, 6.0), 0.2, 12.0, steel, 10)
    for sx in (-1, 1):                                                    # floodlights
        for sy in (-1, 1):
            x, y = sx * Wd * 0.42, sy * Ld * 0.4
            R.cyl((x, y, 17.5), 0.45, 35.0, steel, 12, r2=0.25)
            R.box((x, y, 35.5), (4.0, 0.6, 3.0), R.mat("floodlight", (0.95, 0.95, 0.9), 0.3, emit=(1, 1, 0.95), strength=1.5),
                  rot=(math.radians(-30) * sy, 0, math.atan2(-y, -x) + math.pi / 2))
    for k in range(48):                                                   # the perimeter wall
        a, b = k * math.tau / 48, (k + 1) * math.tau / 48
        p = Vector((math.cos(a) * Wd / 2, math.sin(a) * Ld / 2, 0))
        q = Vector((math.cos(b) * Wd / 2, math.sin(b) * Ld / 2, 0))
        m = (p + q) / 2
        R.box((m.x, m.y, 1.5), ((q - p).length + 0.3, 0.4, 3.0), concrete, rot=(0, 0, math.atan2(q.y - p.y, q.x - p.x)))
    R.box((0, -Ld / 2, 4.5), (18.0, 2.0, 9.0), concrete, 0.02)            # the gate
    R.box((0, -Ld / 2 - 1.05, 2.5), (8.0, 0.1, 5.0), R.mat("passage_dark", (0.1, 0.1, 0.1), 0.9))
    R.text("JAWAHARLAL NEHRU STADIUM", (0, -Ld / 2 - 1.1, 7.2), 0.9, R.mat("letters_maroon", (0.4, 0.05, 0.05), 0.5), "-y")


LANDMARKS.update({"collectorate": collectorate, "clock_tower": clock_tower, "church": church, "hospital": hospital,
                  "stadium": stadium})


# ---- temple, campus, airport -------------------------------------------------------------------------------------
def gopuram(cx, cy, w, d, tiers, base_h, tier_h, colours, kalasam_m, stone):
    """A Dravidian gateway tower: a granite base with the gateway through it, then tapering stucco tiers (each
    with a cornice and a row of niches), the barrel-vaulted (shala) crown and its row of gilded kalasams."""
    R.box((cx, cy, base_h / 2), (w, d, base_h), stone, 0.02)
    R.box((cx, cy - d / 2 - 0.02, base_h * 0.4), (w * 0.22, 0.06, base_h * 0.8), R.mat("passage_dark", (0.1, 0.1, 0.1), 0.9))
    z = base_h
    for t in range(tiers):
        k = 1.0 - (t + 1) / (tiers + 2.2)
        tw, td = w * k, d * (0.55 + 0.45 * k)
        col = colours[t % len(colours)]
        R.box((cx, cy, z + tier_h / 2), (tw, td, tier_h), col, 0.02)
        R.box((cx, cy, z + tier_h - 0.15), (tw + 0.5, td + 0.5, 0.3), colours[(t + 1) % len(colours)])     # cornice
        for j in range(max(3, int(tw / 2.2))):                            # niches with their small shrines
            nx = cx - tw / 2 + 1.1 + j * (tw - 2.2) / max(1, max(3, int(tw / 2.2)) - 1)
            R.box((nx, cy - td / 2 - 0.12, z + tier_h * 0.45), (0.7, 0.25, tier_h * 0.55), colours[(t + 2) % len(colours)])
            R.dome((nx, cy - td / 2 - 0.12, z + tier_h * 0.73), 0.38, 0.4, colours[(t + 2) % len(colours)], segs=10)
        z += tier_h
    cw = w * (1.0 - (tiers + 1) / (tiers + 2.2)) + 1.0                    # the shala crown
    R.cyl((cx, cy, z + 1.2), 1.4, cw, colours[0], 20, rot=(0, math.pi / 2, 0))
    R.box((cx, cy, z + 0.5), (cw, 2.6, 1.2), colours[0])
    for j in range(7):
        kx = cx - cw / 2 + 0.6 + j * (cw - 1.2) / 6
        R.dome((kx, cy, z + 2.5), 0.32, 0.6, kalasam_m, segs=12)
        R.cyl((kx, cy, z + 3.25), 0.06, 0.5, kalasam_m, 8)
    return z + 3.5


def temple():
    """Perur Pateeswarar temple: the compound wall (madil) in the temple's red-and-white stripes, the five-tier
    rajagopuram over the gateway facing the road, the pillared mandapam inside, the vimana over the sanctum
    behind it and the gilded flagstaff (dhvajastambham) on its pedestal before the mandapam."""
    W, D = 33.8, 51.6
    stone = R.mat("temple_granite", (0.55, 0.52, 0.48), 0.8)
    red = R.mat("temple_kaavi", (0.62, 0.18, 0.1), 0.8)
    white = R.mat("temple_lime", (0.94, 0.92, 0.86), 0.8)
    gold = R.mat("kalasam_gold", (0.85, 0.62, 0.18), 0.3, 1.0)
    pastels = [R.mat("stucco_%d" % k, c, 0.75) for k, c in enumerate(((0.95, 0.88, 0.62), (0.55, 0.75, 0.82), (0.9, 0.62, 0.55),
                                                                        (0.7, 0.85, 0.6), (0.92, 0.92, 0.85)))]
    for (x0, y0, x1, y1) in ((-W / 2, -D / 2, W / 2, -D / 2), (W / 2, -D / 2, W / 2, D / 2), (W / 2, D / 2, -W / 2, D / 2),
                             (-W / 2, D / 2, -W / 2, -D / 2)):     # the madil, striped
        L = math.hypot(x1 - x0, y1 - y0)
        n = int(L / 0.9)
        for k in range(n):
            t = (k + 0.5) / n
            R.box((x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, 2.0), ((x1 - x0) / n + 0.02 if x1 != x0 else 0.6,
                  (y1 - y0) / n + 0.02 if y1 != y0 else 0.6, 4.0), red if k % 2 else white)
    gopuram(0, -D / 2, 13.0, 9.0, 5, 7.0, 3.6, pastels, gold, stone)
    R.box((0, 2, 2.8), (12.0, 16.0, 0.5), stone, 0.02)                    # the mandapam: a flat roof on pillars
    for sx in range(-2, 3):
        for sy in range(-3, 4):
            R.box((sx * 2.8, 2 + sy * 2.4, 1.3), (0.5, 0.5, 2.6), stone)
    R.box((0, 16, 3.5), (8.0, 8.0, 7.0), stone, 0.02)                     # the sanctum and its vimana
    vz = 7.0
    for t in range(3):
        sz = 7.0 - t * 1.8
        R.box((0, 16, vz + 1.2), (sz, sz, 2.4), pastels[t], 0.02)
        vz += 2.4
    R.dome((0, 16, vz), 1.8, 2.2, pastels[0], segs=16)
    R.dome((0, 16, vz + 2.1), 0.3, 0.6, gold, segs=10)
    R.box((0, -8, 0.6), (2.0, 2.0, 1.2), stone)                            # the flagstaff
    R.cyl((0, -8, 7.5), 0.18, 13.0, gold, 12)
    R.box((0, -D / 2 - 6, 0.06), (W + 6, 12.0, 0.12), stone)


def codissia():
    """Kovai Trade Fair Complex (a name of the story's own, where CODISSIA's stands): the main exhibition hall, 190 m long under a barrel-vaulted steel roof, glazed
    ends, a grand entrance on the road end with the complex's name over it, flagpoles and a paved forecourt."""
    W, D, H = 66.0, 190.0, 12.0
    clad = R.mat("hall_cladding", (0.82, 0.84, 0.86), 0.4, 0.5)
    roof = R.mat("hall_roof", (0.6, 0.64, 0.68), 0.35, 0.7)
    glass = R.mat("mall_glass", (0.2, 0.32, 0.4), 0.05, 0.8)
    blue = R.mat("codissia_blue", (0.05, 0.25, 0.55), 0.5)
    R.box((0, 0, H / 2), (W, D, H), clad, 0.04)
    rise = 9.0
    n = 16
    for k in range(n):                                                    # the barrel vault, in strips
        a0, a1 = math.pi * k / n, math.pi * (k + 1) / n
        x0, z0 = -math.cos(a0) * W / 2, H + math.sin(a0) * rise
        x1, z1 = -math.cos(a1) * W / 2, H + math.sin(a1) * rise
        R.box(((x0 + x1) / 2, 0, (z0 + z1) / 2), (math.hypot(x1 - x0, z1 - z0) + 0.2, D + 1.0, 0.3), roof,
              rot=(0, -math.atan2(z1 - z0, x1 - x0), 0))
    for k in range(n):                                                    # the glazed end walls under the vault
        a = math.pi * (k + 0.5) / n
        x, h = -math.cos(a) * W / 2, math.sin(a) * rise
        for sy in (-1, 1):
            R.box((x, sy * (D / 2 + 0.05), H + h / 2), (W / n + 0.05, 0.1, h), glass)
    R.box((0, -D / 2 - 0.1, 5.0), (30.0, 0.15, 10.0), glass)              # the entrance
    R.box((0, -D / 2 - 6.0, 10.5), (36.0, 12.0, 0.6), roof, 0.02)
    for sx in (-1, 1):
        R.cyl((sx * 16.0, -D / 2 - 11.0, 5.2), 0.5, 10.4, blue, 16)
    R.box((0, -D / 2 - 12.05, 11.6), (34.0, 0.2, 1.8), blue)
    R.text("KOVAI TRADE FAIR COMPLEX", (0, -D / 2 - 12.2, 11.35), 1.15, R.mat("letters_white", (0.97, 0.97, 0.97), 0.4), "-y")
    india_flag(-24.0, -D / 2 - 20.0, 10.0)
    R.box((0, -D / 2 - 14.0, 0.06), (W + 20, 28.0, 0.12), R.mat("mall_paving", (0.62, 0.58, 0.52), 0.7))


def psg_tech():
    """Velliangiri College of Technology (a college of the story's own, where PSG Tech stands): the main block on Avinashi Road, four floors in cream with red-brick
    piers and deep sunshades, the central entrance with its portico and the college's name, lawns and trees."""
    W, D, H = 85.0, 50.0, 16.0
    cream = R.mat("psg_cream", (0.9, 0.86, 0.76), 0.8)
    brick = R.mat("psg_brick", (0.6, 0.24, 0.15), 0.8)
    glass = R.mat("rail_glass", (0.18, 0.22, 0.24), 0.2, 0.3)
    R.box((0, 0, H / 2), (W, D, H), cream, 0.03)
    for k in range(18):
        R.box((-W / 2 + 1 + k * (W - 2) / 17, -D / 2 - 0.3, H / 2), (0.8, 0.6, H), brick)
    for f in range(4):
        R.box((0, -D / 2 - 0.5, f * 4.0 + 3.6), (W, 1.0, 0.18), cream)       # the sunshades
        R.box((0, -D / 2 - 0.05, f * 4.0 + 2.0), (W - 1, 0.06, 2.0), glass)
    R.box((0, -D / 2 - 5.0, 8.2), (20.0, 10.0, 0.5), cream, 0.02)          # the portico
    for sx in (-1, 1):
        for yy in (-D / 2 - 9.4, -D / 2 - 1.0):
            R.cyl((sx * 9.0, yy, 4.0), 0.45, 8.0, cream, 16)
    R.box((0, -D / 2 - 10.05, 9.3), (19.0, 0.12, 1.6), brick)
    R.text("VELLIANGIRI COLLEGE OF TECHNOLOGY", (0, -D / 2 - 10.15, 9.5), 0.8, R.mat("letters_white", (0.97, 0.97, 0.97), 0.4), "-y")
    R.box((0, -D / 2 - 18.0, 0.04), (W + 10, 16.0, 0.08), R.mat("lawn_grass", (0.22, 0.48, 0.18), 0.9))
    for x in (-34, -20, 20, 34):
        palm(x, -D / 2 - 14.0, 7.0)


def hospital_private():
    """Kongu Multispeciality Hospital (a hospital of the story's own, where KMCH stands): a ten-floor white tower
    with blue glazing on a two-floor podium, the emergency entrance under its canopy, the name on the crown."""
    W, D = 60.0, 26.0
    white = R.mat("kmh_white", (0.93, 0.94, 0.95), 0.5)
    glass = R.mat("kmh_glass", (0.18, 0.35, 0.55), 0.06, 0.8)
    red = R.mat("emergency_red", (0.75, 0.08, 0.08), 0.5)
    R.box((0, 0, 4.5), (W + 10, D + 10, 9.0), white, 0.03)
    R.box((0, -D / 2 - 5.05, 4.0), (W + 6, 0.1, 6.0), glass)
    tz0, th = 9.0, 34.0
    R.box((0, 0, tz0 + th / 2), (W, D, th), glass)
    for f in range(11):
        R.box((0, 0, tz0 + f * 3.4), (W + 0.3, D + 0.3, 0.5), white)
    for k in range(9):
        R.box((-W / 2 + k * W / 8, -D / 2 - 0.2, tz0 + th / 2), (0.6, 0.5, th), white)
    R.box((0, 0, tz0 + th + 1.5), (W + 0.6, D + 0.6, 3.0), white, 0.02)
    R.text("KONGU MULTISPECIALITY HOSPITAL", (0, -D / 2 - 0.35, tz0 + th + 1.2), 1.3, R.mat("kmh_blue_text", (0.06, 0.2, 0.5), 0.4), "-y")
    R.box((W / 2 - 6, -D / 2 - 12.0, 4.2), (14.0, 10.0, 0.4), white, 0.02)  # emergency
    R.box((W / 2 - 6, -D / 2 - 17.05, 4.8), (12.0, 0.12, 1.2), red)
    R.text("EMERGENCY", (W / 2 - 6, -D / 2 - 17.15, 4.6), 0.8, R.mat("letters_white", (0.97, 0.97, 0.97), 0.4), "-y")
    for sx in (-1, 1):
        R.cyl((W / 2 - 6 + sx * 6.5, -D / 2 - 16.5, 2.0), 0.25, 4.0, white, 12)


def airport():
    """Coimbatore International Airport's terminal: a 160 m glass front under a broad roof that sweeps out over the
    departures kerb on slender columns, the airport's name on the roof's edge in English (Tamil and Hindi by the
    game), the kerb with its drop-off lanes, and the control tower beside it."""
    W, D, H = 160.0, 80.0, 14.0
    glass = R.mat("terminal_glass", (0.25, 0.42, 0.5), 0.05, 0.8)
    roof = R.mat("terminal_roof", (0.88, 0.89, 0.9), 0.3, 0.6)
    steel = R.mat("mall_steel", (0.75, 0.76, 0.78), 0.3, 0.9)
    concrete = R.mat("bus_concrete", (0.78, 0.76, 0.72), 0.85)
    R.box((0, 0, H / 2), (W, D, H), concrete, 0.04)
    R.box((0, -D / 2 - 0.05, H / 2), (W - 4, 0.1, H - 1), glass)
    for k in range(33):
        R.box((-W / 2 + 2 + k * (W - 4) / 32, -D / 2 - 0.12, H / 2), (0.25, 0.25, H - 1), steel)
    n = 10
    for k in range(n):                                                    # the roof, rising to the front in a sweep
        y0, y1 = D / 2 - k * (D + 18) / n, D / 2 - (k + 1) * (D + 18) / n
        z0, z1 = H + 1.0 + 2.5 * math.sin(math.pi * k / n), H + 1.0 + 2.5 * math.sin(math.pi * (k + 1) / n)
        R.box((0, (y0 + y1) / 2, (z0 + z1) / 2), (W + 12, abs(y1 - y0) + 0.2, 0.6), roof,
              rot=(math.atan2(z1 - z0, abs(y1 - y0)) * -1, 0, 0))
    for k in range(9):
        R.cyl((-W / 2 + 6 + k * (W - 12) / 8, -D / 2 - 14.0, (H + 1.5) / 2), 0.35, H + 1.5, steel, 12)
    R.box((0, -D / 2 - 18.3, H + 2.4), (W * 0.62, 0.3, 2.2), R.mat("airport_board", (0.05, 0.2, 0.4), 0.5))
    R.text("COIMBATORE INTERNATIONAL AIRPORT", (0, -D / 2 - 18.5, H + 2.6), 1.5, R.mat("letters_white", (0.97, 0.97, 0.97), 0.4), "-y")
    for k in range(3):                                                    # the kerb lanes
        R.box((0, -D / 2 - 10.0 - k * 7.0, 0.05), (W, 0.25, 0.02), R.mat("line_white", (0.95, 0.95, 0.95), 0.5))
    R.box((0, -D / 2 - 4.0, 0.12), (W, 8.0, 0.24), R.mat("mall_paving", (0.62, 0.58, 0.52), 0.7))
    tx, ty = W / 2 + 25, D / 2 - 10                                       # the control tower
    R.cyl((tx, ty, 16.0), 2.5, 32.0, concrete, 24)
    R.cyl((tx, ty, 34.0), 5.0, 4.0, glass, 24, r2=5.6)
    R.cyl((tx, ty, 36.4), 5.8, 0.8, roof, 24)


LANDMARKS.update({"temple": temple, "codissia": codissia, "psg_tech": psg_tech, "hospital_private": hospital_private,
                  "airport": airport})


# ---- Nagar Police Station, Gandhipuram -----------------------------------------------------------------------------
VEH = os.path.join(HERE, "..", "godot", "assets", "vehicles")


def _packed_tex(name, rgb):
    """A picture made here (n × n × 3 in [0, 1]) as a Blender image packed into the file: it goes into the glb."""
    n = rgb.shape[0]
    img = bpy.data.images.new(name, n, n, alpha=False)
    px = np.ones((n, n, 4), np.float32)
    px[:, :, :3] = np.clip(rgb[::-1], 0, 1)
    img.pixels.foreach_set(px.ravel())
    img.pack()
    return img


def _brick_tex():
    """Exposed brick, one metre square: 12 courses of 4 bricks (half-bond), each brick its own shade, grey mortar."""
    n = 512
    rng = np.random.default_rng(7)
    noise = R._noise(n, 5, 3)
    rgb = np.zeros((n, n, 3))
    rows, per = 12, 4
    ch, cw = n / rows, n / per
    yy, xx = np.mgrid[0:n, 0:n]
    row = (yy // ch).astype(int)
    off = np.where(row % 2 == 1, cw / 2, 0.0)
    col = (((xx + off) // cw).astype(int)) % per
    shade = rng.uniform(0.78, 1.12, (rows, per))
    hue = rng.uniform(-0.04, 0.04, (rows, per))
    base = np.array([0.58, 0.2, 0.11])
    for k in range(3):
        rgb[:, :, k] = base[k] * shade[row, col] + (hue[row, col] if k == 1 else 0.0)
    rgb *= (0.85 + 0.3 * noise)[:, :, None]
    mortar = (((yy % ch) < 4) | (((xx + off) % cw) < 4))
    rgb[mortar] = np.array([0.42, 0.38, 0.34]) * (0.9 + 0.2 * noise[mortar])[:, None]
    return _packed_tex("police_brick", rgb)


def _plaster_tex(name, colour, seed):
    """Painted plaster: the paint's unevenness, a little grime washed down from the top (the monsoon's streaks)."""
    n = 256
    v = R._noise(n, 6, seed)
    rgb = np.array(colour)[None, None, :] * (0.88 + 0.22 * v)[:, :, None]
    cols = R._noise(n, 4, seed + 9)[0]                     # vertical rain streaks
    rgb *= (1.0 - 0.08 * np.clip(cols * 2 - 1, 0, 1))[None, :, None]
    return _packed_tex(name, rgb)


def _win(x, y, z, w, h, face, glass, frame, grille, chajja=None):
    """A window in a wall: frame, dark glass, the painted steel grille's bars; face '-y', '+x' or '-x' (the way it
    looks). chajja: the concrete sunshade over it."""
    if face == "-y":
        R.box((x, y - 0.03, z), (w + 0.2, 0.06, h + 0.2), frame)
        R.box((x, y - 0.065, z), (w, 0.02, h), glass)
        for k in range(1, 6):
            R.box((x - w / 2 + k * w / 6, y - 0.1, z), (0.025, 0.025, h), grille)
        R.box((x, y - 0.1, z), (w, 0.025, 0.025), grille)
        if chajja:
            R.box((x, y - 0.3, z + h / 2 + 0.2), (w + 0.6, 0.6, 0.08), chajja)
    else:
        s = 1 if face == "+x" else -1
        R.box((x + s * 0.03, y, z), (0.06, w + 0.2, h + 0.2), frame)
        R.box((x + s * 0.065, y, z), (0.02, w, h), glass)
        for k in range(1, 6):
            R.box((x + s * 0.1, y - w / 2 + k * w / 6, z), (0.025, 0.025, h), grille)
        R.box((x + s * 0.1, y, z), (0.025, w, 0.025), grille)
        if chajja:
            R.box((x + s * 0.3, y, z + h / 2 + 0.2), (0.6, w + 0.6, 0.08), chajja)


def _thin(objs, ratio):
    """Fewer triangles (everything in a landmark is also its collision)."""
    for o in objs:
        if o.type == "MESH" and len(o.data.polygons) > 60:
            md = o.modifiers.new("thin", 'DECIMATE')
            md.ratio = ratio
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier=md.name)


def _import_vehicle(fn, at, yaw, tint=None, dusty=False, thin=0.4):
    """A game vehicle (godot/assets/vehicles/fn) parked at `at`, turned by yaw. AI-made models carry no metallic in
    their glb (they load as solid metal, black): metallic 0 here. dusty: a seized bike left out for months."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(VEH, fn))
    new = [o for o in bpy.data.objects if o not in before]
    pivot = R._link(bpy.data.objects.new("VehPivot", None))
    for o in new:
        if o.parent is None:
            o.parent = pivot
        if o.type == 'MESH':
            for slot in o.material_slots:
                m = slot.material
                if m is None or not m.use_nodes:
                    continue
                if dusty:
                    m = m.copy()
                    slot.material = m
                p = m.node_tree.nodes.get("Principled BSDF")
                if p is None:
                    continue
                if fn.startswith("bike_"):
                    p.inputs["Metallic"].default_value = 0.0
                if dusty:
                    for l in list(p.inputs["Base Color"].links):
                        m.node_tree.links.remove(l)
                    p.inputs["Base Color"].default_value = tint or (0.36, 0.3, 0.24, 1)
                    p.inputs["Roughness"].default_value = 0.95
    pivot.location = at
    pivot.rotation_euler = (0, 0, yaw) if not isinstance(yaw, tuple) else yaw
    bpy.context.view_layer.update()
    _thin(new, thin)
    return new


def _police_suv(at, yaw):
    """The checkpoint's police SUV (white, the blue band, the light bar, the livery: tools/police_checkpoint.py),
    its meshes thinned: everything in a landmark becomes its collision."""
    import police_checkpoint as PC
    before = set(bpy.data.objects)
    PC.police_suv(Vector(at), yaw)
    _thin([o for o in bpy.data.objects if o not in before], 0.12)


def police_station():
    """Nagar Police Station, Gandhipuram (the user, 2027-01-02: "DESIGN THE POLICE STATION WELL"): a city police
    station as Tamil Nadu builds them, painted the red the State's stations are known by, trimmed in white. A compound
    of exposed brick with white copings and a steel railing along the street; the gate, open, between white pillars
    with lamps, its name board over it on steel posts; the sentry post inside the gate; the flag on its pedestal in
    the lawn. The two-floor block stands back across the yard behind a verandah on both floors (white square
    columns, the upper one with its parapet), a porch forward on round columns with the blue board "காவல் நிலையம் /
    POLICE STATION" on its fascia, three steps up to the plinth, the doorway with its two wooden doors folded back;
    over the verandah the raised blue name board NAGAR POLICE STATION (the Tamil by the game). Blue-painted window
    grilles, concrete sunshades, a stair tower with its ventilator grid and the wireless mast, the black water tank.
    In the yard two police SUVs, the duty motorcycles under a tin shed, and along the far wall the seized vehicles
    going to dust, as every station in the State has."""
    X0, X1, YF, YB = -14.0, 14.0, -13.5, 13.5
    PL, G, F1 = 0.6, 3.6, 3.3
    TOP = PL + G + F1                                            # the roof slab
    bx0, bx1, by0, by1 = -11.0, 8.5, 0.0, 11.0
    vy = -2.4                                                    # the verandah's front
    red = R.mat("police_red", (0.62, 0.14, 0.09), 0.85, tex=_plaster_tex("police_red_plaster", (0.62, 0.14, 0.09), 11), scale=2.0)
    white = R.mat("police_white", (0.93, 0.92, 0.88), 0.7, tex=_plaster_tex("police_white_plaster", (0.93, 0.92, 0.88), 12), scale=2.0)
    brick = R.mat("police_brick", (0.56, 0.22, 0.13), 0.9, tex=_brick_tex(), scale=1.0)
    stone = R.mat("police_plinth", (0.42, 0.41, 0.4), 0.8)
    floor = R.mat("police_floor_tile", (0.72, 0.66, 0.56), 0.5)
    paving = R.mat("police_paving", (0.5, 0.49, 0.47), 0.85)
    grass = R.mat("police_lawn", (0.22, 0.38, 0.12), 0.95)
    glass = R.mat("police_glass", (0.08, 0.1, 0.11), 0.15, 0.3)
    grille = R.mat("police_grille_blue", (0.06, 0.2, 0.5), 0.4, 0.3)
    blue = R.mat("police_board_blue", (0.03, 0.1, 0.42), 0.45)
    letters = R.mat("police_letters_lit", (0.97, 0.97, 0.97), 0.4, emit=(1.0, 1.0, 0.97), strength=1.6)   # (read at the
    # evening signing, 6–7 PM, as the boards' lamps light them)
    wood = R.mat("police_door_wood", (0.32, 0.17, 0.08), 0.6)
    dark = R.mat("police_inside", (0.16, 0.13, 0.1), 0.9, emit=(0.5, 0.42, 0.3), strength=0.35)
    steel = R.mat("police_steel", (0.55, 0.57, 0.58), 0.4, 0.8)
    tin = R.mat("police_tin_roof", (0.5, 0.53, 0.55), 0.45, 0.6)
    black = R.mat("tank_black", (0.03, 0.03, 0.03), 0.6)
    lamp = R.mat("police_lamp", (1.0, 0.97, 0.88), 0.3, emit=(1.0, 0.93, 0.78), strength=4.0)
    terracotta = R.mat("pot_terracotta", (0.55, 0.25, 0.13), 0.9)
    leaf = R.mat("pot_leaf", (0.15, 0.36, 0.1), 0.85)
    paper = R.mat("notice_paper", (0.92, 0.9, 0.82), 0.8)
    cork = R.mat("notice_board", (0.2, 0.28, 0.22), 0.8)

    # the yard: paving, the lawn by the flag
    R.box((0, 0, 0.03), (X1 - X0, YB - YF, 0.06), paving)
    R.box((-9.4, -8.2, 0.09), (8.6, 9.2, 0.06), grass)
    R.box((-9.4, -3.55, 0.1), (8.6, 0.12, 0.14), white)        # the lawn's kerb
    R.box((-5.05, -8.2, 0.1), (0.12, 9.2, 0.14), white)

    # the compound wall: exposed brick, white coping and piers; along the street a low wall and a blue railing
    def wall_run(a, b, fixed, along_x, h, railing=False):
        ln = b - a
        mid = (a + b) / 2
        lo = 0.95 if railing else h
        if along_x:
            R.box((mid, fixed, lo / 2), (ln, 0.25, lo), brick)
            R.box((mid, fixed, lo + 0.05), (ln + 0.05, 0.32, 0.1), white)
        else:
            R.box((fixed, mid, lo / 2), (0.25, ln, lo), brick)
            R.box((fixed, mid, lo + 0.05), (0.32, ln + 0.05, 0.1), white)
        n = max(1, int(round(ln / 2.8)))
        for k in range(n + 1):
            t = a + k * ln / n
            c = (t, fixed) if along_x else (fixed, t)
            R.box((c[0], c[1], (h + 0.25) / 2), (0.42, 0.42, h + 0.25), white, 0.01)
            R.box((c[0], c[1], h + 0.3), (0.5, 0.5, 0.1), red)
        if railing:
            R.box((mid, fixed, h - 0.05), (ln, 0.06, 0.06), grille)
            R.box((mid, fixed, lo + 0.18), (ln, 0.06, 0.05), grille)
            k = 0
            while a + 0.12 * k < b:
                R.box((a + 0.12 * k, fixed, (lo + h) / 2), (0.022, 0.022, h - lo), grille)
                k += 1

    GX0, GX1 = -4.6, 2.6                                         # the gate's opening (7.2 m)
    wall_run(X0, GX0 - 0.45, YF, True, 2.0, railing=True)
    wall_run(GX1 + 0.45, X1, YF, True, 2.0, railing=True)
    wall_run(X0, X1, YB, True, 2.2)
    wall_run(YF, YB, X0, False, 2.2)
    wall_run(YF, YB, X1, False, 2.2)
    for gx in (GX0 - 0.42, GX1 + 0.42):                          # the gate pillars, their lamps, the board's posts
        R.box((gx, YF, 1.4), (0.8, 0.8, 2.8), white, 0.02)
        R.box((gx, YF, 0.5), (0.84, 0.84, 1.0), brick)
        R.box((gx, YF, 2.55), (0.86, 0.86, 0.18), red)
        R.box((gx, YF, 2.9), (0.9, 0.9, 0.12), white)
        R.cyl((gx, YF, 3.05), 0.06, 0.2, steel, 8)
        R.dome((gx, YF, 3.12), 0.22, 0.42, lamp, segs=14)
        R.cyl((gx, YF - 0.5, 2.6), 0.08, 5.2, steel, 10)
    R.box(((GX0 + GX1) / 2, YF - 0.55, 4.45), (GX1 - GX0 + 1.5, 0.1, 1.15),                # the gate's name board,
          R.mat("police_board_lit", (0.95, 0.95, 0.92), 0.5, emit=(1.0, 0.98, 0.92), strength=0.3), 0.01)   # lit
    R.box(((GX0 + GX1) / 2, YF - 0.5, 4.45), (GX1 - GX0 + 1.62, 0.06, 1.27), blue)
    R.text("NAGAR POLICE STATION", ((GX0 + GX1) / 2, YF - 0.61, 4.17), 0.36, blue, "-y")
    for side, x0g in ((-1, GX0), (1, GX1)):                      # the gate's two leaves, open against the wall inside
        lx = x0g - 1.85 if side < 0 else x0g + 1.85
        R.box((lx, YF + 0.3, 0.1), (3.5, 0.08, 0.08), grille)
        R.box((lx, YF + 0.3, 1.75), (3.5, 0.08, 0.08), grille)
        R.box((lx, YF + 0.3, 0.95), (3.5, 0.06, 0.06), grille)
        for k in range(15):
            R.box((lx - 1.7 + k * 3.4 / 14, YF + 0.3, 0.93), (0.03, 0.03, 1.7), grille)
        R.cyl((lx, YF + 0.3, 1.0), 0.35, 0.03, grille, 16, rot=(math.pi / 2, 0, 0))

    # the sentry post inside the gate: a small cabin, white and red, a window to the gate, a sloping roof
    sx, sy = 4.6, -11.5
    R.box((sx, sy, 0.15), (1.7, 1.7, 0.3), stone)
    R.box((sx, sy, 1.35), (1.5, 1.5, 2.1), white, 0.01)
    R.box((sx, sy, 0.55), (1.52, 1.52, 0.5), red)
    R.box((sx, sy, 2.5), (1.9, 1.9, 0.12), red, rot=(math.radians(-6), 0, 0))
    R.box((sx - 0.76, sy, 1.55), (0.04, 0.8, 0.7), glass)        # its window to the gate
    R.box((sx, sy - 0.76, 1.55), (0.8, 0.04, 0.7), glass)        # and to the street
    R.box((sx + 0.3, sy + 0.76, 1.2), (0.7, 0.04, 1.9), dark)    # its open door, into the yard
    R.text("SENTRY", (sx, sy - 0.79, 2.15), 0.18, blue, "-y")

    # the flag on its pedestal in the lawn
    fx, fy = -9.2, -8.0
    for k, (r, h) in enumerate(((1.3, 0.2), (1.0, 0.2), (0.7, 0.2))):
        R.cyl((fx, fy, 0.1 + 0.2 * k + h / 2), r, h, white if k % 2 == 0 else red, 24)
    R.cyl((fx, fy, 4.5), 0.05, 9.0, R.mat("pole_steel", (0.85, 0.85, 0.87), 0.25, 1.0), 12)   # the pole: the flag itself
    R.cyl((fx, fy, 9.06), 0.08, 0.1, R.mat("brass", (0.8, 0.6, 0.25), 0.3, 1.0), 12)         # is the game's, flown
    R.box((fx + 0.06, fy, 4.6), (0.01, 0.01, 8.6), R.mat("halyard", (0.9, 0.9, 0.85), 0.8))     # 6 AM to 6 PM ("flag")
    for k in range(6):                                           # shrubs along the lawn's street side
        R.dome((-13.0 + k * 1.5, -12.6, 0.1), 0.55, 0.75, leaf, segs=10)

    # the main block: red plaster on a grey plinth, a white floor band, a white parapet
    cx, cy = (bx0 + bx1) / 2, (by0 + by1) / 2
    bw, bd = bx1 - bx0, by1 - by0
    R.box((cx, cy, TOP / 2), (bw, bd, TOP), red, 0.02)
    R.box((cx, cy, PL / 2), (bw + 0.2, bd + 0.2, PL), stone)
    R.box((cx, cy, PL + G), (bw + 0.3, bd + 0.3, 0.3), white)
    R.box((cx, cy, TOP + 0.1), (bw + 0.2, bd + 0.2, 0.2), R.mat("police_roof", (0.55, 0.54, 0.52), 0.9))
    for (ccx, ccy, sx_, sy_) in ((cx, by0 - 0.1, bw + 0.4, 0.2), (cx, by1 + 0.1, bw + 0.4, 0.2),
                                 (bx0 - 0.1, cy, 0.2, bd + 0.4), (bx1 + 0.1, cy, 0.2, bd + 0.4)):
        R.box((ccx, ccy, TOP + 0.5), (sx_, sy_, 0.8), white)
        R.box((ccx, ccy, TOP + 0.62), (sx_ + 0.04, sy_ + 0.04, 0.12), red)
    # the verandah on both floors along the front
    R.box((cx, vy / 2, PL / 2), (bw + 0.2, -vy, PL), stone)
    R.box((cx, vy / 2, PL + 0.01), (bw, -vy - 0.1, 0.02), floor)
    R.box((cx, vy / 2, PL + G), (bw + 0.3, -vy + 0.15, 0.3), white)
    R.box((cx, vy / 2, TOP + 0.05), (bw + 0.4, -vy + 0.3, 0.3), white)
    R.box((cx, vy + 0.05, PL + G + 0.6), (bw, 0.2, 1.0), red)     # the upper verandah's parapet wall
    R.box((cx, vy + 0.05, PL + G + 1.13), (bw + 0.1, 0.3, 0.08), white)
    R.box((cx, vy - 0.1, TOP + 0.5), (bw + 0.4, 0.2, 0.8), white)  # the parapet over it
    ncol = 7
    for k in range(ncol):
        x = bx0 + 0.25 + k * (bw - 0.5) / (ncol - 1)
        if -4.0 < x < 2.0:                                       # (none in the porch's way to the door)
            continue
        R.box((x, vy + 0.25, (PL + TOP) / 2), (0.45, 0.45, TOP - PL), white, 0.02)
        R.box((x, vy + 0.25, PL + 0.2), (0.55, 0.55, 0.4), stone)
    # the raised name board over the porch (the Tamil line above: landmarks.json)
    R.box((-1.0, vy - 0.1, TOP + 1.2), (10.4, 0.3, 2.2), white, 0.02)
    R.box((-1.0, vy - 0.27, TOP + 1.15), (9.8, 0.06, 1.75), blue)
    R.text("NAGAR POLICE STATION", (-1.0, vy - 0.31, TOP + 0.62), 0.5, letters, "-y")
    R.box((-1.0, vy - 0.1, TOP + 2.35), (10.6, 0.4, 0.12), red)
    R.cyl((-1.0, vy - 0.02, TOP + 2.75), 0.55, 0.12, white, 28, rot=(math.pi / 2, 0, 0))   # a crest (not the real one)
    R.cyl((-1.0, vy - 0.09, TOP + 2.75), 0.42, 0.04, blue, 28, rot=(math.pi / 2, 0, 0))
    for k in range(5):
        R.box((-1.0, vy - 0.12, TOP + 2.75), (0.5, 0.02, 0.1), R.mat("brass", (0.8, 0.6, 0.25), 0.3, 1.0),
              rot=(0, k * math.pi / 5, 0))
    # the porch: its floor on the plinth, round white columns, the slab and the blue board on its fascia
    px0, px1, py0 = -4.3, 2.3, -6.5
    R.box(((px0 + px1) / 2, (vy + py0) / 2, PL / 2), (px1 - px0, vy - py0, PL), stone)
    R.box(((px0 + px1) / 2, (vy + py0) / 2, PL + 0.01), (px1 - px0 - 0.1, vy - py0 - 0.1, 0.02), floor)
    for x in (px0 + 0.3, px1 - 0.3):
        R.cyl((x, py0 + 0.3, (PL + G) / 2 + PL / 2), 0.22, G, white, 20)
        R.box((x, py0 + 0.3, PL + 0.15), (0.6, 0.6, 0.3), white)
    R.box(((px0 + px1) / 2, (vy + py0) / 2, PL + G + 0.15), (px1 - px0 + 0.3, vy - py0 + 0.3, 0.3), white)
    R.box(((px0 + px1) / 2, py0 - 0.1, PL + G + 0.35), (px1 - px0 + 0.4, 0.14, 0.95), blue)
    R.text("POLICE STATION", ((px0 + px1) / 2, py0 - 0.18, PL + G + 0.13), 0.3, letters, "-y")
    R.box(((px0 + px1) / 2, (vy + py0) / 2, PL + G - 0.02), (0.9, 0.3, 0.05), lamp)   # the porch light
    for k in range(4):                                           # the steps up to it
        h = PL - (k + 1) * 0.15
        if h <= 0.0:
            break
        R.box(((px0 + px1) / 2, py0 - 0.2 - k * 0.35, h / 2), (5.2, 0.4, h), stone)
    for x in (px0 - 0.5, px1 + 0.5):                             # potted plants by the steps, along the verandah
        R.cyl((x, vy - 0.35, 0.25), 0.25, 0.5, terracotta, 14, r2=0.18)
        R.dome((x, vy - 0.35, 0.5), 0.35, 0.55, leaf, segs=10)
    # the doorway: the dark hall behind, a white frame, the two wooden doors folded back against the wall
    dx_ = -1.0
    R.box((dx_, -0.02, PL + 1.35), (1.9, 0.04, 2.7), dark)
    R.box((dx_, -0.05, PL + 2.78), (2.3, 0.1, 0.16), white)
    for s in (-1, 1):
        R.box((dx_ + s * 1.03, -0.05, PL + 1.38), (0.16, 0.1, 2.76), white)
        R.box((dx_ + s * 1.6, -0.08, PL + 1.35), (0.9, 0.05, 2.6), wood)
        for z in (0.7, 1.55, 2.3):
            R.box((dx_ + s * 1.6, -0.11, PL + z), (0.7, 0.02, 0.5), R.mat("police_door_panel", (0.26, 0.13, 0.06), 0.6))
    R.box((dx_, -0.06, PL + 3.15), (2.0, 0.05, 0.4), blue)
    R.text("RECEPTION", (dx_, -0.09, PL + 3.15), 0.2, letters, "-y")
    # the notice board and the bench on the verandah
    R.box((3.6, -0.03, PL + 1.8), (1.6, 0.04, 1.1), cork)
    for k, (ox, oz, w, h) in enumerate(((-0.45, 0.2, 0.42, 0.3), (0.1, 0.22, 0.3, 0.42), (0.5, 0.1, 0.32, 0.32),
                                          (-0.3, -0.28, 0.5, 0.36), (0.4, -0.3, 0.38, 0.28))):
        R.box((3.6 + ox, -0.06, PL + 1.8 + oz), (w, 0.01, h), paper)
    R.text("NOTICE", (3.6, -0.07, PL + 2.45), 0.14, blue, "-y")
    for bxx in (-7.4, 5.9):
        R.box((bxx, -0.6, PL + 0.45), (1.9, 0.45, 0.05), steel)
        R.box((bxx, -0.38, PL + 0.75), (1.9, 0.04, 0.4), steel)
        for s in (-1, 1):
            R.box((bxx + s * 0.9, -0.55, PL + 0.22), (0.05, 0.4, 0.45), steel)
    # windows: behind the verandah, and on the sides and back with their sunshades
    for x in (-9.3, -6.1, 3.2 + 3.0, 7.3):
        _win(x, 0.0, PL + 1.55, 1.2, 1.5, "-y", glass, white, grille)
    for x in (-9.3, -6.1, -3.0, 1.0, 4.4, 7.3):
        _win(x, 0.0, PL + G + 1.55, 1.2, 1.4, "-y", glass, white, grille)
    for fl in (PL + 1.55, PL + G + 1.55):
        for y in (2.2, 5.5, 8.8):
            _win(bx0, y, fl, 1.2, 1.4, "-x", glass, white, grille, chajja=white)
        for y in (1.5, 3.0):
            _win(bx1, y, fl, 1.0, 1.4, "+x", glass, white, grille, chajja=white)
    for fl in (PL + 1.55, PL + G + 1.55):                        # the back: seen from the lane behind
        for x in (-9, -5.5, -2, 1.5, 5):
            R.box((x, by1 + 0.03, fl), (1.4, 0.06, 1.6), white)
            R.box((x, by1 + 0.065, fl), (1.2, 0.02, 1.4), glass)
    # the stair tower at the east end: its ventilator grid, the wireless mast on top
    tx0, tx1, ty0, ty1, TH = bx1, bx1 + 3.0, 4.0, 10.0, TOP + 2.8
    R.box(((tx0 + tx1) / 2, (ty0 + ty1) / 2, TH / 2), (tx1 - tx0, ty1 - ty0, TH), red, 0.02)
    R.box(((tx0 + tx1) / 2, (ty0 + ty1) / 2, TH + 0.2), (tx1 - tx0 + 0.3, ty1 - ty0 + 0.3, 0.4), white)
    R.box(((tx0 + tx1) / 2, (ty0 + ty1) / 2, PL / 2), (tx1 - tx0 + 0.2, ty1 - ty0 + 0.2, PL), stone)
    gx_ = (tx0 + tx1) / 2
    R.box((gx_, ty0 - 0.03, PL + 4.2), (1.2, 0.06, 6.6), white)
    for k in range(1, 22):
        R.box((gx_, ty0 - 0.07, PL + 0.9 + k * 0.3), (1.0, 0.04, 0.05), R.mat("vent_shadow", (0.2, 0.2, 0.2), 0.9))
    for k in range(1, 4):
        R.box((gx_ - 0.5 + k * 0.25, ty0 - 0.07, PL + 4.2), (0.05, 0.04, 6.4), white)
    R.box((gx_, ty0 - 0.02, PL + 1.2), (1.1, 0.04, 2.3), wood)   # its door to the yard
    mx, my = gx_, (ty0 + ty1) / 2
    R.cyl((mx, my, TH + 0.4 + 4.0), 0.06, 8.0, steel, 8)
    for k, z in enumerate((TH + 4.0, TH + 5.6, TH + 7.0)):
        R.box((mx, my, z), (1.6 - k * 0.35, 0.04, 0.04), steel)
    for s in (-1, 1):
        R.box((mx + s * 0.9, my, TH + 2.6), (0.02, 0.02, 4.4), steel, rot=(0, s * 0.2, 0))
    R.cyl((mx, my, TH + 8.5), 0.09, 0.2, R.mat("mast_red", (0.8, 0.05, 0.03), 0.4, emit=(1, 0.1, 0.05), strength=3.0), 8)
    # the black water tank on its stand on the roof
    R.box((-8.0, 8.0, TOP + 1.0), (2.0, 2.0, 0.2), white)
    for s1 in (-1, 1):
        for s2 in (-1, 1):
            R.box((-8.0 + s1 * 0.8, 8.0 + s2 * 0.8, TOP + 0.9 - 0.45), (0.2, 0.2, 1.0), white)
    R.cyl((-8.0, 8.0, TOP + 1.8), 0.78, 1.4, black, 20)
    R.cyl((-8.0, 8.0, TOP + 2.55), 0.35, 0.12, black, 16)
    for k in range(4):
        R.cyl((-8.0, 8.0, TOP + 1.3 + k * 0.33), 0.8, 0.05, black, 20)

    # the duty motorcycles under their tin shed along the east wall
    sx0, sx1, sy0, sy1 = X1 - 2.6, X1 - 0.15, -10.0, 2.0
    for y in (sy0 + 0.2, (sy0 + sy1) / 2, sy1 - 0.2):
        R.cyl((sx0 + 0.1, y, 1.2), 0.05, 2.4, steel, 8)
    R.box(((sx0 + sx1) / 2, (sy0 + sy1) / 2, 2.5), (sx1 - sx0 + 0.6, sy1 - sy0 + 0.4, 0.04), tin, rot=(0, math.radians(-8), 0))
    for k in range(5):
        R.box(((sx0 + sx1) / 2, sy0 + 0.6 + k * 2.6, 2.53), (sx1 - sx0 + 0.6, 0.04, 0.03), steel, rot=(0, math.radians(-8), 0))
    for k, fn in enumerate(("bike_motorcycle_0.glb", "bike_motorcycle_1.glb", "bike_motorcycle_2.glb",
                            "bike_motorcycle_3.glb", "bike_motorcycle_1.glb", "bike_motorcycle_0.glb")):
        _import_vehicle(fn, (X1 - 1.4, sy0 + 1.0 + k * 1.9, 0.06), math.pi / 2)
    # two police SUVs in the yard, nose to the verandah
    _police_suv((6.2, -7.0, 0.06), 0.0)
    _police_suv((9.2, -7.5, 0.06), 0.0)
    # the seized vehicles along the west wall, behind the lawn: months of dust, one on its side
    for k, (fn, y, yaw) in enumerate((("bike_scooter_1.glb", 0.8, 0.2), ("bike_motorcycle_2.glb", 2.2, -0.15),
                                       ("bike_scooter_3.glb", 3.6, 0.35), ("bike_motorcycle_0.glb", 5.2, 0.05),
                                       ("bike_scooter_0.glb", 6.7, -0.3), ("bike_motorcycle_3.glb", 8.4, 0.25),
                                       ("bike_scooter_2.glb", 10.2, (math.radians(82), 0, 1.6)),
                                       ("bike_motorcycle_1.glb", 11.8, -0.2))):
        tint = [(0.36, 0.3, 0.24, 1), (0.3, 0.27, 0.24, 1), (0.42, 0.33, 0.24, 1)][k % 3]
        _import_vehicle(fn, (X0 + 1.5, y, 0.06 if not isinstance(yaw, tuple) else 0.4),
                        yaw if isinstance(yaw, tuple) else math.pi / 2 + yaw, tint=tint, dusty=True, thin=0.2)


LANDMARKS["police_station"] = police_station


def export(name):
    meshes = [o for o in bpy.data.objects if o.type == 'MESH']
    bpy.ops.object.select_all(action='DESELECT')
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    path = os.path.join(OUT, name + ".glb")
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_apply=True, export_yup=True,
                              export_image_format='JPEG')
    print("EXPORT", path, "%.1f MB, %d tris" % (os.path.getsize(path) / 1e6, sum(len(p.vertices) - 2 for p in ob.data.polygons)),
          flush=True)


def preview(name, out_dir):
    sc = bpy.context.scene
    engines = [e.identifier for e in sc.render.bl_rna.properties["engine"].enum_items]
    sc.render.engine = 'BLENDER_EEVEE_NEXT' if 'BLENDER_EEVEE_NEXT' in engines else 'BLENDER_EEVEE'
    sc.render.resolution_x, sc.render.resolution_y = 1280, 800
    sc.render.image_settings.file_format = 'JPEG'
    sc.view_settings.view_transform = "Standard"
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", 'SUN'))
    sun.data.energy = 3.5
    sun.rotation_euler = (math.radians(50), 0, math.radians(-30))
    sc.collection.objects.link(sun)
    w = bpy.data.worlds.new("W")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.65, 0.78, 0.95, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.9
    sc.world = w
    lo = Vector((1e9,) * 3)
    hi = Vector((-1e9,) * 3)
    for o in bpy.data.objects:
        if o.type == 'MESH':
            for c in o.bound_box:
                v = o.matrix_world @ Vector(c)
                lo = Vector(map(min, lo, v))
                hi = Vector(map(max, hi, v))
    R.box((0, -40, -0.05), (400, 400, 0.1), R.mat("road_asphalt", (0.3, 0.3, 0.31), 0.8))
    size = max(hi.x - lo.x, hi.y - lo.y, 20.0)
    mid = (lo + hi) / 2
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    for tag, off, lens in (("street", (-0.25, -0.75, 0.02), 22), ("aerial", (-0.6, -0.9, 0.55), 30)):
        cam.data.lens = lens
        cam.location = mid + Vector(off) * size + Vector((0, 0, 1.7))
        cam.rotation_euler = (mid + Vector((0, 0, 4)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = os.path.join(out_dir, "%s_%s.jpg" % (name, tag))
        bpy.ops.render.render(write_still=True)
        print("PREVIEW", sc.render.filepath, flush=True)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    names = [a for a in args if a in LANDMARKS] or list(LANDMARKS)
    prev = os.path.abspath(args[args.index("--preview") + 1]) if "--preview" in args else None
    for n in names:
        R.reset()
        LANDMARKS[n]()
        if "--no-export" not in args:
            export(n)
        if prev:
            os.makedirs(prev, exist_ok=True)
            preview(n, prev)


if __name__ == "__main__":
    main()
