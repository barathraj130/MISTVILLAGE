"""
Raghavan's two places in the city, each a landmark of its own (godot/assets/landmarks/landmarks.json, cleared lots):

  raghavan_bungalow  his house at Race Course (made-up owner, real neighbourhood): a modern two-storey villa on a
                     walled lot, white plaster and teak-brown panels, tinted glass, a glass-railed balcony; a black
                     steel sliding gate drawn back (the driveway open), the small gate by it with his name plate, a
                     paver driveway to a car porch where his SUV stands, a lawn, potted palms, a security chair
  dev_office         Raghavan Developers, Gandhipuram (a made-up firm): a six-storey office, blue-tinted glass between
                     concrete bands, the name across the top, an entrance canopy, a forecourt with marked parking
                     bays, a security cabin, a low wall with railings, rooftop tanks and AC units

Each model's front is -Y (to the road); its origin is the lot's centre at ground level. The user, 2026-12-20: "make
big office building and place that car" (Raghavan's house and his office, both).

    Blender -b --factory-startup --python tools/raghavan_places.py -- [--preview DIR] [--only a,b]
"""
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "godot", "assets", "landmarks")
FONT = "/System/Library/Fonts/Supplemental/Arial Bold.ttf"


def mat(name, colour, rough=0.6, metal=0.0, emit=0.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*colour, 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emit > 0:
        b.inputs["Emission Color"].default_value = (*colour, 1.0)
        b.inputs["Emission Strength"].default_value = emit
    return m


def new_coll(name):
    c = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(c)
    return c


def _put(ob, m, c):
    for cc in ob.users_collection:
        cc.objects.unlink(ob)
    c.objects.link(ob)
    ob.data.materials.clear()
    ob.data.materials.append(m)
    return ob


def box(c, center, size, m, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=center, rotation=rot)
    ob = bpy.context.object
    ob.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return _put(ob, m, c)


def slab(c, x0, x1, y0, y1, z0, z1, m):
    """A box by its extents."""
    return box(c, ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (abs(x1 - x0), abs(y1 - y0), abs(z1 - z0)), m)


def cyl(c, loc, r, h, m, verts=12):
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=h, location=loc, vertices=verts)
    return _put(bpy.context.object, m, c)


def text(c, s, loc, size, m, rot=(math.pi / 2, 0, 0), depth=0.02):
    cu = bpy.data.curves.new("Text", 'FONT')
    cu.body = s
    cu.size = size
    cu.extrude = depth
    cu.align_x, cu.align_y = 'CENTER', 'CENTER'
    if os.path.exists(FONT):
        cu.font = bpy.data.fonts.load(FONT, check_existing=True)
    ob = bpy.data.objects.new("Text", cu)
    c.objects.link(ob)
    ob.location = loc
    ob.rotation_euler = rot
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.ops.object.convert(target='MESH')
    ob.data.materials.clear()
    ob.data.materials.append(m)
    return ob


def potted_palm(c, x, y, pot, leaf):
    cyl(c, (x, y, 0.3), 0.32, 0.6, pot, 16)
    for k in range(7):
        a = k / 7 * math.tau
        tip = Vector((x + 0.85 * math.cos(a), y + 0.85 * math.sin(a), 1.25))
        base = Vector((x, y, 0.65))
        d = tip - base
        bpy.ops.mesh.primitive_cube_add(size=1, location=(base + tip) / 2)
        ob = bpy.context.object
        ob.scale = (0.14, d.length, 0.02)
        ob.rotation_euler = d.to_track_quat('Y', 'Z').to_euler()
        bpy.ops.object.transform_apply(scale=True, rotation=True)
        _put(ob, leaf, c)


