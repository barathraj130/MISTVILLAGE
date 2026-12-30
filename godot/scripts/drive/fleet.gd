extends RefCounted
## The Indian traffic fleet built in Blender by tools/fleet.py (hatchback, sedan, auto-rickshaw,
## city bus, lorry): loading, recolouring and caching, shared by parked cars, town and highway
## traffic. Paint follows real Indian roads: mostly white and silver.

const DIR := "res://assets/vehicles/fleet_%s.glb"
## game kind → fleet model
const MODEL := {"hatchback": "hatchback", "sedan": "sedan", "taxi": "sedan", "auto": "auto", "bus": "bus",
	"lorry": "lorry", "car": "hatchback"}
const CAR_PAINT := [[Color(0.86, 0.86, 0.84), 30], [Color(0.62, 0.63, 0.65), 18], [Color(0.32, 0.33, 0.35), 10],
	[Color(0.06, 0.06, 0.07), 9], [Color(0.55, 0.06, 0.05), 9], [Color(0.08, 0.18, 0.45), 8],
	[Color(0.38, 0.06, 0.1), 6], [Color(0.55, 0.42, 0.25), 5], [Color(0.75, 0.55, 0.1), 3]]
const BUS_PAINT := [Color(0.06, 0.2, 0.5), Color(0.55, 0.08, 0.06), Color(0.1, 0.35, 0.2), Color(0.85, 0.85, 0.82)]
const LORRY_PAINT := [Color(0.85, 0.42, 0.05), Color(0.9, 0.7, 0.05), Color(0.1, 0.3, 0.6), Color(0.6, 0.1, 0.08), Color(0.2, 0.45, 0.2)]

## game kind → the models it may be drawn as, with weights: our own five sedans (tools/cars/build_car.py --traffic,
## the user's design sheet 2026-12-07) among the plain fleet: the everyday Sereno and Meridian often, the old
## Heritage now and then, the Solenne (an executive car) and the Vanta GT (a sports saloon) rarely.
const VARIANTS := {
	## (the plain sedan is left to the parked cars: its whole cabin is one glass bubble, nothing to see people under)
	"sedan": [["kovira_sereno", 5], ["zyren_meridian", 4], ["kovira_heritage", 2], ["zyren_solenne", 2]],
	"taxi": [["kovira_sereno", 3], ["kovira_heritage", 3], ["zyren_meridian", 1]],
	"car": [["hatchback", 3], ["hatch2", 3], ["kovira_sereno", 2], ["zyren_meridian", 1], ["zyren_vanta", 1]],
	## the AI-made hatchbacks (tools/cars/ai_finish.py, 2026-12-22): a small round one and a longer one
	"hatchback": [["hatchback", 3], ["hatch2", 2]],
	## the AI-made heavy vehicles (tools/heavy/ai_clean.py): the town bus or a colourful private one; a lorry or a
	## small goods carrier
	"bus": [["bus", 3], ["bus_private", 2]],
	"lorry": [["lorry", 3], ["minitruck", 3], ["tanker", 2]],
}
## our own cars' paints: their palettes, not the fleet's (an old Heritage is white or pale blue; a Vanta red or black)
const OWN_PAINT := {
	"kovira_heritage": [Color(0.84, 0.84, 0.8), Color(0.55, 0.66, 0.74), Color(0.2, 0.22, 0.25)],
	"zyren_vanta": [Color(0.72, 0.14, 0.05), Color(0.06, 0.06, 0.07), Color(0.86, 0.86, 0.84)],
	"zyren_solenne": [Color(0.86, 0.86, 0.84), Color(0.06, 0.06, 0.07), Color(0.3, 0.31, 0.33)],
}

static var _scenes := {}
static var _mats := {}
static var _parts := {}
static var _merged := {}


static func has(kind: String) -> bool:
	return MODEL.has(kind) and ResourceLoader.exists(DIR % MODEL[kind])


