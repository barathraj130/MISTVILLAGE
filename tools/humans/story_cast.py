"""
The story's main cast as game characters (docs/STORY_BIBLE.md): MakeHuman bodies (MPFB2) built the way
street_people.py builds them (skins, eyes, brows, lashes, hair, clothes) with a face of their own
(quality.face_shape), but KEEPING the skeleton (MPFB's 53-bone game rig) so they can move in the game, with
hand-keyed clips named like the street people's (tools/people.py): Idle (breathing, weight shifting), Talk (a
gesture, a nod), Walk (a 1 s cycle on clinical gait curves), Run (two strides in 16 frames, on clinical running curves), Sit (hands on the thighs, breathing, a look about), SitEat (eating
by hand at a table), Ride (the scooter). Exported as godot/assets/people/story_<key>.glb for scripts/story/actor.gd.

    Blender -b --python tools/humans/story_cast.py -- [--only karthik,amma] [--preview out.jpg] [--walkstrip DIR]

Reads street_people.py and quality.py (the face work) without changing them.
"""
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import street_people as SP  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "godot", "assets", "people")
# key, gender (1 man), years, weight, muscle, height, skin, hair, brows, outfit, main colour, face seed
# (hair "sf:<style>": a style from the Sketchfab hair collection, fitted to the head: sketchfab_hair)
# skin tones across the range you see in Coimbatore: fair (Suresh, Divya, the clerk, Ashwin), medium brown
# (Karthik, Amma, the hotel owner), dark (Raghavan)
CAST = [
    ("karthik", 1.0, 28, 0.5, 0.55, 0.58, "young_asian_male", "sf:hair09", "eyebrow004", "trousers",
     (0.25, 0.42, 0.7), 404),
    ("raghavan", 1.0, 61, 0.6, 0.45, 0.52, "old_african_male", "short01", "eyebrow004", "trousers",   # (no veshti: the user, 2026-12-10)
     (0.95, 0.95, 0.92), 303),
    ("suresh", 1.0, 46, 0.68, 0.5, 0.55, "middleage_asian_male", "short04", "eyebrow004", "trousers",
     (0.82, 0.76, 0.62), 909),
    ("amma", 0.0, 57, 0.68, 0.36, 0.4, "cutoff3d_indian_female_skin", "rehmanpolanski_hair_bun_brown", "mindfront_eyebrows_08", "churidar",
     (0.55, 0.1, 0.15), 505),
    ("divya", 0.0, 19, 0.45, 0.35, 0.45, "young_asian_female", "braid01", "mindfront_eyebrows_10",
     "modern_f", (0.2, 0.55, 0.55), 606),
    ("clerk", 1.0, 44, 0.58, 0.45, 0.5, "middleage_asian_male", "short04", "eyebrow004", "trousers",
     (0.93, 0.93, 0.9), 711),
    ("cook", 1.0, 52, 0.7, 0.5, 0.5, "middleage_african_male", "short01", "eyebrow004", "trousers",
     (0.85, 0.55, 0.25), 812),
    ("ashwin", 1.0, 27, 0.5, 0.5, 0.6, "young_asian_male", "short02", "mindfront_eyebrows_03", "trousers",
     (0.15, 0.15, 0.17), 913),
    ("muniyandi", 1.0, 63, 0.48, 0.42, 0.47, "old_african_male", "short01", "eyebrow004", "trousers",   # the watchman (trousers, not a veshti)
     (0.95, 0.95, 0.92), 1313),
    ("murugesan", 1.0, 50, 0.68, 0.6, 0.55, "middleage_african_male", "short04", "eyebrow004", "trousers",   # the inspector
     (0.55, 0.43, 0.25), 1414),
    ("selvi", 0.0, 38, 0.58, 0.45, 0.45, "middleage_african_female", "braid01", "mindfront_eyebrows_08", "modern_f",
     (0.55, 0.43, 0.25), 1515),                                                                               # the constable
    ("sundaram", 1.0, 66, 0.55, 0.38, 0.5, "old_african_male", "short02", "eyebrow004", "trousers",          # the advocate
     (0.95, 0.95, 0.93), 1616),
]
UNIFORM = {"murugesan": (0.52, 0.41, 0.24), "selvi": (0.52, 0.41, 0.24)}   # police khaki, shirt and trousers alike
# a moustache, as most Tamil men of their age wear one (the CC0 MPFB proxy, weighted to the face, so it moves with
# the head and exports with the rig): its colour, and how much narrower than the proxy's own (wide) shape
MOUSTACHE = {"murugesan": ((0.085, 0.08, 0.075), 0.95), "sundaram": ((0.5, 0.49, 0.47), 0.8),
             "muniyandi": ((0.6, 0.59, 0.57), 0.86)}
FPS = 24


def clear():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.materials, bpy.data.images, bpy.data.armatures, bpy.data.actions):
        for d in list(coll):
            if d.users == 0:
                coll.remove(d)


# brows and lashes drawn from a texture with alpha, not as strands of geometry (in a close-up on Low's half-resolution
# render the strands broke up into dots): the whole cast, who all have close-ups in talk; the strand brows swapped for
# textured ones
TEXTURED_LASHES = ("karthik", "raghavan", "suresh", "amma", "divya", "clerk", "cook", "ashwin", "muniyandi", "murugesan",
                   "selvi", "sundaram")
BROW_SWAP = {"mindfront_eyebrows_03": "eyebrow004", "mindfront_eyebrows_08": "eyebrow010", "mindfront_eyebrows_10": "eyebrow010"}


def build(c):
    """One cast member, rigged (the street people's build() without baking the pose away)."""
    key, g, yrs, w, mu, hgt, skin, hair, brows, outfit, colour, seed = c
    if key in TEXTURED_LASHES:
        brows = BROW_SWAP.get(brows, brows)
    rng = random.Random(seed)
    h = SP.HS.create_human()
    h.name = key
    for k, v in (("gender", g), ("age", SP.age(yrs)), ("weight", w), ("muscle", mu), ("height", hgt),
                 ("african", 0.45), ("asian", 0.13), ("caucasian", 0.42)):
        SP.HOP.set_value(k, v, entity_reference=h)
    SP.TS.reapply_macro_details(h)
    try:                                                  # a face of their own (the face work's tools)
        import quality as Q
        Q.face_shape(h, random.Random(seed), feminine=g < 0.5, strength=0.5)
    except Exception as e:                                # noqa: BLE001
        print("CAST face_shape skipped:", e, flush=True)
    arm = SP.HS.add_builtin_rig(h, "game_engine")
    sk = SP.asset(skin + ".mhmat", "skins")
    if sk:
        SP.HS.set_character_skin(sk, h, skin_type="MAKESKIN")
    objs = [h]
    for sub, fname, typ in (("eyes", "low-poly.mhclo", "Eyes"), ("eyebrows", brows + ".mhclo", "Eyebrows"),
                            ("eyelashes", ("eyelashes02" if key in TEXTURED_LASHES else "mindfront_eyelashes_02" if g > 0.5
                                           else "mindfront_eyelashes_04") + ".mhclo", "Eyelashes"),
                            ("hair", hair + ".mhclo", "Hair")):
        p = SP.asset(fname, sub)
        if p:
            o = SP.HS.add_mhclo_asset(p, h, asset_type=typ, subdiv_levels=0, material_type="MAKESKIN")
            if typ == "Hair":
                hair_colour(o, (0.05, 0.04, 0.035) if yrs < 55 else (0.45, 0.44, 0.42))
            objs.append(o)
    top = {"trousers": "male_casualsuit03", "veshti": "male_casualsuit03", "saree": "female_casualsuit02",
           "modern_f": "female_casualsuit01", "churidar": "female_casualsuit01"}[outfit]
    p = SP.asset(top + ".mhclo", "clothes")
    if p:
        cl = SP.HS.add_mhclo_asset(p, h, asset_type="Clothes", subdiv_levels=0, material_type="MAKESKIN")
        shirt = {"trousers": colour, "veshti": (0.92, 0.92, 0.88),
                 "saree": (colour[0] * 0.6 + 0.25, colour[1] * 0.6 + 0.2, colour[2] * 0.6 + 0.15), "modern_f": colour, "churidar": colour}[outfit]
        SP.plain_clothes(cl, shirt, outfit)
        if key == "divya" or key in UNIFORM:               # navy jeans; the police's khaki trousers
            for m in cl.data.materials:
                if m and m.name.startswith("Pants") and m.node_tree:
                    bsdf = m.node_tree.nodes.get("Principled BSDF")
                    if bsdf:
                        bsdf.inputs["Base Color"].default_value = (*UNIFORM.get(key, (0.06, 0.08, 0.2)), 1.0)
        if outfit == "veshti":                           # no trouser legs under the draped cloth
            SP.cut_below(cl, 0.95)
        elif outfit == "saree":                          # the T-shirt becomes a fitted saree blouse
            SP.blouse_cut(cl, colour)
        objs.append(cl)
    shoes = SP.asset("shoes0%d.mhclo" % (1 + rng.randrange(3)), "clothes")
    if shoes and outfit == "trousers":                    # (Divya is at home in her scenes: barefoot, as at home)
        objs.append(SP.HS.add_mhclo_asset(shoes, h, asset_type="Clothes", subdiv_levels=0, material_type="MAKESKIN"))
    mo = moustache(h, *MOUSTACHE[key]) if key in MOUSTACHE else None
    if mo is not None:
        objs.append(mo)
    if outfit == "saree":
        objs += saree(h, arm, cl if p else None, colour, rng)
    # the veshti is a cloth tube round the legs: it rides on the pelvis bone
    if outfit == "veshti":
        bpy.context.view_layer.update()
        names = {vg.index: vg.name for vg in h.vertex_groups}
        bv = []
        for v in h.data.vertices:
            if v.groups:
                top_g = max(v.groups, key=lambda gg: gg.weight)
                if names.get(top_g.group, "").startswith(("thigh", "calf", "pelvis", "foot", "spine_01")):
                    bv.append(tuple(h.matrix_world @ v.co))
        SP.BODY.update({"verts": [v for v in bv if v[2] < 1.08], "obj": h, "top": None, "quality": False, "rng": rng})
        SP.BODY["cy"] = sum(v[1] for v in SP.BODY["verts"]) / max(len(SP.BODY["verts"]), 1)
        for wo in SP.wrap(outfit, colour, 0.0):
            loose = {"Saree": 1.12, "Zari": 1.12, "Veshti": 1.07, "Border": 1.07}.get(wo.name.split(".")[0], 1.0)
            if loose != 1.0 and wo.type == 'MESH':       # hang clear of the hips and legs (they showed through)
                vs = wo.data.vertices
                cx = sum(v.co.x for v in vs) / len(vs)
                cy = sum(v.co.y for v in vs) / len(vs)
                for v in vs:
                    v.co.x = cx + (v.co.x - cx) * loose
                    v.co.y = cy + (v.co.y - cy) * loose
            mw = wo.matrix_world.copy()
            if wo.type == 'MESH' and not wo.name.startswith("Pallu"):
                _skin_to_legs(wo, arm)                    # (a cloth round the legs follows them: it rode the pelvis
            else:                                         #  bone, a rigid tube the feet stuck out of, walking or sitting)
                wo.parent = arm
                wo.parent_type = 'BONE'
                wo.parent_bone = "spine_03" if wo.name.startswith("Pallu") else "pelvis"   # the drape rides the chest
                wo.matrix_world = mw                      # (stays where it was, now moving with the body)
            objs.append(wo)
    # flatten the shape keys (the body's targets) so the modifiers can be exported
    for o in objs:
        if o.type == 'MESH' and o.data.shape_keys:
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.select_all(action='DESELECT')
            o.select_set(True)
            bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
    if hair.startswith("sf:"):
        objs.append(sketchfab_hair(h, arm, hair[3:], (0.025, 0.02, 0.018)))
    return arm, objs


def hair_colour(o, colour):
    """Recolours the hair proxy's own texture: its strands' light and shade kept, the colour made this one (a tint
    node, SP.tint, is lost in the glTF export: the game showed the textures' own blond and light brown)."""
    import numpy as np
    for slot in o.material_slots:
        m = slot.material
        if not m or not m.use_nodes:
            continue
        for n in m.node_tree.nodes:
            if n.type != 'TEX_IMAGE' or not n.image or n.image.colorspace_settings.name != "sRGB":
                continue
            img = n.image.copy()
            img.name = "%s_hair" % o.name
            px = np.empty(len(img.pixels), dtype=np.float32)
            img.pixels.foreach_get(px)
            px = px.reshape(-1, 4)
            lum = px[:, :3] @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
            solid = px[:, 3] > 0.5
            lum = lum / max(float(np.percentile(lum[solid], 90)) if solid.any() else 1.0, 1e-3)
            for c in range(3):                              # (in the texture's sRGB: the colour's own sRGB, its
                px[:, c] = np.clip(lum * 0.6 * colour[c] ** (1 / 2.2), 0.0, 1.0)   # highlights no brighter)
            img.pixels.foreach_set(px.ravel())
            img.pack()
            n.image = img


def moustache(h, colour, narrow):
    """The moustache proxy on the face: in its own colour (the strands cut out by the proxy's texture's alpha; the
    MAKESKIN material's own colour ignores a tint), narrowed about its middle and shortened up to the lip (the proxy's
    is a wide, long Viking shape), its tips drawn a little down: the trimmed moustache men wear in Coimbatore."""
    p = SP.asset("rehmanpolanski_moustache_viking.mhclo", "clothes")
    if not p:
        print("CAST moustache proxy not found", flush=True)
        return None
    m = SP.HS.add_mhclo_asset(p, h, asset_type="Clothes", subdiv_levels=0, material_type="MAKESKIN")
    tex = None
    for slot in m.material_slots:
        if slot.material and slot.material.use_nodes:
            tex = tex or next((n.image for n in slot.material.node_tree.nodes if n.type == 'TEX_IMAGE' and n.image), None)
    mat = bpy.data.materials.new("Moustache")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*colour, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.75
    if tex is not None:
        it = nt.nodes.new("ShaderNodeTexImage")
        it.image = tex
        nt.links.new(it.outputs["Alpha"], bsdf.inputs["Alpha"])
        if hasattr(mat, "surface_render_method"):
            mat.surface_render_method = 'DITHERED'
        else:
            mat.blend_method = 'HASHED'
    m.data.materials.clear()
    m.data.materials.append(mat)
    vs = m.data.vertices
    cx = sum(v.co.x for v in vs) / len(vs)
    half = max(abs(v.co.x - cx) for v in vs) or 1.0
    up = max(v.co.z for v in vs)
    for v in vs:
        d = v.co.x - cx
        v.co.x = cx + d * narrow
        v.co.z = up - (up - v.co.z) * 0.5                # up to the lip, not hanging over it
        t = abs(d) / half
        if t > 0.55:                                     # the ends drop a little, as they do
            v.co.z -= 0.004 * (t - 0.55) / 0.45
    m.data.update()
    return m


