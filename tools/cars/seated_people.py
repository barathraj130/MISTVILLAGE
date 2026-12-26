"""
The people who sit in the traffic (the user, 2026-12-25: "npc vehicles are driving without driver, keep driver and
passenger"): the crowd's own men and women (assets/people/crowd_*.glb), posed once, sitting, a driver with his hands out
to the wheel, thinned to a couple of thousand triangles, their colours read off their textures into the vertices, so
all of them are drawn with one material (drive/occupants.gd). The origin is the top of the head's middle: a seat is a
place for a head, seen in a window.

    Blender -b --factory-startup --python tools/cars/seated_people.py -- PEOPLE_DIR OUT.glb
"""
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

src, out = sys.argv[sys.argv.index("--") + 1:]
WHO = [("D", "m%d" % i, "Ride") for i in range(1, 7)] + [("P", "m%d" % i, "Sit") for i in range(1, 7)] + [("P", "w%d" % i, "Sit") for i in range(1, 7)]
KEEP = [("eyebrow", 0.0), ("eyelash", 0.0), ("Icosphere", 0.0), ("low-poly", 0.6), ("shoes", 0.07), ("Sandal", 1.0), ("Strap", 0.0), ("Gather", 0.15),
        ("Dupatta", 0.18), ("short", 0.3), ("braid", 0.2), ("hair", 0.25), ("bob", 0.25), ("ponytail", 0.25), ("suit", 0.55), ("Kurti", 0.6)]
made = []


def pixels(img, cache={}):
    k = img.name
    if k not in cache:
        a = np.empty(len(img.pixels), dtype=np.float32)
        img.pixels.foreach_get(a)
        cache[k] = a.reshape(img.size[1], img.size[0], img.channels)
    return cache[k]


def look(mat):
    """(image or None, colour) of a material."""
    if mat is None or not mat.use_nodes:
        return None, (0.5, 0.5, 0.5)
    for n in mat.node_tree.nodes:
        if n.type == 'BSDF_PRINCIPLED':
            c = tuple(n.inputs["Base Color"].default_value)[:3]
            todo, img = [n.inputs["Base Color"]], None
            while todo:
                s = todo.pop()
                for l in s.links:
                    f = l.from_node
                    if f.type == 'TEX_IMAGE':
                        img = f.image
                    else:
                        if f.type in ('MIX', 'MIX_RGB'):
                            for i in f.inputs:
                                if i.type == 'RGBA' and not i.links and i.enabled:
                                    c = tuple(i.default_value)[:3]
                        todo += [i for i in f.inputs if i.type == 'RGBA']
            if img:
                return img, c if c != (0.8, 0.8, 0.8) else (1, 1, 1)
            return None, c
    return None, (0.5, 0.5, 0.5)


