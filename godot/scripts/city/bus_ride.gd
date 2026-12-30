extends Node
## Town buses he can take (the user, 2026-12-29: "allow him to travel in bus"). On foot at a bus shelter, with where
## he's going pinned on the map (M): E, and he waits; a town bus comes up the road and pulls in on the shelter's side;
## E, he gets on and pays the conductor (₹5 and about ₹1.2 a km); the bus pulls away with him in a seat by the
## window (look round with the mouse), down the road; E: doze till your stop (or it comes by itself): the picture
## goes dark, the clock moves on by the ride, and he's on the footpath by the road nearest the pin, the bus pulling
## away. His scooter stays where he left it (frozen, city_test.gd _settle_parked); the story's checkpoint saves keep
## where he stands (story.gd "foot").
## Not while a story drive or an order is on (the ride, the parcel, are the scooter's): Karthik says so at the stop.
## city_doors.gd asks offer() outdoors when no door is near, and press() on E.

const Fleet := preload("res://scripts/drive/fleet.gd")
const Traffic := preload("res://scripts/city/city_traffic.gd")
const CABIN := "res://assets/vehicles/interior_bus.glb"
const ROAD_KINDS := ["trunk", "primary", "secondary", "tertiary", "residential", "unclassified"]
const NEAR := 4.5                          # (this close to a shelter: its stop)
const SPEED := 9.0                         # m/s on the road (~32 km/h)
const AVG := 5.0                           # m/s over a whole trip, stops and signals in it (~18 km/h): the clock's
const LIFT := 0.09

var city
var busy := false                          # (from waiting till he's off: the doors' E, the phone's E are the bus's)
var state := ""                            # "" | "waiting" | "coming" | "here" | "riding" | "dozing" | "off"
var _shelters: Array = []                  # [[Vector3, yaw]] of the loaded tiles
var _scan_t := 0.0
var _stop := {}                            # the shelter he's at: {pos, at (where the bus stands), fwd, left}
var _bus: Node3D
var _path := PackedVector3Array()          # the bus's way: up the road to the stop, on past it
var _s := 0.0                              # how far along it
var _s_stop := 0.0
var _speed := 0.0
var _t := 0.0
var _dest := Vector2.INF
var _dest_name := ""
var _fare := 0
var _due := 0.0                            # (the minute of the day his bus is due at the stop)
var _cam: Camera3D
var _yaw := 0.0
var _fade: ColorRect
var _rng := RandomNumberGenerator.new()
var _map_t := 0.0
var _test := false
var _w_layer := 0
var _w_mask := 0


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
	_test = "--bustest" in OS.get_cmdline_user_args()


func _lang() -> String:
	return str(city.story.lang) if city and city.story else "en"


func L(en: String, ta: String) -> String:
	return ta if _lang() == "ta" else en


# ---- at the stop ----
## What the stop says to him (city_doors.gd shows it): "" when he isn't at one.
func offer(w: Node3D) -> String:
	if busy:
		return label()
	_scan_t -= get_process_delta_time()
	if _scan_t <= 0.0:
		_scan_t = 0.5
		_shelters = _loaded_shelters()
	var sh := _shelter_near(w.global_position)
	if sh.is_empty():
		_block_phone(false)
		return ""
	var nb := _next_line(sh)
	var no := _refuse()
	if no != "":
		_block_phone(false)
		return L("Bus stop · ", "பஸ் ஸ்டாப் · ") + nb + " · " + no
	var pin = city.map.pin if city.map else null
	if pin == null:
		_block_phone(false)
		return L("Bus stop · %s · M: pin where you're going on the map" % nb, "பஸ் ஸ்டாப் · %s · M: போற இடத்த மேப்ல குறிங்க" % nb)
	_dest = pin
	_dest_name = _place_name(pin)
	_fare = _fare_for(Vector2(w.global_position.x, w.global_position.z).distance_to(pin))
	if Vector2(w.global_position.x, w.global_position.z).distance_to(pin) < 300.0:
		_block_phone(false)
		return L("Bus stop · %s is close enough to walk" % _dest_name, "பஸ் ஸ்டாப் · %s நடந்தே போயிடலாம்" % _dest_name)
	_block_phone(true)
	var due := next_bus(sh)
	var mins := maxi(1, ceili(due - float(city.fines.sim.minute)))
	return L("E: wait for the %s bus to %s (₹%d, in %d min)" % [ampm(due), _dest_name, _fare, mins],
		"E: %s போக %s பஸ்ஸுக்கு காத்திருங்க (₹%d, %d நிமிஷத்துல)" % [_dest_name, ampm(due), _fare, mins])


