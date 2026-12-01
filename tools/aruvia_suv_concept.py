"""Aruvia S1 — original player SUV exterior draft.

This is a clean-sheet, unbranded vehicle for The Mist Village.  It is not based
on the earlier Range Rover study and does not export any game asset.  The goal
of this pass is one believable original hero vehicle before the truck and coach
are given the same design language.
"""

import bpy
import bmesh
import math
import os
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "previews", "vehicles", "aruvia_s1")


def reset():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for blocks in (bpy.data.meshes, bpy.data.materials, bpy.data.curves,
                   bpy.data.lights, bpy.data.cameras):
        for block in list(blocks):
            if block.users == 0:
                blocks.remove(block)


def link(obj):
    bpy.context.scene.collection.objects.link(obj)
    return obj


def mat(name, color, metallic=0.0, rough=0.5, coat=0.0, emission=None, strength=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    def put(names, value):
        for n in names:
            if n in bsdf.inputs:
                bsdf.inputs[n].default_value = value
                return
    put(("Base Color",), (*color, 1.0))
    put(("Metallic",), metallic)
    put(("Roughness",), rough)
    put(("Coat Weight", "Clearcoat"), coat)
    if emission:
        put(("Emission Color", "Emission"), (*emission, 1.0))
        put(("Emission Strength",), strength)
    return m


def smooth(obj):
    for p in obj.data.polygons:
        p.use_smooth = True


def bevel(obj, width, segments=3):
    mod = obj.modifiers.new("Edge softness", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"


def box(name, loc, dims, material, edge=0.0, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = dims
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(material)
    if edge:
        bevel(obj, edge)
    return obj


def custom_panel(name, points, material, bevel_width=0.008):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(points, [], [list(range(len(points)))])
    mesh.materials.append(material)
    mesh.update()
    obj = link(bpy.data.objects.new(name, mesh))
    if bevel_width:
        bevel(obj, bevel_width, 2)
    return obj


def loft(name, stations, material, segments=44):
    """Soft but planted automotive shell from full-width x-axis stations.
    Station: x, half-width, low z, high z, shoulder pinch."""
    bm = bmesh.new()
    rings = []
    for x, hw, low, high, pinch in stations:
        ring = []
        centre, h = (low + high) * .5, (high - low) * .5
        for i in range(segments):
            a = math.tau * i / segments
            co, si = math.cos(a), math.sin(a)
            power = 4.2 if si >= 0 else 7.5
            y = hw * math.copysign(abs(co) ** (2 / power), co)
            z = centre + h * math.copysign(abs(si) ** (2 / power), si)
            if si > 0:
                z -= pinch * math.exp(-((y / (hw * .42)) ** 2)) * si
            ring.append(bm.verts.new((x, y, z)))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for i in range(segments):
            j = (i + 1) % segments
            bm.faces.new((a[i], a[j], b[j], b[i]))
    for ring, x in ((rings[0], stations[0][0] + .04), (rings[-1], stations[-1][0] - .04)):
        centre = sum((v.co for v in ring), Vector()) / len(ring)
        centre.x = x
        cap = bm.verts.new(centre)
        for i in range(segments):
            bm.faces.new((ring[i], ring[(i + 1) % segments], cap))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = link(bpy.data.objects.new(name, mesh))
    obj.data.materials.append(material)
    smooth(obj)
    sub = obj.modifiers.new("Surface continuity", "SUBSURF")
    sub.levels = 2
    sub.render_levels = 2
    return obj


def wheel(x, y, name):
    root = link(bpy.data.objects.new(name, None))
    root.location = (x, y, R)
    bpy.ops.mesh.primitive_torus_add(major_radius=R - .102, minor_radius=.102,
                                     major_segments=64, minor_segments=16,
                                     rotation=(math.pi / 2, 0, 0))
    tyre = bpy.context.object
    tyre.name = name + " tyre"
    tyre.scale = (1, 1, 1.24)
    tyre.data.materials.append(M_RUBBER)
    tyre.parent = root
    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=R - .14, depth=.22,
                                        rotation=(math.pi / 2, 0, 0))
    rim = bpy.context.object
    rim.name = name + " rim"
    rim.data.materials.append(M_ALLOY)
    rim.parent = root
    for k in range(6):
        angle = math.tau * k / 6 + math.radians(12)
        spoke = box(name + " spoke", (0, .125, 0), (.055, .03, R * 1.18), M_ALLOY, .012,
                    rot=(0, angle, 0))
        spoke.parent = root
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=.085, depth=.04,
                                        location=(0, .145, 0), rotation=(math.pi / 2, 0, 0))
    hub = bpy.context.object
    hub.data.materials.append(M_GUNMETAL)
    hub.parent = root
    return root


reset()
# Original family palette: deep teal metallic, warm alloy, one thin amber marker.
M_PAINT = mat("Aruvia deep teal", (.035, .21, .24), .75, .22, .85)
M_GLASS = mat("Aruvia graphite glass", (.006, .016, .020), .08, .10, .95)
M_BLACK = mat("Aruvia black trim", (.012, .015, .015), .10, .42)
M_RUBBER = mat("Aruvia tyre", (.008, .010, .009), 0, .80)
M_ALLOY = mat("Aruvia alloy", (.42, .48, .46), .90, .20)
M_GUNMETAL = mat("Aruvia dark alloy", (.09, .11, .11), .80, .24)
M_LED = mat("Aruvia white LED", (.82, .94, .95), .05, .09, emission=(.60, .95, 1), strength=3.0)
M_AMBER = mat("Aruvia amber", (.80, .20, .015), .05, .17, emission=(1, .12, 0), strength=2.0)
M_RED = mat("Aruvia tail", (.50, .004, .003), .05, .12, emission=(1, .01, .003), strength=2.0)
M_FLOOR = mat("Studio floor", (.032, .048, .045), 0, .30)
M_TEXT = mat("Aruvia title", (.64, .86, .83), 0, .34, emission=(.08, .22, .18), strength=.4)

# 4.78m original mid-size SUV, front +X.  Long wheelbase, moderate overhangs
# and 19-inch tyres make it road-trip capable without pretending to be a supercar.
R = .405
BODY = [(2.39, .56, .31, .58, 0), (2.29, .88, .25, .82, .03),
        (1.96, .97, .22, .95, .07), (1.35, .99, .22, 1.01, .06),
        (.50, 1.00, .22, 1.08, .025), (-.72, 1.00, .22, 1.10, 0),
        (-1.55, .98, .24, 1.08, 0), (-2.08, .91, .30, .97, 0),
        (-2.34, .70, .39, .82, 0)]
body = loft("Aruvia S1 body", BODY, M_PAINT)

# Clean true wheel openings, applied only to the design shell (draft remains editable).
for x, y in ((1.53, 1.02), (1.53, -1.02), (-1.48, 1.02), (-1.48, -1.02)):
    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=R + .045, depth=.44,
                                        location=(x, y, R), rotation=(math.pi / 2, 0, 0))
    cut = bpy.context.object
    cut.name = "Aruvia wheel opening cutter"
    cut.hide_render = True
    mod = body.modifiers.new("Wheel arch", "BOOLEAN")
    mod.operation, mod.solver, mod.object = "DIFFERENCE", "EXACT", cut

