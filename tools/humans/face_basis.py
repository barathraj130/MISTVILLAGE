"""
The faces of the city's people as data (the 150+ unique faces brief): one bust per sex and age band carrying every
MakeHuman face target as a shape key (106: nose, mouth, chin, cheeks, forehead, eyes, brows, head shape, ears,
neck), so a face is a set of weights (godot/story/faces.json, scripts/people/faces.gd), not a model of its own.
The eyes, brows and hair are their own meshes: each face key is carried onto them too (a Surface Deform bound to
the head, read back with the key on), so a wider brow or a longer head moves the brows and the hair with it, and
the eyes sit in their sockets.

    Blender -b --python tools/humans/face_basis.py -- [--only m_mid] [--out DIR]

Writes godot/assets/people/faces/face_<sex>_<band>.glb: the bust (head, neck, shoulders), the eyes, the brows,
the hairstyles (all in the file, one shown at a time by faces.gd), and a moustache on the men's. Reads
story_cast.py, street_people.py and quality.py without changing them.
"""
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import quality as Q  # noqa: E402
import story_cast as SC  # noqa: E402
import street_people as SP  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "godot", "assets", "people", "faces")
# sex, band, years, weight, skin, brows, hairstyles
BUSTS = [
    ("m", "young", 24, 0.48, "young_african_male", "mindfront_eyebrows_03", ["short02", "short04", "short01"]),
    ("m", "mid", 42, 0.6, "middleage_african_male", "eyebrow004", ["short02", "short04", "short01"]),
    ("m", "old", 66, 0.55, "old_african_male", "eyebrow004", ["short01", "short04"]),
    ("w", "young", 23, 0.45, "young_african_female", "mindfront_eyebrows_10", ["braid01", "ponytail01", "long01", "bob02"]),
    ("w", "mid", 40, 0.58, "middleage_african_female", "mindfront_eyebrows_08", ["braid01", "long01", "bob02"]),
    ("w", "old", 64, 0.6, "old_african_female", "mindfront_eyebrows_08", ["braid01", "bob02"]),
]
# which face keys each kind of piece follows (the rest leave it where it is)
FOLLOW = {
    "eyes": ("eyes",),
    "brows": ("eyebrows", "eyes", "forehead", "head"),
    "hair": ("head", "forehead", "ears"),
    "moustache": ("mouth", "nose", "chin"),
}


def face_keys(h):
    """Every face target, each direction, as a shape key at 0 on the body (whose basis is its body shape now)."""
    root = Q._targets_root()
    groups = {}
    for group, pats in Q.FACE_PAIRS.items():
        for pat in pats:
            for names in Q._expand(pat):
                for nm in names:
                    p = os.path.join(root, group, nm + ".target.gz")
                    if os.path.exists(p):
                        SP.TS.load_target(h, p, weight=0.0, name=nm)
                        groups[nm] = group
    return groups


def bake_basis(o):
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    if o.data.shape_keys:
        bpy.ops.object.shape_key_remove(all=True, apply_mix=True)


def carry_keys(body, piece, keys):
    """The body's face keys onto a piece (eyes, brows, hair): bound to the body as it is, then each key turned on in
    turn and the piece's deformed shape kept as its own key of the same name."""
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active = piece
    piece.select_set(True)
    for m in list(piece.modifiers):
        piece.modifiers.remove(m)
    sd = piece.modifiers.new("Follow", 'SURFACE_DEFORM')
    sd.target = body
    sd.falloff = 4.0
    bpy.ops.object.surfacedeform_bind(modifier="Follow")
    if not piece.data.shape_keys:
        piece.shape_key_add(name="Basis", from_mix=False)
    kb = body.data.shape_keys.key_blocks
    dg = bpy.context.evaluated_depsgraph_get()
    n = 0
    for k in keys:
        kb[k].value = 1.0
        dg.update()
        ev = piece.evaluated_get(dg)
        co = [v.co.copy() for v in ev.data.vertices]
        kb[k].value = 0.0
        sk = piece.shape_key_add(name=k, from_mix=False)
        moved = 0.0
        for i, c in enumerate(co):
            moved = max(moved, (c - piece.data.vertices[i].co).length)
            sk.data[i].co = c
        if moved < 1e-5:                                        # (a key that doesn't reach it: not kept)
            piece.shape_key_remove(sk)
        else:
            n += 1
    piece.modifiers.remove(sd)
    return n


