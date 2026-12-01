"""
Two-wheelers with their riders for the moving traffic (design reference first, then the game): the game's own
scooter and commuter motorcycle (tools/twowheeler.py, upright, not on the stand) with a seated rider
(tools/humans/street_people.py, the "ride" pose) whose hands are on the grips, and a helmet (full-face for the
motorcycle riders, open-face for the scooter riders), in a few colours.

    Blender --python tools/riders.py -- --scene                     (opens the line-up in Blender's window)
    Blender -b --python tools/riders.py -- --preview previews/riders/riders.jpg
    Blender -b --python tools/riders.py -- --export godot/assets/vehicles      (ride_0.glb ..)
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import fleet as F  # noqa: E402
import twowheeler as TW  # noqa: E402

PEOPLE = os.path.join(HERE, "..", "godot", "assets", "people")
# kind, paint index, rider, helmet colour, full-face
COMBOS = [("motorcycle", 0, "rider_man_blue", (0.05, 0.05, 0.06), True),
          ("motorcycle", 1, "rider_man_cream", (0.75, 0.1, 0.08), True),
          ("scooter", 1, "rider_woman_salwar", (0.92, 0.92, 0.9), False),
          ("scooter", 2, "rider_man_cream", (0.1, 0.2, 0.55), False)]
SEAT = {"motorcycle": (-0.13, 0.93), "scooter": (-0.2, 0.86)}       # x of the rider's hips, seat top z
GRIP = {"motorcycle": (0.52, 1.10), "scooter": (0.45, 1.06)}


def helmet(head_top, centre_xy, colour, full):
    """A helmet shell over the head: a slightly flattened dome, a dark visor in front (full-face: a chin guard
    too); facing +X."""
    shell = F.make_mat("Helmet %.2f %.2f %.2f" % colour, colour, rough=0.25)
    visor = F.make_mat("Visor", (0.02, 0.02, 0.025), rough=0.08)
    bm = bmesh.new()
    c = Vector((centre_xy[0], centre_xy[1], head_top - 0.115))
    bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=14, radius=0.135,
                              matrix=Matrix.Translation(c) @ Matrix.Diagonal((1.15, 0.92, 1.0, 1.0)))
    # cut the lower face away for an open-face helmet: drop the verts below the brow at the front
    if not full:
        gone = [v for v in bm.verts if v.co.z < c.z - 0.03 and v.co.x > c.x + 0.02]
        bmesh.ops.delete(bm, geom=gone, context='VERTS')
    for f in bm.faces:
        f.smooth = True
        mid = f.calc_center_median()
        f.material_index = 1 if (mid.x > c.x + 0.09 and abs(mid.z - (c.z - 0.01)) < 0.06) else 0
    me = bpy.data.meshes.new("Helmet")
    bm.to_mesh(me)
    bm.free()
    ob = F.link(bpy.data.objects.new("Helmet", me))
    me.materials.append(shell)
    me.materials.append(visor)
    return ob


def seat_rider(name, kind):
    """Import the rider, turn him to face +X and sit him on the seat with his hands at the grips."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(os.path.join(PEOPLE, "street_%s.glb" % name)))
    parts = [o for o in bpy.data.objects if o not in before and o.type == 'MESH']
    for o in parts:
        o.matrix_world = Matrix.Rotation(math.pi / 2, 4, 'Z') @ o.matrix_world      # -Y (his front) → +X
    bpy.context.view_layer.update()
    vs = [o.matrix_world @ v.co for o in parts for v in o.data.vertices]
    x0, x1 = min(v.x for v in vs), max(v.x for v in vs)
    rear = [v for v in vs if v.x < x0 + (x1 - x0) * 0.3]
    butt_z = min(v.z for v in rear)
    butt_x = sum(v.x for v in rear) / len(rear)
    sx, sz = SEAT[kind]
    move = Vector((sx - butt_x, 0.0, sz - butt_z + 0.02))
    for o in parts:
        o.location += move
    bpy.context.view_layer.update()
    vs = [o.matrix_world @ v.co for o in parts for v in o.data.vertices]
    top = max(v.z for v in vs)
    head = [v for v in vs if v.z > top - 0.12]
    hx = sum(v.x for v in head) / len(head)
    hy = sum(v.y for v in head) / len(head)
    print("RIDER", name, kind, "hands at x=%.2f (grip %.2f)" % (max(v.x for v in vs), GRIP[kind][0]),
          "head top %.2f" % top, flush=True)
    return parts, top, (hx, hy)


