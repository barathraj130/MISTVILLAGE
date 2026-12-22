"""
An AI-made car or two-wheeler (Hugging Face: FLUX concept → TRELLIS; docs/shots/vehicles_ai) after
tools/heavy/ai_clean.py, finished for one use in the game:

- its texture's material is named "AIPaint" (fleet.gd tints it: white, silver, grey; the AI's glass is painted
  in the same texture as the body, so a colour tint would colour the windows too);
- --recolour H,S,V: the strongly coloured pixels of its texture (its paint: saturation over 0.3) turned to another
  hue (H, 0..1, or -1 to keep it), their saturation and value scaled by S and V (a red scooter blue, silver, black);
- --single: one mesh, no lamps (the parked bikes: city_streamer.gd draws only a glb's first mesh, by MultiMesh);
- --tris N: fewer triangles (decimated), for the many parked ones.

    Blender -b --factory-startup --python tools/cars/ai_finish.py -- --src build/vehicles_ai/scooter.glb \
        --out godot/assets/vehicles/bike_scooter_1.glb [--recolour 0.6,1,0.8] [--single] [--tris 8000]
"""
import colorsys
import os
import sys

import bpy
import numpy as np


def recolour(img, hue, ks, kv):
    w, h = img.size
    px = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(-1, 4)
    rgb = px[:, :3]
    mx, mn = rgb.max(1), rgb.min(1)
    sat = np.where(mx > 1e-4, (mx - mn) / np.maximum(mx, 1e-4), 0.0)
    sel = np.nonzero((sat > 0.3) & (mx > 0.08))[0]
    for i in sel:                                             # (a few hundred thousand at most: fine in a build step)
        hh, ss, vv = colorsys.rgb_to_hsv(*rgb[i])
        rgb[i] = colorsys.hsv_to_rgb(hh if hue < 0 else hue, min(ss * ks, 1.0), min(vv * kv, 1.0))
    px[:, :3] = rgb
    img.pixels.foreach_set(px.reshape(-1))
    img.update()
    print("FINISH recoloured %d pixels" % len(sel), flush=True)


def main():
    a = sys.argv[sys.argv.index("--") + 1:]
    arg = lambda k, d=None: a[a.index(k) + 1] if k in a else d
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(arg("--src")))
    body = bpy.data.objects["Body"]
    mat = body.data.materials[0]
    mat.name = "AIPaint"
    if arg("--recolour"):
        hue, ks, kv = [float(v) for v in arg("--recolour").split(",")]
        for n in mat.node_tree.nodes:
            if n.type == 'TEX_IMAGE' and n.image:
                recolour(n.image, hue, ks, kv)
    if "--single" in a:
        for o in list(bpy.data.objects):
            if o != body:
                bpy.data.objects.remove(o, do_unlink=True)
    if arg("--tris"):
        n = sum(len(p.vertices) - 2 for p in body.data.polygons)
        want = int(arg("--tris"))
        if n > want:
            m = body.modifiers.new("Dec", 'DECIMATE')
            m.ratio = want / n
            bpy.context.view_layer.objects.active = body
            bpy.ops.object.modifier_apply(modifier="Dec")
    tris = sum(len(p.vertices) - 2 for o in bpy.data.objects if o.type == 'MESH' for p in o.data.polygons)
    out = os.path.abspath(arg("--out"))
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_yup=True,
                              export_apply=True, export_image_format='JPEG')
    print("FINISH %s: %d triangles, %.1f MB" % (os.path.basename(out), tris, os.path.getsize(out) / 1e6), flush=True)


main()
