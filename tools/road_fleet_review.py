"""
Road fleet review — Blender-first, no game assets changed.

Builds an editable review scene for the three vehicle types the drive needs most:
    * compact five-door car          3.84 m
    * cab-over goods lorry           9.0 m
    * public / intercity bus        10.5 m

The shapes come from the existing procedural fleet source, but this script keeps
them as a Blender review scene, preserves separate paint schemes, and renders a
hero review for each category.  It deliberately does NOT export GLBs or replace
the current Godot fleet.

Usage:
    Blender -b --factory-startup --python tools/road_fleet_review.py
"""

import bpy
import importlib.util
import math
import os
from mathutils import Vector


ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "previews", "vehicles", "road_fleet_review")
BLEND_OUT = os.path.join(OUT_DIR, "road_fleet_review.blend")
FLEET_SOURCE = os.path.join(ROOT, "tools", "fleet.py")


def load_fleet_source():
    """Load the generator functions without running fleet.py's GLB export main."""
    spec = importlib.util.spec_from_file_location("fleet_review_source", FLEET_SOURCE)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def reset_scene():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for coll in (bpy.data.meshes, bpy.data.materials, bpy.data.curves,
                 bpy.data.lights, bpy.data.cameras):
        for item in list(coll):
            if item.users == 0:
                coll.remove(item)


def link(obj):
    bpy.context.scene.collection.objects.link(obj)
    return obj


