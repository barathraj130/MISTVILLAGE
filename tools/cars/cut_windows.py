"""
The painted-on windows of the AI-made traffic (tools/heavy, tools/cars/ai_finish.py) cut out as real panes, so the
people inside can be seen (the user, 2026-12-25: "npc vehicles are driving without driver"). TRELLIS paints a window
on a closed shell. Each window's outline, read off straight side and front pictures (WINDOWS), cuts the shell along
its edges; what's inside the outline becomes the material "Glass", which drive/fleet.gd draws see-through, and
the shell's own inner skin behind it goes.

    Blender -b --factory-startup --python tools/cars/cut_windows.py -- SRC_DIR OUT_DIR NAME [NAME ...]
        (fleet_NAME.glb as cut_wheels.py left it; the whole ones are kept in build/fleet_whole)
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree


def box(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


# name: {"side" / "front" / "back": (picture width, height, [outline, ...])}: pixels in a picture that just holds the
# vehicle, seen square on (side: its nose to the right; front and back: as seen). "left": only that side, else both.
WINDOWS = {
    "hatchback": {
        "side": (1500, 595, [[(330, 45), (525, 38), (535, 80), (543, 170), (330, 155)],
                             [(248, 92), (262, 65), (290, 52), (308, 50), (308, 150), (285, 145), (262, 128)],
                             [(628, 40), (740, 40), (800, 55), (880, 95), (965, 132), (962, 206), (665, 183)]]),
        "front": (750, 600, [[(150, 42), (600, 42), (628, 172), (612, 197), (145, 197), (130, 172)]]),
        "back": (750, 600, [[(155, 57), (595, 57), (608, 147), (135, 147)]])},
    "hatch2": {
        "side": (1500, 577, [[(388, 46), (588, 38), (592, 163), (388, 143)],
                             [(300, 88), (318, 66), (345, 58), (378, 52), (378, 140), (350, 135), (318, 118)],
                             [(648, 40), (745, 42), (850, 65), (950, 108), (945, 183), (668, 166)]]),
        "front": (750, 600, [[(162, 43), (592, 43), (612, 168), (145, 173)]]),
        "back": (750, 600, [[(195, 71), (553, 78), (560, 145), (185, 141)]])},
    "minitruck": {
        "side": (1500, 480, [[(1068, 60), (1230, 55), (1285, 100), (1285, 160), (1062, 152)]]),
        "front": (500, 480, [[(105, 40), (395, 42), (412, 160), (95, 160)]])},
    "bus": {
        "side": (1500, 480, [box(163, 150, 398, 252), box(422, 150, 585, 260), box(607, 150, 790, 260), box(815, 150, 964, 260),
                             box(988, 150, 1182, 254), box(1242, 185, 1395, 285)]),
        "front": (500, 480, [[(90, 128), (243, 128), (243, 272), (80, 284)], [(258, 128), (415, 128), (418, 274), (258, 272)]])},
    "bus_private": {
        "side": (1500, 480, [box(530, 196, 648, 276), box(668, 196, 760, 276), box(778, 196, 868, 276), box(882, 196, 964, 276),
                             box(975, 196, 1060, 276), [(1130, 60), (1362, 60), (1395, 176), (1262, 176)]]),
        "front": (500, 480, [[(75, 120), (428, 120), (432, 265), (82, 283)]])},
    "lorry": {
        "side": (1500, 480, [box(1279, 152, 1402, 200)]),
        "front": (500, 480, [[(115, 150), (388, 150), (385, 206), (108, 208)]])},
    "tanker": {
        "side": (1500, 480, [[(1285, 103), (1400, 103), (1402, 175), (1280, 168)]]),
        "front": (500, 480, [[(75, 102), (390, 102), (393, 190), (72, 188)]])},
    # (its nose is to -Y, not +X as the fleet's: turned to be cut, then back; the patient's windows stay painted, frosted)
    "ambulance": {
        "side": (1500, 732, [[(978, 225), (1000, 207), (1110, 207), (1165, 262), (1205, 330), (1205, 383), (1090, 375), (1010, 345), (985, 300)]]),
        "front": (600, 732, [[(105, 203), (493, 203), (497, 350), (110, 355)]])},
}
VIEW = {"side": [("y", -1.0), ("y", 1.0)], "front": [("x", 1.0)], "back": [("x", -1.0)]}
src, out, *names = sys.argv[sys.argv.index("--") + 1:]


def cut(bm, poly, axis, sign, glass):
    """The skin facing `sign` along `axis` ('x' / 'y') cut along `poly` ((across, up) points); what's inside → glass."""
    a = 1 if axis == "x" else 0                               # (the axis across the picture)
    d = 0 if axis == "x" else 1
    lo = Vector((min(p[0] for p in poly), min(p[1] for p in poly)))
    hi = Vector((max(p[0] for p in poly), max(p[1] for p in poly)))
    c = Vector((sum(p[0] for p in poly) / len(poly), sum(p[1] for p in poly) / len(poly)))

    def near(f):
        us = [v.co[a] for v in f.verts]
        zs = [v.co.z for v in f.verts]
        return (max(us) > lo.x and min(us) < hi.x and max(zs) > lo.y and min(zs) < hi.y
                and (f.calc_center_median()[d] - mid[d]) * sign > 0.0)

    ps = []
    for i, p in enumerate(poly):
        q = poly[(i + 1) % len(poly)]
        n = Vector((q[1] - p[1], -(q[0] - p[0])))
        if n.dot(c - Vector(p)) > 0.0:                        # (outwards)
            n = -n
        no = Vector((0, 0, 0))
        no[a], no.z = n.x, n.y
        co = Vector((0, 0, 0))
        co[a], co.z = p[0], p[1]
        ps.append((co, no.normalized()))
    for co, no in ps:
        fs = [f for f in bm.faces if near(f)]
        geom = list({v for f in fs for v in f.verts}) + list({e for f in fs for e in f.edges}) + fs
        bmesh.ops.bisect_plane(bm, geom=geom, dist=0.0004, plane_co=co, plane_no=no)
    inside = [f for f in bm.faces if near(f) and all((f.calc_center_median() - co).dot(no) < 0.0 for co, no in ps)]
    bm.faces.index_update()
    tree = BVHTree.FromBMesh(bm)
    n, gone = 0, []
    way = Vector((0, 0, 0))
    way[d] = sign
    idx = {f.index for f in inside}
    for f in inside:
        m = f.calc_center_median()
        hit = tree.ray_cast(m + way * 0.004, way, 6.0)        # (something of the same window outside it: an inner skin)
        depth = (m[d] - mid[d]) * sign
        if hit[2] is not None and hit[2] in idx:
            gone.append(f)
        elif abs(f.normal[d]) < 0.12 or depth < 0.15:
            gone.append(f)
        else:
            f.material_index = glass
            f.smooth = True
            n += 1
    bmesh.ops.delete(bm, geom=gone, context='FACES')
    return n, len(gone)


