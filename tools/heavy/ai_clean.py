"""
An AI-made vehicle (TRELLIS, from a concept picture: docs/HEAVY_VEHICLE_PROMPTS.md) made ready for the game:
joined into one mesh, turned so its nose is +X (the fleet's convention: fleet.gd turns it to +Z), stretched to its
real length and height (the AI's proportions are only roughly right; the cross-section keeps its shape), stood on
the ground and centred, and given the lamps traffic blinks and lights by name (Indicator_L/R_F/R, Brake_L/R):
small lenses set into its front and rear corners.

    Blender -b --factory-startup --python tools/heavy/ai_clean.py -- --src build/heavy/ai/lorry_ai.glb \
        --out godot/assets/vehicles/fleet_lorry.glb --nose -Y --length 8.0 --height 3.7 [--preview build/heavy/x.png]
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

TURN = {"+X": 0.0, "-Y": math.pi / 2, "-X": math.pi, "+Y": -math.pi / 2}   # (about Z: that axis to +X)


def mat(name, col, emit=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*col, 1)
    p.inputs["Roughness"].default_value = 0.2
    if emit:
        for nm in ("Emission Color", "Emission"):
            if nm in p.inputs:
                p.inputs[nm].default_value = (*col, 1)
        p.inputs["Emission Strength"].default_value = emit
    return m


def lamp(name, at, size, m):
    bpy.ops.mesh.primitive_cube_add(size=1, location=at)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    o.data.materials.append(m)
    return o


def main():
    a = sys.argv[sys.argv.index("--") + 1:]
    arg = lambda k, d=None: a[a.index(k) + 1] if k in a else d
    src, out = arg("--src"), arg("--out")
    L, H = float(arg("--length")), float(arg("--height"))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(src))
    meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
    bpy.ops.object.select_all(action='DESELECT')
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    body = bpy.context.view_layer.objects.active
    body.parent = None
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for o in list(bpy.context.scene.objects):                  # (the importer's empties)
        if o != body:
            bpy.data.objects.remove(o, do_unlink=True)
    body.name = "Body"
    me = body.data
    me.transform(Matrix.Rotation(TURN[arg("--nose", "+X")], 4, 'Z'))
    vs = [v.co for v in me.vertices]
    mn = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    mx = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    size = mx - mn
    k = H / size.z                                            # (the cross-section by its height; the length its own)
    me.transform(Matrix.Translation(-Vector(((mn.x + mx.x) / 2, (mn.y + mx.y) / 2, mn.z))))
    ky = float(arg("--width")) / size.y if arg("--width") else k   # (--width: across the mirrors, when the AI's is off)
    me.transform(Matrix.Diagonal((L / size.x, ky, k, 1.0)))
    me.update()
    W = size.y * ky
    print("CLEAN %s: %.2f x %.2f x %.2f m (width with mirrors)" % (os.path.basename(src), L, W, H), flush=True)
    for p in me.polygons:
        p.use_smooth = True
    # the lamps traffic finds by name: amber indicators at the four corners, red brake lamps at the back
    amber = mat("Indicator", (1.0, 0.45, 0.02), 0.3)
    red = mat("TailBar", (0.8, 0.02, 0.02), 0.8)
    body_w = min(W, 2.55)
    zf, zr = [float(v) for v in arg("--lamp-z", "%f,%f" % (H * 0.17, H * 0.2)).split(",")]   # (where its lamps are)
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())

    def surface_x(y, z, front):                               # (where the body actually is, along that line)
        o = Vector((L if front else -L, y, z))
        hit = tree.ray_cast(o, Vector((-1 if front else 1, 0, 0)), 2 * L)
        return hit[0].x + (0.006 if front else -0.006) if hit[0] else (L / 2 if front else -L / 2)
    for s, side in ((1, "L"), (-1, "R")):
        y = s * float(arg("--lamp-y", "%f" % (body_w / 2 - 0.18)))   # (how far out: a narrow body's own)
        lamp("Indicator_%s_F" % side, (surface_x(y, zf, True), y, zf), (0.02, 0.12, 0.06), amber)
        lamp("Indicator_%s_R" % side, (surface_x(y, zr + 0.12, False), y, zr + 0.12), (0.02, 0.12, 0.06), amber)
        lamp("Brake_%s" % side, (surface_x(y, zr, False), y, zr), (0.02, 0.14, 0.08), red)
    # what the AI painted that isn't ours: makers' badges, lettering (filled with the paint round them); our own
    # number plates and route boards in their place
    img = base_image(body)
    for bx in [b for b in (arg("--fill", "") or "").split(";") if b.strip()]:
        fill(body, img, [float(v) for v in bx.split(",")])
    if img is not None:
        img.pack()
    if arg("--plate"):
        zf, zr = [float(v) for v in arg("--plate-z", "%f,%f" % (H * 0.15, H * 0.25)).split(",")]
        for front, z in ((True, zf), (False, zr)):
            decal(tree, L, 0.0, z, 0.52, 0.12, front, (0.95, 0.78, 0.08), arg("--plate"), (0.02, 0.02, 0.02), 0.0)
    for bd in [b for b in (arg("--board", "") or "").split(";") if b.strip()]:
        z, bw, bh, txt = bd.split(",", 3)
        decal(tree, L, 0.0, float(z), float(bw), float(bh), True, (0.01, 0.01, 0.012), txt, (1.0, 0.45, 0.05), 3.0)
    for bd in [b for b in (arg("--rear-board", "") or "").split(";") if b.strip()]:   # (a painted board on the back)
        z, bw, bh, txt = bd.split(",", 3)
        decal(tree, L, 0.0, float(z), float(bw), float(bh), False, (0.96, 0.72, 0.05), txt, (0.75, 0.04, 0.03), 0.0)
    for bd in [b for b in (arg("--rear-name", "") or "").split(";") if b.strip()]:   # (the operator's name, on white)
        z, bw, bh, txt = bd.split(",", 3)
        decal(tree, L, 0.0, float(z), float(bw), float(bh), False, (0.93, 0.93, 0.92), txt, (0.72, 0.05, 0.05), 0.0)
    if arg("--beacons"):                                      # (flashing lamps on the roof bar: hospital.gd flashes
        bz, by = [float(v) for v in arg("--beacons").split(",")]   #  what wears "Light blue" / "Light red")
        for s_, name, col in ((1, "Light blue", (0.05, 0.25, 1.0)), (-1, "Light red", (1.0, 0.05, 0.03))):
            hit = tree.ray_cast(Vector((L, s_ * by, bz)), Vector((-1, 0, 0)), 2 * L)
            bx = (hit[0].x if hit[0] else L / 2) - 0.1
            lamp("Beacon_" + ("L" if s_ > 0 else "R"), (bx, s_ * by, bz), (0.26, 0.42, 0.13), mat(name, col, 3.0))
    if arg("--views"):
        views(arg("--views"), L, W, H)
    if arg("--face", "+X") == "-Y":                           # (hospital.gd's 108 faces -Y, as tools/ambulance.py's did)
        turn = Matrix.Rotation(-math.pi / 2, 4, 'Z')
        for o in bpy.context.scene.objects:
            if o.parent is None:
                o.matrix_world = turn @ o.matrix_world
    if out:                                                   # (before the preview's ground and stand-in person)
        bpy.ops.object.select_all(action='SELECT')
        bpy.ops.export_scene.gltf(filepath=os.path.abspath(out), export_format='GLB', use_selection=True,
                                  export_yup=True, export_apply=True, export_image_format='JPEG')
        print("CLEAN exported %s (%.1f MB)" % (out, os.path.getsize(out) / 1e6), flush=True)
    if arg("--preview"):
        preview(arg("--preview"), L, H)


def base_image(body):
    """The image the body's colour comes from (TRELLIS: one baked texture)."""
    for m in body.data.materials:
        if m and m.use_nodes:
            p = m.node_tree.nodes.get("Principled BSDF")
            if p and p.inputs["Base Color"].is_linked:
                n = p.inputs["Base Color"].links[0].from_node
                while n and n.type != 'TEX_IMAGE' and n.inputs and n.inputs[0].is_linked:
                    n = n.inputs[0].links[0].from_node
                if n and n.type == 'TEX_IMAGE':
                    return n.image
    return None


