extends Node3D
## Police vehicle checking (design: tools/police_checkpoint.py, previews/police/): now and then a NAGAR POLICE
## checking point is set up on the road ahead of you — barricades in a chicane, cones, the STOP board, the
## police SUV and two traffic policemen, one in the lane with his hand up.
##   * 70 m before it the HUD tells you to slow down and stop
##   * stop beside the policeman (under 1 m/s for 1.5 s): your papers are checked and any unpaid e-challans
##     are collected from the wallet
##   * drive through without stopping: fined on the spot (fines.gd SKIP_CHECK)
## The set is taken down once you are well past it, or after five minutes.
const Sfx := preload("res://scripts/audio/sfx.gd")
const Surfaces := preload("res://scripts/surfaces.gd")
const Prof := preload("res://scripts/drive/prof.gd")

const Fines := preload("res://scripts/city/fines.gd")
const Streamer := preload("res://scripts/city/city_streamer.gd")
const EVERY := Vector2(240.0, 480.0)        # seconds between chances of a checkpoint
const CHANCE := 0.5
const AHEAD := 250.0                        # metres ahead on your road
## Only barricades now, a chicane fitted to the road where it stands (the user, 2026-12-31: "keep only barricade
## ... going turn and turn even buses", "without any object overlapping"): one row from the kerb, 14 m on one from
## the other side (the far kerb on a narrow road, the centre line on a wide one), each leaving a 3.6 m opening, so
## everything, a bus too, weaves through; nothing where a parked car, a pole or a wall stands (moved along the road
## until it's clear). The set's frame: −Z the way the traffic goes, x 0 its road's centre line.
const PIECE := 2.4                          # one barricade's length (tools/police_checkpoint.py --export-barricade)
const OPENING := 3.6                        # what each row leaves open: a bus (2.6 m) and a little
const ZA := 7.0                             # the kerb-side row, before the policeman
const ZB := -7.0                            # the other row, after him
var BARRICADES: Array = []                  # the barricades' boxes in the set's frame (centre, size): solid
var OFFICER := Vector3(-2.4, 0.0, 4.5)      # the policeman with his hand up, in the set's frame (by the opening)
var WRITER := Vector3(-6.4, 0.0, -7.5)      # the other, by the kerb with the challan book
var _pieces: Array = []                     # the barricades' meshes
var _tries := 0
const Actor := preload("res://scripts/story/actor.gd")
const Jeep := preload("res://scripts/drive/jeep.gd")
const CrowdClips := preload("res://scripts/city/crowd_clips.gd")
const WHITE := Color(0.93, 0.92, 0.88)      # the traffic police's white shirt, khaki trousers
const KHAKI := Color(0.56, 0.45, 0.27)

var car
var streamer
var hud
var fines
var phone                                   # Karthik's phone: the police's SMS
var _mesh: Mesh
var _set: Node3D
var _next := 0.0
var _age := 0.0
var _warned := false
var _stopped_for := 0.0
var _done := false
var _checked := false                       # (his papers were looked at: past through it without, and back, they check)
var _called_back := false
var _prev_past := -INF
var _grounded := false
var _fitted := false                        # (moved across so its barricades are on the road: _ground)
var _body: StaticBody3D
## The two of them are people now, not part of the set (the user 2026-12-21: "police checking is not happening,
## they are just standing"): the one in the lane holds his hand up as you come, walks round the bonnet to your
## window when you stop, asks for your papers, reads them, settles the challans, waves you on and goes back.
var _cop
var _cop2
var _state := "post"                        # post · to_car · papers · back
var _st_t := 0.0
var _window := Vector3.ZERO
var _said := 0


func _ready() -> void:
	var m: Mesh = Streamer._scene_mesh("res://assets/city_props/police_barricade.glb")
	_mesh = Streamer._with_lods(m) if m else null
	_next = randf_range(EVERY.x, EVERY.y)
	if "--police" in OS.get_cmdline_user_args():
		_next = 3.0                                     # testing: one straight away
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--policeafter="):             # (testing: once the story has put the car where it goes)
			_next = float(a.get_slice("=", 1))
	if "--policecheck" in OS.get_cmdline_user_args():
		check_test.call_deferred()


