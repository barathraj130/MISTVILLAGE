extends Node3D
## Barricades on the main roads, no police: a chicane every so often to slow the traffic down, as on Indian main
## roads (the user, 2026-12-31: "on main roads place like this without police, in India this is normal to slow down
## the speed of vehicles"). The same barricades and the same shape as a police checking point (city_police.gd):
## a row from one kerb, 14 m on a row from the other side, each leaving at least 3 m open, so everything, a bus too,
## weaves through. On a road over 11 m wide, each carriageway has its own (kerb, then centre line). None on a
## flyover or a divided road, none near a road piece's ends (the junctions), none where anything stands in the way
## (a parked vehicle, a pole, a wall: that place is skipped). Where they go is decided by the place itself (a hash
## of where on the road), so the same ones are there every time; about one each 600 m of main road, never two
## within 400 m.
##   --chicaneshots   testing: the nearest one pictured from above and from a driver's seat; printed; quit.

const Streamer := preload("res://scripts/city/city_streamer.gd")
const Surfaces := preload("res://scripts/surfaces.gd")
const MAIN := ["trunk", "primary", "secondary"]
const PIECE := 2.4
const OPENING := 3.6
const ROW := 7.0                         # the rows at z +7 and −7 in a chicane's frame (−Z the traffic's way)
const STEP := 25.0                       # candidates every 25 m along a road piece
const KEEP_OFF_ENDS := 20.0              # (a piece's ends: junctions are found as such, _junction_near)
const APART := 400.0
const JUNCTION_OFF := 28.0              # (no road coming in across within this of it)
const ONE_IN := 24                       # (one candidate in 24 taken: about one each 600 m)

var streamer
var car
var _mesh: Mesh
var _seen := {}                          # tile key -> its node, planned
var _pending: Array = []                 # [tile node, at, dir, tries]
var _placed: Dictionary = {}             # "x,z" (10 m) -> Vector3: where they are (and were): never two near
var built: Array = []                    # (testing) the chicanes standing: [node, at]
var _t := 0.0
var _one_in := ONE_IN if not "--chicaneall" in OS.get_cmdline_user_args() else 1   # (testing: every place)
var _by_junction := 0
var _fresh: Array = []


func _ready() -> void:
	var m: Mesh = Streamer._scene_mesh("res://assets/city_props/police_barricade.glb")
	_mesh = Streamer._with_lods(m) if m else null
	if "--chicaneshots" in OS.get_cmdline_user_args():
		_shots.call_deferred()


func _process(dt: float) -> void:
	if streamer == null or _mesh == null:
		return
	_t += dt
	if _t >= 0.5:
		_t = 0.0
		for k in streamer.loaded:
			var tile: Node3D = streamer.loaded[k]
			if _seen.get(k) != tile:
				_seen[k] = tile
				_grid_add(tile)
				_fresh.append(tile)
		for tile in _fresh:                              # (planned once its neighbours' roads are in the grid too)
			if is_instance_valid(tile):
				_plan(tile)
		_fresh.clear()
		for k in _seen.keys():
			if not streamer.loaded.has(k):
				_seen.erase(k)
	_steer_traffic(dt)
	if "--chicanetraffic" in OS.get_cmdline_user_args():
		_traffic_probe(dt)
	for n in 2:                                         # (two a frame at most: rays and shape tests)
		if _pending.is_empty():
			break
		var p: Array = _pending.pop_front()
		if is_instance_valid(p[0]) and not _fit(p):
			p[3] += 1
			if p[3] < 30:
				_pending.append(p)