## The stop's timetable (the user, 2026-12-30: "in the bus stop show the next bus timing"): a town bus every 12
## minutes from 5:30 in the morning till 10 at night, every 30 through the night, each stop on its own minute.
func _headway(m: float) -> float:
	var mm := fmod(m, 1440.0)
	return 12.0 if mm >= 330.0 and mm < 1320.0 else 30.0


func next_bus(sh: Array) -> float:
	var now := float(city.fines.sim.minute)
	var hw := _headway(now)
	var off := float(posmod(int(absf(sh[0].x * 7.0 + sh[0].z * 13.0)), int(hw)))
	var due := ceilf((now - off) / hw) * hw + off
	if due - now < 1.0:
		due += hw
	return due


static func ampm(m: float) -> String:
	var mm := posmod(int(m), 1440)
	var h := mm / 60
	return "%d:%02d %s" % [12 if h % 12 == 0 else h % 12, mm % 60, "AM" if h < 12 else "PM"]


func _next_line(sh: Array) -> String:
	var due := next_bus(sh)
	var mins := maxi(1, ceili(due - float(city.fines.sim.minute)))
	return L("Next bus %s (in %d min)" % [ampm(due), mins], "அடுத்த பஸ் %s (%d நிமிஷத்துல)" % [ampm(due), mins])


## While it's his: what the bottom line says.
func label() -> String:
	match state:
		"waiting", "coming":
			var mins := maxi(0, ceili(_due - float(city.fines.sim.minute)))
			if state == "waiting" and mins > 0:
				return L("Bus at %s (in %d min) · E: give up" % [ampm(_due), mins], "பஸ் %s-க்கு (%d நிமிஷத்துல) · E: வேண்டாம்" % [ampm(_due), mins])
			return L("The bus is coming · E: give up", "பஸ் வருது · E: வேண்டாம்")
		"here":
			return L("E: get on the bus (₹%d)" % _fare, "E: பஸ்ல ஏறுங்க (₹%d)" % _fare)
		"riding":
			return L("On the bus to %s · mouse: look round · E: doze till your stop" % _dest_name,
				"%s போற பஸ்ல · மவுஸ்: சுத்திப் பாருங்க · E: ஸ்டாப் வரை தூங்குங்க" % _dest_name)
	return ""


func press() -> void:
	match state:
		"":
			var w: Node3D = city.walker
			if w == null or offer(w).begins_with("E") == false:
				return
			_stop = _make_stop(_shelter_near(w.global_position), w.global_position)
			if _stop.is_empty():
				city.hud.warn(L("No road by this stop", "இந்த ஸ்டாப் பக்கத்துல ரோடு இல்ல"), 3.0)
				return
			busy = true
			state = "waiting"
			_due = next_bus(_shelter_near(w.global_position))   # (it comes at its time: up the road the last 90 m)
			var real_s: float = (_due - float(city.fines.sim.minute)) / 0.5   # (sim.gd: half a game minute a second)
			_t = maxf(1.0, real_s - float(_stop["s_stop"]) / SPEED) * (0.3 if _test else 1.0)
			print("BUS waiting at (%.0f, %.0f) for %s, fare %d" % [_stop["pos"].x, _stop["pos"].z, _dest_name, _fare])
		"waiting", "coming":
			_cancel()
		"here":
			_board()
		"riding":
			_doze()


## Why not now, in his words: a story ride or an order is the scooter's.
func _refuse() -> String:
	var st = city.story
	if st == null or not ("cur" in st):
		return ""
	var what := str(st.cur.get("do", ""))
	if what == "drive":
		return L("not now: this one's on my scooter", "இப்போ இல்ல: இதுக்கு என் ஸ்கூட்டர் தான்")
	if what == "gigs" and str(st._gig.get("state", "")) != "offer":
		return L("not now: the order's in the scooter's box", "இப்போ இல்ல: ஆர்டர் ஸ்கூட்டர் பெட்டியில இருக்கு")
	return ""


## The phone mustn't take this E too (an order ringing: E would take it and the bus).
func _block_phone(on: bool) -> void:
	if city and city.phone and "e_blocked" in city.phone:
		city.phone.e_blocked = on


