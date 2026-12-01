extends Node
## (testing) --groundtest: world physics stage 3, the ground. Karthik walks 8 s and the city's car drives 6 s at the
## same throttle on each kind of ground round the start: the street (asphalt), open ground (grass), a forest pocket's
## floor, and the same open ground soaked (mud); his pace and the car's speed measured on each, and the surface each
## felt (gait.gd surface, jeep.gd surface). GROUND lines.

var city


func _ground_kind(p: Vector3) -> String:
	var space: PhysicsDirectSpaceState3D = city.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 3.0, p + Vector3.DOWN * 3.0)
	q.collision_mask = 1
	var hit := space.intersect_ray(q)
	if hit.is_empty() or not hit["collider"] is CollisionObject3D:
		return ""
	var co := hit["collider"] as CollisionObject3D
	if co.get_shape_owners().is_empty():
		return ""
	var sn = co.shape_owner_get_owner(co.shape_find_owner(int(hit["shape"])))
	return str((sn as Node).get_meta("surface", "")) if sn is Node else ""


## A flat-ish 30 m run of this kind of ground near p (along +x or +z), its start and way; {} if none.
func _run_of(p: Vector3, want: String, forest := false) -> Dictionary:
	var s = city.streamer
	for r in [0.0, 30.0, 60.0, 90.0, 130.0, 180.0, 240.0]:
		for a in 12:
			var ang: float = a * TAU / 12.0
			var o: Vector3 = p + Vector3(cos(ang), 0, sin(ang)) * float(r)
			for dir in [Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, 0, -1)]:
				var ok := true
				var y0: float = s.height_at(o.x, o.z)
				if is_nan(y0):
					ok = false
				for k in 7:
					if not ok:
						break
					var q: Vector3 = o + dir * (k * 5.0)
					var y: float = s.height_at(q.x, q.z)
					if is_nan(y) or absf(y - y0) > 1.2 or _ground_kind(Vector3(q.x, y, q.z)) != want \
							or (forest and s.forest_at(q.x, q.z) != "forest") or (not forest and want == "ground" and s.forest_at(q.x, q.z) == "forest") \
							or s.solid_at(Vector3(q.x, y, q.z)):
						ok = false
				if ok:
					return {"at": Vector3(o.x, y0, o.z), "dir": dir}
	return {}


func run_test() -> void:
	var tree := get_tree()
	await tree.create_timer(12.0).timeout
	var sim = city.fines.sim
	var at: Vector3 = city.car.global_position
	var pk: Vector3 = at
	var best := INF
	for p in city.streamer.forest_pockets:               # (the nearest forest pocket)
		var cc: Vector2 = (p["bbox"] as Rect2).get_center()
		var dd := cc.distance_to(Vector2(at.x, at.z))
		if dd < best:
			best = dd
			pk = Vector3(cc.x, at.y, cc.y)
	var runs := {"asphalt": _run_of(at, "asphalt"), "grass": _run_of(at, "ground")}
	city.car.global_position = pk + Vector3.UP * 30.0     # (to the pocket: its tiles in)
	city.car.freeze = true
	await tree.create_timer(12.0).timeout
	runs["forest"] = _run_of(pk, "ground", true)
	runs["mud"] = runs["grass"]
	for k in runs:
		print("GROUND %s run: %s" % [k, "found at %s" % str((runs[k]["at"] as Vector3).snapped(Vector3.ONE)) if not (runs[k] as Dictionary).is_empty() else "none near"])
	city.car.freeze = false
	for k in ["asphalt", "grass", "forest", "mud"]:
		var r: Dictionary = runs[k]
		if r.is_empty():
			continue
		sim.wet = 1.0 if k == "mud" else 0.0
		if city.get("weather"):
			city.weather.set_weather("rain" if k == "mud" else "clear")
		sim.weather = "rain" if k == "mud" else "clear"
		sim.wx = sim.WEATHER[sim.weather].duplicate()
		var a: Vector3 = r["at"]
		var dir: Vector3 = r["dir"]
		# the car: from rest, the same throttle, 6 s
		var car = city.car
		if city.walker:
			city.toggle_on_foot()
			await tree.create_timer(1.0).timeout
		car.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), a + Vector3.UP * 0.8)
		if (car.forward() as Vector3).dot(dir) < 0.0:
			car.global_transform = Transform3D(Basis.looking_at(-dir, Vector3.UP), a + Vector3.UP * 0.8)
		car.linear_velocity = Vector3.ZERO
		await tree.create_timer(1.5).timeout
		car.autopilot = true
		car.in_brake = 0.0
		car.in_steer = 0.0
		car.in_throttle = 0.6
		await tree.create_timer(6.0).timeout
		print("GROUND car on %-7s: %.0f km/h after 6 s at the same throttle (its tyres felt %s, grip ×%.2f)" % [k, absf(float(car.speed)) * 3.6, str(car.surface), float(car._surface_grip) * float(car._wet_grip())])
		car.in_throttle = 0.0
		car.in_brake = 1.0
		await tree.create_timer(2.0).timeout
		car.autopilot = false
		# Karthik: 8 s walking from the same place
		car.global_position = a - dir * 6.0 + Vector3(dir.z, 0, -dir.x) * 4.0 + Vector3.UP
		await tree.create_timer(1.0).timeout
		city.toggle_on_foot()
		await tree.create_timer(1.0).timeout
		var w = city.walker
		w.spawn_at(a + Vector3.UP * 0.2, a + dir * 10.0)
		w.activate()
		await tree.create_timer(0.8).timeout
		w.auto_input = Vector2(0, -1)
		var p0: Vector3 = w.global_position
		await tree.create_timer(8.0).timeout
		var felt := str(w.gait.surface) if w.get("gait") else "?"
		print("GROUND on foot on %-7s: %.2f m/s over 8 s (his feet felt %s)" % [k, Vector2(w.global_position.x - p0.x, w.global_position.z - p0.z).length() / 8.0, felt])
		w.auto_input = Vector2.INF
	print("GROUND done")
	tree.quit()