func _process(dt: float) -> void:
	var _p0 := Time.get_ticks_usec()
	_process_timed(dt)
	Prof.add("police", _p0)


func _process_timed(dt: float) -> void:
	if _set != null and not _grounded:
		_ground()
	if car == null or _mesh == null:
		return
	if _set == null:
		_next -= dt
		if _next <= 0.0:
			_next = randf_range(EVERY.x, EVERY.y) if not "--police" in OS.get_cmdline_user_args() else 3.0   # (testing: again soon)
			if randf() < CHANCE or "--police" in OS.get_cmdline_user_args():
				_spawn()
		return
	_age += dt
	if "--policetraffic" in OS.get_cmdline_user_args():
		_traffic_probe(dt)
	var cp: Vector3 = car.global_position
	var local: Vector3 = _set.global_transform.affine_inverse() * cp
	var past := OFFICER.z - local.z                     # > 0 once you've passed the policeman (traffic goes −Z)
	var dist := cp.distance_to(_set.global_transform * OFFICER)
	if not _warned and dist < 70.0 and past < 0.0:
		_warned = true
		_say("Slow, slow! Stop here, police checking!")
		_whistle(1)
	_people(dt, dist, past)
	if _done and not _checked and not _called_back and dist < 60.0 and past > -20.0 and _prev_past > 0.0 \
			and car.forward().dot(_set.global_transform.basis.z) > 0.3:   # (turned round, coming back: the user 2026-12-28)
		_called_back = true
		_say("You! The one who went through. Stop here. Papers.", 5.0)
		_whistle(2)
	if not _checked:                                    # (a stop by him, first time or back after going through)
		if _state == "post" and dist < 16.0 and absf(car.speed) < 1.0 and absf(local.x) < 12.0:
			_stopped_for += dt
			if _stopped_for > 1.0:
				_go_to_window()
		else:
			_stopped_for = 0.0
	if not _done:
		if _state in ["to_car", "papers"] and (absf(car.speed) > 3.0 or car.global_position.distance_to(_window) > 7.0):
			_done = true                                 # (gone while he was at the window)
			if fines:
				var paid2: int = fines.pay(Fines.SKIP_CHECK)
				_say("Hey! I'm not finished! ...Note the number. You'll pay for that.", 5.0)
				_sms("Fined %s on the spot: drove off from a police check." % Fines.rupees(paid2))
			_whistle(3)
			_back_to_post()
		if _prev_past < 0.0 and past >= 0.0 and absf(local.x) < 9.0 and absf(car.speed) > 4.0:
			_done = true
			if fines:
				var paid: int = fines.pay(Fines.SKIP_CHECK)
				_say("Hey! Stop! ...Write the number down. You'll pay for that.", 5.0)
				_sms("Fined %s on the spot: drove through a police check." % Fines.rupees(paid))
			else:
				_say("Hey! Stop! Stop, I said!", 5.0)
			_whistle(3)
	_prev_past = past
	if past > 150.0 and _checked or past > 400.0 or _age > 300.0 or dist > 900.0:   # (kept up for a while if he went through)
		_set.queue_free()
		_set = null


## (testing) --policetraffic: every 2 s, how many of the traffic stand inside a barricade, and how many are held near.
var _tp_t := 0.0
var _tp_in := 0
var _tp_max_near := 0
func _traffic_probe(dt: float) -> void:
	_tp_t += dt
	if _tp_t < 2.0:
		return
	_tp_t = 0.0
	var tr = get_parent().get("traffic")
	if tr == null:
		return
	var inside := 0
	var near := 0
	for v in tr.vehicles:
		var lp: Vector3 = _set.global_transform.affine_inverse() * (v["pos"] as Vector3)
		if absf(lp.z) < 25.0 and absf(lp.x) < 9.0:
			near += 1
		for b in BARRICADES:
			var c: Vector3 = b[0]
			var sz: Vector3 = b[1]
			if absf(lp.x - c.x) < sz.x * 0.5 + 0.3 and absf(lp.z - c.z) < sz.z * 0.5 + 0.3:
				inside += 1
	var close := 0
	for v in tr.vehicles:
		if (v["pos"] as Vector3).distance_to(car.global_position) < 150.0:
			close += 1
	_tp_in += inside
	print("POLICETRAFFIC close %d within 150 m" % close)
	_tp_max_near = maxi(_tp_max_near, near)
	print("POLICETRAFFIC t=%.0f inside %d near %d (total inside %d) of %d vehicles, %.0f m away" % [_age, inside, near, _tp_in, tr.vehicles.size(), car.global_position.distance_to(_set.global_position)])