func _fare_for(m: float) -> int:
	return clampi(5 + roundi(m * 1.3 / 1000.0 * 1.2), 5, 30)


func _place_name(p: Vector2) -> String:
	var best := ""
	var bd := 600.0
	for pl in city.map.places:
		var d: float = (pl["at"] as Vector2).distance_to(p)
		if d < bd and str(pl.get("kind", "")) != "road":
			bd = d
			best = str(pl["ta"]) if _lang() == "ta" else str(pl["en"])
	if best == "":
		best = city.map._road_name(p) if city.map.has_method("_road_name") else ""
	return best if best != "" else L("the pin", "குறிச்ச இடம்")


func _loaded_shelters() -> Array:
	var out := []
	for k in city.streamer.loaded:
		var n = city.streamer.loaded[k]
		if is_instance_valid(n):
			out.append_array((n as Node3D).get_meta("shelters", []))
	return out


func _shelter_near(p: Vector3) -> Array:
	var best: Array = []
	var bd := NEAR
	for sh in _shelters:
		var d := Vector2(sh[0].x - p.x, sh[0].z - p.z).length()
		if d < bd:
			bd = d
			best = sh
	return best


## The road beside where he stands (a shelter, or the drop): its nearest piece, the way along it that has `side` on
## its left (traffic keeps left), where the bus stands in the lane, and the way up to it and on past it.
func _make_stop(sh: Array, side: Vector3, kinds: Array = ROAD_KINDS) -> Dictionary:
	var at: Vector3 = sh[0] if not sh.is_empty() else side
	var best := {}
	var bd := 30.0 if not sh.is_empty() else 140.0
	for k in city.streamer.loaded:
		var n = city.streamer.loaded[k]
		if not is_instance_valid(n):
			continue
		for r in (n as Node3D).get_meta("roads", []):
			if not str(r["c"]) in kinds:
				continue
			var p: PackedFloat32Array = r["p"]
			var cnt := p.size() / 3
			for i in cnt - 1:
				var a := Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2])
				var b := Vector3(p[i * 3 + 3], p[i * 3 + 4], p[i * 3 + 5])
				var q := Geometry3D.get_closest_point_to_segment(Vector3(at.x, a.y, at.z), a, b)
				var d := Vector2(q.x - at.x, q.z - at.z).length()
				if d < bd:
					bd = d
					best = {"r": r, "i": i, "q": q}
	if best.is_empty():
		return {}
	var r: Dictionary = best["r"]
	var p: PackedFloat32Array = r["p"]
	var i: int = best["i"]
	var a := Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2])
	var b := Vector3(p[i * 3 + 3], p[i * 3 + 4], p[i * 3 + 5])
	var fwd := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	var left := Vector3(fwd.z, 0, -fwd.x)
	var dir := 1
	if left.dot(at - best["q"]) < 0.0 and int(r["o"]) != 1:   # (the stop on the other side: the other way along it)
		dir = -1
		fwd = -fwd
		left = -left
	var lane := Traffic._lane(r)
	if int(r["o"]) == 1 and left.dot(at - best["q"]) < 0.0:   # (one way, the stop on its right: the right kerb)
		lane = -lane
	# the way: back up the road 90 m (where it comes from), the stop, then on past it 300 m
	var pts := _walk(r, i, -dir, best["q"], 90.0, kinds)
	pts.reverse()
	var s_stop := 0.0
	for k2 in range(1, pts.size()):
		s_stop += pts[k2 - 1].distance_to(pts[k2])
	var on := _walk(r, i, dir, best["q"], 300.0, kinds)
	for k2 in range(1, on.size()):
		pts.append(on[k2])
	var path := _offset(pts, lane)
	var stand := _at(path, s_stop)
	var kerb: Vector3 = best["q"] + left * signf(lane) * (float(r["w"]) * 0.5 + 1.3)   # (past the kerb, on the footpath)
	return {"pos": at, "at": stand, "fwd": fwd, "left": left, "lane": lane, "path": path, "s_stop": s_stop, "kerb": kerb}