def fill(body, img, box, margin=0.18):
    """Paint over what's in a box (x0,x1,y0,y1,z0,z1, the model's metres) in the texture: every face whose middle
    is inside it takes the colour most common just round it (the faces in a shell `margin` wide)."""
    import numpy as np
    if img is None:
        return
    x0, x1, y0, y1, z0, z1 = box[:6]
    pct = box[6] if len(box) > 6 else 50.0                   # (a 7th number: which shade round it, 50 the middle one,
                                                               #  higher a lighter one: on white paint)
    me = body.data
    uv = me.uv_layers.active.data
    w, h = img.size
    px = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    inner, shell = [], []
    for p in me.polygons:
        c = p.center
        if x0 <= c.x <= x1 and y0 <= c.y <= y1 and z0 <= c.z <= z1:
            inner.append(p)
        elif x0 - margin <= c.x <= x1 + margin and y0 - margin <= c.y <= y1 + margin and z0 - margin <= c.z <= z1 + margin:
            shell.append(p)

    def tri_pixels(p):
        pts = np.array([uv[li].uv for li in p.loop_indices], np.float64) * [w, h]
        out = []
        for k in range(1, len(pts) - 1):
            a, b, c = pts[0], pts[k], pts[k + 1]
            lo = np.floor(np.minimum(np.minimum(a, b), c)).astype(int)
            hi = np.ceil(np.maximum(np.maximum(a, b), c)).astype(int)
            xs, ys = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1))
            q = np.stack([xs.ravel() + 0.5, ys.ravel() + 0.5], 1)
            v0, v1, v2 = c - a, b - a, q - a
            d00, d01, d11 = v0 @ v0, v0 @ v1, v1 @ v1
            d20, d21 = v2 @ v0, v2 @ v1
            den = d00 * d11 - d01 * d01
            if abs(den) < 1e-12:
                continue
            u = (d11 * d20 - d01 * d21) / den
            v = (d00 * d21 - d01 * d20) / den
            ok = (u >= -0.02) & (v >= -0.02) & (u + v <= 1.04)
            sel = np.stack([xs.ravel()[ok], ys.ravel()[ok]], 1)
            sel = sel[(sel[:, 0] >= 0) & (sel[:, 0] < w) & (sel[:, 1] >= 0) & (sel[:, 1] < h)]
            out.append(sel)
        return np.concatenate(out) if out else np.zeros((0, 2), int)
    ring = [tri_pixels(p) for p in shell]
    ring = np.concatenate(ring) if ring else np.zeros((0, 2), int)
    if len(inner) == 0 or len(ring) == 0:
        print("FILL %s: nothing there (%d faces, %d round it)" % (box, len(inner), len(ring)), flush=True)
        return
    col = np.percentile(px[ring[:, 1], ring[:, 0], :3], pct, axis=0)
    n = 0
    for p in inner:
        sel = tri_pixels(p)
        px[sel[:, 1], sel[:, 0], :3] = col
        n += len(sel)
    img.pixels.foreach_set(px.ravel())
    print("FILL %s: %d faces, %d pixels, colour %s" % (box, len(inner), n, tuple(round(float(c), 2) for c in col)), flush=True)


