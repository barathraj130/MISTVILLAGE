extends Node3D
## The vehicle lab: a flat test ground where the autopilot drives each vehicle through measured runs, through the
## real physics (no teleporting while a run is on), and prints one line per run ("LAB {json}"):
##   accel    full throttle from rest: seconds to 60 and 100 km/h, top speed after 30 s
##   brake    from 60 km/h, full brake: stopping distance and time, the nose's dip (pitch, degrees)
##   wet      the same on wet tarmac (grip 0.7)
##   turn     full lock at 10 km/h: turning-circle radius (m)
##   corner   at 40 km/h the steering wound in over 6 s: the most lateral g held, body roll (deg), spun out or not
##   bump     a city speed breaker (3 m, 10 cm: city_streamer.gd's) at 20 and 40 km/h: wheels-off time, peak jolt,
##            peak pitch
## --rc=sedan: that vehicle as the raycast-wheel prototype (raycast_car.gd) too, its runs reported as "sedan_rc"
## (the ones it has: upright, accel, brake, wet, gravel, mud, turn, corner, bumps)
## Run: Godot --headless --fixed-fps 60 --path godot scenes/vehicle_lab.tscn -- --vehicles=karthik_scooter,sedan
## --impacts: only the impacts run: at 30 km/h into each movable (physics_profiles.gd: a bottle to a 50 kg rice sack),
##   one at a time: the thing's speed after, the vehicle's speed lost, damage taken ("LAB {test: impact_<kind>}")
## (default: the story's own and a spread of the fleet). Numbers are for comparing before/after a change, not claims
## about real vehicles.

const Jeep := preload("res://scripts/drive/jeep.gd")
const RaycastCar := preload("res://scripts/drive/raycast_car.gd")
const DEFAULT := ["karthik_scooter", "bike", "auto", "hatchback", "sedan", "luxury_suv", "bus"]
const Profiles := preload("res://scripts/world/physics_profiles.gd")
const IMPACT_THINGS := [["bottle", Vector3(0.08, 0.25, 0.08), true], ["bucket", Vector3(0.3, 0.3, 0.3), true],
	["box", Vector3(0.4, 0.3, 0.3), false], ["chair", Vector3(0.45, 0.85, 0.45), false], ["crate", Vector3(0.5, 0.4, 0.5), false],
	["drum", Vector3(0.55, 0.85, 0.55), true], ["gas_cylinder", Vector3(0.32, 0.9, 0.32), true], ["sack", Vector3(0.6, 0.35, 0.45), false]]

var car: RigidBody3D                                  # jeep.gd (VehicleBody3D), or raycast_car.gd with --rc
var results: Array = []


func _ready() -> void:
	var ground := StaticBody3D.new()
	var gs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(4000, 2, 4000)
	gs.shape = bx
	gs.position = Vector3(0, -1, 0)
	ground.add_child(gs)
	add_child(ground)
	_breaker(Vector3(400, 0, 0))                          # the bump lane: x = 400
	_patch(Vector3(1000, 0, 0), "gravel")                 # surface lanes (tagged as the city's collision is)
	_patch(Vector3(1100, 0, 0), "mud")
	var wall := StaticBody3D.new()                        # a wall across a lane (x = 1300), for crashes
	var wcs := CollisionShape3D.new()
	var wbx := BoxShape3D.new()
	wbx.size = Vector3(30, 3, 1)
	wcs.shape = wbx
	wall.add_child(wcs)
	wall.position = Vector3(1300, 1.5, 0)
	add_child(wall)
	_breaker(Vector3(400, 0, 120))
	var light := DirectionalLight3D.new()
	add_child(light)
	var vehicles: Array = DEFAULT
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--vehicles="):
			vehicles = a.get_slice("=", 1).split(",")
	_run(vehicles)


