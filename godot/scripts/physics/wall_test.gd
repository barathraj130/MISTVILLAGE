extends Node
## (testing) --walltest: his car at a building's wall, straight on, at 30, 60 and 90 km/h (coasting, no throttle),
## and how it ends: through the wall or not (the car's middle past the wall's face), how far its front got in, how
## fast it came back off, whether the crash registered (jeep.gd's CRASH line), its speed a second later. Prints
## WALLTEST lines and saves a picture of each (user://walltest_<kmh>.jpg). --walltest=x,z: start from there.

var city
var _cands: Array = []                     # every wall found (nearest first): angled runs try them in turn
const CASES := [[60.0, 0.0], [90.0, 30.0], [60.0, 45.0], [90.0, 45.0], [60.0, 60.0], [90.0, 60.0]]   # km/h, degrees off square


func _ready() -> void:
	_run.call_deferred()


## The city surface a ray hit ("ground", "asphalt", "concrete": buildings and footpaths...), or "".
func _surface(h: Dictionary) -> String:
	if not (h["collider"] is CollisionObject3D):
		return ""
	var co := h["collider"] as CollisionObject3D
	var oid := co.shape_find_owner(int(h["shape"]))
	var sn = co.shape_owner_get_owner(oid) if oid >= 0 else null
	return str((sn as Node).get_meta("surface", "")) if sn is Node else ""


## A building's wall near `p` with 25 m of clear run-up in front of it: {"at", "normal"} or {}.
func _find_wall(p: Vector3) -> Dictionary:
	var space := get_viewport().get_world_3d().direct_space_state
	var body = city.streamer.body
	var best := {}
	var bd := INF
	for r: float in [0.0, 30.0, 60.0]:
		for i in 16:
			var o := p + Vector3(sin(i * TAU / 16.0), 0.0, cos(i * TAU / 16.0)) * r
			var g: float = city.streamer.height_at(o.x, o.z)
			if is_nan(g):
				continue
			for j in 24:
				var dir := Vector3(sin(j * TAU / 24.0), 0.0, cos(j * TAU / 24.0))
				var from := Vector3(o.x, g + 1.0, o.z)
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * 40.0))
				if hit.is_empty() or hit["collider"] != body:
					continue
				var n: Vector3 = hit["normal"]
				if absf(n.y) > 0.2 or n.dot(-dir) < 0.85:          # (a wall, faced nearly square on)
					continue
				if _surface(hit) != "concrete":                    # (a building's wall: not a cut in the ground)
					continue
				var upright := true                                # (and a building's: upright from low to over a car)
				for hh: float in [-0.6, 0.2, 1.4]:
					var o3: Vector3 = hit["position"] + Vector3(hit["normal"]) * 0.6 + Vector3.UP * hh
					var h3 := space.intersect_ray(PhysicsRayQueryParameters3D.create(o3, o3 - Vector3(hit["normal"]) * 1.2))
					if h3.is_empty() or _surface(h3) != "concrete" or absf((h3["normal"] as Vector3).y) > 0.2:
						upright = false
				if not upright:
					continue
				var d := from.distance_to(hit["position"])
				var nn := Vector3(n.x, 0.0, n.z).normalized()
				var side := nn.cross(Vector3.UP)
				var clear := 40.0                                  # (free road in front of the wall, a car's width)
				for off: float in [-1.1, 0.0, 1.1]:
					var f0: Vector3 = hit["position"] + nn * 0.3 + side * off
					for hgt: float in [0.0, 0.8]:
						var b := space.intersect_ray(PhysicsRayQueryParameters3D.create(f0 + Vector3.UP * hgt, f0 + Vector3.UP * hgt + nn * 40.0))
						if not b.is_empty():
							clear = minf(clear, f0.distance_to(b["position"]))
				if clear < 9.0:
					continue
				var gs: float = city.streamer.height_at(hit["position"].x + nn.x * 6.0, hit["position"].z + nn.z * 6.0)
				if is_nan(gs) or absf(gs - g) > 1.0:
					continue
				var cand := {"at": hit["position"] - Vector3.UP * 1.0, "normal": nn, "clear": clear, "d": o.distance_to(p) + d}
				_cands.append(cand)
				if o.distance_to(p) + d < bd:
					bd = o.distance_to(p) + d
					best = cand
	_cands.sort_custom(func(a, b): return float(a["d"]) < float(b["d"]))
	return best


