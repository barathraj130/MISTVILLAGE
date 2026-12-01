"""
Nilgiri Tourer — exterior design draft 01
==========================================

A review model, deliberately separate from the game asset.  It explores a more
believable player car for the Coimbatore → Kotagiri journey: a compact, practical
five-seat touring SUV rather than a luxury-coupe or an aggressive off-roader.

Run:
    /Applications/Blender.app/Contents/MacOS/Blender -b --python tools/nilgiri_tourer_draft.py

It writes:
    previews/vehicles/nilgiri_tourer_draft.blend
    previews/vehicles/nilgiri_tourer_draft_hero.png

Nothing under godot/assets is changed.  This is a Blender-first visual review
draft; geometry remains editable and is not game-exported.
"""

import bpy
import bmesh
import math
import os
from mathutils import Vector


# -----------------------------------------------------------------------------
# Design intent + proportion sheet
# -----------------------------------------------------------------------------
# A real-world, India-appropriate road-trip vehicle: 4.73 m long, 1.89 m wide,
# 1.72 m tall, 185 mm of ground clearance, 18-inch wheels.  The upright glass
# area improves sightlines on the ghat; the long wheelbase makes it feel planted
# rather than sporty.  Front is +X.
NAME = "Nilgiri Tourer"
PAINT = (0.095, 0.19, 0.145)         # misty shola green
ROOF = (0.018, 0.022, 0.021)
WHEEL_R = 0.365
FRONT_AXLE = 1.46
REAR_AXLE = -1.39
TRACK = 0.845
SEGS = 40

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "previews", "vehicles")
BLEND_OUT = os.path.join(OUT_DIR, "nilgiri_tourer_draft.blend")
RENDER_OUT = os.path.join(OUT_DIR, "nilgiri_tourer_draft_hero.png")


# -----------------------------------------------------------------------------
# Core Blender helpers
# -----------------------------------------------------------------------------
def reset_scene():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for collection in (bpy.data.meshes, bpy.data.curves, bpy.data.materials,
                       bpy.data.lights, bpy.data.cameras):
        for item in list(collection):
            if item.users == 0:
                collection.remove(item)


def link(obj, collection=None):
    (collection or bpy.context.scene.collection).objects.link(obj)
    return obj


def smooth(obj):
    if obj.type == "MESH":
        for poly in obj.data.polygons:
            poly.use_smooth = True


