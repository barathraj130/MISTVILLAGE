extends Node
## Karthik taken to hospital (GAME_RULES.md §8): when he can't go on, the 108 comes for him.
##   why      hunger    no food in him for 45 game minutes on foot (life.gd energy at 0): he sways and goes down
##            crash     a serious crash (city_test.gd _on_impact: hard enough, more easily on two wheels)
##            beaten    (city_threats.gd, later: the other side's men) hurt past what he can walk off
##   the 108  he's down where it happened (on his back, the street swimming, his eyes half shut); the 108 ambulance
##            (tools/ambulance.py) comes up the road to him, its lights going, the siren; his eyes close.
##   where    the nearest of the two hospitals: Coimbatore Medical College Hospital (government) or Kongu
##            Multispeciality (private). He wakes inside, a day or more later (hunger one day; a crash or a beating
##            one to three by how bad), fed, his hurt seen to.
##   the bill government: what the ward needs bought outside (₹250 a day); private: ₹4,500 a day, a crash's scans
##            and dressings ₹3,000 more. Paid from the wallet; what isn't there is owed to the hospital
##            (money.gd: a bill, ten days to pay, its reminders), and Bala, the chain or the bank are the ways out.
## A message from the hospital's billing says it all (the game writes nothing on the screen). Not while the story
## is playing one of its own steps, nor indoors.
##   --hospitaltest=hunger|crash   (testing) on foot, at once; pictures to --shots=DIR (down, the 108, inside)

const Sim := preload("res://scripts/drive/sim.gd")
const Fleet := preload("res://scripts/drive/fleet.gd")
const Occupants := preload("res://scripts/drive/occupants.gd")
const AMB := "res://assets/vehicles/ambulance.glb"
const DRIVE := ["trunk", "primary", "secondary", "tertiary", "unclassified", "residential", "living_street"]
const HOSPITALS := [
	{"key": "hospital", "x": 236.3, "y": 419.5, "z": 2446.45, "door": [0.0, -7.8], "yaw": 3.1416, "room": "hospital_gov", "gov": true,
		"en": "Coimbatore Medical College Hospital", "ta": "கோயம்புத்தூர் அரசு மருத்துவக் கல்லூரி மருத்துவமனை"},
	{"key": "hospital_private", "x": 7882.6, "y": 431.0, "z": -2842.2, "door": [0.0, -18.2], "yaw": -1.5708, "room": "hospital_pvt", "gov": false,
		"en": "Kongu Multispeciality Hospital", "ta": "கொங்கு மல்டிஸ்பெஷாலிட்டி மருத்துவமனை"}]
const STARVE_MIN := 45.0               # game minutes at no food, on his feet, before he goes down
const GOV_PER_DAY := 250
const PVT_PER_DAY := 4500
const PVT_CRASH := 3000

var city
var busy := false
var _starving := 0.0
var _clock := -1.0
var _amb: Node3D
var _siren: AudioStreamPlayer3D
var _lamps: Array = []                 # [mesh, surface, material, blue?]
var _flash := 0.0
var _test := ""
var _shots := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hospitaltest="):
			_test = a.get_slice("=", 1)
		if a.begins_with("--shots="):
			_shots = a.get_slice("=", 1)


