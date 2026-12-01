# Blender -b --factory-startup --python tools/scratch/faces.py -- out_prefix a.glb b.glb ...: a lineup and a face close-up of each
import bpy, sys, math
from mathutils import Vector
a = sys.argv[sys.argv.index("--") + 1:]
out, files = a[0], a[1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
heads = []
for i, f in enumerate(files):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=f)
    new = set(bpy.data.objects) - before
    piv = bpy.data.objects.new("P%d" % i, None); sc.collection.objects.link(piv)
    for o in new:
        if o.parent is None:
            o.parent = piv
    x = (i - (len(files) - 1) / 2) * 0.9
    piv.location = (x, 0, 0)
    for o in new:
        if o.animation_data:
            o.animation_data.action = None
            for t in o.animation_data.nla_tracks:
                t.mute = True
        if o.type == 'ARMATURE':
            for pb in o.pose.bones:
                pb.rotation_quaternion = (1, 0, 0, 0); pb.location = (0, 0, 0)
    bpy.context.view_layer.update()
    arm = next((o for o in new if o.type == 'ARMATURE'), None)
    hz = 1.55
    if arm and "head" in arm.pose.bones:
        hz = (arm.matrix_world @ arm.pose.bones["head"].head).z + 0.09
    heads.append(Vector((x, 0, hz)))
fl = bpy.data.objects.new("F", bpy.data.meshes.new("F"))
fl.data.from_pydata([(-20, -20, 0), (20, -20, 0), (20, 20, 0), (-20, 20, 0)], [], [(0, 1, 2, 3)]); sc.collection.objects.link(fl)
eng = [e.identifier for e in sc.render.bl_rna.properties["engine"].enum_items]
sc.render.engine = 'BLENDER_EEVEE_NEXT' if 'BLENDER_EEVEE_NEXT' in eng else 'BLENDER_EEVEE'
sc.render.image_settings.file_format = 'JPEG'
cam = bpy.data.objects.new("C", bpy.data.cameras.new("C")); sc.collection.objects.link(cam); sc.camera = cam
key = bpy.data.objects.new("K", bpy.data.lights.new("K", 'AREA')); key.data.energy = 60; key.data.size = 1.0; sc.collection.objects.link(key)
sun = bpy.data.objects.new("S", bpy.data.lights.new("S", 'SUN')); sun.data.energy = 2.0
sun.rotation_euler = (math.radians(55), 0, math.radians(20)); sc.collection.objects.link(sun)
wd = bpy.data.worlds.new("W"); wd.use_nodes = True; wd.node_tree.nodes["Background"].inputs[1].default_value = 0.6; sc.world = wd
def shoot(path, at, look, lens, w, h):
    sc.render.resolution_x, sc.render.resolution_y = w, h
    cam.data.lens = lens; cam.location = at
    cam.rotation_euler = (Vector(look) - Vector(at)).to_track_quat('-Z', 'Y').to_euler()
    key.location = Vector(at) + Vector((0.8, 0.3, 0.4)); key.rotation_euler = (Vector(look) - key.location).to_track_quat('-Z', 'Y').to_euler()
    sc.render.filepath = path; bpy.ops.render.render(write_still=True)
w = len(files) * 0.9
shoot(out + "_lineup.jpg", (0, -max(4.0, w * 1.4), 1.1), (0, 0, 0.95), 35, 2000, 900)
for i, hd in enumerate(heads):
    shoot(out + "_face%d.jpg" % i, hd + Vector((0.12, -0.95, 0.02)), hd - Vector((0, 0, 0.04)), 70, 900, 1000)
