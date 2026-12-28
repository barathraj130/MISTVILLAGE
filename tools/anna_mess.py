"""
Hotel Anna Mess, Gandhipuram (the story's mess: Karthik's pickup for QuickBite, no real brand), as the street sees
a busy Tamil town mess at night: a two-storey RCC block, the ground floor open to the footpath in three bays with
the rolling shutters up. On the left the parotta master's counter right at the front (the black iron kal on its fire,
the stacks of parotta, a lit glass box), the way in in the middle up two granite steps, the parcel counter on the
right. Inside, under tube lights: green-tiled walls, steel tables with red plastic chairs, the wash basins on the
side wall, the cash desk with its god picture and a painted menu board on the back wall. The full-width name board
goes over the bays (the story's own board, story.gd _sign_board: its English and Tamil type); above it the A/C
family hall's tinted glass, two AC units and a sunshade; a parapet and the black water tank on the roof.
(The user, 2026-12-28: "do google search of hotel mess and design": the house it stood in didn't look like a hotel.)

Built on its lot (19.4 m along the road, 9.4 m deep): the origin is the lot's middle at ground level, the front
(the road side) towards -Y.

    Blender -b --factory-startup --python tools/anna_mess.py -- [--preview DIR] [--no-export]

Writes godot/assets/landmarks/anna_mess.glb (godot/assets/landmarks/landmarks.json "anna_mess").
"""
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import story_rooms as R  # noqa: E402  (its box / cyl / text / mat helpers)

OUT = os.path.join(HERE, "..", "godot", "assets", "landmarks", "anna_mess.glb")
W, D = 19.4, 9.4
GF, FF = 4.0, 3.4              # the ground floor's height (a tall shop floor), the family hall's
Y0 = -D / 2                    # the front face
BAYS = [(-9.7, -3.25), (-3.25, 3.25), (3.25, 9.7)]


