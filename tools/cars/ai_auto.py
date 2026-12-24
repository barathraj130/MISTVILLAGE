"""
The AI-made auto-rickshaw (Hugging Face: FLUX concept → TRELLIS, art/vehicles_ai/auto_ai.glb) finished for the
streets, after tools/heavy/ai_clean.py has sized it (the user, 2026-12-23: "change these auto"):

- the windscreen: the AI made two smeared slabs of it, one pale blue, one black; they're cut out and a clean curved
  pane set in a black rubber surround;
- a bracket it left floating in the cabin taken out; the lettering and badges it invented painted over;
- the lamps traffic lights by name (Indicator_L/R_F/R, Brake_L/R) set in its own lamps; a number plate.

    Blender -b --factory-startup --python tools/heavy/ai_clean.py -- --src art/vehicles_ai/auto_ai.glb \
        --out build/vehicles_ai/auto.glb --nose -Y --length 2.64 --height 1.72 --width 1.42
    Blender -b --factory-startup --python tools/cars/ai_auto.py -- build/vehicles_ai/auto.glb OUT.glb
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
clean = {"__name__": "ai_clean", "__file__": os.path.join(HERE, "..", "heavy", "ai_clean.py")}
code = open(clean["__file__"]).read().rstrip()
assert code.endswith("main()")
exec(compile(code[:-len("main()")], clean["__file__"], "exec"), clean)      # (its fill, decal, mat)

Z0, Z1, W0, W1 = 1.095, 1.505, 0.462, 0.405    # the windscreen's opening: bottom and top, half its width at each


def screen_x(y, z):
    """Where the windscreen's curved surface is (measured on the frame round it)."""
    return 0.935 - 0.55 * (z - 1.1) - 0.5 * y * y - 1.2 * y ** 4


def half(z):
    return W0 + (W1 - W0) * (z - Z0) / (Z1 - Z0)


def outline(r=0.07, n=7):
    out = []
    for cy, cz, a0 in ((1, Z0, -90), (1, Z1, 0), (-1, Z1, 90), (-1, Z0, 180)):
        z = cz + (r if cz == Z0 else -r)
        for i in range(n):
            a = math.radians(a0 + 90 * i / (n - 1))
            zz = z + r * math.sin(a)
            out.append((cy * (half(cz) - r) + r * math.cos(a), zz))
    dense = []                                   # (points along the straight edges too: they follow the curve)
    for i, p in enumerate(out):
        q = out[(i + 1) % len(out)]
        k = max(1, int(math.dist(p, q) / 0.05))
        dense += [(p[0] + (q[0] - p[0]) * j / k, p[1] + (q[1] - p[1]) * j / k) for j in range(k)]
    return dense


def paint_over(body, img, box, out, margin=0.035):
    """Every texel of the outer skin (facing `out`) that lies in the box takes the middle colour of those just round it."""
    me, uv = body.data, body.data.uv_layers.active.data
    w, h = img.size
    px = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    lo, hi = np.array(box[0::2]), np.array(box[1::2])
    ins, ring = [], []
    for p in me.polygons:
        if p.normal.dot(out) < 0.4:
            continue
        co = np.array([me.vertices[v].co for v in p.vertices])
        if (co.min(0) > hi + margin).any() or (co.max(0) < lo - margin).any():
            continue
        t = np.array([uv[li].uv for li in p.loop_indices]) * [w, h]
        for k in range(1, len(co) - 1):
            a, b, c = t[0], t[k], t[k + 1]
            den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
            if abs(den) < 1e-9:
                continue
            x0, y0 = np.floor(np.minimum(np.minimum(a, b), c)).astype(int) - 1
            x1, y1 = np.ceil(np.maximum(np.maximum(a, b), c)).astype(int) + 1
            X, Y = [v.ravel() for v in np.meshgrid(np.arange(max(x0, 0), min(x1, w - 1) + 1), np.arange(max(y0, 0), min(y1, h - 1) + 1))]
            u = ((b[1] - c[1]) * (X + 0.5 - c[0]) + (c[0] - b[0]) * (Y + 0.5 - c[1])) / den
            v = ((c[1] - a[1]) * (X + 0.5 - c[0]) + (a[0] - c[0]) * (Y + 0.5 - c[1])) / den
            area = max(abs(den) ** 0.5, 1.0)
            ok = (u > -1.5 / area) & (v > -1.5 / area) & (u + v < 1 + 1.5 / area)
            X, Y, u, v = X[ok], Y[ok], u[ok], v[ok]
            pos = u[:, None] * co[0] + v[:, None] * co[k] + (1 - u - v)[:, None] * co[k + 1]
            inside = ((pos >= lo) & (pos <= hi)).all(1)
            near = ((pos >= lo - margin) & (pos <= hi + margin)).all(1) & ~inside
            ins.append(np.stack([Y[inside], X[inside]], 1))
            ring.append(np.stack([Y[near], X[near]], 1))
    ins, ring = np.concatenate(ins), np.concatenate(ring)
    near = px[ring[:, 0], ring[:, 1], :3]                     # (the brighter half: the paint, not a rubber strip by it)
    lum = near.sum(1)
    col = np.median(near[lum >= np.median(lum)], 0)
    px[ins[:, 0], ins[:, 1], :3] = col * np.random.default_rng(1).uniform(0.97, 1.03, (len(ins), 1))
    img.pixels.foreach_set(px.reshape(-1))
    img.update()
    print("AUTO painted over %d texels with %s" % (len(ins), np.round(col, 2)), flush=True)