## Which model a vehicle of this kind is drawn as ("" the kind's own): by VARIANTS' weights, among those built.
static func pick(kind: String, rng: RandomNumberGenerator) -> String:
	if not VARIANTS.has(kind) or "--plainfleet" in OS.get_cmdline_user_args():   # (testing: the old fleet only)
		return ""
	var opts: Array = VARIANTS[kind].filter(func(v): return ResourceLoader.exists(DIR % v[0]))
	var total := 0
	for v in opts:
		total += int(v[1])
	if total <= 0:
		return ""
	var r := rng.randi_range(1, total)
	for v in opts:
		r -= int(v[1])
		if r <= 0:
			return "" if v[0] == MODEL[kind] else String(v[0])
	return ""


## A paint for that model: our own cars' palettes where they have one, else the kind's.
static func paint_of(kind: String, model_name: String, rng: RandomNumberGenerator) -> Color:
	if model_name in ["bus_private", "minitruck", "tanker"]:
		return Color.WHITE
	if OWN_PAINT.has(model_name) and kind != "taxi":
		var ps: Array = OWN_PAINT[model_name]
		return ps[rng.randi() % ps.size()]
	return paint_for(kind, rng)


static func paint_for(kind: String, rng: RandomNumberGenerator) -> Color:
	match kind:
		"taxi":
			return Color(0.9, 0.72, 0.05) if rng.randf() < 0.5 else Color(0.88, 0.88, 0.86)
		"auto", "bus", "lorry":                          # (the AI-made ones wear their own painted texture: one key, one copy)
			return Color.WHITE
	var total := 0
	for p in CAR_PAINT:
		total += p[1]
	var r := rng.randi_range(1, total)
	for p in CAR_PAINT:
		r -= p[1]
		if r <= 0:
			return p[0]
	return CAR_PAINT[0][0]


## A recoloured model (wheels in place), +Z forward, standing on y = 0.
static func model(kind: String, paint: Color, model_name := "") -> Node3D:
	if model_name != "":
		return model_named(model_name, paint)
	if kind == "auto" and "--oldauto" in OS.get_cmdline_user_args() and ResourceLoader.exists(DIR % "auto2"):
		return model_named("auto2", paint)     # (testing: the Sketchfab three-wheeler it was till 2026-12-23)
	return model_named(MODEL[kind], paint)


## Every fleet model's file, and the seated people's, asked for on a loading thread (the city's start): the first of
## each on the road then only puts it together, not reads it (up to 110 ms in a frame, the user 2026-12-30).
static func preload_all() -> void:
	var paths := {}
	for k in MODEL:
		paths[DIR % MODEL[k]] = true
	for k in VARIANTS:
		for v in VARIANTS[k]:
			paths[DIR % v[0]] = true
	paths["res://assets/people/seated_people.glb"] = true
	for p in paths:
		if ResourceLoader.exists(p) and not _scenes.has(p):
			ResourceLoader.load_threaded_request(p, "", true)
			_scenes[p] = null                       # (asked for: load_threaded_get when it's wanted)


static func scene_of(path: String) -> PackedScene:
	_lock.lock()
	var sc := _scene_of_locked(path)
	_lock.unlock()
	return sc


static func _scene_of_locked(path: String) -> PackedScene:
	if _scenes.get(path) == null:
		if _scenes.has(path) and ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_scenes[path] = ResourceLoader.load_threaded_get(path)   # (waits, if it isn't in yet)
		if _scenes.get(path) == null:
			_scenes[path] = load(path)
	return _scenes[path]


## fleet_<name>.glb recoloured.
static func model_named(model_name: String, paint: Color) -> Node3D:
	var path: String = DIR % model_name
	scene_of(path)
	var root := Node3D.new()
	var m := scene_of(path).instantiate() as Node3D
	m.rotation.y = -PI * 0.5                    # Blender +X nose → +Z
	root.add_child(m)
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		for s in inst.mesh.get_surface_count():
			var v := _variant(inst.mesh.surface_get_material(s), paint)
			if v:
				inst.set_surface_override_material(s, v)
	return root


## Recoloured paint, and lamps that don't glow by day (the glTF lamps are emissive).
static func _variant(mat: Material, paint: Color) -> Material:
	_lock.lock()
	var m := _variant_locked(mat, paint)
	_lock.unlock()
	return m