## A 20 × 600 m lane of a surface, a hair above the test ground (its CollisionShape3D carries the "surface" meta,
## as city_streamer.gd's do).
func _patch(p: Vector3, surface: String) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(20, 0.2, 600)
	cs.shape = bx
	cs.set_meta("surface", surface)
	b.add_child(cs)
	b.position = p + Vector3(0, -0.09, 0)
	add_child(b)


## A speed breaker across the lane at p (the same profile as the city's).
func _breaker(p: Vector3) -> void:
	var prof := [[-1.5, 0.0], [-0.9, 0.06], [-0.3, 0.1], [0.3, 0.1], [0.9, 0.06], [1.5, 0.0]]
	var faces := PackedVector3Array()
	for i in prof.size() - 1:
		var a := Vector3(-6, prof[i][1], prof[i][0])
		var b := Vector3(6, prof[i][1], prof[i][0])
		var c := Vector3(6, prof[i + 1][1], prof[i + 1][0])
		var d := Vector3(-6, prof[i + 1][1], prof[i + 1][0])
		faces.append_array([a, c, b, a, d, c])
	var sh := ConcavePolygonShape3D.new()
	sh.set_faces(faces)
	sh.backface_collision = true
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = sh
	body.add_child(cs)
	body.position = p
	add_child(body)


func _run(vehicles: Array) -> void:
	for v in vehicles:
		await _vehicle(str(v))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rc="):
			for v in a.get_slice("=", 1).split(","):
				await _vehicle_rc(str(v))
	print("LAB done: %d runs" % results.size())
	get_tree().quit()


func _vehicle_rc(kind: String) -> void:
	if car:
		car.queue_free()
		await get_tree().physics_frame
	car = RaycastCar.new()
	add_child(car)
	car.configure(kind)
	var tag := kind + "_rc"
	await _upright(tag)
	await _accel(tag)
	await _brake(tag, "brake", 1.0)
	await _brake(tag, "wet", 0.7)
	await _surface_brake(tag, "gravel", 1000.0)
	await _surface_brake(tag, "mud", 1100.0)
	await _turn(tag)
	await _corner(tag)
	await _bump(tag, 20.0)
	await _bump(tag, 40.0)


func _vehicle(kind: String) -> void:
	if car:
		car.queue_free()
		await get_tree().physics_frame
	car = Jeep.new()
	add_child(car)
	car.configure(kind)
	car.autopilot = true
	if "--impacts" in OS.get_cmdline_user_args():
		await _impact(kind, ["none", Vector3(0.1, 0.1, 0.1), false], 30.0)   # (the baseline: the same half second, nothing hit)
		for t in IMPACT_THINGS:
			await _impact(kind, t, 30.0)
		return
	await _upright(kind)
	await _accel(kind)
	await _brake(kind, "brake", 1.0)
	var wet := 0.7
	for a in OS.get_cmdline_user_args():                  # (--labgrip=0.3: the wet run's grip, to find the tyres' limit)
		if a.begins_with("--labgrip="):
			wet = float(a.get_slice("=", 1))
	await _brake(kind, "wet", wet)
	await _surface_brake(kind, "gravel", 1000.0)
	await _surface_brake(kind, "mud", 1100.0)
	await _handbrake(kind)
	await _crash(kind, 30.0)
	await _crash(kind, 50.0, false)
	await _turn(kind)
	await _corner(kind)
	await _bump(kind, 20.0)
	await _bump(kind, 40.0)


func _place(at: Vector3) -> void:
	car.freeze = true
	car.global_transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.6)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.in_throttle = 0.0
	car.in_brake = 0.0
	car.in_steer = 0.0
	car.steering = 0.0
	if car.has_method("repair"):                          # (whole again: after the wall the damage pulled it 1° to one
		car.repair()                                      #  side, and every run after curved out of its lane)
	car.set_grip(1.0)
	car.set_surface("asphalt")                            # (the test ground has no surface of its own: back to tarmac)
	await get_tree().physics_frame
	car.freeze = false
	for i in 90:                                          # settle on the springs
		await get_tree().physics_frame