for role, who, clip in WHO:
    before = set(bpy.data.objects)
    pix = pixels.__defaults__[0]
    pix.clear()
    bpy.ops.import_scene.gltf(filepath=os.path.join(src, "crowd_%s.glb" % who))
    new = [o for o in bpy.data.objects if o not in before]
    arm = next(o for o in new if o.type == 'ARMATURE')
    act = next((a for a in bpy.data.actions if a.name.split(".")[0] == clip and not a.get("used")), None)
    ad = arm.animation_data or arm.animation_data_create()
    for t in list(ad.nla_tracks):
        ad.nla_tracks.remove(t)
    ad.action = act
    if hasattr(ad, "action_slot") and act.slots:
        ad.action_slot = act.slots[0]
    bpy.context.scene.frame_set(int(act.frame_range[0]))
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    parts = []
    head = arm.matrix_world @ arm.pose.bones["head"].head
    for o in new:
        if o.type != 'MESH':
            continue
        ratio = next((r for k, r in KEEP if k.lower() in o.name.lower()), 0.17)
        if ratio == 0.0:
            continue
        me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
        me.transform(o.matrix_world)
        n = len(me.loops)
        uv = np.zeros(n * 2, dtype=np.float32)
        if me.uv_layers:
            me.uv_layers[0].data.foreach_get("uv", uv)
        uv = uv.reshape(-1, 2)
        col = np.ones((n, 4), dtype=np.float32)
        mats = [look(m) for m in me.materials] or [(None, (0.5, 0.5, 0.5))]
        for p in me.polygons:
            img, c = mats[min(p.material_index, len(mats) - 1)]
            idx = list(p.loop_indices)
            if img:
                a = pixels(img)
                h, w = a.shape[:2]
                for i in idx:
                    t = a[int(uv[i][1] % 1.0 * (h - 1)), int(uv[i][0] % 1.0 * (w - 1))]
                    # (the image's values are as painted, sRGB; the vertices' are kept linear)
                    col[i, :3] = (np.asarray(t[:3]) ** 2.2) * c
            else:
                col[idx, :3] = c
        if ratio == 0.17:                                   # (skin: a little lighter, it's seen in the shade of a roof)
            col[:, :3] = np.minimum(col[:, :3] * 1.5, 1.0)
        while me.color_attributes:
            me.color_attributes.remove(me.color_attributes[0])
        at = me.color_attributes.new("Col", 'FLOAT_COLOR', 'CORNER')
        at.data.foreach_set("color", col.ravel())
        me.materials.clear()
        while me.uv_layers:
            me.uv_layers.remove(me.uv_layers[0])
        q = bpy.data.objects.new("part", me)
        bpy.context.scene.collection.objects.link(q)
        bpy.context.view_layer.objects.active = q
        bpy.ops.object.select_all(action='DESELECT')
        q.select_set(True)
        q.vertex_groups.clear()
        bpy.ops.object.mode_set(mode='EDIT')
        bpy.ops.mesh.select_all(action='SELECT')
        bpy.ops.mesh.remove_doubles(threshold=0.0002)
        bpy.ops.object.mode_set(mode='OBJECT')
        if ratio < 1.0:
            if o.name.split(".")[0] == who and ratio == 0.17:      # the body: its face kept finer
                g = q.vertex_groups.new(name="thin")
                for v in me.vertices:
                    g.add([v.index], 0.15 if v.co.z > head.z - 0.02 else 1.0, 'REPLACE')
            d = q.modifiers.new("d", 'DECIMATE')
            d.ratio = ratio
            if q.vertex_groups:
                d.vertex_group = "thin"
                d.vertex_group_factor = 1.0
            bpy.ops.object.modifier_apply(modifier="d")
            q.vertex_groups.clear()
        parts.append(q)
    bpy.ops.object.select_all(action='DESELECT')
    for q in parts:
        q.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    q = bpy.context.view_layer.objects.active
    q.name = "%s_%s" % (role, who)
    q.data.name = q.name
    top = max(v.co.z for v in q.data.vertices)
    q.data.transform(Matrix.Translation(-Vector((head.x, head.y, top))))
    for p in q.data.polygons:
        p.use_smooth = True
    ys = [v.co.y for v in q.data.vertices]
    zs = [v.co.z for v in q.data.vertices]
    print("PERSON %s: %d tris, y %.2f..%.2f, down to %.2f" % (q.name, sum(len(p.vertices) - 2 for p in q.data.polygons), min(ys), max(ys), min(zs)))
    made.append(q)
    # the same one down to the hips only, for a closed car: the rest is under the windows
    c = q.copy()
    c.data = q.data.copy()
    c.name = c.data.name = "H" + q.name
    bpy.context.scene.collection.objects.link(c)
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(c.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.calc_center_median().z < -0.68], context='FACES')
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    bm.to_mesh(c.data)
    bm.free()
    made.append(c)
    for a in list(bpy.data.actions):
        a["used"] = True
    for o in new:
        bpy.data.objects.remove(o)
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)

m = bpy.data.materials.new("People")
m.use_nodes = True
nt = m.node_tree
vc = nt.nodes.new("ShaderNodeVertexColor")
vc.layer_name = "Col"
nt.links.new(vc.outputs[0], nt.nodes["Principled BSDF"].inputs["Base Color"])
nt.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.85
bpy.ops.object.select_all(action='DESELECT')
for q in made:
    q.data.materials.append(m)
    q.select_set(True)
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_animations=False, export_vertex_color='MATERIAL')
print("SEATED %d KB" % (os.path.getsize(out) // 1024))
# a picture of them all (testing)
if os.environ.get("SHOT"):
    for i, q in enumerate(made):
        q.location = ((i % 6) * 0.95, 0, -(i // 6) * 1.35)
        q.rotation_euler.z = 0.6
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sc.display.shading.color_type = 'VERTEX'
    sc.display.shading.light = 'STUDIO'
    cam = bpy.data.cameras.new("c")
    cam.type = 'ORTHO'
    cam.ortho_scale = 6.0
    co = bpy.data.objects.new("c", cam)
    sc.collection.objects.link(co)
    sc.camera = co
    co.location = (2.4, -10, -2.0)
    co.rotation_euler = (1.5708, 0, 0)
    sc.render.resolution_x, sc.render.resolution_y = 1500, 1080
    sc.render.image_settings.file_format = 'JPEG'
    sc.render.filepath = os.environ["SHOT"]
    bpy.ops.render.render(write_still=True)
