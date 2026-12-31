extends Node
## A ride to his own vehicle (the user, 2026-12-30: "allow him to call an auto rickshaw or taxi to get his vehicle").
## On foot, his vehicle away from him: the phone's Vandi app offers an auto or a cab to it, each with its fare; he
## books one, it comes up the road beside him (from the city's real lanes, as the town bus does) and stops on his
## side; E, he gets in and pays the driver; it pulls away (a camera behind it), E: on till there (or it comes by
## itself): dark a moment, the clock on by the ride, and he's on the footpath by the road nearest his vehicle, the
## auto or cab going off. (Vandi: a made-up company, as every private one in the game.)
## Allowed in a story drive or an order too: it takes him to the scooter they need (the user, 2026-12-30: "I can't pick"
## when the bus's rule said "not now: this one's on my scooter"). Not for a vehicle he could walk to.

const Fleet := preload("res://scripts/drive/fleet.gd")
const Occupants := preload("res://scripts/drive/occupants.gd")
const SPEED := 11.0                        # m/s up the road (~40 km/h)
const AVG := 6.5                           # m/s over a whole trip, signals and all: the clock's
const WALK := 250.0                        # (closer than this: walk)
const PICKUP := ["trunk", "primary", "secondary", "tertiary", "unclassified", "residential", "living_street", "service"]
	# (it comes to the road he's on, a lane or a compound's drive too: the user, 2026-12-30, "auto/cab should come to
	#  my place where I am"; the bus's own kinds left those out and sent it to a main road up to 140 m off)

var city
var busy := false
var state := ""                            # "" | "waiting" | "coming" | "here" | "riding" | "dropping" | "off"
var kind := ""                             # "auto" | "taxi"
var fare := 0
var eta_min := 0
var _stop := {}
var _veh: Node3D
var _path := PackedVector3Array()
var _s := 0.0
var _s_stop := 0.0
var _speed := 0.0
var _t := 0.0
var _cam: Camera3D
var _fade: ColorRect
var _rng := RandomNumberGenerator.new()
var _w_layer := 0
var _w_mask := 0
var _test := false


func _ready() -> void:
	_rng.randomize()
	var cl := CanvasLayer.new()
	cl.layer = 60
	add_child(cl)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	cl.add_child(_fade)
	_test = "--hailtest" in OS.get_cmdline_user_args()


func L(en: String, ta: String) -> String:
	return ta if city and city.story and str(city.story.lang) == "ta" else en


func _bus():
	return city.bus_ride if city and "bus_ride" in city else null


## What his vehicle is, in a word.
func what() -> String:
	var car = city.car
	if car == null:
		return L("vehicle", "வண்டி")
	var vk := str(car.get("vehicle"))
	if vk.contains("scooter"):
		return L("scooter", "ஸ்கூட்டர்")
	if car.get("two_wheeler"):
		return L("motorcycle", "பைக்")
	return L("auto", "ஆட்டோ") if vk == "auto" else L("car", "கார்")


## Where it takes him (the user, 2026-12-31: "or ask the player where to go"): "vehicle", "home", "pin" (the map's).
var dest_kind := "vehicle"


## The places he can go now, in the app's order.
func dests() -> Array:
	var out := []
	if city.car != null and is_instance_valid(city.car):
		out.append("vehicle")
	if city.story and city.story.data is Dictionary and city.story.data.get("places", {}).has("home"):
		out.append("home")
	if city.map and city.map.pin != null:
		out.append("pin")
	return out


## The next place, tapped in the app.
func next_dest() -> void:
	var d := dests()
	if d.is_empty():
		return
	dest_kind = d[(d.find(dest_kind) + 1) % d.size()]


## Where the place is (INF when it's gone: back to the vehicle, or the first there is).
func dest_pos() -> Vector3:
	if not dest_kind in dests():
		var d := dests()
		dest_kind = d[0] if not d.is_empty() else "vehicle"
	match dest_kind:
		"home":
			return city.story.stop_pos("home")
		"pin":
			var p: Vector2 = city.map.pin
			return Vector3(p.x, 0.0, p.y)
	if city.car == null or not is_instance_valid(city.car):
		return Vector3.INF
	return city.car.global_position