HAIRS = os.path.join(HERE, "..", "..", "mapdata", "sketchfab", "people", "free_male_fashion_hair_collection_02_lowpoly.glb")


def sketchfab_hair(body, arm, style, colour):
    """A hairstyle from the Sketchfab hair collection (Vincent Page, CC-BY; docs/DATA_SOURCES.md) fitted to this
    head: the style (and its scalp cap) comes off its bust, scaled so the bust's skull (its width and depth 6 cm
    under the crown) matches this one's, set just under the crown, pushed out wherever the scalp would show
    through, and skinned to the head bone (arm None: left as it is, for a still). body: the head it sits on (a
    whole body uses its "head" vertex group; a head alone, all of it)."""
    from mathutils.bvhtree import BVHTree
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(HAIRS))
    new = [o for o in bpy.data.objects if o not in before]
    num = style.replace("hair", "").lstrip("0")
    parts = [o for o in new if o.type == 'MESH' and o.name.split("_")[0] in (style, "hair%scap" % num, "hair%s" % num + "cap")]
    for o in new:                                          # bake every transform in (the busts sit in a grid)
        if o.type == 'MESH':
            o.data = o.data.copy()
            o.data.transform(o.matrix_world)
    hv = [v.co.copy() for o in parts for v in o.data.vertices]
    hc = sum(hv, Vector()) / len(hv)
    def centre(o):
        vs = [v.co for i, v in enumerate(o.data.vertices) if i % 50 == 0]
        return sum(vs, Vector()) / len(vs)
    bust = min((o for o in new if o.type == 'MESH' and not o.name.startswith("hair")), key=lambda o: (centre(o) - hc).xy.length)
    bv = [v.co for v in bust.data.vertices if (v.co - hc).xy.length < 0.2]

    def skull(vs):
        top = max(v.z for v in vs)
        ring = [v for v in vs if top - 0.07 < v.z < top - 0.05]
        xs, ys = [v.x for v in ring], [v.y for v in ring]
        return top, max(xs) - min(xs), max(ys) - min(ys), Vector(((max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2))
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    be = body.evaluated_get(dg)
    me = be.to_mesh()
    gi = body.vertex_groups["head"].index if "head" in body.vertex_groups else None
    heads = [be.matrix_world @ v.co for v in me.vertices
             if gi is None or any(g.group == gi and g.weight > 0.5 for g in body.data.vertices[v.index].groups)]
    t1, w1, d1, c1 = skull(heads)
    t0, w0, d0, c0 = skull(bv)
    sx, sy = w1 / w0, d1 / d0
    # height as the width (a deep skull made it stand tall); 1 cm down so the front comes to the hairline
    m = (Matrix.Translation(Vector((c1.x, c1.y, t1 - 0.01))) @ Matrix.Diagonal((sx, sy, min(sx, sy), 1.0))
         @ Matrix.Translation(-Vector((c0.x, c0.y, t0))))
    for o in parts:
        o.data.transform(m)
    # wherever the scalp would show through, out just past it
    tri = [tuple(p.vertices) for p in me.polygons]
    tree = BVHTree.FromPolygons([be.matrix_world @ v.co for v in me.vertices], tri)
    pushed = 0
    for o in parts:
        for v in o.data.vertices:
            loc, nrm, _, dist = tree.find_nearest(v.co, 0.08)
            if loc is not None and (v.co - loc).dot(nrm) < 0.004:
                v.co = loc + nrm * 0.004
                pushed += 1
    be.to_mesh_clear()
    for o in [o for o in new if o not in parts]:
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.object.select_all(action='DESELECT')
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1:
        bpy.ops.object.join()
    hair = bpy.context.view_layer.objects.active
    hair.name = hair.data.name = "Hair"
    hair.data.materials.clear()
    mat = bpy.data.materials.new("Hair")
    mat.use_nodes = True
    b = mat.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*colour, 1)
    b.inputs["Roughness"].default_value = 0.85                 # (the cards caught bright lights at grazing angles:
    if "Specular IOR Level" in b.inputs:                       # grey streaks; hair reads matte and dark)
        b.inputs["Specular IOR Level"].default_value = 0.12
    hair.data.materials.append(mat)
    for p in hair.data.polygons:                           # (the style and its cap came with a material each)
        p.material_index = 0
        p.use_smooth = True
    if arm is not None:                                    # (a still, like the grooming pictures, has no rig)
        vg = hair.vertex_groups.new(name="head")
        vg.add(range(len(hair.data.vertices)), 1.0, 'REPLACE')
        hair.parent = arm
        md = hair.modifiers.new("Armature", 'ARMATURE')
        md.object = arm
    print("CAST hair %s: skull x%.2f y%.2f, %d points pushed out of the scalp, %d tris" % (
        style, sx, sy, pushed, sum(len(p.vertices) - 2 for p in hair.data.polygons)), flush=True)
    return hair


# ---- the saree ----
SAREE_STYLES = ("kanchi", "buttas", "stripes", "temple", "cotton")
CROWD_WEAVES = False                                    # crowd_cast.py sets it: the crowd's sarees vary, the cast's don't
SAREE_STYLE_FORCE = None                                # (a weave chosen by name: tools/humans/women.py)
SAREE_V2 = False                                        # the saree worn as it is (tools/humans/women.py, on trial): real
                                                        # front pleats, a soft flare and folds, skin at the midriff, a
                                                        # lighter pallu
# body colour → a contrasting border, as Kanchipuram silks pair them
CONTRAST = {"red": (0.12, 0.42, 0.22), "green": (0.62, 0.08, 0.32), "blue": (0.75, 0.42, 0.06), "yellow": (0.55, 0.06, 0.2),
            "other": (0.5, 0.08, 0.12)}


def _hue_name(c):
    r, g, b = c[:3]
    if r > g * 1.3 and r > b * 1.3:
        return "red" if g < r * 0.7 else "yellow"
    if g >= r and g >= b:
        return "green"
    if b >= r and b >= g:
        return "blue"
    return "other"


def saree_material(colour, rng=None, style=None):
    """The cloth, as an image (procedural shaders don't survive the export to the game). The weave (style, else one
    chosen by rng) is one of what you see on a Coimbatore street:
        kanchi   silk in large contrasting checks, a wide border in the contrast colour edged in gold zari
        buttas   silk with small gold dots, a contrasting border edged in gold
        stripes  fine vertical stripes, a plain border
        temple   a border of 'temple' triangles (the korvai) in the contrast colour
        cotton   plain everyday cotton, a thin dark border, matte
    The borders run along both edges (v near 0 and 1); the pallu's end (u near 1) is richer."""
    import numpy as np
    import random as _r
    rng = rng or _r.Random(1)
    style = style or rng.choice(SAREE_STYLES)
    n = 1024
    yy, xx = np.mgrid[0:n, 0:n] / n                     # yy: v (0 at the top row of the array), xx: u
    col = np.array(colour[:3])
    con = np.array(CONTRAST[_hue_name(colour)])
    gold = np.array((0.85, 0.62, 0.16))
    img = (col[None, None, :] * (0.92 + 0.08 * np.sin(xx * n * 0.9))[:, :, None]).copy()   # the weave
    silk = style != "cotton"
    if style == "kanchi":                               # checks: the contrast threads crossing the body, fine gold lines
        ch = ((np.floor(xx * 26) + np.floor(yy * 26)) % 2 == 0)
        img[ch] = img[ch] * 0.85 + con * 0.15
        lines = ((xx * 26) % 1.0 < 0.035) | ((yy * 26) % 1.0 < 0.035)
        img[lines] = img[lines] * 0.4 + gold * 0.6
    elif style == "print":                              # (a kurti's printed cotton: small motifs all over, no border)
        off = (np.floor(yy * 30) % 2) * 0.5
        d = np.hypot(((xx * 30 + off) % 1.0) - 0.5, (yy * 30) % 1.0 - 0.5)
        img[d < 0.16] = con * 0.7 + 0.25
    elif style == "buttas":
        off = (np.floor(yy * 24) % 2) * 0.5
        d = np.hypot(((xx * 24 + off) % 1.0) - 0.5, (yy * 24) % 1.0 - 0.5)
        img[d < 0.13] = gold
    elif style == "stripes":
        st = (xx * 60) % 1.0 < 0.18
        img[st] = img[st] * 0.55 + con * 0.45
    elif style == "cotton":
        img = img * 0.92 + 0.04                         # (washed, a little faded)
    if style == "classic":                              # (the cast's: gold buttas, gold zari borders with dark lines)
        off = (np.floor(yy * 24) % 2) * 0.5
        d = np.hypot(((xx * 24 + off) % 1.0) - 0.5, (yy * 24) % 1.0 - 0.5)
        img[d < 0.13] = gold
    wide = {"kanchi": 0.12, "buttas": 0.085, "stripes": 0.05, "temple": 0.11, "cotton": 0.035, "classic": 0.085, "print": 0.0}[style]
    for lo, hi in ((0.0, wide), (1.0 - wide, 1.0)):     # the borders
        band = (yy >= lo) & (yy < hi)
        if style == "cotton":
            img[band] = col * 0.35
            continue
        if style == "classic":
            img[band] = gold
            img[band & (((yy - lo) * n).astype(int) % 14 < 3)] = gold * 0.6
            continue
        img[band] = con if style in ("kanchi", "temple", "buttas") else col * 0.6
        edge = band & ((np.abs(yy - (hi if lo == 0.0 else lo)) * n) < 10)
        img[edge] = gold                                # gold zari along the border's inner edge
        if style == "temple":                           # the korvai: a row of triangles pointing into the body
            tt = (xx * 40) % 1.0
            depth = (yy - lo) / (hi - lo) if lo == 0.0 else (hi - yy) / (hi - lo)
            tri = band & (depth > 0.35) & (np.abs(tt - 0.5) < (1.0 - depth) * 0.6)
            img[tri] = gold * 0.9
    end = (xx > 0.86) if style != "print" else (xx > 2.0)   # the pallu's end
    img[end] = img[end] * 0.45 + (gold * 0.55 if silk else con * 0.55)
    px = np.ones((n, n, 4), dtype=np.float32)
    px[:, :, :3] = np.clip(img[::-1], 0.0, 1.0)
    im = bpy.data.images.new("Saree_" + style, n, n)
    im.pixels.foreach_set(px.ravel())
    im.pack()
    m = bpy.data.materials.new("Saree " + ("Silk" if silk else "Cotton"))
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = 0.42 if silk else 0.85
    if "Sheen Weight" in b.inputs:
        b.inputs["Sheen Weight"].default_value = 0.5 if silk else 0.1
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = im
    nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
    print("CAST saree weave", style, flush=True)
    return m


def saree(h, arm, top, colour, rng):
    """The saree as it is worn: the skirt fitted round the hips and legs with the pleats fanned in front and the
    zari at the hem, skinned to the pelvis and thighs so it swings with her walk; the pallu draped as cloth from
    the waist across the chest, over the left shoulder and down the back."""
    import bmesh
    mat = saree_material(colour, rng, SAREE_STYLE_FORCE or (None if CROWD_WEAVES else "classic"))   # (the cast keep theirs)
    print("CAST saree groups:", [g.name for g in h.vertex_groups if g.name.startswith(("Delete", "Hide"))], [m.name + ":" + str(getattr(m, "vertex_group", "")) for m in h.modifiers], flush=True)
    if SAREE_V2:                                         # the midriff: skin between the blouse and the skirt (the body
        for vg in h.vertex_groups:                       # there was hidden under the shirt it's cut from: a hole)
            if vg.name.startswith("Delete."):
                mid = [v.index for v in h.data.vertices if 0.99 < (h.matrix_world @ v.co).z < 1.17]
                vg.remove(mid)
                print("CAST midriff: %d skin vertices shown again from %s" % (len(mid), vg.name), flush=True)
    bpy.context.view_layer.update()
    # the hips and legs as they are: the body mesh's own vertices (not MakeHuman's hidden helper shapes), below the
    # waist and inside the hands
    gi = h.vertex_groups.find("body")
    bv = []
    for v in h.data.vertices:
        if gi < 0 or any(g.group == gi for g in v.groups):
            w = h.matrix_world @ v.co
            if w.z < 1.08 and abs(w.x) < 0.27:
                bv.append(tuple(w))
    SP.BODY.update({"verts": bv, "obj": h, "top": None, "quality": False, "rng": rng})
    cy = SP.BODY["cy"] = sum(v[1] for v in SP.BODY["verts"]) / max(len(SP.BODY["verts"]), 1)
    prof = SP.fit_profile([1.04, 0.97, 0.88, 0.78, 0.66, 0.54, 0.42, 0.3, 0.18, 0.07, 0.03], flare=0.0, ease=0.016)
    segs = 168 if SAREE_V2 else 112
    ph1, ph2 = rng.uniform(0, math.tau), rng.uniform(0, math.tau)   # (each saree's own folds)
    front = 1.5 * math.pi                                # the body faces -Y
    z0, z1 = prof[-1][1], prof[0][1]
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    rings = []
    for rx, z, k in prof:
        hf = (z1 - z) / (z1 - z0)                        # 0 at the waist, 1 at the hem
        ring = []
        for i in range(segs):
            a = i / segs * math.tau
            r = rx
            d = (a - front + math.pi) % math.tau - math.pi
            zz = z
            if SAREE_V2:
                # the cloth falls a little wider to the hem; soft folds all round, deeper low down; the front
                # pleats: seven folds tucked tight at the waist, fanning open and standing proud toward the hem
                r *= 1.0 + 0.09 * hf ** 1.6
                r += hf * (0.007 * math.sin(a * 5 + ph1) + 0.004 * math.sin(a * 11 + ph2))
                if abs(d) < 0.46:
                    fan = (1.0 - abs(d) / 0.46) ** 0.6
                    w = (d / 0.46 * 3.5) % 1.0                # a triangle wave: seven pleats across the panel
                    tri = 1.0 - 2.0 * abs(w - 0.5)
                    r += (0.004 + 0.03 * hf) * fan * (tri - 0.5) * 2.0 + 0.014 * hf * fan
                if hf > 0.97:                                 # the hem not quite level
                    zz += 0.008 * math.sin(a * 3 + ph1)
            elif abs(d) < 0.6:                              # the pleats, deeper and wider towards the hem
                fan = (1.0 - abs(d) / 0.6) ** 0.5
                r += (0.004 + 0.02 * hf) * fan * (1 if i % 2 else -1)
            ring.append(bm.verts.new((math.cos(a) * r, cy + math.sin(a) * r * k, zz)))
        rings.append((ring, hf))
    for (r1, h1), (r2, h2) in zip(rings, rings[1:]):
        for i in range(segs):
            j = (i + 1) % segs
            f = bm.faces.new((r1[i], r2[i], r2[j], r1[j]))           # wound so the faces look outward
            for lp, (u, hv) in zip(f.loops, ((i, h1), (i, h2), (i + 1, h2), (i + 1, h1))):
                lp[uv].uv = (u / segs * 0.85, 0.04 + 0.86 * (1.0 - hv))     # the hem at the zari band (v ~ 0); short of the pallu end
    me = bpy.data.meshes.new("Saree")
    bm.to_mesh(me)
    bm.free()
    sk = bpy.data.objects.new("Saree", me)
    bpy.context.scene.collection.objects.link(sk)
    me.materials.append(mat)
    for pl in me.polygons:
        pl.use_smooth = True
    # skin it: the waist rides the pelvis, down to the knees each side follows its thigh, below the knees its shin
    # (mostly), blended across the middle. (Thighs alone carried the whole skirt: seated, the thighs go forward
    # and the skirt below the knees stuck straight out like a bell instead of falling with the shins.)
    left_x = arm.data.bones["thigh_l"].head_local.x
    sgn = 1.0 if left_x > 0 else -1.0
    hip_z = (arm.matrix_world @ arm.data.bones["thigh_l"].head_local).z
    knee_z = (arm.matrix_world @ arm.data.bones["calf_l"].head_local).z
    groups = {n: sk.vertex_groups.new(name=n) for n in ("pelvis", "thigh_l", "thigh_r", "calf_l", "calf_r")}
    for v in me.vertices:
        z = v.co.z
        pel = max(0.0, min(1.0, (z - (hip_z - 0.08)) / 0.1))           # the waist and hips: the pelvis
        shin = max(0.0, min(1.0, ((knee_z + 0.06) - z) / 0.18)) * 0.85  # below the knee: mostly the shin
        thigh = (1.0 - pel) * (1.0 - shin)
        calf = (1.0 - pel) * shin
        side = max(0.0, min(1.0, 0.5 + 1.4 * sgn * v.co.x / 0.2))
        groups["pelvis"].add([v.index], pel, 'REPLACE')
        groups["thigh_l"].add([v.index], thigh * side, 'REPLACE')
        groups["thigh_r"].add([v.index], thigh * (1.0 - side), 'REPLACE')
        groups["calf_l"].add([v.index], calf * side, 'REPLACE')
        groups["calf_r"].add([v.index], calf * (1.0 - side), 'REPLACE')
    sk.parent = arm
    am = sk.modifiers.new("Armature", 'ARMATURE')
    am.object = arm
    parts = [sk]
    # the pallu: the face work's cloth drape (quality.py), in the same silk
    try:
        import quality as Q
        pa = Q.drape_pallu(h, top, colour, rng)
        pa.data.materials.clear()
        pa.data.materials.append(mat)
        mw = pa.matrix_world.copy()
        pa.parent = arm
        pa.parent_type = 'BONE'
        pa.parent_bone = "spine_03"
        pa.matrix_world = mw
        parts.append(pa)
    except Exception as e:                               # noqa: BLE001
        print("CAST pallu skipped:", e, flush=True)
    return parts