func _process(dt: float) -> void:
	if _amb and is_instance_valid(_amb):
		_flash += dt
		for l in _lamps:                                   # the bar's blue and red, by turns
			var on: bool = (fmod(_flash, 0.5) < 0.25) == bool(l[3])
			(l[2] as StandardMaterial3D).emission_energy_multiplier = 4.0 if on else 0.2
	if busy or city == null or city.life == null:
		return
	var life = city.life
	if _test == "crashin" and city.walker == null and Time.get_ticks_msec() > 22000 and not has_meta("tested") \
			and absf(city.car.speed) < 0.5:              # (testing: a crash on the vehicle itself: off it, down)
		set_meta("tested", true)
		city.car.set_lights(true)
		admit("crash", 0.7)
		return
	if _test != "" and _test != "crashin" and city.walker == null and Time.get_ticks_msec() > 12000 and absf(city.car.speed) < 0.5 \
			and absf(city.car.linear_velocity.y) < 0.2 and city.car.global_position.y < 550.0:   # (set down on the street)
		city.toggle_on_foot()                              # (testing: out of the car first)
		return
	if _test != "" and city.walker != null and Time.get_ticks_msec() > 22000 and not has_meta("tested") \
			and (city.walker as CharacterBody3D).is_on_floor() and city.walker.global_position.is_finite():
		set_meta("tested", true)
		if _test == "hunger":
			life.energy = 0.0
		if "--hospitalbroke" in OS.get_cmdline_user_args() and city.fines:   # (testing: ₹200 to his name)
			city.fines.sim.money = 200
		for a in OS.get_cmdline_user_args():             # (testing: --hospitalat=x,z: he goes down there)
			if a.begins_with("--hospitalat="):
				var xz := a.get_slice("=", 1).split(",")
				var hy: float = city.streamer.height_at(float(xz[0]), float(xz[1]))
				city.walker.global_position = Vector3(float(xz[0]), (city.walker.global_position.y if is_nan(hy) else hy) + 0.5, float(xz[1]))
				await get_tree().create_timer(6.0).timeout
		admit(_test, 0.7)
		return
	if _test != "" and has_meta("tested") and not has_meta("left") and city.indoors and Time.get_ticks_msec() > get_meta("woke", 1e12) + 4000:
		set_meta("left", true)                             # (testing: out of the hospital's door, and a picture outside)
		city.doors.leave(city.walker)
		print("HOSPITAL test: out at %s" % city.walker.global_position)
		await get_tree().create_timer(6.0).timeout
		print("HOSPITAL test: 6 s later at %s, on the floor %s" % [city.walker.global_position, (city.walker as CharacterBody3D).is_on_floor()])
		await _shot("outside")
	var now: float = life._clock_now()
	var mins := clampf(now - _clock, 0.0, 60.0) if _clock >= 0.0 else 0.0
	_clock = now
	if city.story == null:
		mins = dt * Sim.MINUTES_PER_SECOND
	if life.energy <= 0.0 and city.walker != null and not city.indoors and not life.busy and not life._story_busy():
		_starving += mins
		if _starving >= STARVE_MIN:
			admit("hunger")
	else:
		_starving = 0.0


## A crash: hard enough (severity), more easily on two wheels, and he's in hospital.
func crash(severity: float, two_wheeler: bool) -> void:
	if busy or city.life == null or city.life._story_busy():
		return
	# the 108 only for a crash that could kill him: in a car a hit of ~60 km/h (17 m/s change of speed), on two wheels
	# ~36 km/h (10 m/s: nothing round him); or hurt already near the end (95). Anything less hurts (life.gd) and dents
	# the car: he drives on.
	var dv: float = city.car.last_dv if city.car and "last_dv" in city.car else severity * 12.0 + 3.0
	if dv >= (10.0 if two_wheeler else 17.0) or city.life.hurt >= 95.0:
		admit("crash", severity)
	else:
		print("HOSPITAL no: a %.0f km/h hit, he drives on (hurt %.0f)" % [dv * 3.6, city.life.hurt])