## The places on this tile's main roads where one goes.
func _plan(tile: Node3D) -> void:
	for r in tile.get_meta("roads", []):
		if r.get("fly", false) or not str(r["c"]) in MAIN or r.has("edge"):
			continue
		var p: PackedFloat32Array = r["p"]
		var n := p.size() / 3
		if n < 2:
			continue
		var total := 0.0
		for i in n - 1:
			total += Vector2(p[i * 3 + 3] - p[i * 3], p[i * 3 + 5] - p[i * 3 + 2]).length()
		var walked := 0.0
		var next := KEEP_OFF_ENDS
		for i in n - 1:
			var a := Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2])
			var b := Vector3(p[i * 3 + 3], p[i * 3 + 4], p[i * 3 + 5])
			var seg := Vector2(b.x - a.x, b.z - a.z).length()
			while next <= walked + seg and next <= total - KEEP_OFF_ENDS:
				var at := a.lerp(b, (next - walked) / maxf(seg, 0.01))
				next += STEP
				var key := Vector2i(roundi(at.x / 25.0), roundi(at.z / 25.0))
				if absi(hash(key)) % _one_in != 0 or _near_one(at):
					continue
				if _junction_near(at, r):
					_by_junction += 1
					continue
				var d := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
				_placed["%d,%d" % [roundi(at.x / 10.0), roundi(at.z / 10.0)]] = at
				_pending.append([tile, at, d, 0])
			walked += seg


## Another road meeting this one within JUNCTION_OFF of `at` (a junction, a side road joining): none there. Roads running
## alongside (this road on the next tile, its other carriageway) don't count: only those that come in across it.
func _junction_near(at: Vector3, mine: Dictionary) -> bool:
	var md := _dir_near(mine, at)
	var c := Vector2i(floori(at.x / 40.0), floori(at.z / 40.0))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for e in _grid.get(c + Vector2i(dx, dz), []):
				if e[0] == mine:
					continue
				var q: Vector2 = e[1]
				if q.distance_to(Vector2(at.x, at.z)) < JUNCTION_OFF and absf((e[2] as Vector3).dot(md)) < 0.9:
					return true
	return false


## Every road point of a tile in a 40 m grid, with its road and its way (for _junction_near).
var _grid := {}
func _grid_add(tile: Node3D) -> void:
	for r in tile.get_meta("roads", []):
		if r.get("fly", false):
			continue
		var p: PackedFloat32Array = r["p"]
		var n := p.size() / 3
		for i in n:
			var a := maxi(i - 1, 0)
			var b := mini(i + 1, n - 1)
			var dd := Vector3(p[b * 3] - p[a * 3], 0, p[b * 3 + 2] - p[a * 3 + 2])
			if dd.length() < 0.1:
				continue
			var c := Vector2i(floori(p[i * 3] / 40.0), floori(p[i * 3 + 2] / 40.0))
			if not _grid.has(c):
				_grid[c] = []
			_grid[c].append([r, Vector2(p[i * 3], p[i * 3 + 2]), dd.normalized()])


func _dir_near(r: Dictionary, at: Vector3) -> Vector3:
	var p: PackedFloat32Array = r["p"]
	var best := 0
	var bd := INF
	for i in p.size() / 3 - 1:
		var d := Vector2(p[i * 3] - at.x, p[i * 3 + 2] - at.z).length()
		if d < bd:
			bd = d
			best = i
	return Vector3(p[best * 3 + 3] - p[best * 3], 0, p[best * 3 + 5] - p[best * 3 + 2]).normalized()


func _near_one(at: Vector3) -> bool:
	for q in _placed.values():
		if Vector2((q as Vector3).x - at.x, (q as Vector3).z - at.z).length() < APART:
			return true
	return false


## Set one out at p (tile, at, dir): false to try again later (the ground not loaded yet).
func _fit(p: Array) -> bool:
	var tile: Node3D = p[0]
	var space := get_world_3d().direct_space_state
	var xf := Transform3D(Basis.looking_at(p[2], Vector3.UP), p[1])
	var lo = _edge(space, xf, -1.0)
	var hi = _edge(space, xf, 1.0)
	if lo == null or hi == null:
		return false
	var rows := _rows(float(lo) + 0.3, float(hi) - 0.3)
	if rows.is_empty():
		return true                                     # (too narrow here: none)
	for b in rows:
		if not _clear(space, xf, b):
			return true                                 # (something in the way: not here)
	var ch := Node3D.new()
	ch.name = "Chicane"
	tile.add_child(ch)
	ch.global_transform = xf
	var body := StaticBody3D.new()                     # (solid to him; the traffic weaves through: _steer_traffic)
	ch.add_child(body)
	ch.set_meta("ways", _ways(float(lo) + 0.3, float(hi) - 0.3))
	ch.set_meta("pieces", rows)
	for b in rows:
		var c: Vector3 = b
		var w: Vector3 = xf * Vector3(c.x, 0, c.z)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(w + Vector3.UP * 6.0, w - Vector3.UP * 6.0, 1))
		var y: float = (float(hit["position"].y) - xf.origin.y) if not hit.is_empty() else 0.0
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh
		mi.position = Vector3(c.x, y, c.z)
		mi.visibility_range_end = 400.0
		ch.add_child(mi)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(PIECE, 1.1, 0.4)
		cs.shape = bs
		cs.position = Vector3(c.x, y + 0.55, c.z)
		body.add_child(cs)
	built.append([ch, p[1]])
	print("CHICANE at %s: road x %.1f..%.1f, %d barricades" % [str(p[1].round()), float(lo), float(hi), rows.size()])
	return true


