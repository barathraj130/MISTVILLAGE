extends Node
## A drive through the real city with the player's own keys (Input actions, pressed and let go as fingers do, looked
## at ten times a second), along the way the phone's map gives, traffic and all: how far off the way it gets, how far
## its nose and its path part, what it hits. (--keydrive=kind,x,z,to_x,to_z[,kmh[,front damage,right damage]] on city_test.tscn; "KEYDRIVE ...")

var city: Node
var spec: PackedStringArray


func _ready() -> void:
	_go.call_deferred()


func _go() -> void:
	var tree := get_tree()
	await tree.create_timer(8.0).timeout
	var car: VehicleBody3D = city.car
	if car.vehicle != spec[0]:
		car.configure(spec[0])
	var near := Vector3(float(spec[1]), 0, float(spec[2]))
	car.freeze = true
	car.global_position = near + Vector3.UP * 600.0
	await tree.create_timer(9.0).timeout
	print("KEYDRIVE placed ", city._place_car(near))
	await tree.create_timer(4.0).timeout
	if spec.size() > 7:
		car.damage["front"] = float(spec[6])
		car.damage["right"] = float(spec[7])
		car._apply_damage()
	var fast := (float(spec[5]) if spec.size() > 5 else 40.0) / 3.6
	var path: PackedVector2Array = city.traffic.gps_path(car.global_position, Vector2(float(spec[3]), float(spec[4])))
	var tries := 0
	while path.size() < 8 and tries < 60:                    # (the way there not known yet, or none: some way, as long as can be)
		await tree.create_timer(0.5).timeout
		var a := tries * 0.9
		var r := 420.0 - float(tries % 4) * 60.0
		path = city.traffic.gps_path(car.global_position, Vector2(car.global_position.x + cos(a) * r, car.global_position.z + sin(a) * r))
		tries += 1
	print("KEYDRIVE way %d points after %d tries" % [path.size(), tries])
	if path.size() < 4:
		tree.quit()
		return
	var d0 := (path[3] - path[1]).normalized()              # (set on the way, facing along it, on its left)
	var p0 := path[1] + d0 * 2.0 + Vector2(d0.y, -d0.x) * 1.8
	car.global_transform = Transform3D(Basis.looking_at(Vector3(-d0.x, 0, -d0.y), Vector3.UP), Vector3(p0.x, city.streamer.height_at(p0.x, p0.y) + 0.7, p0.y))
	car.linear_velocity = Vector3.ZERO
	car.reset_physics_interpolation()
	await tree.create_timer(1.5).timeout
	var hits: Array = []
	car.impacted.connect(func(z: String, sev: float, o: Object) -> void:
		hits.append("%s %.2f %s" % [z, sev, str((o as Node).name) if o is Node else "?"])
		print("KEYDRIVE hit at %s, heading %s" % [str(car.hit_point.snapped(Vector3.ONE * 0.1)), str(car.global_basis.z.snapped(Vector3.ONE * 0.01))]))
	var i := 2
	var t := 0.0
	var far := 0.0
	var off_worst := 0.0
	var slip := 0.0
	var roll := 0.0
	var last := car.global_position
	var stuck := 0.0
	var v_top := 0.0
	var next_look := 0.0
	while t < 75.0 and i < path.size() and stuck < 6.0:
		await tree.physics_frame
		t += 1.0 / 60.0
		var at := Vector2(car.global_position.x, car.global_position.z)
		far += car.global_position.distance_to(last)
		last = car.global_position
		v_top = maxf(v_top, car.speed)
		stuck = stuck + 1.0 / 60.0 if absf(car.speed) < 0.5 else 0.0
		if car.speed > 3.0:
			slip = maxf(slip, absf(rad_to_deg(Vector2(car.global_basis.z.x, car.global_basis.z.z).angle_to(Vector2(car.linear_velocity.x, car.linear_velocity.z)))))
		roll = maxf(roll, absf(rad_to_deg(asin(clampf(car.global_basis.x.y, -1.0, 1.0)))))
		if t < next_look:
			continue
		next_look = t + 0.1
		var ahead := clampf(car.speed * 0.9, 6.0, 16.0)
		while i < path.size() - 1 and (path[i].distance_to(at) < ahead or (path[i + 1] - path[i]).dot(at - path[i]) > 0.0):
			i += 1
		var seg := path[i] - path[i - 1]
		var way := seg.normalized()
		var off := absf((at - path[i - 1]).cross(way))
		if t > 3.0:
			off_worst = maxf(off_worst, off)
		var left := Vector2(way.y, -way.x)                      # (he keeps left: x left of z ahead)
		var aim := path[i] + left * 1.8
		var to := aim - at
		var fwd := Vector2(car.global_basis.z.x, car.global_basis.z.z).normalized()
		var err := rad_to_deg(fwd.angle_to(to.normalized()))   # (+: to his right, x to z)
		var yaw := -rad_to_deg(car.angular_velocity.y)
		var want := err - yaw * 0.35
		_key("steer_right", want > 3.0)
		_key("steer_left", want < -3.0)
		# the bend coming, and whoever's in front: slower
		var v_want := fast
		if i + 1 < path.size():
			v_want = lerpf(fast, 4.0, clampf(absf(rad_to_deg(way.angle_to((path[i + 1] - path[i]).normalized()))) / 70.0, 0.0, 1.0))
		v_want = minf(v_want, lerpf(fast, 3.0, clampf(absf(err) / 45.0, 0.0, 1.0)))
		var q := PhysicsRayQueryParameters3D.create(car.global_position + Vector3.UP * 0.8 + car.global_basis.z * 2.6, car.global_position + Vector3.UP * 0.8 + car.global_basis.z * (5.0 + car.speed * 1.6))
		q.exclude = [car.get_rid()]
		var hit := car.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty() and (hit["normal"] as Vector3).y < 0.5:
			v_want = minf(v_want, maxf(car.global_position.distance_to(hit["position"]) - 6.0, 0.0) * 0.5)
		if "--keytrace" in OS.get_cmdline_user_args() and int(t * 10.0) % 10 == 0:
			print("KEYDRIVE t %.1f v %.1f want %.1f err %.0f off %.1f i %d ahead %s thr %.2f brk %.2f gear %d steer %.2f" % [t, car.speed * 3.6, v_want * 3.6, err, off, i, str(hit.get("collider", "-")).left(40), car._thr, car._brk, car.gear, car.steering])
		_key("accelerate", car.speed < v_want - 0.5)
		_key("brake", car.speed > v_want + 1.5 and car.speed > 0.6)
	for k in ["accelerate", "brake", "steer_left", "steer_right"]:
		Input.action_release(k)
	print("KEYDRIVE %s %s" % [spec[0], JSON.stringify({"s": snappedf(t, 0.1), "metres": snappedf(far, 1.0), "points": "%d/%d" % [i, path.size()], "top_kmh": snappedf(v_top * 3.6, 0.1),
		"off_way_m": snappedf(off_worst, 0.1), "slip": snappedf(slip, 0.1), "roll": snappedf(roll, 0.1), "hits": hits, "fps": Engine.get_frames_per_second()})])
	tree.quit()


func _key(k: String, on: bool) -> void:
	if on:
		Input.action_press(k)
	else:
		Input.action_release(k)
