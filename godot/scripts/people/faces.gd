extends RefCounted
## The faces of the city's people (the 150+ unique faces brief): each one a FaceProfile, data on a shared bust, not a
## model of its own. The busts (tools/humans/face_basis.py → assets/people/faces/face_<sex>_<band>.glb) carry every
## MakeHuman face target as a blend shape; a profile is which way and how far each feature goes, its skin tone, its
## hairstyle and colour, a moustache or not:
##   {"id": "m_mid_007", "sex": "m"|"w", "band": "young"|"mid"|"old", "w": {pair: signed weight}, "skin": float,
##    "hair": "short02", "grey": float, "moustache": bool}
## A pair is a feature's two directions ("nose-hump" ← "nose-hump-decr" / "nose-hump-incr"; left and right together:
## the faces are symmetric), its weight −1..1: negative the first direction, positive the second.
##
## How 150 are made different, not just numbered: for each bust (sex and age band), thousands of candidate faces are
## drawn, and the ones kept are picked one at a time as the candidate farthest from every face already kept (the
## distance: the root-mean-square movement, mm, of the face's own vertices between two faces: geometry, not
## the id). So the closest two faces of a group are as far apart as that many faces can be; tests/faces_gallery.gd
## measures every pair and shows the closest ones side by side.
##
##   Faces.generate() → Array of profiles (deterministic: the same 150 every time)
##   Faces.apply(bust: Node3D, profile)   the weights, hair, moustache and skin set on an instanced bust
##   Faces.distance(a, b) → mm           how far apart two faces' shapes (shape_vec) are

const BUSTS := "res://assets/people/faces/face_%s_%s.glb"
const PLAN := {"m_young": 26, "m_mid": 28, "m_old": 26, "w_young": 24, "w_mid": 24, "w_old": 22}   # 150: 80 men, 70 women
const HAIRS := {"m_young": ["short02", "short04", "short01"], "m_mid": ["short02", "short04", "short01"], "m_old": ["short01", "short04"],
	"w_young": ["braid01", "ponytail01", "long01", "bob02"], "w_mid": ["braid01", "long01", "bob02"], "w_old": ["braid01", "bob02"]}
## a woman's face leans these ways (quality.py FEMININE), not every way at random
const FEMININE := {"chin-bones": -1, "chin-width": -1, "chin-prominent": -1, "chin-height": -1, "chin-prognathism": -1,
	"head-scale-horiz": -1, "head-fat": -1, "neck-scale-horiz": -1, "neck-double": -1, "nose-scale-horiz": -1,
	"nose-width1": -1, "nose-nostrils-width": -1, "nose-scale-vert": -1, "nose-hump": -1, "mouth-upperlip-volume": 1,
	"mouth-lowerlip-volume": 1, "mouth-angles": 1, "eye-scale": 1, "cheek-volume": 1, "cheek-bones": 1}
const CANDIDATES := 2500


## The pairs a bust has: pair name → [the first direction's keys, the second's] (left and right keys both).
static func pairs_of(names: PackedStringArray) -> Dictionary:
	var out := {}
	for n in names:
		var nm := String(n)
		var side := ""
		var base := nm
		if nm.begins_with("l-") or nm.begins_with("r-"):
			side = nm.left(2)
			base = nm.substr(2)
		var cut := base.rfind("-")
		if cut < 0:
			continue
		var feature := base.left(cut)
		var way := base.substr(cut + 1)
		if not out.has(feature):
			out[feature] = [[], [], []]                        # [first-way keys, second-way keys, the ways' names]
		var ways: Array = out[feature][2]
		if not way in ways:
			ways.append(way)
		var slot := ways.find(way)
		if slot < 2:
			(out[feature][slot] as Array).append(nm)
	return out