static func _variant_locked(mat: Material, paint: Color) -> Material:
	var bm := mat as BaseMaterial3D
	if bm == null:
		return null
	var nm := bm.resource_name
	if nm in ["AIPaint", "AutoPaint", "Material_0"]:
		# An AI-made one (tools/cars, tools/heavy): its glass is painted in the body's texture, so a car takes only a
		# shade (white, silver, grey; never a colour), and the others their texture as it is. Their files say nothing
		# of metal, which glTF reads as all metal: black wherever there's nothing bright to mirror (the user,
		# 2026-12-24: "change that black car"). Paint, not metal.
		var l := clampf(paint.get_luminance() * 1.1, 0.3, 1.0) if nm == "AIPaint" else 1.0
		var key := "ai%.2f_%d" % [l, bm.albedo_texture.get_instance_id() if bm.albedo_texture else 0]
		if not _mats.has(key):
			var p := bm.duplicate() as BaseMaterial3D
			p.albedo_color = Color(l, l, minf(l * 1.01, 1.0))
			if not "--metalcars" in OS.get_cmdline_user_args():      # (testing: as it was)
				p.metallic = 0.0
				p.roughness = 0.4 if nm == "AIPaint" else 0.55
			p.cull_mode = BaseMaterial3D.CULL_DISABLED       # (its far side, seen through its windows)
			_mats[key] = p
		return _mats[key]
	if nm == "Paint":
		var key := "paint" + paint.to_html()
		if not _mats.has(key):
			var p := bm.duplicate() as BaseMaterial3D
			p.albedo_color = paint
			_mats[key] = p
		return _mats[key]
	if nm == "Headlight" or nm == "Taillight":
		if not _mats.has(nm):
			var l := bm.duplicate() as BaseMaterial3D
			l.emission_energy_multiplier = 0.15 if nm == "Taillight" else 0.0
			_mats[nm] = l
		return _mats[nm]
	if nm == "Glass":
		if not _mats.has("glass"):
			var g := bm.duplicate() as BaseMaterial3D
			g.albedo_color = Color(0.03, 0.035, 0.045)
			g.roughness = 0.05
			g.metallic_specular = 0.9
			_mats["glass"] = g
		return _mats["glass"]
	return null


## [Mesh, Transform3D] parts in car space with the paint baked in, for MultiMesh (parked cars).
static func parts(kind: String, paint: Color) -> Array:
	var key := kind + paint.to_html()
	if _parts.has(key):
		return _parts[key]
	var out: Array = []
	var root := model(kind, paint)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		var mesh := inst.mesh.duplicate() as Mesh
		for s in mesh.get_surface_count():
			var o := inst.get_surface_override_material(s)
			if o:
				mesh.surface_set_material(s, o)
		var xf := Transform3D()
		var cur: Node = inst
		while cur and cur != root:
			if cur is Node3D:
				xf = (cur as Node3D).transform * xf
			cur = cur.get_parent()
		out.append([mesh, xf])
	root.free()
	_parts[key] = out
	return out


## The same model with its parts merged by material (one draw per material, not one per part): a car of 20–25
## parts drawn as ~8. What a vehicle's lamps are stay their own meshes, under nodes named as they were, so
## city_traffic.gd still finds and lights them (indicators, brake lamps). The merged meshes are built once per model
## and paint and shared; dents.gd copies a mesh before it dents it, so sharing is safe.
## Is this one built already (merged() then only copies it)?
static func is_merged(kind: String, paint: Color, model_name := "") -> bool:
	_lock.lock()
	var y := _merged.has(kind + model_name + paint.to_html())
	_lock.unlock()
	return y


## Built on a worker thread (one at a time), for the traffic to take when it's ready: the merge of a big model in a
## new paint is 100-300 ms (the user 2026-12-30, the frame's hitches). False if it's built or being built already.
static var _lock := Mutex.new()
static var _building := ""
static func build_later(kind: String, paint: Color, model_name := "") -> bool:
	var key := kind + model_name + paint.to_html()
	_lock.lock()
	var go := _building == "" and not _merged.has(key)
	if go:
		_building = key
	_lock.unlock()
	if go:
		WorkerThreadPool.add_task(func():
			var built := _build(kind, paint, model_name)
			_lock.lock()
			_merged[key] = built
			_building = ""
			_lock.unlock())
	return go