## The two policemen through it: hand up as you come; to your window, your papers, the check; back.
func _people(dt: float, dist: float, past: float) -> void:
	if _cop == null or not is_instance_valid(_cop):
		return
	_st_t += dt
	match _state:
		"post":
			if not _done and dist < 70.0 and past < 0.0:
				_cop.play("crowd/Wave")                      # (his hand up: stop here)
				_cop.face(car.global_position)
			else:
				_cop.play("Idle")
		"to_car":
			if not _cop.walking():
				if _cop.global_position.distance_to(_window) > 0.4:
					_cop.walk_to(_window, 1.6)              # (round the bonnet, then to the window)
				else:
					_cop.face(car.global_position + car.forward() * 0.3)
					_cop.play("Talk")
					_state = "papers"
					_st_t = 0.0
					_said = 0
					_say("Licence, RC book, insurance. Show.", 3.0)
		"papers":
			if "--oldcheck" in OS.get_cmdline_user_args():
				_papers_old()
				return
			# (the user 2026-12-28, "correct his checking": he faced away, his hand out at the cones, waving him on
			#  while still telling him what he owed. Now: to him the whole while; the plate into the e-challan machine;
			#  at night the breath test; his say; and only then a nod and his hand down the road the way he's going.)
			if _said < 6:
				_cop.face(car.global_position)
			var night := _night()
			if _said == 0 and _st_t > 2.4:
				_said = 1
				if hud:
					hud.say("Karthik", "Here, sir. On my phone, DigiLocker.", 2.6)
				_show_docs(true)                             # (his phone held out: the licence, the RC, the insurance)
				CrowdClips.hold(_cop.model, "echallan")
				_cop.play("crowd/PhoneLook")                 # (the plate typed in, the papers looked up)
				Sfx.play(self, "paper_shuffle", _cop.global_position + Vector3.UP * 1.2, -10.0)
			elif _said == 1 and _st_t > 6.0:
				_said = 2
				_show_docs(false)
				if night:
					_cop.play("crowd/Give")                  # (the breathalyser held out to him)
					_say("Blow. Long. Into this.", 2.6)
				else:
					_st_t = 9.0                              # (by day no breath test)
			elif _said == 2 and _st_t > 8.0:
				_said = 3
				if hud:
					hud.say("Karthik", "(He blows into it.)", 1.8)
				_cop.play("crowd/PhoneLook")
			elif _said == 3 and _st_t > 10.0:
				_said = 4
				_cop.play("Talk")
				if night:
					_say("Zero. Okay.", 1.6)
			elif _said == 4 and _st_t > 11.8:
				_said = 5
				CrowdClips.hold(_cop.model, "")
				_cop.play("Talk")
				_line_end = _st_t + _check()
			elif _said == 5 and _st_t > _line_end:
				_said = 6
				_cop.play("crowd/Nod")
			elif _said == 6 and _st_t > _line_end + 1.0:
				_said = 7
				_cop.face(_cop.global_position + car.forward() * 10.0)   # (his hand down the road: go on)
				_cop.play("crowd/Point")
			elif _said == 7 and _st_t > _line_end + 2.8:
				_back_to_post()
		"back":
			if not _cop.walking():
				var post: Vector3 = _set.global_transform * OFFICER
				if _cop.global_position.distance_to(post) > 0.4 and _st_t < 1.2:
					return                                   # (his wave first)
				if _cop.global_position.distance_to(post) > 0.4:
					_cop.walk_to(post, 1.4)
				else:
					_cop.face(_set.global_transform * (OFFICER + Vector3(0, 0, 10.0)))
					_cop.play("Idle")
					_state = "post"


## He stops: the policeman walks to the driver's side (round the front of the vehicle if it's between them).
var _line_end := 0.0