## He's taken in: why ("hunger", "crash", "beaten") and how bad (0..1).
func admit(why: String, how_bad := 0.5, short := false) -> void:
	if busy or (city.walker and not city.walker.global_position.is_finite()):
		return
	busy = true
	var life = city.life
	life.busy = true
	var w: Node3D = city.walker
	var laid := false
	if w == null and why == "crash" and city.car:           # (a crash: off the vehicle, the key off, and down on the
		var still := 0.0                                     #  road beside it; he'd sat on the scooter upright as the
		while absf(float(city.car.speed)) > 1.0 and still < 3.0:   # 108 came: the user, 2026-12-31)
			await get_tree().process_frame
			still += get_process_delta_time()
		city.car.set("engine_off", true)
		var off := 0.0
		while city.walker == null and off < 5.0:
			if not city.get("_switching"):
				city.toggle_on_foot()
			await get_tree().create_timer(0.25).timeout
			off += 0.25
		while city.get("_switching") and off < 6.0:          # (off a two-wheeler: his feet down first)
			await get_tree().process_frame
			off += get_process_delta_time()
		w = city.walker
		if w and w.get("model"):
			w.set_physics_process(false)
			var m: Node3D = w.model
			var tw := create_tween()
			tw.tween_property(m, "rotation:x", -PI / 2.0, 0.35).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			await tw.finished
			_to_ground(w)
			laid = true
	var at: Vector3 = w.global_position if w else city.car.global_position
	print("HOSPITAL %s (%.2f) at %.0f,%.0f" % [why, how_bad, at.x, at.z])
	if city.get("phone") and city.phone.has_method("hold"):   # (the phone put away: he's down)
		city.phone.hold(false)
	if w and not laid:
		w.set_physics_process(false)
		if w.get("anim"):
			w.anim.play("Idle", 0.3)
		await _go_down(w)
	var called := 0.0
	if city.get("citizens"):                             # (the people near come round; one calls the 108,
		called = 10.0 if city.citizens.gather(at) > 0 else 0.0   #  which takes a while to come)
	var lids := create_tween()                           # the street swimming, his eyes half shut
	lids.tween_property(life.body, "lids_hold", 0.55, 1.5)
	await get_tree().create_timer(1.5).timeout
	var prev := get_viewport().get_camera_3d()
	var path := _path_to(at)
	var stop: Vector3 = path[path.size() - 1]
	var to_road := Vector3(stop.x - at.x, 0.0, stop.z - at.z)
	to_road = to_road.normalized() if to_road.length() > 0.1 else Vector3.FORWARD
	var side := to_road.cross(Vector3.UP)
	var low := Camera3D.new()
	low.fov = 55.0
	if prev:                                               # (the city's own sky, light and exposure)
		low.environment = prev.environment
		low.attributes = prev.attributes
		low.far = prev.far
		low.cull_mask = prev.cull_mask
	add_child(low)
	low.global_position = at + to_road * 4.5 + side * 2.0 + Vector3(0, 2.6, 0)   # him there on the ground a moment
	low.look_at(at + Vector3(0, 0.2, 0))                                           # (from the road: the kerb side is
																				   #  walls and parked cars),
	low.make_current()
	await get_tree().create_timer(2.0).timeout
	var waited := 0.0                                    # (until the first who came running is by him, or 20 s)
	while called > 0.0 and waited < 20.0 and not city.citizens.gathered():
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
	if called > 0.0:
		await get_tree().create_timer(3.0).timeout
	if _test != "" and city.get("citizens"):
		for c in city.citizens.people:
			if c.get("gather_t", 0.0) > 0.0 and c["node"] != null:
				print("HOSPITAL gathered %s at %.1f m, path %d/%d, clip %s" % [c["d"]["id"], (c["node"] as Node3D).global_position.distance_to(at),
					c["pi"], c["path"].size(), (c["anim"] as AnimationPlayer).current_animation])
	await _shot("down")
	low.global_position = at - to_road * 0.5 + Vector3(0, 0.4, 0)              # then as he sees it: from the ground,
	low.look_at(path[0] + Vector3(0, 1.0, 0))                                      #  the 108 coming
	await _the_108(at, low, path)
	await _shot("ambulance")
	await life.body.eyes(true, 1.4)
	if prev and is_instance_valid(prev):
		prev.make_current()
	low.queue_free()
	if _siren:
		var tw := create_tween()
		tw.tween_property(_siren, "volume_db", -40.0, 1.2)
		await tw.finished
	if _amb and is_instance_valid(_amb):
		_amb.queue_free()
	_amb = null
	_lamps.clear()
	# the nearest hospital; he's inside, on his feet, the days gone by
	var h: Dictionary = _nearest(at)
	if city.walker == null:
		await city.toggle_on_foot()                     # (getting out takes a moment: wait for him on foot)
	var on_foot_wait := 0.0
	while city.walker == null and on_foot_wait < 4.0:    # (a getting-off already under way: up to 4 s for it)
		await get_tree().process_frame
		on_foot_wait += get_process_delta_time()
	w = city.walker
	if w == null:                                      # (still not on foot: a crash's admit can't place him; say so)
		push_warning("hospital: admit with nobody on foot")
		return
	if w.get("model"):
		w.model.rotation = Vector3.ZERO
		w.model.position = Vector3.ZERO
	var c := cos(float(h["yaw"]))
	var sn := sin(float(h["yaw"]))
	var bx: float = h["door"][0]
	var gz: float = -float(h["door"][1])
	var dp := Vector3(float(h["x"]) + bx * c + gz * sn, 0.0, float(h["z"]) - bx * sn + gz * c)
	dp.y = city.streamer.height_at(dp.x, dp.z) if city.streamer else at.y
	if is_nan(dp.y):                                   # (that part of the city not loaded: the room needs no ground)
		dp.y = at.y
	w.global_position = dp + Vector3(sn, 0.5, c) * 2.0
	city.doors.enter({"pos": dp, "out": Vector3(sn, 0, c), "room": h["room"], "key": h["key"]}, w)
	w.set_physics_process(false)
	var days := 1 if why == "hunger" else clampi(1 + roundi(how_bad * 2.0), 1, 3)
	# (seen to as he's brought in: a story checkpoint made while the clock runs on his stay keeps him so, not at
	#  nothing, which sent him back in on every Continue)
	life.hurt = minf(life.hurt, 15.0 if why != "hunger" else life.hurt)
	life.save()
	if short:                                                           # (in a story step: a few hours and out, the
		days = 1                                                        #  night goes on; the bill is a day's)
		await life._run_clock(3.0 * 60.0, 3.0)
	else:
		await life._run_clock(days * 24.0 * 60.0 - 6.0 * 60.0, 3.0)    # (he's brought in in the evening, say: he
	life.energy = 70.0                                                  #  wakes in the morning, a day or more on)
	life.tiredness = 10.0
	life.add_stress(8.0 + 4.0 * days)
	await life.body.eyes(false, 1.8)
	w.set_physics_process(true)
	(w as CharacterBody3D).velocity = Vector3.ZERO
	await _shot("inside")
	set_meta("woke", Time.get_ticks_msec())
	var gy: float = city.streamer.height_at(dp.x, dp.z) if city.streamer else NAN   # (the street there loaded by now:
	var fl := (city as Node3D).get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(dp.x, float(h.get("y", 419.5)) + 1.5, dp.z) + Vector3(sn, 0, c) * 0.6, Vector3(dp.x, float(h.get("y", 419.5)) - 3.0, dp.z) + Vector3(sn, 0, c) * 0.6))
	if not fl.is_empty():                                # (the floor at the door, under its porch: not the porch's roof,
		gy = (fl["position"] as Vector3).y               #  the ground's height there, since the door went in the wall)
	if not is_nan(gy) and not city.doors.inside.is_empty():                          #  out of the door onto it)
		city.doors.inside["pos"].y = gy
	_park_at(dp, Vector3(sn, 0, c), gy)
	if why == "crash" and city.get("drowsy"):           # (back on the road after it: slow at first)
		city.drowsy.shock(1.0)
	_bill(h, why, days)
	if city.car and city.get("hud") and city.hud.has_method("say"):   # (where his vehicle is: on the map too)
		var vk := str(city.car.get("vehicle"))
		var what: String = "scooter" if vk.contains("scooter") else ("motorcycle" if city.car.get("two_wheeler") else ("auto" if vk == "auto" else "car"))
		city.hud.say("", ("Your %s is in the hospital parking." if parked_in_lot else "Your %s is parked on the street outside.") % what, 6.0)
	life.save()
	if city.get("story") and city.story.has_method("note_health"):
		city.story.note_health()
	life.busy = false
	busy = false
	_starving = 0.0


