"""
A Tamil Nadu goods lorry (our own design: a made-up maker and transport company, no badges copied), the kind that
fills the Coimbatore bypass: a 6-wheeler, 9.0 m long, 2.5 m wide, 3.6 m to the top of its crown.
  The cab: forward control, a broad rounded front, a split windscreen, round headlamps in black bezels, chrome grille
  bars, a steel bumper in black and yellow hazard stripes, mirrors on long arms, two steps to the door.
  The crown: the body's front wall carried forward over the cab roof, its slanted face painted (a red panel, a flower
  medallion, the transport's name), marker lamps along its edge.
  The body: wooden sides painted in bands with flower roundels at the ends, steel posts, a blue tarpaulin roped over
  the load; the tailgate yellow with HORN OK PLEASE and USE DIPPER AT NIGHT; a yellow commercial plate.
  Underneath: the frame, a fuel tank and battery box, dual rear wheels with mudguards and flaps, the spare.
+X the nose, +Y the lorry's left, Z up (as tools/fleet.py: the game turns it). The cab wears "Paint" (traffic
recolours it: fleet.gd LORRY_PAINT); lamps by name for traffic (Indicator_L/R_*, Brake_*), "Headlight"/"TailBar".

    Blender -b --factory-startup --python tools/heavy/lorry_tn.py -- --preview build/heavy/lorry.png
    Blender -b --factory-startup --python tools/heavy/lorry_tn.py -- --export godot/assets/vehicles/fleet_lorry.glb
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import fleet as F  # noqa: E402

L, W = 9.0, 2.5
FRONT, REAR = 4.55, -4.45
CAB_BACK = 2.62
FLOOR = 1.22                  # the body's deck
SIDE_TOP = 2.95
CROWN_TOP = 3.6
R = 0.52                      # 10.00-20 tyres: about 1.04 m across
X_FRONT_AXLE, X_REAR_AXLE = 3.72, -1.55
FONT = "/System/Library/Fonts/Supplemental/Arial Black.ttf"
NAME = "SRI KAVERI ROADWAYS"
PLATE = "TN 38 BR 4471"


# ----------------------------------------------------------------------------- painted textures (numpy)
def image(name, w, h, rgba):
    img = bpy.data.images.new(name, w, h, alpha=False)
    img.pixels.foreach_set(np.flipud(rgba).astype(np.float32).ravel())
    img.pack()
    return img


def tex_mat(name, img, rough=0.55, coat=0.3, emit=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    p = nt.nodes["Principled BSDF"]
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = img
    nt.links.new(t.outputs["Color"], p.inputs["Base Color"])
    p.inputs["Roughness"].default_value = rough
    for nm in ("Coat Weight", "Clearcoat"):
        if nm in p.inputs:
            p.inputs[nm].default_value = coat
    if emit:
        for nm in ("Emission Color", "Emission"):
            if nm in p.inputs:
                nt.links.new(t.outputs["Color"], p.inputs[nm])
        p.inputs["Emission Strength"].default_value = emit
    return m


def _canvas(w, h, col):
    a = np.zeros((h, w, 4), np.float32)
    a[..., :3] = col
    a[..., 3] = 1.0
    return a


def _flower(a, cx, cy, r, petals, c_petal, c_mid, c_ring=None):
    """A painted flower roundel: petals round a centre, a ring outside (the lorry painters' favourite)."""
    h, w = a.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w]
    dx, dy = xx - cx, yy - cy
    rr = np.hypot(dx, dy)
    th = np.arctan2(dy, dx)
    pet = rr < r * (0.55 + 0.4 * np.abs(np.cos(th * petals / 2.0)))
    a[pet, :3] = c_petal
    inner = rr < r * (0.32 + 0.12 * np.abs(np.cos(th * petals / 2.0 + 0.5)))
    a[inner, :3] = np.array(c_petal) * 0.6 + np.array(c_mid) * 0.4
    a[rr < r * 0.2, :3] = c_mid
    if c_ring is not None:
        a[(rr > r * 1.0) & (rr < r * 1.08), :3] = c_ring
        dots = (rr > r * 1.14) & (rr < r * 1.24) & (np.cos(th * 24) > 0.6)
        a[dots, :3] = c_ring


