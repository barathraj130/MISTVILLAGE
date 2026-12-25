extends SceneTree
## Every road and junction on the whole map, checked as the game builds it (road_test_city.gd): a line of rays across
## each road every STEP metres and closer near its ends, out to 3 m of land either side, and along through each end.
##   godot --headless --audio-driver Dummy --path godot --script res://tests/road_test.gd -- --out=FILE [--part=0/3] [--box=x0,z0,x1,z1 tiles]
## (tools/citygen/road_test.py runs the parts, counts and prints the worst.) A line per fault: kind,x,z,size,class,
## and for an edge the way in to the road
##   hole     land, or nothing, where the road should be
##   slab     a footpath, kerb or bank standing on the asphalt
##   lip      a step in the asphalt itself (two pieces at different heights)
##   double   two pieces of asphalt within 4 mm of each other (they flicker)
##   slot     bare land in a gap under 0.4 m wide between the asphalt and what's beside it
##   edge     a step up from the land onto the road's edge
##   kerb     a step up from the road onto what's beside it
##   ditch    a drop beside the road of over 0.35 m, straight down
const City := preload("res://tests/road_test_city.gd")
const STEP := 8.0
const OUT := [0.05, 0.12, 0.2, 0.35, 0.5, 0.7, 0.9, 1.1, 1.35, 1.6, 1.85, 2.1, 2.4, 2.7, 3.0]
const GROUND := 1
const ROAD := 2
const JUNC := 4
const WALK := 8
const MEDIAN := 16
const FLY := 32
const YARD := 64                      # paved corners at junctions, forecourts
const ASPHALT := ROAD | JUNC
var city
var space: RID
var st: PhysicsDirectSpaceState3D
var live := {}                          # tile → [bodies, roads, shapes]
var lines := PackedStringArray()
var q := PhysicsRayQueryParameters3D.new()
var n_sections := 0
var n_km := 0.0
var n_junc := 0
var _y := 0.0
var _l := 0


func _initialize() -> void:
	_run.call_deferred()


func _arg(a: String, d: String) -> String:
	for s in OS.get_cmdline_user_args():
		if s.begins_with("--%s=" % a):
			return s.get_slice("=", 1)
	return d


func _run() -> void:
	Engine.physics_ticks_per_second = 1000
	Engine.max_physics_steps_per_frame = 1
	city = City.new()
	root.add_child(city)
	space = root.world_3d.space
	st = root.world_3d.direct_space_state
	q.hit_back_faces = true
	var part := _arg("part", "0/1").split("/")
	var bx := _arg("box", "").split_floats(",")
	var ks: Array = []
	for s in city.index["tiles"]:
		var v: PackedStringArray = str(s).split(",")
		var k := Vector2i(int(v[0]), int(v[1]))
		if bx.size() == 4 and (k.x < bx[0] or k.y < bx[1] or k.x > bx[2] or k.y > bx[3]):
			continue
		ks.append(k)
	ks.sort()
	var a := ks.size() * int(part[0]) / int(part[1])
	var b := ks.size() * (int(part[0]) + 1) / int(part[1])
	var t0 := Time.get_ticks_msec()
	for i in range(a, b):
		var k: Vector2i = ks[i]
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				_need(k + Vector2i(dx, dz))
		for o in live.keys():
			if o.x < k.x - 1:
				_drop(o)
		await physics_frame
		for r in live[k][1]:
			_road(r)
		for j in live[k][3]:
			_junction(j)
		if (i - a) % 200 == 199:
			print("ROADTEST %s %d/%d tiles %.0f s" % [part[0], i - a + 1, b - a, (Time.get_ticks_msec() - t0) / 1000.0])
	var f := FileAccess.open(_arg("out", "user://roadtest.csv"), FileAccess.WRITE)
	f.store_line("# %d tiles %d sections %.1f km %d junctions" % [b - a, n_sections, n_km / 1000.0, n_junc])
	f.store_string("\n".join(lines) + "\n")
	f.close()
	print("ROADTEST part %s done: %d tiles, %d sections, %.0f km, %d faults, %.0f s" % [part[0], b - a, n_sections, n_km / 1000.0,
		lines.size(), (Time.get_ticks_msec() - t0) / 1000.0])
	for o in live.keys():
		_drop(o)
	city.free()
	await process_frame
	quit()


func _need(k: Vector2i) -> void:
	if live.has(k):
		return
	var d: Dictionary = city.tile_of(k)
	var bodies: Array = []
	var keep: Array = []
	if not d.is_empty():
		var gx := (k.x + 0.5) * float(city.tile)
		var gz := (k.y + 0.5) * float(city.tile)
		var s := float(city.index["hstep"])
		for e in [["ground_shape", GROUND, Transform3D(Basis().scaled(Vector3(s, 1, s)), Vector3(gx, 0, gz))], ["road_shape", ROAD, Transform3D()],
				["junc_shape", JUNC, Transform3D()], ["walk_shape", WALK, Transform3D()], ["yard_shape", YARD, Transform3D()], ["median_shape", MEDIAN, Transform3D()],
				["fly_shape", FLY, Transform3D()]]:
			if d.has(e[0]):
				_body(d[e[0]], e[1], e[2], bodies, keep)
		for rr in d.get("rural", []):
			_body(rr[2], ROAD, Transform3D(), bodies, keep)
	live[k] = [bodies, d.get("roads_raw", []), keep, d.get("juncs_raw", [])]