func _cap(t: String) -> String:
	return t.substr(0, 1).to_upper() + t.substr(1)


## The place in words: "your scooter", "home", "your pin".
func dest_name() -> String:
	match dest_kind:
		"home":
			return L("home", "வீட்டுக்கு")
		"pin":
			return L("your map pin", "மேப் பின்")
	return L("your %s" % what(), "உங்க %s" % what())


## How far by road to where it's going (m), or -1 with nowhere.
func trip_m() -> float:
	var w: Node3D = city.walker
	var d := dest_pos()
	if w == null or d == Vector3.INF:
		return -1.0
	return Vector2(w.global_position.x - d.x, w.global_position.z - d.z).length() * 1.3


func fare_for(k: String, m: float) -> int:
	var km := m / 1000.0
	if k == "auto":                                      # (Coimbatore: about ₹40 for the first 1.8 km, ₹18 a km on)
		return maxi(40, roundi((40.0 + maxf(km - 1.8, 0.0) * 18.0) / 5.0) * 5)
	return maxi(100, roundi((60.0 + km * 21.0) / 5.0) * 5)   # (a cab: more, and a higher least fare)


## Why not now ("" when he can): shown in the app.
func refuse() -> String:
	if busy:
		return ""
	var w: Node3D = city.walker
	if w == null:
		return L("Get off first", "முதல்ல இறங்குங்க")
	if dests().is_empty() or dest_pos() == Vector3.INF:
		return L("Nowhere to go to", "போக இடம் இல்ல")
	if city.doors and not city.doors.inside.is_empty():
		return L("Step outside first", "முதல்ல வெளியே வாங்க")
	var bus = _bus()
	if bus and bus.busy:
		return L("You're on the bus", "பஸ்ல இருக்கீங்க")
	var m := trip_m()
	if m < WALK:
		return L("%s is %d m away: walk" % [_cap(dest_name()), int(m / 1.3)],
			"%s %d மீ தூரத்துல: நடந்தே போங்க" % [dest_name(), int(m / 1.3)])
	return ""


## Booked from the app: the road by him, and one on its way (a few minutes: some seconds here).
func book(k: String) -> String:
	var no := refuse()
	if no != "" or busy:
		return no
	var w: Node3D = city.walker
	var bus = _bus()
	if bus == null:
		return L("No rides here", "இங்க வண்டி இல்ல")
	_stop = bus._make_stop([], w.global_position, PICKUP)
	if _stop.is_empty():
		return L("No road near you", "பக்கத்துல ரோடு இல்ல")
	kind = k
	fare = fare_for(k, trip_m())
	if int(city.fines.sim.money) < fare:
		return L("Not enough money (₹%d)" % fare, "பணம் போதல (₹%d)" % fare)
	busy = true
	state = "waiting"
	eta_min = _rng.randi_range(2, 5)
	_t = float(eta_min) * (1.0 if _test else 3.0)
	city.hud.warn(L("Your %s is %d min away. Wait by the road." % [_kname(), eta_min],
		"உங்க %s %d நிமிஷத்துல வரும். ரோட்டு ஓரத்துல நில்லுங்க." % [_kname(), eta_min]), 4.0)
	print("RIDE booked %s, fare %d, %.0f m by road, at (%.0f, %.0f), it stops %.1f m from him" % [k, fare, trip_m(),
		_stop["pos"].x, _stop["pos"].z, Vector2(_stop["at"].x - w.global_position.x, _stop["at"].z - w.global_position.z).length()])
	return ""


func _dist() -> float:
	if _veh == null or city.walker == null:
		return INF
	return Vector2(_veh.global_position.x - city.walker.global_position.x, _veh.global_position.z - city.walker.global_position.z).length()


func _kname() -> String:
	return L("auto", "ஆட்டோ") if kind == "auto" else L("cab", "கார்")


