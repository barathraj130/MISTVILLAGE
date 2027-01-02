"""
The story's interiors, designed for close-up cutscenes (docs/STORY_BIBLE.md): each one the inside of its own
building in Coimbatore, with real materials (procedural textures generated here into godot/assets/interiors/tex,
plus the project's CC0 timber / plaster / rug and the CC0 Poly Haven monobloc chair), proper furniture and the
everyday things that make the place:
    home        Karthik's rented house in Ganapathy: a front hall (red-oxide floor, blue dado, Amma's sewing
                machine, the family photos, calendar, clock, the wall shrine), the kitchen (granite platform, gas
                stove and cylinder, vessel rack) and Karthik's room (cot, the phone on charge, shirts, the cap)
    dev_office  Raghavan Developers, 1st floor in Gandhipuram: reception under the company board, sofa, staff
                desks with computers, Karthik's small desk, Raghavan's glass cabin (executive desk, nameplate, the
                Mist Village photo, the layout plan, trophy cabinet, AC, blinds)
    coopbank    Kovai Nagar Cooperative Bank: counters behind glass, counter numbers, token display, row seating,
                slip desk, notice board, cash counting machine, strong-room door, ATM
    mess        Hotel Anna Mess: steel tables and benches, hand-wash row, cash counter, parotta griddle at the
                kitchen hatch, menu board, banana leaves, cold-drinks fridge
    police      Nagar Police Station: front desk with the signing register, visitors' bench, inspector's table,
                the lock-up, wireless set, notice board
Empties for the game: Entry / Exit, Mark_<who> (a person's spot, facing the empty's +Y), Cam_<shot> / Look_<shot>
(planned cameras), Light_tube_* / Light_window_* / Light_lamp_* (where the room's light comes from).
Blender -Y is the room's front (the door), so in Godot the door faces +Z.

    Blender -b --factory-startup --python tools/story_rooms.py -- [names...] [--preview previews/rooms] [--no-export]
"""
import json
import math
import random
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
OUT = os.path.join(ROOT, "godot", "assets", "interiors")
TEX = os.path.join(OUT, "tex")
GTEX = os.path.join(ROOT, "godot", "assets", "models", "textures")
DTEX = os.path.join(ROOT, "godot", "assets", "drive", "tex")
CHAIR = os.path.join(ROOT, "mapdata", "polyhaven", "plastic_monobloc_chair_01", "plastic_monobloc_chair_01.gltf")
SKETCHFAB = os.path.join(ROOT, "mapdata", "sketchfab", "props")    # CC-BY models, credited in docs/DATA_SOURCES.md
H = 3.0                       # ceiling height (houses); offices and the bank set their own


# ============================================================================ procedural textures
def _noise(n, octaves=5, seed=1):
    """Fractal value noise in [0, 1], n × n, tiling."""
    rng = np.random.default_rng(seed)
    out = np.zeros((n, n))
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        cells = 4 * 2 ** o
        g = rng.random((cells, cells))
        idx = np.arange(n) * cells / n
        i0 = np.floor(idx).astype(int) % cells
        i1 = (i0 + 1) % cells
        f = idx - np.floor(idx)
        f = f * f * (3 - 2 * f)
        row = g[i0][:, i0] * (1 - f)[None, :] + g[i0][:, i1] * f[None, :]
        row2 = g[i1][:, i0] * (1 - f)[None, :] + g[i1][:, i1] * f[None, :]
        layer = row * (1 - f)[:, None] + row2 * f[:, None]
        out += amp * layer
        tot += amp
        amp *= 0.5
    return out / tot


def _save(name, rgb):
    """rgb: n × n × 3 in [0, 1] → a PNG in godot/assets/interiors/tex and a Blender image."""
    os.makedirs(TEX, exist_ok=True)
    n = rgb.shape[0]
    img = bpy.data.images.new(name, n, n, alpha=False)
    px = np.ones((n, n, 4))
    px[:, :, :3] = np.clip(rgb[::-1], 0, 1)
    img.pixels.foreach_set(px.astype(np.float32).ravel())
    path = os.path.join(TEX, name + ".png")
    img.filepath_raw = path
    img.file_format = 'PNG'
    img.save()
    return img


def _tint(base, n, var=0.1, seed=1, octaves=5):
    v = _noise(n, octaves, seed)
    return np.clip(np.array(base)[None, None, :] * (1 - var + 2 * var * v)[:, :, None], 0, 1)


def _ell(yy, xx, cy, cx, ry, rx):
    return ((yy - cy) / ry) ** 2 + ((xx - cx) / rx) ** 2 < 1.0


def _portrait(n, people, sepia, seed, faded=False):
    """A studio photograph: a plain backdrop, each person head and shoulders (hair, eyes, brows, a moustache on
    the men, a bindi and flowers on the women), then sepia or faded colour, a vignette and grain."""
    yy, xx = np.mgrid[0:n, 0:n] / n
    img = np.ones((n, n, 3)) * np.array([0.62, 0.66, 0.7])[None, None, :]
    img *= (0.85 + 0.25 * (1 - yy))[:, :, None]                                   # the backdrop's light
    rng = np.random.default_rng(seed)
    for cx, hy, sc, kind, cloth in people:
        r = 0.11 * sc
        skin = np.array([0.62, 0.44, 0.32]) * float(rng.uniform(0.9, 1.1))
        img[_ell(yy, xx, hy + 0.36 * sc, cx, 0.2 * sc, 0.25 * sc) & (yy > hy + 0.18 * sc)] = cloth      # shoulders
        img[(np.abs(xx - cx) < 0.045 * sc) & (yy > hy + 0.08 * sc) & (yy < hy + 0.2 * sc)] = skin * 0.9     # neck
        if kind in ("man", "boy") and cloth[0] > 0.8:                             # a collar
            img[_ell(yy, xx, hy + 0.19 * sc, cx, 0.03 * sc, 0.08 * sc)] = np.array(cloth) * 0.85
        head = _ell(yy, xx, hy, cx, r * 1.18, r)
        img[head] = skin
        hair = np.array([0.05, 0.04, 0.04])
        if kind in ("woman", "girl"):
            img[_ell(yy, xx, hy - 0.02 * sc, cx, r * 1.12, r * 1.08) & ~_ell(yy, xx, hy + 0.04 * sc, cx, r * 1.05, r * 0.86)] = hair
            img[_ell(yy, xx, hy - 0.06 * sc, cx + 0.105 * sc, 0.02 * sc, 0.012 * sc)] = (0.98, 0.95, 0.85)   # jasmine
            img[_ell(yy, xx, hy - 0.035 * sc, cx, 0.007 * sc, 0.007 * sc)] = (0.7, 0.05, 0.05)              # the bindi
        else:
            img[_ell(yy, xx, hy - 0.06 * sc, cx, r * 0.75, r * 1.04) & (yy < hy - 0.035 * sc)] = hair
        for s in (-1, 1):
            img[_ell(yy, xx, hy - 0.005 * sc, cx + s * 0.038 * sc, 0.009 * sc, 0.014 * sc)] = (0.95, 0.93, 0.9)
            img[_ell(yy, xx, hy - 0.005 * sc, cx + s * 0.038 * sc, 0.008 * sc, 0.007 * sc)] = (0.08, 0.05, 0.04)
            img[(np.abs(yy - (hy - 0.03 * sc)) < 0.005 * sc) & (np.abs(xx - cx - s * 0.04 * sc) < 0.02 * sc)] = hair  # brows
        img[_ell(yy, xx, hy + 0.035 * sc, cx, 0.01 * sc, 0.016 * sc)] = skin * 0.8                                  # the nose
        if kind == "man":
            img[_ell(yy, xx, hy + 0.06 * sc, cx, 0.009 * sc, 0.035 * sc)] = hair                                    # moustache
        img[_ell(yy, xx, hy + 0.085 * sc, cx, 0.006 * sc, 0.022 * sc)] = skin * 0.6                                 # the mouth
    if sepia:
        lum = (img @ np.array([0.3, 0.55, 0.15]))[:, :, None]
        img = lum * np.array([1.05, 0.88, 0.66])[None, None, :]
    if faded:
        img = img * 0.8 + 0.15
    d = np.hypot(yy - 0.5, xx - 0.5)
    img *= (1.0 - 0.6 * np.clip(d - 0.3, 0, 1))[:, :, None]                       # vignette
    img *= (0.95 + 0.1 * rng.random((n, n)))[:, :, None]                           # grain
    return np.clip(img, 0, 1)


def _god(n):
    """A framed god's picture as in every house and shop: a red ground, a gold halo, a blue figure with a crown and
    a vel, flowers below."""
    yy, xx = np.mgrid[0:n, 0:n] / n
    img = np.ones((n, n, 3)) * np.array([0.7, 0.12, 0.08])[None, None, :]
    img *= (0.8 + 0.3 * (1 - np.hypot(yy - 0.4, xx - 0.5)))[:, :, None]
    halo = np.hypot(yy - 0.3, xx - 0.5)
    img[halo < 0.2] = (0.98, 0.78, 0.25)
    img[(halo > 0.2) & (halo < 0.215)] = (1.0, 0.92, 0.5)
    img[_ell(yy, xx, 0.33, 0.5, 0.09, 0.075)] = (0.25, 0.45, 0.8)                 # the face
    img[_ell(yy, xx, 0.22, 0.5, 0.06, 0.07) & (yy < 0.25)] = (0.95, 0.7, 0.15)    # the crown
    img[_ell(yy, xx, 0.66, 0.5, 0.26, 0.2)] = (0.25, 0.45, 0.8)                   # the body
    img[_ell(yy, xx, 0.62, 0.5, 0.2, 0.12)] = (0.95, 0.6, 0.1)                    # the silk
    img[(np.abs(xx - 0.72) < 0.008) & (yy > 0.25) & (yy < 0.9)] = (0.85, 0.7, 0.3)   # the vel
    img[_ell(yy, xx, 0.24, 0.72, 0.05, 0.022)] = (0.9, 0.8, 0.4)
    for k in range(9):                                                            # flowers along the foot
        img[_ell(yy, xx, 0.92, 0.1 + k * 0.1, 0.03, 0.03)] = ((0.98, 0.95, 0.85) if k % 2 else (0.95, 0.55, 0.1))
    return img


