extends Node3D
## Standing water after rain (the world-physics brief, stage 2): puddles and flooded roads.
##   dips      water runs down a road and stays at its lowest points: each loaded tile's road centrelines are walked
##             for sag points (a point lower than the road 25–60 m either side of it by over 0.45 m, and the lowest
##             of its stretch), never on a flyover. In steady heavy rain the dip fills (the water rising about a
##             centimetre a game minute, to 0.4 m at most, its edge where the road climbs out of it), and drains
##             after (about a centimetre in four game minutes). Its water is the city's water (water_physics.gd):
##             Karthik wades through it and won't walk in over his chest; a vehicle is slowed by it, aquaplanes on
##             a thin sheet at speed, and drowns its engine past its wading depth (a scooter's 0.22 m first);
##             anything that floats, floats. Drawn as a sheet of brown rainwater on the road.
##   puddles   the potholes hold water when the roads are wet (city_potholes.gd: the tyres throw it up, a tyre at
##             speed aquaplanes); on foot, a step into one splashes.
## Approximations: a dip's water is flat and fills evenly (no flow down the road, no drains, no rising from the side);
## its outline is a box round the stretch of road under its level, so a little can sit on a kerb or verge beside it.
## Heavy rain is the weather's "rain" over 0.6 (the drizzle never floods).

const WaterPhysics := preload("res://scripts/physics/water_physics.gd")
const Splash := preload("res://scripts/physics/splash.gd")
const MAX_DEPTH := 0.4                 # m a dip fills to
const FILL_PER_MIN := 0.01             # m a game minute in heavy rain
const DRAIN_PER_MIN := 0.0025          # m a game minute once it eases off
const SAG_DROP := 0.45                 # m lower than the road either side, to hold water

var city
var dips := {}                         # key → {c: Vector3 (the low point), dir: Vector3, half_w, pts: [Vector3...] its road,
                                       #        level: float (above the low point), body: {} (water_physics), mesh}
var _scanned := {}                     # tile key → true
var _t := 0.0
var _last_min := -1.0
var _walk_hole := []
var _mat: StandardMaterial3D
var depth_override := -1.0             # (testing: a fixed depth for every dip)


func _ready() -> void:
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.36, 0.3, 0.2, 0.78)       # (rainwater on a road: brown, silty, a sky sheen)
	_mat.roughness = 0.08
	_mat.metallic = 0.15
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED


func _sim():
	return city.fines.sim if city and city.fines else null


func _process(dt: float) -> void:
	if city == null or city.streamer == null or _sim() == null:
		return
	_t -= dt
	if _t <= 0.0:
		_t = 2.0
		_scan()
	_rise()
	_walker_puddles()


## The dips of tiles newly loaded (once a tile; a tile unloaded takes its dips' water with it).
func _scan() -> void:
	var s = city.streamer
	for k in s.loaded:
		if _scanned.has(k):
			continue
		_scanned[k] = true
		var node: Node3D = s.loaded[k]
		for r in node.get_meta("roads", []):
			if r.get("fly", false):
				continue
			_sags(r, k)
	for k in _scanned.keys():
		if not s.loaded.has(k):
			_scanned.erase(k)
			for dk in dips.keys():
				if dips[dk]["tile"] == k:
					_drop(dk)