def make_material(name, color, metallic=0.0, rough=0.5, emission=None, energy=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = rough
    if emission:
        for key in ("Emission Color", "Emission"):
            if key in bsdf.inputs:
                bsdf.inputs[key].default_value = (*emission, 1.0)
                break
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = energy
    return m


def cube(name, loc, dimensions, material, bevel_width=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = dimensions
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(material)
    if bevel_width:
        modifier = obj.modifiers.new("Soft edges", "BEVEL")
        modifier.width = bevel_width
        modifier.segments = 3
    return obj


def add_label(text, location, size, material):
    font = bpy.data.curves.new(text, "FONT")
    font.body = text
    font.size = size
    font.align_x = "CENTER"
    font.extrude = 0.004
    obj = link(bpy.data.objects.new(text, font))
    obj.location = location
    obj.rotation_euler = (math.pi * 0.5, 0.0, 0.0)
    obj.data.materials.append(material)
    return obj


def clone_asset_materials(objects, key):
    """Materials in fleet.py are intentionally shared for exports.  A review
    scene needs each vehicle to retain its own paint and livery palette."""
    copies = {}
    for obj in objects:
        if obj.type != "MESH":
            continue
        for slot in obj.material_slots:
            original = slot.material
            if not original:
                continue
            if original not in copies:
                clone = original.copy()
                clone.name = "%s_%s" % (original.name, key)
                copies[original] = clone
            slot.material = copies[original]


def build_vehicle(fleet, kind, placement, paint, label, spec):
    before = set(bpy.data.objects)
    materials = fleet.mats(paint)
    fleet.BUILD[kind](materials)
    objects = list(set(bpy.data.objects) - before)

    # The generator retains Boolean cutters for an export pipeline.  They are
    # useful in the outliner but must not show in a presentation render.
    for obj in objects:
        if obj.name.startswith("ArchCutter"):
            obj.hide_render = True
            obj.hide_set(True)
    clone_asset_materials(objects, kind)

    root = link(bpy.data.objects.new(label, None))
    root.location = placement
    for obj in objects:
        if obj.parent is None:
            obj.parent = root

    # A restrained marker on the studio floor gives the scale and class without
    # putting a fictional marque on the vehicle itself.
    add_label(label.upper(), (placement.x, placement.y - 2.2, 0.012), 0.23, M_TEXT)
    add_label(spec, (placement.x, placement.y - 2.58, 0.012), 0.095, M_TEXT_DIM)
    return {"root": root, "objects": objects, "placement": placement}


def look_at(obj, point):
    obj.rotation_euler = (Vector(point) - obj.location).to_track_quat("-Z", "Y").to_euler()


def render_vehicle(camera, asset, length, height, filename):
    for entry in ASSETS:
        # Object-level visibility is explicit: an Empty's hide_render flag does
        # not automatically propagate to its Blender children.
        for obj in entry["objects"]:
            obj.hide_render = entry is not asset
    # The front of every source vehicle points along +X.  This gives a factual
    # three-quarter stance rather than a stylised dramatic angle.
    centre = asset["placement"] + Vector((0.0, 0.0, height * 0.52))
    # Keep the full vehicle in frame.  The earlier compact position was useful
    # for a close material look, but hid the bus and lorry proportions—the main
    # point of this fleet review.
    camera.location = asset["placement"] + Vector((length * 1.60, -length * 1.35, height * 2.0))
    look_at(camera, centre)
    scene.render.filepath = os.path.join(OUT_DIR, filename)
    bpy.ops.render.render(write_still=True)


# -----------------------------------------------------------------------------
# Studio + source models
# -----------------------------------------------------------------------------
reset_scene()
fleet = load_fleet_source()
scene = bpy.context.scene

M_FLOOR = make_material("Slate studio floor", (0.042, 0.052, 0.049), rough=0.34)
M_TEXT = make_material("Review label", (0.78, 0.88, 0.81), rough=0.36, emission=(0.12, 0.20, 0.16), energy=0.4)
M_TEXT_DIM = make_material("Review note", (0.41, 0.52, 0.47), rough=0.42, emission=(0.05, 0.08, 0.07), energy=0.2)
cube("Review floor", (0.0, 0.0, -0.06), (42.0, 34.0, 0.10), M_FLOOR)

ASSETS = []
ASSETS.append(build_vehicle(
    fleet, "hatchback", Vector((0.0, 10.5, 0.0)), (0.70, 0.72, 0.70),
    "Compact car", "3.84 m · five doors · 15 in wheels · city + ghat traffic"))
ASSETS.append(build_vehicle(
    fleet, "lorry", Vector((0.0, 0.0, 0.0)), (0.78, 0.24, 0.055),
    "Goods lorry", "9.0 m · cab-over · six wheels · local freight"))
ASSETS.append(build_vehicle(
    fleet, "bus", Vector((0.0, -10.5, 0.0)), (0.075, 0.25, 0.60),
    "Public bus", "10.5 m · low entry · two axles · town + hill route"))


# -----------------------------------------------------------------------------
# Neutral daylight studio, intentionally more revealing than the dark hero look
# used for the rejected single-vehicle study.
# -----------------------------------------------------------------------------
target = link(bpy.data.objects.new("Light target", None))

def area_light(name, location, energy, size, color):
    data = bpy.data.lights.new(name, "AREA")
    data.energy = energy
    data.shape = "DISK"
    data.size = size
    data.color = color
    obj = link(bpy.data.objects.new(name, data))
    obj.location = location
    return obj


area_light("Large key", (6.0, -10.0, 10.0), 1950, 7.0, (0.82, 0.94, 0.86))
area_light("Cool fill", (-8.0, 9.0, 7.0), 1500, 6.0, (0.55, 0.72, 1.0))
area_light("Warm rim", (-10.0, -8.0, 5.0), 900, 4.5, (1.0, 0.66, 0.42))

camera_data = bpy.data.cameras.new("Review camera")
camera_data.lens = 45
camera = link(bpy.data.objects.new("Review camera", camera_data))
scene.camera = camera

scene.render.resolution_x = 1800
scene.render.resolution_y = 1125
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
try:
    scene.render.engine = "BLENDER_EEVEE_NEXT"
except TypeError:
    scene.render.engine = "BLENDER_EEVEE"
scene.world = bpy.data.worlds.new("Review world") if scene.world is None else scene.world
scene.world.use_nodes = True
bg = scene.world.node_tree.nodes.get("Background")
bg.inputs[0].default_value = (0.025, 0.035, 0.031, 1.0)
bg.inputs[1].default_value = 0.32
scene.view_settings.look = "AgX - Medium High Contrast"

os.makedirs(OUT_DIR, exist_ok=True)
render_vehicle(camera, ASSETS[0], 4.2, 1.55, "01_compact_car.png")
render_vehicle(camera, ASSETS[1], 9.2, 3.1, "02_goods_lorry.png")
render_vehicle(camera, ASSETS[2], 10.7, 3.25, "03_public_bus.png")

# Leave all assets visible and spaced in the saved Blender file so the next
# modelling pass can select and compare them side by side.
for entry in ASSETS:
    for obj in entry["objects"]:
        obj.hide_render = False
bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUT)
print("REVIEW_SAVED", BLEND_OUT)