# ---- the clips ----
def rest(arm):
    for pb in arm.pose.bones:
        pb.rotation_mode = 'QUATERNION'
        pb.rotation_quaternion = Quaternion()
        pb.location = Vector()
        pb.scale = Vector((1.0, 1.0, 1.0))             # (2026-11-27: poses are set by matrix; their rounding left a scale
                                                       #  that rest didn't clear, so one pose leaked into the next)
    bpy.context.view_layer.update()


def turn(arm, bone, axis, deg):
    """Turn a bone about a world axis (the character faces -Y, its left is +X)."""
    if bone in arm.pose.bones:
        SP.rotate_bone(arm, bone, axis, math.radians(deg))


def lower(arm, bone, dz):
    pb = arm.pose.bones.get(bone)
    if pb is None:
        return
    m = arm.matrix_world @ pb.matrix
    m.translation.z += dz
    pb.matrix = arm.matrix_world.inverted() @ m
    bpy.context.view_layer.update()


def arms_down(arm):
    """The game rig rests in an A-pose (arms ~45° down): the neutral standing pose every clip starts from (relax)."""
    relax(arm)


def key_all(arm, frame):
    for pb in arm.pose.bones:
        pb.keyframe_insert("rotation_quaternion", frame=frame)
        pb.keyframe_insert("location", frame=frame)


def clip(arm, name, frames):
    """frames: [(frame, fn(arm))]: each pose built from the rest pose, keyed, pushed to its own NLA track."""
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    arm.animation_data_create()
    for tr in arm.animation_data.nla_tracks:          # the clips made before this one must not shape its pose
        tr.mute = True
    for f, fn in frames:
        # (2026-11-27) each pose built with no action on the armature, then keyed: with the clip's action assigned,
        # every update while posing re-applied the keys already made at the scene's frame, so a pose depended on what
        # had run before it (forearms twisted up to 160° in the air clips: docs/HUMANS_AUDIT_2026-11-27.md)
        arm.animation_data.action = None
        rest(arm)
        arms_down(arm)
        fn(arm)
        bpy.context.view_layer.update()
        vals = [(pb, pb.rotation_quaternion.copy(), pb.location.copy()) for pb in arm.pose.bones]
        arm.animation_data.action = act
        for pb, q, loc in vals:
            pb.rotation_quaternion = q
            pb.location = loc
        key_all(arm, f)
    arm.animation_data.action = None
    tr = arm.animation_data.nla_tracks.new()
    tr.name = name
    tr.strips.new(name, int(frames[0][0]), act)


def _leg_to(a, side, ankle, ball, pole, tip=None):
    """A leg's ankle to `ankle` (two-bone IK, the knee toward `pole`), the foot laid so its ball is at `ball`; with
    `tip` (where the toe tip should be) the foot also rolled about the ankle-ball line to bring the toes there (aiming
    by the ball alone leaves that roll to chance: with the shin steep, in a crouch, the shoe twisted and the toes went
    into the ground)."""
    hip = head_of(a, "thigh_" + side)
    kn0, an0 = head_of(a, "calf_" + side), head_of(a, "foot_" + side)
    knee = two_bone(hip, ankle, (kn0 - hip).length, (an0 - kn0).length, pole)
    aim(a, "thigh_" + side, lambda: head_of(a, "calf_" + side), knee)
    aim(a, "calf_" + side, lambda: head_of(a, "foot_" + side), ankle)
    if "ball_" + side in a.pose.bones:
        aim(a, "foot_" + side, lambda: head_of(a, "ball_" + side), ball)
        if tip is not None:
            A, B = head_of(a, "foot_" + side), head_of(a, "ball_" + side)
            ax = (B - A).normalized()
            now = tail_of(a, "ball_" + side) - B
            want = Vector(tip) - B
            now -= ax * now.dot(ax)
            want -= ax * want.dot(ax)
            if now.length > 1e-4 and want.length > 1e-4:
                ang = now.normalized().angle(want.normalized())
                if now.cross(want).dot(ax) < 0.0:
                    ang = -ang
                qturn(a, "foot_" + side, Quaternion(ax, ang))


def idle(a, k, b=0.0):
    """Standing at ease, as a man waits on a street: k is where his weight is (-1 the right leg, +1 the left, between
    as it shifts), b his breath (-1 out .. +1 in). The feet are PLANTED (they don't slide as the weight moves): about
    26 cm apart under him, toes turned ~9° out, the easy foot a few cm ahead; the hips go over the standing leg and drop
    on the easy side, and each leg reaches its own foot (two-bone IK, the knee forward): the standing leg nearly
    straight, never locked, the easy knee bent by the hip's drop; the chest balances back over the hips; breathing
    lifts the chest and the shoulders; the arms hang in by the body, elbows soft; a small look about."""
    w_l = 0.5 + 0.5 * k                                    # how much of him is on the left leg
    feet = {}
    for side, sg in (("l", 1.0), ("r", -1.0)):            # where his feet are as he stands made (before anything moves)
        feet[side] = (head_of(a, "foot_" + side), head_of(a, "ball_" + side) if "ball_" + side in a.pose.bones else None)
    cx = (feet["l"][0].x + feet["r"][0].x) * 0.5
    cy = (feet["l"][0].y + feet["r"][0].y) * 0.5
    pb = a.pose.bones.get("pelvis")
    if pb is not None:                                     # the hips over the standing foot, and down with soft knees
        m = a.matrix_world @ pb.matrix
        m.translation.x += 0.035 * k
        m.translation.z -= 0.02
        pb.matrix = a.matrix_world.inverted() @ m
        bpy.context.view_layer.update()
    turn(a, "pelvis", 'Y', -4.0 * k)                       # the easy side's hip drops
    for side, sg, w in (("l", 1.0, w_l), ("r", -1.0, 1.0 - w_l)):
        ease = 1.0 - w                                     # 1: this is the easy leg
        f0, ball0 = feet[side]
        ankle = Vector((cx + sg * 0.13, cy - 0.06 * ease, f0.z + 0.004 * ease))   # (the easy heel just lighter)
        toe_out = math.radians(8.0 + 4.0 * ease)
        if ball0 is not None:
            L = Vector((ball0.x - f0.x, ball0.y - f0.y, 0.0)).length
            ball = ankle + Vector((sg * math.sin(toe_out) * L, -math.cos(toe_out) * L, ball0.z - f0.z))
        else:
            ball = ankle + Vector((0.0, -0.1, -0.06))
        _leg_to(a, side, ankle, ball, Vector((sg * 0.15, -1.0, 0.0)))   # (the knee forward, a little out)
    turn(a, "spine_01", 'X', -3.5)                         # standing tall: the head over the hips (the made body's
                                                           #  rest pose has him 4 deg forward; the user: "make him straight")
    turn(a, "spine_01", 'Y', 2.6 * k)                      # the chest balancing back over
    turn(a, "spine_02", 'Y', 1.4 * k)
    turn(a, "spine_02", 'X', -1.4 * b)                     # breathing: the chest lifts
    turn(a, "spine_03", 'X', -0.6 * b)
    for side, sg in (("l", 1.0), ("r", -1.0)):
        turn(a, "clavicle_" + side, 'Y', -sg * 0.8 * b)    # the shoulders rise a little with it
        turn(a, "upperarm_" + side, 'Y', sg * 5.0)         # the arms in by the body, not held off it
        turn(a, "lowerarm_" + side, 'X', -9.0)             # elbows soft, the arms hanging loose
        turn(a, "hand_" + side, 'X', -4.0)
    turn(a, "neck_01", 'Y', -0.8 * k)
    turn(a, "head", 'Z', 2.5 * k)


def idle_pocket(a, k, b=0.0):
    """Standing the same way with the right hand in the right trouser pocket (the left hangs relaxed as in idle): the
    wrist at the pocket's mouth (at the hip joint's height, on the front of the thigh, under the shirt's hem), the
    fingers down into the pocket (inside the trousers, hidden), the thumb left out over the edge; the elbow bent and a
    little back; the right shoulder a touch lower, the chest balancing it."""
    idle(a, k, b)
    turn(a, "clavicle_r", 'Y', 2.5)                       # the right shoulder eased down
    turn(a, "spine_02", 'Y', -1.0)
    top = head_of(a, "thigh_r")
    mouth = top + Vector((-0.06, -0.035, 0.02))            # (the pocket's opening: front-side of the thigh, by the hip)
    wrist = mouth + Vector((0.0, 0.0, 0.02))
    sh = head_of(a, "upperarm_r")
    el0, wr0 = head_of(a, "lowerarm_r"), head_of(a, "hand_r")
    elbow = two_bone(sh, wrist, (el0 - sh).length, (wr0 - el0).length, Vector((-0.7, 0.7, -0.2)))
    aim(a, "upperarm_r", lambda: head_of(a, "lowerarm_r"), elbow)
    aim(a, "lowerarm_r", lambda: head_of(a, "hand_r"), wrist)
    if "middle_01_r" in a.pose.bones:
        aim(a, "hand_r", lambda: head_of(a, "middle_01_r"), mouth + Vector((0.015, 0.03, -0.12)))   # the fingers down in


def talk(a, k):                     # the right hand comes up and moves with the words, the head nods
    turn(a, "upperarm_r", 'X', -22)
    turn(a, "lowerarm_r", 'X', -45 - 15 * k)
    turn(a, "hand_r", 'Z', 10 * k)
    turn(a, "head", 'X', 3 * k)
    turn(a, "spine_02", 'X', -1.0 * k)


# A walk as people walk (sagittal joint angles over the gait cycle, after the clinical gait curves: Perry & Burnfield,
# Gait Analysis), in degrees, at % of the cycle from this leg's heel strike: the hip flexes ~25° to meet the ground
# and extends only ~10° behind; the knee gives ~15° as the weight lands, straightens through mid-stance, then folds
# to ~60° just after toe-off and swings straight again for the next heel strike; the ankle drops the forefoot after
# heel strike, rolls over the foot, pushes off ~15° pointed, and lifts the toes clear through the swing.
# (2026-11-16: a longer stride, ~1.4 m a cycle at 1.4 m/s, as a man walks, not 1.18 m in quick short steps; the
#  knee folding further through the swing, ~64°, so the foot clears the ground instead of skimming it)
GAIT_HIP = [(0.0, 31.0), (0.1, 26.0), (0.3, 5.0), (0.5, -21.0), (0.6, -14.0), (0.75, 15.0), (0.87, 32.0)]
GAIT_KNEE = [(0.0, 4.0), (0.12, 18.0), (0.25, 10.0), (0.4, 5.0), (0.55, 33.0), (0.67, 60.0), (0.74, 64.0), (0.82, 46.0),
             (0.9, 18.0), (0.97, 4.0)]
# The toes (the ball joint): flat through the stance, bending up as the heel rises and he rolls off them (~30° at
# toe-off), straight again through the swing.
GAIT_TOE = [(0.0, 0.0), (0.38, 0.0), (0.48, 12.0), (0.57, 28.0), (0.63, 12.0), (0.7, 0.0), (0.85, 0.0)]
GAIT_ANKLE = [(0.0, 0.0), (0.07, -6.0), (0.3, 5.0), (0.45, 9.0), (0.55, 0.0), (0.62, -15.0), (0.72, -4.0),
              (0.85, 2.0)]


