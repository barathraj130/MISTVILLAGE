extends Node
## (testing) --walltest: his car at a building's wall, straight on, at 30, 60 and 90 km/h (coasting, no throttle),
## and how it ends: through the wall or not (the car's middle past the wall's face), how far its front got in, how
## fast it came back off, whether the crash registered (jeep.gd's CRASH line), its speed a second later. Prints
## WALLTEST lines and saves a picture of each (user://walltest_<kmh>.jpg). --walltest=x,z: start from there.

var city
const CASES := [[30.0, 0.0], [60.0, 0.0], [90.0, 0.0], [60.0, 30.0], [90.0, 30.0], [90.0, 60.0]]   # km/h, degrees off square


func _ready() -> void:
	_run.call_deferred()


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
				if o.distance_to(p) + d < bd:
					bd = o.distance_to(p) + d
					best = {"at": hit["position"] - Vector3.UP * 1.0, "normal": nn, "clear": clear}
		if not best.is_empty():
			return best
	return {}


func _run() -> void:
	var tree := get_tree()
	await tree.create_timer(12.0).timeout
	var car: RigidBody3D = city.car
	var start := car.global_position
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--walltest="):
			var xz := a.get_slice("=", 1).split(",")
			start = Vector3(float(xz[0]), 0.0, float(xz[1]))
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
		var ang: float = deg_to_rad(float(cs[1]))
		var v := kmh / 3.6
		var p0 := face + n * minf(float(wall["clear"]) - 3.0, 14.0)   # (inside the clear stretch, its back 1 m clear)
		var g: float = city.streamer.height_at(p0.x, p0.z)
		car.freeze = true
		var fwd := (-n).rotated(Vector3.UP, ang)
		var space := get_viewport().get_world_3d().direct_space_state
		var run := 14.0                                    # (clear along this line, a car's width, back from the wall)
		var sd := fwd.cross(Vector3.UP).normalized()
		for off: float in [-1.1, 0.0, 1.1]:
			var f0 := face - fwd * 0.4 + sd * off + Vector3.UP * 0.5
			var rq := PhysicsRayQueryParameters3D.create(f0, f0 - fwd * 20.0)
			rq.exclude = [car.get_rid()]                        # (not the car itself, still by the wall from the last run)
			var b := space.intersect_ray(rq)
			if not b.is_empty():
				run = minf(run, f0.distance_to(b["position"]) - 3.0)
		if run < 4.0:
			print("WALLTEST %3d km/h at %2d°: no clear run-up on that line (%.1f m)" % [int(kmh), int(cs[1]), run])
			continue
		p0 = face - fwd * run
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
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://walltest_%d_%d.jpg" % [int(kmh), int(cs[1])]), 0.85)
		var turned := rad_to_deg(absf(angle_difference(yaw0, car.global_rotation.y)))
		print("WALLTEST %3d km/h at %2d°: %s · the front %.2f m into the wall at most · came back off at %.1f km/h · stopped at %.2f s · speed after %.1f km/h · turned %.0f°" % [
			int(kmh), int(cs[1]), "THROUGH THE WALL" if through else "held", deepest, back_speed * 3.6, hit_t, car.linear_velocity.length() * 3.6, turned])
		await tree.create_timer(0.5).timeout
	tree.quit()