def decal(tree, L, y, z, w, h, front, col, text, ink, glow):
    """A flat panel on the front or the back (a number plate, a route board) with lettering on it, set just proud of
    the body there."""
    sx = 1 if front else -1
    xs = []
    for dy in (-w / 2, 0, w / 2):
        for dz in (-h / 2, h / 2):
            hit = tree.ray_cast(Vector((sx * L, y + dy, z + dz)), Vector((-sx, 0, 0)), 2 * L)
            if hit[0]:
                xs.append(hit[0].x)
    x = (max(xs) if front else min(xs)) + sx * 0.012 if xs else sx * L / 2
    panel = mat("Decal" + text[:6], col, glow * 0.0)
    bpy.ops.mesh.primitive_cube_add(size=1, location=(x, y, z))
    o = bpy.context.active_object
    o.name = "Decal"
    o.scale = (0.01, w, h)
    o.data.materials.append(panel)
    f = bpy.data.fonts.load("/System/Library/Fonts/Supplemental/Arial Black.ttf", check_existing=True)
    cu = bpy.data.curves.new("T", 'FONT')
    cu.body = text
    cu.font = f
    cu.size = h * 0.62
    cu.align_x = 'CENTER'
    cu.align_y = 'CENTER'
    cu.extrude = 0.002
    t = bpy.data.objects.new("Lettering", cu)
    bpy.context.scene.collection.objects.link(t)
    t.location = (x + sx * 0.008, y, z)
    t.rotation_euler = (math.pi / 2, 0, math.pi / 2 if front else -math.pi / 2)
    t.data.materials.append(mat("Ink" + text[:6], ink, glow))
    bpy.context.view_layer.update()
    if t.dimensions.x > w * 0.9:
        k = w * 0.9 / t.dimensions.x
        t.scale = (k, k, k)
    bpy.ops.object.select_all(action='DESELECT')
    t.select_set(True)
    bpy.context.view_layer.objects.active = t
    bpy.ops.object.convert(target='MESH')