def gait(curve, g):
    """A periodic curve (keys over [0, 1)) at g, smooth through its keys (Catmull-Rom)."""
    g %= 1.0
    n = len(curve)
    i = max(k for k in range(n) if curve[k][0] <= g)
    p = [curve[(i + d) % n] for d in (-1, 0, 1, 2)]
    t0, t1 = p[1][0], p[2][0] + (1.0 if i + 1 >= n else 0.0)
    u = (g - t0) / (t1 - t0)
    v0, v1, v2, v3 = (q[1] for q in p)
    return 0.5 * ((2 * v1) + (-v0 + v2) * u + (2 * v0 - 5 * v1 + 4 * v2 - v3) * u * u + (-v0 + 3 * v1 - 3 * v2 + v3) * u ** 3)


STRIDE = {"saree": 0.72, "veshti": 0.85}              # in a saree or a veshti the steps are shorter
stride = 1.0                                           # (this character's: set from its outfit before its clips)
# The gait's size, for the speeds between (the Loco clips): legs (the hip's swing; the knee follows at the root),
# arms (the swing) and lean (degrees more from the waist). 1, 1, 0: the Walk and the Run as they are.
AMP_LEG, AMP_ARM, LEAN = 1.0, 1.0, 0.0
# The game rig stands with its legs splayed (the rest pose: hips 23 cm apart, ankles 42 cm). Walking or running from
# it, the feet went 41–52 cm apart: a wide-legged gait. Each thigh is first brought in under the hip (about the axis
# he faces along) so the ankles land ~17 cm apart, on two nearly parallel tracks, the foot turned back flat; the
# swing then goes forward and back, along his way. (Idle places its feet its own way: 26 cm apart, standing.)
ADDUCT = 8.0


def legs_under(a):
    for side, sg in (("l", 1.0), ("r", -1.0)):
        turn(a, "thigh_" + side, 'Y', sg * ADDUCT)
        turn(a, "foot_" + side, 'Y', -sg * ADDUCT)


def walk_phase(a, t):
    """One moment of the walk cycle, t in [0, 1): the left heel strikes at t = 0.25, the right at 0.75 (a 1 s cycle,
    ~1.5 m/s). The legs follow the gait curves; the pelvis is lowest as both feet are down and rides up over the
    standing leg, shifts a little over it, turns with the leg that swings forward and dips on the swinging side; the
    chest turns against the pelvis, the body leans a touch forward; the arms swing against the legs (a little behind
    them, ~16° forward and ~12° back from the shoulder, the forearm trailing a moment behind and bending to ~30° as
    the arm comes forward, the wrist loose; not held stiff at the sides); the head stays level and steady. The foot he stands on stays
    on the ground (_plant): the hips rise over it and fall as the weight passes to the other."""
    w = 2.0 * math.pi * t
    if FOOT_PATH:
        _foot_geom(a)
    rest_feet = _feet_now(a)                               # (standing: where his heels and toes meet the ground)
    legs_under(a)                                          # (the legs under him, not splayed)
    for side, g in (("l", t - 0.25), ("r", t - 0.75)):
        if FOOT_PATH:
            break
        turn(a, "thigh_" + side, 'X', -gait(GAIT_HIP, g) * stride * AMP_LEG)
        turn(a, "calf_" + side, 'X', gait(GAIT_KNEE, g) * (0.4 + 0.6 * stride) * math.sqrt(AMP_LEG))
        turn(a, "foot_" + side, 'X', gait(GAIT_ANKLE, g) * math.sqrt(AMP_LEG))
        if "ball_" + side in a.pose.bones:
            turn(a, "ball_" + side, 'X', gait(GAIT_TOE, g) * math.sqrt(AMP_LEG))
    pb = a.pose.bones.get("pelvis")
    if pb is not None:                                     # over the standing foot: left (+X) at t = 0.5
        m = a.matrix_world @ pb.matrix
        m.translation.x += 0.024 * math.sin(2.0 * math.pi * (t - 0.25))   # (2026-12-21: 1.4 cm read as stiff from
                                                                           #  behind, the user "robotic": a real ~2-2.5)
        pb.matrix = a.matrix_world.inverted() @ m
        bpy.context.view_layer.update()
    if not FOOT_PATH:
        lower(a, "pelvis", -0.02 * AMP_LEG * (0.5 + 0.5 * math.cos(4.0 * math.pi * (t - 0.25))))   # down as each heel lands
    turn(a, "pelvis", 'Z', 4.0 * AMP_LEG * math.sin(w))                  # the hips turning with the swinging leg
    for side in ("l", "r"):                                # (the legs pointing on along his way, not turned out with
        turn(a, "thigh_" + side, 'Z', -3.2 * AMP_LEG * math.sin(w))    #  the hips: the feet on their own tracks)
    turn(a, "pelvis", 'Y', 3.5 * math.sin(2.0 * math.pi * (t - 0.25)))   # and dipping on the swinging side
    for side in ("l", "r"):                                # (the legs not tipped with it: each hip takes up the dip,
        turn(a, "thigh_" + side, 'Y', -3.5 * math.sin(2.0 * math.pi * (t - 0.25)))   # the feet on their own tracks)
    turn(a, "spine_01", 'X', -3.0 + LEAN)                                 # upright, the chest up (2026-12-20: 4 deg
                                                                          #  read as a stoop, the user "leaning more front";
                                                                          #  then "make him straight": head over the hips)
    turn(a, "spine_03", 'Z', -10.0 * AMP_ARM * math.sin(w))              # the chest turning against the hips
    turn(a, "spine_03", 'Y', -1.2 * math.sin(2.0 * math.pi * (t - 0.25)))   # (and balancing the dip)
    for side, sg in (("l", 1.0), ("r", -1.0)):
        s = sg * math.sin(2.0 * math.pi * (t - 0.05))     # +1: this arm furthest back
        sl = sg * math.sin(2.0 * math.pi * (t - 0.13))    # (the forearm a moment behind: it follows the upper arm)
        # from the shoulder, loose: ~20° forward, ~16° back; the elbow only soft, a little more as it comes forward;
        # the hand passing the hip, not crossing in front of him
        # (2026-12-21, the user: "stiff, robotic": the arms hung by his sides, hardly moving from behind; now a fuller,
        #  looser swing, a hand's width off the body, the elbow softer)
        turn(a, "upperarm_" + side, 'X', (27.0 * max(0.0, s) - 27.0 * max(0.0, -s)) * AMP_ARM)
        turn(a, "upperarm_" + side, 'Y', sg * 6.0)                            # (held a little off the body)
        turn(a, "lowerarm_" + side, 'X', -(13.0 + 24.0 * AMP_ARM * max(0.0, -sl)))
        turn(a, "hand_" + side, 'X', 9.0 * sl)                                # the wrist loose, trailing the swing
        turn(a, "clavicle_" + side, 'X', 5.0 * s)                             # the shoulder rolling with the arm
    turn(a, "neck_01", 'Z', 3.0 * math.sin(w))                               # the head keeps looking where he goes
    turn(a, "neck_01", 'X', -3.5 - 0.5 * LEAN)
    if FOOT_PATH:
        legs_path(a, t)                                    # each foot on its path over the ground, the hips to suit
        return
    _plant(a, rest_feet)                                   # the foot he stands on on the ground: the hips rise and fall


def _feet_now(a):
    """Heights of his heels (the ankle), the balls of his feet and his toe tips, now."""
    bpy.context.view_layer.update()
    out = {}
    for s in ("l", "r"):
        out["heel_" + s] = head_of(a, "foot_" + s).z
        if "ball_" + s in a.pose.bones:
            b = a.pose.bones["ball_" + s]
            out["ball_" + s] = (a.matrix_world @ b.head).z
            out["toe_" + s] = (a.matrix_world @ b.tail).z
    return out


def _plant(a, rest_feet, only=None, lift_only=False):
    """The hips up or down so that the lowest of his heels, the balls of his feet and his toes is where it is when
    he stands (on the ground: not floating over it as the leg swings round the hip, not into it as he rolls onto his
    toes). The rise and fall of the hips through a step comes out of this, as in a real walk (the body vaulting
    over the standing leg). only: the side whose foot is down (a run: the other may be in the air); lift_only: just
    out of the ground (in a run's flight both feet are off it)."""
    now = _feet_now(a)
    gaps = [now[k] - rest_feet[k] for k in now if k in rest_feet and (only is None or k.endswith("_" + only))]
    if not gaps:
        return
    lo = min(gaps)
    if lift_only and lo > 0.0:
        return
    lower(a, "pelvis", -lo)


# ---- the legs on a path over the ground (2026-11-27, docs/HUMANS_AUDIT_2026-11-27.md) ----
# The joint-angle curves above move the foot that's on the ground at an uneven speed under him: the clip's stance
# foot slid back and forth against the ground (the toe dragged ~25 cm back as he pushed off), which no stride number
# in gait.gd can match. Here each foot's path is laid out over the ground instead and the leg reaches it (two-bone
# IK, the knee forward): while a foot is down its point of contact moves back under him at exactly the speed he
# goes (a cycle covers S metres: it is still on the ground), rolling as a foot does: onto the heel (toes up), flat,
# then up onto the ball (the heel rising, the toes kept flat on the ground) to push off; then it swings forward on a
# smooth curve (lifting clear, the toes up for the next heel strike) to land where the next stance begins. The hips
# come down only as far as the legs need to reach (the body vaulting over the standing leg, as the old _plant did),
# a little more in a run (the knee giving as he lands), and fly between steps in a run.
FOOT_PATH = True
LOCO_NOW = "LocoWalk"                                  # (which clip is being made: its path below)
#            S m a cycle, β stance, y_off (+ behind), φ heel strike °, φ toe-off °, g1 flat from, g2 heel off,
#            clearance m, hips' extra drop m, run: knee give, flight apex m
PATHS = {
    "LocoSlow": dict(S=1.12, beta=0.65, yoff=0.11, phs=7.0, pto=-36.0, g1=0.10, g2=0.32, clr=0.05, base=0.0, bob=0.04, reach=0.993),
    "LocoWalk": dict(S=1.45, beta=0.62, yoff=0.15, phs=10.0, pto=-45.0, g1=0.09, g2=0.28, clr=0.065, base=0.0, bob=0.05, reach=0.993),
    "LocoFast": dict(S=1.80, beta=0.59, yoff=0.17, phs=12.0, pto=-55.0, g1=0.08, g2=0.22, clr=0.075, base=0.0, bob=0.055, reach=0.993),
    "LocoJog": dict(S=2.62, beta=0.34, yoff=0.14, phs=4.0, pto=-40.0, g1=0.06, g2=0.12, clr=0.30, base=0.02,
                    comp=0.12, apex=0.035, run=True),
    "LocoSprint": dict(S=3.63, beta=0.28, yoff=0.17, phs=-6.0, pto=-45.0, g1=0.05, g2=0.08, clr=0.42, base=0.03,
                       comp=0.13, apex=0.045, run=True),
}
# (2026-12-20, the user: "knee bending is not good", "not satisfied with his walk": the walks re-set. The feet sat too
#  far ahead of the hips (the front ankle 0.42 m ahead at heel strike, a real one ~0.30), so the hips had to come 12 cm
#  down to reach it and stayed 8 cm down all through (bob 0.04 + base): the standing knee bent 38-52 deg, a crouched,
#  sneaking walk. Now: the feet further back under him (yoff), the heel up sooner and further at push-off (g2, pto),
#  no fixed drop (base 0), the hips rising and falling ~4.6 cm, the leg allowed nearly straight (reach): the standing
#  knee 12-25 deg, the swinging one up to ~50 deg, as a real walk.)
PATHS["Walk"], PATHS["Run"] = PATHS["LocoWalk"], PATHS["LocoJog"]
TRACK = 0.085                                          # each foot's line out from the middle (ankles ~17 cm apart)
TOE_OUT = 6.0                                          # degrees the toes point out
TOE_MAX = 25.0                                         # the most a shoe bends at the ball (more stretched it to a point)


def _ss(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3.0 - 2.0 * x)


def _foot_geom(a):
    """His foot as it stands (the rest pose): the ankle, the ball joint, the toe tip, the heel's contact (just behind
    and under the ankle), and the legs' lengths. Read once: the rest pose is the same for every frame."""
    g = getattr(_foot_geom, "cache", None)
    if g is not None and g["arm"] == a.name:
        return g
    out = {"arm": a.name}
    bn = a.data.bones
    mw = a.matrix_world
    for sd in ("l", "r"):
        an, ba = mw @ bn["foot_" + sd].head_local, mw @ bn["ball_" + sd].head_local
        tip = mw @ bn["ball_" + sd].tail_local
        hip, kn = mw @ bn["thigh_" + sd].head_local, mw @ bn["calf_" + sd].head_local
        out[sd] = dict(A=an.copy(), B=ba.copy(), T=tip.copy(), H=Vector((an.x, an.y + 0.045, ba.z - 0.012)),
                       L=(kn - hip).length + (an - kn).length)
    _foot_geom.cache = out
    return out


def _rot(phi):                                         # toes up by phi degrees (he faces -Y; X is his left)
    return Matrix.Rotation(-math.radians(phi), 3, 'X')


def _stance_foot(P, sd, sg, g):
    """The foot at stance phase g (0 heel strike .. beta toe-off) in the body's frame: (ankle, ball, tip, pitch, toe)."""
    G = _foot_geom.cache[sd]
    yref = P["yoff"] + P["S"] * (g - P["beta"] / 2.0)
    shift = Vector((sg * P.get("track", TRACK) - G["A"].x, yref, 0.0))
    out = Matrix.Rotation(sg * math.radians(P.get("toe_out", TOE_OUT)), 3, 'Z')     # (the toes a little out, about the ankle)
    A = G["A"] + shift
    B = A + out @ (G["B"] - G["A"])
    T = A + out @ (G["T"] - G["A"])
    H = A + out @ (G["H"] - G["A"])
    if g < P["g1"]:                                    # on the heel, the toes coming down
        phi = P["phs"] * (1.0 - _ss(g / P["g1"]))
        piv = H if phi >= 0.0 else B
    elif g < P["g2"]:
        phi, piv = 0.0, A
    else:                                              # up onto the ball: the heel rising, the toes flat
        phi = P["pto"] * _ss((g - P["g2"]) / max(P["beta"] - P["g2"], 1e-3))
        piv = B
    R = _rot(phi)
    A2, B2, T2 = piv + R @ (A - piv), piv + R @ (B - piv), piv + R @ (T - piv)
    toe = min(-phi, TOE_MAX) if (phi < 0.0 and piv is B) else 0.0
    if toe:                                            # the toes flat on the ground as far as a shoe bends; past
        T2 = T.copy()                                  # that the foot rolls on over the toe tip (it stays put)
        B2 = T + _rot(phi + toe) @ (B - T)
        A2 = B2 + R @ (A - B)
    return A2, B2, T2, phi, toe