## Points along road piece r from q (on segment i), going dir (+1 up its points, -1 down), for `need` metres; at
## its end, on along the piece that carries on from there most nearly straight.
func _walk(r: Dictionary, i: int, dir: int, q: Vector3, need: float, kinds: Array = ROAD_KINDS) -> PackedVector3Array:
	var out := PackedVector3Array([q])
	var got := 0.0
	var p: PackedFloat32Array = r["p"]
	var j := i + 1 if dir > 0 else i
	var used := {}
	var hops := 0
	while got < need and hops < 6:
		var cnt := p.size() / 3
		while j >= 0 and j < cnt and got < need:
			var v := Vector3(p[j * 3], p[j * 3 + 1], p[j * 3 + 2])
			got += out[out.size() - 1].distance_to(v)
			out.append(v)
			j += dir
		if got >= need or out.size() < 2:
			break
		used[str(p[0]) + "," + str(p[2])] = true
		var end := out[out.size() - 1]
		var heading := (end - out[out.size() - 2])
		heading.y = 0.0
		heading = heading.normalized()
		var nxt := {}
		var best := -0.5
		for k in city.streamer.loaded:
			var n = city.streamer.loaded[k]
			if not is_instance_valid(n):
				continue
			for r2 in (n as Node3D).get_meta("roads", []):
				if not str(r2["c"]) in kinds:
					continue
				var p2: PackedFloat32Array = r2["p"]
				var c2 := p2.size() / 3
				if c2 < 2 or used.has(str(p2[0]) + "," + str(p2[2])):
					continue
				for flip in [false, true]:
					var e := (c2 - 1) if flip else 0
					var e2 := (c2 - 2) if flip else 1
					if flip and int(r2["o"]) == 1:
						continue                      # (not the wrong way up a one-way)
					var ep := Vector3(p2[e * 3], p2[e * 3 + 1], p2[e * 3 + 2])
					if Vector2(ep.x - end.x, ep.z - end.z).length() > 14.0:
						continue
					var nd := Vector3(p2[e2 * 3] - ep.x, 0, p2[e2 * 3 + 2] - ep.z).normalized()
					var sc := nd.dot(heading)
					if sc > best:
						best = sc
						nxt = {"p": p2, "j": e2, "dir": -1 if flip else 1}
		if nxt.is_empty():
			break
		p = nxt["p"]
		j = nxt["j"]
		dir = nxt["dir"]
		hops += 1
	return out


## The lane: each point moved `lane` m to the left of the way through it.
func _offset(pts: PackedVector3Array, lane: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for k in pts.size():
		var d := pts[mini(k + 1, pts.size() - 1)] - pts[maxi(k - 1, 0)]
		d.y = 0.0
		if d.length() < 0.01:
			d = Vector3.FORWARD
		d = d.normalized()
		out.append(pts[k] + Vector3(d.z, 0, -d.x) * lane + Vector3(0, LIFT, 0))
	return out


func _at(path: PackedVector3Array, s: float) -> Vector3:
	var acc := 0.0
	for k in range(1, path.size()):
		var seg := path[k - 1].distance_to(path[k])
		if acc + seg >= s:
			return path[k - 1].lerp(path[k], (s - acc) / maxf(seg, 0.001))
		acc += seg
	return path[path.size() - 1]


func _length(path: PackedVector3Array) -> float:
	var acc := 0.0
	for k in range(1, path.size()):
		acc += path[k - 1].distance_to(path[k])
	return acc


# ---- the bus ----
func _make_bus(with_cabin: bool) -> Node3D:
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	body.add_to_group("traffic_obstacle")               # (traffic stops behind it, as for a barricade)
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(2.55, 3.2, 10.5)
	cs.shape = bx
	cs.position = Vector3(0, 1.85, 0)
	body.add_child(cs)
	var paint := Fleet.paint_of("bus", "bus", _rng)
	var drawn := Fleet.merged("bus", paint, "bus")
	drawn.name = "Shell"
	body.add_child(drawn)
	if with_cabin:
		_fit_cabin(body)
	add_child(body)
	return body


## Inside: the seats, poles and tube lights (tools/interiors.py "bus"), and its sides: low panels to the window
## sills, pillars between the windows, all a town bus's blue-green; the shell's own faces don't show from inside.
func _fit_cabin(body: Node3D) -> void:
	var cab := (load(CABIN) as PackedScene).instantiate() as Node3D
	cab.name = "Cabin"
	cab.rotation.y = -PI * 0.5                           # (Blender +X nose → +Z)
	cab.position = Vector3(0, 0.05, 0.1)
	body.add_child(cab)
	var side := StandardMaterial3D.new()
	side.albedo_color = Color(0.22, 0.42, 0.42)
	side.roughness = 0.7
	side.cull_mode = BaseMaterial3D.CULL_DISABLED
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.16, 0.18, 0.2)
	dark.roughness = 0.6
	for sx in [-1.0, 1.0]:
		var panel := MeshInstance3D.new()                # (floor to sill)
		var bm := BoxMesh.new()
		bm.size = Vector3(0.05, 0.85, 10.0)
		panel.mesh = bm
		panel.material_override = side
		panel.position = Vector3(sx * 1.2, 1.38, 0)
		body.add_child(panel)
		var top := MeshInstance3D.new()                  # (over the windows, to the roof)
		var tm := BoxMesh.new()
		tm.size = Vector3(0.05, 0.42, 10.0)
		top.mesh = tm
		top.material_override = side
		top.position = Vector3(sx * 1.2, 2.72, 0)
		body.add_child(top)
		for k in 9:                                      # (the pillars between the windows)
			var pl := MeshInstance3D.new()
			var pm := BoxMesh.new()
			pm.size = Vector3(0.07, 0.95, 0.12)
			pl.mesh = pm
			pl.material_override = dark
			pl.position = Vector3(sx * 1.19, 2.03, -4.4 + k * 1.1)
			body.add_child(pl)
	for sz in [-1.0, 1.0]:                               # front and back walls, below the glass
		var wall := MeshInstance3D.new()
		var wm := BoxMesh.new()
		wm.size = Vector3(2.4, 0.85, 0.05)
		wall.mesh = wm
		wall.material_override = side
		wall.position = Vector3(0, 1.38, sz * 5.05)
		body.add_child(wall)
	var lamp := OmniLight3D.new()                        # (the tube lights' glow, at night)
	lamp.light_color = Color(0.92, 0.97, 1.0)
	lamp.light_energy = 0.9
	lamp.omni_range = 7.0
	lamp.position = Vector3(0, 2.6, 0)
	body.add_child(lamp)