## Karthik's phone with DigiLocker open, out to the constable (the user 2026-12-28: "make him show the documents in
## DigiLocker"): his licence, the vehicle's RC and insurance by its own plate; and away again.
func _show_docs(on: bool) -> void:
	if phone == null or not phone.has_method("show_docs"):
		return
	if not on:
		phone.put_docs_away()
		return
	var plate := ""
	var model := ""
	var g = phone.city.garage if phone.city and "garage" in phone.city else null
	if g and g.has_method("current_record"):
		var rec: Dictionary = g.current_record()
		plate = str(rec.get("plate", ""))
	if plate == "" and g and "vehicles" in g:
		for v in g.vehicles:
			if str(v.get("kind", "")) == str(car.vehicle):
				plate = str(v.get("plate", ""))
	var kind := str(car.vehicle)
	model = "Scooter · 110 cc · Petrol" if kind.contains("scooter") else ("Motorcycle · 125 cc · Petrol" if kind.contains("bike") \
		else ("SUV · Diesel" if kind.contains("suv") else "Motor car · Petrol"))
	var owner := "KARTHIK"
	if car.vehicle == "luxury_suv":
		owner = "RAGHAVAN DEVELOPERS PVT LTD"
	phone.show_docs({"name": "KARTHIK", "plate": plate if plate != "" else "TN 38 R 4471", "model": model, "owner": owner})


func _night() -> bool:
	if fines == null or "--checkday" in OS.get_cmdline_user_args():
		return false
	var m := fmod(float(fines.sim.minute), 1440.0)
	return m >= 19.0 * 60.0 or m < 5.0 * 60.0


## The check as it was (--oldcheck: A/B).
func _papers_old() -> void:
	if _said == 0 and _st_t > 2.2:
		_said = 1
		if hud:
			hud.say("Karthik", "Here, sir.", 2.2)
		Sfx.play(self, "paper_shuffle", _cop.global_position + Vector3.UP * 1.2, -6.0)
		CrowdClips.hold(_cop.model, "pen")
		_cop.play("crowd/Write")
	elif _said == 1 and _st_t > 6.0:
		_said = 2
		CrowdClips.hold(_cop.model, "")
		_cop.play("Talk")
		_check()
	elif _said == 2 and _st_t > 8.5:
		_cop.play("crowd/Wave")
		_back_to_post()


func _go_to_window() -> void:
	var sp: Dictionary = Jeep.SPECS.get(car.vehicle, {})
	var two := bool(car.two_wheeler)
	var half := 0.55 if two else float(sp.get("w", 1.8)) * 0.5
	var side := -1.0                                     # (+X is the vehicle's left: the driver sits right, −X)
	_window = car.to_global(Vector3(side * (half + 0.55), 0.0, car.seat.z if not two else 0.0))
	var front: Vector3 = car.to_global(Vector3(side * (half + 0.6), 0.0, 0.0)) + car.forward() * (float(sp.get("len", 4.2)) * 0.5 + 0.7)
	_state = "to_car"
	_st_t = 0.0
	var to_win: Vector3 = _window - _cop.global_position
	var to_car: Vector3 = car.global_position - _cop.global_position
	if to_car.dot(to_win) > 0.0 and to_car.length() < to_win.length() + 0.5 and not two:
		_cop.walk_to(front, 1.6)                         # (the vehicle is in his way: round its front first)
	else:
		_cop.walk_to(_window, 1.6)
	print("POLICE check: to the window at %s" % str(_window.round()))


func _back_to_post() -> void:
	_state = "back"
	_st_t = 0.0
	CrowdClips.hold(_cop.model, "")


func _man(at: Vector3, sex := "m") -> Node3D:
	var a := Actor.new()
	_set.add_child(a)
	a.setup("crowd_m%d" % (2 + randi() % 4), "traffic_police", Callable(streamer, "height_at"), Color(0.07, 0.06, 0.05))
	a.tint_cloth("top", WHITE)
	a.tint_cloth("pants", KHAKI)
	CrowdClips.add(a.model, sex)
	for c in ["crowd/Wave", "crowd/Write"]:              # (held as long as he's at it)
		if a.anim and a.anim.has_animation(c):
			a.anim.get_animation(c).loop_mode = Animation.LOOP_LINEAR
	a.global_position = _set.global_transform * at
	a.visible = false                                    # (shown once the set stands on the road)
	return a