def build():
    cream = R.mat("mess_cream", (0.86, 0.8, 0.66), 0.75)
    maroon = R.mat("mess_maroon", (0.42, 0.06, 0.05), 0.6)
    concrete = R.mat("mess_concrete", (0.55, 0.54, 0.52), 0.85)
    granite = R.mat("mess_granite", (0.2, 0.19, 0.19), 0.35)
    floor = R.mat("mess_floor_tile", (0.78, 0.78, 0.74), 0.3)
    green_tile = R.mat("mess_green_tile", (0.18, 0.45, 0.33), 0.25)
    steel = R.mat("mess_steel", (0.78, 0.79, 0.8), 0.25, 1.0)
    dark_steel = R.mat("mess_shutter", (0.3, 0.31, 0.33), 0.5, 0.7)
    red_plastic = R.mat("mess_chair_red", (0.7, 0.07, 0.05), 0.45)
    tube = R.mat("mess_tube", (1, 1, 1), 0.3, emit=(0.92, 0.97, 1.0), strength=7.0)
    warm = R.mat("mess_warm_glow", (1.0, 0.85, 0.6), 0.3, emit=(1.0, 0.78, 0.45), strength=2.5)
    fire = R.mat("mess_fire", (1.0, 0.35, 0.05), 0.5, emit=(1.0, 0.38, 0.06), strength=6.0)
    iron = R.mat("mess_kal_iron", (0.05, 0.05, 0.05), 0.5, 0.6)
    parotta = R.mat("mess_parotta", (0.85, 0.66, 0.38), 0.7)
    glass = R.mat("mess_glass", (0.7, 0.8, 0.82), 0.05, alpha=0.3)
    tint = R.mat("mess_tinted", (0.08, 0.16, 0.18), 0.05, 0.6, emit=(0.5, 0.7, 0.75), strength=0.25)
    alu = R.mat("mess_aluminium", (0.72, 0.73, 0.75), 0.35, 0.8)
    black = R.mat("mess_tank_black", (0.06, 0.06, 0.07), 0.6)
    board_green = R.mat("mess_menu_green", (0.04, 0.16, 0.1), 0.8)
    chalk = R.mat("mess_chalk", (0.95, 0.95, 0.9), 0.8, emit=(0.9, 0.9, 0.85), strength=0.6)
    gold = R.mat("mess_gold", (0.95, 0.7, 0.25), 0.4, 0.5, emit=(1.0, 0.75, 0.3), strength=1.2)
    white_ac = R.mat("mess_ac_white", (0.9, 0.9, 0.88), 0.5)

    # --- the shell: the plinth and two steps, the floor, the side and back walls, the slabs
    R.box((0, Y0 - 0.45, 0.08), (W, 0.9, 0.16), granite)                  # the lower step along the front
    R.box((0, 0, 0.17), (W, D, 0.34), concrete)                            # the plinth
    R.box((0, 0.1, 0.345), (W - 0.6, D - 0.4, 0.01), floor)
    for sx in (-1, 1):
        R.box((sx * (W / 2 - 0.15), 0, (GF + FF) / 2), (0.3, D, GF + FF), cream)
    R.box((0, D / 2 - 0.15, (GF + FF) / 2), (W, 0.3, GF + FF), cream)
    R.box((0, D / 2 - 0.31, 1.0), (W - 0.6, 0.02, 1.3), green_tile)        # (the green tiles to shoulder height)
    for sx in (-1, 1):
        R.box((sx * (W / 2 - 0.31), 0.2, 1.0), (0.02, D - 0.6, 1.3), green_tile)
    R.box((0, 0, GF + 0.1), (W + 0.2, D + 0.1, 0.25), concrete)            # the first floor's slab
    R.box((0, 0, GF + FF + 0.1), (W + 0.2, D + 0.1, 0.25), concrete)       # the roof slab
    R.box((0, 0, GF - 0.06), (W - 0.6, D - 0.6, 0.02), R.mat("mess_ceiling", (0.92, 0.92, 0.88), 0.8))
    # --- the front columns, in cream with a maroon foot; the shutters rolled up in their boxes over each bay
    for x in (-9.55, -3.25, 3.25, 9.55):
        R.box((x, Y0 + 0.2, GF / 2), (0.4, 0.4, GF), cream, 0.01)
        R.box((x, Y0 + 0.2, 0.6), (0.42, 0.42, 0.5), maroon)
    for a, b in BAYS:
        R.cyl(((a + b) / 2, Y0 + 0.35, GF - 0.32), 0.2, (b - a) - 0.4, dark_steel, 12, rot=(0, math.pi / 2, 0))
        for side in (a + 0.25, b - 0.25):                                  # (the shutter's guide channels)
            R.box((side, Y0 + 0.42, GF / 2 - 0.2), (0.06, 0.06, GF - 0.6), dark_steel)
    R.box((0, Y0 - 0.12, GF + 0.45), (W + 0.3, 0.3, 0.6), maroon)          # the fascia (the name board's on it)
    R.box((0, Y0 + 1.2, 0.42), (6.3, 2.0, 0.16), granite)                  # the upper step, the way in
    # --- tube lights down the hall, three rows
    for x in (-6.4, 0.0, 6.4):
        for y in (Y0 + 1.4, 0.4, D / 2 - 1.6):
            R.box((x, y, GF - 0.12), (1.22, 0.05, 0.05), tube)
    # --- the parotta master's counter at the front of the left bay: the kal on its fire, parotta, the glass box
    cx, cy = -6.5, Y0 + 0.95
    R.box((cx, cy, 0.8), (2.6, 0.9, 0.92), steel, 0.01)
    R.box((cx - 0.55, cy - 0.455, 1.12), (0.9, 0.02, 0.12), fire)          # (the fire's glow under the kal's rim)
    R.box((cx - 0.55, cy - 0.47, 1.12), (0.96, 0.02, 0.02), iron)
    R.cyl((cx - 0.55, cy, 1.3), 0.6, 0.05, iron, 32)                       # the kal, black iron, 1.2 m across
    for k in range(3):                                                     # parotta on it, being turned
        R.cyl((cx - 0.75 + k * 0.22, cy - 0.08 + (k % 2) * 0.18, 1.34), 0.11, 0.02, parotta, 16)
    for k in range(5):                                                     # the stack ready on a steel plate
        R.cyl((cx + 0.55, cy - 0.15, 1.28 + k * 0.025), 0.15, 0.02, parotta, 16)
    R.cyl((cx + 0.55, cy - 0.15, 1.27), 0.2, 0.01, steel, 20)
    R.box((cx + 1.0, cy + 0.15, 1.55), (0.6, 0.45, 0.5), glass)            # the glass box, lit inside
    R.box((cx + 1.0, cy + 0.15, 1.33), (0.56, 0.41, 0.04), warm)
    for k in range(4):                                                     # dough balls in a row
        R.cyl((cx + 0.1 + k * 0.12, cy + 0.32, 1.3), 0.05, 0.06, R.mat("mess_dough", (0.93, 0.88, 0.76), 0.7), 10)
    R.cyl((cx - 0.55, cy + 0.2, 2.9), 0.16, 2.0, R.mat("mess_flue", (0.6, 0.6, 0.6), 0.4, 0.8), 12)   # the flue
    R.box((cx - 0.55, cy + 0.1, 2.0), (1.4, 1.0, 0.25), R.mat("mess_hood", (0.6, 0.6, 0.6), 0.4, 0.8))
    # --- the parcel counter in the right bay: steel, the parcels waiting, a lit "PARCEL" board over it
    px = 6.4
    R.box((px, Y0 + 1.0, 0.6), (2.8, 0.7, 1.0), steel, 0.01)
    for k in range(4):
        R.box((px - 1.0 + k * 0.5, Y0 + 1.0, 1.18), (0.32, 0.25, 0.16), R.mat("mess_parcel", (0.9, 0.88, 0.8), 0.8))
    R.box((px, Y0 + 0.75, 2.75), (1.8, 0.05, 0.42), board_green)
    R.text("PARCEL", (px, Y0 + 0.72, 2.75), 0.28, chalk, "-y")
    # --- the cash desk by the way in: glass top, a god picture with a little lamp, a calendar
    R.box((2.3, Y0 + 2.4, 0.85), (1.4, 0.7, 1.0), R.mat("mess_desk_wood", (0.36, 0.2, 0.1), 0.5), 0.01)
    R.box((2.3, Y0 + 2.4, 1.36), (1.42, 0.72, 0.02), glass)
    R.box((2.3, Y0 + 2.8, 2.25), (0.5, 0.04, 0.6), gold)
    R.box((2.3, Y0 + 2.77, 2.25), (0.4, 0.02, 0.5), R.mat("mess_picture", (0.7, 0.3, 0.2), 0.6))
    R.cyl((2.3, Y0 + 2.7, 1.88), 0.04, 0.06, fire, 8)
    # --- steel tables with red plastic chairs, three rows of three, the back half of the hall
    for x in (-6.0, -1.6, 2.8, 6.6):
        for y in (0.2, 2.2):
            if x == 2.8 and y == 0.2:
                continue                                                   # (the cash desk's room)
            R.box((x, y, 0.76 + 0.34), (1.3, 0.75, 0.04), steel)
            for lx in (-0.55, 0.55):
                for ly in (-0.3, 0.3):
                    R.box((x + lx, y + ly, 0.34 + 0.37), (0.04, 0.04, 0.74), steel)
            for cxx in (-0.35, 0.35):
                for side in (-1, 1):
                    yy = y + side * 0.6
                    R.box((x + cxx, yy, 0.34 + 0.44), (0.42, 0.42, 0.04), red_plastic)
                    R.box((x + cxx, yy + side * 0.2, 0.34 + 0.7), (0.42, 0.04, 0.5), red_plastic)
                    for lx in (-0.18, 0.18):
                        for ly in (-0.18, 0.18):
                            R.box((x + cxx + lx, yy + ly, 0.34 + 0.21), (0.03, 0.03, 0.42), red_plastic)
    # --- the wash basins on the left wall, a mirror over them
    for k in range(3):
        y = 0.8 + k * 0.8
        R.box((-W / 2 + 0.55, y, 1.15), (0.45, 0.55, 0.18), R.mat("mess_basin", (0.95, 0.95, 0.95), 0.2))
        R.cyl((-W / 2 + 0.38, y, 1.35), 0.02, 0.22, steel, 8)
    R.box((-W / 2 + 0.33, 1.6, 1.9), (0.02, 2.4, 0.7), R.mat("mess_mirror", (0.85, 0.9, 0.92), 0.02, 1.0))
    # --- the menu board on the back wall: dark green, the dishes and prices in chalk white
    R.box((0, D / 2 - 0.33, 2.55), (5.6, 0.04, 1.5), board_green)
    R.box((0, D / 2 - 0.31, 2.55), (5.75, 0.02, 1.62), R.mat("mess_frame", (0.55, 0.38, 0.12), 0.5))
    R.text("HOTEL ANNA MESS  -  MENU", (0, D / 2 - 0.36, 3.12), 0.2, gold, "-y")
    for k, (l, r) in enumerate((("PAROTTA (2)  30", "CHICKEN CURRY  120"), ("KOTHU PAROTTA  90", "MUTTON CHUKKA  220"),
                                ("MEALS  90", "EGG OMELETTE  25"), ("DOSA  40  ·  IDLI (2)  30", "CHICKEN 65  140"))):
        R.text(l, (-1.4, D / 2 - 0.36, 2.78 - k * 0.27), 0.15, chalk, "-y")
        R.text(r, (1.4, D / 2 - 0.36, 2.78 - k * 0.27), 0.15, chalk, "-y")
    # --- the kitchen's door at the back right, a steel rack of vessels beside it
    R.box((7.6, D / 2 - 0.31, 1.15), (1.1, 0.03, 2.1), R.mat("mess_kitchen_door", (0.25, 0.28, 0.3), 0.5, 0.4))
    R.box((5.9, D / 2 - 0.6, 1.0), (1.6, 0.45, 1.6), steel)
    # --- the family hall upstairs: a band of tinted glass in aluminium frames, the sunshade, a board, two AC units
    hz = GF + 0.25
    R.box((0, Y0 + 0.15, hz + FF / 2), (W, 0.3, FF), cream)
    for a, b in BAYS:
        x0, x1 = a + 0.5, b - 0.5
        R.box(((x0 + x1) / 2, Y0 - 0.02, hz + 1.55), (x1 - x0, 0.06, 1.8), tint)
        for k in range(4):
            x = x0 + k * (x1 - x0) / 3
            R.box((x, Y0 - 0.06, hz + 1.55), (0.06, 0.06, 1.86), alu)
        for z in (hz + 0.62, hz + 2.48):
            R.box(((x0 + x1) / 2, Y0 - 0.06, z), (x1 - x0 + 0.06, 0.06, 0.06), alu)
    R.box((0, Y0 - 0.35, hz + 2.85), (W + 0.3, 0.75, 0.1), concrete)        # the sunshade (chajja)
    R.box((0, Y0 - 0.06, hz + 0.2), (W, 0.06, 0.18), maroon)                # a maroon band under the windows
    R.box((-9.95, Y0 + 2.2, hz + 1.4), (0.08, 3.2, 1.0), maroon)            # the family hall's board, end on
    R.text("A/C FAMILY HALL", (-10.0, Y0 + 2.2, hz + 1.48), 0.32, gold, "-x")
    R.box((-9.95, Y0 + 2.2, hz + 0.98), (0.09, 3.0, 0.03), tube)
    R.box((0, Y0 - 0.2, hz + 2.4), (5.0, 0.06, 0.5), maroon)                # and across the front, over the glass
    R.text("A/C FAMILY HALL  ·  1st FLOOR", (0, Y0 - 0.24, hz + 2.4), 0.26, gold, "-y")
    for x in (-8.4, 8.4):
        R.box((x, Y0 - 0.32, hz + 0.25), (0.9, 0.35, 0.65), white_ac, 0.02)
        R.cyl((x - 0.12, Y0 - 0.5, hz + 0.25), 0.22, 0.02, R.mat("mess_ac_grille", (0.3, 0.3, 0.3), 0.6), 16,
              rot=(math.pi / 2, 0, 0))
        R.box((x, Y0 - 0.25, hz - 0.08), (0.9, 0.5, 0.04), dark_steel)
    # --- the roof: a parapet with a maroon coping, the black water tank on its stand, a drain pipe down the side
    rz = GF + FF + 0.22
    for (cx2, cy2, sx2, sy2) in ((0, Y0 + 0.1, W, 0.2), (0, D / 2 - 0.1, W, 0.2), (-W / 2 + 0.1, 0, 0.2, D), (W / 2 - 0.1, 0, 0.2, D)):
        R.box((cx2, cy2, rz + 0.5), (sx2, sy2, 1.0), cream)
        R.box((cx2, cy2, rz + 1.03), (sx2 + 0.06, sy2 + 0.06, 0.06), maroon)
    R.box((6.5, 2.5, rz + 0.6), (1.8, 1.8, 1.2), concrete)
    R.cyl((6.5, 2.5, rz + 1.85), 0.78, 1.3, black, 24)
    R.cyl((6.5, 2.5, rz + 2.55), 0.5, 0.12, black, 24)
    R.cyl((W / 2 + 0.08, Y0 + 0.6, (GF + FF) / 2), 0.06, GF + FF, R.mat("mess_pipe", (0.75, 0.75, 0.72), 0.6), 8)