## The bust's head mesh's blend shapes as offsets on the face (the vertices any key moves), for distances.
static func deltas(head: MeshInstance3D) -> Dictionary:
	var am := head.mesh as ArrayMesh
	var base: PackedVector3Array = am.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var bs: Array = am.surface_get_blend_shape_arrays(0)
	var face := {}                                         # vertex → true: those any key moves over 0.3 mm
	var by := {}
	for k in am.get_blend_shape_count():
		var tv: PackedVector3Array = bs[k][Mesh.ARRAY_VERTEX]
		var d := {}
		for i in base.size():
			var off := tv[i] - base[i]
			if off.length() > 0.0003:
				d[i] = off
				face[i] = true
		by[String(am.get_blend_shape_name(k))] = d
	return {"by": by, "verts": face.keys()}


## Each key's offsets on the sampled face vertices, flat (x, y, z, x, y, z...): a face's shape is then a weighted sum.
static func key_vectors(dl: Dictionary, sample: Array) -> Dictionary:
	var out := {}
	for key in dl["by"]:
		var d: Dictionary = dl["by"][key]
		var v := PackedFloat32Array()
		v.resize(sample.size() * 3)
		for j in sample.size():
			if d.has(sample[j]):
				var o: Vector3 = d[sample[j]]
				v[j * 3] = o.x
				v[j * 3 + 1] = o.y
				v[j * 3 + 2] = o.z
		out[key] = v
	return out