## The constable's whistle, from where he stands: once as you come up, sharp blasts if you drive through.
func _whistle(blasts: int) -> void:
	var at: Vector3 = _set.global_transform * OFFICER + Vector3.UP * 1.6
	for i in blasts:
		get_tree().create_timer(i * 0.45).timeout.connect(func():
			Sfx.play(self, "police_whistle", at, -2.0, 0.04))


func _check() -> float:
	_done = true
	_checked = true
	if fines == null:
		_say("Papers? ...Fine. Go, drive safely.", 4.0)
		return 4.0
	var n: int = fines.challans.size()
	if n == 0:
		_say("All in order. Go, go. Drive safely.", 3.5)
		return 3.5
	var owed: int = fines.owed()
	var r: Array = fines.settle_challans()
	if r[0] == n:
		_say("%d challans pending on this number. %s. Pay here, now: card or UPI." % [n, Fines.rupees(owed)], 5.0)
		_sms("%d challan(s) paid at a police check: %s." % [r[0], Fines.rupees(r[1])])
	else:
		_say("%d challans on this number. %s. That's all you have? Pay the rest online. This week." % [n, Fines.rupees(owed)], 5.5)
		_sms("Paid %s at a police check. %s still due." % [Fines.rupees(r[1]), Fines.rupees(fines.owed())])
	return 5.5


func _say(text: String, secs := 4.0) -> void:
	if hud:
		hud.say("Traffic police", text, secs)


## What a fine leaves behind: the SMS from the police on Karthik's phone (no notice on the screen).
func _sms(text: String) -> void:
	if phone:
		phone.message({"en": "Coimbatore City Police", "ta": "கோவை மாநகர காவல்"}, {"en": text, "ta": text})


## Set it up on the road you're driving, about AHEAD metres on, facing you, in your carriageway.
func _spawn() -> void:
	var cp: Vector3 = car.global_position
	var fwd: Vector3 = car.forward()
	var best = null
	var bd := 12.0 if not "--policecheck" in OS.get_cmdline_user_args() else 400.0   # (testing: the nearest road)
	var bi := 0
	for k in streamer.loaded:
		for r in (streamer.loaded[k] as Node3D).get_meta("roads", []):
			if r.get("fly", false) or not r["c"] in ["trunk", "primary", "secondary", "tertiary", "residential", "unclassified"]:
				continue
			var p: PackedFloat32Array = r["p"]
			for i in p.size() / 3:
				var d := Vector2(p[i * 3] - cp.x, p[i * 3 + 2] - cp.z).length()
				if d < bd:
					bd = d
					best = r
					bi = i
	if best == null:
		if "--policecheck" in OS.get_cmdline_user_args():
			print("POLICE spawn: no road near %s (%d tiles loaded)" % [str(cp.round()), streamer.loaded.size()])
		return
	var p: PackedFloat32Array = best["p"]
	var n := p.size() / 3
	# which way along the road is "ahead"
	var step := 1
	if bi + 1 < n:
		var dv := Vector3(p[(bi + 1) * 3] - p[bi * 3], 0, p[(bi + 1) * 3 + 2] - p[bi * 3 + 2])
		step = 1 if dv.dot(fwd) >= 0.0 else -1
	else:
		step = -1
	var walked := 0.0
	var i := bi
	var ahead := 60.0 if "--police" in OS.get_cmdline_user_args() else AHEAD
	while i + step >= 0 and i + step < n and walked < ahead:
		walked += Vector2(p[(i + step) * 3] - p[i * 3], p[(i + step) * 3 + 2] - p[i * 3 + 2]).length()
		i += step
	if walked < minf(90.0, ahead * 0.7):                # this piece of road is too short: try again later
		if "--policecheck" in OS.get_cmdline_user_args():
			print("POLICE spawn: road piece too short (%.0f m)" % walked)
		return
	var j: int = clampi(i - step, 0, n - 1)
	var at := Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2])
	var back := Vector3(p[j * 3], p[j * 3 + 1], p[j * 3 + 2])
	var d := Vector3(at.x - back.x, 0, at.z - back.z).normalized()        # the way the traffic goes
	if d == Vector3.ZERO:
		return
	place(at, d)