## The carriageways the chicane spans (x from, to, in its frame): the whole road, or each half of a wide one.
func _ways(lo: float, hi: float) -> Array:
	return [[lo, -0.3], [0.3, hi]] if hi - lo > 11.0 else [[lo, hi]]


## The traffic through them, as a driver takes one: slowing to 15 km/h from 30 m before it, over to the first row's
## opening, across to the second's, and back into the lane after (city_traffic.gd: "weave" across the lane,
## "chicane_slow" its speed). The barricades aren't obstacles to the traffic (they would stop behind them as behind a
## parked car, waiting to pass, and stay stuck in the second row).
const SLOW := 4.2
const LEAD := 22.0                       # metres before the first row the weave begins
func _steer_traffic(dt: float) -> void:
	var tr = get_parent().get("traffic")
	if tr == null or built.is_empty():
		return
	for v in tr.vehicles:
		var pos: Vector3 = v["pos"]
		var near = null
		for b in built:
			if is_instance_valid(b[0]) and Vector2((b[1] as Vector3).x - pos.x, (b[1] as Vector3).z - pos.z).length() < 45.0:
				near = b[0]
				break
		var weave := float(v.get("weave", 0.0))
		if near == null:
			if weave != 0.0 or v.has("chicane_slow"):
				v["weave"] = move_toward(weave, 0.0, dt * 1.2)
				if absf(float(v["weave"])) < 0.01:
					v["weave"] = 0.0
					v.erase("chicane_slow")
			continue
		var xf: Transform3D = (near as Node3D).global_transform
		var fwd: Vector3 = v["fwd"]
		var left := Vector3(fwd.z, 0.0, -fwd.x)
		var lp: Vector3 = xf.affine_inverse() * (pos - left * weave)    # (where its lane has it, without the weave)
		var way := -signf(xf.basis.z.dot(fwd))                  # 1: going −Z in the chicane's frame
		if absf(xf.basis.z.dot(fwd)) < 0.5:
			continue                                            # (crossing it: not through it)
		var u := -lp.z * way                                    # along its way through, 0 at the middle
		var cw = null
		for w in near.get_meta("ways", []):
			if lp.x >= float(w[0]) - 1.0 and lp.x <= float(w[1]) + 1.0:
				cw = w
		if cw == null or absf(u) > ROW + LEAD:
			v["weave"] = move_toward(weave, 0.0, dt * 1.2)
			v.erase("chicane_slow")
			continue
		var rows: Array = []                                    # [u of the row, x of its opening's middle]
		for z in [ROW, -ROW]:
			var c0 := INF
			var c1 := -INF
			for pc in near.get_meta("pieces", []):
				if absf((pc as Vector3).z - z) < 0.1 and (pc as Vector3).x >= float(cw[0]) - 0.1 and (pc as Vector3).x <= float(cw[1]) + 0.1:
					c0 = minf(c0, (pc as Vector3).x - PIECE * 0.5)
					c1 = maxf(c1, (pc as Vector3).x + PIECE * 0.5)
			if c0 == INF:
				continue
			var open_lo := float(cw[0]) if float(cw[0]) < c0 - 0.5 and c0 - float(cw[0]) > float(cw[1]) - c1 else c1
			var open_hi := c0 if open_lo == float(cw[0]) else float(cw[1])
			rows.append([-z * way, (open_lo + open_hi) * 0.5])
		if rows.is_empty():
			continue
		rows.sort_custom(func(a, b): return a[0] < b[0])
		var tx := lp.x                                          # the x it wants here, in the chicane's frame
		var first: Array = rows[0]
		var last: Array = rows[rows.size() - 1]
		if u < float(first[0]) - 3.0:
			tx = lerpf(lp.x, float(first[1]), smoothstep(float(first[0]) - LEAD, float(first[0]) - 3.0, u))
		elif u <= float(first[0]) + 1.5:
			tx = float(first[1])
		elif rows.size() > 1 and u < float(last[0]) - 3.0:
			tx = lerpf(float(first[1]), float(last[1]), smoothstep(float(first[0]) + 1.5, float(last[0]) - 3.0, u))
		elif u <= float(last[0]) + 1.5:
			tx = float(last[1])
		else:
			tx = lerpf(float(last[1]), lp.x, smoothstep(float(last[0]) + 1.5, float(last[0]) + LEAD, u))
		var want: float = (tx - lp.x) * xf.basis.x.dot(left)
		v["weave"] = move_toward(weave, want, dt * clampf(0.5 + float(v["speed"]) * 0.45, 0.5, 2.5))
		v["chicane_slow"] = SLOW