func _body(shape: Shape3D, layer: int, xf: Transform3D, bodies: Array, keep: Array) -> void:
	var b := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(b, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_add_shape(b, shape.get_rid(), xf)
	PhysicsServer3D.body_set_collision_layer(b, layer)
	PhysicsServer3D.body_set_collision_mask(b, 0)
	PhysicsServer3D.body_attach_object_instance_id(b, 0)
	PhysicsServer3D.body_set_space(b, space)
	bodies.append(b)
	keep.append(shape)
	_layer[b] = layer


var _layer := {}


func _drop(k: Vector2i) -> void:
	for b in live[k][0]:
		_layer.erase(b)
		PhysicsServer3D.free_rid(b)
	live.erase(k)


## What's on top there: _l its layer (0 nothing), _y its height.
func _top(x: float, z: float, y: float, up := 1.0, down := 3.0, mask := 127) -> bool:
	q.from = Vector3(x, y + up, z)
	q.to = Vector3(x, y - down, z)
	q.collision_mask = mask
	var h := st.intersect_ray(q)
	if h.is_empty():
		_l = 0
		_y = NAN
		return false
	_l = _layer.get(h["rid"], 0)
	_y = h["position"].y
	return true


func _fault(kind: String, x: float, z: float, size: float, c: String, to := Vector3.ZERO) -> void:
	lines.append("%s,%.1f,%.1f,%.3f,%s,%.2f,%.2f" % [kind, x, z, size, c, to.x, to.z])


func _road(r: Dictionary) -> void:
	var p: PackedFloat32Array = r["p"]
	var n := p.size() / 3
	if n < 2 or r["c"] == "footway" or r.get("fly", false):
		return
	var tot := 0.0
	for i in n - 1:
		tot += Vector2(p[i * 3 + 3] - p[i * 3], p[i * 3 + 5] - p[i * 3 + 2]).length()
	n_km += tot
	var at: Array = []
	for e in [0.6, 2.0, 4.0, 6.0]:
		if e < tot * 0.5:
			at.append(e)
			at.append(tot - e)
	var s := 6.0 + STEP * 0.5
	while s < tot - 8.0:
		at.append(s)
		s += STEP
	if at.is_empty():
		at.append(tot * 0.5)
	at.sort()
	var run := 0.0
	var i := 0
	for s1 in at:
		while true:
			var L := Vector2(p[i * 3 + 3] - p[i * 3], p[i * 3 + 5] - p[i * 3 + 2]).length()
			if run + L >= s1 or i >= n - 2:
				_section(r, p, i, clampf((s1 - run) / maxf(L, 0.001), 0.0, 1.0))
				break
			run += L
			i += 1
	for e in [[0, 1], [n - 1, n - 2]]:                     # along through its ends: a step where the pieces meet
		var a := Vector3(p[e[0] * 3], p[e[0] * 3 + 1], p[e[0] * 3 + 2])
		var b := Vector3(p[e[1] * 3], p[e[1] * 3 + 1], p[e[1] * 3 + 2])
		var d := Vector3(a.x - b.x, 0, a.z - b.z).normalized()
		var side := Vector3(d.z, 0, -d.x)
		for f in [-0.25, 0.0, 0.25]:
			var last := NAN
			var worst := 0.0
			var wx := Vector3.ZERO
			for g in 25:
				var c := a + d * (g * 0.25 - 3.0) + side * (float(r["w"]) * float(f))
				if _top(c.x, c.z, a.y) and _l & ASPHALT:
					if not is_nan(last) and absf(_y - last) > absf(worst):
						worst = _y - last
						wx = c
					last = _y
				else:
					last = NAN
			if absf(worst) > 0.06:
				_fault("lip", wx.x, wx.z, absf(worst), r["c"])


func _section(r: Dictionary, p: PackedFloat32Array, i: int, f: float) -> void:
	n_sections += 1
	var a := Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2])
	var b := Vector3(p[i * 3 + 3], p[i * 3 + 4], p[i * 3 + 5])
	var d := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	var left := Vector3(d.z, 0, -d.x)
	var c := a.lerp(b, f)
	var hl := float(r["w"]) * 0.5
	var hr := hl
	var open_r := true
	if r.has("edge"):
		var e: Vector3 = (r["edge"][i] as Vector3).lerp(r["edge"][i + 1], f)
		hr = e.x
		hl = e.y
		open_r = absf(e.z) < 0.01
	var full := Vector2(hr, hl)
	if r.has("trim"):                                      # (the rest of it is another road's: checked with that one)
		var t: Vector3 = (r["trim"][i] as Vector3).lerp(r["trim"][i + 1], f)
		if t.x + t.y < 0.5:
			return
		hr = t.x
		hl = t.y
	var cls: String = r["c"]
	var last := NAN
	var m := ceili((hl + hr - 0.3) / 0.5)
	for j in m + 1:
		var x := lerpf(-hr + 0.15, hl - 0.15, float(j) / m)
		var w := c + left * x
		_top(w.x, w.z, c.y)
		if _l == 0 or _l == GROUND:
			_fault("hole", w.x, w.z, 9.0 if _l == 0 else c.y + 0.09 - _y, cls)
			last = NAN
		elif _l == WALK or _l == YARD:
			var y0 := _y
			if _top(w.x, w.z, c.y, 1.0, 3.0, ASPHALT) and y0 - _y > 0.02:
				_fault("slab", w.x, w.z, y0 - _y, cls)
			last = NAN
		elif _l & ASPHALT:
			var y1 := _y
			if not is_nan(last) and absf(y1 - last) > 0.05:
				_fault("lip", w.x, w.z, absf(y1 - last), cls)
			last = y1
			if _top(w.x, w.z, y1, -0.0005, 0.0045, ASPHALT):
				_fault("double", w.x, w.z, y1 - _y, cls)
		else:
			last = NAN
	for s in [1.0, -1.0]:
		if s > 0.0 and hl < full.y - 0.02 or s < 0.0 and (hr < full.x - 0.02 or not open_r):
			continue
		_out_from(c + left * (hl if s > 0.0 else -hr), left * float(s), cls)