# A continuous window line with crisp framed side panes: a less copied, more
# original proportion than the blacked-out slab used by existing draft vehicles.
for side in (-1, 1):
    y = side * 1.005
    custom_panel("Aruvia side glazing", [(1.10, y, 1.04), (.73, y, 1.49), (.14, y, 1.68),
                                           (-1.14, y, 1.64), (-1.83, y, 1.38), (-1.91, y, 1.04)], M_GLASS)
    for x, z, h, lean in ((.77, 1.35, .69, -18), (-.22, 1.37, .73, 0), (-1.35, 1.30, .60, 18)):
        box("Aruvia pillar", (x, y, z), (.085, .042, h), M_BLACK, .009, rot=(0, math.radians(lean), 0))
    box("Aruvia flush handle", (.17, side * 1.018, .86), (.24, .022, .035), M_ALLOY, .012)
    box("Aruvia flush handle", (-.91, side * 1.018, .86), (.24, .022, .035), M_ALLOY, .012)
    box("Aruvia lower protection", (-.05, side * 1.01, .44), (3.78, .055, .16), M_BLACK, .03)
    box("Aruvia mirror", (.86, side * 1.075, 1.21), (.18, .14, .10), M_BLACK, .04)

box("Aruvia windscreen", (1.09, 0, 1.42), (.055, 1.78, .64), M_GLASS, .016, rot=(0, math.radians(-15), 0))
box("Aruvia roof", (-.42, 0, 1.71), (2.65, 1.72, .07), M_BLACK, .045)
box("Aruvia rear screen", (-1.91, 0, 1.32), (.05, 1.74, .48), M_GLASS, .014, rot=(0, math.radians(16), 0))