def views(prefix, L, W, H):
    """Straight-on orthographic pictures, front (+X) and rear, 1000 px square: S metres across, centred on
    (y 0, z H/2): pixel (px, py) is y = (px - 500) / 1000 * S (front; the rear is mirrored), z = H/2 + (500 - py) / 1000 * S.
    To find where a badge, a plate or a board is, in the model's own metres (--fill, --plate, --board)."""
    sc = bpy.context.scene
    engines = [e.identifier for e in sc.render.bl_rna.properties["engine"].enum_items]
    sc.render.engine = 'BLENDER_EEVEE_NEXT' if 'BLENDER_EEVEE_NEXT' in engines else 'BLENDER_EEVEE'
    sc.render.resolution_x = sc.render.resolution_y = 1000
    w = bpy.data.worlds.get("W") or bpy.data.worlds.new("W")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.9, 0.9, 0.9, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 1.5
    S = max(W, H) + 0.4
    for name, x, rot in (("front", L, math.pi / 2), ("rear", -L, -math.pi / 2)):
        cam = bpy.data.objects.new("V" + name, bpy.data.cameras.new("V" + name))
        sc.collection.objects.link(cam)
        cam.data.type = 'ORTHO'
        cam.data.ortho_scale = S
        cam.location = (x, 0, H / 2)
        cam.rotation_euler = (math.pi / 2, 0, rot)
        sc.camera = cam
        sc.render.filepath = os.path.abspath("%s_%s.png" % (prefix, name))
        bpy.ops.render.render(write_still=True)
    print("VIEWS %s S=%.3f" % (prefix, S), flush=True)


def preview(out, L, H):
    sc = bpy.context.scene
    engines = [e.identifier for e in sc.render.bl_rna.properties["engine"].enum_items]
    sc.render.engine = 'BLENDER_EEVEE_NEXT' if 'BLENDER_EEVEE_NEXT' in engines else 'BLENDER_EEVEE'
    sc.render.resolution_x, sc.render.resolution_y = 1280, 720
    w = bpy.data.worlds.new("W")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.75, 0.8, 0.88, 1)
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", 'SUN'))
    sc.collection.objects.link(sun)
    sun.rotation_euler = (math.radians(50), 0, math.radians(35))
    sun.data.energy = 3.5
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, 0))
    bpy.context.active_object.data.materials.append(mat("Road", (0.08, 0.08, 0.085)))
    bpy.ops.mesh.primitive_cube_add(size=1, location=(L / 2 + 1.2, 2.2, 0.85))     # (a person, for size)
    p = bpy.context.active_object
    p.scale = (0.3, 0.45, 1.7)
    p.data.materials.append(mat("Person", (0.3, 0.3, 0.35)))
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    cam.location = (L * 0.95, L * 0.75, H * 0.75)
    cam.rotation_euler = (Vector((0, 0, H * 0.4)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    cam.data.lens = 35
    sc.camera = cam
    sc.render.filepath = os.path.abspath(out)
    bpy.ops.render.render(write_still=True)
    print("CLEAN preview %s" % out, flush=True)


main()