def export():
    meshes = [o for o in bpy.data.objects if o.type == 'MESH']
    bpy.ops.object.select_all(action='DESELECT')
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = "AnnaMess"
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', use_selection=True, export_apply=True, export_yup=True)
    print("EXPORT", OUT, "%.1f MB, %d tris" % (os.path.getsize(OUT) / 1e6, sum(len(p.vertices) - 2 for p in ob.data.polygons)),
          flush=True)


def preview(out_dir, night=True):
    sc = bpy.context.scene
    engines = [e.identifier for e in sc.render.bl_rna.properties["engine"].enum_items]
    sc.render.engine = 'BLENDER_EEVEE_NEXT' if 'BLENDER_EEVEE_NEXT' in engines else 'BLENDER_EEVEE'
    sc.render.resolution_x, sc.render.resolution_y = 1280, 800
    sc.render.image_settings.file_format = 'JPEG'
    sc.view_settings.view_transform = "Standard"
    R.box((0, -12, -0.05), (60, 40, 0.1), R.mat("road_asphalt", (0.2, 0.2, 0.21), 0.8))
    R.box((0, Y0 - 1.9, 0.1), (60, 2.0, 0.2), R.mat("footpath", (0.55, 0.55, 0.52), 0.8))
    # (the story's name board, as the game will put it up: red, lit, over the bays)
    R.box((0, Y0 - 0.32, GF + 0.45), (12.0, 0.12, 1.25), R.mat("board_red", (0.62, 0.1, 0.06), 0.5, emit=(0.62, 0.1, 0.06), strength=0.6))
    R.text("HOTEL ANNA MESS", (0, Y0 - 0.39, GF + 0.62), 0.5, R.mat("board_type", (1, 0.95, 0.85), 0.4, emit=(1, 0.95, 0.85), strength=2.0), "-y")
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", 'SUN'))
    sun.data.energy = 0.25 if night else 3.5
    sun.rotation_euler = (math.radians(50), 0, math.radians(-30))
    sc.collection.objects.link(sun)
    for x in (-6.4, 0.0, 6.4):                                   # (the tube lights' light, in the preview)
        lt = bpy.data.objects.new("L", bpy.data.lights.new("L", 'AREA'))
        lt.data.energy = 250
        lt.data.size = 3.0
        lt.data.color = (0.92, 0.97, 1.0)
        lt.location = (x, 0, GF - 0.2)
        sc.collection.objects.link(lt)
    w = bpy.data.worlds.new("W")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.03, 0.04, 0.08, 1) if night else (0.65, 0.78, 0.95, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 1.0
    sc.world = w
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    for tag, loc, look, lens in (("street", (-4, -18, 1.7), (0, 0, 3.6), 22), ("close", (-9, -9.5, 1.7), (-5.5, 0, 1.6), 24)):
        cam.data.lens = lens
        cam.location = loc
        cam.rotation_euler = (Vector(look) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = os.path.join(out_dir, "anna_mess_%s.jpg" % tag)
        bpy.ops.render.render(write_still=True)
        print("PREVIEW", sc.render.filepath, flush=True)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    R.reset()
    build()
    if "--no-export" not in args:
        export()
    if "--preview" in args:
        d = os.path.abspath(args[args.index("--preview") + 1])
        os.makedirs(d, exist_ok=True)
        preview(d)


if __name__ == "__main__":
    main()