## The bottom line while it's his.
func label() -> String:
	match state:
		"waiting", "coming":
			return L("Your %s is coming · E: cancel" % _kname(), "உங்க %s வருது · E: வேண்டாம்" % _kname())
		"here":
			var d := _dist()
			if d > 7.0:                                  # (it's on the road nearest him: he walks to it)
				return L("Your %s is waiting by the road, %d m · walk to it" % [_kname(), int(d)],
					"உங்க %s ரோட்டு ஓரத்துல காத்திருக்கு, %d மீ · அங்க போங்க" % [_kname(), int(d)])
			return L("E: get in the %s (₹%d)" % [_kname(), fare], "E: %s-ல ஏறுங்க (₹%d)" % [_kname(), fare])
		"riding":
			return L("In the %s to %s · E: on till there" % [_kname(), dest_name()], "%s-ல %s · E: அங்க வரை" % [_kname(), dest_name()])
	return ""


func press() -> void:
	match state:
		"waiting", "coming":
			_cancel()
			city.hud.warn(L("Ride cancelled", "சவாரி ரத்து"), 2.5)
		"here":
			if _dist() <= 7.0:
				_board()
		"riding":
			_drop()


func _make_vehicle() -> Node3D:
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	body.add_to_group("traffic_obstacle")
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(1.4, 1.75, 2.7) if kind == "auto" else Vector3(1.75, 1.45, 4.4)
	cs.shape = bx
	cs.position = Vector3(0, bx.size.y * 0.5 + 0.1, 0)
	body.add_child(cs)
	var mname := Fleet.pick(kind, _rng)
	var paint := Fleet.paint_of(kind, mname, _rng)
	var drawn := Fleet.model(kind, paint, mname)
	drawn.name = "Shell"
	body.add_child(drawn)
	Occupants.seat(drawn, mname if mname != "" else Fleet.MODEL[kind], _rng)
	var riders := drawn.get_node_or_null("Riders")       # (the driver only: the seats are his)
	if riders:
		riders.queue_free()
	add_child(body)
	return body


## Something in its way a few metres on (the user, 2026-12-30: "auto driving into the hospital and vehicles"): a box
## the vehicle's width, at its seat height, `at` m ahead; the parked cars, walls, buildings, the traffic.
var _side := 0.0                           # m out from its lane towards the middle of the road
var _lane_sign := 1.0
var _stuck := 0.0
var _here_d := 0.0
var _ride_end := INF
var _clear_t := 0.0
var _hit_name := ""
func _clear_ahead(at: float) -> bool:
	if _veh == null:
		return true
	var space := _veh.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(1.1, 0.8, 2.2)                    # (its body: a pole at the kerb, by its side, isn't in the way)
	q.shape = bx
	q.transform = Transform3D(_veh.global_basis, _veh.global_position + _veh.global_basis.z * at + Vector3.UP * 1.1)
	var ex: Array[RID] = [(_veh as CollisionObject3D).get_rid()]
	if city.walker:
		ex.append((city.walker as CollisionObject3D).get_rid())
	q.exclude = ex
	var hit := space.intersect_shape(q, 1)
	if not hit.is_empty() and _test:
		var c: Object = hit[0].get("collider")
		_hit_name = "%s %s" % [c.get_class() if c else "?", (c as Node).get_path() if c is Node else ""]
	return hit.is_empty()


## Each frame it moves: round what's ahead if it can (out to 2 m from its lane), slowing; else held (_stuck counts).
## The first place from `from` on along its way, up to `to`, that something stands in its lane (INF if none).
func _first_block(from: float, to: float) -> float:
	var bus = _bus()
	var space := _veh.get_world_3d().direct_space_state
	var bx := BoxShape3D.new()
	bx.size = Vector3(1.1, 0.8, 2.2)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = bx
	var ex: Array[RID] = [(_veh as CollisionObject3D).get_rid()]
	if city.walker:
		ex.append((city.walker as CollisionObject3D).get_rid())
	q.exclude = ex
	var s := from
	while s < to:
		var p: Vector3 = bus._at(_path, s)
		var d: Vector3 = bus._at(_path, s + 1.0) - p
		d.y = 0.0
		if d.length() > 0.01:
			q.transform = Transform3D(Basis.looking_at(-d.normalized(), Vector3.UP), p + Vector3.UP * 1.1)
			for c in space.intersect_shape(q, 4):         # (a building or a wall: not a car, which it goes round)
				var o: Object = c.get("collider")
				if o is StaticBody3D and String((o as Node).name) == "CityCollision":   # (parked cars: parked_body)
					return s
		s += 2.0
	return INF