## Down where he stands: a sway, and over onto his back.
func _go_down(w: Node3D) -> void:
	var m: Node3D = w.get("model")
	if m == null:
		return
	var tw := create_tween()
	tw.tween_property(m, "rotation:z", 0.12, 0.5)
	tw.tween_property(m, "rotation:z", -0.08, 0.4)
	tw.set_parallel(true)
	tw.tween_property(m, "rotation:x", -PI / 2.0, 0.7).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD).set_delay(0.9)
	await tw.finished
	_to_ground(w)


## Lying on the ground itself: what's under him, a ray.
func _to_ground(w: Node3D) -> void:
	var m: Node3D = w.get("model")
	if m == null:
		return
	var space := (w as Node3D).get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(w.global_position + Vector3.UP * 1.0, w.global_position + Vector3.DOWN * 3.0)
	q.exclude = [(w as CollisionObject3D).get_rid()]
	if city.car:
		q.exclude.append((city.car as CollisionObject3D).get_rid())
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		m.global_position.y = float(hit["position"].y) + 0.14


## The 108 up the road to him: along the nearest street, 50 m back, its lights going, the siren; it stops beside him.
func _the_108(at: Vector3, eye: Camera3D = null, path: Array = []) -> void:
	if not ResourceLoader.exists(AMB):
		return
	_amb = (load(AMB) as PackedScene).instantiate() as Node3D
	add_child(_amb)
	Fleet.see_through(_amb)
	Occupants.seat(_amb, "ambulance", RandomNumberGenerator.new())   # (its driver and the attendant)
	for mi in _amb.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		for i in m3.mesh.get_surface_count():
			var mat := m3.get_active_material(i)
			if mat and (mat.resource_name.begins_with("Light blue") or mat.resource_name.begins_with("Light red")):
				var dup := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				m3.set_surface_override_material(i, dup)
				_lamps.append([m3, i, dup, mat.resource_name.begins_with("Light blue")])
	_siren = AudioStreamPlayer3D.new()
	_siren.stream = _siren_sound()
	_siren.unit_size = 18.0
	_siren.volume_db = 2.0
	_amb.add_child(_siren)
	_siren.play()
	if path.is_empty():
		path = _path_to(at)
	var total := 0.0
	for i in path.size() - 1:
		total += (path[i] as Vector3).distance_to(path[i + 1])
	var speed := 11.0
	var t := 0.0
	var dur := maxf(total / speed, 0.5)
	while t < dur:                                     # along the street at about 40 km/h, slowing to stop
		var dt := get_process_delta_time()
		t += dt
		var s := ease(clampf(t / dur, 0.0, 1.0), 0.6) * total
		var p: Vector3 = path[0]
		var d: Vector3 = (path[1] - path[0]) if path.size() > 1 else Vector3.FORWARD
		var acc := 0.0
		for i in path.size() - 1:
			var seg: float = (path[i] as Vector3).distance_to(path[i + 1])
			if acc + seg >= s or i == path.size() - 2:
				var k := clampf((s - acc) / maxf(seg, 0.01), 0.0, 1.0)
				p = (path[i] as Vector3).lerp(path[i + 1], k)
				d = path[i + 1] - path[i]
				break
			acc += seg
		var gy: float = city.streamer.height_at(p.x, p.z) if city.streamer else p.y
		_amb.global_position = Vector3(p.x, p.y if is_nan(gy) else gy, p.z)
		_amb.rotation.y = atan2(d.x, d.z)
		if eye:
			eye.look_at(_amb.global_position + Vector3(0, 1.2, 0))
		await get_tree().process_frame
	if eye:
		eye.look_at(_amb.global_position + Vector3(0, 1.2, 0))
	await get_tree().create_timer(1.6).timeout


