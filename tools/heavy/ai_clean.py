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
    me.transform(Matrix.Diagonal((L / size.x, k, k, 1.0)))
    me.update()
    W = size.y * k
    print("CLEAN %s: %.2f x %.2f x %.2f m (width with mirrors)" % (os.path.basename(src), L, W, H), flush=True)
    for p in me.polygons:
        p.use_smooth = True
    # the lamps traffic finds by name: amber indicators at the four corners, red brake lamps at the back
    amber = mat("Indicator", (1.0, 0.45, 0.02), 0.3)
    red = mat("TailBar", (0.8, 0.02, 0.02), 0.8)
    body_w = min(W, 2.55)
    zf, zr = H * 0.17, H * 0.2
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())

    def surface_x(y, z, front):                               # (where the body actually is, along that line)
        o = Vector((L if front else -L, y, z))
        hit = tree.ray_cast(o, Vector((-1 if front else 1, 0, 0)), 2 * L)
        return hit[0].x + (0.006 if front else -0.006) if hit[0] else (L / 2 if front else -L / 2)
    for s, side in ((1, "L"), (-1, "R")):
        y = s * (body_w / 2 - 0.18)
        lamp("Indicator_%s_F" % side, (surface_x(y, zf, True), y, zf), (0.02, 0.12, 0.06), amber)
        lamp("Indicator_%s_R" % side, (surface_x(y, zr + 0.12, False), y, zr + 0.12), (0.02, 0.12, 0.06), amber)
        lamp("Brake_%s" % side, (surface_x(y, zr, False), y, zr), (0.02, 0.14, 0.08), red)
    if out:                                                   # (before the preview's ground and stand-in person)
        bpy.ops.object.select_all(action='SELECT')
        bpy.ops.export_scene.gltf(filepath=os.path.abspath(out), export_format='GLB', use_selection=True,
                                  export_yup=True, export_apply=True, export_image_format='JPEG')
        print("CLEAN exported %s (%.1f MB)" % (out, os.path.getsize(out) / 1e6), flush=True)
    if arg("--preview"):
        preview(arg("--preview"), L, H)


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