def _border(a, t, col):
    a[:t, :, :3] = col
    a[-t:, :, :3] = col
    a[:, :t, :3] = col
    a[:, -t:, :3] = col


def _stripes(a, x0, x1, y0, y1, c1, c2, period, slant=1.0):
    h, w = a.shape[:2]
    yy, xx = np.mgrid[y0:y1, x0:x1]
    band = ((xx + slant * yy) // period) % 2 == 0
    a[y0:y1, x0:x1, :3] = np.where(band[..., None], c1, c2)


RED, YEL, GRN, BLU, WHT, BLK, ORG = (0.72, 0.05, 0.04), (0.98, 0.72, 0.05), (0.05, 0.45, 0.15), (0.04, 0.16, 0.5), \
    (0.95, 0.94, 0.9), (0.02, 0.02, 0.02), (0.95, 0.4, 0.04)


def textures():
    T = {}
    # the crown's face: red, a yellow and green border, a big flower in the middle (the name goes on as lettering)
    a = _canvas(1024, 256, RED)
    _border(a, 14, YEL)
    a[14:22, 14:-14, :3] = GRN
    a[-22:-14, 14:-14, :3] = GRN
    for cx in (110, 914):
        _flower(a, cx, 128, 70, 8, YEL, GRN, WHT)
    T["crown"] = tex_mat("LorryCrown", image("lorry_crown", 1024, 256, a), coat=0.6)
    # the body's sides: blue planks, bands of yellow and red, a roundel at each end, painted chevrons low down
    a = _canvas(2048, 512, BLU)
    for y in range(0, 512, 64):
        a[y:y + 3, :, :3] = (0.02, 0.08, 0.28)              # (the planks' seams)
    a[60:84, :, :3] = YEL
    a[84:92, :, :3] = RED
    a[420:428, :, :3] = RED
    a[428:452, :, :3] = YEL
    _stripes(a, 0, 2048, 460, 512, RED, WHT, 40)
    for cx in (170, 1878):
        _flower(a, cx, 250, 120, 12, ORG, YEL, WHT)
    for cx in range(420, 1700, 210):
        _flower(a, cx, 250, 46, 6, WHT, RED)
    T["side"] = tex_mat("LorryWood", image("lorry_side", 2048, 512, a), rough=0.7, coat=0.15)
    # the tailgate: yellow, a red border, a lotus up top, black and white checks along the bottom
    a = _canvas(1024, 512, YEL)
    _border(a, 18, RED)
    _flower(a, 512, 130, 80, 10, RED, GRN, BLU)
    h = a.shape[0]
    yy, xx = np.mgrid[440:494, 18:1006]
    chk = ((xx // 27) + (yy // 27)) % 2 == 0
    a[440:494, 18:1006, :3] = np.where(chk[..., None], BLK, WHT)
    T["rear"] = tex_mat("LorryTail", image("lorry_rear", 1024, 512, a), coat=0.4)
    # the bumper and the under-run bar: hazard stripes
    a = _canvas(512, 64, BLK)
    _stripes(a, 0, 512, 0, 64, YEL, BLK, 32)
    T["hazard"] = tex_mat("Hazard", image("lorry_hazard", 512, 64, a), rough=0.5, coat=0.3)
    a = _canvas(512, 64, RED)
    _stripes(a, 0, 512, 0, 64, WHT, RED, 32)
    T["underrun"] = tex_mat("UnderRun", image("lorry_underrun", 512, 64, a), rough=0.4, coat=0.3, emit=0.0)
    # under the windscreen: a painted band of chevrons
    a = _canvas(1024, 96, GRN)
    _stripes(a, 0, 1024, 12, 84, RED, YEL, 36, slant=-1.0)
    a[:12, :, :3] = WHT
    a[84:, :, :3] = WHT
    T["band"] = tex_mat("CabBand", image("lorry_band", 1024, 96, a), coat=0.6)
    return T


def picture(name, centre, w, h, mat, normal):
    """A flat painted panel facing `normal` (±X or ±Y), its image the right way up and round as seen."""
    x, y, z = centre
    nx, ny = normal
    if nx:
        s = nx
        verts = [(x, y - s * w / 2, z - h / 2), (x, y + s * w / 2, z - h / 2), (x, y + s * w / 2, z + h / 2), (x, y - s * w / 2, z + h / 2)]
    else:
        s = -ny
        verts = [(x - s * w / 2, y, z - h / 2), (x + s * w / 2, y, z - h / 2), (x + s * w / 2, y, z + h / 2), (x - s * w / 2, y, z + h / 2)]
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], [(0, 1, 2, 3)])
    me.update()
    if me.polygons[0].normal.dot(Vector((nx, ny, 0))) < 0:
        me.from_pydata([], [], [])
        me = bpy.data.meshes.new(name)
        me.from_pydata(verts, [], [(3, 2, 1, 0)])
        me.update()
        uvs = [(0, 1), (1, 1), (1, 0), (0, 0)]
    else:
        uvs = [(0, 0), (1, 0), (1, 1), (0, 1)]
    uv = me.uv_layers.new()
    for li, (u, v) in zip(me.polygons[0].loop_indices, uvs):
        uv.data[li].uv = (u, v)
    o = F.link(bpy.data.objects.new(name, me))
    o.data.materials.append(mat)
    return o


def lettering(t, loc, rot, size, mat, width=None):
    f = bpy.data.fonts.load(FONT, check_existing=True)
    cu = bpy.data.curves.new(t[:12], 'FONT')
    cu.body = t
    cu.font = f
    cu.size = size
    cu.align_x = 'CENTER'
    cu.align_y = 'CENTER'
    cu.extrude = 0.003
    o = F.link(bpy.data.objects.new("Letters", cu))
    o.location = loc
    o.rotation_euler = rot
    o.data.materials.append(mat)
    bpy.context.view_layer.update()
    if width and o.dimensions.x > width:
        k = width / o.dimensions.x
        o.scale = (k, k, k)
    bpy.ops.object.select_all(action='DESELECT')
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.convert(target='MESH')
    return o


def prism(name, prof_xz, y0, y1, mat):
    """A shape drawn side-on (x, z points, anticlockwise) and carried across from y0 to y1."""
    import bmesh
    bm = bmesh.new()
    a = [bm.verts.new((x, y0, z)) for x, z in prof_xz]
    b = [bm.verts.new((x, y1, z)) for x, z in prof_xz]
    n = len(prof_xz)
    bm.faces.new(list(reversed(a)))
    bm.faces.new(b)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((a[i], a[j], b[j], b[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = F.link(bpy.data.objects.new(name, me))
    o.data.materials.append(mat)
    bev = o.modifiers.new("Bevel", 'BEVEL')
    bev.width = 0.025
    bev.segments = 2
    return o


# ----------------------------------------------------------------------------- the lorry
def mats():
    M = F.mats((0.92, 0.45, 0.04))                     # the cab's paint: orange (traffic recolours "Paint")
    M["head"] = F.make_mat("Headlight", (0.9, 0.9, 0.92), rough=0.08, emission=(1, 0.97, 0.9), strength=2.0)
    M["tailbar"] = F.make_mat("TailBar", (0.55, 0.02, 0.02), rough=0.15, emission=(1, 0.03, 0.01), strength=1.0)
    M["ind"] = F.make_mat("Indicator", (0.95, 0.45, 0.02), rough=0.2, emission=(1, 0.45, 0.0), strength=0.3)
    M["tarp"] = F.make_mat("Tarpaulin", (0.03, 0.18, 0.5), rough=0.75)
    M["rope"] = F.make_mat("Rope", (0.55, 0.45, 0.3), rough=0.9)
    M["frame"] = F.make_mat("Frame", (0.03, 0.03, 0.035), rough=0.7)
    M["steelbody"] = F.make_mat("BodySteel", (0.12, 0.13, 0.14), metallic=0.6, rough=0.5)
    M["yplate"] = F.make_mat("PlateYellow", (0.95, 0.78, 0.08), rough=0.45)
    M["ink"] = F.make_mat("PlateInk", (0.02, 0.02, 0.02), rough=0.5)
    M["redpaint"] = F.make_mat("LetterRed", (0.75, 0.04, 0.03), rough=0.4, coat=0.5)
    M["whitepaint"] = F.make_mat("LetterWhite", (0.96, 0.95, 0.9), rough=0.4, coat=0.5)
    M["mudflap"] = F.make_mat("Mudflap", (0.02, 0.02, 0.02), rough=0.85)
    M["reflector"] = F.make_mat("Reflector", (0.85, 0.05, 0.03), rough=0.1, coat=1.0)
    M["fuel"] = F.make_mat("FuelTank", (0.7, 0.71, 0.72), metallic=1.0, rough=0.3)
    M["tassel"] = F.make_mat("Tassel", (0.01, 0.01, 0.01), rough=0.9)
    return M


def cab(M, T):
    # the cab: a broad, rounded box (lofted), the front a little laid back at the top
    keys = [(CAB_BACK, 1.2, 0.95, 2.93, 0), (CAB_BACK + 0.3, 1.23, 0.93, 2.97, 0), (FRONT - 0.35, 1.23, 0.93, 2.97, 0),
            (FRONT - 0.08, 1.2, 0.95, 2.9, 0), (FRONT, 1.13, 1.0, 2.82, 0)]
    shell = F.loft("Cab", keys, M["paint"], n_top=9.0, n_bot=12.0, segs=48, steps=2, sub=1)
    arch = F.cyl("ArchCut", (X_FRONT_AXLE, 0, R), R + 0.1, W + 0.4, bpy.data.materials.new("Cutter"), rot=(math.pi / 2, 0, 0), verts=40)
    mod = shell.modifiers.new("Arch", 'BOOLEAN')
    mod.operation = 'DIFFERENCE'
    mod.object = arch
    mod.solver = 'EXACT'
    bpy.context.view_layer.objects.active = shell
    bpy.ops.object.modifier_apply(modifier="Subsurf")
    bpy.ops.object.modifier_apply(modifier="Arch")
    bpy.data.objects.remove(arch, do_unlink=True)
    F.smooth(shell)
    xf = FRONT + 0.012
    # the windscreen: two panes, a pillar between, black rubber round them; wipers resting at the bottom
    for s in (1, -1):
        F.box("Glass", (xf, s * 0.5, 2.33), (0.02, 0.92, 0.74), M["glass"], bev=0.01, rot=(0, math.radians(-4), 0))
        F.box("Wiper", (xf + 0.03, s * 0.5, 1.99), (0.02, 0.62, 0.02), M["black"], bev=0, rot=(math.radians(s * 12), 0, 0))
    F.box("Rubber", (xf - 0.004, 0, 2.33), (0.02, 0.06, 0.8), M["black"], bev=0)
    F.box("Rubber", (xf - 0.004, 0, 2.72), (0.02, 1.98, 0.05), M["black"], bev=0)
    F.box("Rubber", (xf - 0.004, 0, 1.94), (0.02, 1.98, 0.05), M["black"], bev=0)
    picture("CabBand", (xf + 0.004, 0, 1.79), 2.0, 0.2, T["band"], (1, 0))
    # the grille: chrome bars between the lamps; the headlamps round in black square bezels; indicators above
    for k in range(5):
        F.box("GrilleBar", (xf + 0.01, 0, 1.18 + k * 0.09), (0.03, 1.1, 0.035), M["chrome"], bev=0.008)
    F.box("GrilleBack", (xf - 0.01, 0, 1.36), (0.02, 1.14, 0.44), M["black"], bev=0)
    for s in (1, -1):
        y = s * 0.86
        F.box("Bezel", (xf + 0.01, y, 1.34), (0.04, 0.34, 0.3), M["black"], bev=0.02)
        F.cyl("Headlight", (xf + 0.035, y, 1.34), 0.115, 0.03, M["head"], rot=(0, math.pi / 2, 0), verts=28)
        F.cyl("HeadRing", (xf + 0.03, y, 1.34), 0.13, 0.02, M["chrome"], rot=(0, math.pi / 2, 0), verts=28)
        F.box("Indicator_%s_F" % ("L" if s > 0 else "R"), (xf + 0.02, s * 0.86, 1.56), (0.03, 0.2, 0.07), M["ind"], bev=0.01)
        # the side window and the door's seams; a handle; two steps under the door
        F.box("Glass", (3.6, s * 1.232, 2.36), (0.95, 0.02, 0.6), M["glass"], bev=0.01)
        F.box("Rubber", (3.6, s * 1.228, 2.36), (1.0, 0.02, 0.66), M["black"], bev=0)
        for xx in (3.0, 4.18):
            F.box("Seam", (xx, s * 1.236, 1.85), (0.012, 0.01, 1.7), M["black"], bev=0)
        F.box("Handle", (3.15, s * 1.25, 1.95), (0.16, 0.03, 0.04), M["chrome"], bev=0.01)
        for zz, dx in ((0.82, 0.0), (0.5, 0.0)):
            F.box("Step", (3.55 + dx, s * 1.18, zz), (0.42, 0.18, 0.04), M["chrome"], bev=0.005)
        F.box("StepHanger", (3.55, s * 1.2, 0.66), (0.04, 0.04, 0.36), M["black"], bev=0)
        # mirrors on long arms
        F.beam("MirrorArm", (FRONT - 0.15, s * 1.2, 2.55), (FRONT - 0.05, s * 1.55, 2.5), 0.025, 0.025, M["black"])
        F.beam("MirrorArm", (FRONT - 0.15, s * 1.2, 2.05), (FRONT - 0.05, s * 1.55, 2.1), 0.025, 0.025, M["black"])
        F.box("Mirror", (FRONT - 0.05, s * 1.56, 2.3), (0.05, 0.2, 0.42), M["black"], bev=0.02)
        F.box("MirrorGlass", (FRONT - 0.08, s * 1.56, 2.3), (0.01, 0.17, 0.38), M["chrome"], bev=0)
        # the front wheel's arch lip
        F.lathe("ArchLip", [(R + 0.08, s * 1.16), (R + 0.12, s * 1.26), (R + 0.16, s * 1.26)], M["black"], 32,
                arc=(-math.pi / 2, math.pi / 2)).location = (X_FRONT_AXLE, 0, R)
    # the bumper: steel, in hazard stripes; tow hooks; tassels from its corners
    F.box("Bumper", (FRONT + 0.06, 0, 0.84), (0.14, 2.46, 0.26), M["steelbody"], bev=0.02)
    picture("BumperPaint", (FRONT + 0.135, 0, 0.84), 2.4, 0.22, T["hazard"], (1, 0))
    for s in (1, -1):
        F.box("TowHook", (FRONT + 0.15, s * 0.45, 0.66), (0.1, 0.06, 0.12), M["redpaint"], bev=0.01)
        for k in range(3):
            F.cyl("Tassel", (FRONT + 0.12, s * (1.12 - k * 0.04), 0.58), 0.012, 0.32, M["tassel"], verts=6)
    F.box("PlateF", (FRONT + 0.14, 0, 1.03), (0.01, 0.52, 0.12), M["yplate"], bev=0)
    lettering(PLATE, (FRONT + 0.147, 0, 1.03), (math.pi / 2, 0, math.pi / 2), 0.075, M["ink"], width=0.48)


def crown(M, T):
    # the body's front wall carried forward over the cab: its face slanting up and out, painted, lamps on its edge
    prof = [(CAB_BACK - 0.12, SIDE_TOP + 0.05), (FRONT - 0.1, SIDE_TOP + 0.05), (FRONT + 0.12, CROWN_TOP), (CAB_BACK - 0.12, CROWN_TOP)]
    prism("Crown", prof, -W / 2, W / 2, M["paint"])
    # the painted face on the slant
    a = Vector((FRONT - 0.1, 0, SIDE_TOP + 0.05))
    b = Vector((FRONT + 0.12, 0, CROWN_TOP))
    mid = (a + b) / 2
    ang = math.atan2(b.x - a.x, b.z - a.z)
    p = picture("CrownFace", (0, 0, 0), W - 0.12, (b - a).length - 0.06, T["crown"], (1, 0))
    p.location = (mid.x + 0.01, 0, mid.z)
    p.rotation_euler = (0, ang, 0)                      # (leaning out at the top, facing forward and a little down)
    lt = lettering(NAME, (0, 0, 0), (math.pi / 2, 0, math.pi / 2), 0.17, M["whitepaint"], width=1.45)
    bpy.context.view_layer.update()
    lt.matrix_world = Matrix.Rotation(ang, 4, 'Y') @ lt.matrix_world
    lt.location = (mid.x + 0.025, 0, mid.z)
    for k in range(7):
        F.cyl("MarkerLamp", (FRONT + 0.13, -1.05 + k * 0.35, CROWN_TOP + 0.03), 0.035, 0.05, M["ind"], verts=12)


def body(M, T):
    deck_x0, deck_x1 = REAR, CAB_BACK - 0.12
    ln = deck_x1 - deck_x0
    cx = (deck_x0 + deck_x1) / 2
    F.box("Deck", (cx, 0, FLOOR - 0.06), (ln, W, 0.12), M["steelbody"], bev=0.01)
    hs = SIDE_TOP - FLOOR
    for s in (1, -1):
        F.box("SideBoard", (cx, s * (W / 2 - 0.03), FLOOR + hs / 2), (ln, 0.05, hs), M["steelbody"], bev=0.01)
        picture("SidePaint", (cx, s * (W / 2 + 0.002), FLOOR + hs / 2), ln - 0.04, hs - 0.04, T["side"], (0, s))
        F.box("TopRail", (cx, s * (W / 2 - 0.02), SIDE_TOP + 0.02), (ln, 0.08, 0.06), M["steelbody"], bev=0.01)
        F.box("Rubbing", (cx, s * (W / 2 + 0.01), FLOOR - 0.1), (ln, 0.06, 0.12), M["steelbody"], bev=0.01)
        for k in range(6):
            x = deck_x0 + 0.05 + k * (ln - 0.1) / 5
            F.box("Post", (x, s * (W / 2 + 0.012), FLOOR + hs / 2), (0.07, 0.03, hs + 0.04), M["steelbody"], bev=0.005)
        for k in range(5):                                      # the tarpaulin's ropes, from its edge down to hooks
            x = deck_x0 + 0.5 + k * (ln - 1.0) / 4
            F.beam("Rope", (x, s * (W / 2 - 0.02), SIDE_TOP + 0.12), (x + 0.12, s * (W / 2 + 0.03), FLOOR - 0.12), 0.015, 0.015, M["rope"])
            F.box("RopeHook", (x + 0.12, s * (W / 2 + 0.03), FLOOR - 0.12), (0.04, 0.03, 0.05), M["frame"], bev=0)
    F.box("FrontWall", (deck_x1 - 0.03, 0, (FLOOR + SIDE_TOP) / 2), (0.06, W, SIDE_TOP - FLOOR), M["steelbody"], bev=0.01)
    # the tailgate
    tg = 1.45
    F.box("Tailgate", (deck_x0 + 0.03, 0, FLOOR + tg / 2), (0.06, W, tg), M["steelbody"], bev=0.01)
    picture("TailPaint", (deck_x0 - 0.002, 0, FLOOR + tg / 2), W - 0.08, tg - 0.06, T["rear"], (-1, 0))
    lettering("HORN OK PLEASE", (deck_x0 - 0.008, 0, FLOOR + 0.62), (math.pi / 2, 0, -math.pi / 2), 0.2, M["redpaint"], width=2.1)
    lettering("USE DIPPER AT NIGHT", (deck_x0 - 0.008, 0, FLOOR + 0.34), (math.pi / 2, 0, -math.pi / 2), 0.09, M["ink"], width=1.4)
    for s in (1, -1):
        for z in (FLOOR + 0.25, FLOOR + tg - 0.25):
            F.box("Hinge", (deck_x0 - 0.01, s * 1.08, z), (0.03, 0.12, 0.06), M["frame"], bev=0)
    F.box("RearPost", (deck_x0 + 0.02, 0, (FLOOR + tg + SIDE_TOP) / 2 + 0.1), (0.06, 0.08, SIDE_TOP - FLOOR - tg + 0.3), M["steelbody"], bev=0)
    # the load under a blue tarpaulin, roped
    # (draped: over the sides' tops, down over the open space above the tailgate at the back, against the front wall)
    tarp = F.loft("Tarpaulin", [(deck_x0 - 0.04, 1.16, FLOOR + tg - 0.12, SIDE_TOP - 0.05, 0), (deck_x0 + 0.3, 1.27, SIDE_TOP - 0.35, SIDE_TOP + 0.5, 0),
                                (deck_x1 - 0.5, 1.27, SIDE_TOP - 0.35, SIDE_TOP + 0.6, 0), (deck_x1 - 0.06, 1.2, SIDE_TOP - 0.35, SIDE_TOP + 0.4, 0)],
                  M["tarp"], n_top=2.4, n_bot=8.0, segs=40, steps=3, sub=1)
    for k in range(5):                                          # ropes over it, following its curve
        x = deck_x0 + 0.5 + k * (ln - 1.0) / 4
        hump = 0.5 + 0.1 * min(1.0, (x - deck_x0) / 1.5)
        pts = [(y, SIDE_TOP + 0.12 + (hump - 0.06) * (1.0 - (abs(y) / 1.27) ** 2.4) ** (1 / 2.4)) for y in np.linspace(-1.25, 1.25, 13)]
        for (ya, za), (yb, zb) in zip(pts, pts[1:]):
            F.beam("TarpRope", (x, ya, za + 0.01), (x, yb, zb + 0.01), 0.022, 0.022, M["rope"])


def underneath(M):
    # the frame
    for s in (1, -1):
        F.box("Rail", (0.0, s * 0.45, 0.88), (8.7, 0.1, 0.26), M["frame"], bev=0.005)
    for x in (-4.1, -2.6, -0.6, 1.2, 2.8, 4.2):
        F.box("Cross", (x, 0, 0.9), (0.1, 0.9, 0.18), M["frame"], bev=0)
    # fuel tank (left), battery box (right), the exhaust, the spare under the back
    F.cyl("FuelTank", (2.0, 0.92, 0.72), 0.27, 0.95, M["fuel"], rot=(0, math.pi / 2, 0), verts=24)
    for xx in (1.6, 2.4):
        F.box("TankStrap", (xx, 0.92, 0.72), (0.04, 0.58, 0.58), M["frame"], bev=0)
    F.box("BatteryBox", (2.0, -0.92, 0.78), (0.6, 0.45, 0.4), M["frame"], bev=0.01)
    F.cyl("Exhaust", (1.0, -0.8, 0.55), 0.06, 1.6, M["steelbody"], rot=(0, math.pi / 2, 0), verts=12)
    spare = F.wheel("Spare", (-3.6, 0, 0.6), R, 0.26, M, True, hub_cap=True)
    spare.rotation_euler = (math.pi / 2, 0, 0)
    spare.name = "SpareWheel"
    # rear mudguards, flaps with red reflectors; the under-run bar, the tail lamps, the plate
    for s in (1, -1):
        F.lathe("Mudguard", [(R + 0.1, s * 0.52), (R + 0.12, s * 1.22), (R + 0.06, s * 1.24)], M["mudflap"], 32,
                arc=(-math.pi / 2, math.pi / 2)).location = (X_REAR_AXLE, 0, R)
        F.box("Mudflap", (X_REAR_AXLE - 0.72, s * 0.92, 0.42), (0.02, 0.5, 0.55), M["mudflap"], bev=0)
        F.cyl("Reflector", (X_REAR_AXLE - 0.735, s * 0.92, 0.5), 0.06, 0.01, M["reflector"], rot=(0, math.pi / 2, 0), verts=16)
        F.box("Mudflap", (REAR + 0.1, s * 0.92, 0.48), (0.02, 0.5, 0.5), M["mudflap"], bev=0)
        F.box("TailLamp", (REAR - 0.02, s * 1.05, FLOOR - 0.2), (0.06, 0.28, 0.14), M["black"], bev=0.01)
        F.box("TailBar", (REAR - 0.055, s * 1.12, FLOOR - 0.2), (0.012, 0.1, 0.1), M["tailbar"], bev=0)
        F.box("Brake_%s" % ("L" if s > 0 else "R"), (REAR - 0.055, s * 1.0, FLOOR - 0.2), (0.012, 0.1, 0.1), M["tailbar"], bev=0)
        F.box("Indicator_%s_R" % ("L" if s > 0 else "R"), (REAR - 0.055, s * 1.05, FLOOR - 0.31), (0.012, 0.22, 0.05), M["ind"], bev=0)
    F.box("UnderRun", (REAR + 0.05, 0, 0.55), (0.12, 2.3, 0.14), M["steelbody"], bev=0.01)
    picture("UnderRunPaint", (REAR - 0.012, 0, 0.55), 2.28, 0.12, F_T["underrun"], (-1, 0))
    F.box("PlateR", (REAR - 0.02, 0, 0.82), (0.01, 0.52, 0.12), M["yplate"], bev=0)
    lettering(PLATE, (REAR - 0.027, 0, 0.82), (math.pi / 2, 0, -math.pi / 2), 0.075, M["ink"], width=0.48)


def wheels(M):
    F.wheel("Wheel_FL", (X_FRONT_AXLE, 1.07, R), R, 0.28, M, True, hub_cap=True)
    F.wheel("Wheel_FR", (X_FRONT_AXLE, -1.07, R), R, 0.28, M, False, hub_cap=True)
    for s, side in ((1, "L"), (-1, "R")):                          # dual rear wheels: an inner and an outer
        F.wheel("Wheel_R" + side, (X_REAR_AXLE, s * 1.06, R), R, 0.26, M, s > 0, hub_cap=True)
        F.wheel("Wheel_R%sInner" % side, (X_REAR_AXLE, s * 0.76, R), R, 0.26, M, s > 0, hub_cap=False)
    F.cyl("RearAxle", (X_REAR_AXLE, 0, R), 0.09, 1.6, M["frame"], rot=(math.pi / 2, 0, 0), verts=12)
    F.box("Diff", (X_REAR_AXLE, 0, R), (0.42, 0.42, 0.38), M["frame"], bev=0.05)


F_T = {}


def build():
    M = mats()
    T = textures()
    F_T.update(T)
    cab(M, T)
    crown(M, T)
    body(M, T)
    underneath(M)
    wheels(M)


def preview(out):
    F.reset()
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.samples = 32
    sc.cycles.use_denoising = True
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = 'METAL'
        prefs.get_devices()
        for d in prefs.devices:
            d.use = True
        sc.cycles.device = 'GPU'
    except Exception:
        pass
    sc.render.resolution_x, sc.render.resolution_y = 1280, 720
    sc.view_settings.view_transform = 'AgX'
    sc.view_settings.exposure = -0.2
    sc.world = bpy.data.worlds.new("Sky")
    sc.world.use_nodes = True
    sky = sc.world.node_tree.nodes.new("ShaderNodeTexSky")
    sky.sky_type = 'MULTIPLE_SCATTERING'
    sky.sun_elevation = math.radians(40)
    sky.sun_rotation = math.radians(-35)
    sc.world.node_tree.links.new(sky.outputs[0], sc.world.node_tree.nodes["Background"].inputs[0])
    sc.world.node_tree.nodes["Background"].inputs[1].default_value = 0.12
    F.box("Ground", (0, 0, -0.06), (300, 300, 0.1), F.make_mat("Dry Field", (0.42, 0.33, 0.2), rough=0.95), bev=0)
    F.box("Road", (0, 3.0, -0.01), (300, 9.0, 0.02), F.make_mat("Asphalt", (0.05, 0.05, 0.055), rough=0.85), bev=0)
    build()
    F.box("Person", (FRONT + 1.2, 2.3, 0.85), (0.3, 0.45, 1.7), F.make_mat("Scale", (0.3, 0.3, 0.35), rough=0.8), bev=0.08)  # (a person, for size)
    cams = {"front": ((13, 6.5, 2.2), (0, 0.2, 1.7), 45), "side": ((-1, 15, 2.2), (-0.3, 0, 1.6), 32),
            "rear": ((-13, -6.0, 2.6), (0, 0, 1.6), 45)}
    for name, (loc, tgt, lens) in cams.items():
        cam = F.link(bpy.data.objects.new("Cam" + name, bpy.data.cameras.new("Cam" + name)))
        cam.location = loc
        cam.data.lens = lens
        cam.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
        sc.camera = cam
        sc.render.filepath = out.replace(".png", "_%s.png" % name)
        bpy.ops.render.render(write_still=True)
        print("SHOT", name, flush=True)


def export(out):
    F.reset()
    build()
    for o in list(bpy.data.objects):                      # (modifiers applied; parts kept apart: fleet.gd merges them)
        if o.type == 'MESH':
            bpy.context.view_layer.objects.active = o
            for m in list(o.modifiers):
                try:
                    bpy.ops.object.modifier_apply(modifier=m.name)
                except RuntimeError:
                    o.modifiers.remove(m)
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_yup=True, export_apply=True,
                              export_image_format='JPEG')
    print("LORRY exported %s (%.1f MB)" % (out, os.path.getsize(out) / 1e6), flush=True)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "--preview" in args:
        out = os.path.abspath(args[args.index("--preview") + 1])
        os.makedirs(os.path.dirname(out), exist_ok=True)
        preview(out)
    if "--export" in args:
        export(os.path.abspath(args[args.index("--export") + 1]))