def _foot_at(P, sd, sg, g):
    """The foot at gait phase g in [0, 1) (0: this foot's heel strike)."""
    g %= 1.0
    if g < P["beta"]:
        return _stance_foot(P, sd, sg, g)
    T = 1.0 - P["beta"]
    u = (g - P["beta"]) / T
    A0, B0, T0, p0, t0 = _stance_foot(P, sd, sg, P["beta"])
    A1, B1, T1, p1, t1 = _stance_foot(P, sd, sg, 0.0)
    v = P["S"] * T                                     # (it leaves and lands still on the ground: moving back under
    h00, h10, h01, h11 = 2*u**3 - 3*u*u + 1, u**3 - 2*u*u + u, -2*u**3 + 3*u*u, u**3 - u*u   # him as he goes)
    y = h00 * A0.y + h10 * v + h01 * A1.y + h11 * v
    x = A0.x + (A1.x - A0.x) * _ss(u)
    z = A0.z + (A1.z - A0.z) * _ss(u) + P["clr"] * math.sin(math.pi * u ** (0.5 if P.get("run") else 0.7))
    phi = p0 * (1.0 - _ss(u / 0.55)) + p1 * _ss((u - 0.4) / 0.6)
    toe = t0 * (1.0 - _ss(u / 0.3))
    G = _foot_geom.cache[sd]
    out = Matrix.Rotation(sg * math.radians(P.get("toe_out", TOE_OUT)), 3, 'Z')
    A = Vector((x, y, z))
    R = _rot(phi)
    B = A + R @ (out @ (G["B"] - G["A"]))
    Tp = B + _rot(phi + toe) @ (out @ (G["T"] - G["B"]))
    lo = min(B.z - G["B"].z, Tp.z - G["T"].z)          # (the toes clear of the ground through the swing)
    if 0.05 < u < 0.95 and lo < 0.012:
        d = Vector((0.0, 0.0, 0.012 - lo))
        A, B, Tp = A + d, B + d, Tp + d
    return A, B, Tp, phi, toe


def _hip_drop(a, P, feet, t, strikes):
    """How far the hips must come down (m) for both legs to reach their feet, as the legs are now over them."""
    G = _foot_geom.cache
    need = 0.0
    for sd, sg in (("l", 1.0), ("r", -1.0)):
        hip = head_of(a, "thigh_" + sd)
        A = feet[sd][0]
        g = (t - strikes[sd]) % 1.0
        k = P.get("reach", 0.985)
        if P.get("run") and g < P["beta"]:             # the knee gives as he lands and straightens to push off
            k -= P["comp"] * math.sin(math.pi * g / P["beta"])
        flat = (Vector((hip.x, hip.y, 0.0)) - Vector((A.x, A.y, 0.0))).length
        reach = k * G[sd]["L"]
        if flat < reach:
            need = max(need, hip.z - A.z - math.sqrt(reach * reach - flat * flat))
        else:
            need = max(need, hip.z - A.z)
    return need


def legs_path(a, t, kind="walk"):
    """The legs for this moment t of the cycle (left heel down at 0.25, right at 0.75), the hips lowered to suit; the
    pelvis's turn and tilt already made by the caller. kind: "walk" or "run" (the path of LOCO_NOW if it is one)."""
    P = PATHS.get(LOCO_NOW, PATHS["LocoWalk"])
    if bool(P.get("run")) != (kind == "run"):
        P = PATHS["Run" if kind == "run" else "Walk"]
    _foot_geom(a)
    strikes = {"l": 0.25, "r": 0.75}
    feet = {sd: _foot_at(P, sd, sg, t - strikes[sd]) for sd, sg in (("l", 1.0), ("r", -1.0))}
    bpy.context.view_layer.update()
    drop = _hip_drop(a, P, feet, t, strikes)
    if not P.get("run"):                               # the hips rise and fall ~4 cm in a walk, no more: at the
        heel = max(_hip_drop(a, P, {sd: _foot_at(P, sd, sg, ts - strikes[sd]) for sd, sg in (("l", 1.0), ("r", -1.0))},
                             ts, strikes) for ts in (0.25, 0.75))   # heel strike they're lowest (both feet down
        drop = max(drop, heel - P.get("bob", 0.04))    # and far apart); between, the knee stays soft, not straight
    drop += P["base"]
    if P.get("run"):                                   # between steps both feet are off: he flies, highest midway
        down = [sd for sd in strikes if (t - strikes[sd]) % 1.0 < P["beta"]]
        if not down:
            gl = (t - strikes["l"]) % 1.0
            gr = (t - strikes["r"]) % 1.0
            off_sd, on_sd = ("l", "r") if (gl - P["beta"]) % 1.0 < (gr - P["beta"]) % 1.0 else ("r", "l")
            t_off = strikes[off_sd] + P["beta"]          # the last foot left the ground then; the next lands then
            t_on = strikes[on_sd]
            span = (t_on - t_off) % 1.0
            s = ((t - t_off) % 1.0) / max(span, 1e-3)
            d0 = _hip_drop(a, P, {sd: _foot_at(P, sd, sg, t_off - strikes[sd]) for sd, sg in (("l", 1.0), ("r", -1.0))},
                           t_off - 1e-4, strikes)
            d1 = _hip_drop(a, P, {sd: _foot_at(P, sd, sg, t_on - strikes[sd]) for sd, sg in (("l", 1.0), ("r", -1.0))},
                           t_on, strikes)
            drop = d0 + (d1 - d0) * s - 4.0 * P["apex"] * s * (1.0 - s)
    lower(a, "pelvis", -drop)
    for sd, sg in (("l", 1.0), ("r", -1.0)):
        A, B, Tp, phi, toe = feet[sd]
        _leg_to(a, sd, A, B, Vector((sg * 0.12, -1.0, 0.0)), Tp if P.get("roll") else None)
        if toe and "ball_" + sd in a.pose.bones:       # (bent up: about +X a forward bone turns down)
            turn(a, "ball_" + sd, 'X', -toe)
    return drop


# A run (a jog, ~3.9 m/s) on the clinical running curves (Novacheck, The biomechanics of running), at % of the
# cycle from this leg's foot strike: the foot is down only ~38% of it, then both feet are off the ground. The hip
# meets the ground flexed ~30°, extends ~10° behind at toe-off and swings through to ~45°; the knee gives ~40° as the
# weight lands, straightens to push off and folds to ~100° as the leg swings through; the ankle flexes over the foot
# and pushes off ~20° pointed.
RUN_HIP = [(0.0, 32.0), (0.2, 6.0), (0.38, -26.0), (0.5, -12.0), (0.65, 28.0), (0.82, 48.0), (0.95, 40.0)]
RUN_KNEE = [(0.0, 18.0), (0.17, 40.0), (0.38, 16.0), (0.55, 75.0), (0.7, 100.0), (0.85, 55.0), (0.96, 20.0)]
RUN_ANKLE = [(0.0, 4.0), (0.2, 18.0), (0.4, -20.0), (0.55, -8.0), (0.7, 5.0), (0.9, 6.0)]


def run_phase(a, t):
    """One moment of the run cycle, t in [0, 1) (two strides in 16 frames, ~3.9 m/s): the left foot strikes at
    t = 0.25, the right at 0.75. The legs follow the running curves; the body leans into it from the ankles, the
    pelvis drops as each foot takes the weight and lifts off between steps, turns with the leg swinging through;
    the chest counter-turns; the arms bent near 90° pump against the legs, driving back from the elbow (the hands
    come forward only to the ribs, the forward one bent more), hands loosely closed;
    the head stays steady, looking ahead."""
    w = 2.0 * math.pi * t
    if FOOT_PATH:
        _foot_geom(a)
    rest_feet = _feet_now(a)
    legs_under(a)
    for side, g in (("l", t - 0.25), ("r", t - 0.75)):
        if FOOT_PATH:
            break
        turn(a, "thigh_" + side, 'X', -gait(RUN_HIP, g) * stride * AMP_LEG)
        turn(a, "calf_" + side, 'X', gait(RUN_KNEE, g) * min(AMP_LEG, 1.2))
        turn(a, "foot_" + side, 'X', gait(RUN_ANKLE, g))
    if not FOOT_PATH:
        lower(a, "pelvis", -0.03 - 0.03 * math.cos(4.0 * math.pi * (t - 0.42)))   # low at mid-stance, up in the air
    turn(a, "spine_01", 'X', 2.5 + LEAN)                                  # into the run, but upright (the user: straight)
    turn(a, "neck_01", 'X', -6.0)
    turn(a, "pelvis", 'Z', 6.0 * math.sin(w))
    for side in ("l", "r"):                                # (the legs on along his way, not turned out with the hips)
        turn(a, "thigh_" + side, 'Z', -4.5 * math.sin(w))
    turn(a, "spine_03", 'Z', -9.0 * math.sin(w))
    for side, sg in (("l", 1.0), ("r", -1.0)):
        s = sg * math.sin(2.0 * math.pi * (t - 0.04))     # +1: this arm furthest back
        turn(a, "upperarm_" + side, 'X', 28.0 * AMP_ARM * s + 4.0)    # forward and back past the hip, the elbow driving
        turn(a, "upperarm_" + side, 'Y', sg * 5.0)                     # (a little out from the ribs)
        turn(a, "lowerarm_" + side, 'X', -(72.0 - 12.0 * s))           # bent ~75°: the hands come to the waist, not the chest
        hand_pose(a, side, "run")                                 # hands loosely closed (over the relaxed hand)
    turn(a, "neck_01", 'Z', 2.5 * math.sin(w))
    if FOOT_PATH:
        legs_path(a, t, "run")
        return
    down = [s for s, g in (("l", t - 0.25), ("r", t - 0.75)) if 0.02 < (g % 1.0) < 0.34]
    if down:                                               # a foot down: on the ground (it takes his weight)
        _plant(a, rest_feet, down[0])
    else:                                                  # in the air between steps: only never into the ground
        _plant(a, rest_feet, lift_only=True)


def _ankles(a):
    bpy.context.view_layer.update()
    return min(head_of(a, "foot_l").z, head_of(a, "foot_r").z)


def crouch(a, t=None, k=0.0, b=0.0):
    """Crouched, low (hiding behind a wall, a car): the knees deeply bent, the thighs forward, each sole kept level;
    the hips come down exactly as far as the legs fold (the lower foot stays on the ground), the chest leans forward
    over the knees to balance, the head up, the hands loose in front, near the knees. t: a moment of the crouched
    walk (None standing still): short steps, one foot lifted and set down ahead, the hips rising a little over the
    standing leg. k, b: the weight shifting and the breath, standing."""
    z0 = _ankles(a)
    for side, ph in (("l", 0.25), ("r", 0.75)):
        hip, knee = 78.0, 112.0
        lift = 0.0
        if t is not None:                                  # the step: this leg swings forward through a third of it
            u = (t - ph) % 1.0
            swing = math.sin(2.0 * math.pi * u)
            hip += 22.0 * swing
            knee += 15.0 * swing
            lift = max(0.0, math.sin(2.0 * math.pi * u)) * 0.6
        else:
            ease = 0.5 + 0.5 * (k if side == "r" else -k)
            hip += 4.0 * ease
            knee += 3.0 * ease
        turn(a, "thigh_" + side, 'Z', (1 if side == "l" else -1) * 12.0)  # knees a little apart
        turn(a, "thigh_" + side, 'X', -hip)
        turn(a, "calf_" + side, 'X', knee + 18.0 * lift)
        turn(a, "foot_" + side, 'X', hip - knee - 18.0 * lift)
    lower(a, "pelvis", z0 - _ankles(a))                    # (the lower foot back on the ground)
    bpy.context.view_layer.update()
    if t is not None:
        lower(a, "pelvis", 0.02 * (0.5 + 0.5 * math.cos(4.0 * math.pi * (t - 0.25))))
        bpy.context.view_layer.update()
    turn(a, "spine_01", 'X', 24.0)                         # leaning over the knees
    turn(a, "spine_02", 'X', 8.0 - 1.5 * b)
    turn(a, "neck_01", 'X', -22.0)                         # the head up, watching
    turn(a, "head", 'X', -8.0)
    for side, sg in (("l", 1.0), ("r", -1.0)):
        sw = (sg * math.sin(2.0 * math.pi * (t - 0.05))) if t is not None else 0.0
        turn(a, "upperarm_" + side, 'X', -28.0 + 8.0 * sw)  # the hands forward, near the knees
        turn(a, "lowerarm_" + side, 'X', -32.0)
    turn(a, "head", 'Z', 3.0 * k)


def step_turn(a, t):
    """Stepping round on the spot (a 1 s loop): one foot lifted and put down a little turned, then the other, the
    hips turning a few degrees with each step, the arms loose. The game turns the body; this is the feet doing it."""
    for side, ph in (("l", 0.0), ("r", 0.5)):
        u = (t - ph) % 1.0
        lift = math.sin(math.pi * u / 0.45) if u < 0.45 else 0.0          # this foot up for 45% of the loop
        turn(a, "thigh_" + side, 'X', -16.0 * lift)
        turn(a, "calf_" + side, 'X', 30.0 * lift)
        turn(a, "foot_" + side, 'X', 8.0 * lift)
    pb = a.pose.bones.get("pelvis")
    if pb is not None:                                     # over the standing foot
        m = a.matrix_world @ pb.matrix
        m.translation.x += 0.018 * math.sin(2.0 * math.pi * (t - 0.25))
        pb.matrix = a.matrix_world.inverted() @ m
        bpy.context.view_layer.update()
    turn(a, "pelvis", 'Y', 3.0 * math.sin(2.0 * math.pi * t))
    turn(a, "spine_03", 'Y', -1.5 * math.sin(2.0 * math.pi * t))
    for side, sg in (("l", 1.0), ("r", -1.0)):
        turn(a, "upperarm_" + side, 'X', 4.0 * sg * math.sin(2.0 * math.pi * t) - 2.0)
        turn(a, "lowerarm_" + side, 'X', -12.0)


def tired(a, k):
    """Out of breath after running: the chest heaving, the shoulders lifting with each breath, the head down a
    little, the hands on the hips' sides, the weight back on the heels."""
    turn(a, "spine_02", 'X', -4.0 * k)
    turn(a, "spine_03", 'X', -2.0 * k + 4.0)
    for side in ("l", "r"):
        turn(a, "clavicle_" + side, 'X', -2.5 * k)
        turn(a, "upperarm_" + side, 'Z', (14.0 if side == "l" else -14.0))
        turn(a, "lowerarm_" + side, 'X', -55.0)
    turn(a, "neck_01", 'X', 6.0 - 2.0 * k)
    turn(a, "head", 'X', 4.0)
    lower(a, "pelvis", -0.01)