## His car (or scooter) waiting outside the hospital: Amma had someone bring it round (left where he went down, two
## kilometres off, the street there unloads under it and it falls through the world).
var parked_in_lot := false


func _park_at(door: Vector3, out: Vector3, gy: float) -> void:
	var car = city.car
	if car == null:
		return
	# at the kerb of the street nearest the door, along it, on the door's side (the user, 2026-12-30: "place my vehicle
	# in parking and why it is floating": it was left on the grass of the compound, and in the air: still frozen from
	# where he'd left it, set 0.6 m up and never let down)
	var p := door + out * 9.0 + out.cross(Vector3.UP).normalized() * 5.0
	var along := -out.cross(Vector3.UP).normalized()
	var kerb := _kerb_near(door)
	var bay := _bay_near(door)                           # (the hospital's own parking, if it has one: in its bay by the
	if not bay.is_empty():                               #  way in, facing out, the user 2026-12-30: "he should be inside
		p = bay["at"]                                    #  the hospital and come to the parking and take the vehicle")
		along = bay["out"]
		kerb = bay
	elif not kerb.is_empty():
		p = kerb["at"]
		along = kerb["along"]
	parked_in_lot = not bay.is_empty()
	var y: float = NAN
	if city.streamer:
		y = city.streamer.ground_near(p.x, door.y + 2.0, p.z, 1.5, 6.0)
		if is_nan(y):
			y = city.streamer.height_at(p.x, p.z)
	if is_nan(y):
		y = gy if not is_nan(gy) else door.y
	car.freeze = false                                   # (let down onto its wheels, then held: city_test _settle_parked)
	car.sleeping = false
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.global_transform = Transform3D(Basis.looking_at(-along, Vector3.UP), Vector3(p.x, y + 0.5, p.z))
	car.reset_physics_interpolation()
	if "_park_t" in city:
		city._park_t = 3.0
	if _shots != "":                                     # (testing: a picture of it standing there, settled)
		_parked_shot.call_deferred(car)
	if car.has_method("forward"):
		print("HOSPITAL parked facing %.3f,%.3f (forward), at %.2f,%.2f" % [car.forward().x, car.forward().z, p.x, p.z])
	print("HOSPITAL the %s parked %s at %.0f,%.0f%s" % [car.vehicle, "in the parking" if parked_in_lot else "at the kerb", p.x, p.z,
		"" if not kerb.is_empty() else " (no street near: by the door)"])