func _sags(r: Dictionary, tile: Vector2i) -> void:
	var p: PackedFloat32Array = r["p"]
	var n := p.size() / 3
	if n < 3:
		return
	var pts: Array = []
	var dist: Array = [0.0]
	for i in n:
		pts.append(Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2]))
		if i > 0:
			dist.append(float(dist[i - 1]) + (pts[i] as Vector3).distance_to(pts[i - 1]))
	for i in range(1, n - 1):
		var c: Vector3 = pts[i]
		var hi_a := -INF
		var hi_b := -INF
		var low := true
		for j in n:
			var dd := float(dist[j]) - float(dist[i])
			if absf(dd) > 60.0 or j == i:
				continue
			var y: float = (pts[j] as Vector3).y
			if absf(dd) < 25.0 and y < c.y:
				low = false                                  # (not the lowest of its stretch)
			if dd < 0.0:
				hi_a = maxf(hi_a, y)
			else:
				hi_b = maxf(hi_b, y)
		if not low or hi_a - c.y < SAG_DROP or hi_b - c.y < SAG_DROP:
			continue
		var key := "%d,%d" % [roundi(c.x / 6.0), roundi(c.z / 6.0)]
		if dips.has(key):
			continue
		var a: Vector3 = pts[maxi(i - 1, 0)]
		var b: Vector3 = pts[mini(i + 1, n - 1)]
		var dir := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
		var near: Array = []
		for j in n:
			if absf(float(dist[j]) - float(dist[i])) <= 60.0:
				near.append(pts[j])
		dips[key] = {"c": c, "dir": dir, "half_w": float(r["w"]) * 0.5 + 0.3, "pts": near, "level": 0.0, "body": {},
			"mesh": null, "tile": tile}


## How far the water at a dip reaches at this level: the stretch of its road under it, as a box along the road.
func _outline(dp: Dictionary, top: float) -> PackedVector2Array:
	var c: Vector3 = dp["c"]
	var dir: Vector3 = dp["dir"]
	var lo := 0.0
	var hi := 0.0
	for q in dp["pts"]:
		var qq: Vector3 = q
		if qq.y < top:
			var along := (qq - c).dot(dir)
			lo = minf(lo, along)
			hi = maxf(hi, along)
	lo -= 2.0                                                # (to where the road meets the surface between samples)
	hi += 2.0
	var side := Vector3(dir.z, 0, -dir.x) * float(dp["half_w"])
	var out := PackedVector2Array()
	for v in [c + dir * lo + side, c + dir * hi + side, c + dir * hi - side, c + dir * lo - side]:
		out.append(Vector2((v as Vector3).x, (v as Vector3).z))
	return out


## The rain: in heavy rain the dips fill, after it they drain (by the game's clock: a skipped hour fills an hour's
## worth); each dip's water registered with water_physics.gd while there's any, its sheet drawn.
func _rise() -> void:
	var sim = _sim()
	var m := float(sim.minute) + float(sim.day) * 1440.0
	if _last_min < 0.0:
		_last_min = m
		return
	var dm := clampf(m - _last_min, 0.0, 240.0)
	_last_min = m
	var rain := float(sim.wx.get("rain", 0.0))
	for key in dips:
		var dp: Dictionary = dips[key]
		var lv := float(dp["level"])
		if depth_override >= 0.0:
			lv = depth_override
		elif rain > 0.6:
			lv = minf(lv + FILL_PER_MIN * dm * clampf((rain - 0.6) / 0.3, 0.3, 1.0), MAX_DEPTH)
		else:
			lv = maxf(lv - DRAIN_PER_MIN * dm, 0.0)
		var has := not (dp["body"] as Dictionary).is_empty()
		if absf(lv - float(dp["level"])) < 0.002 and has == (lv > 0.02):
			continue
		dp["level"] = lv
		_show(dp)


func _show(dp: Dictionary) -> void:
	var lv := float(dp["level"])
	var c: Vector3 = dp["c"]
	var top := c.y + lv
	if lv <= 0.02:
		if not (dp["body"] as Dictionary).is_empty():
			WaterPhysics._bodies.erase(dp["body"])
			dp["body"] = {}
		if dp["mesh"] and is_instance_valid(dp["mesh"]):
			(dp["mesh"] as Node3D).visible = false
		return
	var poly := _outline(dp, top)
	var body: Dictionary = dp["body"]
	if body.is_empty() or not WaterPhysics._bodies.has(body):
		WaterPhysics.add(poly, top)
		dp["body"] = WaterPhysics._bodies[-1]
		dp["body"]["flood"] = true
	else:
		var lo := Vector2(INF, INF)
		var hi := -lo
		for q in poly:
			lo = lo.min(q)
			hi = hi.max(q)
		body["poly"] = poly
		body["level"] = top
		body["box"] = Rect2(lo, hi - lo)
	var mi: MeshInstance3D = dp["mesh"]
	if mi == null or not is_instance_valid(mi):
		mi = MeshInstance3D.new()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.material_override = _mat
		add_child(mi)
		dp["mesh"] = mi
	var st := SurfaceTool.new()                              # (the sheet: the outline at the water's height)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for t in [[0, 1, 2], [0, 2, 3]]:
		for i in t:
			st.add_vertex(Vector3(poly[i].x, top, poly[i].y))
	mi.mesh = st.commit()
	mi.visible = true