def bevel(obj, width=0.01, segments=3):
    mod = obj.modifiers.new("Edge softness", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    return obj


def mat(name, color, metallic=0.0, roughness=0.5, coat=0.0, emission=None, strength=0.0):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    bsdf = material.node_tree.nodes.get("Principled BSDF")

    def set_input(names, value):
        for n in names:
            if n in bsdf.inputs:
                bsdf.inputs[n].default_value = value
                break

    set_input(("Base Color",), (*color, 1.0))
    set_input(("Metallic",), metallic)
    set_input(("Roughness",), roughness)
    set_input(("Coat Weight", "Clearcoat"), coat)
    set_input(("Coat Roughness", "Clearcoat Roughness"), 0.08)
    if emission:
        set_input(("Emission Color", "Emission"), (*emission, 1.0))
        set_input(("Emission Strength",), strength)
    return material


def cube(name, loc, dimensions, material, bevel_width=0.0, rotation=(0.0, 0.0, 0.0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rotation)
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = dimensions
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(material)
    if bevel_width:
        bevel(obj, bevel_width)
    return obj


def cylinder(name, loc, radius, depth, material, rotation=(0.0, 0.0, 0.0), vertices=48):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth,
                                       location=loc, rotation=rotation)
    obj = bpy.context.object
    obj.name = name
    obj.data.materials.append(material)
    smooth(obj)
    return obj


def rounded_loft(name, keys, top_power=4.2, bottom_power=7.0):
    """Build a soft, production-car-like body from x-axis stations.

    Keys are (x, half_width, bottom_z, top_z, crown_dip).  A superellipse gives
    a stable, softly shouldered silhouette without hiding the architectural
    surfaces a concept review needs.
    """
    rings = []
    bm = bmesh.new()
    for x, half_width, lower, upper, dip in keys:
        ring = []
        centre = (lower + upper) * 0.5
        height = (upper - lower) * 0.5
        for i in range(SEGS):
            angle = math.tau * i / SEGS
            c, s = math.cos(angle), math.sin(angle)
            power = top_power if s >= 0 else bottom_power
            y = half_width * math.copysign(abs(c) ** (2.0 / power), c)
            z = centre + height * math.copysign(abs(s) ** (2.0 / power), s)
            if s > 0.0 and dip:
                z -= dip * math.exp(-((y / (half_width * 0.42)) ** 2)) * s
            ring.append(bm.verts.new((x, y, z)))
        rings.append(ring)
    for left, right in zip(rings, rings[1:]):
        for i in range(SEGS):
            j = (i + 1) % SEGS
            bm.faces.new((left[i], left[j], right[j], right[i]))
    for ring, end_x in ((rings[0], keys[0][0] + 0.025), (rings[-1], keys[-1][0] - 0.025)):
        centre = sum((v.co for v in ring), Vector()) / len(ring)
        centre.x = end_x
        cap = bm.verts.new(centre)
        for i in range(SEGS):
            bm.faces.new((ring[i], ring[(i + 1) % SEGS], cap))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = link(bpy.data.objects.new(name, mesh))
    smooth(obj)
    sub = obj.modifiers.new("Surface continuity", "SUBSURF")
    sub.levels = 2
    sub.render_levels = 2
    return obj


def curve_tube(name, points, radius, material, bevel_resolution=3):
    curve = bpy.data.curves.new(name, "CURVE")
    curve.dimensions = "3D"
    curve.bevel_depth = radius
    curve.bevel_resolution = bevel_resolution
    spline = curve.splines.new("BEZIER")
    spline.bezier_points.add(len(points) - 1)
    for bp, point in zip(spline.bezier_points, points):
        bp.co = point
        bp.handle_left_type = "AUTO"
        bp.handle_right_type = "AUTO"
    obj = link(bpy.data.objects.new(name, curve))
    obj.data.materials.append(material)
    return obj


# -----------------------------------------------------------------------------
# Materials
# -----------------------------------------------------------------------------
reset_scene()
M_PAINT = mat("Shola Green metallic", PAINT, metallic=0.72, roughness=0.24, coat=0.8)
M_ROOF = mat("Graphite roof", ROOF, metallic=0.35, roughness=0.23, coat=0.65)
M_GLASS = mat("Smoked glass", (0.012, 0.02, 0.019), metallic=0.0, roughness=0.12, coat=0.95)
M_TRIM = mat("Satin black", (0.018, 0.022, 0.021), metallic=0.15, roughness=0.38)
M_CLAD = mat("Warm black cladding", (0.034, 0.042, 0.038), metallic=0.0, roughness=0.58)
M_METAL = mat("Satin alloy", (0.36, 0.38, 0.36), metallic=0.95, roughness=0.25)
M_TYRE = mat("Tyre rubber", (0.012, 0.014, 0.013), roughness=0.72)
M_LAMP = mat("Daylight LED", (0.75, 0.88, 0.84), roughness=0.12,
             emission=(0.70, 1.0, 0.90), strength=4.5)
M_TAIL = mat("Tail light", (0.44, 0.006, 0.004), roughness=0.14,
             emission=(1.0, 0.01, 0.005), strength=3.0)
M_INDICATOR = mat("Amber indicator", (0.80, 0.18, 0.01), roughness=0.14,
                  emission=(1.0, 0.13, 0.0), strength=2.2)
M_INTERIOR = mat("Interior charcoal", (0.045, 0.052, 0.048), roughness=0.62)
M_LEATHER = mat("Seat slate", (0.12, 0.15, 0.14), roughness=0.44)
M_WOOD = mat("Eucalyptus trim", (0.17, 0.095, 0.045), metallic=0.0, roughness=0.36)
M_STUDIO = mat("Studio floor", (0.050, 0.060, 0.056), roughness=0.34)
M_TEXT = mat("Draft typography", (0.82, 0.87, 0.82), metallic=0.0, roughness=0.38,
             emission=(0.18, 0.24, 0.21), strength=0.35)


# -----------------------------------------------------------------------------
# Editable exterior concept
# -----------------------------------------------------------------------------
# Lower structure: planted stance, restrained overhangs, wheel arch space for
# real suspension travel and rough ghat roads.
BODY_KEYS = [
    (2.43, 0.64, 0.32, 0.70, 0.00),
    (2.34, 0.88, 0.26, 0.86, 0.04),
    (2.08, 0.96, 0.23, 0.98, 0.075),
    (1.63, 0.98, 0.22, 1.03, 0.065),
    (0.72, 0.97, 0.22, 1.08, 0.035),
    (-0.55, 0.98, 0.22, 1.10, 0.00),
    (-1.57, 0.97, 0.24, 1.08, 0.00),
    (-2.10, 0.94, 0.28, 1.02, 0.00),
    (-2.35, 0.84, 0.34, 0.91, 0.00),
    (-2.42, 0.64, 0.43, 0.78, 0.00),
]
body = rounded_loft("Tourer_Body", BODY_KEYS)
body.data.materials.append(M_PAINT)

# Wheel wells are deliberately round and robust.  Keeping cutters visible in
# the Outliner makes their clearances easy to judge in the next design pass.
for axle, label in ((FRONT_AXLE, "Front"), (REAR_AXLE, "Rear")):
    for side, suffix in ((1, "L"), (-1, "R")):
        cutter = cylinder("WheelWell_%s_%s" % (label, suffix),
                          (axle, side * 0.99, WHEEL_R), WHEEL_R + 0.065, 0.52,
                          M_CLAD, rotation=(math.pi * 0.5, 0.0, 0.0), vertices=64)
        cutter.display_type = "WIRE"
        cutter.hide_render = True
        boolean = body.modifiers.new("Wheel arch %s %s" % (label, suffix), "BOOLEAN")
        boolean.operation = "DIFFERENCE"
        boolean.solver = "EXACT"
        boolean.object = cutter

# Greenhouse: tall and airy rather than a low, fashion-led coupe roofline.
CABIN_KEYS = [
    (1.18, 0.81, 0.98, 1.18, 0.0),
    (0.93, 0.80, 0.98, 1.49, 0.0),
    (0.48, 0.79, 0.98, 1.68, 0.0),
    (-0.45, 0.79, 0.98, 1.73, 0.0),
    (-1.18, 0.78, 0.98, 1.70, 0.0),
    (-1.82, 0.75, 0.98, 1.55, 0.0),
    (-2.08, 0.68, 0.98, 1.25, 0.0),
]
glass = rounded_loft("Tourer_Glasshouse", CABIN_KEYS, top_power=5.2, bottom_power=8.0)
glass.data.materials.append(M_GLASS)

# Roof floating above a dark glass band, deliberately long to give rear-seat
# passengers a proper cabin rather than a pinched fastback.
roof = cube("Floating roof", (-0.46, 0.0, 1.73), (2.83, 1.54, 0.075), M_ROOF, 0.04)

# Frame language: clean pillars and a warm-metal belt line, without imitating a
# real badge or brand.  The pillar height is varied with the greenhouse.
for side in (-1, 1):
    y = side * 0.805
    for x, z, width, height, lean in (
        (0.96, 1.35, 0.075, 0.72, -0.25),  # A
        (0.20, 1.37, 0.085, 0.79, 0.02),   # B
        (-1.34, 1.35, 0.105, 0.77, 0.20),  # C
        (-1.94, 1.23, 0.11, 0.49, 0.42),   # D
    ):
        cube("Pillar", (x, y, z), (width, 0.045, height), M_ROOF, 0.012,
             rotation=(0.0, lean * side, 0.0))
    cube("Beltline", (-0.42, side * 0.87, 1.00), (3.27, 0.027, 0.028), M_METAL, 0.006)
    cube("Lower cladding", (-0.02, side * 0.97, 0.45), (3.35, 0.055, 0.19), M_CLAD, 0.035)
    # Door separation and flush handles make the side read as a coherent, useful
    # five-door surface instead of a generic smooth blob.
    for x, height in ((0.64, 0.66), (-0.46, 0.70), (-1.39, 0.58)):
        cube("Door shut", (x, side * 0.982, 0.72), (0.014, 0.013, height), M_TRIM, 0.002)
    for x in (0.24, -0.96):
        cube("Flush pull", (x, side * 0.986, 0.80), (0.24, 0.024, 0.035), M_METAL, 0.014)
    # Mirrors sit low enough to feel practical, high enough to leave the front
    # side window open on a twisting hill road.
    mirror = cube("Mirror housing", (0.93, side * 1.055, 1.18), (0.18, 0.13, 0.10), M_ROOF, 0.045)
    cube("Mirror glass", (0.94, side * 1.122, 1.18), (0.115, 0.009, 0.064), M_GLASS, 0.008)
    curve_tube("Mirror stalk", [(0.89, side * 0.83, 1.10), (0.94, side * 1.00, 1.14)], 0.022, M_ROOF)

# Utility-led roof rails, a detail that makes the concept read as a real touring
# car capable of luggage and wet-weather travel.
for side in (-1, 1):
    curve_tube("Roof rail", [(0.66, side * 0.70, 1.82), (-1.52, side * 0.70, 1.82)], 0.027, M_METAL)
    for x in (0.55, -1.39):
        cube("Rail foot", (x, side * 0.70, 1.77), (0.12, 0.07, 0.055), M_TRIM, 0.012)


# -----------------------------------------------------------------------------
# Front and rear identities
# -----------------------------------------------------------------------------
# A calm, low grille for cooling; the high lamps and wide lower intake keep the
# face legible in monsoon rain without becoming a pseudo-luxury grille.
cube("Front grille", (2.435, 0.0, 0.72), (0.075, 1.18, 0.26), M_TRIM, 0.028)
for z in (0.64, 0.70, 0.76):
    cube("Grille blade", (2.478, 0.0, z), (0.018, 1.06, 0.015), M_METAL, 0.004)
cube("Lower intake", (2.425, 0.0, 0.44), (0.07, 1.50, 0.12), M_CLAD, 0.024)
cube("Front protector", (2.405, 0.0, 0.31), (0.07, 1.18, 0.052), M_METAL, 0.012)
for side in (-1, 1):
    cube("Headlight", (2.385, side * 0.68, 0.99), (0.075, 0.44, 0.075), M_LAMP, 0.025)
    cube("DRL signature", (2.43, side * 0.76, 0.90), (0.047, 0.19, 0.032), M_LAMP, 0.011)
    cube("Front indicator", (2.435, side * 0.92, 0.71), (0.045, 0.06, 0.030), M_INDICATOR, 0.008)

# A quiet full-width rear lamp is more practical and mature than an elaborate
# graphic.  It follows the tailgate's upright form to preserve cargo volume.
cube("Rear light bar", (-2.435, 0.0, 1.00), (0.040, 1.38, 0.052), M_TAIL, 0.014)
for side in (-1, 1):
    cube("Rear lamp", (-2.41, side * 0.72, 1.00), (0.062, 0.24, 0.20), M_TAIL, 0.022)
    cube("Rear indicator", (-2.443, side * 0.80, 0.90), (0.030, 0.08, 0.035), M_INDICATOR, 0.006)
cube("Rear protector", (-2.43, 0.0, 0.36), (0.065, 1.12, 0.052), M_METAL, 0.012)
cube("Rear lower cladding", (-2.39, 0.0, 0.47), (0.07, 1.52, 0.14), M_CLAD, 0.025)


# -----------------------------------------------------------------------------
# Wheels: real-ish 18-inch road-biased all-terrain proportions
# -----------------------------------------------------------------------------
def build_wheel(name, position, outward):
    root = link(bpy.data.objects.new(name, None))
    root.location = position
    if not outward:
        root.rotation_euler = (0.0, 0.0, math.pi)

    def child(obj, material):
        obj.parent = root
        obj.data.materials.append(material)
        smooth(obj)
        return obj

    # A more believable tyre sidewall avoids the oversized-wheel effect of the
    # current sports-oriented concepts.
    bpy.ops.mesh.primitive_torus_add(major_radius=WHEEL_R - 0.095, minor_radius=0.098,
                                     major_segments=64, minor_segments=16,
                                     rotation=(math.pi * 0.5, 0.0, 0.0))
    tyre = bpy.context.object
    tyre.name = "All-road tyre"
    tyre.scale = (1.0, 1.0, 1.28)
    child(tyre, M_TYRE)

    bpy.ops.mesh.primitive_cylinder_add(vertices=64, radius=WHEEL_R - 0.115, depth=0.205,
                                        rotation=(math.pi * 0.5, 0.0, 0.0))
    barrel = bpy.context.object
    barrel.name = "Alloy barrel"
    child(barrel, M_TRIM)
    cylinder("Brake disc", (0.0, 0.025, 0.0), WHEEL_R - 0.15, 0.025, M_METAL,
             rotation=(math.pi * 0.5, 0.0, 0.0), vertices=48).parent = root
    # Five broad, easy-to-read spokes—functional, quiet, and distinct from the
    # fine-spoke SUV / coupe wheels already in the project.
    for i in range(5):
        theta = math.tau * i / 5.0 + math.radians(18)
        x, z = math.sin(theta), math.cos(theta)
        spoke = cube("Alloy spoke", (0.0, 0.125, 0.0), (0.055, 0.032, WHEEL_R * 1.22), M_METAL, 0.012,
                     rotation=(0.0, theta, 0.0))
        spoke.parent = root
    hub = cylinder("Hub", (0.0, 0.15, 0.0), 0.075, 0.042, M_METAL,
                   rotation=(math.pi * 0.5, 0.0, 0.0), vertices=32)
    hub.parent = root
    return root


build_wheel("Wheel_FL", (FRONT_AXLE, TRACK, WHEEL_R), True)
build_wheel("Wheel_FR", (FRONT_AXLE, -TRACK, WHEEL_R), False)
build_wheel("Wheel_RL", (REAR_AXLE, TRACK, WHEEL_R), True)
build_wheel("Wheel_RR", (REAR_AXLE, -TRACK, WHEEL_R), False)


# -----------------------------------------------------------------------------
# A readable cabin, added only for the design review (not an export interior).
# -----------------------------------------------------------------------------
for side in (-1, 1):
    # front seat back + cushion
    cube("Front seat", (0.10, side * 0.42, 0.89), (0.54, 0.40, 0.46), M_LEATHER, 0.05,
         rotation=(0.0, math.radians(-8), 0.0))
    cube("Front cushion", (0.43, side * 0.42, 0.66), (0.64, 0.42, 0.14), M_LEATHER, 0.045)
    cube("Rear bench", (-1.05, side * 0.40, 0.84), (0.52, 0.45, 0.36), M_LEATHER, 0.05,
         rotation=(0.0, math.radians(10), 0.0))
cube("Dashboard", (0.96, 0.0, 0.98), (0.28, 1.34, 0.27), M_INTERIOR, 0.05)
cube("Dash wood", (1.085, 0.0, 1.08), (0.024, 0.80, 0.055), M_WOOD, 0.012)
cube("Center display", (1.12, 0.0, 1.11), (0.026, 0.34, 0.20), M_TRIM, 0.01)
cube("Center display glow", (1.137, 0.0, 1.11), (0.006, 0.29, 0.145), M_LAMP, 0.006)

# right-hand drive, appropriate to the setting
bpy.ops.mesh.primitive_torus_add(major_radius=0.17, minor_radius=0.017,
                                 major_segments=32, minor_segments=10,
                                 location=(0.82, -0.43, 1.02), rotation=(0.0, math.pi * 0.5, 0.0))
wheel = bpy.context.object
wheel.name = "Steering wheel"
wheel.data.materials.append(M_TRIM)
for angle in (0.0, math.tau / 3.0, -math.tau / 3.0):
    spoke = cube("Steering spoke", (0.82, -0.43, 1.02), (0.03, 0.025, 0.23), M_TRIM, 0.008,
                 rotation=(0.0, angle, 0.0))


# -----------------------------------------------------------------------------
# Review board, studio and camera
# -----------------------------------------------------------------------------
floor = cube("Studio floor", (0.0, 0.0, -0.065), (16.0, 16.0, 0.10), M_STUDIO)

def add_text(body, location, size, material, align="LEFT"):
    curve = bpy.data.curves.new(body, "FONT")
    curve.body = body
    curve.align_x = align
    curve.size = size
    curve.extrude = 0.003
    obj = link(bpy.data.objects.new(body, curve))
    obj.location = location
    obj.rotation_euler = (math.pi * 0.5, 0.0, 0.0)
    obj.data.materials.append(material)
    return obj

# Text sits on the floor plane as a small design-review caption, not a fictional
# badge on the vehicle.
add_text("NILGIRI TOURER", (-4.2, -3.05, 0.012), 0.34, M_TEXT)
add_text("draft 01  ·  a calmer, capable Coimbatore–Kotagiri tourer", (-4.2, -3.46, 0.012), 0.12, M_TEXT)

target = link(bpy.data.objects.new("Camera target", None))
target.location = (0.0, 0.0, 0.92)

def area_light(name, location, energy, size, color):
    data = bpy.data.lights.new(name, "AREA")
    data.energy = energy
    data.shape = "DISK"
    data.size = size
    data.color = color
    obj = link(bpy.data.objects.new(name, data))
    obj.location = location
    constraint = obj.constraints.new("TRACK_TO")
    constraint.target = target
    constraint.track_axis = "TRACK_NEGATIVE_Z"
    constraint.up_axis = "UP_Y"
    return obj

area_light("Key softbox", (3.4, -5.0, 5.6), 1200, 5.0, (0.80, 0.92, 0.84))
area_light("Warm edge", (-4.5, 2.6, 3.2), 850, 3.0, (1.0, 0.66, 0.42))
area_light("Cool fill", (2.0, 4.6, 2.3), 600, 3.5, (0.44, 0.70, 1.0))

camera_data = bpy.data.cameras.new("Hero camera")
camera_data.lens = 58
camera = link(bpy.data.objects.new("Hero camera", camera_data))
camera.location = (7.1, -6.6, 3.0)
constraint = camera.constraints.new("TRACK_TO")
constraint.target = target
constraint.track_axis = "TRACK_NEGATIVE_Z"
constraint.up_axis = "UP_Y"
bpy.context.scene.camera = camera

scene = bpy.context.scene
# Blender 4.x called the real-time engine EEVEE Next; Blender 5.x exposes it
# again as BLENDER_EEVEE.  Select the installed enum rather than assuming one.
try:
    scene.render.engine = "BLENDER_EEVEE_NEXT"
except TypeError:
    scene.render.engine = "BLENDER_EEVEE"
scene.render.resolution_x = 1800
scene.render.resolution_y = 1125
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.render.filepath = RENDER_OUT
scene.render.film_transparent = False
scene.render.image_settings.color_depth = "8"
scene.world = bpy.data.worlds.new("Studio world") if scene.world is None else scene.world
scene.world.use_nodes = True
background = scene.world.node_tree.nodes.get("Background")
background.inputs[0].default_value = (0.018, 0.027, 0.024, 1.0)
background.inputs[1].default_value = 0.28
scene.view_settings.look = "AgX - Medium High Contrast"

os.makedirs(OUT_DIR, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUT)
bpy.ops.render.render(write_still=True)
print("DRAFT_SAVED", BLEND_OUT)
print("PREVIEW_RENDERED", RENDER_OUT)
