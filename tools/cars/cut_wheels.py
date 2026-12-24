"""
The wheels of the AI-made vehicles cut out of them, so they can roll and steer (the user, 2026-12-24: "moving in
traffic should be like using wheels turning and realistic, not object moving"). TRELLIS makes a vehicle as one solid
mesh; sizing it (ai_clean.py: length, width, height each its own) left its wheels oval, and the lorry's and the
tanker's back wheels off the ground. Each wheel's place and size, read off straight side views (WHEELS), gives the
faces inside it, which become an object of their own, "Wheel_<n>", its origin at the axle, made round and set on the
ground; a dark disc closes its inner side, and a dark wheel arch lines the hole it leaves. drive/fleet.gd finds the
wheels by name.

    Blender -b --factory-startup --python tools/cars/cut_wheels.py -- SRC_DIR OUT_DIR NAME [NAME ...]
        (fleet_NAME.glb, as ai_finish.py / ai_clean.py / ai_auto.py left it, whole)
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np

# name: [[x of the axle, half its length along x, bottom z, top z, lined arch?], ...] in the model's metres
WHEELS = {
    "hatchback": [[-1.287, 0.335, 0.004, 0.501, 1], [1.201, 0.324, 0.004, 0.501, 1]],
    "hatch2": [[-1.278, 0.300, 0.007, 0.615, 1], [1.198, 0.287, 0.004, 0.610, 1]],
    "auto": [[-0.784, 0.252, 0.010, 0.476, 0], [1.035, 0.266, 0.005, 0.475, 0]],
    "minitruck": [[-1.018, 0.309, 0.004, 0.571, 0], [1.132, 0.299, 0.007, 0.556, 1]],
    "bus": [[-2.563, 0.540, 0.010, 0.942, 1], [2.439, 0.596, 0.022, 0.991, 1]],
    "bus_private": [[-2.389, 0.593, 0.010, 1.022, 1], [3.188, 0.612, 0.029, 1.047, 1]],
    "lorry": [[-2.355, 0.490, 0.122, 1.159, 0], [-1.427, 0.440, 0.085, 1.159, 0], [2.750, 0.509, 0.010, 1.041, 0]],
    "tanker": [[-2.352, 0.649, 0.166, 1.134, 0], [2.427, 0.677, 0.010, 1.153, 0]],
}
src, out, *names = sys.argv[sys.argv.index("--") + 1:]


def material(name, rgb):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*rgb, 1)
    p.inputs["Roughness"].default_value = 0.95
    return m


for name in names:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(src, "fleet_%s.glb" % name))
    body = bpy.data.objects["Body"]
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.select_all(action='DESELECT')
    body.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    me = body.data
    mat = me.materials[0]
    dark = material("WheelBack", (0.01, 0.01, 0.01))
    bm = bmesh.new()
    bm.from_mesh(me)
    uv0 = bm.loops.layers.uv.active
    n = 0
    arches = []
    for x, rx, z0, z1, lined in WHEELS[name]:
        z, rz = (z0 + z1) / 2, (z1 - z0) / 2
        rad = (rx + rz) / 2

        def inside(v, k):
            return ((v.co.x - x) / rx) ** 2 + ((v.co.z - z) / rz) ** 2 <= k * k
        foot = [v.co.y for v in bm.verts if inside(v, 1.03) and v.co.z < z - 0.55 * rz]
        middle = abs(max(foot) + min(foot)) < 0.2 and max(foot) - min(foot) < 0.4
        made = {}
        for side in ([0] if middle else [1, -1]):
            ys = [y for y in foot if side == 0 or y * side > 0.15]
            if not ys:                                        # (it made that one crooked: the other side's, mirrored, below)
                continue
            lo, hi = min(ys) - 0.02, max(ys) + 0.02
            if side > 0:
                hi += 0.05                                    # (the hub and its bolts, out past the tyre)
            elif side < 0:
                lo -= 0.05
            y = (min(ys) + max(ys)) / 2
            mine = [f for f in bm.faces if all(inside(v, 1.03) and lo <= v.co.y <= hi for v in f.verts)]
            wb = bmesh.new()
            uv1 = wb.loops.layers.uv.new(uv0.name)
            vmap = {}
            for f in mine:
                vs = []
                for v in f.verts:
                    if v not in vmap:
                        vmap[v] = wb.verts.new(((v.co.x - x) * rad / rx, v.co.y - y, (v.co.z - z) * rad / rz))
                    vs.append(vmap[v])
                try:
                    g = wb.faces.new(vs)
                except ValueError:
                    continue
                g.smooth = f.smooth
                for a, b in zip(f.loops, g.loops):
                    b[uv1].uv = a[uv0].uv
            bmesh.ops.delete(bm, geom=mine, context='FACES')
            bits = [f for f in bm.faces if all(lo - 0.1 <= v.co.y <= hi + 0.1 for v in f.verts)   # (shards of tyre left)
                    and ((f.calc_center_median().z < z + (-0.1 if lined else 0.5) * rz and (all if lined else any)(inside(v, 1.14) for v in f.verts))
                         or (f.calc_center_median().z < z0 + 0.35 * rz and abs(f.calc_center_median().x - x) < 1.4 * rx))]
            bmesh.ops.delete(bm, geom=bits, context='FACES')
            inner = (lo if side >= 0 else hi) - y             # (closed inside: a dark disc, and one behind the hub's holes)
            for yy in ([inner + side * 0.03, side * (max(ys) - min(ys)) * 0.1] if side else [0.0]):
                ring = [wb.verts.new((rad * 0.88 * math.cos(t), yy, rad * 0.88 * math.sin(t)))
                        for t in np.linspace(0, 2 * math.pi, 16, endpoint=False)]
                wb.faces.new(ring).material_index = 1
            wm = bpy.data.meshes.new("Wheel_%d" % n)
            wb.to_mesh(wm)
            wb.free()
            wm.materials.append(mat)
            wm.materials.append(dark)
            o = bpy.data.objects.new("Wheel_%d" % n, wm)
            o.location = (x, y, rad)
            bpy.context.scene.collection.objects.link(o)
            print("WHEEL %s %d: at %.2f, %.2f radius %.3f (was %.2f x %.2f), width %.2f, %d faces" % (
                name, n, x, y, rad, rx, rz, max(ys) - min(ys), len(mine)), flush=True)
            n += 1
            made[side] = o
            if lined:
                a = bmesh.new()
                yo, yi = (hi - 0.09, lo - 0.05) if side > 0 else (lo + 0.09, hi + 0.05)
                ts = np.linspace(0.05, math.pi - 0.05, 14)
                k = 1.07
                op = [a.verts.new((x + rx * k * math.cos(t), yo, z + rz * k * math.sin(t))) for t in ts]
                ip = [a.verts.new((x + rx * k * math.cos(t), yi, z + rz * k * math.sin(t))) for t in ts]
                for i in range(len(ts) - 1):
                    a.faces.new((op[i], op[i + 1], ip[i + 1], ip[i]))
                a.faces.new(ip)
                am = bpy.data.meshes.new("Arch_%d" % n)
                a.to_mesh(am)
                a.free()
                am.materials.append(dark)
                bpy.context.scene.collection.objects.link(bpy.data.objects.new("Arch_%d" % n, am))
        if not middle and len(made) == 1:
            side, o = next(iter(made.items()))
            bits = [f for f in bm.faces if all(inside(v, 1.1) and -v.co.y * side > abs(o.location.y) - 0.25 for v in f.verts)]
            bmesh.ops.delete(bm, geom=bits, context='FACES')
            for q in [o] + [a for a in bpy.data.objects if a.name == "Arch_%d" % n]:
                c = q.copy()
                c.data = q.data.copy()
                c.location.y = -q.location.y
                for v in c.data.vertices:
                    v.co.y = -v.co.y
                c.data.flip_normals()
                c.name = q.name.split("_")[0] + "_%d" % (n + 10)
                bpy.context.scene.collection.objects.link(c)
            print("WHEEL %s: the other side's mirrored, %d faces out" % (name, len(bits)), flush=True)
    bm.to_mesh(me)
    bm.free()
    bpy.ops.object.select_all(action='SELECT')
    f = os.path.join(out, "fleet_%s.glb" % name)
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(f), export_format='GLB', use_selection=True, export_yup=True, export_apply=True)
    print("CUT %s %.1f MB" % (f, os.path.getsize(f) / 1e6), flush=True)