# ---- the bungalow ----
def raghavan_bungalow():
    c = new_coll("raghavan_bungalow")
    W, D = 22.0, 26.0                                   # the lot: along the road (x), back from it (y)
    yf, yb = -D / 2, D / 2
    plaster = mat("rb_plaster", (0.93, 0.92, 0.88), 0.8)
    coping = mat("rb_coping", (0.3, 0.31, 0.32), 0.6)
    teak = mat("rb_teak", (0.42, 0.26, 0.14), 0.55)
    glass = mat("rb_glass", (0.08, 0.13, 0.16), 0.08, 0.3)
    steel = mat("rb_steel_black", (0.05, 0.05, 0.05), 0.4, 0.6)
    paver = mat("rb_paver", (0.55, 0.53, 0.5), 0.85)
    lawn = mat("rb_lawn", (0.24, 0.42, 0.16), 0.9)
    granite = mat("rb_granite", (0.18, 0.17, 0.17), 0.3)
    brass = mat("rb_brass", (0.78, 0.6, 0.25), 0.3, 0.9)
    rail = mat("rb_glass_rail", (0.55, 0.7, 0.72), 0.05, 0.2)
    pot = mat("rb_pot", (0.55, 0.3, 0.2), 0.7)
    leaf = mat("rb_leaf", (0.15, 0.38, 0.12), 0.7)
    lamp = mat("rb_lamp", (1.0, 0.85, 0.6), 0.4, emit=2.0)
    # the ground inside: lawn, the driveway and paths in pavers (a few cm up, flush to drive onto)
    slab(c, -W / 2 + 0.2, W / 2 - 0.2, yf + 0.2, yb - 0.2, 0.0, 0.03, lawn)
    gx0, gx1 = 3.0, 8.0                                  # the driveway's gate opening (x)
    slab(c, gx0, gx1, yf - 1.2, yf + 12.5, 0.0, 0.05, paver)          # (out over the verge to the road)
    slab(c, -6.5, gx0, yf + 9.0, yf + 12.5, 0.0, 0.05, paver)         # the forecourt before the door
    slab(c, -5.2, -3.8, yf, yf + 9.0, 0.0, 0.05, paver)               # the path from the small gate
    # the compound wall, 1.8 m, its gate openings
    hw, th = 1.8, 0.23
    def wall(x0, x1, y0, y1):
        slab(c, x0, x1, y0, y1, 0.0, hw, plaster)
        slab(c, x0 - 0.04, x1 + 0.04, y0 - 0.04, y1 + 0.04, hw, hw + 0.08, coping)
    wall(-W / 2, -5.4, yf, yf + th)                      # front, left of the small gate
    wall(-3.6, gx0 - 0.4, yf, yf + th)                   # between the gates
    wall(gx1 + 0.4, W / 2, yf, yf + th)                  # right of the driveway
    wall(-W / 2, -W / 2 + th, yf, yb)
    wall(W / 2 - th, W / 2, yf, yb)
    wall(-W / 2, W / 2, yb - th, yb)
    for x in (-5.4, -3.6, gx0 - 0.4, gx1 + 0.4):          # the gate pillars, granite-faced, a lamp on each
        slab(c, x - 0.2, x + 0.2, yf - 0.1, yf + 0.35, 0.0, 2.1, granite)
        box(c, (x, yf + 0.12, 2.25), (0.3, 0.3, 0.25), lamp)
    # the small gate, shut; the sliding gate drawn back behind the wall to the right
    for k in range(9):
        slab(c, -5.15 + k * 0.17, -5.12 + k * 0.17, yf + 0.05, yf + 0.1, 0.1, 1.55, steel)
    slab(c, -5.2, -3.8, yf + 0.04, yf + 0.11, 1.5, 1.58, steel)
    slab(c, -5.2, -3.8, yf + 0.04, yf + 0.11, 0.1, 0.16, steel)
    for k in range(26):                                  # (drawn back behind the wall between the gates: the opening clear)
        slab(c, gx0 - 0.5 - k * 0.19, gx0 - 0.47 - k * 0.19, yf + 0.4, yf + 0.45, 0.1, 1.7, steel)
    slab(c, gx0 - 5.5, gx0 - 0.45, yf + 0.38, yf + 0.47, 1.62, 1.72, steel)
    # the name plate on the small gate's pillar
    slab(c, -3.85, -3.35, yf - 0.13, yf - 0.1, 1.2, 1.5, brass)
    text(c, "R. RAGHAVAN", (-3.6, yf - 0.14, 1.4), 0.075, steel, depth=0.004)
    text(c, "No. 14", (-3.6, yf - 0.14, 1.28), 0.06, steel, depth=0.004)
    # the house: ground floor 15 x 10, the upper floor set back, a stair tower
    hx0, hx1, hy0, hy1 = -8.5, 6.5, yf + 12.5, yf + 22.5
    H1, H2 = 3.4, 3.3
    slab(c, hx0, hx1, hy0, hy1, 0.0, 0.45, granite)                   # the plinth
    slab(c, hx0, hx1, hy0, hy1, 0.45, H1, plaster)
    slab(c, hx0 - 0.6, hx1 + 0.6, hy0 - 1.2, hy1 + 0.3, H1, H1 + 0.25, plaster)   # the floor slab, a deep eave
    slab(c, hx0 + 1.0, hx1, hy0 + 0.8, hy1, H1 + 0.25, H1 + 0.25 + H2, plaster)   # the upper floor
    slab(c, hx0 + 0.6, hx1 + 0.5, hy0 + 0.4, hy1 + 0.3, H1 + 0.25 + H2, H1 + 0.55 + H2, plaster)   # its roof
    slab(c, hx0 + 0.6, hx1 + 0.5, hy0 + 0.4, hy0 + 0.55, H1 + 0.55 + H2, H1 + 1.1 + H2, plaster)  # the parapet
    slab(c, hx0 - 1.2, hx0 + 1.6, hy0 + 2.0, hy1 - 1.0, 0.0, H1 + H2 + 1.6, plaster)   # the stair tower
    slab(c, hx0 - 1.25, hx0 - 1.19, hy0 + 2.6, hy1 - 1.6, 1.2, H1 + H2 + 1.2, glass)   # its tall slit window
    # the front: teak panels, wide tinted glass, the door
    y = hy0 - 0.03
    slab(c, -6.8, -2.2, y - 0.02, y, 0.9, H1 - 0.4, glass)           # the living room's window wall
    for x in (-6.8, -5.27, -3.73, -2.2):
        slab(c, x - 0.04, x + 0.04, y - 0.06, y, 0.9, H1 - 0.4, steel)
    slab(c, -1.6, 0.6, y - 0.05, y, 0.45, H1 - 0.15, teak)           # the teak panel round the door
    slab(c, -1.0, 0.0, y - 0.08, y - 0.04, 0.45, 2.6, mat("rb_door", (0.3, 0.17, 0.08), 0.5))
    box(c, (-0.15, y - 0.1, 1.4), (0.04, 0.04, 0.6), brass)
    slab(c, 1.2, 5.8, y - 0.02, y, 1.0, H1 - 0.5, glass)             # by the porch
    yu = hy0 + 0.8 - 0.03
    slab(c, -6.5, 4.5, yu - 0.02, yu, H1 + 0.55, H1 + H2 - 0.2, glass)   # upstairs, the bedrooms' glass
    for x in (-6.5, -2.8, 0.9, 4.5):
        slab(c, x - 0.05, x + 0.05, yu - 0.08, yu, H1 + 0.25, H1 + H2 + 0.25, teak)   # teak fins
    slab(c, hx0 + 0.4, hx1 + 0.4, hy0 - 1.15, hy0 - 1.1, H1 + 0.25, H1 + 1.3, rail)   # the balcony's glass rail
    slab(c, hx0 + 0.4, hx1 + 0.4, hy0 - 1.17, hy0 - 1.08, H1 + 1.28, H1 + 1.34, steel)
    for x in (-5.0, -1.0, 3.0):                         # downlights under the eave
        box(c, (x, hy0 - 0.6, H1 - 0.02), (0.18, 0.18, 0.03), lamp)
    # the car porch: four slim steel columns, a flat roof, his SUV's place under it
    px0, px1, py0, py1 = gx0 - 0.2, gx1 + 0.4, yf + 6.0, hy0
    for x in (px0, px1):
        for yy in (py0 + 0.2,):
            slab(c, x - 0.08, x + 0.08, yy - 0.08, yy + 0.08, 0.0, 2.9, steel)
    slab(c, px0 - 0.3, px1 + 0.3, py0 - 0.3, py1, 2.9, 3.1, plaster)
    slab(c, px0 - 0.3, px1 + 0.3, py0 - 0.32, py0 - 0.28, 2.75, 3.1, teak)
    box(c, ((px0 + px1) / 2, (py0 + py1) / 2, 2.88), (0.5, 0.5, 0.03), lamp)
    # potted palms by the door and along the drive, a lawn bench, the watchman's plastic chair by the gate
    for (x, yy) in ((-2.0, hy0 - 1.6), (1.0, hy0 - 1.6), (-7.5, yf + 3.0), (-1.5, yf + 3.0), (9.5, yf + 3.0)):
        potted_palm(c, x, yy, pot, leaf)
    slab(c, -9.0, -7.0, yf + 6.0, yf + 6.5, 0.4, 0.46, teak)
    for x in (-8.8, -7.2):
        slab(c, x - 0.05, x + 0.05, yf + 6.05, yf + 6.45, 0.0, 0.4, steel)
    chair = mat("rb_chair", (0.2, 0.35, 0.65), 0.5)
    slab(c, gx1 + 0.6, gx1 + 1.05, yf + 1.0, yf + 1.45, 0.42, 0.46, chair)
    slab(c, gx1 + 0.6, gx1 + 1.05, yf + 1.43, yf + 1.47, 0.46, 0.9, chair)
    for dx in (0.05, 0.4):
        for dy in (0.05, 0.4):
            slab(c, gx1 + 0.6 + dx - 0.02, gx1 + 0.6 + dx + 0.02, yf + 1.0 + dy - 0.02, yf + 1.0 + dy + 0.02, 0, 0.42, chair)
    # the overhead tank on the stair tower
    cyl(c, (hx0 + 0.2, hy0 + 5.0, H1 + H2 + 2.2), 0.6, 1.2, mat("rb_tank", (0.08, 0.08, 0.08), 0.6), 20)
    return c


