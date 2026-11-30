"""
A contact sheet: pictures laid out in a grid, as one JPEG (for judging animation strips side by side).
    Blender -b --factory-startup --python tools/humans/contact_sheet.py -- out.jpg <columns> img1.jpg img2.jpg ...
"""
import sys

import bpy
import numpy as np

a = sys.argv[sys.argv.index("--") + 1:]
out, cols, files = a[0], int(a[1]), a[2:]
ims = []
for f in files:
    im = bpy.data.images.load(f)
    w, h = im.size
    ims.append(np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4))
h, w = ims[0].shape[:2]
rows = (len(ims) + cols - 1) // cols
sheet = np.ones((rows * h, cols * w, 4), np.float32)
for i, px in enumerate(ims):
    r, c = i // cols, i % cols
    ph, pw = min(px.shape[0], h), min(px.shape[1], w)
    sheet[(rows - 1 - r) * h:(rows - 1 - r) * h + ph, c * w:c * w + pw] = px[:ph, :pw]
img = bpy.data.images.new("sheet", cols * w, rows * h)
img.pixels = sheet.ravel()
img.filepath_raw = out
img.file_format = 'JPEG'
img.save()
