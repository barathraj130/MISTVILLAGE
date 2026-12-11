"""
The churidar suit (the user, 2026-12-07: every woman in the game who wore a saree wears one instead, Amma too): the
casual top as the kurti's bodice and sleeves in printed cotton, a panel carrying it on to below the knee that swings
with each leg, the suit's trousers as the churidar, a chiffon dupatta down the front from the shoulders (a plain
colour and an alpha, as glTF takes it; a border along both edges), flat sandals. Used by women.py (previews),
story_cast.py and crowd_cast.py (any member whose outfit is "churidar").
"""
import math

import bpy
from mathutils import Vector

import story_cast as SC
import street_people as SP


def _mat(name, col, rough=0.5, metal=0.0):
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


def default_spec(colour):
    """Leggings a pale neutral, the dupatta a light tint of the kurti's colour (as they're sold in sets)."""
    r, g, b = colour
    return {"bottom": (0.74 + r * 0.1, 0.66 + g * 0.1, 0.52 + b * 0.1),
            "dupatta": (0.55 + r * 0.4, 0.5 + g * 0.4, 0.45 + b * 0.4)}


def churidar(h, arm, objs, colour, rng, spec=None):
    """The churidar suit (the user, 2026-12-07: every woman in a saree wears one instead): the casual top becomes the
    kurti's bodice and sleeves in printed cotton, a fitted panel carries it on from the hips to below the knee (a
    little flare, slits at the sides), the suit's trousers are the churidar in a lighter colour, a dupatta lies over
    both shoulders (a U across the front, the two ends down the back), sandals. Returns the new objects."""
    import bmesh
    from mathutils.bvhtree import BVHTree
    spec = {**default_spec(colour), **(spec or {})}
    new = []
    kmat = SC.saree_material(colour, rng, "print")
    top = next((o for o in objs if o.type == 'MESH' and o.get("outfit") in ("modern_f", "churidar")), None)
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
    prof = SP.fit_profile([1.0, 0.94, 0.86, 0.78, 0.7, 0.62, 0.54, 0.505, 0.47], flare=0.06, ease=0.028)   # (room for a step, no bell)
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
            if z2 < 0.86 and abs(math.cos(i / segs * math.tau)) > 0.97:    # the side slits from the hip down (~14°
                continue                                                         #  each side: at ~4° the panels pulled
                                                                                 #  each other into a hoop over her lap)
            f = bm.faces.new((r1[i], r2[i], r2[j], r1[j]))
            f.material_index = 1 if z2 < 0.49 else 0          # (the hem's border band)
            for lp, (u, v) in zip(f.loops, ((i, z1), (i, z2), (i + 1, z2), (i + 1, z1))):
                lp[uv].uv = (u / segs * 4.0, v * 3.0)
    me = bpy.data.meshes.new("Kurti")
    bm.to_mesh(me)
    bm.free()
    ko = bpy.data.objects.new("Kurti", me)
    bpy.context.scene.collection.objects.link(ko)
    me.materials.append(kmat)
    me.materials.append(_mat("Kurti border", spec.get("border", (0.85, 0.66, 0.25)), 0.45, 0.25))   # (a zari-like band)
    for poly in me.polygons:
        poly.use_smooth = True
    new.append(ko)
    new += _ankle_gathers(top if top is not None else h, arm, spec.get("bottom"))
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
        for t in range(24):                                  # (fine enough to fold as cloth)
            u = t / 24.0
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
        across = 13                                        # (across the cloth: fine enough to fold)
        row = []
        for c in range(across):
            u = c / (across - 1)
            ripple = 0.006 * math.sin(u * math.pi * 3.0 + i * 0.35) * (0.3 if zf > 1.36 else 1.0)
            row.append(bm.verts.new(q + side * (u * 2.0 - 1.0) * w + out * ripple))
        if prev:
            for c in range(across - 1):
                f = bm.faces.new((prev[c], prev[c + 1], row[c + 1], row[c]))
                f.material_index = 1 if c in (0, 1, across - 3, across - 2) else 0   # (the border along both edges)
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
    _drape(do, [o for o in (h, top, ko) if o is not None], neck_z)
    new.append(do)
    # both take the body's own bone weights (nearest surface), and ride the rig
    hip_z = (arm.matrix_world @ arm.data.bones["thigh_l"].head_local).z
    sgn = 1.0 if arm.data.bones["thigh_l"].head_local.x > 0 else -1.0
    kg = {nm: ko.vertex_groups.new(name=nm) for nm in ("spine_01", "pelvis", "thigh_l", "thigh_r")}
    kcy = sum(v.co.y for v in ko.data.vertices) / max(len(ko.data.vertices), 1)   # (the kameez's own front-back middle)
    for v in ko.data.vertices:                             # (the kurti swings with each leg below the hips, as cloth does)
        up = max(0.0, min(1.0, (v.co.z - hip_z - 0.05) / 0.12))
        pel = max(0.0, min(1.0, (v.co.z - (hip_z - 0.12)) / 0.12)) * (1.0 - up)
        front = max(0.0, min(1.0, 0.5 + (kcy - v.co.y) / 0.04))   # (her front: -Y; the slits part the panels: the front
        share = 0.15 + 0.83 * front                        #  goes with her thighs, over the lap when she sits; the back
                                                           #  hangs from her hips behind. At 0.65 for both the back came
                                                           #  forward over the lap: a hoop)
        thigh = max(0.0, 1.0 - pel - up) * share
        pel += max(0.0, 1.0 - pel - up) * (1.0 - share)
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


