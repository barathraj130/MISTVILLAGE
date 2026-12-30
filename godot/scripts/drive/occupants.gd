extends RefCounted
## The people in the traffic: a driver in every vehicle, and passengers in most (the user, 2026-12-25: "npc vehicles are
## driving without driver, keep driver and passenger"). They're still figures (tools/cars/seated_people.py): one mesh
## for the driver, one for everybody else with the seats, one material for all, built once per model and shared: two
## draws a vehicle, near ones only.

const PEOPLE := "res://assets/people/seated_people.glb"
const SEEN := 75.0                                   # metres: past it nobody is made out behind the glass
const FAR := {"auto": 1.6, "bus": 2.0, "bus_private": 2.0, "lorry": 1.6, "tanker": 1.6}   # (× that: bigger windows)
const SETS := 6                                      # different companies of people per model

## model → the tops of the heads (x to the left, y up, z ahead): the driver's (on the right), then the others';
## "fill" how many of the others' seats are taken (from, to), "whole" the open auto, seen down to their feet.
const SEATS := {
	"hatchback": {"at": [Vector3(-0.35, 1.36, 0.03), Vector3(0.35, 1.36, 0.0), Vector3(-0.33, 1.34, -0.82), Vector3(0.33, 1.34, -0.82)], "fill": [0, 3]},
	"hatch2": {"at": [Vector3(-0.35, 1.34, 0.05), Vector3(0.35, 1.34, 0.02), Vector3(-0.33, 1.32, -0.72), Vector3(0.33, 1.32, -0.72)], "fill": [0, 3]},
	"sedan": {"at": [Vector3(-0.34, 1.35, 0.1), Vector3(0.34, 1.35, 0.08), Vector3(-0.32, 1.33, -0.82), Vector3(0.32, 1.33, -0.82)], "fill": [0, 3]},
	"kovira_sereno": {"at": [Vector3(-0.34, 1.38, 0.0), Vector3(0.34, 1.38, -0.02), Vector3(-0.32, 1.35, -0.8), Vector3(0.32, 1.35, -0.8)], "fill": [0, 3], "sill": -0.45, "dash": 0.2},
	"kovira_heritage": {"at": [Vector3(-0.34, 1.46, 0.02), Vector3(0.34, 1.46, 0.0), Vector3(-0.32, 1.44, -0.82), Vector3(0.32, 1.44, -0.82)], "fill": [0, 3], "sill": -0.53, "dash": 0.2},
	"zyren_meridian": {"at": [Vector3(-0.35, 1.34, 0.0), Vector3(0.35, 1.34, -0.02), Vector3(-0.33, 1.31, -0.9), Vector3(0.33, 1.31, -0.9)], "fill": [0, 3], "sill": -0.42, "dash": 0.25},
	"zyren_solenne": {"at": [Vector3(-0.36, 1.31, 0.0), Vector3(0.36, 1.31, -0.02), Vector3(-0.34, 1.28, -0.98), Vector3(0.34, 1.28, -0.98)], "fill": [0, 3], "sill": -0.4, "dash": 0.28},
	"zyren_vanta": {"at": [Vector3(-0.35, 1.28, 0.0), Vector3(0.35, 1.28, -0.02), Vector3(-0.33, 1.25, -0.85), Vector3(0.33, 1.25, -0.85)], "fill": [0, 2], "sill": -0.39, "dash": 0.25},
	"auto": {"at": [Vector3(0, 1.46, 0.1), Vector3(-0.27, 1.43, -0.72), Vector3(0.27, 1.43, -0.72)], "fill": [0, 2], "whole": true, "size": Vector3(0.88, 0.8, 0.88)},
	"bus": {"at": [Vector3(-0.68, 1.9, 4.2), Vector3(-0.82, 2.05, 2.35), Vector3(0.82, 2.05, 2.35), Vector3(-0.82, 2.05, 0.98), Vector3(0.82, 2.05, 0.98),
		Vector3(-0.82, 2.05, -0.35), Vector3(0.82, 2.05, -0.35), Vector3(-0.82, 2.05, -1.75), Vector3(0.82, 2.05, -1.75), Vector3(-0.82, 2.05, -3.3), Vector3(0.82, 2.05, -3.3)], "fill": [5, 9], "sill": -0.58, "side": 0.2, "nose": 0.3, "dash": 0.04, "shelf": 0.04, "wall": 0.6},
	"bus_private": {"at": [Vector3(-0.6, 2.33, 4.4), Vector3(-0.86, 1.86, 1.96), Vector3(0.86, 1.86, 1.96), Vector3(-0.86, 1.86, 1.27), Vector3(0.86, 1.86, 1.27),
		Vector3(-0.86, 1.86, 0.54), Vector3(0.86, 1.86, 0.54), Vector3(-0.86, 1.86, -0.26), Vector3(0.86, 1.86, -0.26), Vector3(-0.86, 1.86, -1.17), Vector3(0.86, 1.86, -1.17)], "fill": [5, 9], "sill": -0.58, "side": 0.2, "nose": 0.3, "dash": 0.04, "shelf": 0.04, "wall": 0.6},
	"lorry": {"at": [Vector3(-0.44, 2.52, 3.3), Vector3(0.5, 2.52, 3.1)], "fill": [0, 1], "side": 0.4, "nose": 0.28, "dash": 0.1, "shelf": 0.04, "wall": 0.4},
	"minitruck": {"at": [Vector3(-0.31, 1.62, 0.98), Vector3(0.31, 1.62, 0.96)], "fill": [0, 1], "dash": 0.12, "shelf": 0.04, "wall": 0.4},
	"ambulance": {"at": [Vector3(-0.42, 1.9, 1.12), Vector3(0.42, 1.9, 1.1)], "fill": [1, 1], "sill": -0.5, "dash": 0.12, "shelf": 0.04, "wall": 0.6},
	"tanker": {"at": [Vector3(-0.42, 2.54, 3.22), Vector3(0.5, 2.54, 3.05)], "fill": [0, 1], "side": 0.4, "nose": 0.28, "dash": 0.1, "shelf": 0.04, "wall": 0.4},
}