func _clear_start() -> float:
	var bus = _bus()
	var space := _veh.get_world_3d().direct_space_state
	var bx := BoxShape3D.new()
	bx.size = Vector3(1.1, 0.8, 2.2)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = bx
	var ex: Array[RID] = [(_veh as CollisionObject3D).get_rid()]
	if city.walker:
		ex.append((city.walker as CollisionObject3D).get_rid())
	q.exclude = ex
	var start := 0.0
	var s := 0.0
	while s < _s_stop - 6.0:
		var p: Vector3 = bus._at(_path, s)
		var d: Vector3 = bus._at(_path, s + 1.0) - p
		d.y = 0.0
		if d.length() > 0.01:
			q.transform = Transform3D(Basis.looking_at(-d.normalized(), Vector3.UP), p + Vector3.UP * 1.1)
			if not space.intersect_shape(q, 1).is_empty():
				start = s + 4.0
		s += 2.0
	if start > 0.0:
		print("RIDE the road behind is blocked: it comes in %.0f m on" % start)
	return minf(start, maxf(_s_stop - 6.0, 0.0))


func _steer(dt: float) -> void:
	if _clear_ahead(3.0 + _speed * 0.8) and _clear_ahead(1.5):   # (further ahead the faster it goes)
		_clear_t += dt
		if _clear_t > 1.5:                               # (back into its lane only once well past it)
			_side = move_toward(_side, 0.0, 0.4 * dt)
		_stuck = 0.0
		return
	_clear_t = 0.0
	if _side == 0.0 and _test:
		print("RIDE something ahead (%s): out round it: %s at %s" % [state, _hit_name, str(_veh.global_position)])
	_side = move_toward(_side, 2.0, 3.0 * dt)
	_speed = minf(_speed, 2.0 if _side < 2.0 else 0.0)
	if _side >= 2.0:
		_stuck += dt


func _put(s: float) -> void:
	var bus = _bus()
	var p: Vector3 = bus._at(_path, s)
	var q: Vector3 = bus._at(_path, s + 3.0)
	var d := q - p
	d.y = 0.0
	if d.length() < 0.05:
		return
	var basis := Basis.looking_at(-d.normalized(), Vector3.UP)
	var dn := d.normalized()                             # (out from the kerb towards the middle by _side: round a
	p += Vector3(-dn.z, 0, dn.x) * _lane_sign * _side    #  parked car)
	var t := _veh.global_transform
	t.basis = t.basis.slerp(basis, 0.25) if _s > 0.5 else basis
	t.origin = p
	_veh.global_transform = t