## The paints it's been built in already, for this kind and model.
static func merged_paints(kind: String, model_name := "") -> Array:
	var out: Array = []
	var pre := kind + model_name
	_lock.lock()
	var keys := _merged.keys()
	_lock.unlock()
	for k in keys:
		var ks: String = k
		if ks.begins_with(pre) and ks.length() == pre.length() + 8:
			out.append(Color.html(ks.substr(pre.length())))
	return out


static func merged(kind: String, paint: Color, model_name := "") -> Node3D:
	var key := kind + model_name + paint.to_html()
	_lock.lock()
	var have = _merged.get(key)
	_lock.unlock()
	if have == null:
		have = _build(kind, paint, model_name)
		_lock.lock()
		_merged[key] = have
		_lock.unlock()
	return _put_together(have)


## The model in that paint, its parts merged by material: [the body's mesh, the lamps kept apart, the wheels].
## (No scene tree, no shared state but the locked caches: it runs on a worker thread too.)
static func _build(kind: String, paint: Color, model_name: String) -> Array:
	if true:
		var src := model(kind, paint, model_name)
		var by_mat := {}                         # material → SurfaceTool
		var kept: Array = []                     # [mesh with materials baked, xf, name, parent name]
		var rolls := {}                          # a wheel's node → [material → SurfaceTool, AABB in the model's space]
		var hubs := {}                           # a wheel's node → where its axle is, for loose hubcaps
		for nd in src.find_children("Wheel_*", "Node3D", true, false):
			hubs[nd] = _in(nd, src).origin
		for mi in src.find_children("*", "MeshInstance3D", true, false):
			var inst := mi as MeshInstance3D
			var xf := Transform3D()
			var cur: Node = inst
			while cur and cur != src:
				if cur is Node3D:
					xf = (cur as Node3D).transform * xf
				cur = cur.get_parent()
			var nm := String(inst.name).to_lower() + "|" + String(inst.get_parent().name).to_lower()
			if nm.contains("turn_") or nm.contains("indicator") or nm.contains("brake") or nm.contains("light_break"):
				var mesh := inst.mesh.duplicate() as Mesh
				for s in mesh.get_surface_count():
					var o := inst.get_surface_override_material(s)
					if o:
						mesh.surface_set_material(s, o)
				kept.append([mesh, xf, String(inst.name), String(inst.get_parent().name)])
				continue
			var by := by_mat
			var wn := _wheel_of(inst, src, xf, hubs)
			if wn:
				if not rolls.has(wn):
					rolls[wn] = [{}, xf * inst.mesh.get_aabb()]
				rolls[wn][1] = (rolls[wn][1] as AABB).merge(xf * inst.mesh.get_aabb())
				by = rolls[wn][0]
			for s in inst.mesh.get_surface_count():
				var mat: Material = inst.get_surface_override_material(s)
				if mat == null:
					mat = inst.mesh.surface_get_material(s)
				if inst.mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
					continue
				mat = _clear(mat)
				if not by.has(mat):
					var st := SurfaceTool.new()
					st.begin(Mesh.PRIMITIVE_TRIANGLES)
					by[mat] = st
				(by[mat] as SurfaceTool).append_from(inst.mesh, s, xf)
		var am := ArrayMesh.new()
		for mat in by_mat:
			var st: SurfaceTool = by_mat[mat]
			am = st.commit(am)
			am.surface_set_material(am.get_surface_count() - 1, mat)
		src.free()
		return [am, kept, _axles(rolls)]
	return []