## The bay by the way in of the parking lot nearest the door (city_streamer _lot), within 150 m; {at, out}.
func _bay_near(at: Vector3) -> Dictionary:
	var best := 150.0
	var out := {}
	if city.streamer == null:
		return out
	for k in city.streamer.loaded:
		var node: Node3D = city.streamer.loaded[k]
		if node == null or not is_instance_valid(node):
			continue
		for b in node.get_meta("lot_bays", []):
			var d: float = Vector2((b[0] as Vector3).x - at.x, (b[0] as Vector3).z - at.z).length()
			if d < best:
				best = d
				out = {"at": b[0], "out": b[1]}
	return out


func _parked_shot(car: Node3D) -> void:
	await get_tree().create_timer(5.0).timeout
	var prev := get_viewport().get_camera_3d()
	var cam := Camera3D.new()
	if prev:
		cam.environment = prev.environment
		cam.attributes = prev.attributes
	add_child(cam)
	var side: Vector3 = car.global_basis.x
	cam.global_position = car.global_position + side * 4.0 + Vector3(0, 1.6, 0) + car.global_basis.z * 1.5
	cam.look_at(car.global_position + Vector3.UP * 0.5)
	cam.make_current()
	await get_tree().create_timer(0.5).timeout
	await _shot("parked")
	print("HOSPITAL parked: at y %.2f, frozen %s, tilt %.1f deg" % [car.global_position.y, car.freeze, rad_to_deg(car.global_basis.y.angle_to(Vector3.UP))])
	if prev and is_instance_valid(prev):
		prev.make_current()
	cam.queue_free()