# ---- the office ----
def dev_office():
    c = new_coll("dev_office")
    W, D = 30.0, 30.0
    yf, yb = -D / 2, D / 2
    conc = mat("do_concrete", (0.78, 0.77, 0.74), 0.7)
    band = mat("do_band", (0.62, 0.61, 0.6), 0.6)
    glass = mat("do_glass", (0.16, 0.33, 0.45), 0.06, 0.4)
    mull = mat("do_mullion", (0.25, 0.27, 0.29), 0.4, 0.7)
    asphalt = mat("do_forecourt", (0.24, 0.24, 0.25), 0.9)
    line_w = mat("do_lines", (0.92, 0.92, 0.88), 0.6)
    navy = mat("do_navy", (0.06, 0.14, 0.32), 0.5)
    white = mat("do_white", (0.97, 0.97, 0.95), 0.5)
    red = mat("do_red", (0.8, 0.12, 0.08), 0.5)
    steel = mat("do_steel", (0.6, 0.62, 0.64), 0.35, 0.8)
    lamp = mat("do_lamp", (1.0, 0.95, 0.85), 0.4, emit=2.0)
    # the forecourt: asphalt flush with the road, bays marked across the front
    slab(c, -W / 2, W / 2, yf - 1.5, yf + 9.0, 0.0, 0.03, asphalt)
    for k in range(9):
        x = -12.0 + k * 2.7
        slab(c, x - 0.05, x + 0.05, yf + 4.0, yf + 8.8, 0.03, 0.035, line_w)
    slab(c, -12.0, 9.6, yf + 3.95, yf + 4.05, 0.03, 0.035, line_w)
    slab(c, 10.5, 14.4, yf + 0.3, yf + 2.6, 0.03, 0.035, mat("do_zebra", (0.85, 0.75, 0.15), 0.6))   # the way in
    # the low front wall with railings, the entry and exit open; the security cabin
    for (x0, x1) in ((-W / 2, -13.0), (-2.0, 9.5)):
        slab(c, x0, x1, yf, yf + 0.25, 0.0, 0.6, conc)
        for k in range(int((x1 - x0) / 0.25)):
            slab(c, x0 + k * 0.25, x0 + k * 0.25 + 0.03, yf + 0.1, yf + 0.14, 0.6, 1.5, mull)
        slab(c, x0, x1, yf + 0.08, yf + 0.16, 1.48, 1.54, mull)
    slab(c, -W / 2, -W / 2 + 0.25, yf, yb, 0.0, 2.2, conc)
    slab(c, W / 2 - 0.25, W / 2, yf, yb, 0.0, 2.2, conc)
    slab(c, -W / 2, W / 2, yb - 0.25, yb, 0.0, 2.2, conc)
    slab(c, 10.0, 12.2, yf + 0.5, yf + 2.4, 0.0, 2.5, white)            # the cabin, a window on the drive
    slab(c, 9.9, 12.3, yf + 0.4, yf + 2.5, 2.5, 2.65, navy)
    slab(c, 10.6, 11.8, yf + 0.47, yf + 0.5, 1.1, 2.0, glass)
    # the monument sign by the way in
    slab(c, -12.6, -9.4, yf + 0.6, yf + 1.0, 0.0, 1.6, navy)
    text(c, "RAGHAVAN", (-11.0, yf + 0.58, 1.12), 0.32, white)
    text(c, "DEVELOPERS", (-11.0, yf + 0.58, 0.72), 0.2, red)
    # the building: 22 wide, 16 deep, six floors of 3.4 m
    bx0, bx1, by0, by1 = -11.0, 11.0, yf + 10.5, yf + 26.5
    F, N = 3.4, 6
    top = F * N
    slab(c, bx0, bx1, by0 + 0.3, by1, 0.0, top, conc)
    for f in range(N):                                   # a glass band on each floor, the concrete band under it
        z0 = f * F
        slab(c, bx0 - 0.02, bx1 + 0.02, by0 + 0.1, by0 + 0.32, z0 + 0.9, z0 + F - 0.15, glass)
        slab(c, bx0 - 0.15, bx1 + 0.15, by0 - 0.05, by0 + 0.32, z0 + F - 0.15, z0 + F + 0.15, band)
        for k in range(23):
            x = bx0 + k * 1.0
            slab(c, x - 0.04, x + 0.04, by0 + 0.02, by0 + 0.12, z0 + 0.9, z0 + F - 0.15, mull)
        for side in (bx0, bx1):                          # the sides: glass too, round the corner
            slab(c, side - 0.02, side + 0.02, by0 + 0.4, by1 - 2.0, z0 + 0.9, z0 + F - 0.15, glass)
    slab(c, bx0 - 0.15, bx1 + 0.15, by0 - 0.05, by1, top, top + 1.2, conc)    # the parapet
    slab(c, -8.0, 8.0, by0 - 0.12, by0 - 0.05, top + 0.05, top + 1.15, navy)
    text(c, "RAGHAVAN DEVELOPERS", (0, by0 - 0.14, top + 0.62), 0.78, white)
    # the entrance: a glass lobby, double doors, the canopy over the drop-off
    slab(c, -3.5, 3.5, by0 - 0.02, by0 + 0.1, 0.0, 0.9, glass)
    slab(c, -1.2, 1.2, by0 - 0.05, by0, 0.0, 2.4, mat("do_door", (0.1, 0.18, 0.22), 0.1, 0.3))
    slab(c, -4.5, 4.5, by0 - 4.0, by0 - 0.1, 3.0, 3.25, navy)
    for x in (-4.2, 4.2):
        slab(c, x - 0.1, x + 0.1, by0 - 3.9, by0 - 3.7, 0.0, 3.0, steel)
    for x in (-2.5, 0.0, 2.5):
        box(c, (x, by0 - 2.0, 2.98), (0.25, 0.25, 0.03), lamp)
    slab(c, -4.5, 4.5, by0 - 4.0, by0 - 0.1, 0.0, 0.12, conc)            # its step-free pad
    # the roof: water tanks, AC units, the lift room
    for x in (-7.0, -5.2):
        cyl(c, (x, by1 - 3.0, top + 0.9), 0.75, 1.5, mat("do_tank", (0.08, 0.08, 0.08), 0.6), 20)
    for k in range(6):
        slab(c, 1.0 + k * 1.3, 2.0 + k * 1.3, by1 - 6.0, by1 - 5.2, top, top + 0.8, white)
    slab(c, -2.0, 1.0, by0 + 5.0, by0 + 9.0, top, top + 2.8, conc)
    return c