## A face's shape on the sample: the sum of its features' offsets (each key's vector × its weight).
static func shape_vec(w: Dictionary, kv: Dictionary, pairs: Dictionary, n: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	for feature in w:
		var x := float(w[feature])
		if absf(x) < 0.001 or not pairs.has(feature):
			continue
		for key in pairs[feature][0 if x < 0.0 else 1]:
			if not kv.has(key):
				continue
			var v: PackedFloat32Array = kv[key]
			var ax := absf(x)
			for i in n:
				out[i] += v[i] * ax
	return out


## How far apart two faces of the same bust are: the RMS of their vertices' difference over the face, mm.
static func distance(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var s := 0.0
	for i in a.size():
		var d := a[i] - b[i]
		s += d * d
	return sqrt(s / maxf(a.size() / 3.0, 1.0)) * 1000.0


## The 150: per bust, CANDIDATES drawn, then kept one by one, each the farthest from those kept (geometry).
## heads: {group: MeshInstance3D of that bust's head}. Returns [profiles, {group: {pairs, kv, shapes (the kept)}}].
static func generate(heads: Dictionary) -> Array:
	var out: Array = []
	var info := {}
	for group in PLAN:
		var head: MeshInstance3D = heads[group]
		var names := PackedStringArray()
		for k in (head.mesh as ArrayMesh).get_blend_shape_count():
			names.append((head.mesh as ArrayMesh).get_blend_shape_name(k))
		var pairs := pairs_of(names)
		var dl := deltas(head)
		var sample: Array = dl["verts"]
		if sample.size() > 300:                                # (every few of the face's vertices: the same measure,
			var step := int(ceil(sample.size() / 300.0))       #  a fraction of the work)
			var sm: Array = []
			for j in range(0, sample.size(), step):
				sm.append(sample[j])
			sample = sm
		var kv := key_vectors(dl, sample)
		var n3 := sample.size() * 3
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(group + "faces_v1")
		var cands: Array = []
		var shapes: Array = []
		for c in CANDIDATES:
			var w := {}
			for feature in pairs:
				if rng.randf() < 0.25:
					continue                                    # (some features left as they are)
				var v := rng.randf_range(0.2, 1.0) * (1.0 if rng.randf() < 0.5 else -1.0)
				if group.begins_with("w"):
					for fk in FEMININE:
						if String(feature).ends_with(fk) and rng.randf() < 0.75:
							v = absf(v) * float(FEMININE[fk])
				w[feature] = v
			cands.append(w)
			shapes.append(shape_vec(w, kv, pairs, n3))
		var kept: Array = []
		var nearest := PackedFloat32Array()
		nearest.resize(cands.size())
		nearest.fill(1e9)
		for n in int(PLAN[group]):
			var pick := 0
			if n > 0:
				var best := -1.0
				for c in cands.size():
					if nearest[c] > best and not c in kept:
						best = nearest[c]
						pick = c
			kept.append(pick)
			for c in cands.size():
				var dd := distance(shapes[c], shapes[pick])
				if dd < nearest[c]:
					nearest[c] = dd
		var hairs: Array = HAIRS[group]
		for n in kept.size():
			var c: int = kept[n]
			var r2 := RandomNumberGenerator.new()
			r2.seed = hash(group + str(n) + "look")
			var old: bool = group.ends_with("old")
			out.append({"id": "%s_%03d" % [group, n + 1], "sex": group.left(1), "band": group.substr(2), "w": cands[c],
				"skin": r2.randf_range(0.72, 1.12), "hair": hairs[r2.randi() % hairs.size()],
				"grey": r2.randf_range(0.55, 0.95) if old else (r2.randf_range(0.0, 0.25) if group.ends_with("mid") else 0.0),
				"moustache": group.begins_with("m") and r2.randf() < 0.62})
		info[group] = {"pairs": pairs, "kv": kv, "n3": n3, "shapes": kept.map(func(c): return shapes[c]),
			"cand_shapes": shapes}
	return [out, info]


## A profile on an instanced bust (face_<sex>_<band>.glb): every mesh's matching blend shapes, one hairstyle shown,
## the moustache or not, the skin's tone and the hair's grey.
static func apply(bust: Node3D, p: Dictionary) -> void:
	var meshes := bust.find_children("*", "MeshInstance3D", true, false)
	var head: MeshInstance3D = null
	for m in meshes:
		if String(m.name).begins_with("Head"):
			head = m
	var names := PackedStringArray()
	if head:
		for k in (head.mesh as ArrayMesh).get_blend_shape_count():
			names.append((head.mesh as ArrayMesh).get_blend_shape_name(k))
	var pairs := pairs_of(names)
	for m in meshes:
		var mi := m as MeshInstance3D
		var nm := String(mi.name)
		if nm.begins_with("Hair_"):
			mi.visible = nm.substr(5).begins_with(str(p["hair"]))
		elif nm.begins_with("Moustache"):
			mi.visible = bool(p["moustache"])
			if mi.visible and am and am.get_surface_count() > 0 and am.surface_get_material(0) is BaseMaterial3D:
				var mm0 := (am.surface_get_material(0) as BaseMaterial3D).duplicate() as BaseMaterial3D
				var gm := float(p["grey"])                    # (dark hair, cut out by the texture's alpha; silver when old)
				mm0.albedo_color = Color(0.09, 0.08, 0.07).lerp(Color(0.62, 0.61, 0.59), gm)
				mm0.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				mm0.alpha_scissor_threshold = 0.4
				mi.set_surface_override_material(0, mm0)
		var am := mi.mesh as ArrayMesh
		if am == null:
			continue
		for k in am.get_blend_shape_count():
			mi.set_blend_shape_value(k, 0.0)
		for feature in p["w"]:
			var w := float(p["w"][feature])
			if not pairs.has(feature):
				continue
			for key in pairs[feature][0 if w < 0.0 else 1]:
				var bi: int = mi.find_blend_shape_by_name(key)
				if bi >= 0:
					mi.set_blend_shape_value(bi, absf(w))
		# the skin's tone (the head) and the hair's grey: a tint over the material, per person
		if nm.begins_with("Head") or nm.begins_with("Hair_"):
			for s in am.get_surface_count():
				var mat := am.surface_get_material(s)
				if mat is BaseMaterial3D:
					var mm := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					if nm.begins_with("Head"):
						var t := float(p["skin"])
						mm.albedo_color = Color(t, t * 0.97, t * 0.93)
					else:
						var g := float(p["grey"])
						mm.albedo_color = Color(1, 1, 1).lerp(Color(2.4, 2.4, 2.45), g)   # (the dark hair's texture lifted to silver-grey)
					mi.set_surface_override_material(s, mm)
