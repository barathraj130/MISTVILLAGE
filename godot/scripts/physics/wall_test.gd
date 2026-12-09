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
	if "--kerbtest" in OS.get_cmdline_user_args():
		await _kerb_runs(start)
		tree.quit()
		return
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


## (testing) --kerbtest: his car along the road's edges (kerbs, the banks off yards and strips, low walls), coasting
## at 50 km/h, 12° in towards the edge, the way a driver drifts into it. For each edge: what it met (the surface),
## its speed half a second after touching, whether it stopped dead (under a quarter of its speed inside a second),
## whether it was hit from below (the contact's normal pointing down) and whether it sank through (its middle under
## the ground). KERBTEST lines, then a KERBSUM line per surface: the before/after number to compare.
func _kerb_runs(start: Vector3) -> void:
	var tree := get_tree()
	var car: RigidBody3D = city.car
	var space := get_viewport().get_world_3d().direct_space_state
	var body = city.streamer.body
	var edges: Array = []
	var seen: Array = []
	for r: float in [6.0, 20.0, 40.0, 60.0, 80.0]:      # (asphalt round the start; from each, the nearest edge at bumper height)
		for i in 24:
			var o := start + Vector3(sin(i * TAU / 24.0), 0.0, cos(i * TAU / 24.0)) * r
			var dn := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(o.x, start.y + 40.0, o.z), Vector3(o.x, start.y - 40.0, o.z)))
			if dn.is_empty() or _surface(dn) != "asphalt":
				continue
			var ry: float = dn["position"].y
			var bestd := INF
			var bh := {}
			for j in 16:
				var dir := Vector3(sin(j * TAU / 16.0), 0.0, cos(j * TAU / 16.0))
				var from := Vector3(o.x, ry + 0.3, o.z)
				var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * 7.0))
				if h.is_empty() or h["collider"] != body or _surface(h) == "asphalt":
					continue
				var d := from.distance_to(h["position"])
				if d < bestd:
					bestd = d
					bh = h
			if bh.is_empty():
				continue
			var hp: Vector3 = bh["position"]
			var dup := false
			for s in seen:
				if (s as Vector3).distance_to(hp) < 8.0:
					dup = true
			if dup:
				continue
			seen.append(hp)
			var hn: Vector3 = bh["normal"]
			var nn := Vector3(hn.x, 0.0, hn.z)
			if nn.length() < 0.2:
				continue
			edges.append({"at": hp, "n": nn.normalized(), "surface": _surface(bh), "ny": hn.y, "road": ry})
	print("KERBTEST %d edges found near %s" % [edges.size(), str(start.snapped(Vector3.ONE))])
	var sums := {}
	var cam := Camera3D.new()
	cam.fov = 60.0
	city.add_child(cam)
	var shots := 0
	for e in edges.slice(0, 40):
		var hp: Vector3 = e["at"]
		var n: Vector3 = e["n"]
		var done := false
		for sgn: float in [1.0, -1.0]:
			if done:
				break
			var tang := n.cross(Vector3.UP).normalized() * sgn
			var f := tang.rotated(Vector3.UP, -sgn * deg_to_rad(12.0))      # (12° in towards the edge)
			if f.dot(-n) < 0.0:
				f = tang.rotated(Vector3.UP, sgn * deg_to_rad(12.0))
			var L := 14.0
			var p0 := hp - f * L + n * 1.0                                   # (so its side meets the edge about L in)
			var g0: float = city.streamer.height_at(p0.x, p0.z)
			if is_nan(g0) or absf(g0 - float(e["road"])) > 0.6:
				continue
			var clear := true
			for off: float in [-0.9, 0.9]:
				var a0 := Vector3(p0.x, g0 + 0.5, p0.z) + f.cross(Vector3.UP).normalized() * off
				var rq := PhysicsRayQueryParameters3D.create(a0, a0 + f * (L * 0.6))
				rq.exclude = [car.get_rid()]
				if not space.intersect_ray(rq).is_empty():
					clear = false
			if not clear:
				continue
			done = true
			car.freeze = true
			car.repair()                                                     # (a fresh car each run: wrecks handle otherwise)
			car.global_transform = Transform3D(Basis.looking_at(-f, Vector3.UP), Vector3(p0.x, g0 + 0.6, p0.z))
			await tree.physics_frame
			car.freeze = false
			car.linear_velocity = f * (50.0 / 3.6)
			car.angular_velocity = Vector3.ZERO
			car.hit_normal = Vector3.ZERO
			car.hit_collider = null
			if shots < 6:
				cam.global_position = hp + n * 6.0 - f * 4.0 + Vector3.UP * 3.5
				cam.look_at(hp, Vector3.UP)
				cam.make_current()
			var t := 0.0
			var touch_t := -1.0
			var v_half := -1.0
			var vmin := INF
			var below := false
			var sank := false
			var vup := 0.0
			var worst_ny := 1.0
			var v0 := 50.0
			var stop_in := 0.0
			var yaw0 := car.global_rotation.y
			var stop_turn := 0.0
			var sp_prev := 50.0
			var why := ""
			var head_on := 0.0                                  # (how square on the stopping contact was: 1 a face across its way)
			while t < 2.6:
				await tree.physics_frame
				t += get_physics_process_delta_time()
				var sp := car.linear_velocity.length() * 3.6
				vup = maxf(vup, car.linear_velocity.y)
				if why == "" and sp_prev - sp > 8.0:             # (the frame it lost its speed: what it met)
					await tree.physics_frame                    # (jeep.gd's hit record is written in that step)
					var hn: Vector3 = car.hit_normal
					var hpw: Vector3 = car.hit_point
					var co = car.hit_collider
					var cname := "nothing recorded"
					if co is CollisionObject3D and car.hit_shape >= 0:
						var oid := (co as CollisionObject3D).shape_find_owner(car.hit_shape)
						var sn = (co as CollisionObject3D).shape_owner_get_owner(oid) if oid >= 0 else null
						cname = "%s/%s" % [str((co as Node).name), str((sn as Node).get_meta("surface", "?")) if sn is Node else "?"]
						if sn is CollisionShape3D:
							cname += "/%s%s" % [(sn as CollisionShape3D).shape.get_class(), " one-sided" if (sn as CollisionShape3D).shape is ConcavePolygonShape3D and not (sn as CollisionShape3D).shape.backface_collision else ""]
					elif co is Node:
						cname = str((co as Node).name)
					head_on = hn.dot(-f)
					var gy2: float = city.streamer.height_at(hpw.x, hpw.z)
					why = "%.0f→%.0f km/h on %s, contact %.2f m over the ground there, normal %s (head-on %.2f, sideways %.2f), car's middle %.2f m past the edge" % [
						sp_prev, sp, cname, hpw.y - gy2, str(hn.snapped(Vector3.ONE * 0.01)), hn.dot(-f), hn.dot(n),
						(car.global_position - hp).dot(-n)]
				sp_prev = sp
				if "--kerbtrace" in OS.get_cmdline_user_args() and fmod(t, 0.1) < get_physics_process_delta_time():
					print("KERBTRACE %.2f s %.0f km/h, %.2f m past the edge, y %.2f over the road, frozen %s" % [t, sp,
						(car.global_position - hp).dot(-n), car.global_position.y - float(e["road"]), str(car.freeze)])
				if touch_t < 0.0 and (car.global_position - hp).dot(-n) > -1.05:   # (its side at the edge: half its width out)
					touch_t = t
				if touch_t >= 0.0:
					if t <= touch_t + 1.0 and sp < vmin:
						vmin = sp
						stop_in = (car.global_position - hp).dot(-n)
						stop_turn = rad_to_deg(absf(angle_difference(yaw0, car.global_rotation.y)))
					if v_half < 0.0 and t >= touch_t + 0.5:
						v_half = sp
				if car.hit_normal != Vector3.ZERO:
					worst_ny = minf(worst_ny, car.hit_normal.normalized().y)
					if car.hit_normal.normalized().y < -0.3:
						below = true
				var gy: float = city.streamer.height_at(car.global_position.x, car.global_position.z)
				if not is_nan(gy) and car.global_position.y < gy - 0.5:
					sank = true
			if touch_t < 0.0:
				continue
			var dead := vmin < v0 * 0.25 and head_on < 0.7         # (a glance that stopped it: square-on hits are crashes)
			var crash := vmin < v0 * 0.25 and head_on >= 0.7
			if shots < 6:
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://kerbtest_%d.jpg" % shots), 0.85)
				shots += 1
			var su: String = e["surface"]
			if not sums.has(su):
				sums[su] = {"n": 0, "dead": 0, "crash": 0, "below": 0, "sank": 0, "v": 0.0}
			sums[su]["n"] += 1
			sums[su]["dead"] += 1 if dead else 0
			sums[su]["crash"] += 1 if crash else 0
			sums[su]["below"] += 1 if below else 0
			sums[su]["sank"] += 1 if sank else 0
			sums[su]["v"] += v_half
			if why != "":
				print("KERBWHY " + why)
			print("KERBTEST %s at %s (face normal y %.2f): %.0f km/h half a second on, lowest %.0f%s%s%s, up %.1f m/s, worst contact y %.2f; slowest %.1f m past the edge, turned %.0f°" % [
				su, str(hp.snapped(Vector3.ONE * 0.1)), float(e["ny"]), v_half, vmin, " DEAD STOP AT A GLANCE" if dead else (" (square-on: a crash)" if crash else ""),
				" FROM BELOW" if below else "", " SANK" if sank else "", vup, worst_ny, stop_in, stop_turn])
	for su in sums:
		var s: Dictionary = sums[su]
		print("KERBSUM %s: %d runs, %d dead stops at a glance, %d square-on crashes, %d hit from below, %d sank, mean %.0f km/h half a second on" % [
			su, s["n"], s["dead"], s["crash"], s["below"], s["sank"], float(s["v"]) / maxf(float(s["n"]), 1.0)])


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