def _ankle_gathers(legs, arm, colour):
    """The churidar's gathers: the long legs bunched in soft rings above each ankle (what gives it its name), on
    the calf bone."""
    out = []
    mat = SP.cloth("Churidar gathers", colour or (0.74, 0.66, 0.52), 0.8)
    bpy.context.view_layer.update()
    verts = [legs.matrix_world @ v.co for v in legs.data.vertices]   # (the leggings themselves, not the body's helpers)
    for sd, sgn in (("l", 1.0), ("r", -1.0)):
        calf = arm.data.bones.get("calf_" + sd)
        if calf is None:
            continue
        side = 1.0 if (arm.matrix_world @ calf.head_local).x > 0 else -1.0
        for k, z in enumerate((0.105, 0.12, 0.135, 0.15, 0.165, 0.18)):   # (close, touching: bunched cloth; 2.5 cm apart they read as a spring)
            band = [p for p in verts if abs(p.z - z) < 0.012 and p.x * side > 0.02]
            if not band:
                continue
            cx = sum(p.x for p in band) / len(band)
            cy = sum(p.y for p in band) / len(band)
            rs = sorted(((p.x - cx) ** 2 + (p.y - cy) ** 2) ** 0.5 for p in band)
            r = rs[int(len(rs) * 0.9)] + 0.003                 # (round the leg, not its stray points)
            if r > 0.08:                                       # (not a leg there: no ring)
                continue
            bpy.ops.mesh.primitive_torus_add(location=(cx, cy, z), major_radius=r, minor_radius=0.0085 + 0.0015 * (k % 2),
                                             major_segments=24, minor_segments=6)
            o = bpy.context.active_object
            o.name = "Gather_" + sd
            o.data.materials.append(mat)
            for poly in o.data.polygons:
                poly.use_smooth = True
            _on_bone(o, arm, "calf_" + sd)
            out.append(o)
    return out


def _drape(cloth, bodies, neck_z, frames=110):
    """Let the dupatta fall as cloth: held where it lies round the neck and on the shoulders, the rest settling under
    its own weight over her (Blender's cloth: light chiffon, soft bending), then kept as the shape it came to."""
    sc = bpy.context.scene
    pin = cloth.vertex_groups.new(name="pin")
    for v in cloth.data.vertices:
        w = max(0.0, min(1.0, (v.co.z - (neck_z - 0.035)) / 0.02))   # (round the neck and the shoulder tops: held)
        if w > 0.0:
            pin.add([v.index], w, 'REPLACE')
    cols = []
    for b in bodies:
        m = b.modifiers.new("dupatta_collision", 'COLLISION')
        b.collision.thickness_outer = 0.006
        b.collision.cloth_friction = 8.0
        cols.append(b)
    cm = cloth.modifiers.new("Cloth", 'CLOTH')
    st = cm.settings
    st.quality = 10
    st.mass = 0.08                                       # (chiffon: light)
    st.air_damping = 1.5
    st.tension_stiffness = 6.0
    st.compression_stiffness = 6.0
    st.shear_stiffness = 3.0
    st.bending_stiffness = 0.02                          # (soft: it folds)
    st.vertex_group_mass = "pin"
    cm.collision_settings.distance_min = 0.004
    cm.collision_settings.use_self_collision = False
    cm.point_cache.frame_start = 1
    cm.point_cache.frame_end = frames
    f0 = sc.frame_current
    for f in range(1, frames + 1):
        sc.frame_set(f)
    deps = bpy.context.evaluated_depsgraph_get()
    shaped = bpy.data.meshes.new_from_object(cloth.evaluated_get(deps), preserve_all_data_layers=True, depsgraph=deps)
    old = cloth.data
    cloth.modifiers.remove(cm)
    cloth.vertex_groups.remove(pin)                      # (before the new shape: it has no groups of its own)
    cloth.data = shaped
    for mat in old.materials:
        if mat.name not in [m.name for m in shaped.materials if m]:
            shaped.materials.append(mat)
    for b in cols:
        b.modifiers.remove(b.modifiers["dupatta_collision"])
    sc.frame_set(f0)
    print("CHURIDAR dupatta draped (%d frames)" % frames, flush=True)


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