def sit(a):
    lower(a, "pelvis", -0.42)
    turn(a, "thigh_l", 'X', -84)
    turn(a, "thigh_r", 'X', -84)
    turn(a, "calf_l", 'X', 84)
    turn(a, "calf_r", 'X', 84)
    for side, sg in (("l", 1.0), ("r", -1.0)):            # the hands resting on the thighs
        sh = head_of(a, "upperarm_" + side)
        el0, wr0 = head_of(a, "lowerarm_" + side), head_of(a, "hand_" + side)
        knee, hip = head_of(a, "calf_" + side), head_of(a, "thigh_" + side)
        wrist = hip.lerp(knee, 0.45) + Vector((sg * 0.04, 0.0, 0.09))
        elbow = two_bone(sh, wrist, (el0 - sh).length, (wr0 - el0).length, Vector((sg * 0.6, 0.6, -0.4)))
        aim(a, "upperarm_" + side, lambda: head_of(a, "lowerarm_" + side), elbow)
        aim(a, "lowerarm_" + side, lambda: head_of(a, "hand_" + side), wrist)
        mid = "middle_01_" + side
        if mid in a.pose.bones:
            aim(a, "hand_" + side, lambda: head_of(a, mid), knee + Vector((sg * 0.03, 0.0, 0.06)))


def sit_idle(a, k, look):
    """Sitting at rest, alive: breathing (the chest lifts, the shoulders with it), the body settling a little to one
    side then the other, a slow look about (look: degrees the head turns), one hand easing along its thigh."""
    sit(a)
    turn(a, "spine_02", 'X', -1.6 * k)                     # breathing in (k = 1) lifts the chest
    turn(a, "spine_03", 'X', -0.8 * k)
    turn(a, "spine_01", 'Y', 1.2 * k)                      # settling onto one hip
    turn(a, "neck_01", 'X', 1.0 * k)
    turn(a, "head", 'Z', look)
    turn(a, "head", 'X', 2.0 - 1.5 * k)
    turn(a, "hand_l", 'X', 4.0 * k)


def sit_eat(a, t):
    """Eating with the right hand at a table, t in [0, 1): the hand goes down to the leaf in front, gathers the food
    (fingers bunched), comes up to the mouth as the head bends to meet it, then goes back down. The left hand rests
    on the table's edge; the body leans over the leaf. (The leaf is 0.42 m ahead, 0.1 m to the right, 0.79 m up:
    tools/story_rooms.py mess, Mark_karthik_eat.)"""
    sit(a)
    up = 0.5 - 0.5 * math.cos(2.0 * math.pi * min(max((t - 0.35) / 0.5, 0.0), 1.0))   # 0 at the leaf, 1 at the mouth
    turn(a, "spine_01", 'X', 9.0 - 3.0 * up)               # leaning over the leaf
    turn(a, "spine_02", 'X', 4.0)
    turn(a, "head", 'X', 14.0 - 6.0 * up)                  # looking down at the food, the head meets the hand
    leaf = Vector((-0.1 + 0.03 * math.sin(2.0 * math.pi * t), -0.42, 0.80))
    mouth = head_of(a, "head") + Vector((-0.01, -0.13, 0.02))
    for side, sg, wrist in (("r", -1.0, leaf.lerp(mouth + Vector((0.0, 0.0, -0.06)), up)),
                            ("l", 1.0, Vector((0.18, -0.28, 0.80)))):
        sh = head_of(a, "upperarm_" + side)
        el0, wr0 = head_of(a, "lowerarm_" + side), head_of(a, "hand_" + side)
        elbow = two_bone(sh, wrist, (el0 - sh).length, (wr0 - el0).length, Vector((sg * 0.7, 0.1, -0.7)))
        aim(a, "upperarm_" + side, lambda: head_of(a, "lowerarm_" + side), elbow)
        aim(a, "lowerarm_" + side, lambda: head_of(a, "hand_" + side), wrist)
        mid = "middle_01_" + side
        if mid in a.pose.bones:                            # the right hand's fingers towards the mouth on the way up
            fwd = Vector((0.0, -1.0, -0.6)) if side == "l" else Vector((0.15, -1.0, -1.0 + 1.9 * up))
            aim(a, "hand_" + side, lambda: head_of(a, mid), head_of(a, "hand_" + side) + fwd.normalized() * 0.09)
    curl_fingers(a, "r", 38.0, 30.0)                       # bunched round a mouthful
    curl_fingers(a, "l", 12.0, 8.0)


# ---- riding Karthik's scooter (tools/bikes_real.py FIT["scooter"]: X forward, Y left, Z up) ----
RIDE = dict(hip=Vector((-0.17, 0.0, 0.945)), grip=Vector((0.335, 0.345, 1.05)), foot=Vector((0.14, 0.13, 0.338)), lean=6.0)
CURL = 68.0


def head_of(arm, name):
    return arm.matrix_world @ arm.pose.bones[name].head


def tail_of(arm, name):
    return arm.matrix_world @ arm.pose.bones[name].tail


def qturn(arm, name, q):
    """Rotate a pose bone (and all below it) about its head by the world rotation q."""
    pb = arm.pose.bones[name]
    m = arm.matrix_world @ pb.matrix
    t = m.translation.copy()
    pb.matrix = arm.matrix_world.inverted() @ (Matrix.Translation(t) @ q.to_matrix().to_4x4() @ Matrix.Translation(-t) @ m)
    bpy.context.view_layer.update()


def aim(arm, name, tip, target):
    p = head_of(arm, name)
    qturn(arm, name, (tip() - p).rotation_difference(Vector(target) - p))


def two_bone(root, target, l1, l2, pole):
    d = target - root
    dist = min(d.length, l1 + l2 - 1e-3)
    n = d.normalized()
    a = (l1 * l1 - l2 * l2 + dist * dist) / (2 * dist)
    h = math.sqrt(max(l1 * l1 - a * a, 0.0))
    return root + n * a + (pole - n * pole.dot(n)).normalized() * h


def ride(a):
    """Sitting on the scooter: hips on the seat (they stay where they are; the game puts the scooter under them),
    back a little forward, head up, hands round the grips, feet flat on the floorboard."""
    hip_h = (head_of(a, "thigh_l") + head_of(a, "thigh_r")) / 2

    def to_h(p):                                       # a point of the scooter in the person's frame
        d = Vector(p) - RIDE["hip"]
        return hip_h + Vector((d.y, -d.x, d.z))
    lean = math.radians(RIDE["lean"] + 4.0)
    qturn(a, "spine_02", Quaternion((1, 0, 0), lean * 0.55))
    qturn(a, "spine_03", Quaternion((1, 0, 0), lean * 0.45))
    qturn(a, "neck_01", Quaternion((1, 0, 0), -lean * 0.9))
    for side, sg in (("l", 1), ("r", -1)):
        hj = head_of(a, "thigh_" + side)
        kn0, an0 = head_of(a, "calf_" + side), head_of(a, "foot_" + side)
        ankle = to_h(Vector((RIDE["foot"].x - 0.05, sg * RIDE["foot"].y, RIDE["foot"].z + 0.085)))
        knee = two_bone(hj, ankle, (kn0 - hj).length, (an0 - kn0).length, Vector((sg * 0.25, -1.0, 0.35)))
        aim(a, "thigh_" + side, lambda: head_of(a, "calf_" + side), knee)
        aim(a, "calf_" + side, lambda: head_of(a, "foot_" + side), ankle)
        aim(a, "foot_" + side, lambda: tail_of(a, "foot_" + side), ankle + Vector((sg * 0.02, -0.12, -0.06)))
        sh = head_of(a, "upperarm_" + side)
        el0, wr0 = head_of(a, "lowerarm_" + side), head_of(a, "hand_" + side)
        grip = to_h(Vector((RIDE["grip"].x, sg * RIDE["grip"].y, RIDE["grip"].z)))
        wrist = to_h(Vector((RIDE["grip"].x - 0.075, sg * (RIDE["grip"].y - 0.02), RIDE["grip"].z + 0.025)))
        elbow = two_bone(sh, wrist, (el0 - sh).length, (wr0 - el0).length, Vector((sg * 1.0, 0.25, -0.9)))
        aim(a, "upperarm_" + side, lambda: head_of(a, "lowerarm_" + side), elbow)
        aim(a, "lowerarm_" + side, lambda: head_of(a, "hand_" + side), wrist)
        mid = "middle_01_" + side
        if mid in a.pose.bones:
            aim(a, "hand_" + side, lambda: head_of(a, mid), grip + Vector((0, -0.025, 0.035)))
        for f in ("index", "middle", "ring", "pinky"):               # the fingers closed round the grip
            for j in (1, 2, 3):
                bn = "%s_0%d_%s" % (f, j, side)
                if bn in a.pose.bones:
                    qturn(a, bn, Quaternion((1, 0, 0), math.radians(CURL * (0.8 if j == 1 else 1.0))))
        for j in (1, 2, 3):                                           # the thumb wrapped under the grip
            bn = "thumb_0%d_%s" % (j, side)
            if bn in a.pose.bones:
                qturn(a, bn, Quaternion((1, 0, 0), math.radians(40 if j > 1 else 25)))
                qturn(a, bn, Quaternion((0, 0, 1), math.radians(-sg * 12)))


def _flex(a, b):
    """How far a finger joint is bent now (degrees, + toward the palm): the bone's turn from its parent's line about
    its own X axis (on this rig a finger bends toward the palm about its local +X, in any pose)."""
    pb = a.pose.bones[b]
    m = a.matrix_world @ pb.matrix
    pm = a.matrix_world @ pb.parent.matrix
    pd = (pm.to_3x3() @ Vector((0.0, 1.0, 0.0))).normalized()
    cd = (m.to_3x3() @ Vector((0.0, 1.0, 0.0))).normalized()
    ax = (m.to_3x3() @ Vector((1.0, 0.0, 0.0))).normalized()
    pd2, cd2 = pd - ax * pd.dot(ax), cd - ax * cd.dot(ax)
    if pd2.length < 1e-6 or cd2.length < 1e-6:
        return 0.0
    return math.degrees(pd2.normalized().angle(cd2.normalized())) * (1.0 if pd.cross(cd).dot(ax) >= 0.0 else -1.0)


def curl_fingers(a, side, deg, thumb_deg, straight=()):
    """The hand closed by deg (0: open and straight; ~25: relaxed; ~60: holding; ~88: a fist). Each joint SET to its
    share (the knuckle 95 %, the middle joint 105 %, the tip 65 % of deg), measured from where it is, about the
    bone's own X axis: added to the rest pose's bend and with its side guessed from the thumb, the old curl made
    claws (the knuckle straight, the other joints bent) and in some poses bent fingers back. straight: fingers left
    open (("index",) points). The thumb folds in and across toward the middle finger by thumb_deg."""
    for f in ("index", "middle", "ring", "pinky"):
        target = 3.0 if f in straight else deg
        for j, share in ((1, 0.95), (2, 1.05), (3, 0.65)):
            b = "%s_0%d_%s" % (f, j, side)
            if b not in a.pose.bones:
                continue
            pb = a.pose.bones[b]
            pb.rotation_mode = 'QUATERNION'
            d = target * share - _flex(a, b)
            pb.rotation_quaternion = pb.rotation_quaternion @ Quaternion(Vector((1.0, 0.0, 0.0)), math.radians(d))
            bpy.context.view_layer.update()
    zs = -1.0 if side == "l" else 1.0                   # (+X folds the thumb in, Z toward the middle finger: -Z
    for j, fx, fz in ((1, 0.5, 0.6), (2, 0.6, 0.4), (3, 0.6, 0.0)):   #  on the left hand, +Z on the right)
        b = "thumb_0%d_%s" % (j, side)
        if b in a.pose.bones:
            pb = a.pose.bones[b]
            pb.rotation_mode = 'QUATERNION'
            pb.rotation_quaternion = pb.rotation_quaternion @ Quaternion(Vector((1.0, 0.0, 0.0)), math.radians(thumb_deg * fx)) \
                @ Quaternion(Vector((0.0, 0.0, 1.0)), math.radians(zs * thumb_deg * fz))
    bpy.context.view_layer.update()

ARM_OUT = 0.10                                         # the hanging arm's elbow out from the body (hang_arm), and
FORE_OUT = 0.03                                        # the forearm's; main() sets them wider for a churidar: the
                                                       # kameez flares from the chest and at 0.10 the arms hung
                                                       # inside it (Amma's hands hidden in her kameez)


def _skin_to_legs(o, arm):
    """A cloth worn round the legs (the veshti) skinned to them: the pelvis at the waist, each thigh down to its knee,
    each calf below, by the side a vertex is on, blended across the middle (a hard split tore it between the legs)."""
    W = arm.matrix_world
    hip_z = (W @ arm.data.bones["thigh_l"].head_local).z
    knee_z = (W @ arm.data.bones["calf_l"].head_local).z
    ank_z = (W @ arm.data.bones["foot_l"].head_local).z
    lx = (W @ arm.data.bones["thigh_l"].head_local).x
    rx = (W @ arm.data.bones["thigh_r"].head_local).x
    mid, half = (lx + rx) * 0.5, max(abs(lx - rx) * 0.5, 0.05)
    g = {n: (o.vertex_groups.get(n) or o.vertex_groups.new(name=n)) for n in ("pelvis", "thigh_l", "thigh_r", "calf_l", "calf_r")}
    ow = o.matrix_world
    for v in o.data.vertices:
        p = ow @ v.co
        t = max(0.0, min(1.0, (hip_z - 0.04 - p.z) / max(hip_z - 0.04 - knee_z, 0.05)))   # 0 at the hips, 1 at the knee
        u = max(0.0, min(1.0, (knee_z + 0.04 - p.z) / max(knee_z - ank_z, 0.05)))          # below the knee: to the calf
        s = max(0.0, min(1.0, 0.5 + 0.5 * (p.x - mid) / half * (1.0 if lx > rx else -1.0)))  # 1: the left leg's side
        wp, wt, wc = 1.0 - t, t * (1.0 - u), t * u
        g["pelvis"].add([v.index], wp, 'REPLACE')
        g["thigh_l"].add([v.index], wt * s, 'REPLACE')
        g["thigh_r"].add([v.index], wt * (1.0 - s), 'REPLACE')
        g["calf_l"].add([v.index], wc * s, 'REPLACE')
        g["calf_r"].add([v.index], wc * (1.0 - s), 'REPLACE')
    o.parent = arm
    o.matrix_world = ow
    o.modifiers.new("Armature", 'ARMATURE').object = arm