# Front uses two purposeful light blades and a small cooling inlet; it is original
# and road-practical rather than a copy of a known grille graphic.
box("Aruvia front lower intake", (2.39, 0, .56), (.085, 1.45, .21), M_BLACK, .03)
box("Aruvia front bumper", (2.39, 0, .36), (.11, 1.79, .12), M_GUNMETAL, .035)
for side in (-1, 1):
    box("Aruvia front lamp", (2.38, side * .69, 1.08), (.075, .43, .075), M_LED, .018)
    box("Aruvia corner marker", (2.41, side * .88, .73), (.055, .07, .035), M_AMBER, .008)
box("Aruvia rear lamp blade", (-2.38, 0, 1.05), (.045, 1.48, .055), M_RED, .012)
box("Aruvia rear bumper", (-2.35, 0, .43), (.11, 1.78, .15), M_GUNMETAL, .035)

for x, y, name in ((1.53, .88, "Wheel FL"), (1.53, -.88, "Wheel FR"),
                   (-1.48, .88, "Wheel RL"), (-1.48, -.88, "Wheel RR")):
    wheel(x, y, name)

# Review studio
box("Studio floor", (0, 0, -.07), (16, 16, .10), M_FLOOR)
font = bpy.data.curves.new("Aruvia S1", "FONT")
font.body = "ARUVIA S1  ·  ORIGINAL NILGIRI TOURING SUV"
font.size, font.align_x, font.extrude = .22, "CENTER", .004
label = link(bpy.data.objects.new("Aruvia title", font))
label.location, label.rotation_euler = (0, -3.0, .012), (math.pi / 2, 0, 0)
label.data.materials.append(M_TEXT)

for name, loc, energy, colour, size in (
    ("Key", (5, -6, 7), 3600, (.86, .94, .90), 5.5),
    ("Cool fill", (-5, 5, 5), 2400, (.52, .74, 1), 4.5),
    ("Warm edge", (-6, -3, 4), 1700, (1, .55, .30), 3.5),
):
    data = bpy.data.lights.new(name, "AREA")
    data.energy, data.shape, data.size, data.color = energy, "DISK", size, colour
    o = link(bpy.data.objects.new(name, data)); o.location = loc

cam_data = bpy.data.cameras.new("Aruvia camera")
cam_data.lens = 55
camera = link(bpy.data.objects.new("Aruvia camera", cam_data))
camera.location = (7.2, -6.5, 2.7)
camera.rotation_euler = (Vector((0, 0, .90)) - camera.location).to_track_quat("-Z", "Y").to_euler()
scene = bpy.context.scene
scene.camera = camera
scene.render.resolution_x, scene.render.resolution_y = 1600, 1000
scene.render.image_settings.file_format = "PNG"
try:
    scene.render.engine = "BLENDER_EEVEE_NEXT"
except TypeError:
    scene.render.engine = "BLENDER_EEVEE"
scene.world = bpy.data.worlds.new("Aruvia studio") if scene.world is None else scene.world
scene.world.use_nodes = True
scene.world.node_tree.nodes["Background"].inputs[0].default_value = (.04, .065, .058, 1)
scene.world.node_tree.nodes["Background"].inputs[1].default_value = .5
scene.view_settings.look = "AgX - Medium High Contrast"
scene.view_settings.exposure = 1.0

os.makedirs(OUT, exist_ok=True)
scene.render.filepath = os.path.join(OUT, "aruvia_s1_hero.png")
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "aruvia_s1.blend"))
bpy.ops.render.render(write_still=True)
print("ARUVIA_S1_SAVED", OUT)