def bust_cut(h, pieces):
    """Down to a bust: the body's vertices below the shoulders taken away (the keys go with them)."""
    import bmesh
    body_g = h.vertex_groups.get("body")
    keep = set()
    if body_g is not None:                                      # (MakeHuman's helpers, the skirt, tights, hair guides
        for v in h.data.vertices:                               #  and joint cubes, are outside "body": its mask hid
            for e in v.groups:                                  #  them, and the mask is gone, so they go too)
                if e.group == body_g.index and e.weight > 0.5:
                    keep.add(v.index)
    top = max(h.data.vertices[i].co.z for i in keep) if keep else max(v.co.z for v in h.data.vertices)
    cut = top - 0.42
    bm = bmesh.new()
    bm.from_mesh(h.data)
    bm.verts.ensure_lookup_table()
    gone = [v for v in bm.verts if v.co.z < cut or (keep and v.index not in keep)]
    bmesh.ops.delete(bm, geom=gone, context='VERTS')
    bm.to_mesh(h.data)
    bm.free()
    return cut


def build(spec):
    sex, band, yrs, weight, skin, brows, hairs = spec
    SC.clear()
    h = SP.HS.create_human()
    h.name = "Head"
    g = 1.0 if sex == "m" else 0.0
    for k, v in (("gender", g), ("age", SP.age(yrs)), ("weight", weight), ("muscle", 0.5 if sex == "m" else 0.4),
                 ("height", 0.5), ("african", 0.45), ("asian", 0.13), ("caucasian", 0.42)):
        SP.HOP.set_value(k, v, entity_reference=h)
    SP.TS.reapply_macro_details(h)
    bake_basis(h)
    groups = face_keys(h)
    sk = SP.asset(skin + ".mhmat", "skins")
    if sk:
        SP.HS.set_character_skin(sk, h, skin_type="MAKESKIN")
    pieces = []
    for sub, fname, typ, kind in (("eyes", "low-poly.mhclo", "Eyes", "eyes"), ("eyebrows", brows + ".mhclo", "Eyebrows", "brows")):
        p = SP.asset(fname, sub)
        if p:
            o = SP.HS.add_mhclo_asset(p, h, asset_type=typ, subdiv_levels=0, material_type="MAKESKIN")
            o.name = {"eyes": "Eyes", "brows": "Brows"}[kind]
            pieces.append((o, kind))
    for hn in hairs:
        p = SP.asset(hn + ".mhclo", "hair")
        if p:
            o = SP.HS.add_mhclo_asset(p, h, asset_type="Hair", subdiv_levels=0, material_type="MAKESKIN")
            SC.hair_colour(o, (0.05, 0.04, 0.035) if yrs < 55 else (0.42, 0.41, 0.39))
            o.name = "Hair_" + hn
            pieces.append((o, "hair"))
    if sex == "m":
        mo = SC.moustache(h, (0.07, 0.065, 0.06) if yrs < 55 else (0.5, 0.49, 0.47), 0.9)
        if mo is not None:
            mo.name = "Moustache"
            pieces.append((mo, "moustache"))
    for m in list(h.modifiers):                                 # (the body's own masks under its clothes: none here)
        h.modifiers.remove(m)
    for o, kind in pieces:
        keys = [k for k, grp in groups.items() if grp in FOLLOW[kind]]
        n = carry_keys(h, o, keys)
        print("FACES %s_%s %s: %d of the face keys carried" % (sex, band, o.name, n), flush=True)
    bust_cut(h, pieces)
    kb = h.data.shape_keys.key_blocks
    print("FACES %s_%s bust: %d vertices, %d face keys" % (sex, band, len(h.data.vertices), len(kb) - 1), flush=True)
    for img in bpy.data.images:                                 # (1024 px: a face's texture close up, not more)
        if img.size[0] > 1024:
            img.scale(1024, max(1, int(1024 * img.size[1] / max(img.size[0], 1))))
    objs = [h] + [o for o, _k in pieces]
    os.makedirs(OUT, exist_ok=True)
    path = os.path.abspath(os.path.join(OUT, "face_%s_%s.glb" % (sex, band)))
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_morph=True,
                              export_morph_normal=False, export_apply=False, export_skins=False,
                              export_animations=False, export_image_format='JPEG')
    print("FACES wrote %s (%.1f MB)" % (path, os.path.getsize(path) / 1e6), flush=True)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    only = args[args.index("--only") + 1].split(",") if "--only" in args else None
    global OUT
    if "--out" in args:
        OUT = args[args.index("--out") + 1]
    for b in BUSTS:
        if only and "%s_%s" % (b[0], b[1]) not in only:
            continue
        build(b)


if __name__ == "__main__":
    main()