func _drop(key: String) -> void:
	var dp: Dictionary = dips[key]
	if not (dp["body"] as Dictionary).is_empty():
		WaterPhysics._bodies.erase(dp["body"])
	if dp["mesh"] and is_instance_valid(dp["mesh"]):
		(dp["mesh"] as Node3D).queue_free()
	dips.erase(key)


## On foot through the puddles in the potholes after rain: a splash at each step into one.
func _walker_puddles() -> void:
	var w: Node3D = city.walker
	var sim = _sim()
	if w == null or float(sim.wet) < 0.3:
		_walk_hole = []
		return
	var hole: Array = city.streamer.pothole_at(w.global_position)
	if hole.is_empty():
		_walk_hole = []
		return
	if hole == _walk_hole:
		return
	_walk_hole = hole
	var v := Vector2((w as CharacterBody3D).velocity.x, (w as CharacterBody3D).velocity.z).length()
	if v > 0.4:
		Splash.burst(city, w.global_position + Vector3.UP * 0.05, clampf(v / 4.0, 0.15, 0.6) * float(sim.wet))
		Splash.ring(city, Vector3(w.global_position.x, (hole[0] as Vector3).y, w.global_position.z), 0.5)
		if "--puddletest" in OS.get_cmdline_user_args():
			print("PUDDLE on foot into a pothole's water at %.1f m/s" % v)


## (testing) the dips found near p, nearest first: [key, low point, how much lower than the road round it]
func dips_near(p: Vector3, reach := 400.0) -> Array:
	var out: Array = []
	for key in dips:
		var c: Vector3 = dips[key]["c"]
		if c.distance_to(p) < reach:
			out.append([key, c])
	out.sort_custom(func(a, b): return (a[1] as Vector3).distance_to(p) < (b[1] as Vector3).distance_to(p))
	return out