func _report(kind: String, test: String, d: Dictionary) -> void:
	d["vehicle"] = kind
	d["test"] = test
	results.append(d)
	print("LAB " + JSON.stringify(d))


## Hold a speed (a plain cruise control on the autopilot's pedals).
func _cruise(target: float) -> void:
	var e: float = target - car.speed
	car.in_throttle = clampf(e * 0.6, 0.0, 1.0)
	car.in_brake = clampf(-e * 0.4, 0.0, 1.0)


## Standing still for 5 s, then 10 s at a crawl (5 km/h) with the bars turned: does it stay up? (the roll at most)
func _upright(kind: String) -> void:
	await _place(Vector3(800, 0, 0))
	var roll := 0.0
	var t := 0.0
	while t < 15.0:
		if t > 5.0:
			_cruise(5.0 / 3.6)
			car.in_steer = 0.6 * sin(t)
		await get_tree().physics_frame
		t += 1.0 / 60.0
		roll = maxf(roll, absf(rad_to_deg(asin(clampf(car.global_basis.x.y, -1.0, 1.0)))))
	_report(kind, "upright", {"max_roll_deg": snappedf(roll, 0.1), "fell": roll > 60.0})


func _accel(kind: String) -> void:
	await _place(Vector3(0, 0, -1800))
	var t := 0.0
	var t60 := -1.0
	var t100 := -1.0
	car.in_throttle = 1.0
	while t < 30.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		if t60 < 0.0 and car.speed >= 60.0 / 3.6:
			t60 = t
		if t100 < 0.0 and car.speed >= 100.0 / 3.6:
			t100 = t
		if "--labtrace" in OS.get_cmdline_user_args() and int(t * 60.0) % 60 == 0:
			print("TRACE t=%.0f v=%.1f gear=%d rpm=%.0f thr=%.2f eng=%.0f brake=%.1f" % [t, car.speed * 3.6, car.gear, car.rpm, car._thr, car.engine_force, car.brake])
	_report(kind, "accel", {"t0_60": snappedf(t60, 0.01), "t0_100": snappedf(t100, 0.01), "top_kmh": snappedf(car.speed * 3.6, 0.1),
		"drift_m": snappedf(absf(car.global_position.x - 0.0), 0.1), "heading_deg": snappedf(rad_to_deg(atan2(car.global_basis.z.x, car.global_basis.z.z)), 0.1)})


func _brake(kind: String, test: String, grip: float) -> void:
	await _place(Vector3(-200, 0, -1800))
	car.set_grip(grip)
	var t := 0.0
	while car.speed < 60.0 / 3.6 and t < 40.0:
		car.in_throttle = 1.0
		await get_tree().physics_frame
		t += 1.0 / 60.0
	if car.speed < 60.0 / 3.6 - 0.5:
		_report(kind, test, {"note": "never reached 60 km/h", "top_kmh": snappedf(car.speed * 3.6, 0.1)})
		return
	var from: Vector3 = car.global_position
	var tb := 0.0
	var pitch := 0.0
	car.in_throttle = 0.0
	car.in_brake = 1.0
	while car.speed > 0.3 and tb < 20.0:
		await get_tree().physics_frame
		tb += 1.0 / 60.0
		pitch = maxf(pitch, rad_to_deg(asin(clampf(-car.global_basis.z.y, -1.0, 1.0))))
	var dist := Vector2(car.global_position.x - from.x, car.global_position.z - from.z).length()
	_report(kind, test, {"dist_m": snappedf(dist, 0.1), "time_s": snappedf(tb, 0.01), "nose_dip_deg": snappedf(pitch, 0.1)})