def lens(name, at, size, m):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=8, radius=0.5, location=at)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    bpy.ops.object.shade_smooth()
    o.data.materials.append(m)


def main():
    src, out = sys.argv[sys.argv.index("--") + 1:][:2]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(src))
    body = bpy.data.objects["Body"]
    for o in list(bpy.data.objects):
        if o != body:
            bpy.data.objects.remove(o, do_unlink=True)
    bpy.context.view_layer.objects.active = body
    body.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    body.data.materials[0].name = "AutoPaint"                # (its own colours: fleet.gd leaves it as it is)
    img = clean["base_image"](body)
    for bx, out_ in (((0.8, 1.2, -0.10, 0.08, 0.99, 1.065), (1, 0, 0)), ((0.8, 1.4, -0.045, 0.045, 0.665, 0.755), (1, 0, 0)),
                     ((-1.4, -1.0, -0.10, 0.10, 0.425, 0.505), (-1, 0, 0)), ((-1.4, -1.0, -0.11, 0.11, 0.69, 0.81), (-1, 0, 0)),
                     ((-1.06, -0.70, -0.8, -0.4, 0.66, 0.83), (0, -1, 0)), ((-1.06, -0.70, 0.4, 0.8, 0.66, 0.83), (0, 1, 0))):
        paint_over(body, img, bx, Vector(out_))
    img.pack()
    bm = bmesh.new()
    bm.from_mesh(body.data)
    for _ in range(3):                                       # (finer round the windscreen, for a clean cut)
        es = {e for f in bm.faces for e in f.edges if e.calc_length() > 0.022
              and Z0 - 0.04 < f.calc_center_median().z < Z1 + 0.06 and f.calc_center_median().x > 0.45}
        bmesh.ops.subdivide_edges(bm, edges=list(es), cuts=1, use_grid_fill=False)
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    cut = []
    for f in bm.faces:
        c = f.calc_center_median()
        pane = Z0 < c.z < Z1 and abs(c.y) < half(c.z) and -0.16 < c.x - screen_x(c.y, c.z) < (0.02 if c.z < 1.17 else 0.05)
        loose = -0.45 < c.x < 0.55 and abs(c.y) < 0.4 and 1.27 < c.z < 1.47 \
            or 0.03 < c.x < 0.4 and abs(c.y) < 0.7 and 1.2 < c.z < 1.445
        if pane or loose:
            cut.append(f)
    print("AUTO cut %d of %d faces" % (len(cut), len(bm.faces)), flush=True)
    bmesh.ops.delete(bm, geom=cut, context='FACES')
    weld = bm.copy()                                         # (scraps left hanging in the cabin, joined to nothing)
    bmesh.ops.remove_doubles(weld, verts=weld.verts, dist=1e-4)
    seen, scraps = set(), []
    for v0 in weld.verts:
        if v0 in seen:
            continue
        isle, todo = [], [v0]
        seen.add(v0)
        while todo:
            v = todo.pop()
            isle.append(v)
            for e in v.link_edges:
                o = e.other_vert(v)
                if o not in seen:
                    seen.add(o)
                    todo.append(o)
        if len(isle) < 400 and all(v.co.z > 1.12 and abs(v.co.y) < 0.5 and -0.6 < v.co.x < 0.8 for v in isle):
            scraps.append([Vector(min(v.co[i] for v in isle) - 1e-3 for i in range(3)), Vector(max(v.co[i] for v in isle) + 1e-3 for i in range(3)), len(isle)])
    weld.free()
    print("AUTO scraps", [(tuple(round(c, 2) for c in a), tuple(round(c, 2) for c in b), n) for a, b, n in scraps], flush=True)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if any(all(a[i] <= v.co[i] <= b[i] for v in f.verts for i in range(3))
                                                          for a, b, _ in scraps)], context='FACES')
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=2e-4)  # (joined along the texture's seams, or thinning it opens cracks)
    bm.to_mesh(body.data)
    bm.free()
    dec = body.modifiers.new("Dec", 'DECIMATE')
    dec.ratio = 14000 / max(1, sum(len(f.vertices) - 2 for f in body.data.polygons))
    bpy.ops.object.modifier_apply(modifier="Dec")
    tree = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())
    # the pane: a grid over the opening, on the curve, a little proud at nothing: just inside the surround
    glass = clean["mat"]("Windscreen", (0.55, 0.66, 0.7))
    p = glass.node_tree.nodes["Principled BSDF"]
    p.inputs["Alpha"].default_value = 0.22
    p.inputs["Roughness"].default_value = 0.05
    if hasattr(glass, "surface_render_method"):
        glass.surface_render_method = 'BLENDED'
    vs, fs, ny, nz = [], [], 12, 6
    for i in range(nz + 1):
        z = Z0 + (Z1 - Z0) * i / nz
        for j in range(ny + 1):
            y = (2 * j / ny - 1) * half(z)
            vs.append((screen_x(y, z) - 0.01, y, z))
    for i in range(nz):
        for j in range(ny):
            a = i * (ny + 1) + j
            fs.append((a, a + 1, a + ny + 2, a + ny + 1))
    me = bpy.data.meshes.new("Windscreen")
    me.from_pydata(vs, [], fs)
    me.polygons.foreach_set("use_smooth", [True] * len(fs))
    pane = bpy.data.objects.new("Windscreen", me)
    pane.data.materials.append(glass)
    bpy.context.scene.collection.objects.link(pane)
    cu = bpy.data.curves.new("Surround", 'CURVE')
    cu.dimensions = '3D'
    cu.bevel_depth = 0.017
    cu.bevel_resolution = 1
    sp = cu.splines.new('POLY')
    pts = outline()
    sp.points.add(len(pts) - 1)
    for q, (y, z) in zip(sp.points, pts):
        q.co = (screen_x(y, z), y, z, 1)
    sp.use_cyclic_u = True
    rim = bpy.data.objects.new("Surround", cu)
    bpy.context.scene.collection.objects.link(rim)
    rubber = clean["mat"]("Rubber", (0.012, 0.012, 0.014))
    rubber.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.75
    cu.materials.append(rubber)
    bpy.ops.object.select_all(action='DESELECT')
    rim.select_set(True)
    bpy.context.view_layer.objects.active = rim
    bpy.ops.object.convert(target='MESH')

    amber = clean["mat"]("Indicator", (0.85, 0.25, 0.01), 0.05)
    red = clean["mat"]("TailBar", (0.6, 0.01, 0.01), 0.1)

    def x_at(y, z, front):
        s = 1 if front else -1
        hit = tree.ray_cast(Vector((3 * s, y, z)), Vector((-s, 0, 0)))
        return hit[0].x
    for s, side in ((1, "L"), (-1, "R")):
        lens("Indicator_%s_F" % side, (x_at(s * 0.405, 0.82, True), s * 0.405, 0.82), (0.04, 0.125, 0.1), amber)
        lens("Brake_%s" % side, (x_at(s * 0.561, 0.437, False), s * 0.561, 0.437), (0.04, 0.12, 0.05), red)
        lens("Indicator_%s_R" % side, (x_at(s * 0.561, 0.385, False), s * 0.561, 0.385), (0.04, 0.12, 0.045), amber)
    clean["decal"](tree, 2.64, 0.0, 0.294, 0.42, 0.13, False, (0.95, 0.78, 0.08), "TN 38 AK 4521", (0.02, 0.02, 0.02), 0.0)
    for o in list(bpy.data.objects):                         # (the plate's letters: 5000 triangles as they come)
        if o.name.startswith("Lettering"):
            bpy.context.view_layer.objects.active = o
            if o.type != 'MESH':
                bpy.ops.object.select_all(action='DESELECT')
                o.select_set(True)
                bpy.ops.object.convert(target='MESH')
                o = bpy.context.active_object
            lb = bmesh.new()
            lb.from_mesh(o.data)
            bmesh.ops.remove_doubles(lb, verts=lb.verts, dist=1e-5)
            bmesh.ops.dissolve_limit(lb, angle_limit=0.35, verts=lb.verts, edges=lb.edges)
            bmesh.ops.triangulate(lb, faces=lb.faces)
            lb.to_mesh(o.data)
            print("AUTO letters %d" % len(o.data.polygons))
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(out), export_format='GLB', use_selection=True, export_yup=True,
                              export_apply=True, export_image_format='JPEG')
    print("AUTO exported %s, %.1f MB, %d triangles" % (out, os.path.getsize(out) / 1e6, sum(
        len(p.vertices) - 2 for o in bpy.data.objects if o.type == 'MESH' for p in o.data.polygons)), flush=True)


main()