# ---- (testing) --floodtest ----
## --floodtest: the rain's floods in the city. The dips found round the start; heavy rain for 40 game minutes (the
## clock run on): how high the nearest one fills; then at a fixed 0.35 m: Karthik walking down the road into it, his
## scooter ridden into it, the city's car through a 3 cm sheet of it at 70 km/h (aquaplaning); then the rain stopped
## and the clock run on: it drains. FLOOD lines; pictures in user://flood/.
func run_test() -> void:
	var tree := get_tree()
	var sim = _sim()
	await tree.create_timer(10.0).timeout
	var at: Vector3 = city.car.global_position
	_scan()
	var near := dips_near(at, 600.0)
	print("FLOOD dips found in the loaded tiles: %d (%d within 600 m)" % [dips.size(), near.size()])
	if near.is_empty():
		print("FLOOD FAIL: no dip")
		tree.quit()
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://flood"))
	var key: String = near[0][0]
	var dp: Dictionary = dips[key]
	var c: Vector3 = dp["c"]
	var dir: Vector3 = dp["dir"]
	var lows := []
	for q in dp["pts"]:
		lows.append((q as Vector3).y - c.y)
	print("FLOOD the dip at (%.0f, %.0f): the road %.2f m higher %0.f m either side" % [c.x, c.z, minf(lows.max(), 9.0), 60.0])
	# 1. heavy rain, 40 game minutes
	sim.weather = "rain"
	sim.wx = sim.WEATHER["rain"].duplicate()
	if city.get("weather"):
		city.weather.set_weather("rain")
	for k in 8:
		sim.minute += 5.0
		await tree.create_timer(0.3).timeout
		print("FLOOD rain +%d min: water %.2f m deep at the dip" % [(k + 1) * 5, float(dp["level"])])
	# the camera on the dip
	var cam := Camera3D.new()
	add_child(cam)
	var side := Vector3(dir.z, 0, -dir.x)
	cam.global_position = c + side * 9.0 - dir * 6.0 + Vector3.UP * 3.5
	cam.look_at(c, Vector3.UP)
	cam.make_current()
	depth_override = 0.35
	await tree.create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://flood/1_flooded.jpg"), 0.85)
	# 2. on foot into it
	var start := c - dir * 16.0
	var gy: float = city.streamer.height_at(start.x, start.z)
	city.car.global_position = start + side * 4.0 + Vector3.UP * 1.0
	await tree.create_timer(1.0).timeout
	city.toggle_on_foot()
	await tree.create_timer(1.0).timeout
	var w = city.walker
	w.spawn_at(Vector3(start.x, gy + 0.2, start.z), c)
	w.activate()
	cam.make_current()
	w.auto_input = Vector2(0, -1)
	var deepest := 0.0
	for k in 14:
		await tree.create_timer(1.0).timeout
		var hv := Vector2(w.velocity.x, w.velocity.z).length()
		deepest = maxf(deepest, float(w.water_depth))
		print("FLOOD on foot %2d s: water %.2f m, %.2f m/s, %.1f m from the dip" % [k + 1, float(w.water_depth), hv, Vector2(w.global_position.x - c.x, w.global_position.z - c.z).length()])
		if k == 9:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://flood/2_wading.jpg"), 0.85)
	w.auto_input = Vector2.INF
	print("FLOOD on foot: deepest %.2f m (0.35 m of water: he wades through)" % deepest)
	# 3. the scooter ridden into it, and 4. the car over a thin sheet at speed
	city.toggle_on_foot()
	await tree.create_timer(1.5).timeout
	for run in [["karthik_scooter", 0.35, 8.0, 0.8], ["", 0.03, 19.5, 1.0]]:
		var car = city.car
		if str(run[0]) != "":
			car.configure(str(run[0]))
		depth_override = float(run[1])
		await tree.create_timer(0.5).timeout
		var back := c - dir * (45.0 if float(run[2]) > 15.0 else 22.0)
		var by: float = city.streamer.height_at(back.x, back.z)
		car.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), Vector3(back.x, by + 0.8, back.z))
		if (car.forward() as Vector3).dot(dir) < 0.0:
			car.global_transform = Transform3D(Basis.looking_at(-dir, Vector3.UP), Vector3(back.x, by + 0.8, back.z))
		car.linear_velocity = dir * float(run[2])
		car.autopilot = true
		car.in_brake = 0.0
		car.in_steer = 0.0
		car.in_throttle = float(run[3])
		var most := 0.0
		for k in 30:
			await tree.create_timer(0.25).timeout
			most = maxf(most, float(car.aqua))
			if k % 4 == 0:
				print("FLOOD %s %.1f s: %.0f km/h, water %.2f m, aquaplaning %.2f, engine %s" % [car.vehicle, (k + 1) * 0.25, absf(float(car.speed)) * 3.6, float(car.water_depth), float(car.aqua), "drowned" if car.water_stalled else "running"])
			if k == 10:
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://flood/3_%s.jpg" % car.vehicle), 0.85)
		print("FLOOD %s through %.2f m of water: most aquaplaning %.2f, engine %s" % [car.vehicle, float(run[1]), most, "drowned" if car.water_stalled else "running"])
		car.autopilot = false
	# 5. the rain stops: it drains
	depth_override = -1.0
	dp["level"] = 0.35
	sim.weather = "clear"
	sim.wx = sim.WEATHER["clear"].duplicate()
	if city.get("weather"):
		city.weather.set_weather("clear")
	for k in 6:
		sim.minute += 30.0
		await tree.create_timer(0.3).timeout
		print("FLOOD dry +%d min: water %.2f m" % [(k + 1) * 30, float(dp["level"])])
	print("FLOOD done")
	tree.quit()