func _run() -> void:
	var tree := get_tree()
	await tree.create_timer(12.0).timeout
	var car: RigidBody3D = city.car
	var start := car.global_position
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--walltest="):
			var xz := a.get_slice("=", 1).split(",")
			start = Vector3(float(xz[0]), 0.0, float(xz[1]))
	if "--freeroll" in OS.get_cmdline_user_args():       # (no wall: does it keep its speed on its own? along a clear street)
		var w0 := _find_wall(start)
		var space0 := get_viewport().get_world_3d().direct_space_state
		var f0 := Vector3.ZERO
		var p0 := Vector3.ZERO
		for cand in _cands:
			for sgn: float in [1.0, -1.0]:
				var dirp: Vector3 = (cand["normal"] as Vector3).cross(Vector3.UP).normalized() * sgn
				var o: Vector3 = cand["at"] + (cand["normal"] as Vector3) * 3.0 + Vector3.UP * 0.6
				var b0 := space0.intersect_ray(PhysicsRayQueryParameters3D.create(o, o + dirp * 40.0))
				if b0.is_empty():
					f0 = dirp
					p0 = o
					break
			if f0 != Vector3.ZERO:
				break
		if f0 == Vector3.ZERO:
			print("FREEROLL no clear 40 m street found")
			tree.quit()
			return
		car.freeze = true
		car.global_transform = Transform3D(Basis.looking_at(-f0, Vector3.UP), p0)
		await tree.physics_frame
		car.freeze = false
		car.linear_velocity = f0 * 25.0
		for k in 6:
			await tree.create_timer(0.1).timeout
			print("FREEROLL %.1f s: %.1f km/h, along %.1f, brake %.2f, hand %s, gear %d" % [(k + 1) * 0.1, car.linear_velocity.length() * 3.6,
				car.linear_velocity.dot(f0) * 3.6, float(car.in_brake), str(car.in_handbrake), int(car.gear)])
		tree.quit()
		return
	var wall := _find_wall(start)
	if wall.is_empty():
		print("WALLTEST no wall with a clear run-up found near %s" % str(start))
		tree.quit()
		return
	var face: Vector3 = wall["at"]
	var n: Vector3 = wall["normal"]
	print("WALLTEST wall at %s, facing %s, %.1f m clear in front" % [str(face.snapped(Vector3.ONE * 0.1)), str(n.snapped(Vector3.ONE * 0.01)), float(wall["clear"])])
	var cam := Camera3D.new()
	cam.fov = 60.0
	city.add_child(cam)
	for cs in CASES:
		var kmh: float = cs[0]
		var v := kmh / 3.6
		car.freeze = true
		var space := get_viewport().get_world_3d().direct_space_state
		var fwd := Vector3.ZERO
		var run := 0.0
		for cand in ([wall] + _cands).slice(0, 200):           # (the first wall, then the others, either side of square on,
			for sign: float in [1.0, -1.0]:                   #  till one has a clear run-up on that line)
				var cf: Vector3 = cand["at"]
				var cn: Vector3 = cand["normal"]
				var f := (-cn).rotated(Vector3.UP, sign * deg_to_rad(float(cs[1])))
				var sd := f.cross(Vector3.UP).normalized()
				var r := 14.0                                  # (clear along this line, a car's width, back from the wall)
				for off: float in [-1.1, 0.0, 1.1]:
					var f0 := cf - f * 0.4 + sd * off + Vector3.UP * 0.5
					var rq := PhysicsRayQueryParameters3D.create(f0, f0 - f * 20.0)
					rq.exclude = [car.get_rid()]                # (not the car itself, still by the wall from the last run)
					var b := space.intersect_ray(rq)
					if not b.is_empty():
						r = minf(r, f0.distance_to(b["position"]) - 3.0)
				if r >= 6.0:
					face = cf
					n = cn
					fwd = f
					run = r
					break
			if run > 0.0:
				break
		if run <= 0.0:
			print("WALLTEST %3d km/h at %2d°: no wall with a clear run-up on that line" % [int(kmh), int(cs[1])])
			continue
		var p0 := face - fwd * run
		var g: float = city.streamer.height_at(p0.x, p0.z)
		car.global_transform = Transform3D(Basis.looking_at(-fwd, Vector3.UP), Vector3(p0.x, g + 0.6, p0.z))   # (+Z, jeep.gd's front, along fwd)
		await tree.physics_frame
		car.freeze = false
		var yaw0 := car.global_rotation.y
		car.linear_velocity = fwd * v
		car.angular_velocity = Vector3.ZERO
		cam.global_position = face + n * minf(float(wall["clear"]) - 1.0, 9.0) + n.cross(Vector3.UP) * 3.5 + Vector3.UP * 4.5
		cam.look_at(face + Vector3.UP * 1.0, Vector3.UP)
		cam.make_current()
		var deepest := -INF
		var through := false
		var t := 0.0
		var hit_t := -1.0
		var back_speed := 0.0
		var slide := -1.0                                  # (its speed a quarter second after the hit: a glance slides on)
		while t < 3.0:
			await tree.physics_frame
			t += get_physics_process_delta_time()
			var c := car.global_position
			var into := (c - face).dot(-n)                     # (how far the car's middle is past the face: + inside)
			var front_in := into + 2.3                         # (its front, about 2.3 m ahead of its middle)
			deepest = maxf(deepest, front_in)
			if into > 0.5:
				through = true
			var along := car.linear_velocity.dot(fwd)
			if hit_t < 0.0 and along < v * 0.5:
				hit_t = t
			if hit_t >= 0.0:
				back_speed = maxf(back_speed, -along)
				if slide < 0.0 and t >= hit_t + 0.25:
					slide = car.linear_velocity.length() * 3.6
					var hn: Vector3 = car.global_basis * car.hit_normal if car.hit_normal != Vector3.ZERO else Vector3.ZERO
					var hp: Vector3 = car.global_basis * car.hit_point + car.global_position if car.hit_point != Vector3.ZERO else Vector3.ZERO
					var gy: float = city.streamer.height_at(hp.x, hp.z)
					print("WALLHIT %d° contact normal %s (wall's %s, along the run %.2f) at %.2f m over the ground, the hit's dv %.1f m/s" % [
						int(cs[1]), str(hn.snapped(Vector3.ONE * 0.01)), str(n.snapped(Vector3.ONE * 0.01)), hn.dot(-fwd),
						hp.y - gy, float(car.last_dv)])
					var space2 := get_viewport().get_world_3d().direct_space_state
					for hh: float in [0.15, 0.35, 0.6, 1.0]:         # (what's in front of the car's nose at each height)
						var o2: Vector3 = car.global_position + Vector3.UP * (hh - 0.5) + fwd * 1.0
						var rq2 := PhysicsRayQueryParameters3D.create(o2, o2 + fwd * 3.0)
						rq2.exclude = [car.get_rid()]
						var h2 := space2.intersect_ray(rq2)
						var what := "nothing"
						if not h2.is_empty():
							var sn = null
							if h2["collider"] is CollisionObject3D:
								var co := h2["collider"] as CollisionObject3D
								var oid := co.shape_find_owner(int(h2["shape"]))
								sn = co.shape_owner_get_owner(oid) if oid >= 0 else null
							what = "%s/%s at %.2f m, normal %s" % [str((h2["collider"] as Node).name), str((sn as Node).get_meta("surface", "?")) if sn is Node else "?",
								o2.distance_to(h2["position"]), str((h2["normal"] as Vector3).snapped(Vector3.ONE * 0.01))]
						print("WALLHIT   ahead at %.2f m up: %s" % [hh, what])
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://walltest_%d_%d.jpg" % [int(kmh), int(cs[1])]), 0.85)
		var turned := rad_to_deg(absf(angle_difference(yaw0, car.global_rotation.y)))
		print("WALLTEST %3d km/h at %2d°: %s · the front %.2f m into the wall at most · came back off at %.1f km/h · stopped at %.2f s · %.0f km/h just after · speed after %.1f km/h · turned %.0f°" % [
			int(kmh), int(cs[1]), "THROUGH THE WALL" if through else "held", deepest, back_speed * 3.6, hit_t, slide, car.linear_velocity.length() * 3.6, turned])
		await tree.create_timer(0.5).timeout
	tree.quit()