func _put(s: float) -> void:
	var p := _at(_path, s)
	var q := _at(_path, s + 3.0)
	var d := q - p
	d.y = 0.0
	if d.length() < 0.05:
		return
	var basis := Basis.looking_at(-d.normalized(), Vector3.UP)
	var t := _bus.global_transform
	t.basis = t.basis.slerp(basis, 0.25) if _s > 0.5 else basis
	t.origin = p
	_bus.global_transform = t


func _process(dt: float) -> void:
	if city == null:
		return
	if _test and state == "" and not has_meta("tested"):
		set_meta("tested", true)
		_run_test.call_deferred()
	_map_t -= dt
	if _map_t <= 0.0 and city.map:                       # (on foot: the stops on his minimap; driving: none)
		_map_t = 1.0
		if city.walker and not busy:
			_shelters = _loaded_shelters()
			var pts := []
			for sh in _shelters:
				pts.append(Vector2(sh[0].x, sh[0].z))
			city.map.bus_stops = pts
		else:
			city.map.bus_stops = []
	match state:
		"waiting":
			_t -= dt
			if _t <= 0.0:
				_bus = _make_bus(true)
				_path = _stop["path"]
				_s_stop = float(_stop["s_stop"])
				_s = 0.0
				_speed = SPEED
				_put(0.0)
				state = "coming"
				print("BUS coming: %.0f m of road to the stop" % _s_stop)
		"coming":
			var left := _s_stop - _s
			_speed = minf(SPEED, sqrt(maxf(2.0 * 1.3 * left, 0.0)) + 0.4)
			_s = minf(_s + _speed * dt, _s_stop)
			_put(_s)
			if _s >= _s_stop - 0.05:
				state = "here"
				_t = 30.0
				city.hud.warn(L("Conductor: Seekiram, ehrunga!", "கண்டக்டர்: சீக்கிரம், ஏறுங்க!"), 2.5)
				print("BUS here")
		"here":
			_t -= dt
			var w: Node3D = city.walker
			if _t <= 0.0 or w == null or Vector2(w.global_position.x - _stop["at"].x, w.global_position.z - _stop["at"].z).length() > 12.0:
				_pull_away_empty()
		"riding":
			_speed = minf(SPEED, _speed + 1.1 * dt)
			_s += _speed * dt
			_put(_s)
			_carry()
			_t += dt
			if _s >= _length(_path) - 8.0 or _t > 40.0:
				_doze()
		"off":
			_speed = minf(SPEED, _speed + 1.0 * dt)
			_s += _speed * dt
			_put(_s)
			_t += dt
			var w2: Node3D = city.walker
			if _t > 14.0 or _s >= _length(_path) - 2.0 or (w2 and w2.global_position.distance_to(_bus.global_position) > 70.0):
				_bus.queue_free()
				_bus = null
				state = ""
				busy = false
	if busy and state in ["waiting", "coming", "here", "riding"]:
		_block_phone(true)