## From 60 km/h (40 on mud) to a stop on a surface lane: the distance.
func _surface_brake(kind: String, surface: String, x: float) -> void:
	await _place(Vector3(x, 0, -280))
	var target := (40.0 if surface == "mud" else 60.0) / 3.6
	var t := 0.0
	while car.speed < target and t < 40.0:
		car.in_throttle = 1.0
		await get_tree().physics_frame
		t += 1.0 / 60.0
	if car.speed < target - 0.5:
		_report(kind, surface, {"note": "never reached %d km/h on %s" % [int(target * 3.6), surface], "top_kmh": snappedf(car.speed * 3.6, 0.1)})
		return
	var from: Vector3 = car.global_position
	car.in_throttle = 0.0
	car.in_brake = 1.0
	var tb := 0.0
	while car.speed > 0.3 and tb < 20.0:
		await get_tree().physics_frame
		tb += 1.0 / 60.0
	_report(kind, surface, {"from_kmh": int(target * 3.6), "dist_m": snappedf(from.distance_to(car.global_position), 0.1), "surface_seen": car.surface})


## At 40 km/h, the wheel turned half and the handbrake pulled for 1.5 s: how far round it swings (degrees of
## heading), and whether the tail came out (its heading off its path by more than 25°).
func _handbrake(kind: String) -> void:
	await _place(Vector3(-1500, 0, -1500))
	var t := 0.0
	while car.speed < 40.0 / 3.6 - 0.3 and t < 30.0:
		_cruise(40.0 / 3.6)
		await get_tree().physics_frame
		t += 1.0 / 60.0
	var h0 := atan2(car.global_basis.z.x, car.global_basis.z.z)
	var slid := false
	var th := 0.0
	car.in_throttle = 0.0
	while th < 2.5:
		car.in_steer = 0.5
		car.in_handbrake = th < 1.5
		await get_tree().physics_frame
		th += 1.0 / 60.0
		var v: Vector3 = car.linear_velocity
		var heading := Vector2(car.global_basis.z.x, car.global_basis.z.z).normalized()
		if v.length() > 2.0 and heading.dot(Vector2(v.x, v.z).normalized()) < cos(deg_to_rad(25.0)):
			slid = true
	car.in_handbrake = false
	var turned := rad_to_deg(absf(angle_difference(h0, atan2(car.global_basis.z.x, car.global_basis.z.z))))
	_report(kind, "handbrake", {"turned_deg": snappedf(turned, 0.1), "tail_out": slid})


## Into the wall at a speed (the damage from before kept, unless `fresh`): what it registered and what's broken.
func _crash(kind: String, kmh: float, fresh := true) -> void:
	await _place(Vector3(1300, 0, -120))
	if fresh:
		car.repair()
	var hits: Array = []
	var got := func(zone: String, sev: float, _o: Object) -> void:
		hits.append([zone, snappedf(sev, 0.01)])
	car.impacted.connect(got)
	var t := 0.0
	while t < 20.0 and car.global_position.z < -1.0:
		_cruise(kmh / 3.6)
		await get_tree().physics_frame
		t += 1.0 / 60.0
	for i in 60:
		car.in_throttle = 0.0
		await get_tree().physics_frame
	car.impacted.disconnect(got)
	var lit := false
	for h in car._headlights:
		lit = lit or (h as Node3D).visible
	_report(kind, "crash%d" % int(kmh), {"hits": hits, "front": snappedf(car.damage["front"], 0.01), "headlights_broken": car.damage["front"] >= 0.45,
		"glass_cracked": car.damage["front"] >= 0.65, "pull": snappedf(car._pull, 0.003), "limp": car.torque_mul < float(car.DRIVE_OF.get(kind, ["", 1.0])[1]) - 0.01,
		"dented_meshes": car._dents.size()})
	for a in OS.get_cmdline_user_args():                  # (--labshots=DIR, not headless: a picture of the front)
		if a.begins_with("--labshots="):
			await _shot(a.get_slice("=", 1), "%s_crash%d" % [kind, int(kmh)])


