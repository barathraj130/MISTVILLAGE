"""
Four women of Coimbatore for review (docs: the women brief; nothing in the game uses them until approved): each her
own person (age, face, skin, height, hair, clothes, what she wears with them), built the way the story cast is
(story_cast.py: MakeHuman bodies, the game rig and its clips, faces that move) with the saree worn as it is
(story_cast.SAREE_V2: front pleats fanning open, a soft flare and folds, skin at the midriff; quality.LIGHT_PALLU: a
lighter pallu that falls) and a woman's own things: her hair (buns and braids from MakeHuman's CC0 hair01 pack,
docs/DATA_SOURCES.md), jasmine, a bindi, earrings, a chain, bangles. Exported to godot/assets/people/preview/woman_<key>.glb for tests/women_preview.gd.
    Blender -b --python tools/humans/women.py -- [--only meena,lakshmi]
"""
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import story_cast as SC  # noqa: E402
import street_people as SP  # noqa: E402
import quality as Q  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "godot", "assets", "people", "preview")
# key, years, weight, muscle, height, skin, hair, outfit, colour, face seed, weave, her things
WOMEN = [
    ("meena", 21, 0.44, 0.35, 0.5, "cutoff3d_indian_female_enhanced", "ponytail01", "kurti", (0.15, 0.45, 0.55), 2101, None,
     {"bindi": 0.6, "earrings": "studs"}),
    ("lakshmi", 33, 0.5, 0.38, 0.46, "cutoff3d_indian_female_skin", "rehmanpolanski_hair_bun_brown", "saree", (0.55, 0.62, 0.78), 2102, "cotton",
     {"hair_black": True, "bindi": 0.8, "earrings": "studs", "chain": True, "bangles": 2}),
    ("valli", 47, 0.62, 0.4, 0.4, "middleage_african_female", "elvs_french_braid_variation", "saree", (0.12, 0.42, 0.22), 2103, "stripes",
     {"hair_black": True, "jasmine": "braid", "bindi": 1.0, "earrings": "drops", "bangles": 4}),
    ("amma_churidar", 57, 0.68, 0.36, 0.4, "cutoff3d_indian_female_skin", "rehmanpolanski_hair_bun_brown", "churidar",
     (0.55, 0.1, 0.15), 505, None,
     {"hair_black": True, "jasmine": "bun", "bindi": 0.8, "earrings": "studs", "chain": True, "bangles": 2,
      "bottom": (0.72, 0.62, 0.48), "dupatta": (0.88, 0.7, 0.42)}),
    ("paati", 68, 0.55, 0.3, 0.36, "old_african_female", "elvs_reverse_french_braid_bun", "saree", (0.55, 0.06, 0.12), 2104, "kanchi",
     {"grey": True, "bindi": 1.0, "earrings": "drops", "chain": True, "bangles": 2}),
]