const SEAT := Color(0.035, 0.035, 0.04)

static var _people := {}                             # name → Mesh
static var _made := {}                               # model + set → [driver's mesh, the others' (with the seats)]
static var _mat: StandardMaterial3D


## The driver and passengers put into a vehicle's drawn body (named "Driver" and "Riders" under it).
static func seat(drawn: Node3D, model_name: String, rng: RandomNumberGenerator) -> void:
	if not SEATS.has(model_name) or not ResourceLoader.exists(PEOPLE):
		return
	var key := "%s%d" % [model_name, rng.randi() % SETS]
	_lock.lock()
	var have = _made.get(key)
	_lock.unlock()
	if have == null:
		have = _build(SEATS[model_name], hash(key))
		_lock.lock()
		_made[key] = have
		_lock.unlock()
	_made_now = have
	for i in 2:
		if _made_now[i] == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = ["Driver", "Riders"][i]
		mi.mesh = _made_now[i]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = SEEN * float(FAR.get(model_name, 1.0))
		drawn.add_child(mi)


static var _lock := Mutex.new()
static var _made_now: Array = []


## Every vehicle's sets of people built on a worker thread at the start, so the first of each on the road doesn't
## build them in a frame (up to 40 ms, the user 2026-12-30).
static func build_all_later() -> void:
	WorkerThreadPool.add_task(func():
		for m in SEATS:
			for i in SETS:
				var key := "%s%d" % [m, i]
				_lock.lock()
				var done := _made.has(key)
				_lock.unlock()
				if done:
					continue
				var built := _build(SEATS[m], hash(key))
				_lock.lock()
				if not _made.has(key):
					_made[key] = built
				_lock.unlock())


static func _build(row: Dictionary, seed_: int) -> Array:
	_lock.lock()
	_build_people()
	_lock.unlock()
	return _build_set(row, seed_)


static func _build_people() -> void:
	if _people.is_empty():
		var sc := (preload("res://scripts/drive/fleet.gd").scene_of(PEOPLE)).instantiate()
		for mi in sc.find_children("*", "MeshInstance3D", true, false):
			_people[String(mi.name)] = (mi as MeshInstance3D).mesh
		sc.free()
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.roughness = 0.85
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED


static func _build_set(row: Dictionary, seed_: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var at: Array = row["at"]
	var whole: bool = row.get("whole", false)
	var size: Vector3 = row.get("size", Vector3.ONE)
	var pre := "" if whole else "H"
	var out := []
	var driver_is := rng.randi_range(1, 6)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(_people["%sD_m%d" % ["" if row.has("nose") else pre, driver_is]], 0, Transform3D(Basis.from_scale(size), at[0]))
	if not whole:
		var ws := SurfaceTool.new()                           # (made apart: loose corners and people don't mix in one tool)
		ws.begin(Mesh.PRIMITIVE_TRIANGLES)
		_wheel(ws, (at[0] as Vector3) + Vector3(0, -0.55, 0.42))
		ws.index()
		st.append_from(ws.commit(), 0, Transform3D())
	out.append(_done(st))
	var free: Array = range(1, at.size())                      # (whose seat: the front one, or any)
	var n := rng.randi_range(int(row["fill"][0]), int(row["fill"][1]))
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	var faces := ["m1", "m2", "m3", "m4", "m5", "m6", "w1", "w2", "w3", "w4", "w5", "w6"]
	faces.erase("m%d" % driver_is)
	for k in n:
		var s: int = free.pop_at(rng.randi() % free.size())
		var who: String = faces.pop_at(rng.randi() % faces.size())
		st.append_from(_people["%sP_%s" % [pre, who]], 0, Transform3D(Basis.from_scale(size) * Basis(Vector3.UP, rng.randf_range(-0.12, 0.12)), at[s]))
		any = true
	if not whole:
		var bs := SurfaceTool.new()
		bs.begin(Mesh.PRIMITIVE_TRIANGLES)
		var lo: Vector3 = at[1]                                # (heights by the passengers': a bus's driver sits at his own)
		var hi: Vector3 = at[1] if row.has("nose") else at[0]
		for s in at.size():
			var h: Vector3 = at[s]
			lo = Vector3(minf(lo.x, h.x), lo.y, minf(lo.z, h.z))
			if s > 0 or not row.has("nose"):               # (a bus's driver sits ahead of the lining)
				hi = hi.max(h)
			_box(bs, h + Vector3(0, -0.52, -0.2), Vector3(0.46, 0.62, 0.1), SEAT)
			_box(bs, h + Vector3(0, -0.11, -0.2), Vector3(0.24, 0.15, 0.08), SEAT)
		# (the cabin lined dark to the windows' sill: the road isn't seen through its floor, nor the paint's inner side)
		var x := maxf(absf(lo.x), absf(hi.x)) + float(row.get("side", 0.27))
		var sill: float = lo.y + float(row.get("sill", -0.36))
		var y0: float = lo.y - 0.63
		var za: float = hi.z + float(row.get("nose", 0.52))
		var zb: float = lo.z - 0.3
		var dash: float = row.get("dash", 0.43)
		var mid := Vector3(0, (y0 + sill) * 0.5, (za + zb) * 0.5)
		_box(bs, Vector3(0, y0, mid.z), Vector3(x * 2.0, 0.02, za - zb), SEAT)
		for sx in [-1.0, 1.0]:
			_box(bs, Vector3(sx * x, mid.y, mid.z), Vector3(0.02, sill - y0, za - zb), SEAT)
		_box(bs, Vector3(0, mid.y, za + dash * 0.5), Vector3(x * 2.0, sill - y0, dash), SEAT)
		var shelf: float = row.get("shelf", 0.35)
		_box(bs, Vector3(0, (y0 + sill + float(row.get("wall", 0.0))) * 0.5, zb - shelf * 0.5), Vector3(x * 2.0, sill + float(row.get("wall", 0.0)) - y0, shelf), SEAT)
		bs.index()
		st.append_from(bs.commit(), 0, Transform3D())
		any = true
	out.append(_done(st) if any else null)
	return out


static func _done(st: SurfaceTool) -> Mesh:
	var m := st.commit()
	m.surface_set_material(0, _mat)
	return m


## A steering wheel before the driver's hands.
static func _wheel(st: SurfaceTool, at: Vector3) -> void:
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(-25.0))
	for i in 14:
		var a := TAU * i / 14.0
		_box(st, at + tilt * Vector3(cos(a) * 0.18, sin(a) * 0.18, 0), Vector3(0.085, 0.028, 0.028), Color(0.01, 0.01, 0.01), tilt * Basis(Vector3.BACK, a + PI * 0.5))


static func _box(st: SurfaceTool, at: Vector3, size: Vector3, col: Color, turn := Basis()) -> void:
	for ax in 3:
		for sg in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = sg
			var u := Vector3.ZERO
			u[(ax + 1) % 3] = 1.0
			var v := Vector3.ZERO
			v[(ax + 2) % 3] = 1.0
			for c in [[-1, -1], [1, -1], [1, 1], [-1, -1], [1, 1], [-1, 1]]:
				st.set_normal(turn * n)
				st.set_color(col)
				st.add_vertex(at + turn * ((n + u * c[0] + v * c[1]) * size * 0.5))