## The barricades' centres (in the chicane's frame, on the road) for a road from x lo to hi: one carriageway's
## chicane, or each carriageway's on a wide road. Empty if it's too narrow.
func _rows(lo: float, hi: float) -> Array:
	var out: Array = []
	if hi - lo > 11.0:
		out.append_array(_chicane(lo, -0.3, 1.0))      # his side: −Z the traffic's way, the kerb at lo
		out.append_array(_chicane(hi, 0.3, -1.0))      # the other side: the traffic coming +Z, its kerb at hi
	else:
		out.append_array(_chicane(lo, hi, 1.0))
	return out


## A chicane between x kerb and x far (the kerb's row first, for traffic going the way `way` says: 1 = −Z).
func _chicane(kerb: float, far: float, way: float) -> Array:
	var span := absf(far - kerb)
	if span < PIECE + 3.0:
		return []
	var n := maxi(1, floori((span - OPENING) / PIECE + 0.3))
	n = mini(n, maxi(1, floori(span * 0.55 / (PIECE + 0.05))))   # (each row about half the way across at most: a bus
	                                                              #  turns through easily)
	if span - (n * PIECE + (n - 1) * 0.05) < 3.0:
		n = maxi(1, n - 1)
	var s := signf(far - kerb)
	var out: Array = []
	for k in n:
		out.append(Vector3(kerb + s * (PIECE * 0.5 + k * (PIECE + 0.05)), 0.0, ROW * way))
		out.append(Vector3(far - s * (PIECE * 0.5 + k * (PIECE + 0.05)), 0.0, -ROW * way))
	return out


## Where the road surface ends to one side, in the frame xf: the narrowest of three across (where the rows stand);
## null if the ground there isn't loaded yet.
func _edge(space: PhysicsDirectSpaceState3D, xf: Transform3D, side: float):
	var edge := 99.0
	for z in [ROW, 0.0, -ROW]:
		var last := 0.0
		for k in 64:
			var x: float = side * k * 0.25
			var w: Vector3 = xf * Vector3(x, 0, z)
			var q := PhysicsRayQueryParameters3D.create(w + Vector3.UP * 6.0, w - Vector3.UP * 6.0, 1)
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				return null
			var sn = Surfaces.shape_node(hit)
			var surf := str((sn as Node).get_meta("surface", "")) if sn is Node else ""
			if not surf in ["asphalt", "earth", "gravel"]:
				break
			last = x
		edge = minf(edge, absf(last))
	return side * edge