def _mat(name, col, rough=0.5, metal=0.0, emit=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*col, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    return m


def _on_bone(o, arm, bone):
    mw = o.matrix_world.copy()
    o.parent = arm
    o.parent_type = 'BONE'
    o.parent_bone = bone
    o.matrix_world = mw


def _sphere(name, at, r, mat, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=at, segments=16, ring_count=10)
    o = bpy.context.active_object
    o.name = name
    o.scale = scale
    o.data.materials.append(mat)
    bpy.ops.object.shade_smooth()
    bpy.ops.object.transform_apply(scale=True)
    return o


def _torus(name, at, R, r, mat, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, location=at, rotation=rot, major_segments=24, minor_segments=8)
    o = bpy.context.active_object
    o.name = name
    o.data.materials.append(mat)
    bpy.ops.object.shade_smooth()
    return o


def things(h, arm, spec, hair_obj):
    """Her own things, each on the bone it moves with."""
    lm = Q.landmarks(h)
    nose, cx = lm["nose"], lm["cx"]
    eye_z = lm["eye_z"]
    back_y = nose.y + 0.185                             # the back of her head (she faces -Y)
    out = []
    gold = _mat("Gold", (0.95, 0.7, 0.3), 0.25, 1.0)
    if spec.get("bindi"):                               # a small red dot between the brows, a little above
        b = _sphere("Bindi", Vector((cx, nose.y + 0.016, eye_z + 0.028)), 0.0045 * float(spec["bindi"]) + 0.002,
                    _mat("Bindi", (0.62, 0.03, 0.06), 0.4), (1, 0.35, 1))
        _on_bone(b, arm, "head")
        out.append(b)
    if spec.get("earrings"):
        for s in (-1, 1):
            at = Vector((cx + s * 0.071, nose.y + 0.088, eye_z - 0.04))
            e = _sphere("Earring", at, 0.0055, gold) if spec["earrings"] == "studs" else \
                _sphere("Earring", at + Vector((0, 0, -0.012)), 0.006, gold, (1, 1, 1.8))
            _on_bone(e, arm, "head")
            out.append(e)
    if spec.get("chain"):                               # a thin gold chain round the base of the neck
        c = _torus("Chain", Vector((cx, nose.y + 0.075, lm["chin_z"] - 0.07)), 0.068, 0.0022, gold, (math.radians(-18), 0, 0))
        c.scale = (1.0, 0.85, 1.0)
        _on_bone(c, arm, "spine_03")
        out.append(c)
    for side in ("l", "r")[: 2 if spec.get("bangles") else 0]:   # glass and gold bangles at each wrist
        hb = arm.data.bones["hand_" + side]
        wrist = arm.matrix_world @ hb.head_local
        fore = (arm.matrix_world @ hb.head_local) - (arm.matrix_world @ arm.data.bones["lowerarm_" + side].head_local)
        rot = Vector((0, 0, 1)).rotation_difference(fore.normalized()).to_euler()
        for k in range(int(spec["bangles"])):
            col = (0.75, 0.12, 0.12) if k % 2 else (0.95, 0.7, 0.3)
            m = _mat("Bangle", col, 0.25, 1.0 if k % 2 == 0 else 0.0)
            b = _torus("Bangle", wrist - fore.normalized() * (0.02 + 0.008 * k), 0.033, 0.0025, m, rot)
            _on_bone(b, arm, "lowerarm_" + side)
            out.append(b)
    hair_mat = Q._hair_material("Bun hair", 0.95, 0.85 if spec.get("grey") else 0.0)
    if spec.get("bun"):                                 # the low knot at the nape (kondai)
        bun = _sphere("Bun", Vector((cx, back_y + 0.012, eye_z - 0.05)), 0.05, hair_mat, (1.0, 0.75, 0.85))
        _on_bone(bun, arm, "head")
        out.append(bun)
    if spec.get("grey") and hair_obj is not None:       # (the CC0 hair01 styles come brown or coloured: recoloured)
        SC.hair_colour(hair_obj, (0.62, 0.6, 0.57))
    elif spec.get("hair_black") and hair_obj is not None:
        SC.hair_colour(hair_obj, (0.05, 0.04, 0.035))
    if spec.get("jasmine"):                             # a string of jasmine buds: round the bun, or down the braid
        white = _mat("Jasmine", (0.97, 0.97, 0.92), 0.6)
        pts = []
        if spec["jasmine"] == "bun":
            for k in range(18):
                a = k / 18 * math.tau
                pts.append(Vector((cx + math.cos(a) * 0.055, back_y + 0.018 + math.sin(a) * 0.012, eye_z - 0.05 + math.sin(a) * 0.04)))
        else:
            for k in range(16):
                t = k / 15
                pts.append(Vector((cx + 0.012 * math.sin(t * 3.0), back_y + 0.035 + 0.01 * t, eye_z + 0.04 - 0.16 * t)))   # (on the hair)
        for p in pts:
            j = _sphere("Jasmine", p, 0.0075, white, (1, 1, 1.3))
            _on_bone(j, arm, "head")
            out.append(j)
    return out


def kurti(h, arm, colour, rng):
    """A kurti over the suit's trousers (leggings): a tunic from the waist to the knee, a little flare, slits at the
    sides, skinned to the hips and thighs like the saree."""
    import bmesh
    bpy.context.view_layer.update()
    gi = h.vertex_groups.find("body")
    bv = [tuple(h.matrix_world @ v.co) for v in h.data.vertices if (gi < 0 or any(g.group == gi for g in v.groups))
          and 0.55 < (h.matrix_world @ v.co).z < 1.25 and abs((h.matrix_world @ v.co).x) < 0.19]   # (the torso and hips, not the arms)
    SP.BODY.update({"verts": bv, "obj": h, "top": None, "quality": False, "rng": rng})
    cy = SP.BODY["cy"] = sum(v[1] for v in bv) / max(len(bv), 1)
    prof = SP.fit_profile([1.2, 1.12, 1.02, 0.92, 0.82, 0.72, 0.62], flare=0.03, ease=0.012)
    segs = 96
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    rings = []
    for rx, z, k in prof:
        ring = [bm.verts.new((math.cos(i / segs * math.tau) * rx, cy + math.sin(i / segs * math.tau) * rx * k, z)) for i in range(segs)]
        rings.append((ring, z))
    for (r1, z1), (r2, z2) in zip(rings, rings[1:]):
        for i in range(segs):
            j = (i + 1) % segs
            a = i / segs * math.tau
            if z2 < 0.95 and (abs(math.cos(a)) > 0.985):    # the side slits below the hips
                continue
            f = bm.faces.new((r1[i], r2[i], r2[j], r1[j]))
            for lp, (u, v) in zip(f.loops, ((i, z1), (i, z2), (i + 1, z2), (i + 1, z1))):
                lp[uv].uv = (u / segs * 4.0, v * 3.0)
    me = bpy.data.meshes.new("Kurti")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("Kurti", me)
    bpy.context.scene.collection.objects.link(o)
    me.materials.append(SC.saree_material(colour, rng, "print"))   # (printed cotton: small motifs, no borders)
    for p in me.polygons:
        p.use_smooth = True
    hip_z = (arm.matrix_world @ arm.data.bones["thigh_l"].head_local).z
    sgn = 1.0 if arm.data.bones["thigh_l"].head_local.x > 0 else -1.0
    g = {n: o.vertex_groups.new(name=n) for n in ("spine_01", "pelvis", "thigh_l", "thigh_r")}
    for v in me.vertices:
        up = max(0.0, min(1.0, (v.co.z - hip_z - 0.05) / 0.12))
        pel = max(0.0, min(1.0, (v.co.z - (hip_z - 0.08)) / 0.1)) * (1.0 - up)
        thigh = (1.0 - pel - up)
        side = max(0.0, min(1.0, 0.5 + 1.4 * sgn * v.co.x / 0.2))
        g["spine_01"].add([v.index], up, 'REPLACE')
        g["pelvis"].add([v.index], pel, 'REPLACE')
        g["thigh_l"].add([v.index], max(thigh, 0.0) * side, 'REPLACE')
        g["thigh_r"].add([v.index], max(thigh, 0.0) * (1.0 - side), 'REPLACE')
    o.parent = arm
    o.modifiers.new("Armature", 'ARMATURE').object = arm
    return o


def churidar(h, arm, objs, colour, rng, spec):
    """The churidar suit (the user, 2026-12-07: every woman in a saree wears one instead): the casual top becomes the
    kurti's bodice and sleeves in printed cotton, a fitted panel carries it on from the hips to below the knee (a
    little flare, slits at the sides), the suit's trousers are the churidar in a lighter colour, a dupatta lies over
    both shoulders (a U across the front, the two ends down the back), sandals. Returns the new objects."""
    import bmesh
    from mathutils.bvhtree import BVHTree
    new = []
    kmat = SC.saree_material(colour, rng, "print")
    top = next((o for o in objs if o.type == 'MESH' and o.get("outfit") == "modern_f"), None)
    if top is not None:                                    # bodice and sleeves in the kurti's cloth; legs the churidar's
        me = top.data
        me.materials.clear()
        me.materials.append(kmat)
        me.materials.append(SP.cloth("Churidar", spec.get("bottom", (0.9, 0.86, 0.76)), 0.8))
        for poly in me.polygons:
            zc = sum(me.vertices[i].co.z for i in poly.vertices) / len(poly.vertices)
            poly.material_index = 1 if zc < 0.93 else 0
    # the kurti below the top's hem, to just under the knee
    bpy.context.view_layer.update()
    gi = h.vertex_groups.find("body")
    bv = [tuple(h.matrix_world @ v.co) for v in h.data.vertices if (gi < 0 or any(g.group == gi for g in v.groups))
          and 0.35 < (h.matrix_world @ v.co).z < 1.1 and abs((h.matrix_world @ v.co).x) < 0.2]
    SP.BODY.update({"verts": bv, "obj": h, "top": None, "quality": False, "rng": rng})
    cy = SP.BODY["cy"] = sum(v[1] for v in bv) / max(len(bv), 1)
    prof = SP.fit_profile([1.0, 0.94, 0.86, 0.78, 0.7, 0.62, 0.54, 0.47], flare=0.06, ease=0.028)   # (room for a step, no bell)
    segs = 96
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    rings = []
    for rx, z, k in prof:
        rings.append(([bm.verts.new((math.cos(i / segs * math.tau) * rx, cy + math.sin(i / segs * math.tau) * rx * k, z))
                       for i in range(segs)], z))
    for (r1, z1), (r2, z2) in zip(rings, rings[1:]):
        for i in range(segs):
            j = (i + 1) % segs
            if z2 < 0.86 and abs(math.cos(i / segs * math.tau)) > 0.985:   # the side slits from the hip down
                continue
            f = bm.faces.new((r1[i], r2[i], r2[j], r1[j]))
            for lp, (u, v) in zip(f.loops, ((i, z1), (i, z2), (i + 1, z2), (i + 1, z1))):
                lp[uv].uv = (u / segs * 4.0, v * 3.0)
    me = bpy.data.meshes.new("Kurti")
    bm.to_mesh(me)
    bm.free()
    ko = bpy.data.objects.new("Kurti", me)
    bpy.context.scene.collection.objects.link(ko)
    me.materials.append(kmat)
    for poly in me.polygons:
        poly.use_smooth = True
    new.append(ko)
    # the dupatta: a light ribbon laid on the body, over both shoulders
    deps = bpy.context.evaluated_depsgraph_get()
    tree = BVHTree.FromObject(top if top is not None else h, deps)   # (on the top she wears, not under it)
    btree = BVHTree.FromObject(h, deps)
    sx = max(abs(v[0]) for v in bv if 0.9 < v[2] < 1.05) if bv else 0.17
    # worn with both ends down the front from the shoulders, the middle gathered behind the neck
    path = [(0.085, -0.16, 0.98), (0.09, -0.155, 1.08), (0.1, -0.14, 1.2), (0.11, -0.1, 1.32), (0.115, -0.03, 1.42),
            (0.08, 0.05, 1.44), (0.0, 0.075, 1.43), (-0.08, 0.05, 1.44), (-0.115, -0.03, 1.42), (-0.11, -0.1, 1.32),
            (-0.1, -0.14, 1.2), (-0.09, -0.155, 1.08), (-0.085, -0.16, 0.98)]
    hz = max((v[2] for v in bv), default=1.1)
    neck_z = (arm.matrix_world @ arm.data.bones["neck_01"].head_local).z if "neck_01" in arm.data.bones else 1.43
    kz = neck_z / 1.43
    pts = [Vector((x * (1.0 + 0.0 * sx), cy + y, z * kz)) for x, y, z in path]
    dense = []
    for a in range(len(pts) - 1):                            # Catmull-Rom through the points
        p0, p1, p2, p3 = pts[max(a - 1, 0)], pts[a], pts[a + 1], pts[min(a + 2, len(pts) - 1)]
        for t in range(10):
            u = t / 10.0
            dense.append(0.5 * ((2 * p1) + (-p0 + p2) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u * u + (-p0 + 3 * p1 - 3 * p2 + p3) * u * u * u))
    dense.append(pts[-1])
    off = 0.02
    def onto(q):                                           # (out of the body and the top: on them, never in)
        for tr in (btree, tree):
            loc, nrm, _i, d = tr.find_nearest(q)
            if loc is not None and (d < off or (q - loc).dot(nrm) < 0.0):
                q = loc + nrm * off
        return q
    fit = [onto(q) for q in dense]
    for _it in range(10):                                  # (smoothed: no kinks where it meets the bust or shoulder)
        fit = [fit[0]] + [onto((fit[i - 1] + fit[i] * 2.0 + fit[i + 1]) * 0.25) for i in range(1, len(fit) - 1)] + [fit[-1]]
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    prev = None
    prev_side = None
    n = len(fit)
    for i, q in enumerate(fit):
        tng = (fit[min(i + 1, n - 1)] - fit[max(i - 1, 0)]).normalized()
        loc, nrm, _i, _d = tree.find_nearest(q)
        out = (q - loc).normalized() if loc is not None and (q - loc).length > 1e-4 else Vector((0, -1, 0))
        side = tng.cross(out).normalized()
        if prev_side is not None and side.dot(prev_side) < 0.0:   # (never flipping over: the same face out all along)
            side = -side
        prev_side = side
        zf = q.z / kz
        w = 0.03 if zf > 1.36 else (0.085 if zf < 1.15 else 0.06)  # (gathered round the neck, a hand's width below)
        across = 7                                         # (across the cloth: soft ripples, the folds of chiffon)
        row = []
        for c in range(across):
            u = c / (across - 1)
            ripple = 0.006 * math.sin(u * math.pi * 3.0 + i * 0.35) * (0.3 if zf > 1.36 else 1.0)
            row.append(bm.verts.new(q + side * (u * 2.0 - 1.0) * w + out * ripple))
        if prev:
            for c in range(across - 1):
                f = bm.faces.new((prev[c], prev[c + 1], row[c + 1], row[c]))
                f.material_index = 1 if c in (0, across - 2) else 0     # (the border along both long edges)
                for lp, (uu, vv) in zip(f.loops, ((c, i - 1), (c + 1, i - 1), (c + 1, i), (c, i))):
                    lp[uv].uv = (uu / (across - 1), vv / 20.0)
        prev = row
    me = bpy.data.meshes.new("Dupatta")
    bm.to_mesh(me)
    bm.free()
    do = bpy.data.objects.new("Dupatta", me)
    bpy.context.scene.collection.objects.link(do)
    me.materials.append(_chiffon("Dupatta", spec.get("dupatta", (0.88, 0.7, 0.42)), 0.78))
    me.materials.append(_chiffon("Dupatta border", tuple(c * 0.85 for c in colour), 0.95))
    for poly in me.polygons:
        poly.use_smooth = True
    new.append(do)
    # both take the body's own bone weights (nearest surface), and ride the rig
    hip_z = (arm.matrix_world @ arm.data.bones["thigh_l"].head_local).z
    sgn = 1.0 if arm.data.bones["thigh_l"].head_local.x > 0 else -1.0
    kg = {nm: ko.vertex_groups.new(name=nm) for nm in ("spine_01", "pelvis", "thigh_l", "thigh_r")}
    for v in ko.data.vertices:                             # (the kurti swings with each leg below the hips, as cloth does)
        up = max(0.0, min(1.0, (v.co.z - hip_z - 0.05) / 0.12))
        pel = max(0.0, min(1.0, (v.co.z - (hip_z - 0.12)) / 0.12)) * (1.0 - up)
        thigh = max(0.0, 1.0 - pel - up) * 0.65
        pel += max(0.0, 1.0 - pel - up) * 0.35
        side = max(0.0, min(1.0, 0.5 + 1.6 * sgn * v.co.x / 0.2))
        kg["spine_01"].add([v.index], up, 'REPLACE')
        kg["pelvis"].add([v.index], pel, 'REPLACE')
        kg["thigh_l"].add([v.index], thigh * side, 'REPLACE')
        kg["thigh_r"].add([v.index], thigh * (1.0 - side), 'REPLACE')
    ko.parent = arm
    ko.modifiers.new("Armature", 'ARMATURE').object = arm
    for o in (do,):
        for vg in h.vertex_groups:
            if not o.vertex_groups.get(vg.name):
                o.vertex_groups.new(name=vg.name)
        dt = o.modifiers.new("w", 'DATA_TRANSFER')
        dt.object = h
        dt.use_vert_data = True
        dt.data_types_verts = {'VGROUP_WEIGHTS'}
        dt.vert_mapping = 'NEAREST'                        # (one body point's weights: blends gave too many bones)
        dt.layers_vgroup_select_src = 'ALL'
        dt.layers_vgroup_select_dst = 'NAME'
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.select_all(action='DESELECT')
        o.select_set(True)
        bpy.ops.object.modifier_apply(modifier="w")
        keep = ({"pelvis", "spine_01", "spine_02", "thigh_l", "thigh_r"} if o is ko else
                {"spine_02", "spine_03", "neck_01"})   # (not the collarbones: they swing it out. The arms beside her hips and the
        for vg in list(o.vertex_groups):                   #  head by her shoulders aren't what the cloth follows)
            if vg.name not in keep:
                o.vertex_groups.remove(vg)
        fallback = o.vertex_groups.get("pelvis" if o is ko else "spine_03") or o.vertex_groups.new(name="pelvis" if o is ko else "spine_03")
        for v in o.data.vertices:                          # (a vertex left with nothing: the trunk)
            if sum(g.weight for g in v.groups) < 0.05:
                fallback.add([v.index], 1.0, 'REPLACE')
        bpy.ops.object.vertex_group_limit_total(group_select_mode='ALL', limit=4)
        bpy.ops.object.vertex_group_normalize_all(group_select_mode='ALL', lock_active=False)
        o.parent = arm
        o.modifiers.new("Armature", 'ARMATURE').object = arm
    new += _sandals(h, arm, rng)
    return new


def _chiffon(name, col, alpha):
    """Light chiffon, as the game can take it (glTF: a plain colour and an alpha, no node mixing): a little
    see-through, soft sheen, both sides drawn."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*col, 1)
    p.inputs["Roughness"].default_value = 0.5
    p.inputs["Alpha"].default_value = alpha
    if hasattr(m, "surface_render_method"):
        m.surface_render_method = 'BLENDED'
    if hasattr(m, "blend_method"):
        try:
            m.blend_method = 'BLEND'
        except Exception:                                   # noqa: BLE001
            pass
    m.use_backface_culling = False
    return m


def _sandals(h, arm, rng):
    """Flat sandals (chappals): a thin sole under each foot, a strap over the toes and one round the heel, on the foot
    bone; the feet bare otherwise, as in Coimbatore (no closed shoes)."""
    out = []
    col = [(0.32, 0.2, 0.12), (0.12, 0.1, 0.09), (0.55, 0.42, 0.3)][rng.randrange(3)]
    mat = _mat("Sandal", col, 0.6)
    bpy.context.view_layer.update()
    for sd in ("l", "r"):
        foot = arm.data.bones.get("foot_" + sd)
        ball = arm.data.bones.get("ball_" + sd)
        if foot is None:
            continue
        heel = arm.matrix_world @ foot.head_local
        toe = arm.matrix_world @ (ball.tail_local if ball else foot.tail_local)
        fwd = Vector((toe.x - heel.x, toe.y - heel.y, 0.0))
        ln = fwd.length + 0.07
        fwd.normalize()
        mid = Vector(((heel.x + toe.x) / 2 + fwd.x * 0.02, (heel.y + toe.y) / 2 + fwd.y * 0.02, 0.006))
        ang = math.atan2(fwd.x, -fwd.y)
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=mid)
        sole = bpy.context.active_object
        sole.name = "Sandal_" + sd
        sole.scale = (0.085, ln, 0.012)
        sole.rotation_euler = (0, 0, -ang)
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        sole.data.materials.append(mat)
        out.append(sole)
        for k, (along, r) in enumerate(((0.22, 0.047),)):   # (one strap over the front of the foot)
            c = mid + fwd * (ln * along) + Vector((0, 0, 0.012))
            bpy.ops.mesh.primitive_torus_add(location=c, major_radius=r, minor_radius=0.006, major_segments=20, minor_segments=6)
            st = bpy.context.active_object
            st.name = "Strap_" + sd
            st.rotation_euler = (math.pi / 2, 0, -ang)        # (a ring across the foot, its lower half in the sole)
            st.scale = (1.0, 0.55, 1.0)                       # (flattened to lie over the foot, not a hoop)
            bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
            st.data.materials.append(mat)
            out.append(st)
    for o in out:
        _on_bone(o, arm, "foot_" + o.name.split("_")[1][0])
    return out


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    only = args[args.index("--only") + 1].split(",") if "--only" in args else [w[0] for w in WOMEN]
    os.makedirs(OUT, exist_ok=True)
    SC.SAREE_V2 = True
    Q.LIGHT_PALLU = True
    for w in WOMEN:
        key, yrs, wt, mu, hgt, skin, hair, outfit, colour, seed, weave, spec = w
        if key not in only:
            continue
        SC.clear()
        SC.TEXTURED_LASHES = tuple(set(SC.TEXTURED_LASHES) | {key})
        SC.SAREE_STYLE_FORCE = weave
        SC.stride = SC.STRIDE.get("saree" if outfit == "saree" else "trousers", 1.0)
        arm, objs = SC.build((key, 0.0, yrs, wt, mu, hgt, skin, hair, "mindfront_eyebrows_08",
                              "saree" if outfit == "saree" else "modern_f", colour, seed))
        hair_obj = next((o for o in objs if o.type == 'MESH' and (hair in o.name or "hair" in o.name.lower())), None)
        if outfit == "kurti":
            objs.append(kurti(objs[0], arm, colour, random.Random(seed)))
        elif outfit == "churidar":
            objs += churidar(objs[0], arm, objs, colour, random.Random(seed), spec)
        objs = SC.face_rig(arm, objs)
        objs += things(objs[0], arm, spec, hair_obj)
        SC.animate(arm)
        SC.export(arm, objs, os.path.abspath(os.path.join(OUT, "woman_%s.glb" % key)))
    print("WOMEN done", flush=True)


if __name__ == "__main__":
    main()