## Sit the set on the real road surface: ray-cast down at the policeman and at each barricade's feet (the road is
## crowned and junction surfaces are a little higher than the centre line) and lift the set to the highest.
func _ground() -> void:
	var space := get_world_3d().direct_space_state
	if not _fitted:                                     # (first: the chicane fitted to this road, clear of everything)
		var lo = _road_edge(space, -1.0)
		var hi = _road_edge(space, 1.0)
		if lo == null or hi == null:
			return                                      # (the road isn't loaded yet: next frame)
		if not _layout(float(lo), float(hi)) or not _clear(space):
			_tries += 1
			if _tries > 8:                                # (nowhere clear on this road: not today)
				print("POLICE no clear stretch: taken down")
				_set.queue_free()
				_set = null
				return
			_set.global_position += -_set.global_basis.z * 10.0   # (on along the road 10 m: try there)
			return
		_fitted = true
		_build()
		print("POLICE fitted: road x %.1f..%.1f, rows %s, officer %s" % [float(lo), float(hi), str(BARRICADES.map(func(b): return Vector2(b[0].x, b[0].z).snapped(Vector2(0.1, 0.1)))), str(OFFICER)])
	var xf := _set.global_transform
	var ys: Array = []
	var pts: Array = [OFFICER]
	for bb in BARRICADES:
		pts.append(Vector3(bb[0].x, 0, bb[0].z))
	for lp in pts:
		var w: Vector3 = xf * Vector3(lp.x, 0, lp.z)
		var q := PhysicsRayQueryParameters3D.create(w + Vector3.UP * 6.0, w - Vector3.UP * 6.0)
		q.exclude = [_body.get_rid()] if _body else []
		q.collision_mask = 1
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return                                      # the ground isn't loaded yet: try next frame
		ys.append(float(hit["position"].y))
	# the policeman's feet decide: he must stand exactly on the road; each barricade on the road under it
	_set.global_position.y = ys[0]
	for k in _pieces.size():
		(_pieces[k] as Node3D).position.y = float(ys[k + 1]) - float(ys[0])
	_grounded = true
	for a in [_cop, _cop2]:                              # (the two of them on the road, the one in the lane facing you)
		if a and is_instance_valid(a):
			a.floor_y = ys[0]
			a.visible = true
	if _cop:
		_cop.place(_set.global_transform * OFFICER, _set.global_transform * (OFFICER + Vector3(0, 0, 10.0)))
	if _cop2:
		_cop2.place(_set.global_transform * WRITER, _set.global_transform * (WRITER + Vector3(4.0, 0, 2.0)))
		CrowdClips.hold(_cop2.model, "pen")
		_cop2.play("crowd/Write")                        # (the challan book)
	print("POLICE grounded at y=%.2f (under the policeman), barricades %s" % [ys[0], str(ys.slice(1))])


## Where the road surface ends on the driver's side (the set's −x), in the set's frame: rays down every 25 cm out
## from its centre line; null if the ground isn't there yet.
func _road_edge(space: PhysicsDirectSpaceState3D, side := -1.0):
	var xf := _set.global_transform
	var edge := 99.0
	for z in [ZA, 0.0, ZB]:                             # (the narrowest of the three: where the rows stand)
		var last := 0.0
		for k in 48:
			var x: float = side * k * 0.25
			var w: Vector3 = xf * Vector3(x, 0, z)
			var q := PhysicsRayQueryParameters3D.create(w + Vector3.UP * 6.0, w - Vector3.UP * 6.0)
			q.exclude = [_body.get_rid()] if _body else []
			q.collision_mask = 1
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				return null
			var sn = Surfaces.shape_node(hit)
			var surf := str((sn as Node).get_meta("surface", "")) if sn is Node else ""
			if not surf in ["asphalt", "earth", "gravel"]:       # (not "concrete": the footpaths are that too)
				break
			last = x
		edge = minf(edge, absf(last))
	return side * edge


