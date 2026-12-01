"""Named vehicle study for The Mist Village (Blender-first, not game assets).

Study vehicles
--------------
* Range Rover L460, standard-wheelbase proportions — 5.05 × 2.05 × 1.87 m
* Volvo FH-style 4×2 Euro tractor with 13.6 m curtain trailer
* Volvo 9600 12.2 m Indian intercity coach — 12.20 × 2.60 × 3.80 m

This creates an editable proportional study only: no badges, logos, or game GLB
export.  It lets the art direction be approved before production topology,
interiors, UVs, LODs, animations, and Godot integration are begun.
"""

import bpy
import math
import os
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "previews", "vehicles", "named_vehicle_study")


def reset():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for data in (bpy.data.meshes, bpy.data.curves, bpy.data.materials,
                 bpy.data.lights, bpy.data.cameras):
        for item in list(data):
            if item.users == 0:
                data.remove(item)


def collection(name):
    c = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(c)
    return c


def move(obj, c):
    for old in list(obj.users_collection):
        old.objects.unlink(obj)
    c.objects.link(obj)
    return obj


def material(name, color, metallic=0.0, rough=0.5, emission=None, strength=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Metallic"].default_value = metallic
    b.inputs["Roughness"].default_value = rough
    if emission:
        for key in ("Emission Color", "Emission"):
            if key in b.inputs:
                b.inputs[key].default_value = (*emission, 1.0)
                break
        if "Emission Strength" in b.inputs:
            b.inputs["Emission Strength"].default_value = strength
    return m


def box(c, name, loc, size, mat, bevel=0.0, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = move(bpy.context.object, c)
    o.name = name
    o.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    o.data.materials.append(mat)
    if bevel:
        mod = o.modifiers.new("Panel radius", "BEVEL")
        mod.width = bevel
        mod.segments = 3
    return o


def cyl(c, name, loc, radius, depth, mat, rot=(0, 0, 0), verts=48):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth,
                                       location=loc, rotation=rot)
    o = move(bpy.context.object, c)
    o.name = name
    o.data.materials.append(mat)
    for p in o.data.polygons:
        p.use_smooth = True
    return o


def wheel(c, x, y, r, w, label, rim=0.72):
    # The torus leaves an honest tyre sidewall; large alloy faces are avoided so
    # all three studies look like vehicles that actually drive these roads.
    bpy.ops.mesh.primitive_torus_add(major_radius=r - w * 0.46, minor_radius=w * 0.46,
                                     major_segments=48, minor_segments=12,
                                     location=(x, y, r), rotation=(math.pi / 2, 0, 0))
    tyre = move(bpy.context.object, c)
    tyre.name = label + " tyre"
    tyre.scale = (1, 1, 1.22)
    tyre.data.materials.append(M_RUBBER)
    cyl(c, label + " rim", (x, y + math.copysign(w * 0.34, y), r), r * rim, w * 0.18,
        M_ALLOY, rot=(math.pi / 2, 0, 0), verts=36)
    cyl(c, label + " hub", (x, y + math.copysign(w * 0.46, y), r), r * 0.13, w * 0.22,
        M_BLACK, rot=(math.pi / 2, 0, 0), verts=24)


def title(c, body, y):
    font = bpy.data.curves.new(body, "FONT")
    font.body = body
    font.size = 0.22
    font.align_x = "CENTER"
    font.extrude = 0.004
    obj = bpy.data.objects.new(body, font)
    c.objects.link(obj)
    obj.location = (0, y, 0.012)
    obj.rotation_euler = (math.pi / 2, 0, 0)
    obj.data.materials.append(M_LABEL)


def range_rover(c):
    """The L460's reductionist full-size silhouette: a calm vertical front,
    long roof and blacked-out pillars—not a generic tall crossover."""
    paint = material("Range Rover study paint", (0.14, 0.17, 0.16), 0.72, 0.23)
    # 5.05 m body, 2.05 m wide; front points +X
    box(c, "Range Rover main body", (0, 0, 0.84), (5.05, 2.02, 1.00), paint, 0.14)
    box(c, "Range Rover clamshell bonnet", (1.68, 0, 1.34), (1.62, 1.93, 0.13), paint, 0.05)
    box(c, "Range Rover roof", (-0.42, 0, 1.84), (3.02, 1.88, 0.105), M_BLACK, 0.055)
    # The continuous glasshouse is deliberately tall, then broken with strong
    # B/C/D pillars so the car reads as an L460 rather than an anonymous SUV.
    box(c, "Range Rover side glass L", (-0.45, 0.995, 1.53), (3.10, 0.025, 0.62), M_GLASS, 0.012)
    box(c, "Range Rover side glass R", (-0.45, -0.995, 1.53), (3.10, 0.025, 0.62), M_GLASS, 0.012)
    box(c, "Range Rover windscreen", (1.13, 0, 1.55), (0.055, 1.83, 0.67), M_GLASS, 0.016,
        rot=(0, math.radians(-14), 0))
    box(c, "Range Rover rear glass", (-1.98, 0, 1.49), (0.055, 1.83, 0.56), M_GLASS, 0.016,
        rot=(0, math.radians(15), 0))
    for y in (-1.015, 1.015):
        for x, height, lean in ((0.92, 0.72, -13), (-0.12, 0.70, 0), (-1.38, 0.70, 9), (-1.98, 0.56, 15)):
            box(c, "Range Rover pillar", (x, y, 1.53), (0.09, 0.045, height), M_BLACK, 0.008,
                rot=(0, math.radians(lean), 0))
        box(c, "Range Rover shoulder line", (-0.3, y, 1.20), (3.92, 0.025, 0.025), M_ALLOY, 0.003)
        box(c, "Range Rover lower cladding", (-0.1, y, 0.45), (4.35, 0.06, 0.22), M_BLACK, 0.04)
        for x in (0.30, -0.94):
            box(c, "Range Rover flush handle", (x, y * 1.01, 0.90), (0.21, 0.025, 0.035), M_ALLOY, 0.012)
        box(c, "Range Rover mirror", (0.93, y * 1.065, 1.32), (0.18, 0.13, 0.10), M_BLACK, 0.04)
    # Front face, with a short, upright grille and fine horizontal lamps.
    box(c, "Range Rover grille", (2.53, 0, 0.93), (0.07, 1.24, 0.33), M_BLACK, 0.025)
    for z in (0.83, 0.91, 0.99, 1.07):
        box(c, "Range Rover grille blade", (2.57, 0, z), (0.016, 1.12, 0.014), M_ALLOY, 0.003)
    for y in (-0.68, 0.68):
        box(c, "Range Rover headlamp", (2.51, y, 1.23), (0.065, 0.42, 0.08), M_LED, 0.015)
    box(c, "Range Rover bumper", (2.50, 0, 0.46), (0.14, 1.82, 0.18), M_BLACK, 0.04)
    # Minimal rear graphic, long tailgate and real 20-inch-ish wheels.
    box(c, "Range Rover tail bar", (-2.53, 0, 1.12), (0.05, 1.52, 0.06), M_RED, 0.012)
    box(c, "Range Rover rear bumper", (-2.49, 0, 0.48), (0.13, 1.82, 0.18), M_BLACK, 0.04)
    for x, y, n in ((1.62, 0.89, "FL"), (1.62, -0.89, "FR"), (-1.47, 0.89, "RL"), (-1.47, -0.89, "RR")):
        wheel(c, x, y, 0.43, 0.26, "Range Rover " + n, 0.76)
    title(c, "RANGE ROVER L460 STUDY · 5.05 m", -2.2)


def euro_truck(c):
    """A real-scale, high-roof 4×2 long-haul tractor with a 13.6 m curtainsider.
    Its slab-sided trailer makes its length obvious before production details."""
    cab_paint = material("Euro truck cab paint", (0.10, 0.30, 0.45), 0.60, 0.27)
    tarp = material("Euro truck curtain", (0.17, 0.20, 0.21), 0.10, 0.45)
    # Tractor (front at +X), 3.7 m wheelbase.  Trailer couples behind it.
    box(c, "FH tractor cab", (2.22, 0, 2.05), (2.52, 2.45, 2.92), cab_paint, 0.18)
    box(c, "FH high roof", (1.95, 0, 3.55), (2.70, 2.37, 0.22), cab_paint, 0.07)
    box(c, "FH windscreen", (3.49, 0, 2.56), (0.07, 2.13, 1.14), M_GLASS, 0.025,
        rot=(0, math.radians(-8), 0))
    for y in (-1.235, 1.235):
        box(c, "FH side window", (2.52, y, 2.61), (1.46, 0.03, 0.90), M_GLASS, 0.015)
        box(c, "FH mirror arm", (3.25, y * 1.08, 2.50), (0.32, 0.035, 0.04), M_BLACK, 0.008)
        box(c, "FH mirror", (3.20, y * 1.16, 2.58), (0.17, 0.07, 0.42), M_BLACK, 0.035)
        box(c, "FH step", (2.25, y * 1.02, 0.88), (1.0, 0.18, 0.10), M_ALLOY, 0.012)
    # Grille, sun visor and roof spoiler create a clear Euro long-haul identity.
    box(c, "FH grille", (3.51, 0, 1.64), (0.07, 1.48, 0.75), M_BLACK, 0.03)
    for z in (1.35, 1.51, 1.67, 1.83):
        box(c, "FH grille slat", (3.55, 0, z), (0.014, 1.30, 0.025), M_ALLOY, 0.005)
    box(c, "FH sun visor", (3.58, 0, 3.15), (0.18, 2.42, 0.18), M_BLACK, 0.025)
    box(c, "FH bumper", (3.54, 0, 0.78), (0.18, 2.30, 0.28), M_BLACK, 0.05)
    for y in (-0.87, 0.87):
        box(c, "FH headlamp", (3.54, y, 1.16), (0.09, 0.36, 0.20), M_LED, 0.018)
    box(c, "Tractor chassis", (0.1, 0, 0.88), (6.0, 1.05, 0.22), M_BLACK, 0.02)
    box(c, "Fifth wheel", (-0.55, 0, 1.10), (0.75, 1.10, 0.08), M_ALLOY, 0.03)
    # 13.6m trailer from x=-1.1 through -14.7.  Curtains, roof and rails create
    # much stronger travel-scale readability than the existing local lorry.
    box(c, "Curtainsider frame", (-8.0, 0, 2.35), (13.6, 2.55, 3.35), tarp, 0.07)
    box(c, "Curtainsider roof", (-8.0, 0, 4.10), (13.74, 2.64, 0.16), M_WHITE, 0.04)
    for y in (-1.30, 1.30):
        box(c, "Curtainsider rail", (-8.0, y, 0.84), (13.70, 0.05, 0.10), M_ALLOY, 0.01)
        for x in (-14.40, -12.2, -10.0, -7.8, -5.6, -3.4, -1.22):
            box(c, "Curtainsider upright", (x, y, 2.40), (0.08, 0.04, 3.10), M_ALLOY, 0.006)
    box(c, "Trailer rear door", (-14.82, 0, 2.32), (0.08, 2.44, 3.16), M_WHITE, 0.025)
    for x, y, n in ((2.35, 1.08, "tractor FL"), (2.35, -1.08, "tractor FR"),
                    (-1.33, 1.08, "tractor RL"), (-1.33, -1.08, "tractor RR"),
                    (-11.7, 1.10, "trailer 1L"), (-11.7, -1.10, "trailer 1R"),
                    (-13.0, 1.10, "trailer 2L"), (-13.0, -1.10, "trailer 2R")):
        wheel(c, x, y, 0.52, 0.34, "FH " + n, 0.65)
    title(c, "EURO 4×2 TRACTOR + 13.6 m CURTAINSIDER", -2.0)


def volvo_9600(c):
    """Volvo 9600 12.2m coach massing: high luggage floor, large swept screen,
    a low window belt and two real 22.5in axle positions."""
    paint = material("Volvo coach blue", (0.035, 0.16, 0.38), 0.62, 0.25)
    stripe = material("Volvo coach silver", (0.62, 0.66, 0.67), 0.82, 0.22)
    # Correct 12.2 m / 2.6 m / 3.8 m envelope. Front at +X.
    box(c, "9600 lower body", (0, 0, 1.60), (12.20, 2.60, 2.55), paint, 0.14)
    box(c, "9600 roof", (0, 0, 3.70), (11.85, 2.51, 0.20), paint, 0.09)
    box(c, "9600 windscreen", (6.11, 0, 2.70), (0.08, 2.38, 1.45), M_GLASS, 0.025,
        rot=(0, math.radians(-11), 0))
    box(c, "9600 rear screen", (-6.11, 0, 2.72), (0.08, 2.35, 1.22), M_GLASS, 0.025,
        rot=(0, math.radians(8), 0))
    # Individual large windows and slim pillars, not one long black rectangle.
    for y in (-1.305, 1.305):
        for x in (-4.88, -3.70, -2.52, -1.34, -0.16, 1.02, 2.20, 3.38, 4.56):
            box(c, "9600 side window", (x, y, 2.73), (1.05, 0.028, 0.92), M_GLASS, 0.012)
        box(c, "9600 luggage stripe", (-0.2, y, 1.48), (11.25, 0.035, 0.13), stripe, 0.008)
        box(c, "9600 lower skirt", (-0.2, y, 0.75), (11.60, 0.05, 0.22), M_BLACK, 0.03)
    # Front lamps, an air intake and luggage-bay seams make it readable as a
    # modern intercity coach even before high-density detailing.
    box(c, "9600 destination display", (6.15, 0, 3.36), (0.055, 1.50, 0.23), M_BLACK, 0.012)
    for y in (-0.91, 0.91):
        box(c, "9600 headlamp", (6.14, y, 1.45), (0.08, 0.38, 0.25), M_LED, 0.02)
    box(c, "9600 front intake", (6.14, 0, 0.90), (0.07, 1.20, 0.36), M_BLACK, 0.02)
    box(c, "9600 rear light bar", (-6.15, 0, 1.80), (0.06, 1.68, 0.08), M_RED, 0.015)
    for x in (-4.90, -2.90, -0.90, 1.10, 3.10):
        box(c, "9600 luggage door seam", (x, 1.32, 1.12), (0.025, 0.02, 0.70), M_BLACK, 0.003)
        box(c, "9600 luggage door seam", (x, -1.32, 1.12), (0.025, 0.02, 0.70), M_BLACK, 0.003)
    for x, y, n in ((3.50, 1.10, "FL"), (3.50, -1.10, "FR"), (-2.70, 1.10, "RL"), (-2.70, -1.10, "RR")):
        wheel(c, x, y, 0.52, 0.34, "9600 " + n, 0.66)
    title(c, "VOLVO 9600 12.2 m COACH STUDY · 2.60 m × 3.80 m", -2.0)


def point_camera(camera, origin, length, height):
    camera.location = origin + Vector((length * 1.05, -length * 0.88, height * 1.35))
    target = origin + Vector((0, 0, height * 0.52))
    camera.rotation_euler = (target - camera.location).to_track_quat("-Z", "Y").to_euler()


reset()
M_BLACK = material("Black trim", (0.012, 0.016, 0.015), 0.18, 0.42)
M_GLASS = material("Deep glazing", (0.008, 0.018, 0.022), 0.12, 0.11)
M_ALLOY = material("Satin alloy", (0.42, 0.45, 0.45), 0.93, 0.22)
M_RUBBER = material("Road rubber", (0.008, 0.010, 0.010), 0.0, 0.80)
M_LED = material("White LED", (0.80, 0.90, 0.93), 0.05, 0.10, emission=(0.8, 0.95, 1.0), strength=3.0)
M_RED = material("Red lamp", (0.50, 0.006, 0.004), 0.05, 0.12, emission=(1.0, 0.01, 0.003), strength=2.0)
M_WHITE = material("Coach white", (0.70, 0.73, 0.73), 0.2, 0.35)
M_LABEL = material("Study labels", (0.72, 0.86, 0.80), 0.0, 0.35, emission=(0.12, 0.24, 0.18), strength=0.3)
M_FLOOR = material("Studio floor", (0.035, 0.046, 0.042), 0.0, 0.32)

floor = box(bpy.context.scene.collection, "Studio ground", (0, 0, -0.08), (42, 32, 0.10), M_FLOOR)
RR = collection("01 Range Rover L460 — unbadged study")
FH = collection("02 Volvo FH — unbadged Euro truck study")
B9600 = collection("03 Volvo 9600 — unbadged coach study")
range_rover(RR)
euro_truck(FH)
volvo_9600(B9600)

# neutral studio lighting, chosen to expose panel proportion rather than flatter it
for name, loc, energy, size, colour in (
    ("Key", (10, -12, 12), 4200, 7.0, (0.84, 0.94, 0.88)),
    ("Fill", (-10, 9, 8), 3600, 6.0, (0.52, 0.70, 1.0)),
    ("Rim", (-12, -8, 7), 2200, 5.0, (1.0, 0.65, 0.38)),
):
    data = bpy.data.lights.new(name, "AREA")
    data.energy, data.shape, data.size, data.color = energy, "DISK", size, colour
    obj = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(obj)
    obj.location = loc

camera_data = bpy.data.cameras.new("Study camera")
camera_data.lens = 47
camera = bpy.data.objects.new("Study camera", camera_data)
bpy.context.scene.collection.objects.link(camera)
bpy.context.scene.camera = camera
scene = bpy.context.scene
scene.render.resolution_x, scene.render.resolution_y = 1280, 800
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "PNG"
try:
    scene.render.engine = "BLENDER_EEVEE_NEXT"
except TypeError:
    scene.render.engine = "BLENDER_EEVEE"
scene.world = bpy.data.worlds.new("Studio World") if scene.world is None else scene.world
scene.world.use_nodes = True
scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.050, 0.070, 0.060, 1)
scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.45
scene.view_settings.look = "AgX - Medium High Contrast"
scene.view_settings.exposure = 1.25
scene.view_settings.look = "AgX - Medium High Contrast"

os.makedirs(OUT, exist_ok=True)
studies = ((RR, 5.1, 1.87, "01_range_rover_l460.png"),
           (FH, 18.0, 4.0, "02_euro_truck.png"),
           (B9600, 12.2, 3.8, "03_volvo_9600.png"))
for active, length, height, filename in studies:
    for c in (RR, FH, B9600):
        c.hide_render = c != active
    point_camera(camera, Vector((0, 0, 0)), length, height)
    scene.render.filepath = os.path.join(OUT, filename)
    bpy.ops.render.render(write_still=True)

for c in (RR, FH, B9600):
    c.hide_render = False
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "named_vehicle_study.blend"))
print("VEHICLE_STUDY_SAVED", OUT)