## Nothing standing where a barricade would go (a parked vehicle, a pole, a wall, a car going by).
func _clear(space: PhysicsDirectSpaceState3D, xf: Transform3D, c: Vector3) -> bool:
	var sh := BoxShape3D.new()
	sh.size = Vector3(PIECE + 0.4, 0.8, 1.0)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.transform = Transform3D(xf.basis, xf * (c + Vector3(0, 0.8, 0)))
	if car:
		q.exclude = [(car as CollisionObject3D).get_rid()]
	for r in space.intersect_shape(q, 8):
		var sn = Surfaces.shape_node(r)
		var surf := str((sn as Node).get_meta("surface", "")) if sn is Node else ""
		if surf in ["asphalt", "earth", "gravel"]:
			continue
		return false
	return true


## (testing) --chicanetraffic: every 5 s, the traffic by the chicanes: how many within 30 m, how many of those
## stopped, how many inside a barricade, how many got through (from one side of it to the other).
var _ct_t := 0.0
var _ct_side := {}
var _ct_through := 0
var _ct_inside := 0
var _ct_inside_kinds := {}
var _ct_kinds := {}
func _traffic_probe(dt: float) -> void:
	var tr = get_parent().get("traffic")
	if tr == null:
		return
	var near := 0
	var stopped := 0
	var inside := 0
	for b in built:
		if not is_instance_valid(b[0]):
			continue
		var inv: Transform3D = (b[0] as Node3D).global_transform.affine_inverse()
		for v in tr.vehicles:
			var lp: Vector3 = inv * (v["pos"] as Vector3)
			if absf(lp.x) > 12.0 or absf(lp.z) > 30.0:
				continue
			near += 1
			if absf(float(v["speed"])) < 0.5:
				stopped += 1
			var key := str((v["body"] as Object).get_instance_id()) + "@" + str((b[0] as Node).get_instance_id())
			var sd := signf(lp.z)
			if _ct_side.has(key) and _ct_side[key] != sd and absf(lp.z) > 8.0:
				_ct_through += 1
				_ct_kinds[str(v["kind"])] = int(_ct_kinds.get(str(v["kind"]), 0)) + 1
			if absf(lp.z) > 8.0:
				_ct_side[key] = sd
			for cs in (b[0] as Node).find_children("*", "CollisionShape3D", true, false):
				var c: Vector3 = (cs as Node3D).position
				if absf(lp.x - c.x) < 1.5 and absf(lp.z - c.z) < 0.6:
					inside += 1
					_ct_inside_kinds[str(v["kind"])] = true
	_ct_inside += inside
	_ct_t += dt
	if _ct_t >= 5.0:
		_ct_t = 0.0
		print("CHICANETRAFFIC %d chicanes: %d vehicles near, %d stopped; frames inside a barricade %d (%s); through %d %s" % [built.size(), near, stopped, _ct_inside, str(_ct_inside_kinds.keys()), _ct_through, str(_ct_kinds)])


## (testing) --chicaneshots: the nearest one, from above and from the road coming at it; then quit.
func _shots() -> void:
	var tree := get_tree()
	var waited := 0.0
	while built.is_empty() and waited < 90.0:
		await tree.create_timer(1.0).timeout
		waited += 1.0
	if built.is_empty():
		print("CHICANESHOTS none built near (%d places left out by a junction, %d waiting)" % [_by_junction, _pending.size()])
		tree.quit()
		return
	await tree.create_timer(3.0).timeout
	var best: Array = built[0]
	for b in built:
		if car and (b[1] as Vector3).distance_to(car.global_position) < (best[1] as Vector3).distance_to(car.global_position):
			best = b
	var xf: Transform3D = (best[0] as Node3D).global_transform
	var cam := Camera3D.new()
	cam.fov = 60.0
	add_child(cam)
	cam.global_position = xf * Vector3(0, 28.0, 4.0)
	cam.look_at(xf * Vector3(0, 0, -1.0), Vector3.UP)
	cam.make_current()
	await tree.create_timer(1.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://chicane_top.jpg"), 0.85)
	cam.global_position = xf * Vector3(-2.5, 1.4, 30.0)
	cam.look_at(xf * Vector3(-1.0, 0.8, -4.0), Vector3.UP)
	await tree.create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://chicane_drive.jpg"), 0.85)
	print("CHICANESHOTS %d built; pictured the one at %s" % [built.size(), str((best[1] as Vector3).round())])
	tree.quit()