## The chicane on a road from x lo (the kerb on his side) to hi (the far kerb), in the set's frame: the rows'
## barricades in BARRICADES, the two policemen by the opening. False if the road is too narrow for one.
func _layout(lo: float, hi: float) -> bool:
	lo += 0.3                                           # (just inside the kerbs)
	hi -= 0.3
	var far := hi
	if hi - lo > 11.0:                                  # a wide road: his carriageway only, up to the centre line
		far = -0.3
	var span := far - lo
	if span < PIECE + 2.8:                              # (a lane too narrow for a checking point)
		return false
	var n := maxi(1, floori((span - OPENING) / PIECE + 0.3))   # (whole barricades, end to end: none on another)
	n = mini(n, maxi(1, floori(span * 0.55 / (PIECE + 0.05))))   # (each row about half the way across at most: a bus
	                                                              #  turns through easily)
	var cover := n * PIECE + (n - 1) * 0.05
	if span - cover < 3.0:
		n = maxi(1, n - 1)
		cover = n * PIECE + (n - 1) * 0.05
	BARRICADES.clear()
	for row in 2:
		var z := ZA if row == 0 else ZB
		for k in n:                                     # (from the kerb, or from the far side)
			var c := lo + PIECE * 0.5 + k * (PIECE + 0.05) if row == 0 else far - PIECE * 0.5 - k * (PIECE + 0.05)
			BARRICADES.append([Vector3(c, 0.55, z), Vector3(PIECE, 1.1, 0.4)])
	OFFICER = Vector3(lo + cover - 0.4, 0.0, ZA - 1.2)  # (at the end of the first row, by the opening: you stop by him)
	WRITER = Vector3(lo + 0.9, 0.0, ZA - 3.5)           # (behind the first row, by the kerb)
	return true


## Nothing in the way where the barricades and the two of them would stand: a parked vehicle, a pole, a wall.
func _clear(space: PhysicsDirectSpaceState3D) -> bool:
	var xf := _set.global_transform
	var boxes: Array = BARRICADES.duplicate()
	boxes.append([OFFICER + Vector3(0, 0.9, 0), Vector3(0.7, 1.4, 0.7)])
	boxes.append([WRITER + Vector3(0, 0.9, 0), Vector3(0.7, 1.4, 0.7)])
	for b in boxes:
		var sh := BoxShape3D.new()
		sh.size = (b[1] as Vector3) + Vector3(0.4, -0.3, 0.6)   # (a little room round it; off the road's crown)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = sh
		q.transform = Transform3D(xf.basis, xf * ((b[0] as Vector3) + Vector3(0, 0.25, 0)))
		var ex: Array = []
		if _body:
			ex.append(_body.get_rid())
		if car:
			ex.append((car as CollisionObject3D).get_rid())
		q.exclude = ex
		for r in space.intersect_shape(q, 8):
			var sn = Surfaces.shape_node(r)
			var surf := str((sn as Node).get_meta("surface", "")) if sn is Node else ""
			if surf in ["asphalt", "earth", "gravel"]:  # (the road itself)
				continue
			var who: Object = r.get("collider")
			print("POLICE not here: %s in the way at %s" % [str(who.name) if who is Node else "?", str((xf * (b[0] as Vector3)).round())])
			return false
	return true


## The barricades set out, each solid.
func _build() -> void:
	for b in BARRICADES:
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh
		mi.position = Vector3(b[0].x, 0.0, b[0].z)
		_set.add_child(mi)
		_pieces.append(mi)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = b[1]
		cs.shape = bs
		cs.position = b[0]
		_body.add_child(cs)


## Set the checkpoint up at `at` (on the road's centre line) for traffic going `d`.
func place(at: Vector3, d: Vector3) -> void:
	if _mesh == null:
		return
	_set = Node3D.new()
	_set.name = "PoliceCheck"
	add_child(_set)
	_set.global_transform = Transform3D(Basis.looking_at(d, Vector3.UP), at)      # −Z along the traffic
	_pieces.clear()
	_tries = 0
	var body := StaticBody3D.new()
	_body = body
	if not "--oldbarricades" in OS.get_cmdline_user_args():
		body.add_to_group("traffic_obstacle")          # (the traffic stops short of the barricades and goes round)
	_set.add_child(body)
	_cop = _man(OFFICER)
	_cop2 = _man(WRITER)
	_state = "post"
	_st_t = 0.0
	print("POLICE CHECK at %s heading %s" % [str(at.round()), str(d)])
	_grounded = false
	_fitted = false
	_age = 0.0
	_warned = false
	_done = false
	_checked = false
	_called_back = false
	_stopped_for = 0.0
	_prev_past = -INF