def hang_arm(a, side, out=None, back=0.04, bend=0.18):
    """An arm hanging at the side (the character faces -Y, its left is +X): the elbow just out from the waist and a
    little behind the shoulder line, the forearm a touch forward, the wrist straight, the palm towards the thigh."""
    sg = 1.0 if side == "l" else -1.0
    out = ARM_OUT if out is None else out
    sh = head_of(a, "upperarm_" + side)
    l1 = (head_of(a, "lowerarm_" + side) - sh).length
    elbow = sh + Vector((sg * out, back, -1.0)).normalized() * l1
    aim(a, "upperarm_" + side, lambda: head_of(a, "lowerarm_" + side), elbow)
    el = head_of(a, "lowerarm_" + side)
    l2 = (head_of(a, "hand_" + side) - el).length
    wrist = el + Vector((sg * FORE_OUT, -bend, -1.0)).normalized() * l2
    aim(a, "lowerarm_" + side, lambda: head_of(a, "hand_" + side), wrist)
    fdir = (head_of(a, "hand_" + side) - el).normalized()
    mid = "middle_01_" + side
    if mid in a.pose.bones:                                # the hand straight on from the forearm
        aim(a, "hand_" + side, lambda: head_of(a, mid), head_of(a, "hand_" + side) + fdir * 0.09)
    # palm to the thigh: turn the forearm about its own line until the knuckles (pinky to index) point forward
    if "index_01_" + side in a.pose.bones:
        k = head_of(a, "index_01_" + side) - head_of(a, "pinky_01_" + side)
        k -= fdir * k.dot(fdir)
        want = Vector((0, -1, 0)) - fdir * (-fdir.y)
        if k.length > 1e-4 and want.length > 1e-4:
            ang = k.normalized().angle(want.normalized())
            if k.normalized().cross(want.normalized()).dot(fdir) < 0:
                ang = -ang
            qturn(a, "lowerarm_" + side, Quaternion(fdir, ang))


def _palm_point(a, side):
    """A point just in front of the palm's middle (where curling fingers and the thumb close to)."""
    wrist = head_of(a, "hand_" + side)
    mid = head_of(a, "middle_01_" + side)
    knuck = head_of(a, "index_01_" + side) - head_of(a, "pinky_01_" + side)
    normal = knuck.cross(mid - wrist).normalized()
    tip = tail_of(a, "middle_03_" + side)                 # (the fingers' rest curl shows which side the palm is)
    centre = wrist.lerp(mid, 0.6)
    if (tip - centre).dot(normal) < 0:
        normal = -normal
    return centre + normal * 0.035


def _hinge(a, bone, deg, target, tip_bone, axis=(1.0, 0.0, 0.0), force=0.0):
    """Bend one joint about its own hinge (the bone's local axis: X for a finger's flexion), by deg toward target
    (the direction that brings tip_bone's tip nearer it), or away for a negative deg."""
    pb = a.pose.bones.get(bone)
    if pb is None or abs(deg) < 1e-3:
        return
    pb.rotation_mode = 'QUATERNION'
    ax = Vector(axis)
    base = pb.rotation_quaternion.copy()
    d0 = (tail_of(a, tip_bone) - target).length
    pb.rotation_quaternion = base @ Quaternion(ax, math.radians(5))
    bpy.context.view_layer.update()
    closer = (tail_of(a, tip_bone) - target).length < d0
    sgn = force if force else (1.0 if closer else -1.0)
    pb.rotation_quaternion = base @ Quaternion(ax, sgn * math.radians(deg))
    bpy.context.view_layer.update()
    return sgn


def curl_finger(a, side, finger, k1, k2, k3, splay=0.0):
    """One finger: its three joints each bent about its own hinge toward the palm by k1 (the knuckle), k2, k3 degrees,
    and splayed (degrees, away from the middle finger) at the knuckle (its local Z)."""
    chain = ["%s_0%d_%s" % (finger, j, side) for j in (1, 2, 3)]
    if any(b not in a.pose.bones for b in chain) or "middle_01_" + side not in a.pose.bones:
        return
    if splay and finger != "middle":
        pb = a.pose.bones[chain[0]]
        base = pb.rotation_quaternion.copy()
        mid = head_of(a, "middle_01_" + side)
        d0 = (tail_of(a, chain[0]) - mid).length
        pb.rotation_quaternion = base @ Quaternion(Vector((0, 0, 1)), math.radians(3))
        bpy.context.view_layer.update()
        out = 1.0 if (tail_of(a, chain[0]) - mid).length > d0 else -1.0
        pb.rotation_quaternion = base @ Quaternion(Vector((0, 0, 1)), out * math.radians(splay))
        bpy.context.view_layer.update()
    for b, k in zip(chain, (k1, k2, k3)):           # each joint SET to its angle (measured about its own X, the way
        pb = a.pose.bones[b]                         #  this rig's fingers bend to the palm): added to the rest pose's
        pb.rotation_mode = 'QUATERNION'              #  bend, with its side guessed from a point by the palm, the
        d = k - _flex(a, b)                          #  hands came out as claws, the knuckles straight)
        pb.rotation_quaternion = pb.rotation_quaternion @ Quaternion(Vector((1.0, 0.0, 0.0)), math.radians(d))
        bpy.context.view_layer.update()


# The hands' poses (degrees at the knuckle, middle and end joints of each finger; the thumb's three; the splay):
# relaxed hands curl more toward the little finger, the thumb resting along the index's side; a light fist; open;
# pointing (the index straight, the rest closed); round a phone (fingers wrapped behind it, the thumb free over the
# screen); holding papers (the thumb over, the fingers flat under); round a steering wheel.
HANDS = {
    "relaxed": {"index": (22, 28, 16), "middle": (26, 32, 18), "ring": (30, 35, 20), "pinky": (34, 38, 22), "thumb": (6, 10, 8), "splay": 2.0},   # (set, not added: a resting hand's curl)
    "walk": {"index": (24, 30, 18), "middle": (28, 34, 20), "ring": (32, 37, 22), "pinky": (36, 40, 24), "thumb": (8, 12, 10), "splay": 1.5},
    "run": {"index": (34, 40, 28), "middle": (36, 42, 28), "ring": (36, 41, 28), "pinky": (36, 38, 26), "thumb": (18, 14, 10), "splay": 0.0},
    "fist": {"index": (75, 90, 60), "middle": (78, 92, 60), "ring": (80, 92, 60), "pinky": (82, 90, 58), "thumb": (35, 30, 25), "splay": 0.0},
    "open": {"index": (4, 5, 3), "middle": (5, 6, 3), "ring": (6, 7, 4), "pinky": (7, 8, 4), "thumb": (0, 4, 2), "splay": 5.0},
    "point": {"index": (2, 3, 2), "middle": (70, 88, 55), "ring": (74, 90, 55), "pinky": (78, 88, 55), "thumb": (30, 25, 20), "splay": 0.0},
    "phone": {"index": (35, 40, 25), "middle": (42, 48, 28), "ring": (48, 52, 30), "pinky": (52, 55, 30), "thumb": (4, 6, 4), "splay": 0.0},
    "papers": {"index": (10, 8, 4), "middle": (12, 10, 5), "ring": (14, 12, 6), "pinky": (16, 14, 7), "thumb": (-6, 12, 14), "splay": 0.0},
    "grip": {"index": (55, 70, 45), "middle": (58, 72, 46), "ring": (60, 72, 46), "pinky": (62, 70, 44), "thumb": (24, 30, 20), "splay": 0.0},
}


def hand_pose(a, side, name, extra=0.0):
    """A hand as HANDS has it (extra: degrees more at every joint: one hand not quite the other's mirror)."""
    h = HANDS[name]
    for f in ("index", "middle", "ring", "pinky"):
        k = h[f]
        curl_finger(a, side, f, k[0] + extra, k[1] + extra, k[2] + extra * 0.5,
                    h["splay"] * {"index": 1.0, "ring": 0.8, "pinky": 1.6}.get(f, 0.0))
    thumb(a, side, h["thumb"], extra * 0.3)


THUMB_SWING = {}                                       # the way the left thumb's base swung in (the right mirrors it)


def thumb(a, side, degs, extra=0.0):
    """The thumb: its base swings in across the palm (about its own Z), its two joints bend toward the palm (about
    their own X); each the way that brings its tip nearer the palm's middle."""
    chain = ["thumb_0%d_%s" % (j, side) for j in (1, 2, 3)]
    if any(b not in a.pose.bones for b in chain) or "middle_01_" + side not in a.pose.bones:
        return
    target = _palm_point(a, side)
    force = -THUMB_SWING["l"] if side == "r" and THUMB_SWING.get("l") else 0.0   # (the right: the left's way, mirrored)
    sg = _hinge(a, chain[0], degs[0] + extra, target, chain[2], (0.0, 0.0, 1.0), force)
    if side == "l" and sg:
        THUMB_SWING["l"] = sg
    _hinge(a, chain[1], degs[1] + extra, target, chain[2])
    _hinge(a, chain[2], degs[2] + extra, target, chain[2])


HAND_NOW = "relaxed"                                   # (the hands of the clip being made: relax() uses it)


def relax(a):
    """Standing at ease: arms hanging beside the body, elbows soft, the hands relaxed (HANDS), the left a little more
    closed than the right."""
    if "upperarm_l" not in a.pose.bones:
        return
    for side in ("l", "r"):
        hang_arm(a, side)
        hand_pose(a, side, HAND_NOW, 3.0 if side == "l" else 0.0)


# ---- Karthik's face: blinks, the jaw, the lips (MakeHuman's expression units as shape keys) ----
FACE_UNITS = ("eye-left-closure", "eye-right-closure", "eye-left-slit", "eye-right-slit", "mouth-open", "mouth-pursing",
              "mouth-corner-puller", "mouth-compression", "mouth-protusion", "eyebrows-left-up", "eyebrows-right-up",
              "eyebrows-left-inner-up", "eyebrows-right-inner-up")
UNITS_DIR = os.path.join(os.path.expanduser("~"), "Library", "Application Support", "Blender", "5.2", "extensions",
                         "user_default", "mpfb", "data", "targets", "expression", "units", "asian")


def face_rig(arm, objs):
    """Teeth and a tongue in his mouth, and the expression units as shape keys on the body (at rest), the parts on
    the face (brows, lashes, teeth, tongue) following the skin they sit on (the lashes and teeth through MakeHuman's
    helper shells, which the units move with the lids and jaw): a blink closes the lashes, the jaw takes the lower
    teeth. Then the body's hidden helpers are cut away (the shape keys kept: the exporter can't apply a mask to a
    mesh with them). Returns the objects to export."""
    import numpy as np
    from mathutils.kdtree import KDTree
    h = objs[0]
    for sub, fname, typ in (("teeth", "teeth_base.mhclo", "Teeth"), ("tongue", "tongue01.mhclo", "Tongue")):
        pth = SP.asset(fname, sub)
        if pth:
            objs.append(SP.HS.add_mhclo_asset(pth, h, asset_type=typ, subdiv_levels=0, material_type="MAKESKIN"))
    if h.data.shape_keys is None:
        h.shape_key_add(name="Basis", from_mix=False)
    base = np.empty(len(h.data.vertices) * 3, np.float32)
    h.data.vertices.foreach_get("co", base)
    base = base.reshape(-1, 3)
    deltas = {}
    for u in FACE_UNITS:
        path = os.path.join(UNITS_DIR, u + ".target.gz")
        if not os.path.exists(path):
            print("CAST no unit", u, flush=True)
            continue
        k = SP.TS.load_target(h, path, weight=0.0, name=u)
        co = np.empty(len(h.data.vertices) * 3, np.float32)
        k.data.foreach_get("co", co)
        deltas[u] = co.reshape(-1, 3) - base
    gi = {g.name: g.index for g in h.vertex_groups}
    member = {}
    for v in h.data.vertices:
        for g in v.groups:
            if g.weight > 0.5:
                member.setdefault(g.group, []).append(v.index)
    mw = h.matrix_world

    def tree(names, exclude=None):
        if exclude:
            bad = set(member.get(gi.get(exclude, -1), []))
            ids = [i for i in range(len(base)) if i not in bad]
        else:
            ids = sorted({i for n in names for i in member.get(gi.get(n, -1), [])})
        kd = KDTree(max(len(ids), 1))
        for j, i in enumerate(ids):
            kd.insert(mw @ Vector(base[i]), j)
        kd.balance()
        return kd, np.array(ids)
    follow = {"teeth": ["helper-upper-teeth", "helper-lower-teeth"], "tongue": ["helper-tongue"],
              "eyelash": ["helper-l-eyelashes-1", "helper-l-eyelashes-2", "helper-r-eyelashes-1", "helper-r-eyelashes-2"],
              "eyebrow": [], "moustache": []}
    for o in objs:
        kind = next((k for k in follow if o.type == 'MESH' and o is not h and k in o.name.lower()), None)
        if kind is None:
            continue
        kd, ids = tree(follow[kind]) if follow[kind] else tree([], "HelperGeometry")
        if len(ids) == 0:
            kd, ids = tree([], "HelperGeometry")
        if o.data.shape_keys is None:
            o.shape_key_add(name="Basis", from_mix=False)
        pw = [o.matrix_world @ v.co for v in o.data.vertices]
        near = ids[np.array([kd.find(q)[1] for q in pw])]
        pco = np.array([tuple(v.co) for v in o.data.vertices], np.float32)
        inv = np.array(o.matrix_world.inverted().to_3x3() @ mw.to_3x3(), np.float32)
        for u, d in deltas.items():
            k = o.shape_key_add(name=u, from_mix=False)
            k.data.foreach_set("co", (pco + d[near] @ inv.T).ravel())
        print("CAST face part", o.name, kind, [m.type for m in o.modifiers], flush=True)
    # the helpers the body's mask hid: cut away for good (bmesh keeps the shape keys)
    import bmesh
    anyw = {}                                            # (a mask takes any weight: every vertex in its group)
    for v in h.data.vertices:
        for g in v.groups:
            if g.weight > 0.0:
                anyw.setdefault(g.group, set()).add(v.index)
    kill_i = set()                                       # every mask's cut, on the vertices as they are now
    for md in list(h.modifiers):
        if md.type == 'MASK':
            grp = anyw.get(gi.get(md.vertex_group, -1), set())
            cut = {i for i in range(len(h.data.vertices)) if (i in grp) == md.invert_vertex_group}
            print("CAST mask", md.name, md.vertex_group, "invert", md.invert_vertex_group, "cut", len(cut), flush=True)
            kill_i |= cut
            h.modifiers.remove(md)
    bm = bmesh.new()
    bm.from_mesh(h.data)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.verts[i] for i in sorted(kill_i)], context='VERTS')
    bm.to_mesh(h.data)
    bm.free()
    print("CAST body modifiers", [m.type for m in h.modifiers], "shape keys", len(h.data.shape_keys.key_blocks), flush=True)
    return objs