## (testing) --damagetest: his car through the six damage stages (damage_stages.gd), a picture of each from its front
## three-quarters and its back (user://damage_<n>_front.jpg, _back.jpg).
static func damage_pictures(city) -> void:
	var tree: SceneTree = city.get_tree()
	await tree.create_timer(12.0).timeout
	var car = city.car
	car.freeze = true
	var cam := Camera3D.new()
	cam.fov = 45.0
	city.add_child(cam)
	var levels := [0.0, 0.1, 0.3, 0.55, 0.85, 0.85]
	for st in 6:
		for k in car.damage:
			car.damage[k] = levels[st]
		car.burnt = st == 5
		car._apply_damage()
		for side: float in [1.0, -1.0]:
			var f: Vector3 = car.forward()
			var r: Vector3 = car.global_basis.x
			cam.global_position = car.global_position + f * 4.2 * side + r * 3.0 + Vector3.UP * 1.6
			cam.look_at(car.global_position + Vector3.UP * 0.6, Vector3.UP)
			cam.make_current()
			await tree.create_timer(0.6).timeout
			await RenderingServer.frame_post_draw
			city.get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://damage_%d_%s.jpg" % [st, "front" if side > 0 else "back"]), 0.85)
		print("DAMAGETEST stage %d done (car's stage %d)" % [st, car.damage_stage])
	tree.quit()