for name in names:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    file = "%s.glb" % name if name == "ambulance" else "fleet_%s.glb" % name
    bpy.ops.import_scene.gltf(filepath=os.path.join(src, file))
    turn = Matrix.Rotation(math.pi / 2, 4, 'Z') if name == "ambulance" else Matrix()
    for o in bpy.data.objects:
        if o.parent is None:
            o.matrix_world = turn @ o.matrix_world
    bpy.context.view_layer.update()
    lo, hi = Vector((99, 99, 99)), Vector((-99, -99, -99))
    for o in bpy.data.objects:
        if o.type == 'MESH':
            for b in o.bound_box:
                w = o.matrix_world @ Vector(b)
                for i in range(3):
                    lo[i], hi[i] = min(lo[i], w[i]), max(hi[i], w[i])
    body = bpy.data.objects["Body"]
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.select_all(action='DESELECT')
    body.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    me = body.data
    g = bpy.data.materials.new("Glass")
    g.use_nodes = True
    p = g.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (0.05, 0.06, 0.07, 1)
    p.inputs["Roughness"].default_value = 0.05
    p.inputs["Metallic"].default_value = 0.0
    me.materials.append(g)
    glass = len(me.materials) - 1
    bm = bmesh.new()
    bm.from_mesh(me)
    mid = Vector((0.0, (lo.y + hi.y) / 2, 0.0))
    told = []
    for view, (w, h, polys) in WINDOWS[name].items():
        for axis, sign in VIEW[view]:
            for poly in polys:
                pts = []
                for px, py in poly:
                    z = hi.z - py / h * (hi.z - lo.z)
                    if view == "side":
                        u = lo.x + px / w * (hi.x - lo.x)
                    else:
                        u = lo.y + px / w * (hi.y - lo.y) if view == "front" else hi.y - px / w * (hi.y - lo.y)
                    pts.append((u, z))
                told.append(cut(bm, pts, axis, sign, glass))
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context='VERTS')
    bm.to_mesh(me)
    bm.free()
    for o in bpy.data.objects:
        if o.parent is None:
            o.matrix_world = turn.inverted() @ o.matrix_world
    path = os.path.join(out, file)
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', export_image_format='AUTO')
    print("WINDOWS %s: %s, %d tris, %d KB" % (name, told, len(me.polygons), os.path.getsize(path) // 1024))