func _process(dt: float) -> void:
	if city == null:
		return
	if _test and state == "" and not has_meta("tested"):
		set_meta("tested", true)
		_run_test.call_deferred()
	var bus = _bus()
	match state:
		"waiting":
			_t -= dt
			if _t <= 0.0:
				_veh = _make_vehicle()
				_path = _stop["path"]
				_s_stop = float(_stop["s_stop"])
				_lane_sign = signf(float(_stop["lane"])) if float(_stop["lane"]) != 0.0 else 1.0
				_side = 0.0
				_stuck = 0.0
				_s = _clear_start()                   # (it comes in past anything on the road behind: a building
				_speed = SPEED                        #  the map's road runs under, a parked car)
				_put(_s)
				state = "coming"
		"coming":
			var w0: Node3D = city.walker                  # (him in the lane ahead: it stops short of him, not into him)
			var ahead := INF
			if w0:
				for k in 12:
					var pk: Vector3 = bus._at(_path, _s + k * 1.0)
					if Vector2(pk.x - w0.global_position.x, pk.z - w0.global_position.z).length() < 1.6:
						ahead = k * 1.0
						break
			var stop_at := minf(_s_stop, _s + ahead - 4.5)
			var left := maxf(stop_at - _s, 0.0)
			_speed = minf(SPEED, sqrt(maxf(2.0 * 2.0 * left, 0.0)) + (0.4 if ahead == INF else 0.0))
			if ahead == INF:
				_steer(dt)
			_s = minf(_s + _speed * dt, maxf(stop_at, _s))
			_put(_s)
			if _s >= _s_stop - 0.05 or (ahead < 7.0 and _speed < 0.3) or _stuck > 3.0:   # (held up short: it waits there)
				state = "here"
				_t = 90.0
				_here_d = _dist()
				print("RIDE stopped %.0f m from him%s" % [_here_d, " (held up)" if _stuck > 3.0 else ""])
				city.hud.warn(L("Driver: Vaanga sir, %s thaane?" % dest_name().trim_prefix("your "), "டிரைவர்: வாங்க சார், %s தானே?" % dest_name()), 3.0)
				print("RIDE here")
		"here":
			_t -= dt
			var w: Node3D = city.walker
			if _t <= 0.0 or w == null or _dist() > maxf(60.0, _here_d + 30.0):   # (he went off the other way)
				print("RIDE left without him")
				city.hud.warn(L("The %s went: you weren't there" % _kname(), "நீங்க இல்லாததால %s போயிடுச்சு" % _kname()), 3.0)
				_go_off()
		"riding":
			_speed = minf(SPEED, _speed + 1.6 * dt)
			_steer(dt)
			if _stuck > 1.0 or _t > 10.0 or _s >= _ride_end:   # (blocked, a building ahead, or a while on: on in the dark)
				_drop()
				return
			_s += _speed * dt
			_put(_s)
			if city.walker:
				city.walker.global_position = _veh.global_position + Vector3.UP * 1.2   # (the city streams round him)
			_t += dt
			if _s >= bus._length(_path) - 8.0 or _t > 25.0:
				_drop()
		"off":
			_speed = minf(SPEED, _speed + 1.6 * dt)
			_steer(dt)
			if _stuck > 1.5:
				_t = 99.0
			_s += _speed * dt
			_put(_s)
			_t += dt
			var w2: Node3D = city.walker
			if _t > 14.0 or _s >= bus._length(_path) - 2.0 or (w2 and w2.global_position.distance_to(_veh.global_position) > 80.0):
				_veh.queue_free()
				_veh = null
				state = ""
				busy = false
	if bus and busy and state in ["waiting", "coming", "here", "riding"]:
		bus._block_phone(true)
	_marker(state in ["coming", "here"] and _veh != null and city.walker != null)


## A yellow mark over it, coming and waiting: its kind and how far (drawn through everything, as his own vehicle's).
var _mark: Label3D
func _marker(on: bool) -> void:
	if not on:
		if _mark and is_instance_valid(_mark):
			_mark.visible = false
		return
	if _mark == null or not is_instance_valid(_mark):
		_mark = Label3D.new()
		_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_mark.no_depth_test = true
		_mark.fixed_size = true
		_mark.pixel_size = 0.0011
		_mark.font_size = 40
		_mark.outline_size = 12
		_mark.modulate = Color(1.0, 0.82, 0.15)
		_mark.outline_modulate = Color(0.05, 0.04, 0.0, 0.9)
		_mark.render_priority = 10
		add_child(_mark)
	_mark.visible = true
	var d: float = _veh.global_position.distance_to(city.walker.global_position)
	_mark.text = "%s · %d m\n▼" % [_kname().capitalize(), int(d)]
	_mark.global_position = _veh.global_position + Vector3(0, 2.6, 0)


func _cancel() -> void:
	if _veh:
		_veh.queue_free()
		_veh = null
	state = ""
	busy = false
	if _bus():
		_bus()._block_phone(false)


func _go_off() -> void:
	state = "off"
	_t = 0.0
	_speed = 0.0
	if _bus():
		_bus()._block_phone(false)