## Him with the bus: where the city streams and the traffic lives round (they follow him, city_test.gd targets).
func _carry() -> void:
	var w: Node3D = city.walker
	if w and _bus:
		w.global_position = _bus.global_position + Vector3.UP * 1.2


func _unhandled_input(e: InputEvent) -> void:
	if state == "riding" and e is InputEventMouseMotion and _cam:
		_yaw = clampf(_yaw - (e as InputEventMouseMotion).relative.x * 0.004, -2.0, 2.0)
		_cam.rotation = Vector3(-0.06, PI + _yaw, 0)    # (the camera looks -Z; the bus's front is +Z)


func _cancel() -> void:
	if _bus:
		_bus.queue_free()
		_bus = null
	state = ""
	busy = false
	_block_phone(false)


func _pull_away_empty() -> void:
	print("BUS left without him")
	state = "off"
	_t = 0.0
	_speed = 0.0
	_s = _s_stop


func _board() -> void:
	var sim = city.fines.sim
	if int(sim.money) < _fare:
		city.hud.warn(L("Not enough for the ticket (₹%d)" % _fare, "டிக்கெட்டுக்கு பணம் போதல (₹%d)" % _fare), 3.0)
		return
	sim.money -= _fare
	city.hud.warn(L("Conductor: %s, ₹%d. (A ticket torn off the pad.)" % [_dest_name, _fare],
		"கண்டக்டர்: %s, ₹%d. (டிக்கெட் கிழிச்சுக் குடுக்கிறார்.)" % [_dest_name, _fare]), 3.5)
	var w := city.walker as Node3D
	_w_layer = (w as CollisionObject3D).collision_layer
	_w_mask = (w as CollisionObject3D).collision_mask
	(w as CollisionObject3D).collision_layer = 0
	(w as CollisionObject3D).collision_mask = 0
	w.deactivate()
	w.visible = false
	w.process_mode = Node.PROCESS_MODE_DISABLED
	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.far = 4000.0
	_cam.position = Vector3(0.62, 2.2, -0.95)           # (a seat on the left, by the window: the kerb side)
	_yaw = 0.55
	var shell := _bus.get_node_or_null("Shell") as Node3D
	if shell:                                            # (inside it: its own walls are the cabin's; the shell's
		for mi in shell.find_children("*", "MeshInstance3D", true, false):   #  faces seen from within hide the windows)
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_cam.rotation = Vector3(-0.06, PI + _yaw, 0)
	_bus.add_child(_cam)
	_cam.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	state = "riding"
	_t = 0.0
	_speed = 0.0
	print("BUS on: fare %d, wallet %d, to %s" % [_fare, int(sim.money), _dest_name])