## Out from the asphalt's edge over what's beside it: the most it climbs in one go either way.
func _out_from(e: Vector3, o: Vector3, cls: String) -> void:
	var was := NAN
	var at := -0.1
	var bare := false
	var up := 0.0                                          # towards the road
	var dn := 0.0                                          # away from it
	var ex := e - o * 0.1
	if _top(ex.x, ex.z, e.y):
		was = _y
	for f in OUT:
		var w := e + o * float(f)
		if not _top(w.x, w.z, e.y):
			break
		if _l & (FLY | MEDIAN):
			return
		if _l & ASPHALT:                                   # (another road there: a strip of land between the two, its
			break                                          #  step up to this one still counts)
		if _l == GROUND and float(f) < 0.4 and was - _y > 0.05:
			bare = true
		elif bare and _l != GROUND and float(f) <= 0.5 and _y - was > 0.05:
			_fault("slot", w.x, w.z, _y - was, cls, -o)
			bare = false
		if not is_nan(was) and absf(_y - was) > 0.45 * (float(f) - at):   # (steeper than 24 degrees: a step, not a bank)
			up = maxf(up, was - _y)
			dn = maxf(dn, _y - was)
		was = _y
		at = float(f)
	if up > 0.12:
		_fault("edge" if up < 0.35 else "ditch", e.x, e.z, up, cls, -o)
	if dn > 0.12:
		_fault("kerb", e.x, e.z, dn, cls, -o)


## A junction's own asphalt: a point every 0.7 m inside it (anything but asphalt on top?) and out from its rim (a step?).
func _junction(p: PackedFloat32Array) -> void:
	n_junc += 1
	var rim := {}
	for i in range(0, p.size() - 8, 9):
		var a := Vector3(p[i], p[i + 1], p[i + 2])
		var b := Vector3(p[i + 3], p[i + 4], p[i + 5])
		var c := Vector3(p[i + 6], p[i + 7], p[i + 8])
		var ab := b - a
		var ac := c - a
		var area := absf(ab.x * ac.z - ab.z * ac.x) * 0.5
		if area > 0.05:
			var m := clampi(ceili(sqrt(area) / 0.7), 1, 24)
			for u in m:
				for v in m - u:
					var w := a + ab * ((u + 0.33) / m) + ac * ((v + 0.33) / m)
					_top(w.x, w.z, w.y)
					if _l == 0 or _l == GROUND:
						_fault("hole", w.x, w.z, 9.0 if _l == 0 else w.y - _y, "junction")
					elif _l == WALK or _l == YARD:
						if _y - w.y > 0.02:
							_fault("slab", w.x, w.z, _y - w.y, "junction")
		var mid := (a + b + c) / 3.0
		for e in [[a, b], [b, c], [c, a]]:
			var q0: Vector3 = e[0]
			var q1: Vector3 = e[1]
			var key := Vector4i(roundi((q0.x + q1.x) * 50.0), roundi((q0.z + q1.z) * 50.0), roundi(absf(q0.x - q1.x) * 100.0), roundi(absf(q0.z - q1.z) * 100.0))
			if rim.has(key):
				rim[key] = null
			else:
				rim[key] = [q0, q1, mid]
	for key in rim:
		if rim[key] == null:
			continue
		var q0: Vector3 = rim[key][0]
		var q1: Vector3 = rim[key][1]
		var L := Vector2(q1.x - q0.x, q1.z - q0.z).length()
		if L < 0.4:
			continue
		var o := Vector3(q1.z - q0.z, 0, q0.x - q1.x).normalized()
		if o.dot((q0 + q1) * 0.5 - (rim[key][2] as Vector3)) < 0.0:
			o = -o
		for i in ceili(L / 3.0):
			_out_from(q0.lerp(q1, (i + 0.5) / ceili(L / 3.0)), o, "junction")