func _board() -> void:
	var sim = city.fines.sim
	if int(sim.money) < fare:
		city.hud.warn(L("Not enough for the fare (₹%d)" % fare, "கட்டணத்துக்கு பணம் போதல (₹%d)" % fare), 3.0)
		return
	sim.money -= fare
	city.hud.warn(L("₹%d to the driver." % fare, "டிரைவருக்கு ₹%d." % fare), 2.5)
	var w := city.walker as Node3D
	_w_layer = (w as CollisionObject3D).collision_layer
	_w_mask = (w as CollisionObject3D).collision_mask
	(w as CollisionObject3D).collision_layer = 0
	(w as CollisionObject3D).collision_mask = 0
	w.deactivate()
	w.visible = false
	w.process_mode = Node.PROCESS_MODE_DISABLED
	_cam = Camera3D.new()
	_cam.fov = 65.0
	_cam.far = 4000.0
	var prev := get_viewport().get_camera_3d()
	if prev:
		_cam.environment = prev.environment
		_cam.attributes = prev.attributes
	_cam.position = Vector3(0, 3.0, -7.5) if kind == "auto" else Vector3(0, 3.2, -9.0)   # (behind it: +Z is its nose)
	_veh.add_child(_cam)
	_cam.look_at(_veh.global_position + _veh.global_basis.z * 6.0 + Vector3.UP * 1.0)
	_cam.make_current()
	_ride_end = _first_block(_s + 3.0, _s + 120.0) - 8.0  # (it can't go on into a building the road runs under: there
	if _ride_end < INF and _test:                         #  it's on to his vehicle in the dark, short of it)
		print("RIDE a building on the road ahead: the ride ends %.0f m on" % (_ride_end - _s))
	state = "riding"
	_t = 0.0
	_speed = 0.0
	print("RIDE on: %s, fare %d, wallet %d" % [kind, fare, int(sim.money)])


## There: dark; the clock on by the ride; him and it at the road nearest his vehicle; light, him on the footpath.
func _drop() -> void:
	if state != "riding":
		return
	state = "dropping"
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.7)
	await tw.finished
	var w := city.walker as Node3D
	var dest: Vector3 = dest_pos()
	if dest == Vector3.INF:
		dest = w.global_position
	if dest_kind != "vehicle":                           # (the ground there: a place's y is 0 in its list)
		var gy: float = city.streamer.height_at(dest.x, dest.z)
		dest.y = gy if not is_nan(gy) else w.global_position.y
	var trip: float = Vector2(w.global_position.x, w.global_position.z).distance_to(Vector2(dest.x, dest.z)) * 1.3
	var mins := trip / AVG / 60.0 + 1.0
	city.fines.sim.minute = fmod(float(city.fines.sim.minute) + mins, 1440.0)
	_veh.queue_free()
	_veh = null
	_cam = null
	w.global_position = Vector3(dest.x, dest.y + 1.2, dest.z)
	var stop := {}
	var waited := 0.0
	while waited < 30.0:                                 # (the tiles there built, the road by it)
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
		if not is_nan(city.streamer.height_at(dest.x, dest.z)):
			if dest_kind != "vehicle":                   # (now the ground there is known)
				dest.y = city.streamer.height_at(dest.x, dest.z)
			stop = _bus()._make_stop([], dest, PICKUP)
			break
	var at: Vector3
	var look: Vector3 = dest
	if stop.is_empty() or Vector2(stop["kerb"].x - dest.x, stop["kerb"].z - dest.z).length() > 30.0:   # (90 m: set
		# down a street off, the vehicle out of sight, the user 2026-12-31: "auto left me somewhere, not at my vehicle")
		at = dest + Vector3(2.5, 0.4, 0)                 # (no road near it: set down by it)
		print("RIDE off: by the vehicle itself")
	else:
		_path = stop["path"]
		_lane_sign = signf(float(stop["lane"])) if float(stop["lane"]) != 0.0 else 1.0
		_side = 0.0
		_stuck = 0.0
		_s_stop = float(stop["s_stop"])
		_s = _s_stop
		_veh = _make_vehicle()
		_put(_s)
		at = stop["kerb"]
		var top: float = city.streamer.height_at(at.x, at.z)
		if not is_nan(top) and top < at.y + 1.5:
			at.y = maxf(at.y, top)
		at += Vector3(0, 0.4, 0)
		print("RIDE off at (%.0f, %.0f), %.0f m from %s, %.0f min on the clock" % [at.x, at.z,
			Vector2(at.x, at.z).distance_to(Vector2(dest.x, dest.z)), dest_name(), mins])
	w.process_mode = Node.PROCESS_MODE_INHERIT
	w.visible = true
	(w as CollisionObject3D).collision_layer = _w_layer
	(w as CollisionObject3D).collision_mask = _w_mask
	w.spawn_at(at, Vector3(look.x, at.y, look.z))
	w.activate()
	tw = create_tween()
	tw.tween_property(_fade, "color:a", 0.0, 0.9)
	dest_kind = "vehicle"                                # (the next one to his vehicle again, unless he picks)
	if _veh:
		_go_off()
	else:
		state = ""
		busy = false
		if _bus():
			_bus()._block_phone(false)