## Asleep to his stop: dark; the clock on by the ride; him and a bus at the road nearest the pin once it's there;
## light again, him on the footpath, the bus pulling away.
func _doze() -> void:
	if state != "riding":
		return
	state = "dozing"
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.8)
	await tw.finished
	var w := city.walker as Node3D
	var from := Vector2(w.global_position.x, w.global_position.z)
	var trip: float = from.distance_to(_dest) * 1.3
	var mins := trip / AVG / 60.0 + 3.0
	city.fines.sim.minute = fmod(float(city.fines.sim.minute) + mins, 1440.0)
	_bus.queue_free()
	_bus = null
	_cam = null
	w.global_position = Vector3(_dest.x, w.global_position.y, _dest.y)
	var stop := {}
	var waited := 0.0
	while waited < 30.0:                                 # (the tiles there: built, the road under it)
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
		var g: float = city.streamer.height_at(_dest.x, _dest.y)
		if not is_nan(g):
			w.global_position.y = g + 1.2
			stop = _make_stop([], Vector3(_dest.x, g, _dest.y))
			if not stop.is_empty():
				break
	var at: Vector3
	var look: Vector3
	if stop.is_empty():                                  # (no road came: on his feet at the pin)
		var g2: float = city.streamer.height_at(_dest.x, _dest.y)
		at = Vector3(_dest.x, (g2 if not is_nan(g2) else w.global_position.y) + 0.4, _dest.y)
		look = at + Vector3.FORWARD
		print("BUS off: no road by the pin, set down at it")
	else:
		_path = stop["path"]
		_s_stop = float(stop["s_stop"])
		_s = _s_stop
		_bus = _make_bus(false)
		_put(_s)
		var lane_side: Vector3 = stop["left"] * signf(float(stop["lane"]))
		at = stop["kerb"]                                # (out of its door, across onto the footpath)
		var top: float = city.streamer.height_at(at.x, at.z)
		if not is_nan(top) and top < at.y + 1.5:
			at.y = maxf(at.y, top)
		at += Vector3(0, 0.4, 0)
		look = at - lane_side * 3.0 + (stop["fwd"] as Vector3) * 4.0   # (towards the road, the bus going off)
		print("BUS off at (%.0f, %.0f), %.0f m from the pin, %.0f min on the clock" % [at.x, at.z,
			Vector2(at.x, at.z).distance_to(_dest), mins])
	w.process_mode = Node.PROCESS_MODE_INHERIT
	w.visible = true
	(w as CollisionObject3D).collision_layer = _w_layer
	(w as CollisionObject3D).collision_mask = _w_mask
	w.spawn_at(at, look)
	w.activate()
	tw = create_tween()
	tw.tween_property(_fade, "color:a", 0.0, 0.9)
	_block_phone(false)
	if _bus:
		state = "off"
		_t = 0.0
		_speed = 0.0
	else:
		state = ""
		busy = false


# ---- testing ----
## --bustest: on foot, to the nearest shelter of the loaded city, a pin 2 km off; waits, boards, rides, dozes,
## gets off; pictures to build/test_logs/bus/; then quits.
func _run_test() -> void:
	var tree := get_tree()
	var dir := "res://../build/test_logs/bus"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var n := [0]
	var snap := func(tag: String) -> void:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s/bus_%02d_%s.jpg" % [dir, n[0], tag], 0.85)
		n[0] += 1
	await tree.create_timer(14.0).timeout
	if city.walker == null:
		city.toggle_on_foot()
		await tree.create_timer(2.0).timeout
	var w: Node3D = city.walker
	await tree.create_timer(1.5).timeout
	await snap.call("minimap")
	_shelters = _loaded_shelters()
	var best: Array = []
	var bd := INF
	for sh in _shelters:
		var d := w.global_position.distance_to(sh[0])
		if d < bd:
			bd = d
			best = sh
	print("BUS test: %d shelters loaded, nearest %.0f m away" % [_shelters.size(), bd])
	if best.is_empty():
		tree.quit()
		return
	var sp: Vector3 = best[0]
	var face := Vector3(sin(float(best[1])), 0, cos(float(best[1])))
	w.global_position = sp - face * 1.2 + Vector3.UP * 1.0  # (under it, in front of the bench)
	await tree.create_timer(2.0).timeout
	var far := Vector2(sp.x, sp.z) + Vector2(1500, 900)
	city.map.pin = far
	await tree.create_timer(1.0).timeout
	print("BUS test offer: \"%s\"" % offer(w))
	await snap.call("stop")
	press()
	while state in ["waiting", "coming"]:
		await tree.create_timer(0.25).timeout
		if state == "coming" and _s > _s_stop - 30.0 and not has_meta("shot_coming"):
			set_meta("shot_coming", true)
			await snap.call("coming")
	await tree.create_timer(0.5).timeout
	print("BUS test offer at the bus: \"%s\"" % label())
	await snap.call("here")
	press()
	await tree.create_timer(1.0).timeout
	await snap.call("seat")
	await tree.create_timer(5.0).timeout
	await snap.call("riding")
	_yaw = -0.9
	_cam.rotation = Vector3(-0.06, PI + _yaw, 0)
	await tree.create_timer(0.5).timeout
	await snap.call("aisle")
	_yaw = 0.55
	_cam.rotation = Vector3(-0.06, PI + _yaw, 0)
	press()
	while state == "dozing":
		await tree.create_timer(0.25).timeout
	await tree.create_timer(1.5).timeout
	await snap.call("off")
	await tree.create_timer(4.0).timeout
	await snap.call("after")
	print("BUS test done: wallet %d, clock %.0f, state '%s'" % [int(city.fines.sim.money), float(city.fines.sim.minute), state])
	tree.quit()