## (testing) --policeshots (with --police): once the set stands on the road, pictures from above and from the way
## the driver comes at it (user://police_top.jpg, police_drive.jpg), the road's width there printed.
func shots() -> void:
	var tree := get_tree()
	while _set == null or not _grounded:
		await tree.create_timer(0.5).timeout
	await tree.create_timer(2.0).timeout
	var cam := Camera3D.new()
	cam.fov = 60.0
	add_child(cam)
	var xf := _set.global_transform
	cam.global_position = xf * Vector3(0, 26.0, 6.0)
	cam.look_at(xf * Vector3(-2.0, 0, -4.0), Vector3.UP)
	cam.make_current()
	await tree.create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://police_top.jpg"), 0.85)
	cam.global_position = xf * Vector3(-1.8, 1.4, 22.0)
	cam.look_at(xf * Vector3(-2.5, 0.8, -4.0), Vector3.UP)
	await tree.create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://police_drive.jpg"), 0.85)
	var space := get_world_3d().direct_space_state
	var edges: Array = []
	for side: float in [1.0, -1.0]:                       # (where the road surface ends each side, by the surface below)
		for k in 40:
			var x := side * k * 0.25
			var w: Vector3 = xf * Vector3(x, 0, 0)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(w + Vector3.UP * 4, w - Vector3.UP * 4))
			var sn = Surfaces.shape_node(hit)
			var surf := str((sn as Node).get_meta("surface", "")) if sn is Node else ""
			if surf != "asphalt":
				edges.append(x)
				break
	print("POLICESHOTS road (asphalt) from x=%s to x=%s in the set's frame; barricades %s, officer %s" % [str(edges[1] if edges.size() > 1 else "?"), str(edges[0] if edges.size() > 0 else "?"), str(BARRICADES.map(func(b): return Vector2(b[0].x, b[0].z))), str(OFFICER)])
	get_tree().quit()


## (testing) --policecheck (with --police): the vehicle put stopped in the lane before him; the check pictured as it
## goes (user://pcheck_N.jpg: his hand up, round to the window, the papers, the wave), its states printed; then quit.
func check_test() -> void:
	var tree := get_tree()
	var waited := 0.0
	while _set == null or not _grounded:
		await tree.create_timer(0.5).timeout
		waited += 0.5
		if _set == null and waited > 6.0 and car:
			_spawn()
		if fmod(waited, 5.0) < 0.1:
			print("PCHECK waiting: set %s grounded %s mesh %s car %s" % [str(_set != null), str(_grounded), str(_mesh != null), str(car != null)])
	await tree.create_timer(1.0).timeout
	var xf := _set.global_transform
	car.global_transform = Transform3D(xf.basis.rotated(Vector3.UP, PI), xf * Vector3(-3.0, 0.6, OFFICER.z + 9.0))
	car.linear_velocity = Vector3.ZERO
	var cam := Camera3D.new()
	cam.fov = 55.0
	add_child(cam)
	cam.make_current()
	for n in 18:
		await tree.create_timer(1.4).timeout
		if _cop and _cop.anim:
			print("PCHECK anim %s (has Point %s, PhoneLook %s, Give %s)" % [_cop.anim.current_animation, _cop.anim.has_animation("crowd/Point"), _cop.anim.has_animation("crowd/PhoneLook"), _cop.anim.has_animation("crowd/Give")])
		var cp: Vector3 = car.global_position
		cam.global_position = cp + xf.basis * Vector3(4.5, 2.6, 5.5)
		cam.look_at(cp + xf.basis * Vector3(-1.0, 0.8, -2.0), Vector3.UP)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("res://../build/test_logs/pcheck/pcheck_%d.jpg" % n), 0.85)
		print("PCHECK %d state %s cop at %s car speed %.2f done %s" % [n, _state, str(_cop.global_position.round()) if _cop else "-", car.speed, str(_done)])
	tree.quit()