## The nearest drivable street to a point (within 80 m): a spot at its kerb on that point's side, 1.1 m in from the
## edge, and the street's way there.
func _kerb_near(at: Vector3) -> Dictionary:
	var best := 80.0 * 80.0
	var out := {}
	if city.streamer == null:
		return out
	for k in city.streamer.loaded:
		var node: Node3D = city.streamer.loaded[k]
		if node == null or not is_instance_valid(node):
			continue
		for r in node.get_meta("roads", []):
			if not r["c"] in DRIVE or r.get("fly", false):
				continue
			var pp: PackedFloat32Array = r["p"]
			for i in pp.size() / 3 - 1:
				var a := Vector3(pp[i * 3], 0.0, pp[i * 3 + 2])
				var b := Vector3(pp[i * 3 + 3], 0.0, pp[i * 3 + 5])
				var ab := b - a
				if ab.length() < 0.5:
					continue
				var t := clampf((Vector3(at.x, 0.0, at.z) - a).dot(ab) / ab.length_squared(), 0.1, 0.9)
				var q := a + ab * t
				var dd := q.distance_squared_to(Vector3(at.x, 0.0, at.z))
				if dd < best:
					best = dd
					var dir := ab.normalized()
					var to := Vector3(at.x, 0.0, at.z) - q
					var nrm := Vector3(-dir.z, 0.0, dir.x)
					if nrm.dot(to) < 0.0:
						nrm = -nrm
					var half := maxf(float(r["w"]) * 0.5 - 1.1, 0.8)
					out = {"at": q + nrm * half, "along": dir}
	return out


## The street nearest him, as points from 50 m back up it to beside him (or straight in, with no street near).
func _path_to(at: Vector3) -> Array:
	var best := INF
	var road: PackedFloat32Array
	var bi := -1
	if city.streamer:
		for k in city.streamer.loaded:
			var node: Node3D = city.streamer.loaded[k]
			if node == null or not is_instance_valid(node):
				continue
			for r in node.get_meta("roads", []):
				if not r["c"] in DRIVE or r.get("fly", false):
					continue
				var p: PackedFloat32Array = r["p"]
				for i in p.size() / 3:
					var dd := Vector2(p[i * 3] - at.x, p[i * 3 + 2] - at.z).length_squared()
					if dd < best:
						best = dd
						road = p
						bi = i
	if bi < 0 or best > 60.0 * 60.0:
		var back := at + Vector3(40.0, 0.0, 0.0)
		return [back, at + Vector3(3.0, 0.0, 0.0)]
	var n := road.size() / 3
	var pts: Array = [Vector3(road[bi * 3], road[bi * 3 + 1], road[bi * 3 + 2])]
	var step := -1 if bi > 0 else 1                    # (back along the street, whichever way it goes on)
	var i := bi
	var got := 0.0
	while got < 50.0:
		i += step
		if i < 0 or i >= n:
			break
		var q := Vector3(road[i * 3], road[i * 3 + 1], road[i * 3 + 2])
		got += q.distance_to(pts[0])
		pts.push_front(q)
	if pts.size() < 2:
		pts.push_front(pts[0] + (pts[0] - at).normalized() * 40.0)
	var short := 6.0                                    # (it pulls up six metres short of him, not on him)
	while pts.size() > 2 and short > 0.0:
		var a: Vector3 = pts[pts.size() - 2]
		var b: Vector3 = pts[pts.size() - 1]
		var seg := a.distance_to(b)
		if seg > short:
			pts[pts.size() - 1] = b + (a - b).normalized() * short
			short = 0.0
		else:
			pts.pop_back()
			short -= seg
	return pts