# On foot, the speeds between (player.gd blends them on his speed, AnimationTree): each a 1 s cycle of 24 frames,
# the left heel down at 0.25 and the right at 0.75 in all of them, so any two blend in step. What a cycle covers at
# speed 1 (m), measured as the Walk's and the Run's: LocoSlow ~0.8, LocoWalk 1.18, LocoFast ~1.5, LocoJog 2.6 (the
# Run's two strides in a second), LocoSprint ~3.6.
LOCO = [("LocoSlow", "walk", 0.7, 0.55, -1.0), ("LocoWalk", "walk", 1.0, 1.0, 0.0), ("LocoFast", "walk", 1.22, 1.5, 0.0),
        ("LocoJog", "run", 1.0, 1.0, 0.0), ("LocoSprint", "run", 1.25, 1.35, 3.0)]


def loco(arm):
    global AMP_LEG, AMP_ARM, LEAN, LOCO_NOW
    global HAND_NOW
    for name, kind, leg, arm_amp, lean in LOCO:
        AMP_LEG, AMP_ARM, LEAN = leg, arm_amp, lean
        LOCO_NOW = name
        HAND_NOW = "walk" if kind == "walk" else "relaxed"   # (a run closes them itself: run_phase)
        fn = walk_phase if kind == "walk" else run_phase
        clip(arm, name, [(1 + k, (lambda kk, f: (lambda a: f(a, (kk % 24) / 24.0)))(k, fn)) for k in range(25)])
    AMP_LEG, AMP_ARM, LEAN = 1.0, 1.0, 0.0
    LOCO_NOW = "LocoWalk"
    HAND_NOW = "relaxed"
    for pose in ("open", "point", "phone", "papers", "fist", "grip"):   # hands alone, laid over any clip (gait.gd
        HAND_NOW = pose                                                  #  filters it to the fingers)
        clip(arm, "Hand" + pose.capitalize(), [(1, lambda a: None), (2, lambda a: None)])
    HAND_NOW = "relaxed"
    clip(arm, "StepTurn", [(1 + k, (lambda kk: (lambda a: step_turn(a, (kk % 24) / 24.0)))(k)) for k in range(25)])
    clip(arm, "Crouch", [(1 + 12 * i, (lambda ii: (lambda a: crouch(a, None, math.sin(math.pi * 2.0 * ii / 8.0),
                                                                     math.sin(math.pi * 2.0 * ii / 4.0))))(i)) for i in range(9)])
    clip(arm, "CrouchWalk", [(1 + k, (lambda kk: (lambda a: crouch(a, (kk % 24) / 24.0)))(k)) for k in range(25)])
    clip(arm, "Tired", [(1 + 9 * k, (lambda kk: (lambda a: tired(a, 1 if kk % 2 else -1)))(k)) for k in range(9)])


def animate(arm):
    # 8 s: the weight over one leg, eased across to the other and back (held a while on each, as people stand), a
    # breath every 4 s; keyed every half second so both run smoothly together; the last key is the first
    def shift(i):
        c = math.cos(math.pi * 2.0 * i / 16.0)
        return -math.copysign(abs(c) ** 0.5, c)            # (dwelling near each leg, quick across)
    clip(arm, "Idle", [(1 + 12 * i, (lambda ii: (lambda a: idle(a, shift(ii), math.sin(math.pi * 2.0 * ii / 8.0))))(i))
                       for i in range(17)])
    clip(arm, "IdlePocket", [(1 + 12 * i, (lambda ii: (lambda a: idle_pocket(a, shift(ii) * 0.8, math.sin(math.pi * 2.0 * ii / 8.0))))(i))
                             for i in range(17)])
    clip(arm, "Talk", [(1, lambda a: talk(a, -1)), (13, lambda a: talk(a, 1)), (25, lambda a: talk(a, -0.4)),
                       (37, lambda a: talk(a, 1)), (49, lambda a: talk(a, -1))])
    clip(arm, "Walk", [(1 + k, (lambda kk: (lambda a: walk_phase(a, (kk % 24) / 24.0)))(k)) for k in range(25)])
    clip(arm, "Run", [(1 + k, (lambda kk: (lambda a: run_phase(a, (kk % 16) / 16.0)))(k)) for k in range(17)])
    loco(arm)
    clip(arm, "Sit", [(f, (lambda kk, lk: (lambda a: sit_idle(a, kk, lk)))(k, lk))      # 4 s: two breaths, a look
                      for f, k, lk in ((1, -1, 0), (25, 1, 6), (49, -1, 8), (73, 1, -4), (97, -1, 0))])
    clip(arm, "SitEat", [(1 + 4 * k, (lambda kk: (lambda a: sit_eat(a, (kk % 16) / 16.0)))(k)) for k in range(17)])
    clip(arm, "SitTalk", [(f, (lambda kk: (lambda a: (sit(a), talk(a, kk))))(k))
                          for f, k in ((1, -1), (13, 1), (25, -0.4), (37, 1), (49, -1))])   # talking from a chair
    clip(arm, "Ride", [(1, ride), (25, ride)])
    for tr in arm.animation_data.nla_tracks:
        tr.mute = False
    rest(arm)
    arms_down(arm)


SOLID = (".body", ".ears", ".fingernails", ".lips", ".low-poly", "toenails", "teeth", "tongue", "eye", "shoes")
SOLID_NOT = ("eyebrow", "eyelash")


def solid_skin(objs):
    """Skin, lips, ears, nails, eyes and shoes opaque: their textures carry an alpha channel the exporter would make
    an alpha-BLEND material of, and a blended body draws its own insides (the mouth, the far side of the head, the
    palms) over its face and hands. Hair, brows, lashes and clothes keep their cut-outs."""
    for o in objs:
        if o.type != 'MESH':
            continue
        for m in o.data.materials:
            n = (m.name.lower() if m else "")
            if m is None or not m.node_tree or not any(k in n for k in SOLID) or any(k in n for k in SOLID_NOT):
                continue
            for n in m.node_tree.nodes:
                if n.type == 'BSDF_PRINCIPLED':
                    for l in list(n.inputs["Alpha"].links):
                        m.node_tree.links.remove(l)
                    n.inputs["Alpha"].default_value = 1.0
            m.blend_method = 'OPAQUE'
            if hasattr(m, "surface_render_method"):
                m.surface_render_method = 'DITHERED'


def export(arm, objs, path):
    solid_skin(objs)
    bpy.ops.object.select_all(action='DESELECT')
    arm.select_set(True)
    for o in objs:
        if o.name in bpy.data.objects:
            o.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_apply=True,
                              export_yup=True, export_skins=True, export_animations=True,
                              export_animation_mode='NLA_TRACKS',
                              export_image_format='WEBP' if os.path.basename(path)[6:-4] in TEXTURED_LASHES else 'JPEG')
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs if o.type == 'MESH')
    print("CAST", os.path.basename(path), "tris %d, %.1f MB" % (tris, os.path.getsize(path) / 1e6), flush=True)


def preview(arm, objs, out):
    """A quick look at the character standing in its idle pose (Eevee, front three-quarter)."""
    sc = bpy.context.scene
    for tr in arm.animation_data.nla_tracks:              # standing still for the picture
        tr.mute = True
    rest(arm)
    arms_down(arm)
    sc.render.engine = 'BLENDER_EEVEE_NEXT' if 'BLENDER_EEVEE_NEXT' in [e.identifier for e in sc.render.bl_rna.properties["engine"].enum_items] else 'BLENDER_EEVEE'
    sc.render.resolution_x, sc.render.resolution_y = 900, 1100
    sc.render.image_settings.file_format = 'JPEG'
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    cam.data.lens = 50
    cam.location = (0.9, -3.4, 1.35)
    cam.rotation_euler = (Vector((0, 0, 1.0)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    sc.camera = cam
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", 'SUN'))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(50), 0, math.radians(30))
    sc.collection.objects.link(sun)
    sc.render.filepath = out
    bpy.ops.render.render(write_still=True)
    print("PREVIEW", out, flush=True)


def walk_strip(arm, objs, out_dir):
    """The walk and the run seen from the side at eight moments of each cycle (Eevee), to judge them by:
    walk_<n>.jpg, run_<n>.jpg."""
    sc = bpy.context.scene
    for tr in (arm.animation_data.nla_tracks if arm.animation_data else []):
        tr.mute = True
    sc.render.engine = 'BLENDER_EEVEE_NEXT' if 'BLENDER_EEVEE_NEXT' in [e.identifier for e in sc.render.bl_rna.properties["engine"].enum_items] else 'BLENDER_EEVEE'
    sc.render.resolution_x, sc.render.resolution_y = 500, 900
    sc.render.image_settings.file_format = 'JPEG'
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    cam.data.lens = 50
    cam.location = (4.2, 0.0, 1.0)
    cam.rotation_euler = (Vector((0, 0, 0.9)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    sc.camera = cam
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", 'SUN'))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(50), 0, math.radians(60))
    sc.collection.objects.link(sun)
    floor = bpy.data.objects.new("Floor", bpy.data.meshes.new("Floor"))
    floor.data.from_pydata([(-3, -3, 0), (3, -3, 0), (3, 3, 0), (-3, 3, 0)], [], [(0, 1, 2, 3)])
    sc.collection.objects.link(floor)
    os.makedirs(out_dir, exist_ok=True)
    for name, phase in (("walk", walk_phase), ("run", run_phase)):
        for k in range(8):
            rest(arm)
            arms_down(arm)
            phase(arm, k / 8.0)
            sc.render.filepath = os.path.join(out_dir, "%s_%d.jpg" % (name, k))
            bpy.ops.render.render(write_still=True)
    for name, phase, secs in (("walk", walk_phase, 1.0), ("run", run_phase, 16 / 24.0)):   # ground covered
        ys, zs = [], []
        for k in range(48):                               # the left foot over the cycle, against the body
            rest(arm)
            arms_down(arm)
            phase(arm, k / 48.0)
            f = arm.matrix_world @ arm.pose.bones["foot_l"].head
            ys.append(f.y)
            zs.append(f.z)
        planted = [k for k in range(48) if zs[k] < min(zs) + 0.04]     # the foot on the ground: as it moves back
        vs = [(ys[(k + 1) % 48] - ys[k - 1]) / (2.0 * secs / 48.0) for k in planted]   # under the body (+Y: back)
        speed = sorted(vs)[len(vs) // 2]
        print("STRIDE %s: foot down %.0f%% of the cycle, moving back under him at %.2f m/s at speed 1 (%.2f m a cycle)"
              % (name, 100.0 * len(planted) / 48.0, speed, speed * secs), flush=True)
    loco_measure(arm)
    print("WALKSTRIP", out_dir, flush=True)


def loco_measure(arm):
    """The ground each Loco clip covers in a 1 s cycle (what scripts/gait.gd POINTS must say, or his planted foot
    slides): each moment, each foot's lowest point (the heel under the ankle, the ball, the toe tip); while it's on
    the ground, how fast that same point moves back under him; the median. Prints LOCOMEASURE <clip> <m a cycle>
    <% of the cycle each foot is down>."""
    global AMP_LEG, AMP_ARM, LEAN, LOCO_NOW
    n = 96
    for name, kind, leg, arm_amp, lean in LOCO:
        AMP_LEG, AMP_ARM, LEAN = leg, arm_amp, lean
        LOCO_NOW = name
        fn = walk_phase if kind == "walk" else run_phase
        frames = []
        for k in range(n):
            rest(arm)
            arms_down(arm)
            fn(arm, k / float(n))
            bpy.context.view_layer.update()
            pts = {}
            for sd in ("l", "r"):
                pts["heel_" + sd] = head_of(arm, "foot_" + sd) - Vector((0.0, 0.0, 0.06))
                if "ball_" + sd in arm.pose.bones:
                    b = arm.pose.bones["ball_" + sd]
                    pts["ball_" + sd] = arm.matrix_world @ b.head
                    pts["toe_" + sd] = arm.matrix_world @ b.tail
            frames.append(pts)
        zmin = min(p.z for f in frames for p in f.values())
        vs = []
        down = 0
        for sd in ("l", "r"):
            for k in range(n):
                key = min((kk for kk in frames[k] if kk.endswith("_" + sd)), key=lambda kk: frames[k][kk].z)
                if frames[k][key].z > zmin + 0.012:
                    continue
                down += 1
                a0, a1 = frames[k - 1].get(key), frames[(k + 1) % n].get(key)
                vs.append((a1.y - a0.y) / (2.0 / n))          # (+Y: back, behind him)
        vs.sort()
        mid = vs[len(vs) // 4: max(len(vs) * 3 // 4, len(vs) // 4 + 1)] if vs else [0.0]
        print("LOCOMEASURE %s %.3f %.0f" % (name, sum(mid) / len(mid), 50.0 * down / n), flush=True)
    AMP_LEG, AMP_ARM, LEAN = 1.0, 1.0, 0.0


def main():
    global stride, ARM_OUT, FORE_OUT
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    only = args[args.index("--only") + 1].split(",") if "--only" in args else [c[0] for c in CAST]
    os.makedirs(OUT, exist_ok=True)
    for c in CAST:
        if c[0] not in only:
            continue
        clear()
        stride = STRIDE.get(c[9], 1.0)
        ARM_OUT, FORE_OUT = (0.30, 0.12) if c[9] == "churidar" else (0.10, 0.03)   # (clear of the kameez's flare)
        arm, objs = build(c)
        if c[9] == "churidar":                             # (the churidar suit: tools/humans/churidar.py)
            from churidar import churidar as dress_churidar
            objs += dress_churidar(objs[0], arm, objs, c[10], random.Random(c[11]))
        if "--walkstrip" in args:                          # (look at the walk first, export nothing)
            walk_strip(arm, objs, os.path.abspath(args[args.index("--walkstrip") + 1]))
            continue
        if c[0] in TEXTURED_LASHES:                       # (their faces move: blinks, the jaw, the lips)
            objs = face_rig(arm, objs)
        animate(arm)
        export(arm, objs, os.path.abspath(os.path.join(OUT, "story_%s.glb" % c[0])))
        if "--preview" in args:
            p = args[args.index("--preview") + 1]
            preview(arm, objs, os.path.abspath(p.replace(".jpg", "_%s.jpg" % c[0])))


if __name__ == "__main__":
    main()