# ---- testing ----
## --hailtest: on foot, his vehicle sent 1.5 km off; books an auto, waits, gets in, rides, is set down; pictures to
## build/test_logs/ride/; then quits.
func _run_test() -> void:
	var tree := get_tree()
	var dir := "res://../build/test_logs/ride"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var n := [0]
	var snap := func(tag: String) -> void:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s/ride_%02d_%s.jpg" % [dir, n[0], tag], 0.85)
		n[0] += 1
	await tree.create_timer(14.0).timeout
	if city.walker == null:
		city.toggle_on_foot()
		await tree.create_timer(3.0).timeout
	var w: Node3D = city.walker
	for a0 in OS.get_cmdline_user_args():                # (--hailat=x,z: he stands there to book)
		if a0.begins_with("--hailat="):
			var xz := a0.get_slice("=", 1).split(",")
			var gy: float = city.streamer.height_at(float(xz[0]), float(xz[1]))
			if not is_nan(gy):
				w.global_position = Vector3(float(xz[0]), gy + 0.3, float(xz[1]))
				await tree.create_timer(2.0).timeout
	var far: Vector3 = w.global_position + Vector3(1100, 0, 900)   # (his vehicle, far off: frozen in the air there)
	city.car.freeze = true
	city.car.global_position = far + Vector3(0, 30, 0)
	await tree.create_timer(1.0).timeout
	print("RIDE test refuse: \"%s\"; auto ₹%d, cab ₹%d for %.0f m" % [refuse(), fare_for("auto", trip_m()), fare_for("taxi", trip_m()), trip_m()])
	if "--haildest=pin" in OS.get_cmdline_user_args():   # (testing: to a pin on the map instead)
		city.map.pin = Vector2(w.global_position.x - 700.0, w.global_position.z + 500.0)
		next_dest()
		while dest_kind != "pin":
			next_dest()
		print("RIDE test to the pin at (%.0f, %.0f), %.0f m" % [city.map.pin.x, city.map.pin.y, trip_m()])
	city.phone.hold(true)
	city.phone._open_app("vandi")
	await tree.create_timer(1.0).timeout
	await snap.call("app")
	city.phone.hold(false)
	print("RIDE test book: \"%s\"" % book("auto"))
	while state in ["waiting", "coming"]:
		await tree.create_timer(0.25).timeout
		if state == "coming" and _s > _s_stop - 25.0 and not has_meta("shot_coming"):
			set_meta("shot_coming", true)
			await snap.call("coming")
	await tree.create_timer(0.5).timeout
	print("RIDE test line: \"%s\"" % label())
	if _veh and _dist() > 7.0:                           # (testing: walked to it)
		city.walker.global_position = _veh.global_position + _veh.global_basis.x * 2.0 + Vector3.UP * 0.5
		await tree.create_timer(1.0).timeout
		print("RIDE test line by it: \"%s\"" % label())
	await snap.call("here")
	press()
	await tree.create_timer(4.0).timeout
	await snap.call("riding")
	if "--hailnoskip" in OS.get_cmdline_user_args():     # (testing: the whole ride, as it goes)
		while state == "riding":
			await tree.create_timer(0.5).timeout
			if not has_meta("shot_ride2") and _t > 6.0:
				set_meta("shot_ride2", true)
				await snap.call("riding2")
	else:
		press()
	while state == "dropping":
		await tree.create_timer(0.25).timeout
	await tree.create_timer(2.0).timeout
	await snap.call("off")
	var tp: Vector3 = city.car.global_position
	if "--haildest=pin" in OS.get_cmdline_user_args():
		tp = Vector3(city.map.pin.x, city.walker.global_position.y, city.map.pin.y)
	print("RIDE test done: wallet %d, him %.0f m from where it went (flat), state '%s'" % [int(city.fines.sim.money),
		Vector2(city.walker.global_position.x - tp.x, city.walker.global_position.z - tp.z).length(), state])
	tree.quit()