func _nearest(at: Vector3) -> Dictionary:
	var best: Dictionary = HOSPITALS[0]
	var bd := INF
	for h in HOSPITALS:
		var d := Vector2(float(h["x"]) - at.x, float(h["z"]) - at.z).length()
		if d < bd:
			bd = d
			best = h
	return best


## What it cost: from the wallet what's there, the rest owed to the hospital (money.gd: ten days), a message.
func _bill(h: Dictionary, why: String, days: int) -> void:
	var gov: bool = h["gov"]
	var total := (GOV_PER_DAY if gov else PVT_PER_DAY) * days + (PVT_CRASH if (not gov and why != "hunger") else 0)
	var sim = city.fines.sim if city.fines else null
	var have: int = sim.money if sim else 0
	var paid := mini(have, total)
	if sim:
		sim.money -= paid
	var owe := total - paid
	var name := {"en": str(h["en"]), "ta": str(h["ta"])}
	var what: String = {"hunger": "admitted collapsed from hunger: drip, food, observation",
		"crash": "admitted after a road accident: X-ray, dressings, observation",
		"fall": "admitted after a fall: X-ray, dressings, observation",
		"beaten": "admitted with injuries from an assault: dressings, observation"}.get(why, "admitted")
	var en := "%s. %d day%s, %s. Bill ₹%s: paid ₹%s." % [what.capitalize().left(1) + what.substr(1), days, "" if days == 1 else "s",
		"ward" if gov else "room", _r(total), _r(paid)]
	if owe > 0:
		en += " Balance ₹%s due in 10 days at the billing counter." % _r(owe)
	var ta := "%d நாள் சிகிச்சை. கட்டணம் ₹%s, செலுத்தியது ₹%s." % [days, _r(total), _r(paid)]
	if owe > 0:
		ta += " மீதி ₹%s, 10 நாட்களுக்குள் செலுத்தவும்." % _r(owe)
	if city.phone:
		city.phone.message(name, {"en": en, "ta": ta})
	if owe > 0 and city.money:
		city.money.add_bill({"id": "hospital_%d" % Time.get_ticks_msec(), "kind": "other", "amount": owe, "in_days": 10,
			"label": {"en": "the hospital bill (%s)" % h["en"], "ta": "மருத்துவமனை கட்டணம்"}})
	print("HOSPITAL %s: %d day(s) at %s, ₹%d, paid ₹%d, owed ₹%d" % [why, days, h["en"], total, paid, owe])


static func _r(v: int) -> String:
	var s := str(v)
	if s.length() <= 3:
		return s
	var head := s.left(s.length() - 3)
	var out := s.right(3)
	while head.length() > 2:                           # (Indian grouping: 1,23,456)
		out = head.right(2) + "," + out
		head = head.left(head.length() - 2)
	return head + "," + out


## The siren: Tamil Nadu's 108, a rising and falling wail, two seconds a cycle, looping.
static func _siren_sound() -> AudioStreamWAV:
	var rate := 22050
	var n := rate * 2
	var data := PackedByteArray()
	data.resize(n * 2)
	var ph := 0.0
	for i in n:
		var t := float(i) / rate
		var f := 700.0 + 550.0 * (0.5 - 0.5 * cos(t * PI))          # 700 → 1250 → 700 Hz in the two seconds
		ph += TAU * f / rate
		var s := sin(ph) * 0.6 + sin(ph * 2.0) * 0.15
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 26000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	return w


func _shot(tag: String) -> void:
	if _shots == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/hospital_%s_%s.jpg" % [_shots, _test, tag], 0.85)