func _shot(dir: String, name: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var cam := get_node_or_null("ShotCam") as Camera3D
	if cam == null:
		cam = Camera3D.new()
		cam.name = "ShotCam"
		add_child(cam)
		var we := WorldEnvironment.new()
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.62, 0.66, 0.7)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.8, 0.8, 0.85)
		env.ambient_light_energy = 0.6
		we.environment = env
		add_child(we)
	var f: Vector3 = car.global_basis.z
	var side: Vector3 = car.global_basis.x
	var c: Vector3 = car.global_position
	cam.global_position = c + f * 3.6 + side * 1.6 + Vector3.UP * 1.3
	cam.look_at(c + f * 1.6 + Vector3.UP * 0.6)
	cam.make_current()
	for i in 4:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_jpg(dir + "/" + name + ".jpg", 0.85)


func _turn(kind: String) -> void:
	await _place(Vector3(-600, 0, 0))
	var t := 0.0
	while t < 12.0:
		_cruise(10.0 / 3.6)
		car.in_steer = 1.0 if t > 2.0 else 0.0
		await get_tree().physics_frame
		t += 1.0 / 60.0
		if "--labtrace" in OS.get_cmdline_user_args() and int(t * 60.0) % 30 == 0:
			print("TURN t=%.1f v=%.1f steer=%.3f angvel=%s lean=%.3f tgt=%.3f" % [t, car.speed * 3.6, car.steering, str(car.angular_velocity.snapped(Vector3.ONE * 0.001)), car.lean, car.lean_target])
	var yaw: float = absf(car.angular_velocity.y)
	var r: float = absf(car.speed) / maxf(yaw, 0.001)
	_report(kind, "turn", {"radius_m": snappedf(r, 0.1), "speed_kmh": snappedf(car.speed * 3.6, 0.1)})


func _corner(kind: String) -> void:
	await _place(Vector3(-1200, 0, -1500))
	var t := 0.0
	while car.speed < 40.0 / 3.6 - 0.3 and t < 30.0:
		_cruise(40.0 / 3.6)
		await get_tree().physics_frame
		t += 1.0 / 60.0
	if car.speed < 40.0 / 3.6 - 1.0:
		_report(kind, "corner", {"note": "never reached 40 km/h"})
		return
	var lat := 0.0
	var roll := 0.0
	var spun := false
	var tc := 0.0
	while tc < 8.0:
		_cruise(40.0 / 3.6)
		car.in_steer = clampf(tc / 6.0, 0.0, 1.0)
		await get_tree().physics_frame
		tc += 1.0 / 60.0
		var v: Vector3 = car.linear_velocity
		var a: float = absf(v.length() * car.angular_velocity.y) / 9.81
		lat = maxf(lat, a)
		roll = maxf(roll, absf(rad_to_deg(asin(clampf(car.global_basis.x.y, -1.0, 1.0)))))
		var heading := Vector2(car.global_basis.z.x, car.global_basis.z.z).normalized()
		var moving := Vector2(v.x, v.z).normalized()
		if v.length() > 2.0 and heading.dot(moving) < cos(deg_to_rad(25.0)):
			spun = true
	_report(kind, "corner", {"max_lat_g": snappedf(lat, 0.01), "roll_deg": snappedf(roll, 0.1), "spun": spun, "fell": roll > 60.0})