def make_textures():
    T = {}
    n = 1024
    # polished red oxide: deep red, cloudy, the mop's arcs as faint lighter sweeps
    ro = _tint((0.42, 0.11, 0.07), n, 0.12, 2)
    y, x = np.mgrid[0:n, 0:n] / n
    sweep = 0.5 + 0.5 * np.sin((x * 3 + np.sin(y * 9) * 0.3) * 2 * np.pi * 3)
    T["red_oxide"] = _save("red_oxide", ro * (0.92 + 0.12 * sweep[:, :, None] * _noise(n, 3, 5)[:, :, None]))
    # cream vitrified tiles, 2 × 2 per texture (60 cm), grout lines, each tile its own faint shade and veins
    t = _tint((0.86, 0.82, 0.74), n, 0.05, 3)
    vein = _noise(n, 6, 4)
    t *= (0.97 + 0.05 * np.abs(np.sin(vein * 25)))[:, :, None]
    for i in range(2):
        for j in range(2):
            t[i * n // 2:(i + 1) * n // 2, j * n // 2:(j + 1) * n // 2] *= 0.96 + 0.06 * ((i * 7 + j * 3) % 5) / 5
    g = 6
    for k in range(3):
        p = min(k * n // 2, n - 1)
        t[max(p - g, 0):p + g, :] = (0.55, 0.52, 0.48)
        t[:, max(p - g, 0):p + g] = (0.55, 0.52, 0.48)
    T["tile_cream"] = _save("tile_cream", t)
    # black granite (kitchen platform, counters): near-black with white, grey and gold specks
    rng = np.random.default_rng(7)
    gr = _tint((0.06, 0.06, 0.065), n, 0.25, 8, 3)
    for c, k in (((0.6, 0.6, 0.62), 2200), ((0.3, 0.3, 0.32), 5000), ((0.5, 0.42, 0.25), 900)):
        ys, xs = rng.integers(0, n, k), rng.integers(0, n, k)
        gr[ys, xs] = c
        gr[np.clip(ys + 1, 0, n - 1), xs] = c
    T["granite_black"] = _save("granite_black", gr)
    # bathroom: blue glazed wall tiles (10 cm), small grey anti-skid floor tiles
    bt = _tint((0.55, 0.72, 0.85), n, 0.04, 31, 3)
    for k in range(0, n, n // 6):
        bt[k:k + 4, :] = (0.85, 0.88, 0.9)
        bt[:, k:k + 4] = (0.85, 0.88, 0.9)
    T["bath_tiles"] = _save("bath_tiles", bt)
    bf = _tint((0.55, 0.56, 0.56), n, 0.08, 32, 4)
    for k in range(0, n, n // 8):
        bf[k:k + 4, :] = (0.35, 0.36, 0.36)
        bf[:, k:k + 4] = (0.35, 0.36, 0.36)
    T["bath_floor"] = _save("bath_floor", bf)
    # the bank's floor: grey-white speckled granite slabs, 1 per texture with a thin joint
    bg = _tint((0.74, 0.73, 0.71), n, 0.06, 9, 4)
    ys, xs = rng.integers(0, n, 20000), rng.integers(0, n, 20000)
    bg[ys, xs] = (0.25, 0.25, 0.27)
    bg[:4, :] = bg[:, :4] = (0.45, 0.44, 0.42)
    T["granite_grey"] = _save("granite_grey", bg)
    # walls: blue distemper (houses), its oil-paint dado, office off-white, police khaki-cream, mess green
    T["distemper_blue"] = _save("distemper_blue", _tint((0.62, 0.74, 0.84), n, 0.06, 11, 4))
    T["dado_blue"] = _save("dado_blue", _tint((0.22, 0.4, 0.58), 512, 0.04, 12, 3))
    T["wall_offwhite"] = _save("wall_offwhite", _tint((0.88, 0.86, 0.8), n, 0.04, 13, 4))
    T["wall_cream_police"] = _save("wall_cream_police", _tint((0.85, 0.78, 0.6), n, 0.07, 14, 4))
    T["wall_green_mess"] = _save("wall_green_mess", _tint((0.55, 0.72, 0.58), n, 0.07, 15, 4))
    T["dado_brown"] = _save("dado_brown", _tint((0.38, 0.22, 0.12), 512, 0.05, 16, 3))
    # a printed check bedsheet
    m = 512
    yy, xx = np.mgrid[0:m, 0:m]
    chk = ((yy // 32 + xx // 32) % 2)[:, :, None]
    T["bedsheet"] = _save("bedsheet", np.where(chk, np.array([0.7, 0.25, 0.22]), np.array([0.92, 0.85, 0.6])) *
                          (0.92 + 0.08 * _noise(m, 3, 17))[:, :, None])
    # the land layout plan: cream paper, roads, rows of numbered plots (lines only)
    lp = np.ones((n, n, 3)) * np.array([0.93, 0.9, 0.8])
    for k in range(1, 8):
        p = k * n // 8
        lp[p - 2:p + 2, 40:n - 40] = (0.35, 0.3, 0.25)
        lp[40:n - 40, p - 2:p + 2] = (0.35, 0.3, 0.25)
    lp[n // 2 - 18:n // 2 + 18, 40:n - 40] = (0.8, 0.78, 0.7)              # the main road
    lp[40:n - 40, n // 2 - 14:n // 2 + 14] = (0.8, 0.78, 0.7)
    lp[n // 8:n // 4, 5 * n // 8:3 * n // 4] = (0.55, 0.75, 0.5)             # the park
    T["layout_plan"] = _save("layout_plan", lp)
    # a Tamil calendar's picture (a temple gopuram in reds and golds, as blocks) above a white date grid
    cal = np.ones((m, m, 3)) * 0.95
    cal[:m // 2] = np.array([0.85, 0.35, 0.1]) * (0.7 + 0.5 * _noise(m, 4, 18)[:m // 2, :, None])
    for k in range(6):
        w = 60 - k * 8
        cal[60 + k * 35:95 + k * 35, m // 2 - w:m // 2 + w] = (0.9, 0.7, 0.2)
    for k in range(1, 6):
        cal[m // 2 + k * 40:m // 2 + k * 40 + 3, 30:m - 30] = 0.6
    T["calendar"] = _save("calendar", cal)
    # photographs: Appa's garlanded portrait, the family, the children, an old leader (police), the god's picture
    T["photo_appa"] = _save("photo_appa", _portrait(m, [(0.5, 0.36, 1.25, "man", (0.92, 0.92, 0.9))], True, 31))
    T["photo_family"] = _save("photo_family", _portrait(m, [(0.24, 0.36, 0.8, "man", (0.9, 0.9, 0.88)),
                                                         (0.44, 0.38, 0.75, "woman", (0.6, 0.1, 0.15)),
                                                         (0.64, 0.5, 0.6, "boy", (0.3, 0.45, 0.75)),
                                                         (0.8, 0.54, 0.55, "girl", (0.85, 0.5, 0.6))], True, 32, faded=True))
    T["photo_kids"] = _save("photo_kids", _portrait(m, [(0.34, 0.38, 0.85, "boy", (0.25, 0.42, 0.7)),
                                                     (0.66, 0.42, 0.78, "girl", (0.2, 0.55, 0.55))], False, 33))
    T["photo_sepia"] = _save("photo_sepia", _portrait(m, [(0.5, 0.38, 1.2, "man", (0.95, 0.95, 0.93))], True, 34))
    T["photo_god"] = _save("photo_god", _god(m))
    # a printed cotton curtain: cream with maroon five-petal flowers and green leaves
    cu = _tint((0.93, 0.86, 0.72), m, 0.05, 41, 3)
    yy, xx = np.mgrid[0:m, 0:m] / m
    for gy in range(4):
        for gx in range(4):
            cy, cx = (gy + 0.5) / 4, (gx + 0.5 + 0.5 * (gy % 2)) / 4 % 1.0
            for k in range(5):
                a = k * 2 * math.pi / 5
                cu[_ell(yy, xx, cy + 0.04 * math.sin(a), cx + 0.04 * math.cos(a), 0.03, 0.03)] = (0.6, 0.1, 0.12)
            cu[_ell(yy, xx, cy, cx, 0.018, 0.018)] = (0.95, 0.75, 0.2)
            cu[_ell(yy, xx, cy + 0.07, cx + 0.06, 0.02, 0.045)] = (0.25, 0.45, 0.22)
    T["curtain_print"] = _save("curtain_print", cu)
    yy, xx = np.mgrid[0:m, 0:m] / m
    T["photo_hills"] = _save("photo_hills", np.where((yy > 0.45 + 0.1 * np.sin(xx * 9))[:, :, None],
                                                     np.array([0.22, 0.45, 0.25]), np.array([0.7, 0.8, 0.9])) *
                             (0.85 + 0.2 * _noise(m, 4, 20))[:, :, None])
    # the mess's menu board: green with white writing-like strokes
    mb = _tint((0.08, 0.28, 0.16), m, 0.08, 21, 3)
    mb[16:22, 16:m - 16] = mb[m - 22:m - 16, 16:m - 16] = 0.85                  # a chalk border; the lines are real text
    T["menu_board"] = _save("menu_board", mb)
    # a notice board of circulars
    nb = _tint((0.55, 0.4, 0.25), m, 0.1, 22, 3)
    for k in range(7):
        x0, y0 = 30 + (k % 4) * 115, 30 + (k // 4) * 230
        nb[y0:y0 + 190, x0:x0 + 95] = (0.95, 0.94, 0.9)
        for r in range(8):
            nb[y0 + 20 + r * 20:y0 + 24 + r * 20, x0 + 10:x0 + 85] = 0.4
    T["notice"] = _save("notice", nb)
    # blue fabric (office partitions)
    T["fabric_blue"] = _save("fabric_blue", _tint((0.18, 0.28, 0.45), 512, 0.12, 23, 6))
    return T


# ============================================================================ materials
M = {}
FIT = ("photo_", "calendar", "notice", "menu_board", "layout_plan", "area_map")   # pictures: the image fits the face


def mat(key, colour=(0.8, 0.8, 0.8), rough=0.6, metal=0.0, tex=None, normal=None, emit=None, strength=1.0,
        alpha=1.0, scale=1.0):
    """A material; tex: a Blender image or a path (repeating every `scale` metres via the box UVs)."""
    if key in M:
        return M[key]
    m = bpy.data.materials.new(key)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*colour, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if tex is not None:
        it = nt.nodes.new("ShaderNodeTexImage")
        it.image = tex if not isinstance(tex, str) else bpy.data.images.load(tex, check_existing=True)
        nt.links.new(it.outputs["Color"], b.inputs["Base Color"])
    if normal is not None and os.path.exists(normal):
        nm = nt.nodes.new("ShaderNodeTexImage")
        nm.image = bpy.data.images.load(normal, check_existing=True)
        nm.image.colorspace_settings.name = 'Non-Color'
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(nm.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], b.inputs["Normal"])
    if emit is not None:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = strength
    if alpha < 1.0:
        b.inputs["Alpha"].default_value = alpha
        if hasattr(m, "surface_render_method"):
            m.surface_render_method = 'BLENDED'
        else:
            m.blend_method = 'BLEND'
    m["uv_scale"] = scale
    m["fit"] = key.startswith(FIT)
    M[key] = m
    return m


# ============================================================================ geometry
def _link(ob):
    bpy.context.scene.collection.objects.link(ob)
    return ob


def _uv_box(bm, scale, fit=False):
    """World-size box mapping: each face takes its UVs from the two axes it spans, `scale` metres per repeat.
    fit: a picture (photo, calendar, board): the image spans the face once, the right way round for the viewer."""
    uv = bm.loops.layers.uv.verify()
    lo = [min(v.co[i] for v in bm.verts) for i in range(3)]
    hi = [max(v.co[i] for v in bm.verts) for i in range(3)]
    for f in bm.faces:
        n = f.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        a, b = [(1, 2), (0, 2), (0, 1)][ax]
        for lp in f.loops:
            co = lp.vert.co
            if fit:
                u = (co[a] - lo[a]) / max(hi[a] - lo[a], 1e-6)
                v = (co[b] - lo[b]) / max(hi[b] - lo[b], 1e-6)
                if (ax == 1 and n[1] > 0) or (ax == 0 and n[0] < 0):          # seen from behind the axis: mirror
                    u = 1.0 - u
                lp[uv].uv = (u, v)
            else:
                lp[uv].uv = (co[a] / scale, co[b] / scale)


def box(c, size, m, bev=0.0, rot=(0, 0, 0)):
    """An axis box centred at c (metres), with world-scaled UVs; bev rounds its edges."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    if bev > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bev, segments=2, affect='EDGES')
    rm = Matrix.Rotation(rot[2], 4, 'Z') @ Matrix.Rotation(rot[1], 4, 'Y') @ Matrix.Rotation(rot[0], 4, 'X')
    bmesh.ops.transform(bm, matrix=Matrix.Translation(c) @ rm, verts=bm.verts)
    bm.normal_update()
    _uv_box(bm, m.get("uv_scale", 1.0) if m else 1.0, bool(m.get("fit", False)) if m else False)
    me = bpy.data.meshes.new("Box")
    bm.to_mesh(me)
    bm.free()
    me.materials.append(m)
    return _link(bpy.data.objects.new("Box", me))


def cyl(c, r, h, m, verts=24, rot=(0, 0, 0), r2=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=verts, radius1=r, radius2=r if r2 is None else r2, depth=h)
    rm = Matrix.Rotation(rot[2], 4, 'Z') @ Matrix.Rotation(rot[1], 4, 'Y') @ Matrix.Rotation(rot[0], 4, 'X')
    bmesh.ops.transform(bm, matrix=Matrix.Translation(c) @ rm, verts=bm.verts)
    _uv_box(bm, m.get("uv_scale", 1.0) if m else 1.0)
    me = bpy.data.meshes.new("Cyl")
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    me.materials.append(m)
    return _link(bpy.data.objects.new("Cyl", me))


def dome(c, r, h, m, sx=1.0, sy=1.0, segs=16):
    """A mound: the top half of a sphere r across (stretched by sx, sy), h high, its base at c (rice, an idli)."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=8, radius=1.0)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < -1e-4], context='VERTS')
    bmesh.ops.transform(bm, matrix=Matrix.Translation(c) @ Matrix.Diagonal((r * sx, r * sy, h, 1.0)), verts=bm.verts)
    _uv_box(bm, 1.0)
    me = bpy.data.meshes.new("Dome")
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    me.materials.append(m)
    return _link(bpy.data.objects.new("Dome", me))


FOODS = ("idli", "meals", "parotta", "dosa", "curd_rice")


def food(kind, x, y, z, toward=-1.0):
    """One dish on a banana leaf whose middle is x, y and top z, the eater on the far side from `toward` (-1: he
    faces -Y, the cups go along the leaf's far edge). Kinds as the game's menus name them (tasks.gd FOOD_ITEMS). Its
    parts are named Food_<kind>: the export keeps each dish one object of its own, the game shows the one ordered."""
    before = set(bpy.data.objects)
    steel = mat("steel", (0.74, 0.75, 0.77), 0.32, 0.55)
    f = toward

    def cup(dx, dy, key, col):                                     # a steel katori with a curry in it
        cyl((x + dx, y + dy * f, z + 0.018), 0.025, 0.036, steel, 20, r2=0.034)      # wider at the rim
        cyl((x + dx, y + dy * f, z + 0.036), 0.031, 0.003, mat(key, col, 0.3), 20)    # filled to the brim
    rice = mat("food_rice", (0.96, 0.95, 0.9), 0.75)
    golden = mat("food_golden", (0.85, 0.6, 0.28), 0.6)
    if kind == "idli":
        for dx, dy in ((-0.07, -0.02), (0.0, -0.03), (0.07, -0.02), (-0.035, 0.05)):
            dome((x + dx, y + dy * f, z), 0.036, 0.02, mat("food_idli", (0.95, 0.94, 0.88), 0.7))
        cyl((x + 0.06, y + 0.05 * f, z + 0.008), 0.035, 0.016, mat("food_vada", (0.6, 0.35, 0.12), 0.55), 20)
        cyl((x + 0.06, y + 0.05 * f, z + 0.009), 0.01, 0.018, mat("leaf_green", (0.2, 0.5, 0.18), 0.6), 12)   # its hole
        cup(-0.13, 0.1, "food_sambar", (0.8, 0.42, 0.1))
        cup(-0.05, 0.11, "food_chutney", (0.93, 0.92, 0.8))
    elif kind == "meals":
        dome((x, y, z), 0.07, 0.04, rice, sx=1.25)                 # the rice in the middle
        for k, (key, col) in enumerate((("food_sambar", (0.8, 0.42, 0.1)), ("food_rasam", (0.6, 0.2, 0.08)),
                                        ("food_kootu", (0.85, 0.72, 0.3)), ("food_curd", (0.97, 0.97, 0.95)))):
            cup(-0.14 + k * 0.08, 0.11, key, col)
        dome((x + 0.13, y - 0.02 * f, z), 0.035, 0.012, mat("food_poriyal", (0.42, 0.62, 0.22), 0.7), sx=1.3)
        cyl((x - 0.14, y - 0.03 * f, z + 0.003), 0.05, 0.003, mat("food_appalam", (0.95, 0.85, 0.55), 0.6), 24)
        dome((x + 0.15, y + 0.06 * f, z), 0.015, 0.01, mat("food_pickle", (0.7, 0.18, 0.08), 0.5))
    elif kind == "parotta":
        for k, (dx, dy) in enumerate(((-0.04, 0.0), (0.03, -0.02))):    # two, one leaning on the other
            cyl((x + dx, y + dy * f, z + 0.008 + k * 0.012), 0.085, 0.014, golden, 32, rot=(0.0, 0.12 * k, 0.0))
        cyl((x + 0.12, y + 0.08 * f, z + 0.025), 0.038, 0.05, steel, 24, r2=0.05)         # the salna bowl
        cyl((x + 0.12, y + 0.08 * f, z + 0.05), 0.047, 0.003, mat("food_salna", (0.55, 0.25, 0.08), 0.3), 24)
        dome((x + 0.13, y - 0.05 * f, z), 0.025, 0.018, mat("food_egg", (0.97, 0.95, 0.88), 0.5), sx=1.3)
        cyl((x + 0.13, y - 0.05 * f, z + 0.017), 0.013, 0.003, mat("food_yolk", (0.98, 0.7, 0.1), 0.4), 16)
    elif kind == "dosa":
        cyl((x, y, z + 0.028), 0.03, 0.38, golden, 24, rot=(0.0, math.pi / 2, 0.0), r2=0.012)    # the rolled dosa
        dome((x - 0.2, y, z), 0.028, 0.026, mat("food_masala", (0.9, 0.7, 0.2), 0.7))   # the potato at its open end
        cup(-0.08, 0.1, "food_chutney", (0.93, 0.92, 0.8))
        cup(0.0, 0.1, "food_sambar", (0.8, 0.42, 0.1))
        cup(0.08, 0.1, "food_red_chutney", (0.78, 0.25, 0.12))
    elif kind == "curd_rice":
        dome((x, y, z), 0.075, 0.045, mat("food_curd_rice", (0.97, 0.97, 0.94), 0.6), sx=1.2)
        rng = random.Random(7)                                     # mustard seeds and curry leaves on the mound
        for k in range(16):
            a, d = rng.uniform(0, math.tau), 0.065 * math.sqrt(rng.random())
            dx, dy = d * math.cos(a) * 1.2, d * math.sin(a)
            top = z + 0.045 * math.sqrt(max(1.0 - (dx / 0.09) ** 2 - (dy / 0.075) ** 2, 0.0)) - 0.001
            if k < 4:
                dome((x + dx, y + dy, top), 0.011, 0.002, mat("food_curry_leaf", (0.12, 0.35, 0.1), 0.5), sx=0.45)
            else:
                dome((x + dx, y + dy, top), 0.0035, 0.003, mat("food_seed", (0.1, 0.07, 0.05), 0.5))
        dome((x + 0.12, y + 0.06 * f, z), 0.018, 0.01, mat("food_pickle", (0.7, 0.18, 0.08), 0.5))
        cyl((x - 0.13, y - 0.02 * f, z + 0.003), 0.05, 0.003, mat("food_appalam", (0.95, 0.85, 0.55), 0.6), 24)
    for o in set(bpy.data.objects) - before:
        o.name = "Food_%s_part" % kind


def empty(name, loc, yaw=0.0):
    e = bpy.data.objects.new(name, None)
    e.location = loc
    e.rotation_euler = (0, 0, yaw)
    return _link(e)


def mark(name, x, y, yaw, z=0.0):
    empty("Mark_" + name, (x, y, z), yaw)          # (z: a raised floor, the judge's dais, a witness box)


def shot(name, cam, look):
    empty("Cam_" + name, cam)
    empty("Look_" + name, look)


def light(kind, loc, k):
    empty("Light_%s_%d" % (kind, k), loc)


def chair_poly(x, y, yaw, colour=None):
    """The CC0 Poly Haven monobloc chair, if it's on disk, else a simple one (either one a movable: _movable)."""
    before0 = set(bpy.data.objects)
    _chair_poly(x, y, yaw, colour)
    _movable("chair", before0)


def _chair_poly(x, y, yaw, colour=None):
    if os.path.exists(CHAIR):
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=CHAIR)
        new = [o for o in bpy.data.objects if o not in before]
        for o in new:
            if o.parent is None:
                o.location = (x, y, 0)
                o.rotation_mode = 'XYZ'                  # (glTF imports in quaternions: the euler turn was ignored,
                o.rotation_euler = (0, 0, yaw + math.pi)  #  every chair faced the door; yaw is the way the sitter faces,
                                                         #  as a mark's +Y: the model's own front is its -Y, 2026-12-14)
            if colour and o.type == 'MESH':
                for ms in o.material_slots:
                    if ms.material:
                        mc = ms.material.copy()
                        b = mc.node_tree.nodes.get("Principled BSDF")
                        for ln in list(b.inputs["Base Color"].links):
                            mc.node_tree.links.remove(ln)
                        b.inputs["Base Color"].default_value = (*colour, 1)
                        ms.material = mc
        return
    box((x, y, 0.44), (0.44, 0.42, 0.04), mat("plastic_red", (0.7, 0.1, 0.08), 0.4), 0.01)



SF = {}                                                                  # one import per prop (and per room)


def _sketchfab_mesh(path, drop, keep, decimate, recolour, paint=()):
    """Import a Sketchfab glb once: its meshes (less `drop`, or only `keep`) baked into one mesh, thinned, its
    textures no bigger than 512 px (they're small things in the room). The objects go; the mesh stays for sketchfab() to copy."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == 'MESH' and not any(d in o.name for d in drop)
              and (keep is None or any(k in o.name for k in keep))]
    for o in meshes:                                                     # bake the model's own transforms in first
        o.data = o.data.copy()
        o.data.transform(o.matrix_world)
    for o in new:
        if o not in meshes:
            bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.object.select_all(action='DESELECT')
    for o in meshes:
        o.parent = None
        o.matrix_world = Matrix.Identity(4)
        tris = sum(len(f.vertices) - 2 for f in o.data.polygons)
        if tris > decimate:
            md = o.modifiers.new("thin", 'DECIMATE')
            md.ratio = decimate / tris
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier=md.name)
        for ms in o.material_slots:
            for part, colour in (recolour or {}).items():
                if ms.material and part in ms.material.name:
                    b = ms.material.node_tree.nodes.get("Principled BSDF")
                    b.inputs["Base Color"].default_value = (*colour[:3], 1)
                    if len(colour) > 3:
                        b.inputs["Metallic"].default_value = colour[3]
            for part, x0, y0, x1, y1, dx in paint:
                if ms.material and part == ms.material.name:
                    _paint_over(ms.material, x0, y0, x1, y1, dx)
            if ms.material and ms.material.use_nodes:
                for n in ms.material.node_tree.nodes:
                    im = getattr(n, "image", None)
                    if im is not None and max(im.size) > 512:
                        im.scale(*(max(1, v * 512 // max(im.size)) for v in im.size))
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    me = ob.data
    bpy.data.objects.remove(ob, do_unlink=True)
    return me

def _paint_over(m, x0, y0, x1, y1, dx):
    """Cover a patch of a material's textures (colour, shine, bumps) with the texture dx pixels to its right (once per
    image)."""
    for n in m.node_tree.nodes:
        im = getattr(n, "image", None)
        if im is None or im.get("painted_%d_%d" % (x0, y0)):
            continue
        w, h = im.size
        px = np.empty(w * h * 4, dtype=np.float32)
        im.pixels.foreach_get(px)
        px = px.reshape(h, w, 4)
        r0, r1 = h - y1, h - y0                                          # Blender rows start at the bottom
        px[r0:r1, x0:x1] = px[r0:r1, x0 + dx:x1 + dx]
        im.pixels.foreach_set(px.ravel())
        im.update()
        im["painted_%d_%d" % (x0, y0)] = True


def sketchfab(name, loc, size, yaw=0.0, drop=(), keep=None, by="height", decimate=1200, recolour=None, paint=()):
    """A Sketchfab prop (mapdata/sketchfab/props/<name>.glb) joined into one mesh, its feet at loc, scaled so its
    height (by="height") or widest side (by="width") is `size` metres. drop / keep: mesh-name parts to leave out or
    to keep only (a model's table, its backdrop). Meshes over `decimate` triangles are thinned. recolour: {material
    name part: colour} for models that came without textures. paint: (material name part, x0, y0, x1, y1, dx) patches
of its textures (pixels, from the top left) covered with the paint dx pixels to the right: a brand name or
logo out (the game has no real brands). Returns None (and the caller builds its own) if the
    file isn't on this machine."""
    path = os.path.join(SKETCHFAB, name + ".glb")
    if not os.path.exists(path):
        return None
    key = (name, tuple(drop), tuple(keep or ()), tuple(sorted((recolour or {}).items())), tuple(paint))
    if key not in SF:
        SF[key] = _sketchfab_mesh(path, drop, keep, decimate, recolour, paint)
    ob = _link(bpy.data.objects.new("Prop_" + name, SF[key].copy()))     # copies share the materials and images
    vs = [v.co for v in ob.data.vertices]
    lo = Vector([min(v[i] for v in vs) for i in range(3)])
    hi = Vector([max(v[i] for v in vs) for i in range(3)])
    k = size / ((hi - lo).z if by == "height" else max((hi - lo).x, (hi - lo).y))
    centre = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
    ob.data.transform(Matrix.Translation(loc) @ Matrix.Rotation(yaw, 4, 'Z') @ Matrix.Scale(k, 4) @ Matrix.Translation(-centre))
    return ob


# ---- furniture pieces ----
def shell(w, d, h, floor, wall, ceiling, dado=None, dado_h=1.0, door_w=1.0, door_x=0.0, windows=(), night=False):
    """Floor, ceiling, four walls (a doorway in the front one at door_x), a painted dado band, skirting, and
    window openings: windows = [(wall 'L'|'R'|'B', centre along it, width, sill, height)] with bars and a
    bright sky beyond; a sill of 0 makes it a doorway into a room beyond (no bars, no sky: a door frame)."""
    t = 0.12
    box((0, 0, -0.05), (w, d, 0.1), floor)
    box((0, 0, h + 0.05), (w, d, 0.1), ceiling)
    walls = {"B": ((0, d / 2 + t / 2), (w + 2 * t, t), "x"), "L": ((-w / 2 - t / 2, 0), (t, d), "y"),
             "R": ((w / 2 + t / 2, 0), (t, d), "y")}
    for side, (pos, sz, along) in walls.items():
        cuts = sorted([wd for wd in windows if wd[0] == side], key=lambda wd: wd[1])
        length = sz[0] if along == "x" else sz[1]
        a = -length / 2
        segs = []
        for _, c, ww, sill, wh in cuts:
            segs.append((a, c - ww / 2))
            a = c + ww / 2
            for z0, z1 in ((0, sill), (sill + wh, h)):                     # under and over the window
                if z1 - z0 < 0.01:
                    continue
                cc = Vector((pos[0], pos[1], (z0 + z1) / 2))
                if along == "x":
                    cc.x = c
                    box(cc, (ww, t, z1 - z0), wall)
                else:
                    cc.y = c
                    box(cc, (t, ww, z1 - z0), wall)
        segs.append((a, length / 2))
        for s0, s1 in segs:
            if s1 - s0 < 0.01:
                continue
            mid = (s0 + s1) / 2
            if along == "x":
                box((mid, pos[1], h / 2), (s1 - s0, t, h), wall)
            else:
                box((pos[0], mid, h / 2), (t, s1 - s0, h), wall)
    # the front wall with its doorway
    left = (door_x - door_w / 2) - (-w / 2)
    right = w / 2 - (door_x + door_w / 2)
    box((-w / 2 + left / 2, -d / 2 - t / 2, h / 2), (left, t, h), wall)
    box((w / 2 - right / 2, -d / 2 - t / 2, h / 2), (right, t, h), wall)
    box((door_x, -d / 2 - t / 2, (h + 2.2) / 2), (door_w, t, h - 2.2), wall)
    wood = mat("door_frame", (0.35, 0.2, 0.1), 0.5, tex=os.path.join(GTEX, "warm_natural_timber_base.jpg"), scale=1.0)
    box((door_x, -d / 2 - 0.03, 2.24), (door_w + 0.14, 0.18, 0.08), wood, 0.005)
    for s in (-1, 1):
        box((door_x + s * (door_w / 2 + 0.035), -d / 2 - 0.03, 1.1), (0.07, 0.18, 2.2), wood, 0.005)
    if not night:                                       # (daylight beyond the door; at night the room's own dark outside)
        sky = mat("daylight", (1, 1, 1), 0.5, emit=(1.0, 0.98, 0.92), strength=2.2)
        box((door_x, -d / 2 - 0.6, 1.1), (door_w, 0.02, 2.2), sky)
    # the dado band and skirting inside
    if dado:
        for side, (pos, sz, along) in walls.items():
            if along == "x":
                box((0, pos[1] - t / 2 - 0.006, dado_h / 2), (w, 0.012, dado_h), dado)
                continue
            a = -d / 2                                                     # (broken at doorways)
            for _, c, ww, sill, wh in sorted([wd for wd in windows if wd[0] == side and wd[3] <= 0.01], key=lambda wd: wd[1]):
                if c - ww / 2 - a > 0.01:
                    box((pos[0] + (t / 2 + 0.006) * (1 if pos[0] < 0 else -1), (a + c - ww / 2) / 2, dado_h / 2), (0.012, c - ww / 2 - a, dado_h), dado)
                a = c + ww / 2
            box((pos[0] + (t / 2 + 0.006) * (1 if pos[0] < 0 else -1), (a + d / 2) / 2, dado_h / 2), (0.012, d / 2 - a, dado_h), dado)
    # windows: frame, iron bars, open shutters, sky
    bars = mat("window_bars", (0.1, 0.12, 0.1), 0.4, 0.6)
    shutter = mat("shutter_green", (0.15, 0.4, 0.28), 0.5)
    for side, c, ww, sill, wh in windows:
        pos, sz, along = walls[side]
        inward = Vector((0, -1, 0)) if side == "B" else (Vector((1, 0, 0)) if side == "L" else Vector((-1, 0, 0)))
        centre = Vector((c if along == "x" else pos[0], c if along == "y" else pos[1], sill + wh / 2))
        span = Vector((1, 0, 0)) if along == "x" else Vector((0, 1, 0))
        if sill <= 0.01:                                               # a doorway: just its wooden frame
            top_sz = (ww + 0.14, 0.18, 0.08) if along == "x" else (0.18, ww + 0.14, 0.08)
            box(centre + Vector((0, 0, wh / 2 + 0.04)), top_sz, wood, 0.005)
            for s in (-1, 1):
                box(centre + span * s * (ww / 2 + 0.035), (0.07, 0.18, wh) if along == "x" else (0.18, 0.07, wh), wood, 0.005)
            continue
        for k in range(int(ww / 0.12)):
            p = centre + span * (-ww / 2 + 0.06 + k * 0.12)
            box(p, (0.016, 0.016, wh) if True else None, bars)
        frame_sz = (ww + 0.1, 0.1, 0.06) if along == "x" else (0.1, ww + 0.1, 0.06)
        box(centre + Vector((0, 0, wh / 2)), frame_sz, wood)
        box(centre - Vector((0, 0, wh / 2)), frame_sz, wood)
        box(centre - inward * 0.5, (ww, 0.02, wh) if along == "x" else (0.02, ww, wh), sky)
        for s in (-1, 1):                                              # shutters open against the wall outside
            box(centre - inward * 0.08 + span * s * (ww / 2 + ww / 4), (ww / 2, 0.03, wh) if along == "x" else (0.03, ww / 2, wh), shutter)
        light("window", tuple(centre - inward * 0.2), len([o for o in bpy.data.objects if o.name.startswith("Light_window")]))
    empty("Entry", (door_x, -d / 2 + 0.9, 0), 0.0)
    empty("Exit", (door_x, -d / 2 + 0.35, 0), math.pi)


def curtain(x, y0, y1, z0, z1, m, folds=7):
    """A cotton curtain hanging from a rod: gathered into soft pleats (deep at the top where it's bunched on the
    rod, opening out lower down), the hem swinging a little; both sides of the cloth."""
    cols, rows = folds * 8, 12
    bm = bmesh.new()
    grid = []
    for r in range(rows + 1):
        t = r / rows                                         # 0 at the hem, 1 at the rod
        z = z0 + (z1 - z0) * t
        row = []
        for c in range(cols + 1):
            u = c / cols
            depth = 0.045 * (0.7 + 0.3 * t)                  # the pleats' depth
            off = depth * math.sin(u * folds * 2 * math.pi) + 0.012 * math.sin(u * 23.0 + t * 3.0) * (1 - t)
            row.append(bm.verts.new((x + off, y0 + (y1 - y0) * u, z)))
        grid.append(row)
    for r in range(rows):
        for c in range(cols):
            bm.faces.new((grid[r][c], grid[r][c + 1], grid[r + 1][c + 1], grid[r + 1][c]))
    bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.004)
    bm.normal_update()
    _uv_box(bm, m.get("uv_scale", 1.0))
    me = bpy.data.meshes.new("Curtain")
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    me.materials.append(m)
    _link(bpy.data.objects.new("Curtain", me))
    for k in range(folds + 1):                               # the rings on the rod
        cyl((x, y0 + (y1 - y0) * k / folds, z1 + 0.05), 0.02, 0.01, mat("steel", (0.74, 0.75, 0.77), 0.32, 0.55), 10,
            rot=(math.pi / 2, 0, 0))


def tube_light(x, y, z, along_x=True, k=0):
    tube = mat("tube_glow", (1, 1, 1), 0.3, emit=(0.95, 0.97, 1.0), strength=5.0)
    fit = mat("tube_fitting", (0.9, 0.9, 0.88), 0.4)
    box((x, y, z), (1.22, 0.07, 0.07) if along_x else (0.07, 1.22, 0.07), fit, 0.01)
    box((x, y, z - 0.035), (1.18, 0.04, 0.03) if along_x else (0.04, 1.18, 0.03), tube)
    light("tube", (x, y, z - 0.15), k)


def ceiling_fan(x, y, h):
    fan = sketchfab("ceiling_fan_lp", (x, y, h - 0.62), 1.2, by="width", decimate=4000)
    if fan is not None:
        cyl((x, y, h - 0.2), 0.012, 0.4, mat("steel", (0.74, 0.75, 0.77), 0.32, 0.55), 8)   # the down-rod
        return
    white = mat("fan_white", (0.9, 0.9, 0.88), 0.4)
    cyl((x, y, h - 0.25), 0.015, 0.5, mat("steel", (0.74, 0.75, 0.77), 0.32, 0.55), 8)
    cyl((x, y, h - 0.55), 0.11, 0.1, white, 20)
    for k in range(3):
        a = k * 2 * math.pi / 3
        box((x + math.cos(a) * 0.45, y + math.sin(a) * 0.45, h - 0.55), (0.75, 0.12, 0.012), white, 0.004, rot=(0.06, 0, a))


def table(x, y, w, d, h, top, legs, bev=0.01):
    box((x, y, h - 0.02), (w, d, 0.04), top, bev)
    for sx in (-1, 1):
        for sy in (-1, 1):
            box((x + sx * (w / 2 - 0.05), y + sy * (d / 2 - 0.05), (h - 0.04) / 2), (0.045, 0.045, h - 0.04), legs)


_MOVE = [0]


def _movable(kind, before):
    """The meshes made since `before` joined into one object, "Move_<kind>_<n>": exported as its own node (export),
    which the game makes a body you can push about (story.gd _load_room: a chair, a bin), not part of the room."""
    new = [o for o in bpy.data.objects if o not in before and o.type == 'MESH']
    if not new:
        return None
    bpy.ops.object.select_all(action='DESELECT')
    for o in new:
        o.select_set(True)
    bpy.context.view_layer.objects.active = new[0]
    bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')
    if len(new) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    bpy.ops.object.origin_set(type='ORIGIN_GEOMETRY', center='BOUNDS')
    _MOVE[0] += 1
    ob.name = "Move_%s_%d" % (kind, _MOVE[0])
    for o in [o for o in bpy.data.objects if o not in before and o.type == 'EMPTY' and not o.children]:
        bpy.data.objects.remove(o, do_unlink=True)      # (an imported chair's empty parents, now childless)
    return ob


def office_chair(x, y, yaw):
    before = set(bpy.data.objects)
    _office_chair(x, y, yaw)
    _movable("chair", before)


def _office_chair(x, y, yaw):
    black = mat("chair_black", (0.04, 0.04, 0.045), 0.5)
    chrome = mat("chrome", (0.82, 0.82, 0.84), 0.2, 0.6)
    cyl((x, y, 0.25), 0.02, 0.42, chrome, 10)
    for k in range(5):
        a = yaw + k * 2 * math.pi / 5
        box((x + math.cos(a) * 0.17, y + math.sin(a) * 0.17, 0.05), (0.34, 0.04, 0.03), black, 0.01, rot=(0, 0, a))
    box((x, y, 0.47), (0.5, 0.48, 0.08), black, 0.03)
    bx, by = x - math.sin(yaw) * -0.23, y + math.cos(yaw) * -0.23
    box((bx, by, 0.82), (0.46, 0.06, 0.6) if abs(math.cos(yaw)) > 0.5 else (0.06, 0.46, 0.6), black, 0.03)


def frame(x, y, z, w, h, picture, face_y=-1, facing="-y"):
    """A framed picture on a wall, facing into the room ("-y": on a back wall; "+x": on the left wall)."""
    wood = mat("frame_wood", (0.25, 0.14, 0.07), 0.45)
    if facing == "+x":
        box((x, y, z), (0.03, w + 0.06, h + 0.06), wood, 0.005)
        box((x + 0.017, y, z), (0.004, w, h), picture)
        return
    box((x, y, z), (w + 0.06, 0.03, h + 0.06), wood, 0.005)
    box((x, y + face_y * 0.017, z), (w, 0.004, h), picture)


def almirah(x, y, yaw=0.0, mirror=True):
    steel = mat("almirah_grey", (0.42, 0.45, 0.43), 0.35, 0.6)
    box((x, y, 0.95), (0.92, 0.52, 1.9), steel, 0.01, rot=(0, 0, yaw))
    front = Vector((0, -0.27, 0))
    front.rotate(Matrix.Rotation(yaw, 3, 'Z'))
    box(Vector((x, y, 0.95)) + front, (0.01 if abs(math.sin(yaw)) > 0.5 else 0.88, 0.01 if abs(math.sin(yaw)) <= 0.5 else 0.88, 1.84),
        mat("almirah_line", (0.2, 0.22, 0.2), 0.4, 0.6))
    if mirror:
        box(Vector((x, y, 1.25)) + front * 1.03, (0.3, 0.008, 0.9) if abs(math.sin(yaw)) <= 0.5 else (0.008, 0.3, 0.9),
            mat("mirror", (0.85, 0.88, 0.9), 0.02, 1.0))


# ============================================================================ the rooms
def bathroom(T, wall_x, door_y):
    """The bathroom off the hall (beyond its left wall at wall_x, the doorway at door_y): a bucket bath room as in
    any Coimbatore house: blue glazed tiles to shoulder height, a grey floor tiled to a drain, the tap low on the
    wall with a bucket and mug under it, a low plastic stool, a shelf with soap and the toothbrush cup, a small
    mirror, a high ventilator window, a bulb."""
    w, d, h = 1.7, 1.7, H
    x0 = wall_x - 0.06 - w / 2                                           # its centre
    y0 = door_y
    tile = mat("bath_tiles", (1, 1, 1), 0.15, tex=T["bath_tiles"], scale=0.6)
    floor_t = mat("bath_floor", (1, 1, 1), 0.3, tex=T["bath_floor"], scale=0.6)
    paint = mat("bath_paint", (0.86, 0.9, 0.9), 0.85)
    box((x0, y0, -0.05), (w + 0.24, d + 0.24, 0.1), floor_t)
    box((x0, y0, h + 0.05), (w + 0.24, d + 0.24, 0.1), paint)
    t = 0.12
    box((x0 - w / 2 - t / 2, y0, h / 2), (t, d + 2 * t, h), paint)               # the far wall
    for s in (-1, 1):
        box((x0, y0 + s * (d / 2 + t / 2), h / 2), (w, t, h), paint)
    for s in (-1, 1):                                                    # the tiles, to shoulder height
        box((x0, y0 + s * (d / 2 - 0.006), 0.8), (w, 0.012, 1.6), tile)
    box((x0 - w / 2 + 0.006, y0, 0.8), (0.012, d, 1.6), tile)
    box((x0 - w / 2 + 0.3, y0 - d / 2 + 0.3, 0.003), (0.12, 0.12, 0.006), mat("drain", (0.3, 0.3, 0.32), 0.3, 0.8))
    steel = mat("steel", (0.74, 0.75, 0.77), 0.32, 0.55)
    tap_x = x0 - w / 2 + 0.06
    cyl((tap_x + 0.06, y0, 0.62), 0.016, 0.12, steel, 12, rot=(0, math.pi / 2, 0))     # the tap
    cyl((tap_x + 0.11, y0, 0.58), 0.012, 0.08, steel, 12)
    cyl((tap_x + 0.03, y0, 0.66), 0.025, 0.04, steel, 12, rot=(0, math.pi / 2, 0))
    if sketchfab("plastic_bucket", (tap_x + 0.3, y0, 0.0), 0.4, yaw=0.6) is None:
        cyl((tap_x + 0.28, y0, 0.2), 0.17, 0.4, mat("bucket_blue", (0.12, 0.35, 0.75), 0.35), 32, r2=0.21)
    cyl((tap_x + 0.3, y0, 0.33), 0.19, 0.01, mat("water", (0.35, 0.6, 0.8), 0.05), 32)
    mug = mat("mug_orange", (0.95, 0.4, 0.15), 0.35)
    cyl((tap_x + 0.55, y0 + 0.28, 0.06), 0.06, 0.12, mug, 20)
    stool = mat("plastic_red", (0.7, 0.1, 0.08), 0.4)
    box((x0 + 0.1, y0 - 0.35, 0.22), (0.32, 0.32, 0.04), stool, 0.02)
    for sx in (-1, 1):
        for sy in (-1, 1):
            box((x0 + 0.1 + sx * 0.13, y0 - 0.35 + sy * 0.13, 0.1), (0.03, 0.03, 0.2), stool)
    shelf_y = y0 + d / 2 - 0.1
    box((x0 - 0.2, shelf_y, 1.25), (0.5, 0.16, 0.02), mat("shelf_white", (0.95, 0.95, 0.93), 0.3), 0.004)
    box((x0 - 0.35, shelf_y, 1.28), (0.09, 0.05, 0.03), mat("soap", (0.95, 0.62, 0.48), 0.4), 0.01)
    ceramic = {"ceramic": (0.93, 0.93, 0.9), "metal": (0.74, 0.75, 0.77, 0.8)}
    if sketchfab("basic_bathroom_accessories", (x0 - 0.12, shelf_y, 1.26), 0.1, keep=("toothbrushHolder",), recolour=ceramic) is None:
        cyl((x0 - 0.12, shelf_y, 1.31), 0.03, 0.1, mat("cup_green", (0.3, 0.65, 0.4), 0.3), 16)
    sketchfab("basic_bathroom_accessories", (x0 - 0.02, shelf_y, 1.26), 0.15, keep=("soapDispenser",), recolour=ceramic)
    for k in range(2):                                                   # toothbrushes in the cup
        cyl((x0 - 0.13 + k * 0.02, shelf_y, 1.4), 0.004, 0.16, mat("brush_%d" % k, ((0.2, 0.5, 0.9), (0.9, 0.3, 0.3))[k], 0.3), 8, rot=(0.1 * (k - 0.5), 0, 0))
    box((x0 - 0.2, shelf_y + 0.04, 1.6), (0.36, 0.01, 0.45), mat("mirror", (0.85, 0.88, 0.9), 0.02, 1.0))
    box((x0 - 0.2, y0 - d / 2 - 0.0, 2.45), (0.5, 0.02, 0.3), mat("daylight", (1, 1, 1), 0.5, emit=(1.0, 0.98, 0.92), strength=2.2))   # the ventilator
    for k in range(4):
        box((x0 - 0.38 + k * 0.12, y0 - d / 2 + 0.01, 2.45), (0.02, 0.02, 0.3), mat("window_bars", (0.1, 0.12, 0.1), 0.4, 0.6))
    cyl((x0, y0, h - 0.08), 0.04, 0.08, mat("bulb", (1, 1, 0.9), 0.3, emit=(1.0, 0.95, 0.85), strength=6), 16)
    light("tube", (x0, y0, h - 0.3), 9)
    # (the door: a plank door standing open into the bathroom)
    box((wall_x - 0.06 - 0.02, y0 + 0.4 + 0.33, 1.05), (0.04, 0.68, 2.05), mat("door_teak", (1, 1, 1), 0.5,
        tex=os.path.join(GTEX, "dark_timber_deck_base.jpg"), scale=1.0), 0.005, rot=(0, 0, 0.0))
    shot("bathroom", (wall_x + 0.9, y0 - 0.1, 1.6), (x0 - 0.3, y0, 0.7))


def home(T):
    W, D = 7.6, 6.0
    floor = mat("red_oxide", (1, 1, 1), 0.18, tex=T["red_oxide"], scale=2.0)
    wall = mat("distemper_blue", (1, 1, 1), 0.92, tex=T["distemper_blue"], normal=os.path.join(DTEX, "plaster_normal.jpg"), scale=2.5)
    dado = mat("dado_blue", (1, 1, 1), 0.3, tex=T["dado_blue"], scale=1.0)
    ceil = mat("ceiling_white", (0.93, 0.93, 0.9), 0.95)
    shell(W, D, H, floor, wall, ceil, dado, 1.0, door_w=1.0, door_x=-1.2,
          windows=[("L", 1.75, 0.9, 0.9, 1.2), ("R", 1.6, 0.9, 0.9, 1.2), ("B", 2.6, 0.7, 1.1, 0.9),
                   ("L", -0.45, 0.8, 0.0, 2.1)])                           # the bathroom's doorway off the hall
    bathroom(T, -W / 2 - 0.12, -0.45)
    # partitions: the hall (left), Karthik's room (right back), the kitchen (left back)
    part = wall
    box((1.4, 1.2, H / 2), (0.1, 3.6, H), part)                     # hall | Karthik's room, a doorway at y=-0.4
    box((1.4, -2.6, H / 2), (0.1, 0.8, H), part)
    box((1.4, -1.3, H - 0.4), (0.1, 1.8, 0.8), part)
    box((-2.4, 2.05, H / 2), (0.1, 1.9, H), part)                   # the kitchen corner, back left, its doorway
    box((-2.4, 0.7, H - 0.4), (0.1, 0.8, 0.8), part)                # at y 0.3..1.1 under a lintel
    box((-3.2, 0.25, H / 2), (1.6, 0.1, H), part)
    curtain(-2.4, 0.3, 1.1, 0.12, 2.25, mat("curtain_print", (1, 1, 1), 0.9, tex=T["curtain_print"], scale=0.45))
    cyl((-2.4, 0.7, 2.3), 0.012, 0.8, mat("steel", (0.74, 0.75, 0.77), 0.32, 0.55), 8, rot=(math.pi / 2, 0, 0))
    wood = mat("timber", (1, 1, 1), 0.55, tex=os.path.join(GTEX, "warm_natural_timber_base.jpg"),
               normal=os.path.join(GTEX, "warm_natural_timber_normal.png"), scale=1.2)
    steel = mat("steel", (0.74, 0.75, 0.77), 0.32, 0.55)
    # Amma's sewing machine on its iron stand, by the window
    black = mat("machine_black", (0.03, 0.03, 0.035), 0.3, 0.2)
    box((-3.3, -1.4, 0.74), (0.5, 0.95, 0.04), wood, 0.01)
    box((-3.3, -1.4, 0.35), (0.42, 0.06, 0.7), black)
    box((-3.3, -1.75, 0.08), (0.35, 0.25, 0.03), black)             # the treadle
    box((-3.25, -1.45, 0.86), (0.18, 0.4, 0.14), black, 0.03)
    box((-3.25, -1.62, 1.0), (0.14, 0.08, 0.16), black, 0.03)
    cyl((-3.25, -1.2, 0.86), 0.06, 0.03, steel, 16, rot=(0, math.pi / 2, 0))
    box((-3.35, -1.2, 0.78), (0.4, 0.4, 0.04), mat("cloth_pink", (0.85, 0.42, 0.55), 0.9), 0.01)
    chair_poly(-2.75, -1.4, math.pi / 2, (0.7, 0.12, 0.1))             # (at the sewing machine, facing it)
    # the hall: plastic chairs, a TV on its cabinet, the steel almirah, a mat rolled in the corner
    for x, y in ((-0.4, 0.9), (0.4, 0.9), (-0.2, -0.6)):       # (each turned to the TV: the user, 2026-12-14)
        chair_poly(x, y, math.atan2(x, 2.7 - y), (0.72, 0.12, 0.1))
    box((0.0, 2.65, 0.32), (1.1, 0.42, 0.64), wood, 0.01)
    box((0.0, 2.7, 0.92), (0.82, 0.08, 0.5), mat("tv_black", (0.02, 0.02, 0.025), 0.15), 0.01)
    almirah(1.08, -2.45, -math.pi / 2)
    cyl((-0.4, 2.7, 0.08), 0.08, 0.9, mat("mat_reed", (0.75, 0.62, 0.38), 0.9), 16, rot=(0, math.pi / 2, 0))
    # the back wall: the family photos (Appa garlanded), the calendar, the clock, a switchboard by the door
    frame(-1.4, D / 2 - 0.02, 1.95, 0.42, 0.52, mat("photo_appa", (1, 1, 1), 0.7, tex=T["photo_appa"]))
    garland = mat("garland", (0.95, 0.55, 0.1), 0.9)
    for k in range(9):
        a = math.pi * k / 8
        cyl((-1.4 + 0.26 * math.cos(a), D / 2 - 0.05, 1.68 - 0.06 * math.sin(a)), 0.03, 0.06, garland, 8, rot=(math.pi / 2, 0, 0))
    frame(-0.65, D / 2 - 0.02, 1.9, 0.62, 0.45, mat("photo_family", (1, 1, 1), 0.7, tex=T["photo_family"]))
    frame(0.0, D / 2 - 0.02, 1.9, 0.32, 0.42, mat("photo_kids", (1, 1, 1), 0.6, tex=T["photo_kids"]))
    box((0.8, D / 2 - 0.02, 1.7), (0.42, 0.01, 0.62), mat("calendar", (1, 1, 1), 0.8, tex=T["calendar"]))
    # the shrine in the left wall: a niche, a small framed picture, a brass lamp lit
    brass = mat("brass", (0.8, 0.6, 0.25), 0.3, 1.0)
    box((-W / 2 + 0.06, 1.3, 1.5), (0.12, 0.6, 0.06), wood, 0.005)
    frame(-W / 2 + 0.03, 1.3, 1.8, 0.25, 0.3, mat("photo_god", (1, 1, 1), 0.5, tex=T["photo_god"]), facing="+x")
    cyl((-W / 2 + 0.15, 1.15, 1.6), 0.05, 0.12, brass, 16)
    cyl((-W / 2 + 0.15, 1.15, 1.69), 0.01, 0.025, mat("flame", (1, 0.6, 0.2), 0.5, emit=(1, 0.55, 0.15), strength=10), 8)
    light("lamp", (-W / 2 + 0.3, 1.15, 1.7), 0)
    cyl((-W / 2 + 0.3, 2.0, 0.22), 0.16, 0.36, brass, 20, r2=0.1)   # the brass water pot
    # the kitchen: granite platform, the stove, the red cylinder below, a vessel rack, the mixie
    gran = mat("granite_black", (1, 1, 1), 0.15, tex=T["granite_black"], scale=1.0)
    box((-3.1, 2.6, 0.82), (1.3, 0.6, 0.05), gran, 0.005)
    box((-3.1, 2.6, 0.4), (1.3, 0.55, 0.8), mat("cement_kitchen", (0.55, 0.53, 0.5), 0.9))
    box((-3.3, 2.6, 0.9), (0.62, 0.38, 0.08), steel, 0.01)
    for s in (-1, 1):
        cyl((-3.3 + s * 0.15, 2.6, 0.95), 0.07, 0.02, black, 16)
    unbrand = (("Cylinder_1", 245, 65, 412, 325, 185), ("Cylinder_1", 240, 595, 412, 825, 185))   # its maker's name and logo
    if sketchfab("indane_gas_cylinder_-_low_poly", (-2.66, 2.06, 0.0), 0.68, yaw=2.4, paint=unbrand) is None:
        cyl((-3.3, 2.55, 0.3), 0.15, 0.55, mat("cylinder_red", (0.7, 0.08, 0.06), 0.35), 20)
    cyl((-2.75, 2.2, 0.75), 0.006, 0.3, mat("hose_black", (0.05, 0.05, 0.05), 0.6), 8, rot=(0.9, 0, 0.5))   # the hose up to the stove
    box((-3.1, 2.84, 1.55), (1.2, 0.25, 0.03), wood)
    for k in range(5):
        cyl((-3.6 + k * 0.25, 2.84, 1.68), 0.09, 0.22, steel, 16)
    box((-2.65, 2.6, 0.99), (0.16, 0.16, 0.28), mat("mixie_white", (0.92, 0.92, 0.9), 0.35), 0.03)
    # Karthik's room: the cot and its sheet, the table with the phone on charge, shirts on hooks, the cap
    sheet = mat("bedsheet", (1, 1, 1), 0.85, tex=T["bedsheet"], scale=0.8)
    box((2.75, 2.2, 0.22), (1.95, 0.95, 0.44), wood, 0.01)
    box((2.75, 2.2, 0.52), (1.9, 0.9, 0.14), sheet, 0.04)
    box((3.45, 2.2, 0.64), (0.4, 0.62, 0.1), mat("pillow", (0.93, 0.93, 0.9), 0.85), 0.04)
    table(2.6, 0.0, 0.7, 0.45, 0.74, wood, wood)
    box((2.5, 0.0, 0.75), (0.075, 0.15, 0.01), mat("phone_black", (0.02, 0.02, 0.025), 0.15), 0.003)
    box((2.75, 0.18, 0.76), (0.04, 0.03, 0.03), mat("charger_white", (0.93, 0.93, 0.9), 0.4))
    shirts = (mat("shirt_blue", (0.3, 0.5, 0.8), 0.85), mat("shirt_white", (0.92, 0.92, 0.9), 0.85), mat("shirt_check", (0.6, 0.25, 0.2), 0.85))
    for k, sm in enumerate(shirts):
        box((W / 2 - 0.08, -0.9 + k * 0.45, 1.45), (0.05, 0.42, 0.62), sm, 0.02)
    cyl((W / 2 - 0.1, -1.5, 1.85), 0.11, 0.08, mat("cap_black", (0.06, 0.06, 0.08), 0.8), 20, rot=(0, math.pi / 2, 0))
    box((W / 2 - 0.03, 0.5, 1.6), (0.02, 0.35, 0.5), mat("mirror", (0.85, 0.88, 0.9), 0.02, 1.0))
    # lights, fans
    tube_light(-0.6, 0.0, H - 0.05, True, 0)
    tube_light(2.6, 1.0, H - 0.05, False, 1)
    tube_light(-3.1, 2.0, H - 0.05, True, 2)
    ceiling_fan(-0.6, 0.6, H)
    ceiling_fan(2.6, 1.2, H)
    mark("amma", -1.5, 0.5, math.pi)
    chair_poly(-1.5, 0.53, math.pi, (0.72, 0.12, 0.1))                    # Amma's chair by the curtain, facing the door as she does
    mark("divya", -0.5, -0.6, 0.74)
    mark("karthik", -1.1, -1.5, 0.0)
    mark("karthik_room", 2.3, 0.5, math.pi)
    mark("door", -1.2, -2.6, math.pi)
    # the places Karthik walks to in the morning (story "home" visits)
    mark("bathroom", -4.75, -0.45, -math.pi / 2)                          # inside, at the tap and bucket
    mark("wardrobe", 3.15, -0.45, -math.pi / 2)                           # his shirts on the hooks
    mark("kitchen", -1.95, 0.75, math.pi / 2)                             # at the kitchen doorway, Amma inside
    mark("amma_kitchen", -3.0, 1.4, -math.pi / 2)
    mark("amma_dinner", -1.45, 2.12, math.pi)                            # at dinner: on her chair by the dining corner
    chair_poly(-1.45, 2.15, math.pi, (0.72, 0.12, 0.1))
    chair_poly(2.3, 0.53, math.pi, (0.72, 0.12, 0.1))                    # Karthik's chair at his table (he sat on air
                                                                          #  there, the user 2026-12-16; last: chair_7)
    mark("door_shelf", -0.5, -2.35, math.pi)                              # the shelf by the door: wallet, phone, keys
    box((-0.5, -D / 2 + 0.11, 1.05), (0.5, 0.18, 0.025), mat("timber", (1, 1, 1), 0.55), 0.004)
    box((-0.62, -D / 2 + 0.11, 1.075), (0.11, 0.08, 0.02), mat("wallet_brown", (0.35, 0.2, 0.1), 0.6), 0.004)
    box((-0.45, -D / 2 + 0.11, 1.07), (0.075, 0.15, 0.01), mat("phone_black", (0.02, 0.02, 0.025), 0.15), 0.003)
    for k in range(2):                                                   # the keys on hooks below
        cyl((-0.3 + k * 0.08, -D / 2 + 0.04, 0.95), 0.006, 0.03, mat("brass", (0.8, 0.6, 0.25), 0.3, 1.0), 8, rot=(math.pi / 2, 0, 0))
        box((-0.3 + k * 0.08, -D / 2 + 0.06, 0.9), (0.02, 0.004, 0.06), mat("steel", (0.74, 0.75, 0.77), 0.32, 0.55))
    shot("wide", (0.45, -2.55, 2.2), (-1.6, 1.2, 1.0))
    shot("amma", (-1.0, -0.75, 1.32), (-1.5, 0.5, 1.12))                 # (she sits on the chair at her mark)
    shot("divya", (-1.0, 0.15, 1.5), (-0.5, -0.6, 1.4))
    shot("karthik", (-1.25, 0.0, 1.6), (-1.1, -1.5, 1.5))
    shot("photos", (-0.7, 1.4, 1.65), (-0.7, D / 2, 1.9))
    shot("room", (1.9, -1.8, 1.9), (2.8, 1.0, 0.8))
    shot("kitchen", (-2.65, 0.45, 1.8), (-3.3, 2.6, 1.0))
    shot("breakfast", (-0.7, 0.4, 1.3), (-1.6, 1.5, 0.2))


def dev_office(T):
    W, D, h = 9.0, 7.0, 3.1
    floor = mat("tile_cream", (1, 1, 1), 0.12, tex=T["tile_cream"], scale=1.2)
    wall = mat("wall_offwhite", (1, 1, 1), 0.9, tex=T["wall_offwhite"], normal=os.path.join(DTEX, "plaster_normal.jpg"), scale=2.5)
    ceil = mat("false_ceiling", (0.95, 0.95, 0.93), 0.9)
    shell(W, D, h, floor, wall, ceil, None, door_w=1.2, door_x=1.8, windows=[("R", 0.8, 1.6, 0.9, 1.5), ("B", -2.6, 1.4, 1.0, 1.3)])
    wood = mat("timber_dark", (1, 1, 1), 0.45, tex=os.path.join(GTEX, "dark_timber_deck_base.jpg"), scale=1.5)
    gran = mat("granite_black", (1, 1, 1), 0.15, tex=T["granite_black"], scale=1.0)
    glass = mat("glass", (0.6, 0.72, 0.75), 0.05, alpha=0.12)
    steel = mat("steel", (0.74, 0.75, 0.77), 0.32, 0.55)
    # reception under the company board on the right wall, by the door (the receptionist's back to the board; it
    # stood across the room once, over Karthik's chair: he sat inside the counter, the user 2026-12-16)
    box((3.4, -1.75, 0.55), (0.55, 1.5, 1.1), wood, 0.02)
    box((3.4, -1.75, 1.12), (0.62, 1.6, 0.04), gran, 0.005)
    office_chair(4.05, -1.75, math.pi / 2)
    sofa = mat("leather_brown", (0.28, 0.14, 0.08), 0.4)
    box((3.6, -3.0, 0.22), (1.8, 0.75, 0.44), sofa, 0.06)
    box((3.6, -3.32, 0.62), (1.8, 0.16, 0.5), sofa, 0.06)
    for s in (-1, 1):
        box((3.6 + s * 0.85, -3.0, 0.45), (0.14, 0.75, 0.5), sofa, 0.06)
    cyl((W / 2 - 0.4, 3.0, 0.3), 0.22, 0.6, mat("pot_clay", (0.55, 0.3, 0.18), 0.85), 20)
    for k in range(7):                                           # an areca palm's fronds
        a = k * 0.9
        box((W / 2 - 0.4 + 0.25 * math.cos(a), 3.0 + 0.25 * math.sin(a), 1.2), (0.6, 0.05, 0.02),
            mat("palm_leaf", (0.2, 0.45, 0.18), 0.7), rot=(0.6, 0, a))
    box((W / 2 - 0.35, 2.2, 0.6), (0.32, 0.32, 1.2), mat("dispenser", (0.92, 0.92, 0.9), 0.4), 0.03)
    # the staff: two desks with partitions and computers, Suresh's desk, Karthik's small desk by the door
    fabric = mat("fabric_blue", (1, 1, 1), 0.9, tex=T["fabric_blue"], scale=0.6)
    screen = mat("screen", (0.05, 0.1, 0.15), 0.1, emit=(0.25, 0.45, 0.7), strength=1.5)
    for k, (x, y) in enumerate(((1.0, 0.8), (2.6, 0.8))):
        table(x, y, 1.4, 0.75, 0.75, mat("desk_top", (0.75, 0.68, 0.55), 0.5), steel)
        box((x, y + 0.4, 1.0), (1.45, 0.05, 1.0), fabric, 0.01)
        box((x, y + 0.2, 1.02), (0.55, 0.04, 0.33), mat("monitor", (0.04, 0.04, 0.045), 0.3), 0.01)
        box((x, y + 0.18, 1.02), (0.5, 0.005, 0.28), screen)
        box((x, y - 0.1, 0.77), (0.45, 0.15, 0.02), mat("keyboard", (0.08, 0.08, 0.09), 0.4))
        office_chair(x, y - 0.6, 0.0)
    # Karthik's desk: left of the door, out of the way in and out (it stood in the doorway's path, the user 2026-12-26)
    table(-0.3, -2.4, 1.0, 0.6, 0.75, mat("desk_top", (0.75, 0.68, 0.55), 0.5), steel)
    box((-0.45, -2.45, 0.76), (0.075, 0.15, 0.01), mat("phone_black", (0.02, 0.02, 0.025), 0.15), 0.003)
    box((-0.15, -2.3, 0.77), (0.04, 0.03, 0.03), mat("charger_white", (0.93, 0.93, 0.9), 0.4))
    # (his steel tumbler, the fuel slips and a pen are things he can pick up: story/interactables.json "inspect")
    office_chair(-0.3, -1.9, math.pi)
    # Raghavan's cabin, back left behind glass with a frosted band, a wooden door
    box((-0.7, -0.2, h / 2), (0.06, 0.06, h), steel)
    box((-2.6, -0.2, h / 2), (3.8, 0.02, h), glass)
    box((-2.6, -0.21, 1.35), (3.8, 0.01, 0.12), mat("frosted", (0.95, 0.96, 0.97), 0.6, alpha=0.55))
    box((-0.7, 1.65, h / 2), (0.02, 3.7, h), glass)
    exec_wood = mat("exec_wood", (1, 1, 1), 0.35, tex=os.path.join(GTEX, "dark_timber_deck_base.jpg"), scale=1.0)
    box((-2.9, 2.2, 0.38), (1.9, 0.9, 0.76), exec_wood, 0.015)
    box((-2.9, 2.2, 0.775), (1.95, 0.95, 0.015), glass)
    box((-2.0, 1.6, 0.38), (0.5, 0.5, 0.76), exec_wood, 0.015)   # the L return
    office_chair(-2.9, 2.95, math.pi)
    for x in (-3.4, -2.4):
        office_chair(x, 1.25, 0.0)
    box((-3.5, 1.95, 0.88), (0.22, 0.03, 0.17), mat("frame_wood", (0.25, 0.14, 0.07), 0.45), 0.004)
    box((-3.5, 1.935, 0.88), (0.19, 0.005, 0.14), mat("photo_hills", (1, 1, 1), 0.6, tex=T["photo_hills"]))
    box((-2.9, 1.8, 0.82), (0.32, 0.06, 0.07), mat("nameplate", (0.75, 0.6, 0.3), 0.3, 0.8), 0.01)
    for k, c in enumerate(((0.15, 0.5, 0.25), (0.6, 0.15, 0.1), (0.8, 0.7, 0.45))):     # Green Valley on top
        box((-2.3, 2.3, 0.8 + k * 0.035), (0.34, 0.25, 0.03), mat("file_%d" % k, c, 0.8))
    box((-2.1, 2.05, 0.83), (0.2, 0.16, 0.08), mat("desk_phone", (0.1, 0.1, 0.11), 0.4), 0.02)
    frame(-2.9, D / 2 - 0.02, 1.85, 1.5, 0.95, mat("layout_plan", (1, 1, 1), 0.85, tex=T["layout_plan"]))
    box((-4.2, 2.9, 0.95), (0.6, 0.45, 1.9), exec_wood, 0.01)       # the trophy cabinet
    for k in range(3):
        cyl((-4.2, 2.75, 1.25 + k * 0.4), 0.05, 0.22, mat("trophy", (0.85, 0.7, 0.3), 0.25, 1.0), 12)
    box((-2.9, D / 2 - 0.12, h - 0.4), (1.0, 0.22, 0.3), mat("ac_white", (0.95, 0.95, 0.94), 0.35), 0.03)
    blinds = mat("blinds", (0.85, 0.82, 0.75), 0.7)
    for k in range(10):                                          # vertical blinds over the cabin window
        box((-3.25 + k * 0.14, D / 2 - 0.15, 1.65), (0.1, 0.01, 1.4), blinds, rot=(0, 0, 0.5))
    almirah(-4.3, -2.8, -math.pi / 2, False)
    box((0.0, D / 2 - 0.03, 1.6), (1.0, 0.03, 0.75), mat("notice", (1, 1, 1), 0.8, tex=T["notice"]))
    for k, (x, y) in enumerate(((-2.8, 1.6), (1.8, 0.6), (2.6, -2.2))):
        box((x, y, h - 0.02), (0.6, 0.6, 0.02), mat("panel_light", (1, 1, 1), 0.3, emit=(1.0, 0.98, 0.95), strength=4.0))
        light("tube", (x, y, h - 0.2), k)
    mark("raghavan_desk", -2.9, 2.85, math.pi)
    mark("visitor_l", -3.4, 0.85, 0.0)
    mark("visitor_r", -2.4, 0.85, 0.0)
    mark("suresh", -1.6, 1.9, math.pi / 2)
    mark("karthik_desk", -0.3, -1.75, math.pi)
    mark("suresh_desk", 2.6, 0.2, 0.0)
    mark("reception", 4.05, -1.75, math.pi / 2)
    mark("door", 1.8, -3.0, 0.0)
    shot("cabin", (0.3, -1.0, 1.9), (-2.9, 2.2, 1.0))
    shot("raghavan", (-2.6, 1.0, 1.35), (-2.9, 2.85, 1.25))
    shot("karthik", (-2.7, 2.6, 1.45), (-3.4, 0.85, 1.2))
    shot("suresh", (-2.2, 1.0, 1.5), (-1.6, 1.9, 1.5))
    shot("desk", (-1.3, -3.0, 1.6), (-0.3, -2.2, 0.9))
    shot("hall", (4.0, -3.2, 2.2), (-1.0, 1.2, 1.0))


def coopbank(T):
    W, D, h = 11.0, 8.0, 3.4
    floor = mat("granite_grey", (1, 1, 1), 0.15, tex=T["granite_grey"], scale=1.2)
    wall = mat("wall_offwhite", (1, 1, 1), 0.9, tex=T["wall_offwhite"], scale=2.5)
    ceil = mat("ceiling_white", (0.93, 0.93, 0.9), 0.95)
    shell(W, D, h, floor, wall, ceil, mat("dado_brown", (1, 1, 1), 0.4, tex=T["dado_brown"]), 1.1,
          door_w=1.6, door_x=0.0, windows=[("L", -1.0, 1.4, 1.1, 1.4), ("R", -1.0, 1.4, 1.1, 1.4)])
    wood = mat("counter_wood", (1, 1, 1), 0.45, tex=os.path.join(GTEX, "warm_natural_timber_base.jpg"), scale=1.0)
    gran = mat("granite_black", (1, 1, 1), 0.15, tex=T["granite_black"], scale=1.0)
    glass = mat("glass", (0.6, 0.72, 0.75), 0.05, alpha=0.12)
    steel = mat("steel", (0.74, 0.75, 0.77), 0.32, 0.55)
    # the counters: wood with granite tops, glass up to the ceiling, speaking holes, lit counter numbers
    y = 1.4
    box((0, y, 0.55), (9.0, 0.6, 1.1), wood, 0.01)
    box((0, y, 1.12), (9.1, 0.68, 0.04), gran, 0.005)
    box((0, y + 0.1, 2.3), (9.0, 0.015, 2.3), glass)
    lit = mat("counter_no", (0.05, 0.05, 0.05), 0.3, emit=(1.0, 0.25, 0.1), strength=3.0)
    for k in range(4):
        x = -3.4 + k * 2.25
        box((x, y + 0.11, 1.55), (0.3, 0.02, 0.3), mat("speak_ring", (0.6, 0.6, 0.62), 0.3, 1.0))
        box((x, y - 0.05, 1.18), (0.16, 0.1, 0.08), mat("pen_holder", (0.1, 0.1, 0.1), 0.4))
        office_chair(x, y + 0.9, math.pi)
    box((-1.15, y - 0.1, 1.22), (0.32, 0.28, 0.16), mat("cash_machine", (0.85, 0.85, 0.82), 0.4), 0.02)
    box((3.2, D / 2 - 0.05, 2.25), (1.0, 0.06, 0.32), mat("token", (0.03, 0.03, 0.03), 0.4), 0.01)   # the token display
    text("A-27", (3.2, D / 2 - 0.085, 2.25), 0.2, mat("token_digits", (1, 0.2, 0.1), 0.4, emit=(1.0, 0.15, 0.05), strength=5), "-y", FONT_COND)
    # behind the counters: desks, ledgers, almirahs, the strong-room door
    for x in (-3.0, 0.0, 3.0):
        table(x, 2.9, 1.3, 0.7, 0.75, wood, steel)
        box((x - 0.2, 2.9, 0.82), (0.32, 0.24, 0.12), mat("ledger", (0.45, 0.12, 0.1), 0.7), 0.005)
    box((4.4, D / 2 - 0.08, 1.1), (1.1, 0.15, 2.1), mat("strongroom", (0.35, 0.38, 0.36), 0.3, 0.8), 0.02)
    cyl((4.4, D / 2 - 0.18, 1.1), 0.18, 0.06, steel, 24, rot=(math.pi / 2, 0, 0))
    almirah(-4.6, 3.3, math.pi, False)
    # the public side: steel row seating, the slip-writing desk, notice board, the ATM by the door
    for row in (-1.2, -2.4):
        box((-1.0, row, 0.45), (3.0, 0.45, 0.04), steel, 0.01)
        box((-1.0, row - 0.2, 0.75), (3.0, 0.04, 0.55), steel, 0.01)
        for s in (-1.3, 0.0, 1.3):
            box((-1.0 + s, row, 0.22), (0.05, 0.4, 0.44), steel)
    box((3.4, -1.6, 0.55), (1.2, 0.6, 1.1), wood, 0.01)
    box((3.4, -1.6, 1.12), (1.25, 0.65, 0.04), gran)
    box((-W / 2 + 0.03, 0.2, 1.7), (0.03, 1.2, 0.9), mat("notice", (1, 1, 1), 0.8, tex=T["notice"]))
    box((-4.6, -3.4, 0.95), (0.8, 0.6, 1.9), mat("atm", (0.3, 0.32, 0.35), 0.4, 0.6), 0.02)
    box((-4.6, -3.71, 1.3), (0.4, 0.02, 0.3), mat("screen", (0.05, 0.1, 0.15), 0.1, emit=(0.25, 0.45, 0.7), strength=1.5))
    for k, (x, yy) in enumerate(((-3.0, 0.0), (2.0, 0.0), (0.0, 2.6))):
        tube_light(x, yy, h - 0.05, True, k)
    ceiling_fan(-2.0, -1.8, h)
    ceiling_fan(2.0, -1.8, h)
    mark("clerk", -1.15, y + 0.75, math.pi)
    mark("karthik", -1.15, y - 0.75, 0.0)
    mark("door", 0.0, -3.4, 0.0)
    shot("counter", (0.3, -1.0, 1.65), (-1.15, y + 0.75, 1.45))
    shot("karthik", (-1.6, y + 0.4, 1.55), (-1.15, y - 0.75, 1.45))
    shot("wide", (4.6, -3.4, 2.3), (-1.0, 1.4, 1.1))


def mess(T):
    W, D, h = 9.0, 7.0, 3.2
    floor = mat("tile_cream", (1, 1, 1), 0.2, tex=T["tile_cream"], scale=1.2)
    wall = mat("wall_green_mess", (1, 1, 1), 0.9, tex=T["wall_green_mess"], scale=2.5)
    shell(W, D, h, floor, wall, mat("ceiling_white", (0.93, 0.93, 0.9), 0.95),
          mat("dado_tiles", (0.92, 0.92, 0.9), 0.25), 1.2, door_w=2.0, door_x=0.0)
    steel = mat("steel", (0.74, 0.75, 0.77), 0.32, 0.55)
    top = mat("steel_top", (0.8, 0.81, 0.82), 0.25, 0.55)
    for x in (-2.6, 0.0, 2.6):
        for yy in (-1.6, 0.6):
            table(x, yy, 1.6, 0.7, 0.75, top, steel)
            for s in (-1, 1):
                box((x, yy + s * 0.6, 0.45), (1.6, 0.3, 0.04), steel, 0.005)
                for e in (-0.7, 0.7):
                    box((x + e, yy + s * 0.6, 0.22), (0.04, 0.26, 0.44), steel)
            for k in range(3):
                cyl((x - 0.5 + k * 0.5, yy, 0.82), 0.04, 0.12, steel, 16)
    box((-W / 2 + 0.35, -1.0, 0.85), (0.5, 2.4, 0.12), mat("basin_white", (0.93, 0.93, 0.92), 0.25), 0.02)
    for k in range(4):
        cyl((-W / 2 + 0.1, -2.0 + k * 0.65, 1.1), 0.015, 0.2, steel, 8, rot=(0, math.pi / 2, 0))
    box((3.3, -2.6, 0.55), (1.4, 0.7, 1.1), mat("counter_wood", (0.35, 0.2, 0.1), 0.45), 0.01)   # the cash counter
    box((3.3, -2.6, 1.12), (1.45, 0.75, 0.04), mat("granite_black", (1, 1, 1), 0.15, tex=T["granite_black"]))
    box((3.0, -2.6, 1.2), (0.35, 0.25, 0.12), mat("cash_box", (0.5, 0.1, 0.08), 0.5), 0.01)
    trim = mat("steel", (0.74, 0.75, 0.77), 0.32, 0.55)
    for zz in (0.78, 1.82):                                        # the kitchen hatch: a steel-trimmed opening
        box((0.0, D / 2 - 0.08, zz), (2.6, 0.16, 0.05), trim)
    for xx in (-1.3, 1.3):
        box((xx, D / 2 - 0.08, 1.3), (0.05, 0.16, 1.1), trim)
    for k in range(4):                                             # vessels on the kitchen shelf beyond
        cyl((-0.9 + k * 0.6, D / 2 - 0.05, 1.55), 0.12, 0.18, mat("pot_alu", (0.6, 0.6, 0.62), 0.4, 0.6), 16)
    cyl((0.0, D / 2 - 0.3, 1.0), 0.45, 0.04, mat("tawa", (0.08, 0.08, 0.08), 0.5, 0.6), 32)
    box((-2.8, D / 2 - 0.03, 2.0), (1.5, 0.03, 1.0), mat("menu_board", (1, 1, 1), 0.7, tex=T["menu_board"]))
    box((2.8, D / 2 - 0.35, 0.95), (0.75, 0.6, 1.9), mat("fridge_red", (0.75, 0.1, 0.08), 0.35), 0.03)
    box((2.8, D / 2 - 0.66, 1.0), (0.6, 0.02, 1.5), mat("glass", (0.6, 0.72, 0.75), 0.05, alpha=0.12))
    table(-1.6, D / 2 - 0.5, 0.7, 0.5, 0.65, steel, steel)                # the leaf stand
    box((-1.6, D / 2 - 0.5, 0.72), (0.6, 0.4, 0.12), mat("banana_leaf", (0.2, 0.5, 0.18), 0.6), 0.01)
    for k, (x, yy) in enumerate(((-2.0, -0.5), (2.0, -0.5), (0.0, 2.2))):
        tube_light(x, yy, h - 0.05, True, k)
    for x in (-2.6, 0.0, 2.6):
        ceiling_fan(x, -0.5, h)
    mark("cook", 3.3, -2.0, math.pi)
    mark("karthik", 3.3, -3.25, 0.0)
    mark("karthik_eat", -0.1, -1.03, math.pi)                             # eating out: on the bench, the leaf at his right hand
    mark("door", 0.0, -3.0, 0.0)
    shot("eat", (0.55, -2.75, 1.45), (-0.15, -1.0, 0.95))                 # (the kitchen hatch and menu board behind him)
    shot("counter", (1.8, -3.2, 1.6), (3.3, -2.0, 1.45))
    shot("wide", (-4.0, -3.0, 2.3), (1.0, 1.0, 1.0))
    shot("table", (0.9, -2.7, 1.5), (0.0, -1.6, 0.75))


def police(T):
    """Nagar Police Station's front room (the user, 2027-01-02: "design the police station interior well"), as a
    Tamil Nadu city station's is: pale vitrified tiles, cream walls over a brown dado, tube lights and fans. The
    enquiry counter facing the door (the signing register, the CCTNS computer, the phone, the stamp pad; Constable
    Selvi behind it), steel visitors' seats under the Citizen's Charter, the inspector's teak table at the back with
    its glass top and nameplate, the lock-up in the back right corner behind its steel grille, the wireless set,
    the almirahs and the racks of case bundles, the water can, the seized helmets, the CCTV dome."""
    W, D, h = 10.0, 8.0, 3.4
    floor = mat("police_floor_vitrified", (0.86, 0.84, 0.8), 0.22, tex=T["tile_cream"], scale=1.2)
    wall = mat("wall_cream_police", (1, 1, 1), 0.92, tex=T["wall_cream_police"], scale=2.5)
    shell(W, D, h, floor, wall, mat("ceiling_white", (0.93, 0.93, 0.9), 0.95),
          mat("dado_brown", (1, 1, 1), 0.4, tex=T["dado_brown"]), 1.1, door_w=1.6, door_x=-1.5,
          windows=[("L", 0.0, 1.2, 1.0, 1.4), ("B", -2.5, 1.2, 1.2, 1.2)])
    wood = mat("timber", (1, 1, 1), 0.55, tex=os.path.join(GTEX, "warm_natural_timber_base.jpg"), scale=1.2)
    teak = mat("teak_dark", (0.3, 0.16, 0.07), 0.4)
    steel = mat("steel", (0.74, 0.75, 0.77), 0.32, 0.55)
    glass_top = mat("desk_glass", (0.55, 0.7, 0.68), 0.05, 0.1, alpha=0.5)
    blue = mat("police_blue", (0.08, 0.15, 0.4), 0.4)
    black = mat("black_plastic", (0.04, 0.04, 0.045), 0.35)
    # the enquiry counter: a teak counter with a raised front to the visitors, its glass top (the register where
    # Karthik signs every evening stays where the cameras look: -1.2, -0.75)
    box((-1.0, -0.6, 0.5), (2.4, 0.75, 1.0), wood, 0.01)
    box((-1.0, -0.6, 1.02), (2.45, 0.8, 0.04), teak, 0.005)
    box((-1.0, -0.6, 1.045), (2.3, 0.7, 0.008), glass_top)
    box((-1.0, -1.0, 0.55), (2.45, 0.05, 1.1), teak, 0.005)             # the front panel, where ENQUIRY hangs
    for x in (-2.0, -1.0, 0.0):
        box((x, -1.03, 0.55), (0.8, 0.01, 0.9), mat("counter_panel", (0.36, 0.2, 0.09), 0.45), 0.003)
    box((0.35, -0.2, 0.5), (0.7, 1.0, 1.0), wood, 0.01)                 # its return (the L), the computer on it
    box((0.35, -0.2, 1.02), (0.75, 1.05, 0.04), teak, 0.005)
    box((-1.2, -0.75, 1.06), (0.45, 0.32, 0.03), mat("register", (0.15, 0.25, 0.45), 0.6), 0.004)
    box((-1.2, -0.75, 1.08), (0.43, 0.3, 0.004), mat("register_page", (0.95, 0.94, 0.9), 0.8))
    cyl((-0.9, -0.75, 1.07), 0.006, 0.14, mat("pen_blue", (0.1, 0.2, 0.6), 0.3), 8, rot=(0, math.pi / 2, 0.3))
    for k, c in enumerate(((0.55, 0.12, 0.1), (0.15, 0.3, 0.18), (0.6, 0.5, 0.3))):   # registers stacked at the end
        box((-2.0, -0.45, 1.06 + k * 0.045), (0.34, 0.26, 0.04), mat("reg_%d" % k, c, 0.7), 0.003)
    monitor(0.35, -0.1, 1.04, math.pi)                                  # the CCTNS computer, facing Selvi
    box((0.2, -0.45, 1.05), (0.42, 0.14, 0.02), black, 0.003)           # its keyboard
    box((0.35, 0.25, 0.3), (0.2, 0.42, 0.45), black, 0.01)              # the tower under the return
    box((-0.35, -0.5, 1.07), (0.2, 0.22, 0.06), black, 0.01)            # the phone, its handset
    box((-0.35, -0.5, 1.115), (0.2, 0.05, 0.04), black, 0.01)
    cyl((-1.65, -0.8, 1.06), 0.05, 0.02, mat("stamp_pad", (0.15, 0.1, 0.4), 0.6), 16)
    cyl((-1.55, -0.8, 1.1), 0.018, 0.08, wood, 10)                      # the rubber stamp
    box((-0.75, -0.4, 1.08), (0.3, 0.24, 0.06), mat("in_tray", (0.2, 0.35, 0.6), 0.5), 0.004)
    chair_poly(-1.0, 0.0, math.pi, (0.12, 0.25, 0.55))
    # the visitors' steel seats along the left wall (three on a beam), facing the counter
    for y0 in (-3.2, -1.7):
        box((-W / 2 + 0.45, y0 + 0.6, 0.22), (0.08, 1.7, 0.05), steel)
        for k in range(3):
            y = y0 + k * 0.6
            box((-W / 2 + 0.45, y, 0.45), (0.46, 0.5, 0.025), steel, 0.01)
            box((-W / 2 + 0.2, y, 0.7), (0.025, 0.5, 0.42), steel, 0.01, rot=(0, -0.12, 0))
        for yy in (y0 - 0.1, y0 + 1.3):
            box((-W / 2 + 0.45, yy, 0.11), (0.4, 0.05, 0.22), steel)
    # the inspector's teak table at the back: glass top, green baize, his high-back chair, two chairs before it
    table(2.0, 2.4, 1.8, 0.95, 0.78, mat("green_baize", (0.12, 0.3, 0.15), 0.9), teak)
    box((2.0, 2.4, 0.795), (1.75, 0.9, 0.008), glass_top)
    office_chair(2.0, 3.1, math.pi)
    box((2.0, 3.38, 1.0), (0.56, 0.08, 0.62), mat("chair_back_maroon", (0.2, 0.05, 0.04), 0.55), 0.04)   # the high back
    for x in (1.5, 2.5):
        chair_poly(x, 1.6, 0.0, (0.3, 0.3, 0.32))
    box((1.35, 2.5, 0.83), (0.34, 0.26, 0.06), mat("file_stack", (0.8, 0.7, 0.45), 0.8))
    box((1.35, 2.5, 0.88), (0.34, 0.26, 0.04), mat("file_red", (0.6, 0.12, 0.1), 0.8))
    box((2.75, 2.55, 0.83), (0.2, 0.22, 0.06), black, 0.01)             # his phone
    cyl((1.75, 2.2, 0.82), 0.04, 0.04, steel, 16)                       # the desk bell
    # the lock-up in the back right corner: its side wall, a steel grille across the front, the door and padlock
    bars = mat("cell_bars", (0.15, 0.15, 0.17), 0.4, 0.7)
    box((3.15, 2.3, h / 2), (0.15, 3.4, h), wall)
    box((4.1, D / 2 - 0.02, 1.6), (1.8, 0.02, 3.0), mat("cell_wall", (0.62, 0.6, 0.55), 0.95))   # its grimier wall
    for k in range(17):
        box((3.3 + k * 0.1, 0.6, h / 2), (0.028, 0.028, h), bars)
    for z in (0.12, 1.05, 2.1, h - 0.1):
        box((4.1, 0.6, z), (1.8, 0.05, 0.06), bars)
    # the wireless set, almirahs (two, grey steel), the racks of case bundles
    box((-3.8, D / 2 - 0.35, 0.95), (1.1, 0.55, 0.06), wood)
    for s in (-1, 1):
        box((-3.8 + s * 0.5, D / 2 - 0.35, 0.47), (0.05, 0.5, 0.94), wood)
    box((-3.8, D / 2 - 0.35, 1.08), (0.44, 0.3, 0.2), mat("wireless", (0.2, 0.25, 0.2), 0.5, 0.3), 0.01)
    box((-3.8, D / 2 - 0.5, 1.1), (0.3, 0.005, 0.08), mat("wireless_dial", (0.1, 0.3, 0.15), 0.3, emit=(0.2, 0.9, 0.35), strength=1.2))
    box((-3.45, D / 2 - 0.45, 1.0), (0.08, 0.05, 0.12), black, 0.01)    # the handset on its hook
    cyl((-3.6, D / 2 - 0.35, 1.45), 0.008, 0.6, steel, 6)
    almirah(-4.5, 2.0, -math.pi / 2, False)
    almirah(-4.5, 3.0, -math.pi / 2, False)
    box_files(0.3, 1.2, D / 2 - 0.22, 0.05, 4)                          # a box-file rack left of the inspector
    box((0.0, D / 2 - 0.03, 1.7), (1.4, 0.03, 0.9), mat("notice", (1, 1, 1), 0.8, tex=T["notice"]))
    # the water can on its stand, a dustbin, the seized helmets and sacks in the front right corner
    box((W / 2 - 0.35, -D / 2 + 0.6, 0.45), (0.4, 0.4, 0.9), mat("dispenser_white", (0.9, 0.9, 0.88), 0.4), 0.02)
    cyl((W / 2 - 0.35, -D / 2 + 0.6, 1.1), 0.14, 0.42, mat("water_can", (0.35, 0.55, 0.85), 0.1, alpha=0.6), 20)
    cyl((W / 2 - 0.35, -D / 2 + 1.2, 0.18), 0.14, 0.36, mat("bin_green", (0.1, 0.4, 0.2), 0.6), 16, r2=0.16)
    for k, (dx, dy, c) in enumerate(((0.0, 0.0, (0.1, 0.1, 0.1)), (0.32, 0.05, (0.6, 0.1, 0.08)), (0.15, 0.3, (0.85, 0.85, 0.8)))):
        dome((W / 2 - 1.5 + dx, -D / 2 + 0.4 + dy, 0.0), 0.15, 0.2, mat("helmet_%d" % k, c, 0.3), 1.0, 1.25, 14)
    for k in range(2):
        dome((W / 2 - 2.3 + k * 0.5, -D / 2 + 0.45, 0.0), 0.25, 0.45, mat("gunny_sack", (0.55, 0.45, 0.3), 0.95), 1.0, 0.8, 12)
    cyl((W / 2 - 0.3, -D / 2 + 0.3, h - 0.04), 0.03, 0.08, black, 12, r2=0.09)   # the CCTV dome in the corner
    for k, (x, yy) in enumerate(((-1.0, -0.4), (2.0, 2.0), (-3.5, 2.0), (-3.5, -2.4), (2.5, -2.4))):
        tube_light(x, yy, h - 0.05, True, k)
    ceiling_fan(-1.0, 0.6, h)
    ceiling_fan(2.0, 1.4, h)
    ceiling_fan(-3.2, -2.2, h)
    mark("constable", -1.0, 0.05, math.pi)
    mark("karthik", -1.0, -1.35, 0.0)
    mark("inspector", 2.0, 3.0, math.pi)
    mark("door", -1.5, -3.4, 0.0)
    shot("desk", (0.3, -1.8, 1.6), (-1.0, 0.05, 1.4))
    shot("register", (-1.0, -1.1, 1.6), (-1.2, -0.75, 1.06))
    shot("karthik", (-1.5, 0.2, 1.55), (-1.0, -1.35, 1.45))
    shot("wide", (3.8, -3.4, 2.4), (-1.0, 0.8, 1.1))


def cctv_shop(T):
    """Kathir CCTV Service, Saibaba Colony, behind the bakery (STORY_BIBLE.md E07): a narrow shop open to the lane
    under its rolled-up shutter; a glass counter of cameras across it with the monitor turned to the customer (the
    building's recorder copy plays on it), boxed cameras and DVRs on the side shelves, Kathir's bench at the back with
    a soldering iron, a coil of cable, the recorders stacked and blinking, and the four-way picture of his own
    shop's cameras on the wall."""
    W, D, h = 3.8, 6.0, 3.0
    floor = mat("tile_cream", (1, 1, 1), 0.2, tex=T["tile_cream"], scale=1.2)
    wall = mat("wall_blue_shop", (0.62, 0.72, 0.8), 0.9)
    shell(W, D, h, floor, wall, mat("ceiling_white", (0.93, 0.93, 0.9), 0.95), door_w=3.4, door_x=0.0)
    steel = mat("steel", (0.74, 0.75, 0.77), 0.32, 0.55)
    black = mat("plastic_black", (0.04, 0.04, 0.045), 0.35)
    white = mat("plastic_white", (0.9, 0.9, 0.88), 0.35)
    glass = mat("glass", (0.6, 0.72, 0.75), 0.05, alpha=0.18)
    box((0, -D / 2 + 0.06, h - 0.25), (3.4, 0.4, 0.4), mat("shutter_rolled", (0.45, 0.47, 0.5), 0.5, 0.6), 0.04)
    # the glass counter across the shop (the way in at its right end)
    cy = -0.9
    box((-0.45, cy, 0.05), (2.7, 0.6, 0.1), black)
    box((-0.45, cy, 1.0), (2.75, 0.62, 0.025), glass)
    for k in (-1, 1):
        box((-0.45, cy + k * 0.3, 0.52), (2.7, 0.01, 0.92), glass)
    box((-1.8, cy, 0.52), (0.01, 0.6, 0.92), glass)
    box((-0.45, cy, 0.5), (2.6, 0.55, 0.012), glass)                               # its shelf
    for k in range(6):                                                           # cameras on show: domes and bullets
        x = -1.55 + k * 0.42
        if k % 2:
            dome((x, cy, 0.52), 0.07, 0.07, white)
        else:
            box((x, cy, 0.56), (0.08, 0.2, 0.07), white, 0.02)
            cyl((x, cy - 0.11, 0.56), 0.025, 0.02, black, 12, rot=(math.pi / 2, 0, 0))
    for k in range(4):                                                           # and on the top, by the till
        box((-1.4 + k * 0.3, cy + 0.15, 1.05), (0.18, 0.12, 0.06), mat("dvr_box", (0.85, 0.82, 0.75), 0.6), 0.004)
    monitor(-0.85, cy - 0.05, 1.015, -0.35)                                      # turned to the customer, at the side
    box((0.45, cy + 0.18, 1.03), (0.18, 0.12, 0.02), black, 0.005)               # his mouse pad and keyboard, his side
    box((0.0, cy + 0.2, 1.025), (0.4, 0.13, 0.015), black, 0.003)
    # the side shelves: camera cartons, cable reels, DVRs
    for side in (-1, 1):
        x = side * (W / 2 - 0.2)
        for z in (0.5, 1.1, 1.7, 2.3):
            box((x, 1.0, z - 0.02), (0.38, 2.6, 0.03), mat("shelf_ply", (0.62, 0.5, 0.36), 0.7))
            for j in range(6):
                c = (0.85, 0.82, 0.75) if (j + int(z * 10)) % 3 else (0.2, 0.35, 0.6)
                box((x, -0.05 + j * 0.42, z + 0.12), (0.3, 0.3, 0.22), mat("carton_%d" % (j % 3), c, 0.8), 0.004)
    for k in range(3):
        cyl((W / 2 - 0.25, 2.7 - k * 0.25, 0.15), 0.14, 0.1, mat("cable_reel", (0.1, 0.1, 0.1), 0.5), 20, rot=(0, math.pi / 2, 0))
    # Kathir's bench at the back: recorders stacked and blinking, a soldering station, a stool
    table(0.0, D / 2 - 0.45, 2.4, 0.7, 0.85, mat("bench_top", (0.3, 0.32, 0.3), 0.6), steel)
    for k in range(3):
        box((-0.8, D / 2 - 0.4, 0.92 + k * 0.08), (0.42, 0.32, 0.07), black, 0.005)
        box((-0.95, D / 2 - 0.57, 0.92 + k * 0.08), (0.02, 0.005, 0.01), mat("led_green", (0.1, 1, 0.2), 0.3, emit=(0.1, 1.0, 0.2), strength=6))
    box((0.4, D / 2 - 0.35, 0.92), (0.2, 0.15, 0.08), mat("solder_stn", (0.7, 0.15, 0.1), 0.5), 0.01)
    cyl((0.65, D / 2 - 0.4, 0.95), 0.008, 0.2, steel, 8, rot=(0, math.pi / 2.5, 0))
    cyl((0.0, D / 2 - 1.1, 0.33), 0.17, 0.04, mat("stool_red", (0.7, 0.1, 0.08), 0.4), 20)
    cyl((0.0, D / 2 - 1.1, 0.16), 0.12, 0.32, mat("stool_red", (0.7, 0.1, 0.08), 0.4), 20, r2=0.15)
    # the wall over the bench: his own cameras, four ways, and the name board
    box((0.9, D / 2 - 0.04, 1.75), (0.95, 0.04, 0.56), black, 0.01)
    for i in range(2):
        for j in range(2):
            box((0.9 - 0.22 + i * 0.44, D / 2 - 0.065, 1.75 + 0.13 - j * 0.26), (0.42, 0.005, 0.24),
                mat("cctv_tile_%d" % (i * 2 + j), (0.3, 0.32, 0.3), 0.2, emit=(0.09 + 0.02 * i, 0.1, 0.09 - 0.01 * j), strength=1.0))
    sign("KATHIR CCTV SERVICE", (-0.7, D / 2 - 0.05, 2.45), 2.0, 0.42, mat("board_red", (0.7, 0.08, 0.06), 0.4),
         mat("letters_white", (0.97, 0.97, 0.97), 0.4), "-y", 0.17)
    text("SALES  ·  INSTALLATION  ·  SERVICE  ·  AMC", (-0.7, D / 2 - 0.08, 2.08), 0.07, mat("ink_navy", (0.1, 0.15, 0.4), 0.5), "-y")
    box((-1.2, D / 2 - 0.03, 1.6), (0.5, 0.03, 0.6), mat("calendar", (0.95, 0.94, 0.9), 0.8))     # a calendar, the gods on it
    for k, yy in enumerate((-1.4, 1.4)):
        tube_light(0.0, yy, h - 0.05, True, k)
    mark("kathir", -0.1, cy + 0.65, math.pi)                                     # behind his counter, at the monitor
    mark("karthik", -0.1, cy - 0.65, 0.0)                                        # across it, the screen to him
    mark("counter", -0.1, cy - 0.65, 0.0)
    mark("qr", 0.75, cy - 0.15, 0.0)                                             # the QR on its stand, on the glass
    mark("door", 0.0, -D / 2 + 0.4, 0.0)
    shot("wide", (1.4, -D / 2 + 0.3, 1.8), (-0.6, 1.5, 1.0))
    shot("counter", (0.9, cy - 1.6, 1.6), (-0.1, cy + 0.4, 1.2))
    shot("kathir", (-0.1, cy - 0.9, 1.55), (-0.1, cy + 0.65, 1.5))


def prison(T):
    """Coimbatore Central Jail, for a remand prisoner (GAME_RULES §5, bail cancelled): from the front, the gate office
    (the warder's table and register, where his things are taken), the visitors' window (a double wire mesh, stools
    on his side, the bench on theirs), the yard open to the sky with its neem tree and the kitchen's serving window,
    and at the back Barrack 6 behind its barred gate: the mats in two rows, a folded blanket and a steel plate and
    tumbler on each, the high barred windows."""
    W, D, h = 12.0, 22.0, 6.5
    floor = mat("cement_floor", (0.62, 0.6, 0.56), 0.85)
    wall = mat("wall_lime_jail", (0.86, 0.84, 0.76), 0.95, normal=os.path.join(DTEX, "plaster_normal.jpg"), scale=2.5)
    sky = mat("sky_day", (0.6, 0.75, 0.9), 0.9, emit=(0.62, 0.76, 0.92), strength=1.2)
    shell(W, D, h, floor, wall, sky, mat("dado_jail", (0.42, 0.4, 0.35), 0.7), 1.2, door_w=1.4, door_x=3.5)
    bars = mat("jail_bars", (0.12, 0.12, 0.13), 0.4, 0.6)
    steel = mat("steel", (0.74, 0.75, 0.77), 0.32, 0.55)
    wood = mat("table_wood", (0.4, 0.26, 0.14), 0.6)
    # the gate office: the warder's table, the register, a bench
    table(3.6, -8.6, 1.4, 0.7, 0.76, wood, steel)
    box((3.4, -8.6, 0.8), (0.4, 0.3, 0.04), mat("register_red", (0.55, 0.1, 0.08), 0.6), 0.004)
    steel_chair(3.6, -7.95, math.pi, mat("chair_blue", (0.15, 0.3, 0.6), 0.5))
    box((5.5, -6.5, 0.45), (0.45, 2.4, 0.05), wood, 0.01)
    # the visitors' window: a wall across with a mesh window, his stools on this side
    for x0, x1 in ((-W / 2, -4.6), (-0.6, 1.4)):
        box(((x0 + x1) / 2, -9.6, h / 2), (x1 - x0, 0.15, h), wall)
    box((-2.6, -9.6, 0.45), (4.0, 0.15, 0.9), wall)                           # the sill wall under the mesh
    box((-2.6, -9.6, (2.4 + h) / 2), (4.0, 0.15, h - 2.4), wall)
    for k in range(41):                                                     # the mesh, two layers a hand apart
        x = -4.6 + k * 0.1
        for dy in (-0.08, 0.08):
            box((x, -9.6 + dy, 1.65), (0.008, 0.008, 1.5), bars)
    for k in range(16):
        for dy in (-0.08, 0.08):
            box((-2.6, -9.6 + dy, 0.9 + k * 0.1), (4.0, 0.008, 0.008), bars)
    for x in (-3.8, -2.6, -1.4):
        cyl((x, -9.0, 0.22), 0.16, 0.44, mat("stool_steel", (0.55, 0.56, 0.58), 0.4, 0.5), 16)
    box((-2.6, -10.4, 0.45), (3.6, 0.45, 0.05), wood, 0.01)                  # their bench, beyond
    sign("MULAQAT  ·  VISITORS", (-2.6, -9.5, 2.75), 2.4, 0.3, mat("board_green", (0.1, 0.35, 0.2), 0.5),
         mat("letters_white", (0.97, 0.97, 0.97), 0.4), "-y", 0.14)
    # the yard: the neem tree, the kitchen's window on the right wall, a water tap
    cyl((-3.0, 0.5, 1.6), 0.22, 3.2, mat("neem_bark", (0.3, 0.24, 0.18), 0.9), 12)
    for (dx, dy, dz, r) in ((0, 0, 3.8, 1.6), (0.9, 0.4, 3.4, 1.1), (-0.9, -0.3, 3.5, 1.2), (0.2, -0.8, 4.3, 1.0)):
        dome((-3.0 + dx, 0.5 + dy, dz), r, r * 1.1, mat("neem_leaves", (0.2, 0.38, 0.15), 0.8), 1.0, 1.0, 12)
    box((W / 2 - 0.08, 1.5, 1.3), (0.16, 2.4, 1.2), mat("hatch_dark", (0.15, 0.13, 0.12), 0.8))   # the serving hatch
    box((W / 2 - 0.4, 1.5, 0.95), (0.6, 2.6, 0.06), steel)
    for k in range(3):
        cyl((W / 2 - 0.45, 0.6 + k * 0.9, 1.15), 0.28, 0.38, mat("pot_alu", (0.6, 0.6, 0.62), 0.4, 0.6), 20)
    for k in range(6):                                                       # plates stacked on the counter
        cyl((W / 2 - 0.45, 2.75, 1.0 + k * 0.012), 0.14, 0.01, steel, 20)
    cyl((-W / 2 + 0.3, -2.0, 0.9), 0.02, 0.25, steel, 8, rot=(0, math.pi / 2, 0))
    box((-W / 2 + 0.4, -2.0, 0.05), (0.6, 0.8, 0.1), mat("wet_cement", (0.4, 0.4, 0.38), 0.3))
    # Barrack 6: its front wall with the barred gate, the low roof, the mats
    by = 5.0
    for x0, x1 in ((-W / 2, -0.8), (0.8, W / 2)):
        box(((x0 + x1) / 2, by, 1.9), (x1 - x0, 0.2, 3.8), wall)
    for k in range(15):
        box((-0.75 + k * 0.107, by, 1.25), (0.03, 0.03, 2.5), bars)
    box((0, by, 2.55), (1.6, 0.08, 0.1), bars)
    box((0, by, 3.2), (1.6, 0.2, 1.2), wall)
    box((0, (by + D / 2) / 2, 3.85), (W, D / 2 - by, 0.15), mat("barrack_roof", (0.8, 0.79, 0.74), 0.9))
    sign("BARRACK 6", (2.2, by - 0.11, 3.1), 1.4, 0.3, mat("board_black", (0.08, 0.08, 0.09), 0.4),
         mat("letters_white", (0.97, 0.97, 0.97), 0.4), "-y", 0.16)
    mat_c = [mat("mat_%d" % k, c, 0.9) for k, c in enumerate(((0.5, 0.35, 0.2), (0.35, 0.4, 0.3), (0.55, 0.45, 0.3)))]
    blanket = mat("blanket_grey", (0.35, 0.35, 0.37), 0.95)
    for row, x in enumerate((-4.6, 4.6)):
        for k in range(6):
            y = by + 0.9 + k * 0.9
            box((x, y, 0.02), (1.9, 0.7, 0.03), mat_c[(k + row) % 3])
            box((x + (0.75 if x < 0 else -0.75), y, 0.1), (0.35, 0.6, 0.14), blanket, 0.02)
            cyl((x + (0.35 if x < 0 else -0.35), y + 0.2, 0.04), 0.13, 0.015, steel, 20)
            cyl((x + (0.35 if x < 0 else -0.35), y - 0.2, 0.07), 0.04, 0.09, steel, 12)
    for x in (-3.0, 0.0, 3.0):                                               # the high barred windows
        box((x, D / 2 - 0.03, 3.0), (1.0, 0.04, 0.6), mat("window_sky", (0.7, 0.8, 0.9), 0.6, emit=(0.7, 0.8, 0.9), strength=1.0))
        for k in range(7):
            box((x - 0.45 + k * 0.15, D / 2 - 0.07, 3.0), (0.025, 0.025, 0.6), bars)
    # the lights: tubes in the office and the barrack, daylight over the yard
    for k, (x, yy, zz) in enumerate(((3.5, -8.0, h - 0.05), (-2.6, -8.2, h - 0.05), (-2.5, 8.0, 3.75), (2.5, 8.0, 3.75))):
        tube_light(x, yy, zz, True, k)
    for k, (x, yy) in enumerate(((-3.0, -2.0), (3.0, -2.0), (-3.0, 3.0), (3.0, 3.0))):
        light("window", (x, yy, 5.5), k)
    mark("gate", 3.5, -10.2, 0.0)
    mark("door", 3.5, -10.6, 0.0)
    mark("warder", 3.6, -8.0, math.pi)
    mark("desk", 3.6, -9.3, 0.0)
    mark("mulaqat", -2.6, -9.05, math.pi)
    mark("amma", -2.9, -10.3, 0.0)
    mark("sundaram", -2.1, -10.35, 0.0)
    mark("count", -1.0, -0.6, 0.0)
    mark("count_warder", 0.5, 1.8, math.pi)
    for k, (x, yy) in enumerate(((-4.5, -4.5), (2.0, -4.0), (4.5, 3.5), (-1.0, 3.8))):
        mark("sweep%d" % k, x, yy, 0.0)
    mark("kitchen", W / 2 - 1.2, 1.5, -math.pi / 2)
    mark("cook", W / 2 + 0.3, 1.5, math.pi / 2)
    mark("eat", -2.2, -0.6, math.pi / 2)
    mark("inmate", -2.0, 0.6, -math.pi / 2)
    mark("mat", -4.4, by + 1.8, -math.pi / 2)
    mark("barrack", 0.0, by + 1.2, 0.0)
    shot("wide", (5.0, -5.5, 2.6), (-2.5, 4.0, 1.4))
    shot("barrack", (0.0, by - 1.2, 1.8), (0.0, D / 2, 0.6))
    shot("mulaqat", (-2.6, -7.8, 1.6), (-2.6, -10.3, 1.2))


# ============================================================================ the detail pass: what makes each place
FONT_BOLD = "/System/Library/Fonts/Supplemental/Arial Bold.ttf"
FONT_COND = "/System/Library/Fonts/Supplemental/DIN Condensed Bold.ttf"
FACING = {"-y": 0.0, "+y": math.pi, "+x": math.pi / 2, "-x": -math.pi / 2}


def text(s, loc, size, m, facing="-y", font=FONT_BOLD, depth=0.004):
    """Lettering (signs, boards, nameplates) as real geometry, facing into the room."""
    cu = bpy.data.curves.new("Text", 'FONT')
    cu.body = s
    cu.size = size
    cu.extrude = depth
    cu.resolution_u = 3                                   # letters stay light on polygons
    cu.align_x, cu.align_y = 'CENTER', 'CENTER'
    if os.path.exists(font):
        cu.font = bpy.data.fonts.load(font, check_existing=True)
    ob = _link(bpy.data.objects.new("Text", cu))
    ob.location = loc
    ob.rotation_euler = (math.pi / 2, 0, FACING[facing])
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.ops.object.convert(target='MESH')
    ob.data.materials.clear()
    ob.data.materials.append(m)
    return ob


def sign(s, loc, w, h, board, ink, facing="-y", size=None, font=FONT_BOLD):
    """A board with lettering on it."""
    n = Vector((0, -1, 0))
    n.rotate(Matrix.Rotation(FACING[facing], 3, 'Z'))
    thick = (w, 0.03, h) if facing in ("-y", "+y") else (0.03, w, h)
    box(loc, thick, board, 0.006)
    text(s, Vector(loc) + n * 0.017, size or h * 0.55, ink, facing, font)


def door_leaf(hinge_x, y, width, wood, swing=-1):
    """A panelled wooden door standing open against the front wall inside (swing -1: to the left of the hinge)."""
    cx = hinge_x + swing * width / 2
    box((cx, y + 0.03, 1.05), (width, 0.04, 2.08), wood, 0.006)
    panel = mat("door_panel", (0.3, 0.17, 0.08), 0.45)
    for z in (0.55, 1.5):
        box((cx, y + 0.055, z), (width - 0.2, 0.012, 0.75), panel, 0.004)
    brass = mat("brass", (0.8, 0.6, 0.25), 0.3, 1.0)
    box((hinge_x + swing * (width - 0.08), y + 0.07, 1.0), (0.03, 0.03, 0.14), brass)
    box((hinge_x + swing * (width - 0.08), y + 0.07, 1.9), (0.1, 0.02, 0.02), brass)        # the tower bolt


def conduit(points, r=0.012):
    """Surface wiring in white PVC conduit along the walls (every Indian room has it)."""
    pvc = mat("conduit", (0.9, 0.9, 0.88), 0.4)
    for a, b in zip(points, points[1:]):
        a, b = Vector(a), Vector(b)
        d = b - a
        size = (abs(d.x) + 2 * r, abs(d.y) + 2 * r, abs(d.z) + 2 * r)
        box((a + b) / 2, size, pvc)


def switchboard(x, y, z, facing="-y", w=0.3):
    sb = mat("switchboard", (0.92, 0.92, 0.9), 0.4)
    sw = mat("switch_key", (0.98, 0.98, 0.97), 0.3)
    n = Vector((0, -1, 0))
    n.rotate(Matrix.Rotation(FACING[facing], 3, 'Z'))
    t = Vector((1, 0, 0))
    t.rotate(Matrix.Rotation(FACING[facing], 3, 'Z'))
    c = Vector((x, y, z))
    box(c, (w, 0.03, 0.15) if facing in ("-y", "+y") else (0.03, w, 0.15), sb, 0.004)
    for k in range(int(w / 0.06)):
        box(c + n * 0.018 + t * (-w / 2 + 0.04 + k * 0.055), (0.025, 0.01, 0.04) if facing in ("-y", "+y") else (0.01, 0.025, 0.04), sw)
    conduit([c + n * 0.0 + Vector((0, 0, 0.075)), c + Vector((0, 0, 3.4 - z - 0.2))])


def wall_clock(x, y, z, facing="-y"):
    n = Vector((0, -1, 0))
    n.rotate(Matrix.Rotation(FACING[facing], 3, 'Z'))
    rx = (math.pi / 2, 0, FACING[facing])
    cyl((x, y, z), 0.17, 0.05, mat("clock_rim", (0.15, 0.1, 0.08), 0.4), 32, rot=rx)
    cyl(Vector((x, y, z)) + n * 0.027, 0.15, 0.005, mat("clock_face", (0.95, 0.95, 0.9), 0.4), 32, rot=rx)
    hand = mat("clock_hand", (0.05, 0.05, 0.05), 0.4)
    c = Vector((x, y, z)) + n * 0.032
    t = Vector((1, 0, 0))
    t.rotate(Matrix.Rotation(FACING[facing], 3, 'Z'))
    box(c + Vector((0, 0, 0.05)), (0.012, 0.004, 0.1) if facing in ("-y", "+y") else (0.004, 0.012, 0.1), hand)
    box(c + t * 0.04, (0.08, 0.004, 0.01) if facing in ("-y", "+y") else (0.004, 0.08, 0.01), hand)


def box_files(x0, x1, y, z0, rows, facing_y=-1):
    """An open steel rack full of coloured box files and bundles, along x at wall y."""
    steel = mat("rack_grey", (0.5, 0.52, 0.5), 0.4, 0.5)
    cols = [(0.6, 0.12, 0.1), (0.12, 0.25, 0.55), (0.15, 0.45, 0.2), (0.85, 0.7, 0.2), (0.4, 0.25, 0.15), (0.9, 0.88, 0.8)]
    rng = np.random.default_rng(int(x0 * 100) % 97)
    for r in range(rows + 1):
        box(((x0 + x1) / 2, y, z0 + r * 0.42), (x1 - x0, 0.38, 0.02), steel)
    for s in (x0, x1):
        box((s, y, z0 + rows * 0.21), (0.03, 0.38, rows * 0.42 + 0.04), steel)
    for r in range(rows):
        x = x0 + 0.04
        while x < x1 - 0.1:
            w = float(rng.uniform(0.06, 0.09))
            hgt = float(rng.uniform(0.28, 0.36))
            c = cols[int(rng.integers(0, len(cols)))]
            box((x + w / 2, y + facing_y * 0.02, z0 + r * 0.42 + 0.01 + hgt / 2), (w - 0.006, 0.3, hgt),
                mat("file_%.2f_%.2f_%.2f" % c, c, 0.8))
            x += w
            if rng.random() < 0.12:
                x += 0.08


def bundles(x, y, z, n, m_paper, m_tie):
    """Case bundles: paper stacks tied with red cloth tape."""
    for k in range(n):
        zz = z + k * 0.09
        box((x, y, zz + 0.04), (0.34, 0.24, 0.08), m_paper, 0.01)
        box((x, y, zz + 0.04), (0.02, 0.25, 0.085), m_tie)


def steel_chair(x, y, yaw, seat):
    steel = mat("steel", (0.74, 0.75, 0.77), 0.32, 0.55)
    f = Vector((0, -1, 0))
    f.rotate(Matrix.Rotation(yaw, 3, 'Z'))
    s = Vector((1, 0, 0))
    s.rotate(Matrix.Rotation(yaw, 3, 'Z'))
    c = Vector((x, y, 0))
    box(c + Vector((0, 0, 0.45)), (0.44, 0.44, 0.04), seat, 0.01, rot=(0, 0, yaw))
    box(c - f * 0.21 + Vector((0, 0, 0.75)), (0.42, 0.04, 0.35), seat, 0.01, rot=(0, 0, yaw))
    for a in (-1, 1):
        for b in (-1, 1):
            box(c + s * a * 0.19 + f * b * 0.19 + Vector((0, 0, 0.22)), (0.025, 0.025, 0.44), steel)
        box(c + s * a * 0.19 - f * 0.2 + Vector((0, 0, 0.6)), (0.022, 0.022, 0.3), steel)


def monitor(x, y, z, yaw):
    """A desktop monitor on its stand, the screen lit, facing yaw (0: faces -Y)."""
    body = mat("monitor", (0.04, 0.04, 0.045), 0.3)
    scr = mat("screen", (0.05, 0.1, 0.15), 0.1, emit=(0.25, 0.45, 0.7), strength=1.5)
    f = Vector((0, -1, 0))
    f.rotate(Matrix.Rotation(yaw, 3, 'Z'))
    c = Vector((x, y, z))
    box(c + Vector((0, 0, 0.01)), (0.2, 0.16, 0.02), body, 0.005, rot=(0, 0, yaw))
    box(c + Vector((0, 0, 0.12)), (0.04, 0.03, 0.2), body, rot=(0, 0, yaw))
    box(c + Vector((0, 0, 0.3)) + f * 0.02, (0.5, 0.03, 0.31), body, 0.008, rot=(0, 0, yaw))
    box(c + Vector((0, 0, 0.31)) + f * 0.037, (0.46, 0.004, 0.27), scr, rot=(0, 0, yaw))


def plant(x, y, h=1.1):
    cyl((x, y, 0.2), 0.18, 0.4, mat("pot_clay", (0.55, 0.3, 0.18), 0.85), 20, r2=0.14)
    leaf = mat("palm_leaf", (0.2, 0.45, 0.18), 0.7)
    for k in range(9):
        a = k * 2.4
        tilt = 0.5 + 0.08 * (k % 3)
        box((x + 0.18 * math.cos(a), y + 0.18 * math.sin(a), 0.4 + h * 0.55 + 0.05 * (k % 2)), (0.55, 0.07, 0.015), leaf,
            rot=(tilt, 0, a + math.pi / 2))


def serial_lights(x0, x1, y, z, sag=0.12):
    """A string of small coloured bulbs, as around a god's photo."""
    cols = [(1, 0.2, 0.2), (0.2, 1, 0.3), (0.3, 0.5, 1), (1, 0.8, 0.2)]
    n = int((x1 - x0) / 0.06)
    for k in range(n + 1):
        t = k / n
        c = cols[k % 4]
        cyl((x0 + (x1 - x0) * t, y, z - sag * 4 * t * (1 - t)), 0.012, 0.02,
            mat("bulb_%d" % (k % 4), c, 0.3, emit=c, strength=6), 8)


def stanchion_row(x0, x1, y):
    steel = mat("chrome", (0.82, 0.82, 0.84), 0.2, 0.6)
    belt = mat("belt_red", (0.6, 0.08, 0.06), 0.6)
    n = max(1, int((x1 - x0) / 1.2))
    for k in range(n + 1):
        x = x0 + (x1 - x0) * k / n
        cyl((x, y, 0.015), 0.16, 0.03, steel, 20)
        cyl((x, y, 0.48), 0.025, 0.96, steel, 12)
        if k < n:
            box(((x + x0 + (x1 - x0) * (k + 1) / n) / 2, y, 0.9), ((x1 - x0) / n, 0.008, 0.05), belt)


def ceiling_grid(W, D, h, step=0.6):
    """The T-bar grid of an office false ceiling."""
    bar = mat("ceiling_grid", (0.82, 0.82, 0.8), 0.5)
    for k in range(int(W / step) + 1):
        box((-W / 2 + k * step, 0, h - 0.008), (0.022, D, 0.016), bar)
    for k in range(int(D / step) + 1):
        box((0, -D / 2 + k * step, h - 0.008), (W, 0.022, 0.016), bar)


def cornice(W, D, h, m):
    for s in (-1, 1):
        box((0, s * (D / 2 - 0.03), h - 0.05), (W, 0.06, 0.1), m)
        box((s * (W / 2 - 0.03), 0, h - 0.05), (0.06, D, 0.1), m)


def skirting(W, D, m, door_x=None, door_w=1.0, side_doors=()):
    """side_doors: (side 'L'|'R', centre along it, width): doorways in the side walls the board stops at (the
    home's bathroom: it ran straight across, a 10 cm step he couldn't walk over, the user 2026-12-19)."""
    for s in (-1, 1):
        a = -D / 2
        for side, c, ww in sorted([sd for sd in side_doors if (sd[0] == "L") == (s < 0)], key=lambda sd: sd[1]):
            if c - ww / 2 - a > 0.01:
                box((s * (W / 2 - 0.01), (a + c - ww / 2) / 2, 0.05), (0.02, c - ww / 2 - a, 0.1), m)
            a = c + ww / 2
        box((s * (W / 2 - 0.01), (a + D / 2) / 2, 0.05), (0.02, D / 2 - a, 0.1), m)
    box((0, D / 2 - 0.01, 0.05), (W, 0.02, 0.1), m)
    if door_x is None:
        return
    left = door_x - door_w / 2 + W / 2
    right = W / 2 - door_x - door_w / 2
    box((-W / 2 + left / 2, -D / 2 + 0.01, 0.05), (left, 0.02, 0.1), m)
    box((W / 2 - right / 2, -D / 2 + 0.01, 0.05), (right, 0.02, 0.1), m)


def home_detail(T):
    W, D = 7.6, 6.0
    wood = mat("timber", (1, 1, 1), 0.55)
    teak = mat("door_teak", (1, 1, 1), 0.5, tex=os.path.join(GTEX, "dark_timber_deck_base.jpg"), scale=1.0)
    steel = mat("steel", (0.74, 0.75, 0.77), 0.32, 0.55)
    brass = mat("brass", (0.8, 0.6, 0.25), 0.3, 1.0)
    door_leaf(-1.7, -D / 2, 0.95, teak, -1)
    skirting(W, D, mat("skirting_red", (0.32, 0.08, 0.05), 0.3), -1.2, 1.0, side_doors=[("L", -0.45, 0.8)])
    cornice(W, D, H, mat("cornice_white", (0.95, 0.95, 0.93), 0.9))
    # a handloom rug in the hall, slippers just inside the door, an umbrella on a nail
    box((-0.6, 0.0, 0.006), (1.8, 1.2, 0.012), mat("rug", (1, 1, 1), 0.95, tex=os.path.join(GTEX, "handloom_rug_base.jpg"), scale=1.2))
    rubber = (mat("slipper_blue", (0.15, 0.25, 0.6), 0.7), mat("slipper_red", (0.6, 0.12, 0.1), 0.7))
    for k, (x, y, a) in enumerate(((-2.0, -2.75, 0.2), (-2.12, -2.72, 0.1), (-2.4, -2.78, -0.3), (-2.52, -2.74, -0.2))):
        box((x, y, 0.012), (0.1, 0.26, 0.024), rubber[k // 2], 0.01, rot=(0, 0, a))
    cyl((-2.95, -D / 2 + 0.08, 1.15), 0.035, 0.8, mat("umbrella", (0.05, 0.05, 0.06), 0.6), 12, r2=0.01)
    # a wall shelf on the front wall: brass vessels, books, a radio
    box((-3.2, -D / 2 + 0.14, 1.8), (1.0, 0.25, 0.03), teak, 0.005)
    for k in range(3):
        cyl((-3.55 + k * 0.18, -D / 2 + 0.14, 1.88), 0.06 - k * 0.01, 0.13, brass, 16, r2=0.035)
    for k, c in enumerate(((0.5, 0.1, 0.1), (0.1, 0.3, 0.5), (0.7, 0.6, 0.3), (0.2, 0.4, 0.2))):
        box((-3.0 + k * 0.045, -D / 2 + 0.14, 1.93), (0.04, 0.18, 0.24 - k * 0.02), mat("book_%d" % k, c, 0.8))
    box((-2.85 + 0.25, -D / 2 + 0.14, 1.89), (0.26, 0.1, 0.15), mat("radio", (0.35, 0.2, 0.12), 0.4), 0.02)
    # wiring: the switchboards, conduit to the ceiling and along to the fans and tubes
    switchboard(-1.85, -D / 2 + 0.02, 1.3, "-y")
    switchboard(W / 2 - 0.02, -0.3, 1.3, "+x", 0.24)
    conduit([(-1.85, -D / 2 + 0.02, H - 0.15), (-0.6, -D / 2 + 0.02, H - 0.15), (-0.6, -D / 2 + 0.02, H - 0.02)])
    wall_clock(0.55, D / 2 - 0.02, 2.45)
    # a steel trunk under the cot, a school bag on a hook, a water bottle on the table, books, the mosquito coil
    box((2.6, 2.2, 0.15), (0.75, 0.45, 0.28), mat("trunk_green", (0.15, 0.3, 0.2), 0.4, 0.5), 0.01)
    box((3.75, -1.05, 1.3), (0.12, 0.32, 0.42), mat("bag_navy", (0.1, 0.12, 0.25), 0.8), 0.04)
    cyl((2.85, -0.1, 0.87), 0.035, 0.24, mat("bottle_blue", (0.3, 0.5, 0.8), 0.1, alpha=0.6), 16)
    for k in range(3):
        box((2.4, 0.12, 0.76 + k * 0.025), (0.2, 0.27, 0.022), mat("book_%d" % k, (0.5, 0.1, 0.1), 0.8))
    # the dining corner: a steel water pot and tumblers on a low stool by the kitchen doorway
    box((-1.9, 1.7, 0.2), (0.4, 0.4, 0.4), wood, 0.01)
    cyl((-1.9, 1.7, 0.53), 0.13, 0.26, steel, 20, r2=0.08)
    for k in range(2):
        cyl((-1.78 + k * 0.08, 1.58, 0.44), 0.03, 0.08, steel, 12, r2=0.035)
    # (no idli plate here: it sat on the floor; the meal brings its own table and food, dine3d.gd, the user 2026-12-14)
    sketchfab("tea_glass__chai_glass_indian_style", (-2.02, 1.82, 0.4), 0.1, drop=("Object_11",))
    # a calendar text, a small family sign
    text("2026", (0.8, D / 2 - 0.035, 1.47), 0.06, mat("ink_red", (0.7, 0.05, 0.05), 0.6), "-y")


def office_detail(T):
    W, D, h = 9.0, 7.0, 3.1
    steel = mat("steel", (0.74, 0.75, 0.77), 0.32, 0.55)
    navy = mat("board_navy", (0.08, 0.12, 0.3), 0.4)
    gold = mat("letters_gold", (0.95, 0.78, 0.35), 0.3, 0.8)
    white = mat("letters_white", (0.97, 0.97, 0.97), 0.4)
    ceiling_grid(W, D, h)
    skirting(W, D, mat("skirting_grey", (0.45, 0.43, 0.4), 0.3), 1.8, 1.2)
    # the company board over reception (replacing the plain bar) and the nameplate
    sign("RAGHAVAN DEVELOPERS", (W / 2 - 0.05, -1.8, 2.25), 2.2, 0.42, navy, gold, "+x", 0.17)
    text("Plots  -  Villas  -  Since 1994", (W / 2 - 0.08, -1.8, 1.95), 0.07, white, "+x")
    text("R. RAGHAVAN", (-2.9, 1.765, 0.82), 0.035, mat("ink_black", (0.05, 0.05, 0.05), 0.4), "-y", depth=0.002)
    text("GREEN VALLEY  -  LAYOUT PLAN", (-2.9, D / 2 - 0.045, 2.42), 0.06, mat("ink_black", (0.05, 0.05, 0.05), 0.4), "-y")
    text("MD", (-1.0, -0.22, 2.1), 0.12, mat("frosted_ink", (0.3, 0.3, 0.35), 0.4), "-y")
    # a Ganesha on the reception counter, a printer, the file racks, a wall clock, visitors' chairs
    cyl((3.4, -1.2, 1.2), 0.05, 0.12, mat("ganesha", (0.85, 0.55, 0.3), 0.4, 0.5), 16, r2=0.035)
    cyl((3.4, -1.2, 1.28), 0.035, 0.06, mat("ganesha", (0.85, 0.55, 0.3), 0.4, 0.5), 12)
    table(0.3, -3.15, 0.8, 0.5, 0.75, mat("desk_top", (0.75, 0.68, 0.55), 0.5), steel)
    box((0.3, -3.15, 0.88), (0.45, 0.38, 0.22), mat("printer", (0.85, 0.85, 0.83), 0.4), 0.02)
    box((0.3, -3.12, 1.0), (0.32, 0.25, 0.02), mat("paper", (0.97, 0.97, 0.95), 0.8))
    box_files(-3.9, -1.0, -D / 2 + 0.22, 0.05, 4, 1)
    wall_clock(1.5, D / 2 - 0.02, 2.4)
    switchboard(1.05, -D / 2 + 0.02, 1.25, "-y")
    # the glass door handle of the cabin, the staff desks' clutter
    box((-0.95, -0.24, 1.05), (0.02, 0.04, 0.5), mat("chrome", (0.82, 0.82, 0.84), 0.2, 0.6))
    for x in (1.0, 2.6):
        box((x + 0.5, 0.9, 0.79), (0.24, 0.32, 0.06), mat("file_0", (0.15, 0.5, 0.25), 0.8))
        cyl((x - 0.55, 0.95, 0.82), 0.04, 0.12, mat("mug_white", (0.93, 0.93, 0.9), 0.3), 16)
    plant(-4.2, -0.6, 1.0)


def bank_detail(T):
    W, D, h = 11.0, 8.0, 3.4
    green = mat("bank_green", (0.05, 0.32, 0.18), 0.4)
    white = mat("letters_white", (0.97, 0.97, 0.97), 0.4)
    yellow = mat("letters_yellow", (1.0, 0.85, 0.2), 0.4)
    ink = mat("ink_black", (0.05, 0.05, 0.05), 0.4)
    y = 1.4
    sign("KOVAI NAGAR CO-OPERATIVE BANK", (0, D / 2 - 0.04, 3.0), 5.2, 0.45, green, yellow, "-y", 0.2)
    for k, lab in enumerate(("1  CASH", "2  CASH", "3  LOANS", "4  ENQUIRY")):
        x = -3.4 + k * 2.25
        sign(lab, (x, y + 0.06, 2.4), 1.0, 0.22, green, white, "-y", 0.12)
        monitor(x + 0.3, y + 0.25, 1.14, math.pi)                          # the clerk's screen faces the clerk
        box((x - 0.35, y + 0.3, 1.16), (0.3, 0.2, 0.06), mat("passbook_printer", (0.82, 0.82, 0.8), 0.4), 0.01)
    stanchion_row(-2.4, 0.1, y - 1.1)                                     # the cash queue
    # notices, a clock, CCTV, a pamphlet stand, a water can, a plant
    wall_clock(-3.2, D / 2 - 0.02, 2.55)
    cyl((4.6, -3.0, h - 0.06), 0.08, 0.08, mat("cctv", (0.15, 0.15, 0.16), 0.2), 16)
    cyl((-4.5, 3.0, h - 0.06), 0.08, 0.08, mat("cctv", (0.15, 0.15, 0.16), 0.2), 16)
    box((2.55, -2.2, 0.7), (0.4, 0.3, 1.4), mat("pamphlet_stand", (0.6, 0.6, 0.62), 0.3, 0.6), 0.01)
    for k in range(3):
        box((2.55, -2.36, 0.8 + k * 0.3), (0.3, 0.02, 0.22), mat("pamphlet_%d" % k, ((0.2, 0.5, 0.3), (0.9, 0.8, 0.3), (0.3, 0.4, 0.8))[k], 0.6))
    box((-W / 2 + 0.03, -2.4, 1.7), (0.02, 0.6, 0.85), mat("poster_loan", (0.9, 0.6, 0.15), 0.6))
    text("GOLD LOAN 7.5%", (-W / 2 + 0.05, -2.4, 1.9), 0.08, ink, "+x")
    text("CROP LOAN", (-W / 2 + 0.05, -2.4, 1.6), 0.08, ink, "+x")
    plant(4.8, -3.4, 1.2)
    cyl((-W / 2 + 0.4, -0.9, 0.55), 0.14, 0.5, mat("water_can", (0.3, 0.5, 0.85), 0.2, alpha=0.7), 20)
    box((-W / 2 + 0.4, -0.9, 0.15), (0.35, 0.35, 0.3), mat("steel", (0.74, 0.75, 0.77), 0.32, 0.55))
    # behind the counter: ledgers, file racks, a computer at each desk
    box_files(-4.4, -2.0, D / 2 - 0.25, 0.05, 4, -1)
    for x in (-3.0, 0.0, 3.0):
        monitor(x + 0.3, 3.05, 0.76, math.pi)
        bundles(x - 0.45, 2.85, 0.76, 3, mat("paper", (0.97, 0.97, 0.95), 0.8), mat("tie_red", (0.7, 0.08, 0.06), 0.8))
    skirting(W, D, mat("skirting_grey", (0.45, 0.43, 0.4), 0.3), 0.0, 1.6)
    cornice(W, D, h, mat("cornice_white", (0.95, 0.95, 0.93), 0.9))
    switchboard(1.2, -D / 2 + 0.02, 1.3, "-y", 0.36)


def dining_chair(x, y, yaw, fabric, wood):
    """An upholstered dining chair (a five-star restaurant's): padded seat 0.46 m up, a padded back, turned legs;
    yaw as the marks (0: the sitter faces +Y)."""
    f = Vector((-math.sin(yaw), math.cos(yaw), 0.0))
    side = Vector((f.y, -f.x, 0.0))
    c = Vector((x, y, 0.0))
    for a in (-1, 1):
        for b in (-1, 1):
            p = c + f * (0.19 * a) + side * (0.19 * b)
            cyl((p.x, p.y, 0.21), 0.018, 0.42, wood, 10, r2=0.014)
    box((x, y, 0.44), (0.48, 0.48, 0.07), fabric, 0.02, rot=(0, 0, yaw))
    bk = c - f * 0.22
    box((bk.x, bk.y, 0.76), (0.46, 0.06, 0.56), fabric, 0.025, rot=(0, 0, yaw))
    for b in (-1, 1):
        p = bk + side * (0.2 * b)
        cyl((p.x, p.y, 0.62), 0.016, 0.36, wood, 10)


def place_setting(x, y, toward, china, steel, glass, linen):
    """A laid place: a white charger plate, fork left and knife right, a folded napkin, a water goblet; toward: the
    unit vector from the place to the table's middle (the diner sits the other way)."""
    t = Vector(toward)
    side = Vector((t.y, -t.x, 0.0))
    p = Vector((x, y, 0.0))
    cyl((p.x, p.y, 0.779), 0.135, 0.012, china, 32, r2=0.12)
    for sg, length in ((1, 0.19), (-1, 0.21)):
        q = p + side * (0.17 * sg)
        box((q.x, q.y, 0.776), (0.016, length, 0.004), steel, rot=(0, 0, math.atan2(-t.x, t.y)))
    q = p + side * 0.27 + t * 0.02
    box((q.x, q.y, 0.785), (0.1, 0.16, 0.025), linen, 0.006, rot=(0, 0, math.atan2(-t.x, t.y)))
    q = p - side * 0.2 + t * 0.18
    cyl((q.x, q.y, 0.79), 0.035, 0.02, glass, 16)
    cyl((q.x, q.y, 0.84), 0.006, 0.08, glass, 8)
    cyl((q.x, q.y, 0.915), 0.04, 0.09, glass, 20, r2=0.034)


def fine_dining(T):
    """The all-day dining restaurant of a five-star hotel on Avinashi Road (a hotel of the story's own: no real
    brand): polished marble, walnut panelling and brass, white linen on every table, upholstered chairs, brass
    pendant lights, a buffet along the back wall under the hotel's name, a glass wall onto a lawn. Karthik's table
    is by the glass: a silver thali in front of him (the dish he orders shows on it, as in the mess)."""
    W, D, h = 12.0, 9.0, 3.6
    floor = mat("marble", (0.93, 0.9, 0.84), 0.08, tex=T["tile_cream"], scale=1.6)
    wall = mat("wall_silk", (0.9, 0.85, 0.76), 0.85)
    walnut = mat("walnut", (1, 1, 1), 0.35, tex=os.path.join(GTEX, "dark_timber_deck_base.jpg"), scale=1.2)
    shell(W, D, h, floor, wall, mat("ceiling_white", (0.93, 0.93, 0.9), 0.95), walnut, 1.1, door_w=1.8, door_x=3.6,
          windows=[("L", -0.3, 7.6, 0.0, 3.0)])
    brass = mat("brass", (0.8, 0.6, 0.25), 0.3, 1.0)
    linen = mat("linen_white", (0.96, 0.96, 0.94), 0.85)
    china = mat("china_white", (0.97, 0.97, 0.96), 0.15)
    silver = mat("silver", (0.86, 0.86, 0.88), 0.32, 1.0)
    glass = mat("glass", (0.6, 0.72, 0.75), 0.05, alpha=0.12)
    fabric = mat("velvet_maroon", (0.38, 0.06, 0.08), 0.8)
    # the glass wall onto the hotel lawn: tall panes in bronze frames, a lawn, a hedge and the sky beyond
    gx = -W / 2 - 0.06
    for k in range(7):
        yy = -4.1 + k * (7.6 / 6)
        box((gx, yy, 1.5), (0.08, 0.08, 3.0), mat("bronze", (0.35, 0.25, 0.15), 0.35, 0.8))
    box((gx, -0.3, 3.0), (0.1, 7.6, 0.1), mat("bronze", (0.35, 0.25, 0.15), 0.35, 0.8))
    box((gx, -0.3, 1.5), (0.02, 7.6, 3.0), glass)
    box((gx - 4.0, -0.3, 0.02), (8.0, 12.0, 0.04), mat("lawn", (0.25, 0.5, 0.15), 0.9, emit=(0.25, 0.45, 0.15), strength=0.6))
    box((gx - 3.0, -0.3, 0.6), (0.6, 12.0, 1.2), mat("hedge", (0.12, 0.3, 0.1), 0.9, emit=(0.12, 0.28, 0.1), strength=0.5))
    box((gx - 8.0, -0.3, 4.0), (0.1, 16.0, 8.0), mat("sky_day", (0.75, 0.85, 0.95), 0.9, emit=(0.75, 0.85, 0.97), strength=1.6))
    for y0, y1 in ((-4.15, -3.5), (2.9, 3.55)):                  # sheer curtains drawn back at the ends
        curtain(-W / 2 + 0.18, y0, y1, 0.05, 3.2, mat("sheer", (0.95, 0.93, 0.88), 0.9, alpha=0.75), folds=5)
    # the buffet along the back wall: a walnut counter with a marble top, chafing dishes, under the name
    box((0.5, D / 2 - 0.55, 0.45), (5.6, 0.75, 0.9), walnut, 0.01)
    box((0.5, D / 2 - 0.55, 0.92), (5.7, 0.8, 0.04), mat("marble_dark", (0.12, 0.1, 0.09), 0.1, tex=T["granite_black"]))
    for k in range(6):
        cx = -1.7 + k * 0.88
        box((cx, D / 2 - 0.55, 0.96), (0.62, 0.42, 0.04), silver, 0.01)
        dome((cx, D / 2 - 0.55, 0.98), 0.27, 0.16, silver, sy=0.65)
        cyl((cx, D / 2 - 0.55, 1.15), 0.02, 0.03, brass, 12)
    box((0.5, D / 2 - 0.04, 2.45), (4.6, 0.04, 0.95), walnut, 0.01)            # the name on a walnut panel
    text("THE SIRUVANI GRAND", (0.5, D / 2 - 0.07, 2.6), 0.3, brass, "-y")
    text("KAVERI  \u00b7  ALL-DAY DINING", (0.5, D / 2 - 0.07, 2.18), 0.15, brass, "-y")
    for k, x in enumerate((-2.6, 3.6)):                              # brass wall lamps either side
        cyl((x, D / 2 - 0.12, 2.3), 0.08, 0.22, mat("lamp_glow", (1.0, 0.85, 0.6), 0.4, emit=(1.0, 0.8, 0.5), strength=4.0), 16)
        light("lamp", (x, D / 2 - 0.35, 2.3), 10 + k)
    # the tables: white linen to the floor, upholstered chairs, laid places; Karthik's by the glass
    tables = [(-3.6, -2.4), (-3.6, 0.6), (-0.6, -2.4), (-0.6, 0.6), (2.4, -0.9), (4.2, 1.9), (2.4, 2.2)]
    for tx, ty in tables:
        box((tx, ty, 0.755), (0.92, 0.92, 0.03), linen, 0.01)
        for sx, sy, sz in ((0.0, 0.46, (0.92, 0.012, 0.3)), (0.0, -0.46, (0.92, 0.012, 0.3)),   # the cloth's drop
                           (0.46, 0.0, (0.012, 0.92, 0.3)), (-0.46, 0.0, (0.012, 0.92, 0.3))):
            box((tx + sx, ty + sy, 0.6), sz, linen)
        cyl((tx, ty, 0.37), 0.06, 0.72, walnut, 16)
        for d in (1, -1):
            dining_chair(tx, ty + d * 0.68, 0.0 if d < 0 else math.pi, fabric, walnut)
        cyl((tx + 0.38, ty, 0.84), 0.02, 0.14, brass, 12)                             # a bud vase and a rose
        dome((tx + 0.38, ty, 0.9), 0.025, 0.03, mat("rose", (0.75, 0.05, 0.1), 0.6))
        if (tx, ty) != (-3.6, 0.6):
            for d in (1, -1):
                place_setting(tx, ty + d * 0.22, (0.0, -d, 0.0), china, steel_of(), glass, linen)
    kx, ky = -3.6, 0.6                                               # Karthik's table: he sits on its +Y side, facing -Y
    cyl((kx, ky + 0.2, 0.778), 0.21, 0.014, silver, 40)              # the silver thali
    for kind in FOODS:
        food(kind, kx, ky + 0.2, 0.786)
    q = (kx - 0.24, ky + 0.38)
    cyl((q[0], q[1], 0.79), 0.035, 0.02, glass, 16)
    cyl((q[0], q[1], 0.84), 0.006, 0.08, glass, 8)
    cyl((q[0], q[1], 0.915), 0.04, 0.09, glass, 20, r2=0.034)
    place_setting(kx, ky - 0.22, (0.0, 1.0, 0.0), china, steel_of(), glass, linen)
    # the host's stand by the door, potted palms, brass pendants over the tables
    box((3.0, -D / 2 + 1.0, 0.55), (0.7, 0.45, 1.1), walnut, 0.01)
    box((3.0, -D / 2 + 1.0, 1.11), (0.75, 0.5, 0.03), brass)
    for x, y in ((-W / 2 + 0.6, D / 2 - 0.6), (W / 2 - 0.6, D / 2 - 0.6), (5.2, -D / 2 + 0.6)):
        cyl((x, y, 0.3), 0.28, 0.6, mat("planter", (0.15, 0.12, 0.1), 0.4), 24, r2=0.22)
        for k in range(7):
            a = k * math.tau / 7
            box((x + 0.25 * math.cos(a), y + 0.25 * math.sin(a), 1.1), (0.08, 0.6, 0.01),
                mat("palm", (0.15, 0.4, 0.12), 0.7), rot=(0.9, 0.0, a + math.pi / 2))
            cyl((x, y, 0.85), 0.03, 0.5, mat("palm_stem", (0.3, 0.25, 0.12), 0.8), 8)
    glow = mat("pendant_glow", (1.0, 0.85, 0.6), 0.4, emit=(1.0, 0.82, 0.55), strength=6.0)
    for k, (tx, ty) in enumerate(tables):
        cyl((tx, ty, h - 0.45), 0.006, 0.9, brass, 6)
        cyl((tx, ty, h - 0.95), 0.2, 0.18, brass, 24, r2=0.06)
        cyl((tx, ty, h - 1.05), 0.17, 0.01, glow, 24)
        light("lamp", (tx, ty, h - 1.2), k)
    for k, (x, y) in enumerate(((-2.0, -1.0), (2.0, -1.0), (0.0, 2.5))):
        light("tube", (x, y, h - 0.1), k)
    for k, y in enumerate((-2.0, 1.5)):
        light("window", (-W / 2 + 0.8, y, 1.8), k)
    mark("karthik_eat", kx + 0.1, ky + 0.62, math.pi)                  # the thali at his right hand, as in the mess
    mark("raghavan_eat", kx - 0.1, ky - 0.62, 0.0)                     # Raghavan across from him (his treat, Day 25)
    mark("cook", 3.0, -D / 2 + 1.5, 0.0)                               # the host at his stand
    mark("door", 3.6, -D / 2 + 0.3, 0.0)
    shot("wide", (4.8, -3.9, 2.4), (-1.5, 2.0, 1.2))
    shot("eat", (kx + 0.75, ky - 1.25, 1.45), (kx - 0.05, ky + 0.62, 0.95))
    shot("pair", (kx + 1.9, ky - 0.2, 1.5), (kx - 0.1, ky + 0.05, 0.95))   # the two of them at the table, from the side


def hotel_basement(T):
    """The Siruvani Grand's basement car park, B1 (the user, 2026-12-27: "elegant parking inside the hotel in
    downfloor"): a polished dark granite floor with gold bay lines, stone-clad columns banded in brass, a lit LED
    channel over the drive aisle, the ramp coming down through the front wall, five bays along the back with the
    guests' cars (the game parks them at Mark_car_<model>_<n>), and the lift lobby on the left: a marble wall, two
    brass lift doors, the way up to the restaurant lit over them."""
    W, D, h = 16.0, 12.0, 3.2
    floor = mat("epoxy_grey", (0.46, 0.46, 0.47), 0.18)       # (polished grey epoxy: the lights shine in it)
    wall = mat("bsmt_stone", (0.72, 0.66, 0.57), 0.6)
    shell(W, D, h, floor, wall, mat("bsmt_ceiling", (0.55, 0.54, 0.52), 0.9), mat("bsmt_dado", (0.25, 0.23, 0.21), 0.4),
          1.0, door_w=3.8, door_x=4.6)
    brass = mat("brass", (0.8, 0.6, 0.25), 0.3, 1.0)
    gold = mat("bay_gold", (0.9, 0.7, 0.3), 0.4, emit=(0.9, 0.68, 0.3), strength=0.6)
    white = mat("paint_white", (0.92, 0.92, 0.9), 0.6)
    led = mat("led_strip", (1, 1, 1), 0.3, emit=(1.0, 0.95, 0.88), strength=5.0)
    marble = mat("lobby_marble", (0.93, 0.9, 0.84), 0.08, tex=T["tile_cream"], scale=1.0)
    # the ramp down through the front wall: a slope from outside, its own light at the top
    box((4.6, -D / 2 - 2.0, 0.45), (3.8, 4.4, 0.12), mat("ramp_asphalt", (0.12, 0.12, 0.13), 0.8), rot=(-0.22, 0, 0))
    box((4.6, -D / 2 - 4.2, 2.0), (3.8, 0.1, 4.0), mat("ramp_daylight", (0.9, 0.88, 0.8), 0.9, emit=(1.0, 0.97, 0.88), strength=2.5))
    for sx in (-1, 1):
        box((4.6 + sx * 2.0, -D / 2 - 2.0, 1.6), (0.15, 4.4, 3.2), wall)
    text("B1  \u00b7  VALET PARKING", (4.6, -D / 2 + 0.08, 2.75), 0.2, gold, "+y")
    # the drive aisle: an LED channel down its middle, arrows on the floor
    box((0.0, -1.4, h - 0.03), (W - 2.0, 0.12, 0.04), led)
    for x in (-3.0, 1.5, 5.5):
        box((x, -1.4, 0.004), (1.0, 0.12, 0.006), white)
        box((x + 0.45, -1.4, 0.004), (0.35, 0.35, 0.006), white, rot=(0, 0, math.pi / 4))
    # five bays along the back wall: gold lines, a number on the wall, a wall-washer over each
    bx0 = -3.6
    for k in range(6):
        x = bx0 + k * 2.9 - 1.45
        box((x, D / 2 - 2.7, 0.004), (0.08, 5.0, 0.006), gold)
    for k in range(5):
        x = bx0 + k * 2.9
        text("%02d" % (k + 1), (x, D / 2 - 0.08, 2.2), 0.3, gold, "-y")
        box((x, D / 2 - 0.12, h - 0.25), (1.2, 0.06, 0.05), led)
        box((x, D / 2 - 0.4, 0.08), (1.6, 0.18, 0.16), mat("wheel_stop", (0.85, 0.65, 0.15), 0.6))
        if k != 2:                                        # (one bay empty: a hotel at lunch, not full)
            mark("car_%s_%d" % (("car_zyren_meridian", "car_zyren_solenne", "", "car_kovira_sereno", "car_zyren_vanta")[k], k), x, D / 2 - 3.0, 0.0)
    # stone columns banded in brass, between the aisle and the bays
    for x in (-5.2, 0.6, 6.4):
        box((x, 2.0, h / 2), (0.6, 0.6, h), wall, 0.02)
        box((x, 2.0, 1.0), (0.64, 0.64, 0.08), brass)
        box((x, 2.0, 2.4), (0.64, 0.64, 0.08), brass)
    # the lift lobby on the left wall: marble, two brass lift doors, the way up lit over them
    lx = -W / 2 + 0.04
    box((lx + 0.02, -1.2, h / 2), (0.04, 5.0, h), marble)
    for y in (-2.3, -0.1):
        box((lx + 0.08, y, 1.1), (0.04, 1.2, 2.2), brass, 0.01)
        box((lx + 0.1, y, 1.1), (0.02, 0.02, 2.2), mat("lift_seam", (0.1, 0.08, 0.05), 0.5))
        box((lx + 0.1, y, 2.3), (0.04, 1.3, 0.12), mat("lift_frame", (0.25, 0.2, 0.12), 0.3, 0.8))
    box((lx + 0.09, -1.2, 1.2), (0.03, 0.12, 0.2), mat("call_glow", (1, 1, 1), 0.3, emit=(1.0, 0.8, 0.4), strength=4.0))
    box((lx + 0.08, -1.2, 2.75), (0.03, 3.4, 0.5), mat("lobby_panel", (0.12, 0.1, 0.09), 0.3))
    text("LIFTS TO LOBBY  \u00b7  KAVERI ALL-DAY DINING", (lx + 0.11, -1.2, 2.72), 0.15, gold, "+x")
    box((lx + 0.6, -1.2, 0.003), (1.2, 5.0, 0.006), marble)    # (the lobby's marble out onto the floor)
    for y in (-4.2, 1.8):                                        # a planter either side
        cyl((lx + 0.5, y, 0.35), 0.3, 0.7, mat("planter", (0.15, 0.13, 0.12), 0.4), 24)
        for a in range(6):
            ang = a * math.pi / 3
            box((lx + 0.5 + 0.2 * math.cos(ang), y + 0.2 * math.sin(ang), 1.05), (0.06, 0.5, 0.01),
                mat("palm", (0.15, 0.4, 0.12), 0.7), rot=(0.9, 0.0, ang + math.pi / 2))
    # the valet's desk by the lift, the hotel's name on it
    box((-4.8, -4.6, 0.5), (1.6, 0.6, 1.0), mat("walnut_bsmt", (0.3, 0.18, 0.1), 0.4), 0.02)
    box((-4.8, -4.6, 1.02), (1.7, 0.7, 0.04), marble)
    text("VALET", (-4.8, -4.91, 0.7), 0.16, gold, "-y")
    for k, (x, y) in enumerate(((-5.0, -1.4), (0.0, -1.4), (5.0, -1.4), (-6.0, 3.5), (-1.5, 3.5), (3.0, 3.5),
                                (6.5, 3.5), (-6.8, -4.0), (4.6, -4.6))):
        light("tube", (x, y, h - 0.1), k)
    for x in (-6.0, -1.5, 3.0, 6.5):                              # (a strip over each pair of bays)
        box((x, 3.5, h - 0.03), (2.2, 0.1, 0.04), led)
    mark("car_car_luxury_9", 2.2, -2.9, -math.pi / 2)            # his car, by the lift at the valet's drop-off
    mark("karthik_car", -1.0, -0.7, math.pi / 2)              # out of the car, by its nose, facing the lift
    mark("raghavan_car", 1.2, -4.4, math.pi)
    mark("lift", lx + 1.1, -1.2, math.pi / 2)                   # at the lift doors, facing them
    mark("lift_out", lx + 1.1, -1.2, -math.pi / 2)              # out of the lift, facing the cars
    mark("raghavan_lift", lx + 1.2, -2.4, math.pi / 2)
    mark("door", 4.6, -D / 2 + 0.5, 0.0)
    shot("wide", (6.5, -5.2, 2.6), (-4.0, 1.0, 0.8))
    shot("lift", (-2.5, -3.6, 1.8), (lx, -1.2, 1.4))


def steel_of():
    return mat("cutlery", (0.85, 0.85, 0.87), 0.2, 1.0)


def fine_dining_detail(T):
    pass


MENUS = {}                                    # every eatery's menu in the story's lunches (the first lunch is now the
for _st in json.load(open(os.path.join(ROOT, "godot", "story", "slice.json")))["steps"]:   #  five-star treat alone)
    if _st.get("do") == "eat_out":
        for _k, _v in _st.get("menus", {}).items():
            MENUS.setdefault(_k, _v)


def mess_detail(T):
    W, D, h = 9.0, 7.0, 3.2
    red = mat("sign_red", (0.7, 0.08, 0.06), 0.4)
    yellow = mat("letters_yellow", (1.0, 0.85, 0.2), 0.4)
    chalk = mat("chalk", (0.95, 0.95, 0.92), 0.8)
    steel = mat("steel", (0.74, 0.75, 0.77), 0.32, 0.55)
    # the name board over the hatch: one for each place Karthik can eat (slice.json eat_out "eateries"); the parts
    # are named Sign_<place> so the export keeps each its own object and the game shows the one he walked into
    for key, name, board, ink in (("hotel", "HOTEL ANNA MESS", red, yellow),
                                  ("lunch_murugan", "SRI MURUGAN MESS", mat("sign_saffron", (0.85, 0.4, 0.05), 0.4),
                                   mat("letters_white", (0.97, 0.97, 0.97), 0.4)),
                                  ("lunch_gowri", "GOWRI MEALS HALL", mat("sign_green", (0.05, 0.35, 0.15), 0.4), yellow),
                                  ("lunch_kovai", "KOVAI TIFFIN CENTRE", mat("sign_blue", (0.06, 0.18, 0.5), 0.4),
                                   mat("letters_white", (0.97, 0.97, 0.97), 0.4))):
        before = set(bpy.data.objects)
        sign(name, (0.0, D / 2 - 0.04, 2.55), 3.0, 0.5, board, ink, "-y", min(0.26, 2.6 / (len(name) * 0.62)))
        # its chalk menu on the blackboard: the dishes and prices of its menu card in the game (slice.json "menus")
        menu = ["MENU"] + ["%s %s %d" % (d["name"]["en"], "." * max(2, 15 - len(d["name"]["en"])), d["price"])
                           for d in MENUS.get(key, [])]
        for k, line in enumerate(menu):
            text(line, (-2.8, D / 2 - 0.05, 2.36 - k * 0.15), 0.15 if k else 0.19, chalk, "-y", FONT_COND)
        for o in set(bpy.data.objects) - before:
            o.name = "Sign_%s_part" % key
    # the god's photo over the cash counter, garlanded, with serial lights
    box((W / 2 - 0.03, -2.6, 2.1), (0.03, 0.56, 0.66), mat("frame_wood", (0.25, 0.14, 0.07), 0.45), 0.005)
    box((W / 2 - 0.05, -2.6, 2.1), (0.005, 0.5, 0.6), mat("photo_god", (1, 1, 1), 0.5, tex=T["photo_god"]))
    for k in range(9):
        a = math.pi * k / 8
        cyl((W / 2 - 0.07, -2.6 + 0.3 * math.cos(a), 1.78 - 0.08 * math.sin(a)), 0.03, 0.06,
            mat("garland", (0.95, 0.55, 0.1), 0.9), 8)
    for k in range(13):
        t = k / 12
        c = [(1, 0.2, 0.2), (0.2, 1, 0.3), (0.3, 0.5, 1), (1, 0.8, 0.2)][k % 4]
        cyl((W / 2 - 0.06, -2.95 + 0.7 * t, 2.48 - 0.1 * 4 * t * (1 - t)), 0.012, 0.02, mat("bulb_%d" % (k % 4), c, 0.3, emit=c, strength=6), 8)
    # on the counter: the sweets case, a bell; the tea urn; jugs on every table; the leaf stack; a wash-area mirror
    glass = mat("glass", (0.6, 0.72, 0.75), 0.05, alpha=0.12)
    box((3.55, -2.6, 1.32), (0.6, 0.4, 0.36), glass)
    for k in range(6):
        box((3.35 + (k % 3) * 0.2, -2.68 + (k // 3) * 0.16, 1.18), (0.1, 0.1, 0.06), mat("sweet_%d" % (k % 3), ((0.95, 0.75, 0.2), (0.9, 0.5, 0.15), (0.95, 0.9, 0.8))[k % 3], 0.6))
    cyl((2.4, -2.9, 0.75), 0.22, 0.7, steel, 24)
    cyl((2.4, -2.9, 1.13), 0.15, 0.06, steel, 24)
    box((2.4, -3.13, 0.55), (0.04, 0.08, 0.04), mat("brass", (0.8, 0.6, 0.25), 0.3, 1.0))
    for x in (-2.6, 0.0, 2.6):
        for yy in (-1.6, 0.6):
            cyl((x + 0.6, yy, 0.86), 0.06, 0.18, steel, 16, r2=0.05)
            if (x, yy) == (0.0, -1.6):                     # Karthik's place: a big leaf, whichever dish he orders
                box((x - 0.2, yy + 0.15, 0.772), (0.52, 0.34, 0.004), mat("banana_leaf", (0.2, 0.5, 0.18), 0.6))
                for kind in FOODS:
                    food(kind, x - 0.2, yy + 0.15, 0.774)
                sketchfab("tea_glass__chai_glass_indian_style", (x + 0.35, yy + 0.15, 0.77), 0.1, drop=("Object_11",))
            elif (x, yy) == (-2.6, 0.6):
                sketchfab("idli_south_indian_food", (x - 0.2, yy - 0.15, 0.77), 0.46, drop=("Material.026",), by="width")
                sketchfab("tea_glass__chai_glass_indian_style", (x + 0.35, yy - 0.15, 0.77), 0.1, drop=("Object_11",))
            else:
                box((x - 0.2, yy - 0.2, 0.77), (0.4, 0.3, 0.004), mat("banana_leaf", (0.2, 0.5, 0.18), 0.6))
    box((-W / 2 + 0.03, -1.0, 1.65), (0.02, 1.6, 0.6), mat("mirror", (0.85, 0.88, 0.9), 0.02, 1.0))
    # the kitchen beyond the hatch: a warm glow, a steaming pot
    box((0.0, D / 2 - 0.012, 1.3), (2.6, 0.01, 1.04), mat("kitchen_glow", (0.4, 0.25, 0.1), 0.8, emit=(1.0, 0.55, 0.25), strength=1.2))
    cyl((-0.6, D / 2 - 0.25, 1.0), 0.2, 0.3, mat("pot_alu", (0.6, 0.6, 0.62), 0.4, 0.6), 20)
    light("lamp", (0.0, D / 2 - 0.4, 1.6), 1)
    switchboard(-3.2, -D / 2 + 0.02, 1.3, "-y")
    cornice(W, D, h, mat("cornice_white", (0.95, 0.95, 0.93), 0.9))
    wall_clock(-W / 2 + 0.02, 1.8, 2.5, "+x")


def police_detail(T):
    W, D, h = 10.0, 8.0, 3.4
    blue = mat("police_blue", (0.08, 0.15, 0.4), 0.4)
    red = mat("police_red", (0.6, 0.08, 0.06), 0.4)
    white = mat("letters_white", (0.97, 0.97, 0.97), 0.4)
    ink = mat("ink_black", (0.05, 0.05, 0.05), 0.4)
    khaki = mat("khaki", (0.6, 0.5, 0.3), 0.8)
    paper = mat("paper_old", (0.9, 0.86, 0.72), 0.85)
    tie = mat("tie_red", (0.7, 0.08, 0.06), 0.8)
    wood = mat("timber", (1, 1, 1), 0.55)
    board = mat("board_white", (0.95, 0.95, 0.93), 0.6)
    sign("NAGAR POLICE STATION", (-2.4 + 0.0, D / 2 - 0.04, 2.85), 3.4, 0.42, blue, white, "-y", 0.2)
    text("Tamil Nadu Police  -  Coimbatore City", (-2.4, D / 2 - 0.07, 2.52), 0.08, ink, "-y")
    sign("INSPECTOR OF POLICE", (2.0, 2.0, 0.93), 0.6, 0.1, wood, white, "-y", 0.045)        # his nameplate
    sign("ENQUIRY", (-1.0, -1.04, 1.32), 0.6, 0.16, blue, white, "-y", 0.09)
    sign("LOCK-UP", (4.1, 0.56, 3.1), 0.9, 0.18, red, white, "-y", 0.1)
    sign("STATION HOUSE OFFICER", (2.0, D / 2 - 0.04, 2.72), 1.6, 0.22, red, white, "-y", 0.1)
    # the Citizen's Charter over the visitors' seats: its title, columns of lines (what the station must do for you)
    box((-W / 2 + 0.03, -2.2, 2.0), (0.03, 2.4, 1.1), board)
    box((-W / 2 + 0.03, -2.2, 2.5), (0.035, 2.4, 0.2), blue)
    text("CITIZEN'S CHARTER", (-W / 2 + 0.06, -2.2, 2.5), 0.11, white, "+x")
    for col in (-2.8, -1.6):
        for r in range(9):
            box((-W / 2 + 0.05, col, 2.3 - r * 0.09), (0.004, 0.95 - (r % 3) * 0.12, 0.012), ink)
    sign("DIAL 100  -  KAAVAL UTHAVI APP", (-W / 2 + 0.03, 1.6, 2.1), 1.0, 0.36, red, white, "+x", 0.07)
    # the station limits map behind the inspector, portraits, the duty roster, a whiteboard of today's duties
    box((2.0, D / 2 - 0.03, 1.85), (1.4, 0.02, 1.0), mat("area_map", (1, 1, 1), 0.8, tex=T["layout_plan"]))
    text("STATION LIMITS", (2.0, D / 2 - 0.045, 2.43), 0.07, ink, "-y")
    for k in range(3):
        frame(-4.2 + k * 0.5, D / 2 - 0.02, 2.0, 0.32, 0.4, mat("photo_sepia", (1, 1, 1), 0.7, tex=T["photo_sepia"]))
    box((W / 2 - 0.03, -2.0, 1.7), (0.02, 1.2, 0.8), board)
    text("DUTY ROSTER", (W / 2 - 0.045, -2.0, 2.0), 0.07, ink, "-x")
    for r in range(6):
        box((W / 2 - 0.045, -2.0, 1.85 - r * 0.08), (0.004, 1.0, 0.006), ink)
    for c in range(4):
        box((W / 2 - 0.045, -2.5 + c * 0.33, 1.65), (0.004, 0.006, 0.5), ink)
    box((W / 2 - 0.03, -0.4, 1.75), (0.02, 1.0, 0.7), board)              # the whiteboard: beat, patrol, night round
    text("BEAT / PATROL", (W / 2 - 0.045, -0.4, 1.98), 0.06, blue, "-x")
    for r in range(4):
        box((W / 2 - 0.045, -0.5 + (r % 2) * 0.1, 1.85 - r * 0.1), (0.004, 0.6, 0.01), mat("marker_blue", (0.1, 0.2, 0.6), 0.5))
    # missing / wanted posters on the notice board
    for k, (ox, oz) in enumerate(((-0.45, 0.2), (-0.1, 0.22), (0.25, 0.2), (-0.3, -0.2), (0.2, -0.22))):
        box((ox, D / 2 - 0.05, 1.7 + oz), (0.26, 0.004, 0.34), paper)
        box((ox, D / 2 - 0.053, 1.75 + oz), (0.14, 0.003, 0.14), mat("photo_sepia", (1, 1, 1), 0.7, tex=T["photo_sepia"]))
    text("MISSING / WANTED", (0.0, D / 2 - 0.05, 2.2), 0.06, red, "-y")
    # case bundles on racks along the front wall, the lathis, caps and the wireless log
    for k, x in enumerate((1.6, 2.6, 3.6)):
        box((x, -D / 2 + 0.25, 0.9), (0.9, 0.4, 0.03), wood)
        box((x, -D / 2 + 0.25, 1.5), (0.9, 0.4, 0.03), wood)
        for s in (-1, 1):
            box((x + s * 0.44, -D / 2 + 0.25, 0.9), (0.03, 0.4, 1.8), wood)
        bundles(x - 0.2, -D / 2 + 0.25, 0.915, 3 + k % 2, paper, tie)
        bundles(x + 0.22, -D / 2 + 0.25, 1.515, 2 + k % 3, paper, tie)
    for k in range(4):
        cyl((-W / 2 + 0.12 + k * 0.05, 3.6, 0.6), 0.015, 1.2, mat("lathi", (0.55, 0.35, 0.15), 0.6), 8, rot=(0.08, 0, 0))
    cyl((2.5, 2.2, 0.85), 0.12, 0.08, khaki, 20, r2=0.13)
    box((2.5, 2.08, 0.82), (0.2, 0.08, 0.02), mat("cap_peak", (0.08, 0.06, 0.04), 0.3))
    box((-3.65, D / 2 - 0.35, 1.0), (0.25, 0.18, 0.02), paper)
    # the lock-up's door and padlock, the cement bench inside
    bars = mat("cell_bars", (0.15, 0.15, 0.17), 0.4, 0.7)
    box((3.5, 0.6, 1.05), (0.06, 0.08, 2.1), bars)
    box((3.8, 0.58, 1.1), (0.08, 0.06, 0.12), mat("padlock", (0.7, 0.6, 0.3), 0.3, 0.9))
    box((4.4, 2.6, 0.4), (1.0, 0.45, 0.06), mat("cement_bench", (0.6, 0.58, 0.55), 0.9))
    box((4.4, 2.6, 0.2), (0.9, 0.4, 0.4), mat("cement_bench", (0.6, 0.58, 0.55), 0.9))
    wall_clock(0.9, D / 2 - 0.02, 2.5)
    switchboard(-2.5, -D / 2 + 0.02, 1.3, "-y")
    skirting(W, D, mat("skirting_red", (0.32, 0.08, 0.05), 0.3), -1.5, 1.6)
    cornice(W, D, h, mat("cornice_white", (0.95, 0.95, 0.93), 0.9))
    door_leaf(-2.3, -D / 2, 0.8, mat("door_teak", (1, 1, 1), 0.5, tex=os.path.join(GTEX, "dark_timber_deck_base.jpg"), scale=1.0), -1)


DETAIL = {"home": home_detail, "dev_office": office_detail, "coopbank": bank_detail, "mess": mess_detail,
          "police": police_detail, "fine_dining": fine_dining_detail, "hotel_basement": lambda T: None, "cctv_shop": lambda T: None, "prison": lambda T: None,
          "court": lambda T: None, "godown": lambda T: None}


def court(T):
    """The Principal Sessions Court, Coimbatore (the Combined Court Complex, a public place): a tall old hall, cream
    lime walls over a teak dado, high windows down the left wall, six ceiling fans on long rods. At the back the
    judge's dais (raised, a long teak bench under a green cloth, the high-backed chair, the brass bell, the court's
    name board above), the bench clerk's and the stenographer's tables below it; the witness box on the right, the
    dock on the left; the counsel's tables facing the dais, files tied in red tape, and behind them the advocates'
    long bench; a teak railing with a swing gate between the well of the court and the public, eight rows of public
    benches, the police bench along the right wall; by the door the advocates' coat hooks with black coats, racks of
    case bundles along the back corners, a wall clock and a calendar."""
    W, D, h = 16.0, 20.0, 6.0
    floor = mat("red_oxide", (1, 1, 1), 0.22, tex=T["red_oxide"], scale=2.5)
    wall = mat("wall_court", (0.9, 0.86, 0.74), 0.92, normal=os.path.join(DTEX, "plaster_normal.jpg"), scale=2.5)
    teak = mat("teak", (0.62, 0.4, 0.24), 0.45, tex=os.path.join(GTEX, "warm_natural_timber_base.jpg"), scale=1.0)
    dark = mat("teak_dark", (0.36, 0.22, 0.13), 0.4, tex=os.path.join(GTEX, "warm_natural_timber_base.jpg"), scale=1.0)
    shell(W, D, h, floor, wall, mat("ceiling_white", (0.93, 0.93, 0.9), 0.95), dark, 1.6, door_w=2.0, door_x=5.5,
          windows=[("L", y, 1.4, 2.3, 2.6) for y in (-7.0, -3.5, 0.0, 3.5)] + [("R", y, 1.2, 2.6, 2.2) for y in (-6.0, 6.0)])
    green = mat("baize_green", (0.12, 0.3, 0.16), 0.9)
    red = mat("red_tape", (0.75, 0.06, 0.05), 0.55)
    paper = mat("file_buff", (0.78, 0.66, 0.42), 0.85)
    white = mat("paper_white", (0.92, 0.9, 0.85), 0.85)
    brass = mat("brass", (0.78, 0.62, 0.3), 0.3, 0.8)
    black = mat("coat_black", (0.04, 0.04, 0.045), 0.9)
    gold = mat("letters_gold", (0.95, 0.78, 0.35), 0.35, 0.6)

    def files(x, y, z, n, turn=False):                   # a stack of case files, each tied with red tape
        for k in range(n):
            sz = (0.26, 0.36, 0.035) if not turn else (0.36, 0.26, 0.035)
            box((x + 0.01 * (k % 2), y, z + 0.035 * k + 0.018), sz, paper if k % 3 else white, 0.003)
        box((x, y, z + 0.035 * n / 2), (0.02 if not turn else 0.37, 0.37 if not turn else 0.02, 0.035 * n + 0.006), red)
        box((x, y, z + 0.035 * n / 2), (0.27 if not turn else 0.02, 0.02 if not turn else 0.27, 0.035 * n + 0.006), red)

    by = D / 2 - 1.8                                          # the dais, along the back wall
    box((0, by, 0.35), (9.0, 3.0, 0.7), dark, 0.01)
    box((0, by - 1.6, 0.17), (2.6, 0.4, 0.34), dark, 0.005)   # its step
    box((0, by - 0.7, 1.2), (5.8, 0.75, 1.0), teak, 0.01)     # the judge's bench, panelled front
    box((0, by - 0.7, 1.72), (6.0, 0.85, 0.05), green, 0.005)
    for k in range(-2, 3):
        box((k * 1.1, by - 1.08, 1.2), (0.9, 0.02, 0.76), dark, 0.004)
    box((0, by + 0.4, 2.15), (0.9, 0.14, 2.3), dark, 0.03)    # the high-backed chair, its cushion maroon
    box((0, by + 0.32, 2.0), (0.7, 0.04, 1.2), mat("cushion_maroon", (0.42, 0.06, 0.08), 0.8), 0.02)
    box((0, by + 0.05, 1.18), (0.85, 0.65, 0.1), dark, 0.01)
    cyl((-1.4, by - 0.7, 1.78), 0.05, 0.06, brass, 16)          # the bell
    files(1.6, by - 0.6, 1.75, 6)
    files(2.1, by - 0.6, 1.75, 4)
    box((-0.6, by - 0.65, 1.76), (0.5, 0.36, 0.02), white, 0.002)
    sign("PRINCIPAL SESSIONS COURT, COIMBATORE", (0, D / 2 - 0.06, 4.2), 6.4, 0.7, dark, gold, "-y", 0.32)
    cyl((0, D / 2 - 0.08, 5.15), 0.38, 0.04, brass, 32, rot=(math.pi / 2, 0, 0))   # the brass seal over it
    wall_clock(-W / 2 + 0.05, 1.5, 3.6, "+x")
    box((W / 2 - 0.03, 2.8, 2.2), (0.03, 0.5, 0.7), mat("calendar", (1, 1, 1), 0.8, tex=T["calendar"]))
    # the bench clerk and the stenographer, below the dais
    table(-2.0, by - 2.8, 2.0, 0.85, 0.78, teak, dark)
    table(2.0, by - 2.8, 1.5, 0.75, 0.72, teak, dark)
    chair_poly(-2.0, by - 2.15, math.pi, (0.35, 0.22, 0.14))
    chair_poly(2.0, by - 2.2, math.pi, (0.35, 0.22, 0.14))
    box((2.0, by - 2.8, 0.82), (0.45, 0.3, 0.08), mat("typewriter", (0.15, 0.15, 0.16), 0.4, 0.3), 0.01)
    files(-2.6, by - 2.8, 0.8, 7)
    files(-2.2, by - 2.8, 0.8, 5)
    files(-1.6, by - 2.8, 0.8, 8)
    # the witness box (right) and the dock (left): raised, railed
    for x, w in ((5.2, 1.5), (-5.2, 2.0)):
        y0 = 1.6
        box((x, y0, 0.17), (w, 1.4, 0.34), dark, 0.01)
        for dx in (-w / 2, w / 2):
            box((x + dx, y0, 0.8), (0.06, 1.4, 1.05), teak)
        box((x, y0 - 0.7, 0.8), (w, 0.06, 1.05), teak)
        box((x, y0 - 0.7, 1.34), (w + 0.1, 0.12, 0.04), dark)
    # counsel's tables facing the dais (the prosecution left, the defence right) and the advocates' bench behind
    for x in (-3.0, 3.0):
        table(x, 0.0, 3.0, 0.95, 0.78, teak, dark)
        for k in range(4):
            files(x - 1.1 + k * 0.6, 0.0, 0.8, 3 + k % 3)
        for dx in (-0.9, 0.0, 0.9):
            chair_poly(x + dx, -0.75, 0.0, (0.35, 0.22, 0.14))
    box((0, -1.9, 0.45), (11.0, 0.45, 0.05), teak, 0.01)       # the advocates' long bench
    box((0, -2.13, 0.85), (11.0, 0.05, 0.7), teak, 0.01)
    # the railing between the well and the public, a swing gate in the middle
    ry = -2.9
    for x0, x1 in ((-W / 2 + 0.3, -0.7), (0.7, W / 2 - 0.3)):
        box(((x0 + x1) / 2, ry, 0.95), (x1 - x0, 0.1, 0.06), dark, 0.01)
        box(((x0 + x1) / 2, ry, 0.08), (x1 - x0, 0.1, 0.16), dark)
        n = int((x1 - x0) / 0.25)
        for k in range(n + 1):
            box((x0 + k * (x1 - x0) / n, ry, 0.5), (0.04, 0.04, 0.85), teak)
    box((-0.35, ry - 0.2, 0.55), (0.65, 0.05, 0.8), teak, 0.01)   # the gate, half open
    # the public benches: eight rows, an aisle down the middle
    for r in range(8):
        y = -3.9 - r * 0.95
        for x in (-3.8, 3.8):
            box((x, y, 0.45), (5.6, 0.42, 0.05), teak, 0.01)
            box((x, y - 0.22, 0.8), (5.6, 0.05, 0.6), teak, 0.01)
            for dx in (-2.6, 0.0, 2.6):
                box((x + dx, y, 0.22), (0.06, 0.4, 0.44), dark)
    # the police bench along the right wall
    box((W / 2 - 0.5, -0.6, 0.45), (0.45, 3.4, 0.05), teak, 0.01)
    for dy in (-1.5, 0.0, 1.5):
        box((W / 2 - 0.5, -0.6 + dy, 0.22), (0.4, 0.05, 0.44), dark)
    # by the door: the advocates' coat hooks, black coats on them
    hx = W / 2 - 0.08
    box((hx, -D / 2 + 3.2, 2.0), (0.06, 2.6, 0.1), dark, 0.005)
    for k in range(6):
        y = -D / 2 + 2.1 + k * 0.44
        cyl((hx - 0.08, y, 2.0), 0.015, 0.12, brass, 8, rot=(0, math.pi / 2, 0))
        if k != 3:
            box((hx - 0.14, y, 1.55), (0.12, 0.42, 0.85), black, 0.03)
            box((hx - 0.15, y, 1.95), (0.1, 0.25, 0.08), black, 0.02)
    # racks of case bundles in the back corners, and bundles stacked on the floor
    box_files(-W / 2 + 0.4, -W / 2 + 3.2, D / 2 - 0.3, 0.0, 4)
    box_files(W / 2 - 3.2, W / 2 - 0.4, D / 2 - 0.3, 0.0, 4)
    for k in range(5):
        files(-W / 2 + 0.6 + k * 0.4, 4.2, 0.0, 6 + k % 4, True)
    for k, (x, y) in enumerate(((-4.0, 5.0), (4.0, 5.0), (-4.0, 0.0), (4.0, 0.0), (-4.0, -5.5), (4.0, -5.5))):
        ceiling_fan(x, y, h)
        tube_light(x, y + 1.8, 4.0, True, k)
    mark("judge", 0.0, by + 0.05, math.pi, 0.7)
    mark("clerk", -2.0, by - 2.15, math.pi)
    mark("witness", 5.2, 1.7, math.pi / 2, 0.34)
    mark("karthik", -5.2, 1.7, -math.pi / 2, 0.34)
    mark("prosecutor", -3.0, -0.7, 0.0)
    mark("sundaram", 3.0, -0.7, 0.0)
    mark("amma", -1.6, -3.9, 0.0)
    mark("divya", -2.4, -3.9, 0.0)
    mark("meenakshi", 1.6, -3.9, 0.0)
    mark("priya", 2.4, -3.9, 0.0)
    mark("suresh", 2.6, -5.8, 0.0)
    mark("bala", -2.8, -4.85, 0.0)
    mark("murugesan", W / 2 - 0.5, 0.4, math.pi / 2)
    mark("selvi", W / 2 - 0.5, -1.6, math.pi / 2)
    mark("door", 5.5, -D / 2 + 0.6, 0.0)
    shot("wide", (0.0, -9.0, 3.0), (0.0, 4.0, 1.5))
    shot("judge", (0.0, by - 3.0, 2.15), (0.0, by + 0.05, 1.85))
    shot("witness", (3.2, 2.5, 2.05), (5.2, 1.7, 1.95))
    shot("dock", (-3.2, 2.5, 2.05), (-5.2, 1.7, 1.95))
    shot("gallery", (0.0, 1.5, 2.4), (0.0, -6.0, 1.0))


# ---- sandbags: burlap sacks, filled, on pallets (the godown) ----
def _burlap_texture():
    """Burlap, made here (no picture from outside): a loose plain weave (threads over and under, each its own shade),
    the fibres' fuzz, dust low down, and two dark green stripes across the sack near one end (u = the sack's length,
    v = its width; a sack's top is the middle of the image)."""
    path = os.path.join(TEX, "burlap_sack.jpg")
    n = 512
    rng = np.random.default_rng(31)
    y, x = np.mgrid[0:n, 0:n] / n
    cnt = 128                                               # threads across the image (4 px a thread)
    wu = np.sin(x * cnt * math.pi)                          # the weave: warp and weft crossing, over one, under one
    wv = np.sin(y * cnt * math.pi)
    over = ((np.floor(x * cnt) + np.floor(y * cnt)) % 2) > 0.5
    thread = np.where(over, np.abs(wu), np.abs(wv)) ** 0.6
    tw = rng.normal(0, 0.07, cnt)                           # each thread a shade of its own
    tf = rng.normal(0, 0.07, cnt)
    shade_w = np.where(over, tw[np.floor(y * cnt).astype(int) % cnt], tf[np.floor(x * cnt).astype(int) % cnt])
    fuzz = rng.normal(0, 0.05, (n, n))
    base = np.array([0.62, 0.5, 0.33])
    lum = 0.72 + 0.22 * thread + shade_w + fuzz
    img = base[None, None, :] * lum[:, :, None]
    dust = np.clip((y - 0.85) * 3.0, 0, 1) + np.clip((0.15 - y) * 3.0, 0, 1)   # (the sides it sat on)
    img = img * (1 - 0.18 * dust[:, :, None]) + np.array([0.5, 0.47, 0.42]) * 0.18 * dust[:, :, None]
    green = np.array([0.16, 0.3, 0.14])
    for c in (0.2, 0.245):                                  # two stripes across, a hand from one end
        band = np.abs(x - c) < 0.012
        img[band] = img[band] * 0.35 + green * 0.65 * (0.8 + 0.2 * thread[band])[:, None]
    img = np.clip(img, 0, 1)
    im = bpy.data.images.new("burlap_sack", n, n)
    im.pixels = np.concatenate([img[::-1].reshape(-1, 3), np.ones((n * n, 1))], 1).ravel()
    im.filepath_raw = path
    im.file_format = 'JPEG'
    im.save()
    return path


_BAGS = {}


def _sandbag_mesh(key, L, W, H, full, seed):
    """One filled sack (L long, W wide, H high when lying): a finely cut box pulled into a pillow: the middle bulging
    (more the fuller it is), the bottom flatter where it rests, the corners pinched in where the cloth is stitched and
    gathered, a seam ridge round its middle, the cloth a little uneven. UVs: u along it, v across (the texture's
    stripes near one end)."""
    if key in _BAGS:
        return _BAGS[key]
    rng = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=2.0)
    bmesh.ops.subdivide_edges(bm, edges=list(bm.edges), cuts=7, use_grid_fill=True)
    ph = [rng.uniform(0, 6.28) for _ in range(4)]
    for v in bm.verts:
        x, y, z = v.co.x, v.co.y, v.co.z                    # each -1..1
        pinch = 1.0 - 0.55 * abs(x) ** 6 * abs(y) ** 3      # the corners gathered in
        top = (1.0 - x * x) ** 0.5 * (1.0 - y * y) ** 0.45     # the bulge, highest in the middle
        zz = z * (0.28 + 0.72 * top) * (1.0 + 0.12 * (full - 0.5))
        if z < 0:                                           # resting: the bottom flatter
            zz = -0.75 - 0.25 * (-z) * top
        seam = 0.06 * (1.0 - abs(z)) ** 6                   # the stitched seam round its middle, a ridge
        bx = x * (1.0 + seam) * pinch
        by = y * (1.0 + seam) * (1.0 - 0.12 * abs(x) ** 8)
        wob = 0.025 * math.sin(x * 5.0 + ph[0]) * math.sin(y * 4.0 + ph[1]) + 0.015 * math.sin(x * 11.0 + y * 7.0 + ph[2])
        v.co = Vector((bx * L / 2, by * W / 2, (zz + wob) * H / 2 + H / 2))
    bm.normal_update()
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for lp in f.loops:
            co = lp.vert.co
            lp[uv].uv = (co.x / L + 0.5, co.y / W + 0.5)
    me = bpy.data.meshes.new("Sandbag_" + key)
    bm.to_mesh(me)
    bm.free()
    for poly in me.polygons:
        poly.use_smooth = True
    _BAGS[key] = me
    return me


SANDBAGS = {"A": (0.68, 0.47, 0.17, 0.6, 1), "B": (0.65, 0.45, 0.18, 0.8, 2), "C": (0.7, 0.48, 0.155, 0.45, 3),
            "D": (0.66, 0.46, 0.19, 0.95, 4)}


def sandbag(x, y, z, yaw, kind, m, label=None):
    L, W, H, full, seed = SANDBAGS[kind]
    me = _sandbag_mesh(kind, L, W, H, full, seed)
    if not me.materials:
        me.materials.append(m)
    ob = _link(bpy.data.objects.new("Sandbag_" + kind, me))
    ob.location = (x, y, z)
    ob.rotation_euler = (0, 0, yaw)
    if label is not None:                                   # a stencil on the top ones: SAND, in the stripes' green
        t = text("SAND", (x, y, z + H * 0.98), 0.13, label)
        t.rotation_euler = (0, 0, yaw + math.pi / 2)
        t.location = (x - 0.06 * math.cos(yaw), y - 0.06 * math.sin(yaw), z + H * 0.995)
    return H


def pallet(x, y, yaw, wood, L=1.2, W=1.0):
    """A wooden pallet: three runners of blocks, deck boards across them with gaps between, a little worn."""
    c, s_ = math.cos(yaw), math.sin(yaw)

    def at(u, v, z):
        return (x + u * c - v * s_, y + u * s_ + v * c, z)
    for v in (-W / 2 + 0.06, 0.0, W / 2 - 0.06):            # the blocks and stringers
        box(at(0.0, v, 0.055), (L, 0.09, 0.1) if abs(c) > 0.5 else (0.09, L, 0.1), wood, 0.004, rot=(0, 0, 0))
    n = 7
    for k in range(n):                                     # deck boards, gaps between
        u = -L / 2 + 0.07 + k * (L - 0.14) / (n - 1)
        box(at(u, 0.0, 0.125), (0.1, W, 0.022) if abs(c) > 0.5 else (W, 0.1, 0.022), wood, 0.003)
    return 0.137


def bag_stack(x, y, yaw, across, deep, layers, wood, burlap, label, rng):
    """Sacks on pallets: `deep` rows of `across` bags side by side (a sack's length along yaw), `layers` high, every
    other layer laid shifted half a bag so the seams don't line up (one fewer bag across), each sack a little off true;
    SAND stencilled on the top layer."""
    W, Lb = 0.46, 0.66
    c, s_ = math.cos(yaw), math.sin(yaw)

    def at(u, v):                                          # u along a sack, v across
        return x + u * c - v * s_, y + u * s_ + v * c
    span_v = across * W + 0.05
    span_u = deep * Lb + 0.05
    nu, nv = max(1, round(span_u / 1.2)), max(1, round(span_v / 1.0))
    for i in range(nu):                                    # pallets under the whole stack
        for j in range(nv):
            px, py = at((i - (nu - 1) / 2) * 1.2, (j - (nv - 1) / 2) * 1.0)
            pallet(px, py, yaw, wood, 1.2, 1.0)
    z = 0.137
    kinds = list(SANDBAGS)
    for layer in range(layers):
        n = across if layer % 2 == 0 else across - 1
        hmax = 0.0
        for r in range(deep):
            u = (r - (deep - 1) / 2) * Lb
            for i in range(n):
                v = (i - (n - 1) / 2) * W
                kd = kinds[(i * 3 + layer * 5 + r * 7) % 4]
                bx, by = at(u + rng.uniform(-0.025, 0.025), v + rng.uniform(-0.02, 0.02))
                h = sandbag(bx, by, z, yaw + rng.uniform(-0.05, 0.05), kd, burlap,
                            label if layer == layers - 1 else None)
                hmax = max(hmax, h)
        z += hmax * 0.8                                     # (each layer settles into the one below)


def godown(T):
    """Suresh's godown at Pudhur Vayal (Day 18, the night: docs/OPEN_WORLD_PLAN_2026-11-14.md, the user's choice b):
    a tin-roofed fertiliser store off the Thondamuthur road, in the firm of his wife's name (Kongu Green Estates).
    The rolling shutter at the front, a small door at the back; jute sacks stacked chest-high along the walls and in
    two rows across (cover, and the way through), blue drums, a bag-stitching table; at the back, the accounts corner:
    a steel almirah (Joseph's copy of the money-lender's ledger is in it), a table with the stock register and a
    hurricane lamp, two plastic chairs. Two tube lights and the lamp. Marks: door, joseph (by the almirah), almirah,
    karthik (inside the shutter), back_door, gang_0..9 (where the men come in: the shutter and the back), fight (the
    open floor)."""
    W, D, h = 16.0, 11.0, 4.6
    floor = mat("cement_floor", (0.55, 0.53, 0.5), 0.9)
    wall = mat("wall_lime_godown", (0.76, 0.74, 0.66), 0.95, normal=os.path.join(DTEX, "plaster_normal.jpg"), scale=2.5)
    roof = mat("tin_roof", (0.36, 0.37, 0.38), 0.45, 0.6)
    shell(W, D, h, floor, wall, roof, mat("dado_godown", (0.42, 0.36, 0.3), 0.8), 1.0, door_w=3.2, door_x=0.0, night=True)
    for k in range(9):                                   # the roof's trusses
        box((-W / 2 + 1.0 + k * 1.75, 0.0, h - 0.25), (0.08, D, 0.18), mat("truss", (0.25, 0.2, 0.16), 0.7))
    shutter = mat("shutter", (0.45, 0.46, 0.48), 0.4, 0.6)
    box((0.0, -D / 2 - 0.02, h - 0.7), (3.4, 0.1, 1.2), shutter)          # the shutter, rolled up, its box over the door
    night = mat("night_yard", (0.02, 0.025, 0.035), 1.0, emit=(0.03, 0.04, 0.06), strength=0.6)
    yard = mat("yard", (0.16, 0.14, 0.12), 0.95)       # outside it: the yard at night, closed in dark (not the sky)
    box((0.0, -D / 2 - 3.0, 2.0), (12.0, 0.1, 4.2), night)
    for sx in (-6.0, 6.0):
        box((sx, -D / 2 - 1.5, 2.0), (0.1, 3.0, 4.2), night)
    box((0.0, -D / 2 - 1.5, 4.1), (12.0, 3.0, 0.1), night)
    box((0.0, -D / 2 - 1.5, -0.02), (12.0, 3.0, 0.04), yard)
    burlap = mat("burlap_sack", (1, 1, 1), 0.95, tex=_burlap_texture(), normal=os.path.join(DTEX, "plaster_normal.jpg"))
    label = mat("stencil_green", (0.05, 0.17, 0.06), 0.9)
    pine = mat("pallet_wood", (0.55, 0.4, 0.24), 0.8)
    rng = random.Random(18)
    # sacks on pallets, each stack its sacks lengthwise (yaw: the way a sack's length points)
    bag_stack(-6.4, -2.2, math.pi / 2, 4, 2, 5, pine, burlap, label, rng)  # along the left wall, the big ones
    bag_stack(-6.4, 1.6, math.pi / 2, 4, 2, 4, pine, burlap, label, rng)
    bag_stack(-4.6, 4.3, 0.0, 4, 2, 4, pine, burlap, label, rng)           # at the back, by the chairs
    bag_stack(-2.6, -1.2, 0.0, 4, 2, 4, pine, burlap, label, rng)          # in front, across the floor: cover
    bag_stack(2.4, 1.6, 0.0, 4, 2, 3, pine, burlap, label, rng)
    bag_stack(1.4, 4.3, 0.0, 4, 2, 4, pine, burlap, label, rng)            # near the chairs
    drum = mat("drum_blue", (0.1, 0.25, 0.6), 0.5)
    for (x, y) in ((6.6, -4.2), (6.6, -3.5), (5.9, -4.2), (6.6, 2.2)):
        cyl((x, y, 0.45), 0.29, 0.9, drum, 20)
    wood = mat("table_wood", (0.4, 0.26, 0.14), 0.6)
    steel = mat("steel", (0.74, 0.75, 0.77), 0.32, 0.55)
    table(5.6, -1.2, 1.4, 0.7, 0.78, wood, steel)        # the bag-stitching table, a needle and twine on it
    cyl((5.4, -1.2, 0.83), 0.06, 0.08, mat("twine", (0.7, 0.6, 0.4), 0.9), 12)
    # the accounts corner, at the back on the right
    almirah(6.6, 4.9, math.pi, False)
    table(4.2, 4.3, 1.2, 0.65, 0.76, wood, steel)
    box((4.0, 4.3, 0.79), (0.32, 0.24, 0.04), mat("register_red", (0.55, 0.1, 0.08), 0.6), 0.004)
    cyl((4.6, 4.4, 0.88), 0.07, 0.2, mat("lamp_glass", (0.9, 0.8, 0.55), 0.1, emit=(1.0, 0.7, 0.35), strength=2.0), 12)
    chair_poly(4.2, 3.6, 0.0, (0.15, 0.3, 0.6))
    chair_poly(3.2, 3.8, 0.4, (0.6, 0.15, 0.15))
    sign("KONGU GREEN ESTATES", (0.0, D / 2 - 0.05, 2.9), 3.6, 0.45, mat("board_green", (0.1, 0.35, 0.2), 0.5),
         mat("letters_white", (0.97, 0.97, 0.97), 0.4), "-y", 0.2)
    box((5.0, D / 2 - 0.05, 1.05), (0.9, 0.08, 2.1), mat("back_door", (0.3, 0.22, 0.14), 0.7))   # the back door
    for k, (x, y) in enumerate(((-3.5, 0.5), (3.0, -2.0))):
        box((x, y, h - 0.3), (1.2, 0.08, 0.05), mat("tube_white", (1, 1, 1), 0.3, emit=(1.0, 0.98, 0.95), strength=4.0))
        light("tube", (x, y, h - 0.45), k)
    light("lamp", (4.6, 4.4, 1.0), 0)
    mark("karthik", 0.0, -D / 2 + 1.2, 0.0)
    mark("door", 0.0, -D / 2 + 0.3, 0.0)
    mark("joseph", 5.6, 4.1, math.pi * 0.85)
    mark("almirah", 6.6, 4.3, math.pi)
    mark("back_door", 5.0, D / 2 - 0.5, math.pi)
    mark("fight", 0.5, 0.5, 0.0)
    gang = [(-1.2, -D / 2 + 0.6), (0.0, -D / 2 + 0.5), (1.2, -D / 2 + 0.6), (-0.6, -D / 2 + 1.4), (0.6, -D / 2 + 1.4),
            (4.4, D / 2 - 0.7), (5.6, D / 2 - 0.8), (5.0, D / 2 - 1.6), (-1.8, -D / 2 + 1.0), (1.8, -D / 2 + 1.0)]
    for k, (x, y) in enumerate(gang):
        mark("gang_%d" % k, x, y, math.pi if y > 0 else 0.0)
    shot("wide", (-6.0, -4.6, 3.0), (2.0, 2.0, 1.0))
    shot("almirah", (3.6, 2.2, 1.7), (6.4, 4.6, 1.2))
    shot("door", (3.0, 3.0, 2.2), (0.0, -D / 2, 1.4))
    shot("sacks", (0.2, -3.6, 1.7), (-2.6, -1.2, 0.6))


ROOMS = {"home": home, "dev_office": dev_office, "coopbank": coopbank, "mess": mess, "police": police,
         "fine_dining": fine_dining, "hotel_basement": hotel_basement, "cctv_shop": cctv_shop, "prison": prison, "court": court, "godown": godown}


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    M.clear()
    SF.clear()
    _MOVE[0] = 0                                         # (each room counts its own movables: stable names for the save)


def export(name):
    """The room as one mesh ("Room"), but each dish (Food_<kind> parts) and name board (Sign_<place>) one object of
    its own the game can show or hide, and each movable thing (Move_<kind>_<n>: a chair) its own, to be pushed about."""
    groups = {}
    for o in bpy.data.objects:
        if o.type == 'MESH':
            groups.setdefault(o.name.split("_part")[0] if o.name.startswith(("Food_", "Sign_")) else
                              (o.name if o.name.startswith("Move_") else "Room"), []).append(o)
    for gname, obs in groups.items():
        bpy.ops.object.select_all(action='DESELECT')
        for o in obs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = obs[0]
        if len(obs) > 1:
            bpy.ops.object.join()
        bpy.context.view_layer.objects.active.name = gname
    bpy.ops.object.select_all(action='SELECT')
    path = os.path.join(OUT, "room_%s.glb" % name)
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_apply=True,
                              export_yup=True, export_image_format='JPEG')
    print("ROOM", name, "%.1f MB" % (os.path.getsize(path) / 1e6), flush=True)


def preview(name, out_dir, shots=()):
    """A look inside from the room's wide shot, lit by its lights (Eevee)."""
    sc = bpy.context.scene
    engines = [e.identifier for e in sc.render.bl_rna.properties["engine"].enum_items]
    sc.render.engine = 'BLENDER_EEVEE_NEXT' if 'BLENDER_EEVEE_NEXT' in engines else 'BLENDER_EEVEE'
    sc.render.resolution_x, sc.render.resolution_y = 1280, 720
    sc.render.image_settings.file_format = 'JPEG'
    for e in [o for o in bpy.data.objects if o.name.startswith("Light_")]:
        kind = e.name.split("_")[1]
        ld = bpy.data.lights.new(e.name, 'POINT')
        ld.energy = {"tube": 250, "window": 400, "lamp": 25}.get(kind, 150)
        ld.shadow_soft_size = 0.5
        ld.color = {"tube": (0.95, 0.97, 1.0), "window": (1.0, 0.95, 0.85), "lamp": (1.0, 0.6, 0.25)}.get(kind, (1, 1, 1))
        lo = bpy.data.objects.new(e.name + "_L", ld)
        lo.location = e.location
        sc.collection.objects.link(lo)
    cam_e = next((o for o in bpy.data.objects if o.name.startswith("Cam_wide") or o.name.startswith("Cam_cabin")), None)
    look_e = bpy.data.objects.get(cam_e.name.replace("Cam_", "Look_")) if cam_e else None
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    cam.data.lens = 22
    cam.location = cam_e.location if cam_e else (0, -3, 2)
    tgt = look_e.location if look_e else Vector((0, 0, 1))
    cam.rotation_euler = (Vector(tgt) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    sc.camera = cam
    w = bpy.data.worlds.new("W")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.9
    sc.world = w
    os.makedirs(out_dir, exist_ok=True)
    sc.render.filepath = os.path.join(out_dir, "room_%s.jpg" % name)
    bpy.ops.render.render(write_still=True)
    print("PREVIEW", sc.render.filepath, flush=True)
    be = bpy.data.objects.get("Cam_bathroom")                            # (the home: its bathroom too)
    if be is not None:
        cam.location = be.location
        cam.rotation_euler = (bpy.data.objects["Look_bathroom"].location - be.location).to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = os.path.join(out_dir, "room_%s_bathroom.jpg" % name)
        bpy.ops.render.render(write_still=True)
        print("PREVIEW", sc.render.filepath, flush=True)
    for s in shots:                                                      # --shots kitchen,meal: more of the room
        ce, le = bpy.data.objects.get("Cam_" + s), bpy.data.objects.get("Look_" + s)
        if ce is None or le is None:
            continue
        cam.location = ce.location
        cam.rotation_euler = (le.location - ce.location).to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = os.path.join(out_dir, "room_%s_%s.jpg" % (name, s))
        bpy.ops.render.render(write_still=True)
        print("PREVIEW", sc.render.filepath, flush=True)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    prev = args[args.index("--preview") + 1] if "--preview" in args else None
    shots = args[args.index("--shots") + 1].split(",") if "--shots" in args else ()
    names = [a for a in args if a in ROOMS] or list(ROOMS)
    for name in names:
        reset()
        T = make_textures()
        ROOMS[name](T)
        DETAIL[name](T)
        if prev:                                          # the preview first: the export joins everything
            import copy  # noqa: F401
            preview(name, os.path.abspath(prev), shots)
            for o in [o for o in bpy.data.objects if o.type == 'LIGHT' or o.name == "Cam"]:
                bpy.data.objects.remove(o, do_unlink=True)
        if "--no-export" not in args:                     # (--no-export: look first, the game keeps its rooms)
            export(name)


if __name__ == "__main__":
    main()