static func _put_together(have: Array) -> Node3D:
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	body.name = "Merged"
	body.mesh = have[0]
	root.add_child(body)
	for k in have[1]:
		var holder := Node3D.new()
		holder.name = k[3]
		root.add_child(holder)
		var lamp := MeshInstance3D.new()
		lamp.name = k[2]
		lamp.mesh = k[0]
		lamp.transform = k[1]
		holder.add_child(lamp)
	var wheels := []
	for w in have[2]:
		var wm := MeshInstance3D.new()
		wm.name = "Roll%d" % wheels.size()
		wm.mesh = w[0]
		wm.position = w[1]
		root.add_child(wm)
		wheels.append([wm, w[1], w[2], w[3]])
	root.set_meta("wheels", wheels)
	return root


## The windows of a vehicle on the road, tinted but seen through: there are people in it (occupants.gd). Parked ones
## keep the dark glass: nobody's in them.
static func _clear(mat: Material) -> Material:
	_lock.lock()
	var m := _clear_locked(mat)
	_lock.unlock()
	return m


static func _clear_locked(mat: Material) -> Material:
	if mat == null or not mat.resource_name in ["Glass", "GlassTint", "Windscreen"]:
		return mat
	if not _mats.has("clear"):
		var g := StandardMaterial3D.new()
		g.resource_name = "Glass"                      # (damage_stages.gd knows it by that)
		g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		g.albedo_color = Color(0.1, 0.13, 0.14, 0.3)
		g.roughness = 0.08
		g.metallic_specular = 0.6
		_mats["clear"] = g
	return _mats["clear"]


## The same for a model that isn't merged (the ambulance): its "Glass" seen through.
static func see_through(root: Node3D) -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for i in m.mesh.get_surface_count():
			var mat := m.get_active_material(i)
			if mat and mat.resource_name == "Glass":
				m.set_surface_override_material(i, _clear(mat))
			elif mat is BaseMaterial3D and m.name == "Body":    # (its inside drawn too: the sky showed through the roof)
				var both := mat.duplicate() as BaseMaterial3D
				both.cull_mode = BaseMaterial3D.CULL_DISABLED
				m.set_surface_override_material(i, both)


static func _in(n: Node, root: Node) -> Transform3D:
	var xf := Transform3D()
	while n and n != root:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


## The wheel a part belongs to (its own "Wheel_*" node, or for a loose hubcap the wheel it sits on), or null.
static func _wheel_of(inst: Node, src: Node, xf: Transform3D, hubs: Dictionary) -> Node:
	var n := inst
	while n and n != src:
		if String(n.name).begins_with("Wheel_"):
			return n
		n = n.get_parent()
	if String(inst.name).begins_with("Hubcap"):
		for h in hubs:
			if (hubs[h] as Vector3).distance_to(xf.origin) < 0.3:
				return h
	return null


## The wheels as they're drawn: [mesh about its axle, where the axle is, radius, steers]. The front ones each their
## own (they steer); a back pair as one, turning together (one draw, not two).
static func _axles(rolls: Dictionary) -> Array:
	var sets := []                               # [centre, radius, [[material → SurfaceTool], ...]]
	for wn in rolls:
		var bb: AABB = rolls[wn][1]
		var c := bb.get_center()
		var r := bb.size.y * 0.5
		var pair = null
		if c.z < 0.0:
			for q in sets:
				if absf((q[0] as Vector3).z - c.z) < 0.12 and (q[0] as Vector3).x * c.x < 0.0:
					pair = q
		if pair:
			pair[0] = Vector3(0, (float(pair[0].y) + c.y) * 0.5, (float(pair[0].z) + c.z) * 0.5)
			(pair[2] as Array).append(rolls[wn][0])
		else:
			sets.append([c, r, [rolls[wn][0]]])
	var out := []
	for q in sets:
		var c: Vector3 = q[0]
		var by := {}
		for part in q[2]:
			for mat in part:
				if not by.has(mat):
					by[mat] = SurfaceTool.new()
					(by[mat] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
				(by[mat] as SurfaceTool).append_from((part[mat] as SurfaceTool).commit(), 0, Transform3D(Basis(), -c))
		var am := ArrayMesh.new()
		for mat in by:
			am = (by[mat] as SurfaceTool).commit(am)
			am.surface_set_material(am.get_surface_count() - 1, mat)
		out.append([am, c, q[1], c.z > 0.0])
	return out