func _bump(kind: String, kmh: float) -> void:
	var z0 := -150.0 if kmh < 30.0 else -30.0
	await _place(Vector3(400, 0, z0))
	var target := 0.0 if kmh < 30.0 else 120.0
	var t := 0.0
	var off := 0.0
	var jolt := 0.0
	var pitch := 0.0
	var passing := false
	while t < 40.0:
		_cruise(kmh / 3.6)
		await get_tree().physics_frame
		t += 1.0 / 60.0
		var z: float = car.global_position.z
		passing = absf(z - target) < 6.0
		if passing:
			var any := false
			for w in car._wheels:
				if w.is_in_contact():
					any = true
			if not any:
				off += 1.0 / 60.0
			jolt = maxf(jolt, car.jolt)
			if "--labtrace" in OS.get_cmdline_user_args() and car is VehicleBody3D and int(t * 60.0) % 6 == 0:
				var touch := []
				for w in car._wheels:
					var cb = (w as VehicleWheel3D).get_contact_body()
					touch.append("%s %s" % [str(cb.name) if cb else "-", str((w as VehicleWheel3D).get_contact_point().snapped(Vector3.ONE * 0.01))])
				print("BUMP z=%.1f y=%.3f wheels %s" % [z - target, car.global_position.y, str(touch)])
			pitch = maxf(pitch, absf(rad_to_deg(asin(clampf(-car.global_basis.z.y, -1.0, 1.0)))))
		if z > target + 10.0:
			break
	_report(kind, "bump%d" % int(kmh), {"airborne_s": snappedf(off, 0.01), "peak_jolt": snappedf(jolt, 0.1), "pitch_deg": snappedf(pitch, 0.1), "speed_kmh": snappedf(car.speed * 3.6, 0.1)})


## At kmh into one movable standing in the lane (x = 1500): its fastest after, the vehicle's speed just before and
## half a second after, and the damage it took (a bottle shouldn't dent a car; a 50 kg sack might mark it).
func _impact(kind: String, thing: Array, kmh: float) -> void:
	await _place(Vector3(1500, 0, -90))
	car.repair()
	var sz: Vector3 = thing[1]
	var rb := RigidBody3D.new()
	var cs := CollisionShape3D.new()
	if thing[2]:
		var c := CylinderShape3D.new()
		c.radius = sz.x * 0.5
		c.height = sz.y
		cs.shape = c
	else:
		var b := BoxShape3D.new()
		b.size = sz
		cs.shape = b
	rb.add_child(cs)
	Profiles.apply(rb, str(thing[0]))
	add_child(rb)
	rb.global_position = Vector3(1500, sz.y * 0.5 + 0.01, 0.0) if str(thing[0]) != "none" else Vector3(1600, 0.06, 0.0)
	car.freeze = true                                     # (the thing settles on the ground first: its spawn's own jolt
	for i in 40:                                          #  isn't the hit)
		await get_tree().physics_frame
	car.freeze = false
	var hits: Array = []
	var got := func(zone: String, sev: float, _o: Object) -> void:
		hits.append([zone, snappedf(sev, 0.01)])
	car.impacted.connect(got)
	var t := 0.0
	var before := 0.0
	var hit_t := -1.0
	var after := 0.0
	var fastest := 0.0
	while t < 25.0:
		if hit_t < 0.0:
			_cruise(kmh / 3.6)
		else:
			car.in_throttle = 0.0                          # (off the pedal once it's hit: what's left is the impact's)
		await get_tree().physics_frame
		t += 1.0 / 60.0
		var ov := rb.linear_velocity.length()
		if hit_t < 0.0:
			before = car.speed
			if (ov > 0.5 and car.global_position.distance_to(rb.global_position) < 6.0) or (str(thing[0]) == "none" and car.global_position.z > -1.0):
				hit_t = t
		else:
			fastest = maxf(fastest, ov)
			if t - hit_t <= 0.5:
				after = car.speed
			else:
				break
	car.impacted.disconnect(got)
	var m_c: float = car.mass
	var m_o: float = rb.mass
	_report(kind, "impact_" + str(thing[0]), {"thing_kg": m_o, "car_kg": m_c, "car_before_kmh": snappedf(before * 3.6, 0.1),
		"car_after_kmh": snappedf(after * 3.6, 0.1), "car_lost_pct": snappedf(100.0 * (before - after) / maxf(before, 0.1), 0.1),
		"thing_fastest_ms": snappedf(fastest, 0.01), "thing_over_car": snappedf(fastest / maxf(before, 0.1), 0.01),
		"momentum_says_ms": snappedf(1.2 * m_c / (m_c + m_o) * before, 0.01), "hits": hits, "dented": car._dents.size()})
	rb.queue_free()