BUILD = {"raghavan_bungalow": raghavan_bungalow, "dev_office": dev_office}


def export(coll):
    obs = [o for o in coll.objects if o.type == 'MESH']
    bpy.ops.object.select_all(action='DESELECT')
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.join()
    ob = bpy.context.object
    ob.name = coll.name
    path = os.path.join(OUT, coll.name + ".glb")
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format='GLB', export_apply=True)
    print("PLACES %s %.1f KB, %d polys" % (coll.name, os.path.getsize(path) / 1024, len(ob.data.polygons)))
    return ob


def preview(out_dir, obs):
    os.makedirs(out_dir, exist_ok=True)
    sc = bpy.context.scene
    engines = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties['engine'].enum_items]
    sc.render.engine = 'BLENDER_EEVEE_NEXT' if 'BLENDER_EEVEE_NEXT' in engines else 'BLENDER_EEVEE'
    sc.render.resolution_x, sc.render.resolution_y = 1280, 720
    sc.view_settings.view_transform = 'Standard'
    at = {"raghavan_bungalow": 0.0, "dev_office": 60.0}
    for ob in obs:
        ob.location = (at[ob.name], 0, 0)
    bpy.ops.mesh.primitive_plane_add(size=200, location=(30, 0, -0.01))
    bpy.context.object.data.materials.append(mat("ground_prev", (0.45, 0.4, 0.33), 0.95))
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", 'SUN'))
    sun.data.energy = 3.4
    sun.rotation_euler = (0.9, 0.2, 0.6)
    sc.collection.objects.link(sun)
    world = bpy.data.worlds.new("W")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.6, 0.72, 0.85, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.5
    sc.world = world
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.lens = 26
    for name, loc, look in (("raghavan_bungalow", (14.0, -30.0, 6.0), (0.0, 0.0, 2.5)),
                            ("raghavan_bungalow_gate", (2.0, -19.0, 1.7), (3.0, -6.0, 1.6)),
                            ("dev_office", (78.0, -45.0, 8.0), (60.0, 0.0, 9.0))):
        if not any(name.startswith(o.name) for o in obs):
            continue
        cam.location = loc
        cam.rotation_euler = (Vector(look) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = os.path.join(out_dir, name + ".jpg")
        sc.render.image_settings.file_format = 'JPEG'
        bpy.ops.render.render(write_still=True)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    bpy.ops.wm.read_factory_settings(use_empty=True)
    only = args[args.index("--only") + 1].split(",") if "--only" in args else list(BUILD)
    obs = [export(fn()) for name, fn in BUILD.items() if name in only]
    if "--preview" in args:
        preview(os.path.abspath(args[args.index("--preview") + 1]), obs)


main()