def combo(i, at=(0, 0, 0), rz=0.0):
    kind, paint, rider, hcol, full = COMBOS[i]
    root = TW.build(kind, paint, (0, 0, 0), 0.0)
    root.rotation_euler = (0, 0, 0)                                 # upright, riding
    bpy.context.view_layer.update()
    for o in list(root.children_recursive):                          # riding: the side stand is up
        if o.type != 'MESH' or "Wheel" in o.name or "Tyre" in o.name or "Rim" in o.name:
            continue
        low = min((o.matrix_world @ Vector(c)).z for c in o.bound_box)
        if o.name.startswith("Stand") or low < 0.06:
            print("REMOVED", o.name, round(low, 3), flush=True)
            bpy.data.objects.remove(o, do_unlink=True)
    parts, top, hxy = seat_rider(rider, kind)
    parts.append(helmet(top, hxy, hcol, full))
    for o in parts:
        o.parent = root
        o.matrix_parent_inverse = root.matrix_world.inverted()
    root.location = at
    root.rotation_euler = (0, 0, rz)
    return root


def preview(out, render=True):
    F.reset()
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.samples = 64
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
    sc.render.resolution_x, sc.render.resolution_y = 1600, 900
    sc.render.image_settings.file_format = 'JPEG'
    sc.view_settings.view_transform = 'AgX'
    sc.view_settings.exposure = -0.5
    sc.world = bpy.data.worlds.new("Sky")
    sc.world.use_nodes = True
    sky = sc.world.node_tree.nodes.new("ShaderNodeTexSky")
    sky.sky_type = 'MULTIPLE_SCATTERING'
    sky.sun_elevation = math.radians(35)
    sky.sun_rotation = math.radians(-120)
    sc.world.node_tree.links.new(sky.outputs[0], sc.world.node_tree.nodes["Background"].inputs[0])
    sc.world.node_tree.nodes["Background"].inputs[1].default_value = 0.12
    F.box("Road", (0, 0, -0.05), (30, 14, 0.1), F.make_mat("Asphalt", (0.05, 0.05, 0.052), rough=0.85), bev=0)
    for k in range(-2, 3):
        F.box("Dash", (k * 6.0, 0, 0.002), (3.0, 0.15, 0.004), F.make_mat("Paint", (0.85, 0.85, 0.82)), bev=0)
    for i, (x, y) in enumerate(((-3.0, 1.6), (0.5, 2.4), (3.6, 1.3), (6.6, 2.6))):
        combo(i, (x, y, 0), 0.0)
    cam = F.link(bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam")))
    cam.data.lens = 35
    cam.location = (1.0, -6.5, 1.6)
    cam.rotation_euler = (Vector((1.6, 2.0, 1.0)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    sc.camera = cam
    if not render:                                  # --scene: leave it open in Blender to look at and adjust
        return
    os.makedirs(os.path.dirname(out), exist_ok=True)
    sc.render.filepath = out
    bpy.ops.render.render(write_still=True)
    print("RENDER", out, flush=True)
    cam.location = (-1.2, -2.6, 1.4)
    cam.rotation_euler = (Vector((-3.0, 1.6, 1.1)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    sc.render.filepath = out.replace(".jpg", "_close.jpg")
    bpy.ops.render.render(write_still=True)
    print("RENDER", sc.render.filepath, flush=True)


def export(out_dir):
    import export_life as EL
    for i in range(len(COMBOS)):
        F.reset()
        root = combo(i)
        meshes = [o for o in root.children_recursive if o.type == 'MESH']
        EL.export_objects(meshes, os.path.join(out_dir, "ride_%d.glb" % i))
        print("EXPORT ride_%d" % i, COMBOS[i][0], COMBOS[i][2], flush=True)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "--scene" in args:
        preview("", render=False)
    if "--preview" in args:
        preview(os.path.abspath(args[args.index("--preview") + 1]))
    if "--export" in args:
        export(os.path.abspath(args[args.index("--export") + 1]))
