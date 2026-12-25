extends "res://tests/road_test.gd"
## Can a rider get off the land onto the road? The real vehicles (jeep.gd) on the tiles as the game builds them: set down
## on the land beside a road's edge found by road_test.gd, ridden at it, and did it get onto the road.
##   godot --headless --audio-driver Dummy --fixed-fps 60 --path godot --script res://tests/edge_ride.gd -- --from=road_test.csv
##         [--n=60] [--kind=edge] [--vehicle=karthik_scooter] [--pull=0.56]
const Jeep := preload("res://scripts/drive/jeep.gd")


func _run() -> void:
	city = City.new()
	root.add_child(city)
	space = root.world_3d.space
	st = root.world_3d.direct_space_state
	q.hit_back_faces = true
	var by: Array = []
	for l in FileAccess.get_file_as_string(_arg("from", "")).split("\n"):
		var c := l.split(",")
		if c.size() == 7 and c[0] == _arg("kind", "edge") and (c[5] != "0.00" or c[6] != "0.00"):
			by.append([float(c[3]), Vector3(float(c[1]), 0, float(c[2])), Vector3(float(c[5]), 0, float(c[6])).normalized()])
	by.sort_custom(func(a, b): return a[0] < b[0])
	var want := int(_arg("n", "60"))
	var pick: Array = []
	for i in want:                                         # (half spread over the places, half over the heights)
		if i % 2 == 0:
			pick.append(by[by.size() * i / want])
		else:
			var h := lerpf(by[0][0], by[-1][0], float(i) / want)
			var j := 0
			while j < by.size() - 1 and by[j][0] < h:
				j += 1
			pick.append(by[j])
	var tally := {}
	var car: Node = Jeep.new()
	root.add_child(car)
	await process_frame
	car.configure(_arg("vehicle", "karthik_scooter"))
	car.collision_mask = 127
	for ch in car.get_children():
		if ch is CollisionShape3D:
			if "--oldbelly" in OS.get_cmdline_user_args():   # (its box as it was before 2026-12-24)
				var bb: Array = Jeep.SPECS[car.vehicle]["boxes"][0]
				ch.shape.size = bb[0]
				ch.position = bb[1]
			print("EDGERIDE body %s at %s" % [str((ch.shape as BoxShape3D).size) if ch.shape is BoxShape3D else str(ch.shape), str(ch.position)])
	if "--oldbelly" in OS.get_cmdline_user_args():
		car.feet_push = 0.0
	car.autopilot = true
	for e in pick:
		var k := Vector2i(floori(e[1].x / float(city.tile)), floori(e[1].z / float(city.tile)))
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				_need(k + Vector2i(dx, dz))
		for o in live.keys():
			if maxi(absi(o.x - k.x), absi(o.y - k.y)) > 1:
				_drop(o)
		await physics_frame
		await physics_frame
		var y := 0.0
		if not _top(e[1].x + e[2].x * 0.2, e[1].z + e[2].z * 0.2, city.height_guess(e[1], live), 3.0, 6.0):
			continue
		y = _y
		for way in [["run-up", 4.0, 0.0], ["from a stop", 1.15, 0.0], ["slanting", 2.5, 55.0]]:
			var d: Vector3 = (e[2] as Vector3).rotated(Vector3.UP, deg_to_rad(way[2]))
			var from: Vector3 = e[1] - d * float(way[1])
			if not _top(from.x, from.z, y, 2.0, 4.0):
				continue
			car.freeze = false
			car.global_transform = Transform3D(Basis.looking_at(-d, Vector3.UP), Vector3(from.x, _y + 0.25, from.z))
			car.linear_velocity = Vector3.ZERO
			car.angular_velocity = Vector3.ZERO
			car.in_throttle = 0.0
			car.in_brake = 1.0
			car.in_steer = 0.0
			for f in 40:
				await physics_frame
			car.set_surface("grass")
			car.in_brake = 0.0
			car.in_throttle = 1.0
			car.torque_mul = float(_arg("pull", "1.0"))     # (0.72: his scooter as Senthil patched it; 0.56: wrecked too)
			var ok := false
			for f in 420:
				await physics_frame
				if (car.global_position - (e[1] as Vector3)).dot(e[2]) > 1.6 and car.global_basis.y.y > 0.6:
					ok = true
					break
			var key := "%s %s" % [way[0], "%.2f" % (floorf(e[0] / 0.05) * 0.05)]
			var t: Array = tally.get(key, [0, 0])
			t[0] += 1
			t[1] += int(ok)
			tally[key] = t
			if not ok and "--why" in OS.get_cmdline_user_args():
				var ds := PhysicsServer3D.body_get_direct_state(car.get_rid())
				for ci in ds.get_contact_count():
					print("  touch %s n %s on %d; steer %.2f engine %.0f brake %.0f gear %d" % [str((car.global_transform.affine_inverse() * ds.get_contact_local_position(ci)).snapped(Vector3.ONE * 0.01)),
						str(ds.get_contact_local_normal(ci).snapped(Vector3.ONE * 0.01)), _layer.get(ds.get_contact_collider(ci), 0), car.steering, car.engine_force, car.brake, car.gear])
				print("  sleeping %s engine %.0f brake %.2f gear %d v %s surface %s contacts %d/%d" % [car.sleeping, car.engine_force, car.brake, car.gear, car.linear_velocity, car.surface, ds.get_contact_count(), car.max_contacts_reported])
				var row := ""
				for g in range(-12, 16):                     # (the ground along its line, and its belly over it)
					var at: Vector3 = car.global_position + d * (g * 0.1)
					_top(at.x, at.z, car.global_position.y, 1.0, 2.0)
					row += "%.2f%s " % [_y - car.global_position.y, {1: "g", 2: "r", 4: "j", 8: "w"}.get(_l, "?")]
				print("  from 1.2 m behind it: ", row)
				for w in car._wheels:
					print("  wheel n %s %s at %s rides %s" % [str(w.get_contact_normal().snapped(Vector3.ONE * 0.01)), str(w.position), str((car.global_transform.affine_inverse() * w.get_contact_point()).snapped(Vector3.ONE * 0.01)), str(w.get_skidinfo())])
			if not ok:
				print("EDGERIDE stuck %s: %.2f m step at %.1f,%.1f (%.1f m short, up %.2f, speed %.1f, wheels %s)" % [way[0], e[0], e[1].x, e[1].z,
					1.6 - (car.global_position - (e[1] as Vector3)).dot(e[2]), car.global_basis.y.y, car.speed,
					str(car._wheels.map(func(w): return w.is_in_contact()))])
	var ks := tally.keys()
	ks.sort()
	for kk in ks:
		print("EDGERIDE %s %s: %d of %d got on" % [_arg("vehicle", "karthik_scooter"), kk, tally[kk][1], tally[kk][0]])
	car.free()
	for o in live.keys():
		_drop(o)
	city.free()
	await process_frame
	quit()
