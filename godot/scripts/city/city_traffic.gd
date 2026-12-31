extends Node3D
const Prof := preload("res://scripts/drive/prof.gd")
## Traffic in the streamed city: hatchbacks, sedans, taxis, autos, and on the main roads buses and lorries, driving
## the real road pieces of the loaded tiles. Each keeps left in its lane, follows one-ways, picks a way at every
## junction (mostly straight on, sometimes turning, the big roads more likely), slows for turns, stops at red
## signals and keeps its distance from the vehicle ahead and from you. They are solid (you can bump them).
## Vehicles live within ~400 m of you: new ones appear out of sight, far ones are recycled.

const Occupants := preload("res://scripts/drive/occupants.gd")
const Fleet := preload("res://scripts/drive/fleet.gd")
const Streamer := preload("res://scripts/city/city_streamer.gd")
const DRIVE := ["trunk", "primary", "secondary", "tertiary", "unclassified", "residential", "living_street"]
const CRUISE := {"trunk": 15.0, "primary": 13.0, "secondary": 11.5, "tertiary": 10.0, "unclassified": 8.5,
	"residential": 7.5, "living_street": 5.0}
const BIG := {"trunk": 3.0, "primary": 2.5, "secondary": 2.0, "tertiary": 1.5}
const DIMS := {"hatchback": Vector3(1.7, 1.5, 3.9), "sedan": Vector3(1.75, 1.45, 4.4), "taxi": Vector3(1.75, 1.45, 4.4),
	"auto": Vector3(1.4, 1.75, 2.7), "bus": Vector3(2.55, 3.2, 10.5), "lorry": Vector3(2.5, 3.7, 8.0)}   # (the AI-made bus and lorry: tools/heavy/ai_clean.py)
## our own sedans that are longer than the fleet's (tools/cars/build_car.py SPECS): their own boxes
const MODEL_DIMS := {"hatch2": Vector3(1.7, 1.52, 3.95), "zyren_meridian": Vector3(1.8, 1.47, 4.6), "zyren_solenne": Vector3(1.85, 1.45, 4.9),
	"bus_private": Vector3(2.55, 3.3, 11.0), "minitruck": Vector3(1.55, 1.9, 3.8), "tanker": Vector3(2.5, 3.3, 7.8)}
const MASS := {"hatchback": 1050.0, "sedan": 1250.0, "taxi": 1250.0, "auto": 400.0, "bus": 11000.0, "lorry": 9000.0}
const LIFT := 0.09                         # road surface above its centreline points (= streamer RANK + 0.06)
const Dents := preload("res://scripts/drive/dents.gd")
const DamageStages := preload("res://scripts/drive/damage_stages.gd")
## Drivers, each their own way: how fast they like to go (× the road's cruise), how far behind the one ahead they
## keep (seconds), how hard they pull away and brake (× the vehicle's own), whether they go on an amber, and how far
## they look ahead (seconds of travel) for someone crossing or a car coming across a junction.
const DRIVERS := {
	"careful": {"cruise": 0.9, "headway": 2.2, "accel": 0.8, "brake": 0.85, "amber": false, "look": 4.0},
	"normal": {"cruise": 1.0, "headway": 1.6, "accel": 1.0, "brake": 1.0, "amber": true, "look": 3.2},
	"aggressive": {"cruise": 1.18, "headway": 0.9, "accel": 1.35, "brake": 1.3, "amber": true, "look": 2.2},
	"slow": {"cruise": 0.72, "headway": 2.5, "accel": 0.7, "brake": 0.8, "amber": false, "look": 4.0},
	"new": {"cruise": 0.85, "headway": 2.0, "accel": 0.75, "brake": 1.15, "amber": false, "look": 2.6},
	"commercial": {"cruise": 1.05, "headway": 1.3, "accel": 1.0, "brake": 1.0, "amber": true, "look": 3.0}}
const DRIVER_MIX := [["careful", 0.22], ["normal", 0.44], ["aggressive", 0.13], ["slow", 0.12], ["new", 0.09]]
## What each vehicle can do: pulling away, braking (m/s²), and how slow it takes a bend (× the car's): a bus is
## slow away, long to stop, wide and careful round a corner; an auto nips away but brakes and corners gently.
const DYN := {"hatchback": [2.2, 5.5, 1.0], "sedan": [2.3, 5.8, 1.0], "taxi": [2.3, 5.6, 1.0], "auto": [1.6, 3.8, 0.85],
	"bus": [0.9, 3.0, 0.7], "lorry": [0.8, 2.8, 0.72]}
## How many are about by the hour (× the busy count): the morning's school and office rush, a quieter afternoon,
## the evening's rush the busiest, still busy till ten (dinner, the shops, the delivery riders: the user, 2026-12-28,
## "roads are empty" at 9:36 PM), few after midnight.
const BY_HOUR := [0.32, 0.2, 0.14, 0.12, 0.18, 0.35, 0.6, 0.9, 1.1, 1.05, 0.85, 0.75, 0.75, 0.8, 0.75, 0.8, 0.95,
	1.1, 1.15, 1.1, 1.0, 0.9, 0.72, 0.5]
var _lamp_on: StandardMaterial3D           # an indicator lit (amber), a brake lamp lit (red)
var _brake_on: StandardMaterial3D

# Route following constants
const RECALC_COOLDOWN := 10.0              # seconds between A* recalculations

# U-turn constants
const UTURN_MAX_WAIT := 30.0                 # max wait time before aborting
const UTURN_TURNING_RADIUS := {"hatchback": 5.5, "sedan": 5.5, "taxi": 5.5, "auto": 4.0, "bus": 11.0, "lorry": 10.0}

# Route assignment constants
const DESTINATION_REACHED_RADIUS := 20.0   # distance to consider destination reached

# Bus/Taxi/Auto route constants
const BUS_STOP_WAIT_TIME := 10.0            # seconds bus waits at stop
const TAXI_STAND_WAIT_TIME := 15.0          # seconds taxi waits at stand for passenger
const AUTO_STAND_WAIT_TIME := 12.0          # seconds auto waits at stand for passenger
const BUS_ROUTE_MIN_STOPS := 3              # minimum stops for a bus route
const MAX_BUS_ROUTES := 5                   # maximum bus routes in city
const MAX_TAXI_STANDS := 8                  # maximum taxi stands
const MAX_AUTO_STANDS := 10                 # maximum auto stands

# Phase 1.4 — Junction yield and signal coordination constants
const JUNCTION_YIELD_LOOK_AHEAD := 25.0     # metres ahead to check for cross traffic at junctions
const JUNCTION_GAP_TIME := 4.0              # minimum time gap to accept when crossing/turning
const JUNCTION_PRIORITY_WEIGHT := 2.0       # multiplier for BIG road priority at junctions
const SIGNAL_COORDINATION_DISTANCE := 300.0 # distance along corridor for green wave coordination
const SIGNAL_GREEN_WAVE_SPEED := 12.0       # target speed for green wave (m/s)

var crashes: Array = []                    # (testing) [time, kinds, severity, closing m/s]
var _touching := {}                        # "a,b" (instance ids) → the time they last touched: a crash counted once
var _ped_t := 0.0
var _peds: Array = []                      # people on the road now (crossing): [position, way]

@export var count := 44                    # out in the suburbs; more in the centre (BUSY)
var busy := 70                             # vehicles around you in central Coimbatore (graphics.gd "traffic")
## The ring they live in round him: born out to SPAWN_R, gone past KEEP_R (was 400 / 480 m: the same number spread
## over a ring that size left the road he was on empty, the user 2026-12-28; now they're where he can see them).
const SPAWN_R := 300.0
const KEEP_R := 380.0
const CENTRE_R := 4500.0                   # metres from the city origin (Gandhipuram) that count as central
var streamer
var player: Node3D
var vehicles: Array = []
var wet := 0.0                             # how soaked the roads are (city_weather.gd): everyone a little slower
var ends := {}                             # Vector2i (1 m grid) → [[road, at_end(bool)], ...]
var signals: Array = []


# Bus routes: Array of routes, each route is Array of stop positions (Vector3)
var bus_routes: Array = []
# Taxi stands: Array of positions where taxis wait
var taxi_stands: Array = []
# Auto stands: Array of positions where autos wait
var auto_stands: Array = []
# Whether public transport routes have been built

# Route profiling variables (class-level for access across functions)
var _profile_routes := false


## Speed (the CPU's): signals and vehicles kept in a grid of GRID-metre cells, so each one looks only at what's
## near it; and each vehicle thinks (the road's end, the gap ahead, the signals: its target speed) THINK_EVERY
## physics steps, in turn, while its speed and place move on every step.
const GRID := 40.0                         # (≥ the 40 m a driver looks ahead: the 3×3 round him holds all of it)
const THINK_EVERY := 4
const THINK_NEAR := 60.0                    # (within this of him, every vehicle thinks a tick in THINK_EVERY;
const THINK_FAR_EVERY := 6                  #  beyond, a tick in THINK_FAR_EVERY: 100 ms at 60 Hz)
const FAR := 150.0                          # (beyond this from him, a vehicle's body is moved a tick in FAR_EVERY)
const FAR_EVERY := 4
var sig_grid := {}                         # Vector2i → [signal, ...]
var _veh_grid := {}                        # Vector2i → [vehicle, ...] (this step)
var _tick := 0
var _built_seen := -1
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 2026
	if not "--oldspawn" in OS.get_cmdline_user_args():
		Fleet.preload_all()
		Occupants.build_all_later()
	var a := OS.get_cmdline_user_args()
	_profile_routes = "--routestats" in a or "--traffictest" in a or "--uturntest" in a   # (ROUTES lines every 30 s)
	if "--uturntest" in a:
		_uturn_test.call_deferred()
	if "--horntest" in a:
		_horn_test.call_deferred()
	_lamp_on = StandardMaterial3D.new()
	_lamp_on.albedo_color = Color(1.0, 0.55, 0.05)
	_lamp_on.emission_enabled = true
	_lamp_on.emission = Color(1.0, 0.5, 0.02)
	_lamp_on.emission_energy_multiplier = 4.0
	_brake_on = StandardMaterial3D.new()
	_brake_on.albedo_color = Color(0.9, 0.05, 0.03)
	_brake_on.emission_enabled = true
	_brake_on.emission = Color(1.0, 0.04, 0.02)
	_brake_on.emission_energy_multiplier = 3.0


var optimise := true                       # (the far bodies moved less often, lamps set only when they change)
var _ab := {}                              # (testing --trafficab: the cost per tick, optimised and not, in turns)


## Once or twice a frame, not once a physics step (2026-12-04): the physics steps 60 times a second, so at 15 frames
## a second the traffic was worked out four times a frame and only the last was ever drawn (~21 ms of a 60 ms frame,
## 29 vehicles: the audit's PROF). Now the first physics step of each frame moves it by the time since the last, in
## steps of no more than 1/30 s (following and braking stay as close as before), two at most: below 15 frames a second
## the traffic runs a little slow rather than in coarse steps. At 60 frames a second and over, as before.
## --trafficeverytick: every step, as before, to compare.
const STEP_MAX := 1.0 / 30.0
const STEPS_MAX := 2
var _every_tick := "--trafficeverytick" in OS.get_cmdline_user_args()
var _owed := 0.0
var _dt := 1.0 / 60.0                                      # (how long the step being worked out is)
var _frame_seen := -1


var _rw_t := 0.0
var _rw := [0, 0, 0]                          # (testing, --flyramplog) car-checks beside a ramp, inside its walls, worst m


func _physics_process(delta: float) -> void:
	if "--flyramplog" in OS.get_cmdline_user_args():
		_rw_t += delta
		if _rw_t > 0.5:
			_rw_t = 0.0
			var all_r: Array = []
			for k in streamer.loaded:
				for r0 in (streamer.loaded[k] as Node).get_meta("roads", []):
					for pg0 in r0.get("ramps", []):
						if not all_r.has(pg0):
							all_r.append(pg0)
			for v in vehicles:
				if not v.has("pos"):
					continue
				var q := Vector2(v["pos"].x, v["pos"].z)
				if all_r.is_empty() or q.distance_to(all_r[0][0]) > 150.0:
					continue
				_rw[0] += 1
				for pg in all_r:
					var d := INF
					for e in 4:
						d = minf(d, q.distance_to(Geometry2D.get_closest_point_to_segment(q, pg[e], pg[(e + 1) % 4])))
					if Geometry2D.is_point_in_polygon(q, pg) or d < 0.9:
						_rw[1] += 1
						_rw[2] = maxi(_rw[2], 1)
						print("RAMPWALL car in the wall at %.1f,%.1f road %s ramps %s junction %s" % [q.x, q.y, v["road"].get("c", "?"), v["road"].has("ramps"), v["road"].has("lane_o")])
						break
			if Engine.get_physics_frames() % 600 < 30:
				print("RAMPWALL checks %d inside %d" % [_rw[0], _rw[1]])
	if "--turnstat" in OS.get_cmdline_user_args():
		_ts_t += delta
		if _ts_t > 10.0:
			_ts_t = 0.0
			print("TURNSTAT %d car-steps, worst turn in a step %.2f deg, steps turning over 3 deg %d (%.2f%%)" % [_ts_n,
				rad_to_deg(_ts_worst), _ts_snaps, 100.0 * _ts_snaps / maxf(_ts_n, 1)])
			print("STEERSTAT furthest off its place %.2f m, put back on it %d times, over 1.2 m off %.2f%% of %d" % [_st_err, _st_reset, 100.0 * _st_off / maxf(_st_n, 1), _st_n])
			_st_n = 0
			_st_off = 0
			_st_err = 0.0
			_st_reset = 0
			_ts_worst = 0.0
			_ts_n = 0
			_ts_snaps = 0
	_owed += delta
	var fr := Engine.get_process_frames()
	if fr == _frame_seen and not _every_tick:
		return
	_frame_seen = fr
	var _p0 := Time.get_ticks_usec()
	var n := 0
	while _owed > 0.0001 and n < STEPS_MAX:
		var step := minf(_owed, STEP_MAX)
		_owed -= step
		n += 1
		_dt = step
		_physics_process_timed(step)
	_owed = 0.0                                            # (what's left over, below 15 frames a second: let go)
	Prof.add("traffic_phys", _p0)
	if _ab_on:
		_ab_tick(Time.get_ticks_usec() - _p0)
	if _ov_on:
		_overlap_probe(delta)


## (testing) --overlapprobe: how often two of them are drawn in each other (their models' own boxes, flat, overlapping
## by more than 15 cm), every 10 s: "OVERLAP ..." with the worst pairs. (The user, 2026-12-22: "they are getting
## into vehicles".)
var _ov_on := "--overlapprobe" in OS.get_cmdline_user_args()
var _ov_t := 0.0


func _ov_say(v: Dictionary) -> String:
	var r: Dictionary = v["road"]
	var ln: Vector3 = v.get("lane_at", Vector3.ZERO)
	return "%s %d at %.1f,%.1f lane %.1f,%.1f hd %d spd %.1f steer %.2f i %d t %.2f dir %d road %d %s aside %.1f pass %.1f" % [v["kind"], (v["body"] as Object).get_instance_id() % 10000, v["pos"].x, v["pos"].z, ln.x, ln.z,
		roundi(rad_to_deg(atan2(v["fwd"].x, v["fwd"].z))), float(v["speed"]), float(v.get("steer", 0.0)), int(v["i"]), float(v["t"]), int(v["dir"]), hash((r["p"] as PackedFloat32Array).slice(0, 6)) % 10000, r["c"], float(v.get("aside", 0.0)), float(v.get("pass", 0.0))]


var _ov := {"samples": 0, "pairs": 0, "pair_samples": 0, "worst": {}}


## (testing) --leftcartest (with --overlapprobe): at 12 s he gets off and his car is set down in a lane 30 m ahead of a
## moving one, across the lane; then at 40 s again ahead of another. The OVERLAP lines say if they drive into it.
var _lct := 0.0
var _lc_off := "--leftcaroff" in OS.get_cmdline_user_args()   # (testing: as before, his left car not seen)
var _lc_n := 0


func _left_car_stage(delta: float) -> void:
	_lct += delta
	var city = get_parent()
	if _lc_n >= 2 or _lct < 12.0 + 28.0 * _lc_n:
		return
	if _lc_n == 0 and city.walker == null:
		city.toggle_on_foot()
	var best = null
	for v in vehicles:
		if float(v["speed"]) > 5.0 and v["kind"] != "bus" and (v["pos"] as Vector3).distance_to(city.walker.global_position) < 200.0:
			best = v
			break
	if best == null:
		return
	_lc_n += 1
	var f: Vector3 = best["fwd"]
	var at: Vector3 = (best["pos"] as Vector3) + f * 30.0
	var c: RigidBody3D = city.car
	c.freeze = true
	c.global_transform = Transform3D(Basis.looking_at(Vector3(f.z, 0, -f.x), Vector3.UP), at + Vector3.UP * 0.4)
	city.walker.global_position = at + Vector3(f.z, 0, -f.x) * 6.0 + Vector3.UP * 0.5
	print("LEFTCAR set down ahead of a %s at %.0f km/h, %s" % [best["kind"], float(best["speed"]) * 3.6, str(at.snapped(Vector3.ONE * 0.1))])


func _overlap_probe(delta: float) -> void:
	_ov_t += delta
	_ov["samples"] += 1
	for v in vehicles:
		for o in _near(_veh_grid, v["pos"]):
			if o == v or (o["body"] as Object).get_instance_id() < (v["body"] as Object).get_instance_id():
				continue
			_ov["pairs"] += 1
			var keep := [v["half"], v["w"], o["half"], o["w"]]
			var vb: Vector2 = (v["body"] as Node3D).get_meta("vis", Vector2(v["half"], v["w"]))
			var ob: Vector2 = (o["body"] as Node3D).get_meta("vis", Vector2(o["half"], o["w"]))
			v["half"] = vb.x - 0.15
			v["w"] = vb.y - 0.08
			o["half"] = ob.x - 0.15
			o["w"] = ob.y - 0.08
			var hit := _overlap(v, o) != Vector3.ZERO
			v["half"] = keep[0]
			v["w"] = keep[1]
			o["half"] = keep[2]
			o["w"] = keep[3]
			if hit:
				_ov["pair_samples"] += 1
				if _tick % 60 == 0 and _ov.has("samples"):
					print("OVPAIR %s | %s" % [_ov_say(v), _ov_say(o)])
				var k := "%s-%s %s" % [(v["body"] as Node).get_meta("model", v["kind"]), (o["body"] as Node).get_meta("model", o["kind"]),
					"stunned" if float(v["stunned"]) > 0.0 or float(o["stunned"]) > 0.0 else ("same-way" if (v["fwd"] as Vector3).dot(o["fwd"]) > 0.7 else "across")]
				_ov["worst"][k] = int(_ov["worst"].get(k, 0)) + 1
	if streamer and streamer.parked_body and _tick % 10 == 0:   # (moving ones inside a parked one: its box, a little in)
		if _pk_q == null:
			_pk_q = PhysicsShapeQueryParameters3D.new()
			_pk_q.shape = _pk_box
		var space := get_world_3d().direct_space_state
		for v in vehicles:
			var vb: Vector2 = (v["body"] as Node3D).get_meta("vis", Vector2(v["half"], v["w"]))
			_pk_box.size = Vector3(maxf(vb.y * 2.0 - 0.4, 0.3), 0.8, maxf(vb.x * 2.0 - 0.5, 0.3))
			_pk_q.transform = Transform3D(Basis.looking_at(-(v["fwd"] as Vector3), Vector3.UP), (v["body"] as Node3D).global_position + Vector3.UP * 1.0)
			_ov["pk_checks"] = int(_ov.get("pk_checks", 0)) + 1
			for h in space.intersect_shape(_pk_q, 4):
				if h.get("collider") == streamer.parked_body:
					_ov["pk_in"] = int(_ov.get("pk_in", 0)) + 1
					if int(_ov["pk_in"]) % 8 == 1:
						print("PKIN %s parkgap %.1f held %.1f pass %.1f wroad %.1f" % [_ov_say(v), float(v.get("park_gap", INF)), float(v.get("held", 0.0)), float(v.get("pass", 0.0)), float(v["road"]["w"])])
					break
	var lc := _left_car(false)                              # (his own vehicle where he left it)
	if lc:
		var lf := -lc.global_basis.z
		lf.y = 0.0
		var me_d := {"pos": lc.global_position, "fwd": lf.normalized(), "half": _mine_half(lc) - 0.1, "w": (0.4 if lc.get("two_wheeler") == true else 0.85)}
		for v in _near(_veh_grid, lc.global_position):
			var keep := [v["half"], v["w"]]
			var vb: Vector2 = (v["body"] as Node3D).get_meta("vis", Vector2(v["half"], v["w"]))
			v["half"] = vb.x - 0.15
			v["w"] = vb.y - 0.08
			_ov["lc_min"] = minf(float(_ov.get("lc_min", INF)), Vector2((v["pos"] as Vector3).x - lc.global_position.x, (v["pos"] as Vector3).z - lc.global_position.z).length())
			if _overlap(v, me_d) != Vector3.ZERO:
				_ov["pair_samples"] += 1
				var k := "%s-HIS %s" % [(v["body"] as Node).get_meta("model", v["kind"]), "left"]
				_ov["worst"][k] = int(_ov["worst"].get(k, 0)) + 1
			v["half"] = keep[0]
			v["w"] = keep[1]
	if "--leftcartest" in OS.get_cmdline_user_args():
		_left_car_stage(delta)
	if _ov_t >= 10.0:
		_ov_t = 0.0
		var w: Array = _ov["worst"].keys()
		w.sort_custom(func(x, y): return _ov["worst"][x] > _ov["worst"][y])
		var top := []
		for k in w.slice(0, 6):
			top.append("%s ×%d" % [k, _ov["worst"][k]])
		print("OVERLAP %d vehicles, %d ticks: %.2f pairs overlapping per tick; nearest to his left car %.1f m; in a parked one %d of %d; %s" % [vehicles.size(), _ov["samples"],
			float(_ov["pair_samples"]) / maxf(_ov["samples"], 1), float(_ov.get("lc_min", INF)), int(_ov.get("pk_in", 0)), int(_ov.get("pk_checks", 0)), ", ".join(top)])
		_ov = {"samples": 0, "pairs": 0, "pair_samples": 0, "worst": {}}


var _ab_on := "--trafficab" in OS.get_cmdline_user_args()


## (testing) --trafficab: every 10 s the optimisation switched over; the script's own time per physics tick for each,
## and how many vehicles, printed ("TRAFFICAB ..."), after the first 40 s.
func _ab_tick(us: int) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	if t < 40.0:
		return
	var mode := "on" if optimise else "off"
	var a: Dictionary = _ab.get(mode, {"us": 0, "n": 0, "veh": 0})
	a["us"] = int(a["us"]) + us
	a["n"] = int(a["n"]) + 1
	a["veh"] = int(a["veh"]) + vehicles.size()
	if Engine.get_frames_drawn() != int(_ab.get("frame_n", 0)):        # (a frame's time, once a frame)
		_ab["frame_n"] = Engine.get_frames_drawn()
		a["frame"] = float(a.get("frame", 0.0)) + 1000.0 / maxf(Engine.get_frames_per_second(), 1.0)
		a["fn"] = int(a.get("fn", 0)) + 1
		a["dr"] = float(a.get("dr", 0.0)) + Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	_ab[mode] = a
	if int(t / 10.0) != int(_ab.get("slot", -1)):
		_ab["slot"] = int(t / 10.0)
		optimise = not optimise
		for v2 in vehicles:                                   # (merged models with the optimisation, the parts without)
			var bd: Node = v2["body"]
			for c in bd.get_children():
				if c is Node3D and c.get_child_count() > 0 and not (c is CollisionShape3D):
					(c as Node3D).visible = (String(c.name) == "Unmerged") != optimise
		_ab["draws_" + ("on" if not optimise else "off")] = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		for m in ["on", "off"]:
			if _ab.has(m):
				var b: Dictionary = _ab[m]
				print("TRAFFICAB %-3s %.3f ms a tick over %d ticks, %.1f vehicles, frame %.1f ms, draws %d" % [m, float(b["us"]) / 1000.0 / maxi(int(b["n"]), 1), int(b["n"]),
					float(b["veh"]) / maxi(int(b["n"]), 1), float(b.get("frame", 0.0)) / maxi(int(b.get("fn", 0)), 1), int(float(b.get("dr", 0.0)) / maxi(int(b.get("fn", 0)), 1))])


func _physics_process_timed(delta: float) -> void:
	if streamer == null or player == null:
		return
	_poll_graph()                                          # (a new graph from the worker: swapped in)
	if streamer.stats["built"] + streamer.stats["unloaded"] != _built_seen:
		_built_seen = streamer.stats["built"] + streamer.stats["unloaded"]
		var _i0 := Time.get_ticks_usec()
		_index()
		var ims := (Time.get_ticks_usec() - _i0) / 1000.0
		stats["index_ms_max"] = maxf(float(stats.get("index_ms_max", 0.0)), snappedf(ims, 0.1))
		Prof.add("tr_index", _i0)
	var me := player.global_position
	var _q := Time.get_ticks_usec()
	for v in vehicles.duplicate():
		if v["pos"].distance_to(me) > KEEP_R or not is_instance_valid(v["road_node"]):
			_remove(v)
	var want := count
	var cd := Vector2(me.x, me.z).length()
	if cd < CENTRE_R:
		want = int(lerpf(float(busy), float(count), smoothstep(CENTRE_R * 0.5, CENTRE_R, cd)))
	want = maxi(4, int(round(want * _hour_k())))
	# (two built a step at most, each a model, ~2-3 ms; but many tries: a road end picked from the whole loaded
	#  city is mostly out of the ring round him, and with two tries the main road beside him stayed empty —
	#  the user, 2026-12-20)
	var tries := 0
	var made := 0
	while vehicles.size() < want and made < 2 and tries < 24:
		tries += 1
		if _spawn(me):
			made += 1
	Prof.add("tr_spawn", _q)
	_q = Time.get_ticks_usec()
	_tick += 1
	_veh_grid.clear()
	for v in vehicles:
		var c := _cell(v["pos"])
		if not _veh_grid.has(c):
			_veh_grid[c] = []
		_veh_grid[c].append(v)
	_ped_t -= delta
	if _ped_t <= 0.0:                                       # (who's on the road on foot, a few times a second)
		_ped_t = 0.25
		_gather_peds()
	Prof.add("tr_grid_peds", _q)
	_q = Time.get_ticks_usec()
	_make_way_scan(delta)
	for i in vehicles.size():
		var vi: Dictionary = vehicles[i]
		vi["far"] = (vi["pos"] as Vector3).distance_to(me) > FAR
		vi["slot"] = i
		var _d0 := Time.get_ticks_usec()
		var every := THINK_EVERY
		if optimise and (vi["pos"] as Vector3).distance_to(me) > THINK_NEAR:
			every = THINK_FAR_EVERY                          # (out past 60 m: a decision every 100 ms, not 67)
		var th: bool = (i + _tick) % every == 0 or not vi.has("target")
		var dt := delta
		if optimise and bool(vi["far"]):                     # (far off: moved every other tick, twice the step; its
			if (i + _tick) % 2 != 0 and not th:              #  thinking as often as anyone's)
				continue
			dt = delta * 2.0
		vi["every"] = float(every) * delta / dt          # (ticks between decisions, in this call's own steps)
		_drive(vi, dt, me, th)
		Prof.add("tr_think" if th else "tr_move", _d0)
	Prof.add("tr_drive", _q)
	_q = Time.get_ticks_usec()
	_collide(delta)
	Prof.add("tr_collide", _q)
	if _profile_routes:
		_route_stats(delta)
	_q = Time.get_ticks_usec()
	for v in vehicles:
		if (v["pos"] as Vector3).distance_to(me) < 200.0:   # (lamps only where they can be seen)
			_lamps(v, delta)
	Prof.add("tr_lamps", _q)


## The hour's share of the busy count (BY_HOUR), from the city's clock; 1 without one.
func _hour_k() -> float:
	var city = get_parent()
	if city == null or not ("fines" in city) or city.fines == null:
		return 1.0
	var h: float = fposmod(float(city.fines.sim.minute) / 60.0, 24.0)
	var a := int(h)
	return lerpf(float(BY_HOUR[a]), float(BY_HOUR[(a + 1) % 24]), h - a)


## People on foot on the road now: the walkers crossing (city_walkers.gd "cross"), the citizens off the footpath.
func _gather_peds() -> void:
	_peds.clear()
	var city = get_parent()
	var w = city.get_node_or_null("Walkers") if city else null
	if w and "people" in w:
		for q in w.people:
			if q["state"] == "cross" and (q["node"] as Node3D).visible:
				_peds.append((q["node"] as Node3D).global_position)


static func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / GRID), floori(p.z / GRID))


## What's in the 3×3 cells round a place (a grid of vehicles or signals).
static func _near(grid: Dictionary, p: Vector3) -> Array:
	var c := _cell(p)
	var out: Array = []
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var k := Vector2i(c.x + dx, c.y + dz)
			if grid.has(k):
				out.append_array(grid[k])
	return out


func _index() -> void:
	var _ti0 := Time.get_ticks_usec()
	signals.clear()
	var base: Array = []
	for k in streamer.loaded:
		var node: Node3D = streamer.loaded[k]
		for r in node.get_meta("roads", []):
			if not r["c"] in DRIVE or r.get("fly", false):
				continue
			var p: PackedFloat32Array = r["p"]
			if p.size() < 6:
				continue
			r["node"] = node
			base.append(r)
		signals.append_array(node.get_meta("signals", []))
	sig_grid.clear()
	for sg in signals:
		var c := _cell(sg[0])
		if not sig_grid.has(c):
			sig_grid[c] = []
		sig_grid[c].append(sg)

	_request_graph(base)                                   # (the pieces cut at T-junctions, their ends, the route
	                                                       #  planner's graph and the junctions: on a worker)
	if "--indexdebug" in OS.get_cmdline_user_args():
		print("INDEXDEBUG main thread %.2f ms; %d ends" % [(Time.get_ticks_usec() - _ti0) / 1000.0, ends.size()])


## T-junctions (2026-12-03): where a side street meets a road that goes on past it, the city has the side street's
## piece end beside the middle of the other piece, not at an end of it, so joining ends alone (the junctions above)
## left the side street a dead end: cars drove up to the main road and turned round in front of it. Each piece with
## another's end within TEE of its middle (not near its own ends) is cut there into pieces of its own, a point put in
## where the end meets it: the cut is then an ordinary junction, the side street's end joined to it. Kept on the tile's
## piece (the same pieces each time, while the cuts don't change) so vehicles on them keep their place. On the graph's
## worker (it reads the pieces, writes nothing to them: _apply_graph keeps the cuts).
const TEE := 7.0                               # (a side street's end at most this far from the road it meets)
const TEE_MARGIN := 5.0                        # (not within this of the road's own ends: those join as they are)


static func _split_at_tees(base: Array) -> Array:
	if "--notee" in OS.get_cmdline_user_args():             # (testing: as before, to compare)
		return [base, {}]
	var seg_grid := {}                                      # cell → [[road index, segment], ...]
	for bi in base.size():
		var p: PackedFloat32Array = base[bi]["p"]
		for k in p.size() / 3 - 1:
			var a := _pt(p, k)
			var b := _pt(p, k + 1)
			var c0 := Vector2i(floori((minf(a.x, b.x) - TEE) / GRID), floori((minf(a.z, b.z) - TEE) / GRID))
			var c1 := Vector2i(floori((maxf(a.x, b.x) + TEE) / GRID), floori((maxf(a.z, b.z) + TEE) / GRID))
			for cx in range(c0.x, c1.x + 1):
				for cz in range(c0.y, c1.y + 1):
					var key := Vector2i(cx, cz)
					if not seg_grid.has(key):
						seg_grid[key] = []
					seg_grid[key].append([bi, k])
	var cuts := {}                                          # road index → [[distance along it, point], ...]
	for bi in base.size():
		var p: PackedFloat32Array = base[bi]["p"]
		var n := p.size() / 3
		for at_end in [false, true]:
			var e := _pt(p, n - 1 if at_end else 0)
			var best := TEE
			var hit: Array = []
			for sk in seg_grid.get(Vector2i(floori(e.x / GRID), floori(e.z / GRID)), []):
				if sk[0] == bi:
					continue
				var p2: PackedFloat32Array = base[sk[0]]["p"]
				var a := _pt(p2, sk[1])
				var b := _pt(p2, sk[1] + 1)
				var ab := Vector2(b.x - a.x, b.z - a.z)
				var t := clampf(Vector2(e.x - a.x, e.z - a.z).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
				var q := a.lerp(b, t)
				var d := Vector2(e.x - q.x, e.z - q.z).length()
				if d < best:
					best = d
					hit = [sk[0], sk[1], t, q]
			if hit.is_empty():
				continue
			var p2: PackedFloat32Array = base[hit[0]]["p"]
			var along := 0.0
			var total := 0.0
			for k in p2.size() / 3 - 1:
				var sl := _pt(p2, k).distance_to(_pt(p2, k + 1))
				if k < int(hit[1]):
					along += sl
				elif k == int(hit[1]):
					along += sl * float(hit[2])
				total += sl
			if along < TEE_MARGIN or total - along < TEE_MARGIN:
				continue                                        # (near its end: an ordinary junction already)
			if not cuts.has(hit[0]):
				cuts[hit[0]] = []
			cuts[hit[0]].append([along, hit[1], hit[2], hit[3]])
	var out: Array = []
	var split := {}                                         # road index → [its cuts, its pieces]
	for bi in base.size():
		var r: Dictionary = base[bi]
		if not cuts.has(bi):
			out.append(r)
			continue
		var cl: Array = cuts[bi]
		cl.sort_custom(func(x, y): return float(x[0]) < float(y[0]))
		var keep: Array = []
		for c in cl:                                            # (two ends at one place: one cut)
			if keep.is_empty() or float(c[0]) - float(keep[keep.size() - 1][0]) > 3.0:
				keep.append(c)
		var sig := ""
		for c in keep:
			sig += "%d:%.2f;" % [int(c[1]), float(c[2])]
		if r.get("_split_key", "") == sig:
			out.append_array(r["_split"])
			split[bi] = [sig, r["_split"]]
			continue
		var p: PackedFloat32Array = r["p"]
		var n := p.size() / 3
		var pts: Array = [_pt(p, 0)]                            # (its points with the cuts put in; where each cut is)
		var at: Array = []
		var ci := 0
		for k in n - 1:
			while ci < keep.size() and int(keep[ci][1]) == k:
				var q: Vector3 = keep[ci][3]
				if (pts[pts.size() - 1] as Vector3).distance_to(q) <= 0.3:
					at.append(pts.size() - 1)
				else:
					pts.append(q)
					at.append(pts.size() - 1)
				ci += 1
			var nx := _pt(p, k + 1)
			if (pts[pts.size() - 1] as Vector3).distance_to(nx) > 0.3 or k == n - 2:
				if (pts[pts.size() - 1] as Vector3).distance_to(nx) <= 0.3:
					pts[pts.size() - 1] = nx                     # (a cut right on its last point: the point itself)
				else:
					pts.append(nx)
		var bounds: Array = [0]
		for i in at:
			if i > int(bounds[bounds.size() - 1]) and i < pts.size() - 1:
				bounds.append(i)
		bounds.append(pts.size() - 1)
		var parts: Array = []
		for j in bounds.size() - 1:
			var pp := PackedFloat32Array()
			for i in range(int(bounds[j]), int(bounds[j + 1]) + 1):
				var v3: Vector3 = pts[i]
				pp.append_array(PackedFloat32Array([v3.x, v3.y, v3.z]))
			parts.append(pp)
		if parts.size() < 2:
			out.append(r)
			continue
		var pieces: Array = []
		for pp in parts:
			var piece := r.duplicate()
			for key in ["_rid", "_n0", "_n1", "_split", "_split_key"]:
				piece.erase(key)
			piece["p"] = pp
			piece["tee_of"] = r.get("_rid", -1)
			pieces.append(piece)
		split[bi] = [sig, pieces]
		out.append_array(pieces)
	return [out, split]


## Build bus routes, taxi stands, and auto stands from city layout
func _build_transport_routes() -> void:
	bus_routes.clear()
	taxi_stands.clear()
	auto_stands.clear()
	
	if streamer == null:
		return
	
	# Collect all shelters (bus stops) with their positions and road info
	var all_shelters: Array = []
	for k in streamer.loaded:
		var node: Node3D = streamer.loaded[k]
		if not is_instance_valid(node):
			continue
		for sh in node.get_meta('shelters', []):
			if sh.size() >= 1:
				var pos: Vector3 = Vector3(sh[0].x, sh[0].y, sh[0].z)
				var yaw: float = float(sh[1])
				all_shelters.append({'pos': pos, 'yaw': yaw, 'node': node})
	
	# Build bus routes: group nearby shelters into routes
	if all_shelters.size() >= BUS_ROUTE_MIN_STOPS:
		_build_bus_routes(all_shelters)
	
	# Build taxi stands: pick strategic locations (near shelters, major junctions)
	_build_taxi_stands(all_shelters)
	
	# Build auto stands: pick locations near markets, stations
	_build_auto_stands(all_shelters)
	
	if _profile_routes:
		print('TRANSPORT: Built %d bus routes, %d taxi stands, %d auto stands' % [bus_routes.size(), taxi_stands.size(), auto_stands.size()])


func _build_bus_routes(shelters: Array) -> void:
	# Simple greedy clustering: start from a shelter, find nearest unvisited, repeat
	var unvisited: Array = shelters.duplicate()
	var routes_created := 0
	
	while unvisited.size() >= BUS_ROUTE_MIN_STOPS and routes_created < MAX_BUS_ROUTES:
		var route: Array = []
		var current: Dictionary = unvisited[0]
		route.append(current)
		unvisited.remove_at(0)
		
		# Add nearest shelters to this route
		while unvisited.size() > 0 and route.size() < 8:  # Max 8 stops per route
			var best_idx := -1
			var best_dist := INF
			for i in unvisited.size():
				var d: float = current['pos'].distance_to(unvisited[i]['pos'])
				if d < best_dist:
					best_dist = d
					best_idx = i
			if best_idx >= 0 and best_dist < 2000.0:  # Max 2km between stops
				current = unvisited[best_idx]
				route.append(current)
				unvisited.remove_at(best_idx)
			else:
				break
		
		if route.size() >= BUS_ROUTE_MIN_STOPS:
			# Convert to positions only for pathfinding
			var route_positions: Array = []
			for stop in route:
				route_positions.append(stop['pos'])
			bus_routes.append(route_positions)
			routes_created += 1


func _build_taxi_stands(shelters: Array) -> void:
	# Place taxi stands near shelters and major road junctions
	var candidate_positions: Array = []
	
	# Add shelter positions as candidates
	for sh in shelters:
		candidate_positions.append(sh['pos'])
	
	# Add the city's junctions (three or more ways out) as candidates
	for id in _gpos.size():
		if (_gout[id] as Array).size() >= 3:
			candidate_positions.append(_gpos[id])
	
	# Select diverse positions for taxi stands
	var selected: Array = []
	for pos in candidate_positions:
		if selected.size() >= MAX_TAXI_STANDS:
			break
		var too_close := false
		for existing in selected:
			if pos.distance_to(existing) < 250.0:  # Min 250 m between stands (within the loaded tiles)
				too_close = true
				break
		if not too_close:
			selected.append(pos)
	
	taxi_stands = selected


func _build_auto_stands(shelters: Array) -> void:
	# Place auto stands near markets, stalls, and residential areas
	var candidate_positions: Array = []
	
	# Add shelter positions
	for sh in shelters:
		candidate_positions.append(sh['pos'])
	
	# Add activity spots (stalls, markets)
	for k in streamer.loaded:
		var node: Node3D = streamer.loaded[k]
		if not is_instance_valid(node):
			continue
		for sp in node.get_meta('spots', []):
			if sp.size() >= 2:
				candidate_positions.append(Vector3(sp[1].x, sp[1].y, sp[1].z))
		# (building records are [outline, centre (Vector2), floors, ...], not positions: the stalls and shelters will do)
	
	# Select diverse positions for auto stands
	var selected: Array = []
	for pos in candidate_positions:
		if selected.size() >= MAX_AUTO_STANDS:
			break
		var too_close := false
		for existing in selected:
			if pos.distance_to(existing) < 200.0:  # Min 200 m between stands
				too_close = true
				break
		if not too_close:
			selected.append(pos)
	
	auto_stands = selected


static func _pt(p: PackedFloat32Array, i: int) -> Vector3:
	return Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2])


var _end_keys: Array = []
var _old_spawn := "--oldspawn" in OS.get_cmdline_user_args()
func _spawn(me: Vector3) -> bool:
	if ends.is_empty():
		return false
	if _end_keys.is_empty():                     # (the keys listed once, not each try: the city's ends are many)
		_end_keys = ends.keys()
	var e: Array = ends[_end_keys[_rng.randi() % _end_keys.size()]]
	var pick: Array = e[_rng.randi() % e.size()]
	var r: Dictionary = pick[0]
	var p: PackedFloat32Array = r["p"]
	var n := p.size() / 3
	var dir := 1 if not pick[1] else -1
	if int(r["o"]) == 1 and dir < 0:
		dir = 1
	var i0 := 0 if dir > 0 else n - 1
	var at := _pt(p, i0)
	for o in _near(_veh_grid, at):                          # (never on top of one already there: one waiting at the end)
		if (o["pos"] as Vector3).distance_to(at) < 10.0:
			return false
	var d := at.distance_to(me)
	var behind := (at - me).dot(player.call("forward") if player.has_method("forward") else Vector3.ZERO) < 0.0
	if d > SPAWN_R or d < (50.0 if behind else 140.0):
		return false
	var central := Vector2(me.x, me.z).length() < CENTRE_R
	if not r["c"] in ["trunk", "primary", "secondary", "tertiary"] and _rng.randf() < (0.7 if central else 0.85):   # (most on the main roads)
		return false                                                  # most traffic is on the bigger roads
	var big: bool = r["c"] in ["trunk", "primary", "secondary"]
	var roll := _rng.randf()
	var kind := "hatchback" if roll < 0.32 else ("sedan" if roll < 0.55 else ("auto" if roll < 0.75 else ("taxi" if roll < 0.85 else "car")))
	if big and roll > 0.85:
		kind = "bus" if _rng.randf() < 0.5 else "lorry"
	var mname := Fleet.pick(kind, _rng)                      # (drawn as: the plain fleet's, or one of our own sedans)
	if kind == "car":
		kind = "sedan" if mname != "" else "hatchback"
	if not Fleet.has(kind):
		return false
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	var dims: Vector3 = MODEL_DIMS.get(mname, DIMS[kind])
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = dims
	cs.shape = bx
	cs.position = Vector3(0, dims.y * 0.5 + 0.25, 0)
	body.add_child(cs)
	var lamps := {}
	var paint := Fleet.paint_of(kind, mname, _rng)
	if not Fleet.is_merged(kind, paint, mname) and not _old_spawn:
		# (a model in a paint not built yet is a whole merge, 100-300 ms in a frame: built on a worker thread now,
		#  and till it's ready, one of the paints already built for it, or another try; the user 2026-12-30, the
		#  frame's hitches. --oldspawn: built there and then, as before)
		Fleet.build_later(kind, paint, mname)
		var have := Fleet.merged_paints(kind, mname)
		if have.is_empty():
			return false
		paint = have[_rng.randi() % have.size()]
	var _s0 := Time.get_ticks_usec()
	var drawn := Fleet.merged(kind, paint, mname)             # (parts merged by material: fewer draws)
	Prof.add("sp_model", _s0)
	body.add_child(drawn)
	var wheels: Array = drawn.get_meta("wheels", [])          # [node, where its axle is, radius, steers]: on the road
	for w in wheels:                                          #  themselves, the body leaning over them (_sway)
		(w[0] as Node3D).reparent(body, false)
	if _ab_on:                                                # (testing: the unmerged model too, shown in turns)
		var un := Fleet.model(kind, paint, mname)
		un.name = "Unmerged"
		un.visible = false
		body.add_child(un)
	body.set_meta("model", mname if mname != "" else kind)  # (what it's drawn as: --traffictest counts them)
	var vis := AABB()                                         # (the model's own size, flat: half its length, half its
	for mi in body.find_children("*", "MeshInstance3D", true, false):   #  width; --overlapprobe)
		var m3 := mi as MeshInstance3D
		if m3.mesh and m3.visible:
			var xf := Transform3D()
			var cur: Node = m3
			while cur and cur != body:
				if cur is Node3D:
					xf = (cur as Node3D).transform * xf
				cur = cur.get_parent()
			var bb: AABB = xf * m3.mesh.get_aabb()
			vis = bb if vis.size == Vector3.ZERO else vis.merge(bb)
	body.set_meta("vis", Vector2(maxf(absf(vis.position.z), absf(vis.end.z)), maxf(absf(vis.position.x), absf(vis.end.x))))
	_find_lamps(body, lamps)
	_s0 = Time.get_ticks_usec()
	Occupants.seat(drawn, mname if mname != "" else String(Fleet.MODEL[kind]), _rng)   # (who's in it; they lean with it)
	Prof.add("sp_people", _s0)
	_s0 = Time.get_ticks_usec()
	add_child(body)
	Prof.add("sp_add", _s0)
	var driver := "commercial" if kind in ["bus", "lorry", "taxi"] or (kind == "auto" and _rng.randf() < 0.6) else _pick_driver()
	
	# Determine route type based on vehicle kind
	var route_type := "none"
	var route_data := {}
	if kind == "bus" and bus_routes.size() > 0:
		route_type = "bus"
		var route_idx := _rng.randi() % bus_routes.size()
		route_data = {"route_idx": route_idx, "stop_idx": 0, "wait_time": 0.0}
	elif kind == "taxi" and taxi_stands.size() > 0:
		route_type = "taxi"
		var stand_idx := _rng.randi() % taxi_stands.size()
		route_data = {"stand_idx": stand_idx, "state": "waiting", "wait_time": 0.0}
	elif kind == "auto" and auto_stands.size() > 0:
		route_type = "auto"
		var stand_idx := _rng.randi() % auto_stands.size()
		route_data = {"stand_idx": stand_idx, "state": "waiting", "wait_time": 0.0}
	
	var v := {"body": body, "kind": kind, "road": r, "road_node": r["node"], "dir": dir, "i": i0, "t": 0.0,
		"speed": float(CRUISE.get(r["c"], 8.0)) * 0.6, "half": dims.z * 0.5, "w": dims.x * 0.5, "pos": at, "fwd": Vector3.FORWARD,
		"wait": 0.0, "off": Vector3.ZERO, "yaw": 0.0, "push": Vector3.ZERO, "spin": 0.0, "stunned": 0.0, "dents": {},
		"driver": driver, "d": DRIVERS[driver], "pass": 0.0, "held": 0.0, "lamps": lamps, "blink": 0.0,
		"route_type": route_type, "route_data": route_data, "wheels": wheels, "wb": _wheelbase(wheels, dims.z)}
	vehicles.append(v)
	_s0 = Time.get_ticks_usec()
	_place(v)
	Prof.add("sp_place", _s0)
	_s0 = Time.get_ticks_usec()
	_assign_destination(v)
	Prof.add("sp_route", _s0)
	return true


## A vehicle's lamps, by its parts' names: indicators left and right ("turn_l", "indicator_l"...), brake lamps.
## (The plain fleet's models have none yet: their lamps light when they do.)
func _find_lamps(root: Node, lamps: Dictionary) -> void:
	lamps["l"] = []
	lamps["r"] = []
	lamps["brake"] = []
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var gi := mi as MeshInstance3D
		var nm := String(gi.name).to_lower() + "|" + String(gi.get_parent().name).to_lower()
		if nm.contains("turn_l") or nm.contains("indicator_l"):
			lamps["l"].append(gi)
		elif nm.contains("turn_r") or nm.contains("indicator_r"):
			lamps["r"].append(gi)
		elif nm.contains("light_break") or nm.contains("brake"):
			lamps["brake"].append(gi)
	if (lamps["l"] as Array).is_empty() and (lamps["r"] as Array).is_empty() and (lamps["brake"] as Array).is_empty():
		lamps.clear()


## Its lamps: the indicator on the way it's about to turn (or pulling out round a stopped one), blinking; the brake
## lamps lit while it slows or stands.
func _lamps(v: Dictionary, delta: float) -> void:
	var lm: Dictionary = v.get("lamps", {})
	if lm.is_empty():
		return
	var turn := float(v.get("turn", 0.0))
	if float(v.get("pass", 0.0)) > 0.2 and float(v.get("pass", 0.0)) < 2.8:
		turn = -1.0                                           # (out to the right, round it)
	v["blink"] = fposmod(float(v["blink"]) + delta, 0.7)
	var on := float(v["blink"]) < 0.35
	for side in ["l", "r"]:
		var lit: bool = on and ((side == "l" and turn > 0.3) or (side == "r" and turn < -0.3))
		if optimise and lit == bool(v.get("lit_" + side, false)):          # (only when it changes: each set is the renderer's work)
			continue
		v["lit_" + side] = lit
		for gi in lm[side]:
			if is_instance_valid(gi):
				(gi as MeshInstance3D).material_override = _lamp_on if lit else null
	var sp := float(v["speed"])                               # (slowing, more than 0.8 m/s², or standing: lit,
	var slowing := (float(v.get("prev_speed", sp)) - sp) / maxf(delta, 0.001) > 0.8   #  and held a moment after)
	v["prev_speed"] = sp
	v["brake_hold"] = 0.5 if slowing else maxf(float(v.get("brake_hold", 0.0)) - delta, 0.0)
	var braking: bool = float(v["brake_hold"]) > 0.0 or sp < 0.3
	if braking != bool(v.get("braking", false)):
		v["braking"] = braking
		for gi in lm["brake"]:
			if is_instance_valid(gi):
				(gi as MeshInstance3D).material_override = _brake_on if braking else null


func _pick_driver() -> String:
	var roll := _rng.randf()
	for dm in DRIVER_MIX:
		roll -= float(dm[1])
		if roll <= 0.0:
			return str(dm[0])
	return "normal"

## ---- Routes (2026-12-02): planned over the traffic's own road pieces ----
## The first version planned on assets/drive/towns.json (the hill drive's small town, in its own coordinates: heights
## near 0, the city's near 430), so no route ever matched a road here, and read the tiles' building records as if
## they were positions (47 script errors a minute). Now the graph is the pieces this file already drives (`ends`):
## a node where pieces meet, an edge for each way a piece can be driven (one-ways one way). The planner allows only
## the moves _choose will offer (not straight back down the same piece, no turn sharper than _choose's -0.6), and a
## plan is the pieces in order; at each junction _choose takes the planned one (counted), or, if it isn't on offer,
## drops the plan and a new one is made. Destinations are kept within the loaded tiles, 150-350 m away by air:
## traffic only lives within ~400 m of you (the city streams), so a trip across the whole city needs a separate
## off-screen layer that isn't built.
const DKS := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const PLAN_MAX_EXPAND := 6000                 # (A* gives up past this many pieces looked at)
const DEST_NEAR := 150.0
const DEST_FAR := 350.0

var _gpos: Array = []                         # node id → Vector3
var _gout: Array = []                         # node id → [edge id, ...] leaving it
var _e_road: Array = []                       # edge id → the road piece
var _e_dir: PackedInt32Array = PackedInt32Array()
var _e_i0: PackedInt32Array = PackedInt32Array()
var _e_from: PackedInt32Array = PackedInt32Array()
var _e_to: PackedInt32Array = PackedInt32Array()
var _e_len: PackedFloat32Array = PackedFloat32Array()
var _e_in: Array = []                         # edge id → the way it arrives (flat, last segment)
var _e_out: Array = []                        # edge id → the way it leaves (flat, first segment)
var _e_a: Array = []                          # edge id → where it starts
var _e_b: Array = []                          # edge id → where it ends
const BRIDGE_MAX := 12.0                      # (a junction's way across, at most: a wider join is two places)
var _tiles_sig := ""
var stats := {"planned": 0, "no_route": 0, "on_plan": 0, "off_plan": 0, "arrived": 0, "replans": 0,
	"uturn_started": 0, "uturn_done": 0, "uturn_fallback": 0, "bus_stops": 0, "taxi_jobs": 0, "auto_jobs": 0}
var _stats_t := 30.0
var _rid_next := 1


## Junctions (2026-12-02): the city's road pieces stop short of each other where they meet (the streamer cuts them
## for the junction's surface): 2.4-6 m apart, so joining ends only within 1 m (as before) left most junctions looking
## like dead ends: the graph fell into 253 pieces (the largest 135 of 899 points) and cars turned round on the spot
## at junctions ~33 times in 30 s. Now ends within JOIN of each other are one junction (never a piece's own two ends,
## so short pieces don't chain a whole street into one point); _choose offers every piece leaving it, and _next lays
## a short way across (a "bridge" piece) when the next piece starts more than a metre away.
const JOIN := 9.0
var _node_ends: Array = []                    # node id → [[road, at_end], ...]


## Built on a worker thread (2026-12-02): every tile that loads or unloads rebuilds it, and on the main thread that
## was a hitch of up to 30 ms (86 ms once) in a game that's already CPU-bound. _request_graph takes a snapshot of the
## pieces' ends (~1 ms), _compute_graph joins them and makes the edges on a worker, and _apply_graph swaps the result
## in at the next physics step (one quick pass). Until then the pieces of a tile just loaded have no junction id and
## _choose finds their ways on as it did before (ends within a metre). --syncgraph: on the main thread, to compare.
var _gtask := -1
var _gdirty := false
var _gresult := {}


var _gbase: Array = []


func _request_graph(base: Array) -> void:
	_gbase = base
	if _gtask >= 0:
		_gdirty = true                                     # (one at a time: again when this one's done)
		return
	if "--syncgraph" in OS.get_cmdline_user_args():
		_apply_graph(_graph_of(base))
		return
	_gtask = WorkerThreadPool.add_task(_graph_task.bind(base), false, "traffic graph")


func _graph_task(base: Array) -> void:
	_gresult = _graph_of(base)


## The tile pieces cut at T-junctions, then the graph over what that leaves (on the worker).
static func _graph_of(base: Array) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var sp: Array = _split_at_tees(base)
	var items: Array = []                                  # [pos, road, at_end]
	for r in sp[0]:
		var p: PackedFloat32Array = r["p"]
		items.append([_pt(p, 0), r, false])
		items.append([_pt(p, p.size() / 3 - 1), r, true])
	var g := _compute_graph(items)
	var en := {}                                           # (the ends by the metre: _spawn, _choose before a graph)
	for it in items:
		var q: Vector3 = it[0]
		var key := Vector2i(roundi(q.x), roundi(q.z))
		if not en.has(key):
			en[key] = []
		en[key].append([it[1], it[2]])
	g["ends"] = en
	g["base"] = base
	g["split"] = sp[1]
	g["pieces"] = sp[0]
	g["worker_ms"] = (Time.get_ticks_usec() - t0) / 1000.0
	return g


func _exit_tree() -> void:
	if _gtask >= 0:                                       # (the road graph still building on a worker: let it finish,
		WorkerThreadPool.wait_for_task_completion(_gtask)  #  or quitting tears down what it is using)
		_gtask = -1


func _poll_graph() -> void:
	if _gtask < 0 or not WorkerThreadPool.is_task_completed(_gtask):
		return
	WorkerThreadPool.wait_for_task_completion(_gtask)
	_gtask = -1
	var t0 := Time.get_ticks_usec()
	_apply_graph(_gresult)
	_gresult = {}
	stats["graph_apply_ms_max"] = maxf(float(stats.get("graph_apply_ms_max", 0.0)), snappedf((Time.get_ticks_usec() - t0) / 1000.0, 0.01))
	if _gdirty:
		_gdirty = false
		_request_graph(_gbase)


## The graph from a snapshot of the ends (no scene, no writes to the pieces: safe on a worker).
static func _compute_graph(items: Array) -> Dictionary:
	var parent := PackedInt32Array()
	parent.resize(items.size())
	for i in items.size():
		parent[i] = i
	var grid := {}
	for i in items.size():
		var q: Vector3 = items[i][0]
		var cell := Vector2i(floori(q.x / JOIN), floori(q.z / JOIN))
		if not grid.has(cell):
			grid[cell] = []
		grid[cell].append(i)
	for i in items.size():
		var q: Vector3 = items[i][0]
		var cell := Vector2i(floori(q.x / JOIN), floori(q.z / JOIN))
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				for j in grid.get(Vector2i(cell.x + dx, cell.y + dz), []):
					if j <= i or is_same(items[j][1], items[i][1]):
						continue
					var w: Vector3 = items[j][0]
					if Vector2(q.x - w.x, q.z - w.z).length() <= JOIN:
						var ra := _find(parent, i)
						var rb := _find(parent, j)
						if ra != rb:
							parent[rb] = ra
	var gpos: Array = []
	var node_ends: Array = []
	var item_node := PackedInt32Array()
	item_node.resize(items.size())
	var id_of := {}
	var ends_of := {}                                       # road id → [start node, end node]
	for i in items.size():
		var root := _find(parent, i)
		if not id_of.has(root):
			id_of[root] = gpos.size()
			gpos.append(Vector3.ZERO)
			node_ends.append([])
		var id: int = id_of[root]
		item_node[i] = id
		(node_ends[id] as Array).append([items[i][1], items[i][2]])
		gpos[id] = (gpos[id] as Vector3) + (items[i][0] as Vector3)
		var rid: int = i / 2                                 # (each piece's two ends, one after the other)
		if not ends_of.has(rid):
			ends_of[rid] = [-1, -1, items[i][1]]
		ends_of[rid][1 if items[i][2] else 0] = id
	for id in gpos.size():
		gpos[id] = (gpos[id] as Vector3) / float((node_ends[id] as Array).size())
	var gout: Array = []
	for id in gpos.size():
		gout.append([])
	var g := {"gpos": gpos, "node_ends": node_ends, "item_node": item_node, "items": items, "gout": gout,
		"e_road": [], "e_dir": PackedInt32Array(), "e_i0": PackedInt32Array(), "e_from": PackedInt32Array(),
		"e_to": PackedInt32Array(), "e_len": PackedFloat32Array(), "e_in": [], "e_out": [], "e_a": [], "e_b": []}
	for rid in ends_of:
		var ia: int = ends_of[rid][0]
		var ib: int = ends_of[rid][1]
		var r: Dictionary = ends_of[rid][2]
		if ia < 0 or ib < 0:
			continue
		var p: PackedFloat32Array = r["p"]
		var n := p.size() / 3
		var length := 0.0
		for k in n - 1:
			length += _pt(p, k).distance_to(_pt(p, k + 1))
		for dir in ([1] if int(r["o"]) == 1 else [1, -1]):
			var i0 := 0 if dir > 0 else n - 1
			var i1 := n - 1 if dir > 0 else 0
			var outv := _pt(p, i0 + dir) - _pt(p, i0)
			var inv := _pt(p, i1) - _pt(p, i1 - dir)
			var e: int = (g["e_road"] as Array).size()
			g["e_road"].append(r)
			g["e_dir"].append(dir)
			g["e_i0"].append(i0)
			g["e_from"].append(ia if dir > 0 else ib)
			g["e_to"].append(ib if dir > 0 else ia)
			g["e_len"].append(maxf(length, 0.5))
			g["e_out"].append(Vector3(outv.x, 0, outv.z).normalized())
			g["e_in"].append(Vector3(inv.x, 0, inv.z).normalized())
			g["e_a"].append(_pt(p, i0))
			g["e_b"].append(_pt(p, i1))
			(gout[ia if dir > 0 else ib] as Array).append(e)
	return g


## Swapped in on the main thread: the arrays, and each piece's junction ids; then the stops and stands if the tiles
## changed since they were made.
func _apply_graph(g: Dictionary) -> void:
	if g.is_empty():
		return
	var _tz := Time.get_ticks_usec()
	var base: Array = g["base"]
	var split: Dictionary = g["split"]
	for bi in base.size():                                 # (the cuts kept on the tile's piece; a vehicle still on a
		var r: Dictionary = base[bi]                       #  whole piece now cut finds its way on by the ends within a
		if split.has(bi):                                  #  metre: the cut pieces' ends are there)
			if r.get("_split_key", "") != split[bi][0]:
				r["_split_key"] = split[bi][0]
				r["_split"] = split[bi][1]
				stats["tee_cuts"] = int(stats.get("tee_cuts", 0)) + (split[bi][1] as Array).size() - 1
			r.erase("_n0")
			r.erase("_n1")
		elif r.has("_split"):
			r.erase("_split")
			r.erase("_split_key")
	ends = g["ends"]
	_end_keys = []
	for r in g["pieces"]:
		if not r.has("_rid"):                              # (a small id: road pieces compared and kept by it, not by
			r["_rid"] = _rid_next                          #  their whole contents, which Godot compares point by point)
			_rid_next += 1
	var _ta := Time.get_ticks_usec()
	stats["graph_worker_ms_max"] = maxf(float(stats.get("graph_worker_ms_max", 0.0)), snappedf(float(g.get("worker_ms", 0.0)), 0.1))
	var items: Array = g["items"]
	var item_node: PackedInt32Array = g["item_node"]
	for i in items.size():
		(items[i][1] as Dictionary)["_n1" if items[i][2] else "_n0"] = item_node[i]
	_gpos = g["gpos"]
	_node_ends = g["node_ends"]
	_gout = g["gout"]
	_e_road = g["e_road"]
	_e_dir = g["e_dir"]
	_e_i0 = g["e_i0"]
	_e_from = g["e_from"]
	_e_to = g["e_to"]
	_e_len = g["e_len"]
	_e_in = g["e_in"]
	_e_out = g["e_out"]
	_e_a = g["e_a"]
	_e_b = g["e_b"]
	var keys: Array = streamer.loaded.keys()
	keys.sort()
	var sig := str(keys)
	if "--indexdebug" in OS.get_cmdline_user_args():
		print("APPLYDEBUG ends %.2f ms, the rest %.2f ms" % [(_ta - _tz) / 1000.0, (Time.get_ticks_usec() - _ta) / 1000.0])
	if sig != _tiles_sig:                                 # (stops and stands from the tiles now loaded: rebuilt as they
		_tiles_sig = sig                                  #  change, not once before any had loaded)
		_build_transport_routes()


static func _find(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


## The edge a vehicle is on (its piece, the way it's going), or -1.
func _edge_of(r: Dictionary, dir: int) -> int:
	var id: int = r.get("_n0" if dir > 0 else "_n1", -1)
	if id < 0 or id >= _gout.size():
		return -1
	for e in _gout[id]:
		if is_same(_e_road[e], r) and _e_dir[e] == dir:
			return e
	return -1


## A* over edges from the end of `start` to node `goal`: the moves _choose allows. [edge, ...] after `start`, or [].
func _plan(start: int, goal: int) -> Array:
	if start < 0 or goal < 0:
		return []
	if _e_to[start] == goal:
		return []
	var gpos: Vector3 = _gpos[goal]
	var best := {start: 0.0}
	var came := {}
	var open: Array = [[gpos.distance_to(_gpos[_e_to[start]]), start]]   # [f, edge] (a binary heap)
	var expanded := 0
	while not open.is_empty() and expanded < PLAN_MAX_EXPAND:
		var top: Array = _heap_pop(open)
		var e: int = top[1]
		expanded += 1
		var node: int = _e_to[e]
		if node == goal:
			var path: Array = []
			while e != start:
				path.push_front(e)
				e = came[e]
			return path
		var g: float = best[e]
		for f in _gout[node]:
			if is_same(_e_road[f], _e_road[e]):
				continue                                   # (not straight back down the same piece)
			if (_e_out[f] as Vector3).dot(_e_in[e]) < -0.6:
				continue                                   # (no sharper turn than _choose offers)
			if (_e_a[f] as Vector3).distance_to(_e_b[e]) > BRIDGE_MAX:
				continue                                   # (nor a junction wider than BRIDGE_MAX)
			var ng: float = g + _e_len[f]
			if ng < float(best.get(f, INF)):
				best[f] = ng
				came[f] = e
				_heap_push(open, [ng + gpos.distance_to(_gpos[_e_to[f]]), f])
	return []


static func _heap_push(h: Array, item: Array) -> void:
	h.append(item)
	var i := h.size() - 1
	while i > 0:
		var pi := (i - 1) / 2
		if float(h[pi][0]) <= float(item[0]):
			break
		h[i] = h[pi]
		i = pi
	h[i] = item


static func _heap_pop(h: Array) -> Array:
	var top: Array = h[0]
	var last: Array = h.pop_back()
	if h.is_empty():
		return top
	var i := 0
	var n := h.size()
	while true:
		var l := i * 2 + 1
		if l >= n:
			break
		var c := l
		if l + 1 < n and float(h[l + 1][0]) < float(h[l][0]):
			c = l + 1
		if float(h[c][0]) >= float(last[0]):
			break
		h[i] = h[c]
		i = c
	h[i] = last
	return top


## The way to drive from `from` to `to` (x, z) over the roads the traffic drives (one-ways kept), as a line of
## points for the map (city_map.gd: the GPS line); the part of it in the loaded city, then straight on to `to`.
## Empty when there's no graph yet. (The user, 2026-12-20: "give me the way on the mini map".)
func gps_path(from: Vector3, to: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	if _gpos.is_empty():
		return out
	var n0 := _nearest_node(from)
	var goal := _nearest_node(Vector3(to.x, 0.0, to.y))
	if n0 < 0 or goal < 0 or n0 == goal:
		return out
	var best: Array = []
	var best_len := INF
	var best_e := -1
	for e in _gout[n0]:
		var path: Array = [] if _e_to[e] == goal else _plan(e, goal)
		if path.is_empty() and _e_to[e] != goal:
			continue
		var L := _e_len[e]
		for f in path:
			L += _e_len[f]
		if L < best_len:
			best_len = L
			best = path
			best_e = e
	if best_e < 0:
		return out
	out.append(Vector2(from.x, from.z))
	for e in [best_e] + best:
		var p: PackedFloat32Array = _e_road[e]["p"]
		var n := p.size() / 3
		for k in n:
			var i: int = k if _e_dir[e] > 0 else n - 1 - k
			out.append(Vector2(p[i * 3], p[i * 3 + 2]))
	out.append(to)
	return out


func _nearest_node(at: Vector3) -> int:
	var best := -1
	var bd := INF
	for id in _gpos.size():
		var d: float = Vector2(at.x - _gpos[id].x, at.z - _gpos[id].z).length()
		if d < bd:
			bd = d
			best = id
	return best


## A junction it can drive to (the network falls into pieces where tiles end and where the roads it doesn't use cut it),
## 150-350 m away by air, or the farthest reachable past 60 m; -1 if none.
func _random_node(from_edge: int) -> int:
	if from_edge < 0:
		return -1
	var from: Vector3 = _gpos[_e_to[from_edge]]
	var seen_e := {from_edge: true}                         # (by pieces, with the planner's own rules: _plan)
	var seen_n := {}
	var q: Array = [from_edge]
	var good: Array = []
	var far_id := -1
	var far_d := 60.0
	while not q.is_empty() and seen_e.size() < 6000:
		var e: int = q.pop_back()
		for f in _gout[_e_to[e]]:
			if seen_e.has(f) or is_same(_e_road[f], _e_road[e]) or (_e_out[f] as Vector3).dot(_e_in[e]) < -0.6 \
					or (_e_a[f] as Vector3).distance_to(_e_b[e]) > BRIDGE_MAX:
				continue
			seen_e[f] = true
			q.append(f)
			var m: int = _e_to[f]
			if seen_n.has(m):
				continue
			seen_n[m] = true
			var d: float = Vector2(from.x - _gpos[m].x, from.z - _gpos[m].z).length()
			if d >= DEST_NEAR and d <= DEST_FAR:
				good.append(m)
			elif d > far_d:
				far_d = d
				far_id = m
	if not good.is_empty():
		return good[_rng.randi() % good.size()]
	return far_id


## Where this vehicle means to go, and the pieces that take it there (v["plan"], its pieces as [road, dir]). Buses
## go stop to stop on their route; taxis and autos to a fare and back to their stand; the rest somewhere 150-350 m
## off. keep: the same destination (a new way there after leaving the plan).
func _assign_destination(v: Dictionary, keep := false) -> void:
	v.erase("plan")
	v["replan_t"] = RECALC_COOLDOWN
	if _gpos.is_empty():
		return
	var start := _edge_of(v["road"], int(v["dir"]))
	var pk = v.get("pick", [])
	if is_same(v.get("pick_road"), v["road"]) and pk is Array and not (pk as Array).is_empty():
		start = _edge_of(pk[1], int(pk[2]))                 # (its next turn is already chosen ~30 m back, or it's on a
	if start < 0:                                           #  junction's bridge: the plan starts from that piece)
		return
	var goal := -1
	if keep and v.has("dest"):
		goal = _nearest_node(v["dest"])
	else:
		var route_type: String = v.get("route_type", "none")
		var rd: Dictionary = v.get("route_data", {})
		var target := Vector3.INF
		if route_type == "bus" and not bus_routes.is_empty():
			var stops: Array = bus_routes[int(rd.get("route_idx", 0)) % bus_routes.size()]
			target = stops[int(rd.get("stop_idx", 0)) % stops.size()]
		elif (route_type == "taxi" and not taxi_stands.is_empty()) or (route_type == "auto" and not auto_stands.is_empty()):
			var stands: Array = taxi_stands if route_type == "taxi" else auto_stands
			if str(rd.get("state", "waiting")) == "returning":
				target = stands[int(rd.get("stand_idx", 0)) % stands.size()]
		if target != Vector3.INF:
			goal = _nearest_node(target)
			v["stop_at"] = target                           # (the shelter or the stand: it stops by that, not the junction)
		else:
			goal = _random_node(start)
	if goal < 0:
		return
	var path := _plan(start, goal)
	if path.is_empty():
		stats["no_route"] += 1
		if stats["no_route"] <= 3 and "--plandebug" in OS.get_cmdline_user_args():
			var seen := {_e_to[start]: true}
			var q: Array = [_e_to[start]]
			while not q.is_empty():
				var nd: int = q.pop_back()
				for f in _gout[nd]:
					if not seen.has(_e_to[f]):
						seen[_e_to[f]] = true
						q.append(_e_to[f])
			print("PLANDEBUG start edge %d (to node %d, %d out) goal %d: reachable ignoring turns %d of %d nodes, goal reachable %s" % [
				start, _e_to[start], (_gout[_e_to[start]] as Array).size(), goal, seen.size(), _gpos.size(), str(seen.has(goal))])
		return
	var plan: Array = []
	for e in path:
		plan.append([_e_road[e], _e_dir[e]])
	v["plan"] = plan
	v["plan_i"] = 0
	v["dest"] = _gpos[goal]
	stats["planned"] += 1


## Each think: a plan when there's none (not more often than RECALC_COOLDOWN), and arriving.
func _route_think(v: Dictionary, delta: float) -> void:
	if v.has("stop_at"):                                   # (a bus stop, a stand: when it's beside it, on the way)
		var ds: float = (v["pos"] as Vector3).distance_to(v["stop_at"])
		if ds < 12.0:
			stats["stop_dist_max"] = maxf(float(stats.get("stop_dist_max", 0.0)), ds)
			v.erase("stop_at")
			_on_destination_reached(v)
			return
	if v.has("plan"):
		var plan: Array = v["plan"]
		if int(v["plan_i"]) >= plan.size() and (v["pos"] as Vector3).distance_to(v["dest"]) < DESTINATION_REACHED_RADIUS:
			if v.has("stop_at"):                           # (the stop wasn't passed close: noted, and on)
				stats["stop_missed"] = int(stats.get("stop_missed", 0)) + 1
				v.erase("stop_at")
			_on_destination_reached(v)
		return
	v["replan_t"] = float(v.get("replan_t", 0.0)) - delta
	if float(v["replan_t"]) <= 0.0:
		var again: bool = v.get("replan", false)
		v.erase("replan")
		if again:
			stats["replans"] += 1
		_assign_destination(v, again)


## At its destination: a bus waits at the stop (by the kerb, its passengers on and off) and goes on to the next; a taxi
## or an auto drops its fare and goes back to its stand, waits there, and takes the next; anyone else just has
## somewhere new to go (no stopping in the lane).
func _on_destination_reached(v: Dictionary) -> void:
	v.erase("plan")
	stats["arrived"] += 1
	var route_type: String = v.get("route_type", "none")
	var rd: Dictionary = v.get("route_data", {})
	if route_type == "bus" and not bus_routes.is_empty():
		var stops: Array = bus_routes[int(rd.get("route_idx", 0)) % bus_routes.size()]
		rd["stop_idx"] = (int(rd.get("stop_idx", 0)) + 1) % stops.size()
		v["wait"] = BUS_STOP_WAIT_TIME * _rng.randf_range(0.7, 1.5)
		stats["bus_stops"] += 1
	elif route_type == "taxi" or route_type == "auto":
		var state: String = rd.get("state", "waiting")
		if state == "returning":
			rd["state"] = "waiting"
			v["wait"] = (TAXI_STAND_WAIT_TIME if route_type == "taxi" else AUTO_STAND_WAIT_TIME) * _rng.randf_range(0.6, 1.6)
		else:
			rd["state"] = "returning"                       # (the fare dropped: a moment, then back)
			v["wait"] = 3.0
			stats["taxi_jobs" if route_type == "taxi" else "auto_jobs"] += 1
	v["route_data"] = rd
	v["replan_t"] = 0.0
	if route_type in ["taxi", "auto"] and str(rd.get("state", "")) == "waiting":
		rd["state"] = "to_destination"                      # (at the stand: the next fare, after the wait)
	_assign_destination(v)


## ---- Turning round at a dead end (2026-12-02) ----
## The first version needed the road at least twice the turning radius wide (11 m for a car, 22 for a bus), so it
## never ran and every dead end still flipped the vehicle round in place; turned it the wrong way (a U-turn here is
## to the right: traffic keeps left); and turned the body twice. Now the turn is worked out at the dead end as a
## kinematic car does it (each move an arc at its tightest radius): back with the wheel to the left, forward with it
## to the right, as many times as the road's width needs (a three-point turn, more for a bus on a narrow road), every
## corner of the body kept on the road and short of the end, then straightened into the other lane; it is played
## at a crawl (reversing slower), the right indicator on, and handed back to the lane without a jump. AI vehicles
## are moved by this file, not by vehicle physics: these are arcs at a limited turn rate, not steered wheels.
## Where even that doesn't fit (a lorry in a lane), it waits and, out of your sight, turns round as before.
const UT_STEP := 0.05
const UT_FWD := 1.6
const UT_REV := 1.1


func _start_uturn(v: Dictionary) -> bool:
	var r: Dictionary = v["road"]
	var p: PackedFloat32Array = r["p"]
	var n := p.size() / 3
	var idx := n - 1 if int(v["dir"]) > 0 else 0
	var here := _pt(p, idx)
	var f := here - _pt(p, idx - int(v["dir"]))
	f = Vector3(f.x, 0, f.z).normalized()
	var left := Vector3(f.z, 0, -f.x)
	var lane := _lane(r)
	var half_w: float = float(r.get("w", 6.0)) * 0.5
	var R: float = float(UTURN_TURNING_RADIUS.get(v["kind"], 5.5))
	var hl: float = float(v["half"])
	var hw: float = float(v["w"])
	var path := _uturn_path(lane, half_w, R, hl, hw)
	if path.is_empty():
		return false
	var pts: Array = []
	var backed := 0.0
	for back in UT_BACK:                                     # (where it stopped; or backed straight up the road first)
		pts.clear()
		var lane_pt := here + left * lane + Vector3(0, LIFT, 0)
		for k in int(back / UT_STEP):
			pts.append([lane_pt - f * (k * UT_STEP), f, k > 0])
		for s in path:
			var heading: Vector3 = f * cos(float(s[2])) + left * sin(float(s[2]))
			pts.append([here + f * (float(s[0]) - back) + left * float(s[1]) + Vector3(0, LIFT, 0), heading, bool(s[3]) or (back > 0.0 and pts.size() == int(back / UT_STEP))])
		if _uturn_clear(v, pts):
			backed = back
			break
		stats["uturn_parked_blocked"] = int(stats.get("uturn_parked_blocked", 0)) + 1
		pts.clear()
	if pts.is_empty():
		return false                                         # (a parked car, a wall, wherever it could turn: it waits)
	stats["uturn_started"] += 1
	var sweep: Array = []                                    # (where its body will be: every ~0.5 m of the turn)
	for k in range(0, pts.size(), 10):
		sweep.append(pts[k][0])
	v["uturn"] = {"pts": pts, "k": 0, "acc": 0.0, "pause": 0.6, "sweep": sweep, "end_idx": idx, "back": backed}
	v["turn"] = -1.0                                         # (the right indicator)
	v["speed"] = 0.0
	return true


## Parked cars, walls and street furniture (2026-12-03): the turn was worked out on the road's width alone, so a car
## turning round swung its tail into a car parked at the kerb. Each pose of the turn (every 0.25 m) is now tried as a box
## the vehicle's size (from half a metre above the road, so the road and kerbs don't count) against what's solid and
## still; where it touches, the turn is tried again after backing straight up the road 6, 12 or 18 m (a car backs to a
## wider place). Moving vehicles are _check_uturn_gap's.
const UT_BACK := [0.0, 6.0, 12.0, 18.0]
var _ut_box: BoxShape3D
var _ut_q: PhysicsShapeQueryParameters3D


func _uturn_clear(v: Dictionary, pts: Array) -> bool:
	if not is_inside_tree():
		return true
	if _ut_q == null:
		_ut_box = BoxShape3D.new()
		_ut_q = PhysicsShapeQueryParameters3D.new()
		_ut_q.shape = _ut_box
		_ut_q.collision_mask = 1 | 4
		_ut_q.collide_with_areas = false
	var dims: Vector3 = DIMS.get(v["kind"], Vector3(1.7, 1.5, 4.0))
	_ut_box.size = Vector3(dims.x + 0.2, maxf(dims.y - 0.5, 0.6), dims.z + 0.2)
	var space := get_world_3d().direct_space_state
	for k in range(0, pts.size(), 5):
		var fwd: Vector3 = pts[k][1]
		var at: Vector3 = (pts[k][0] as Vector3) + Vector3(0, 0.5 + _ut_box.size.y * 0.5, 0)
		_ut_q.transform = Transform3D(Basis.looking_at(-fwd, Vector3.UP), at)
		for hit in space.intersect_shape(_ut_q, 6):
			var col = hit.get("collider")
			if col is StaticBody3D and not col is AnimatableBody3D:
				if "--uturntest" in OS.get_cmdline_user_args():
					print("UTURNTEST turn blocked by %s at %s" % [str((col as Node).name), str(at.snapped(Vector3.ONE * 0.1))])
				return false
	return true


## The turn in the dead end's frame: x along the road (0 the end), y to the left, heading 0 = the way it came.
## [[x, y, heading, reversing], ...] a sample every UT_STEP m; [] if it can't be done inside the road.
static func _uturn_path(lane: float, half_w: float, R: float, hl: float, hw: float) -> Array:
	var x := 0.0
	var y := lane
	var th := 0.0
	var out: Array = [[x, y, th, false]]
	var reverse := true                                      # (at the end: nothing ahead, so back first)
	var moves := 0
	var guard := 0
	while th > -PI + 0.2 and moves < 15 and guard < 40000:   # (a car on a 5 m lane: ~14 moves; a bus needs ~14 m)
		var stepped := 0
		while guard < 40000:
			guard += 1
			var ds := -UT_STEP if reverse else UT_STEP
			var steer := 1.0 if reverse else -1.0            # (left lock backing, right lock going forward)
			var nth := th + steer * ds / R
			var nx := x + cos(nth) * ds
			var ny := y + sin(nth) * ds
			if not _ut_fits(nx, ny, nth, half_w, hl, hw) or nth < -PI + 0.1:   # (short of the outer loop's -PI+0.2: it ends)
				break
			x = nx
			y = ny
			th = nth
			out.append([x, y, th, reverse])
			stepped += 1
		if stepped == 0 and moves > 0:
			return []                                        # (stuck: no room either way)
		moves += 1
		reverse = not reverse
	if th > -PI + 0.25:
		return []
	# straighten into the other lane (y = -lane, heading -PI), forward, steering no tighter than R
	var target_y := -lane
	for k in 600:
		var dy := (y - target_y)                            # (heading ~ -PI: going -x; to come down to target_y
		var want := -PI + clampf(dy * 0.35, -0.5, 0.5)      #  turn so the motion carries y toward it)
		var err := wrapf(want - th, -PI, PI)
		var steer := clampf(err * 4.0, -1.0, 1.0)
		th += steer * UT_STEP / R
		x += cos(th) * UT_STEP
		y += sin(th) * UT_STEP
		out.append([x, y, th, false])
		if absf(y - target_y) < 0.04 and absf(wrapf(th + PI, -PI, PI)) < 0.03:
			break
	return out


## Every corner of the body on the road (a little over the kerb allowed) and its nose no further on than when it
## stopped at the end.
static func _ut_fits(x: float, y: float, th: float, half_w: float, hl: float, hw: float) -> bool:
	var c := cos(th)
	var s := sin(th)
	for k in [[hl, hw], [hl, -hw], [-hl, hw], [-hl, -hw]]:
		var cx: float = x + c * float(k[0]) - s * float(k[1])
		var cy: float = y + s * float(k[0]) + c * float(k[1])
		if absf(cy) > half_w + 0.35 or cx > hl + 0.4:   # (its nose was already that far on, stopped at the end)
			return false
	return true


## The turn, played each step: along its samples at a crawl (a pause where it changes between forward and back),
## then the lane again, travelling the other way, from where it ends (the last bit of difference eased out).
func _uturn_step(v: Dictionary, delta: float) -> void:
	var u: Dictionary = v["uturn"]
	var pts: Array = u["pts"]
	if float(u["pause"]) > 0.0:
		u["pause"] = float(u["pause"]) - delta
		v["speed"] = 0.0
	else:
		var k: int = u["k"]
		var rev: bool = pts[mini(k + 1, pts.size() - 1)][2]
		var spd := UT_REV if rev else UT_FWD
		v["speed"] = spd
		u["acc"] = float(u["acc"]) + spd * delta
		while float(u["acc"]) >= UT_STEP and k < pts.size() - 1:
			u["acc"] = float(u["acc"]) - UT_STEP
			var was_rev: bool = pts[k + 1][2]
			k += 1
			if k + 1 < pts.size() and bool(pts[k + 1][2]) != was_rev:
				u["pause"] = 0.5                              # (stop, the gear changed, the wheel turned the other way)
				u["acc"] = 0.0
				break
		u["k"] = k
	var s: Array = pts[u["k"]]
	v["pos"] = s[0]
	v["fwd"] = s[1]
	v["reversing"] = bool(s[2]) and float(u["pause"]) <= 0.0
	var body: AnimatableBody3D = v["body"]
	var ut_xf := Transform3D(Basis.looking_at(-(s[1] as Vector3), Vector3.UP), s[0])
	_roll_along(v, ut_xf)
	body.global_transform = ut_xf
	if int(u["k"]) >= pts.size() - 1:
		_uturn_finish(v)


func _uturn_finish(v: Dictionary) -> void:
	var u: Dictionary = v["uturn"]
	var pts: Array = u["pts"]
	var end_pos: Vector3 = pts[pts.size() - 1][0]
	var r: Dictionary = v["road"]
	var p: PackedFloat32Array = r["p"]
	var n := p.size() / 3
	var ndir := -int(v["dir"])
	var i: int = u["end_idx"]
	var t := 0.0
	var gone: float = Vector2(end_pos.x - _pt(p, i).x, end_pos.z - _pt(p, i).z).length()   # (along the road from
	while i + ndir >= 0 and i + ndir < n:                                                    #  the end, back the other way)
		var seg := _pt(p, i).distance_to(_pt(p, i + ndir))
		if gone <= seg:
			t = gone / maxf(seg, 0.01)
			break
		gone -= seg
		i += ndir
	v.erase("uturn")
	v.erase("reversing")
	v["dir"] = ndir
	v["i"] = clampi(i, 0, n - 1)
	v["t"] = clampf(t, 0.0, 0.999)
	v["turn"] = 0.0
	v["speed"] = 0.0
	_place(v)
	v["ease"] = end_pos - (v["pos"] as Vector3)              # (what's left between the turn's end and the lane: eased)
	_place(v)
	stats["uturn_done"] += 1
	v["replan"] = true
	v["replan_t"] = 0.0


## Round at once where it stopped (the way it was before any of this): the turn couldn't be made.
func _uturn_abort_flip(v: Dictionary) -> void:
	var u: Dictionary = v["uturn"]
	v.erase("uturn")
	v.erase("reversing")
	v["dir"] = -int(v["dir"])
	v["i"] = int(u["end_idx"])
	v["t"] = 0.0
	v["turn"] = 0.0
	v["replan"] = true
	v["replan_t"] = 0.0
	_place(v)


## (testing) Every 30 s with --routestats or --traffictest: how the routes are going.
func _route_stats(delta: float) -> void:
	_stats_t -= delta
	if _stats_t > 0.0:
		return
	_stats_t = 30.0
	var with_plan := 0
	for v in vehicles:
		if v.has("plan"):
			with_plan += 1
	if "--plandebug" in OS.get_cmdline_user_args():       # (temporary: how joined-up the graph is)
		var adj := {}
		for e in _e_road.size():
			if not adj.has(_e_from[e]): adj[_e_from[e]] = []
			if not adj.has(_e_to[e]): adj[_e_to[e]] = []
			adj[_e_from[e]].append(_e_to[e])
			adj[_e_to[e]].append(_e_from[e])
		var comp := {}
		var sizes: Array = []
		for n0 in adj:
			if comp.has(n0): continue
			var q: Array = [n0]
			comp[n0] = true
			var c := 0
			while not q.is_empty():
				var nd = q.pop_back()
				c += 1
				for m in adj[nd]:
					if not comp.has(m):
						comp[m] = true
						q.append(m)
			sizes.append(c)
		sizes.sort()
		sizes.reverse()
		var deg1 := 0
		for n0 in adj:
			if (adj[n0] as Array).size() <= 2: deg1 += 1
		var gaps: Array = []
		for n0 in adj:
			if (adj[n0] as Array).size() > 2: continue
			var p0: Vector3 = _gpos[n0]
			var bd := INF
			for n1 in adj:
				if n1 == n0: continue
				bd = minf(bd, Vector2(p0.x - _gpos[n1].x, p0.z - _gpos[n1].z).length())
			gaps.append(snappedf(bd, 0.1))
		gaps.sort()
		var pc: Array = []
		for q in [0.1, 0.25, 0.5, 0.75, 0.9]:
			pc.append(gaps[int(gaps.size() * q)] if not gaps.is_empty() else -1)
		var real := 0                                      # (dead ends whose nearest other node is over 20 m off)
		for g in gaps:
			if float(g) > 20.0: real += 1
		print("GRAPHDEBUG components %d, largest %s; ends meeting nothing %d; their nearest other node, 10/25/50/75/90%%: %s m; over 20 m away %d" % [sizes.size(), str(sizes.slice(0, 6)), deg1, str(pc), real])
	print("ROUTES %d vehicles, %d with a plan; graph %d nodes %d edges; %s; bus routes %d, taxi stands %d, auto stands %d" % [
		vehicles.size(), with_plan, _gpos.size(), _e_road.size(), str(stats), bus_routes.size(), taxi_stands.size(), auto_stands.size()])


## Is the way the turn sweeps clear: no one (moving or stood) where its body will be? (A car stopped behind it was
## let through before: it backed into it, and the two waited on each other for ever.)
## How far a vehicle turning round has still to back straight up the road before it turns (a follower stops that
## much further off).
static func _ut_backing(o: Dictionary) -> float:
	var u: Dictionary = o["uturn"]
	return maxf(float(u.get("back", 0.0)) - int(u["k"]) * UT_STEP, 0.0)


func _check_uturn_gap(v: Dictionary) -> bool:
	var pos: Vector3 = v["pos"]
	var sweep: Array = v["uturn"]["sweep"] if v.has("uturn") else [pos]
	var from := (int(v["uturn"]["k"]) / 10) if v.has("uturn") else 0   # (only where it's still to go: not the way
	for o in _near(_veh_grid, pos):                                      #  it has come, where one may now follow)
		if o == v:
			continue
		var op: Vector3 = o["pos"]
		var reach: float = float(o["half"]) + float(v["half"]) * 0.6 + 0.5
		for qi in range(mini(from, sweep.size() - 1), sweep.size()):
			var q: Vector3 = sweep[qi]
			if Vector2(op.x - q.x, op.z - q.z).length() < reach:
				return false
	return true


# ---- the petrol bunks: the city's own cars, autos and taxis fill up (fuel_bunks.gd) ----
## Passing a bunk on the forecourt's side of the road, going the way its entry faces, one now and then turns in:
## indicating and slowing, off the road at the way in, along the forecourt to a free pump, stopped there (brake
## lamps) while the attendant fills it (he turns to it; the pump's screen counts up), then out at the way out and
## back into its lane, the road it was on. Buses and lorries don't (they fill at depots). The lot's frame
## (tools/cars/build_bunk.py): +X along the road, the road on +Z; the way in at x −7.2, out at +7.2, the pumps' bays at
## x ±3.2. A visit is a dense path of points it rolls along at forecourt speed, easing to its stop and away.
const BUNK_CHANCE := 0.14                   # (of the cars passing the way in, going its way, with a pump free)
const BUNK_FILL := Vector2(18.0, 35.0)      # (seconds at the pump)
var bunk_chance := BUNK_CHANCE              # (testing: --npcbunktest makes it 1)
var bunk_log := false                       # (testing: each visit's stages printed, "NPCBUNK ...")


func _maybe_bunk(v: Dictionary) -> void:
	var city = get_parent()
	if v["kind"] in ["bus", "lorry"] or city == null or not ("bunks" in city) or city.bunks == null:
		return
	var bk = city.bunks
	var pos: Vector3 = v["pos"]
	for id in bk.placed:
		var rec: Dictionary = bk.placed[id]
		var xf: Transform3D = rec["xf"]
		if Vector2(pos.x - xf.origin.x, pos.z - xf.origin.z).length() > 40.0:
			continue
		var lp := xf.affine_inverse() * pos
		var lf := xf.basis.inverse() * (v["fwd"] as Vector3)
		# (coming either way: along +X it turns in at the near opening; the other way, across the road, at the far
		#  one, the same path mirrored: m = −1)
		var m := 1.0 if lf.x > 0.0 else -1.0
		if absf(lf.x) < 0.75 or lp.x * m < -28.0 or lp.x * m > -13.0 or lp.z < 6.0 or lp.z > 24.0:
			continue
		if str(v.get("bunk_seen", "")) == str(id):           # (decided once as it passes)
			return
		v["bunk_seen"] = str(id)
		if _rng.randf() > bunk_chance:
			return
		var bay: int = bk.free_bay(str(id), m)
		if bay < 0:
			return
		_start_visit(v, str(id), rec, bay, m)
		return


func _start_visit(v: Dictionary, id: String, rec: Dictionary, bay: int, m := 1.0) -> void:
	var city = get_parent()
	var xf: Transform3D = rec["xf"]
	var bx: float = (xf.affine_inverse() * (rec["bays"][bay] as Vector3)).x
	var pos: Vector3 = v["pos"]
	var lp := xf.affine_inverse() * pos
	# (in past the price board's totem and out past the air stand, a car's width and a margin from each: the lot's
	#  solids, fuel_bunks.gd SOLIDS; the pump's bay 0.6 m out from its island)
	# (alongside the island to the pump and on forward to the way out: never doubling back, whichever pump)
	# (worked out against the solids for a hatchback, a sedan and an auto from every lane, either way in, offline:
	#  the car stops 2.3 m out from the island's middle, rolls straight along it at that distance, and turns only past
	#  its ends; evenly spaced points, or the smoothed curve sagged toward the island)
	var ub := bx * m                                        # (in the mirrored frame: the pump's place along the way)
	var bz := 2.3
	var cin: Array = [[lp.x * m, lp.z], [-14.0, lp.z], [-8.2, 6.8], [-6.6, 4.2], [minf(ub - 2.4, -5.6), bz], [ub - 1.2, bz], [ub, bz]]
	var ctl_in: Array = []
	for c in cin:
		ctl_in.append(Vector3(float(c[0]) * m, 0, float(c[1])))
	var out_z := lp.z                                       # (back to the lane it came in on)
	var lane_end := _lane_point(v, xf * Vector3(18.0 * m, 0, out_z))   # (where it takes its road back: in its lane)
	var le := xf.affine_inverse() * lane_end if lane_end != Vector3.INF else Vector3(18.0 * m, 0, out_z)
	var cout: Array = [[ub, bz], [ub + 1.2, bz], [maxf(ub + 2.4, 5.8), bz], [6.8, 4.2], [8.0, 6.8], [13.0, le.z], [le.x * m, le.z]]
	var ctl_out: Array = []
	for c in cout:
		ctl_out.append(Vector3(float(c[0]) * m, 0, float(c[1])))
	var clear_ok := _clear_of_solids(v, xf, ctl_in + ctl_out)
	if not clear_ok:
		return                                              # (no room for it this time: it drives on)
	v["visit"] = {"id": id, "bay": bay, "xf": xf, "phase": "in", "path": _smooth(ctl_in, xf), "out": _smooth(ctl_out, xf), "s": 0.0,
		"wait": _rng.randf_range(BUNK_FILL.x, BUNK_FILL.y), "t": 0.0, "litres": 0.0, "y": pos.y, "side": signf(-(lp.z - 4.0))}
	v["turn"] = -1.0 if lp.z > 4.0 else 1.0                 # (indicating toward the forecourt: it's on his left here)
	(city.bunks).take_bay(id, bay, v)
	if bunk_log:
		print("NPCBUNK %s %s turning in to bay %d at %s" % [v["kind"], str(v["body"].get_instance_id()), bay, id])


## Does a car on this path (its points in the lot's frame, smoothed) keep clear of the forecourt's solids? Its body
## a box (half its width and length: DIMS) round each point, turned along the path; the solids' boxes from fuel_bunks.gd.
## Logged when it doesn't (bunk_log), with the nearest thing and how far in.
func _clear_of_solids(v: Dictionary, xf: Transform3D, ctl: Array) -> bool:
	var dims: Vector3 = DIMS.get(v["kind"], Vector3(1.7, 1.5, 4.0))
	var hw := dims.x * 0.5 + 0.25
	var hl := dims.z * 0.5 + 0.2
	var pts := _smooth(ctl, Transform3D.IDENTITY)
	var solids: Array = (load("res://scripts/city/fuel_bunks.gd") as Script).get_script_constant_map()["SOLIDS"]
	for i in range(0, pts.size() - 1, 2):
		var a := pts[i]
		var b := pts[mini(i + 1, pts.size() - 1)]
		var fw := Vector2(b.x - a.x, b.z - a.z).normalized()
		if fw.length() < 0.01:
			continue
		var sd := Vector2(-fw.y, fw.x)
		for so in solids:
			var c := Vector2(float(so[0]), float(so[1]))
			var rel := c - Vector2(a.x, a.z)
			# (separating axes, a turned box against an upright one: the car's own two, then the solid's two)
			var hx := float(so[2])
			var hz := float(so[3])
			var sep := false
			for ax in [fw, sd, Vector2(1, 0), Vector2(0, 1)]:
				var r_car: float = (hl if ax == fw else (hw if ax == sd else absf(ax.dot(fw)) * hl + absf(ax.dot(sd)) * hw))
				var r_sol: float = absf(ax.x) * hx + absf(ax.y) * hz
				if absf(rel.dot(ax)) > r_car + r_sol:
					sep = true
					break
			if not sep:
				if bunk_log:
					print("NPCBUNK path for a %s too near the solid at (%.1f, %.1f): not going in" % [v["kind"], c.x, c.y])
				return false
	return true


## Points `ctl` (the lot's frame) as a dense smooth path in the world (Catmull-Rom, a point every ~0.4 m).
func _smooth(ctl: Array, xf: Transform3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var n := ctl.size()
	for i in n - 1:
		var p0: Vector3 = ctl[maxi(i - 1, 0)]
		var p1: Vector3 = ctl[i]
		var p2: Vector3 = ctl[i + 1]
		var p3: Vector3 = ctl[mini(i + 2, n - 1)]
		var steps := maxi(2, int(p1.distance_to(p2) / 0.4))
		for k in steps:
			var t := float(k) / float(steps)
			var t2 := t * t
			var t3 := t2 * t
			var q := 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)
			out.append(xf * Vector3(q.x, 0.0, q.z))
	out.append(xf * Vector3((ctl[n - 1] as Vector3).x, 0.0, (ctl[n - 1] as Vector3).z))
	return out


func _visit(v: Dictionary, delta: float) -> void:
	var city = get_parent()
	var vis: Dictionary = v["visit"]
	var bk = city.bunks if city and "bunks" in city else null
	if vis["phase"] == "fill":                              # at the pump: stood, the attendant filling it
		v["speed"] = 0.0
		v["target"] = 0.0
		v["turn"] = 0.0
		vis["t"] = float(vis["t"]) + delta
		vis["litres"] = float(vis["litres"]) + delta * (0.32 if v["kind"] == "auto" else 0.45)
		if bk:
			bk.npc_serve(str(vis["id"]), int(vis["bay"]), float(vis["litres"]), (v["pos"] as Vector3) - (vis["xf"] as Transform3D).basis.z * 0.9)
		if float(vis["t"]) >= float(vis["wait"]):
			if bunk_log:
				print("NPCBUNK %s %s filled %.1f L (₹%d) in %.0f s, pulling out" % [v["kind"], str(v["body"].get_instance_id()), float(vis["litres"]), int(float(vis["litres"]) * 102.0), float(vis["t"])])
			vis["phase"] = "out"
			vis["path"] = vis["out"]
			vis["s"] = 0.0
			v["turn"] = 1.0 if float(vis["side"]) < 0.0 else -1.0   # (indicating out, toward the road)
			if bk:
				bk.leave_bay(str(vis["id"]), int(vis["bay"]))
		return
	var path: PackedVector3Array = vis["path"]
	var total := 0.4 * float(path.size() - 1)
	var s := float(vis["s"])
	# forecourt speed: 4 m/s, easing to the stop at the pump (going in) and from it (going out); slower off the road
	var left := total - s
	var want := 4.0
	if vis["phase"] == "in":
		want = minf(want, 0.6 + left * 0.55)
	else:
		want = minf(want, 1.2 + s * 0.6)
		if left < 6.0:
			want = 6.0
	# someone in the way on the forecourt (another visitor, him): wait
	var here: Vector3 = v["pos"]
	var ahead := path[mini(int(s / 0.4) + 6, path.size() - 1)]
	for o in _near(_veh_grid, here):
		if o != v and (o["pos"] as Vector3).distance_to(ahead) < 2.4:
			want = 0.0
	if player and player.global_position.distance_to(ahead) < 2.6:
		want = 0.0
	var spd := move_toward(float(v["speed"]), want, delta * 2.5)
	v["speed"] = spd
	v["target"] = want
	s = minf(s + spd * delta, total)
	vis["s"] = s
	var f := s / 0.4
	var i := mini(int(f), path.size() - 2)
	var a := path[i]
	var b := path[i + 1]
	var at := a.lerp(b, clampf(f - float(i), 0.0, 1.0))
	at.y = float(vis["y"])
	var dir := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	if dir.length() < 0.01:
		dir = v["fwd"]
	v["pos"] = at
	v["fwd"] = dir
	var body: AnimatableBody3D = v["body"]
	var fc_xf := Transform3D(Basis.looking_at(-dir, Vector3.UP), at)
	_roll_along(v, fc_xf)
	body.global_transform = fc_xf
	if s >= total - 0.01:
		if vis["phase"] == "in":
			vis["phase"] = "fill"
			vis["t"] = 0.0
			v["turn"] = 0.0
			if bunk_log:
				print("NPCBUNK %s %s stopped at the pump" % [v["kind"], str(v["body"].get_instance_id())])
		else:
			_rejoin(v)


## The point in its lane on its road nearest `at` (where _place would put it there), or INF if its road isn't near.
func _lane_point(v: Dictionary, at: Vector3) -> Vector3:
	var r: Dictionary = v["road"]
	var p: PackedFloat32Array = r["p"]
	var n := p.size() / 3
	var best := INF
	var out := Vector3.INF
	for i in n - 1:
		var a := _pt(p, i)
		var b := _pt(p, i + 1)
		var ab := Vector3(b.x - a.x, 0, b.z - a.z)
		var t := clampf(Vector3(at.x - a.x, 0, at.z - a.z).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var q := Vector3(a.x + ab.x * t, 0, a.z + ab.z * t)
		var d := Vector3(q.x - at.x, 0, q.z - at.z).length()
		if d < best:
			best = d
			var flat := (ab if int(v["dir"]) > 0 else -ab).normalized()
			var left := Vector3(flat.z, 0, -flat.x)
			out = q + left * _lane(r)
	return out if best < 14.0 else Vector3.INF


## Back on its road: the point of its road piece nearest where it came out (ahead of where it left), in its lane.
func _rejoin(v: Dictionary) -> void:
	var at: Vector3 = v["pos"]
	var r: Dictionary = v["road"]
	var p: PackedFloat32Array = r["p"]
	var n := p.size() / 3
	var best := INF
	var bi := -1
	var bt := 0.0
	for i in n - 1:
		var a := _pt(p, i)
		var b := _pt(p, i + 1)
		var ab := Vector3(b.x - a.x, 0, b.z - a.z)
		var t := clampf(Vector3(at.x - a.x, 0, at.z - a.z).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var d := Vector3(a.x + ab.x * t - at.x, 0, a.z + ab.z * t - at.z).length()
		if d < best:
			best = d
			bi = i
			bt = t
	v.erase("visit")
	v["turn"] = 0.0
	if bi < 0 or best > 12.0:                               # (no road near: it goes the way of any far vehicle)
		v["pos"] = Vector3(1e6, 0, 1e6)
		return
	if int(v["dir"]) > 0:
		v["i"] = bi
		v["t"] = bt
	else:
		v["i"] = bi + 1
		v["t"] = 1.0 - bt
	_place(v)
	if bunk_log:                                          # (how far it moved taking its road back: a jump if not ~0)
		print("NPCBUNK %s %s back on the road (moved %.2f m taking it back)" % [v["kind"], str(v["body"].get_instance_id()), Vector2(at.x - (v["pos"] as Vector3).x, at.z - (v["pos"] as Vector3).z).length()])


func _remove(v: Dictionary) -> void:
	var city = get_parent()
	if v.has("visit") and city and "bunks" in city and city.bunks:   # (gone mid-visit: its pump free again)
		city.bunks.leave_bay(str(v["visit"]["id"]), int(v["visit"]["bay"]))
	if is_instance_valid(v["body"]):
		v["body"].queue_free()
	if v.has("out") and is_instance_valid(v["out"]):
		v["out"].queue_free()
	vehicles.erase(v)


## Lane offset to the driver's left: half a carriageway's lane on two-way roads, the left lane on one-ways. Where
## there's room, the lane keeps clear of the cars parked along the kerb (city_streamer.gd _park_on_road sets a car's
## middle 0.45 m in from the edge: its side 1.35 m in), its middle PARK_CLEAR from the edge; a narrow street keeps
## its own lane (there's no room for both: you squeeze past, as in Coimbatore).
const PARK_CLEAR := 2.6


## The lane offset (to the left of travel) moved, in small steps towards the road's middle and past it, until a car's
## half width (1.3 m) round it is clear of every ramp outline; as it was where none is near.
static func _ramp_clear(ramps: Array, mid: Vector3, left: Vector3, lo: float) -> float:
	for k in 13:
		var o := lo - float(k) * 0.5 * signf(lo if lo != 0.0 else 1.0)
		var q := Vector2(mid.x + left.x * o, mid.z + left.z * o)
		var hit := false
		for pg in ramps:
			var poly: PackedVector2Array = pg
			if Geometry2D.is_point_in_polygon(q, poly):
				hit = true
				break
			for e in 4:
				if q.distance_to(Geometry2D.get_closest_point_to_segment(q, poly[e], poly[(e + 1) % 4])) < 1.3:
					hit = true
					break
			if hit:
				break
		if not hit:
			return o
	return lo


static func _lane(r: Dictionary) -> float:
	var half: float = float(r["w"]) * 0.5
	if int(r.get("lane_o", r["o"])) == 1:                 # (+ is left: the left lane, by the kerb, not the median;
		                                                  #  a junction's bridge keeps the lane of the road it joins)
		var l := half - minf(1.75, half * 0.5)
		return minf(l, half - PARK_CLEAR) if half - PARK_CLEAR >= 0.0 else l
	var two := minf(half * 0.5, 1.75 if half < 5.0 else 3.5 * 0.5 + (1.75 if half > 6.5 else 0.0))
	return minf(two, half - PARK_CLEAR) if half - PARK_CLEAR >= 1.2 else two


## Position on the current road piece: segment i → i+dir, fraction t; lane to the left of travel.
func _place(v: Dictionary) -> void:
	if v.has("uturn"):                                     # (turning round: _uturn_step places it)
		return
	var r: Dictionary = v["road"]
	var p: PackedFloat32Array = r["p"]
	var i: int = v["i"]
	var j: int = i + int(v["dir"])
	var n := p.size() / 3
	if j < 0 or j >= n:                         # stopped at the very end of its piece: hold there
		j = i
		i = i - int(v["dir"])
		v["t"] = 1.0
	var a := _pt(p, i)
	var b := _pt(p, j)
	var fwd := (b - a)
	var flat := Vector3(fwd.x, 0, fwd.z).normalized()
	var left := Vector3(flat.z, 0, -flat.x)
	var lo := _lane(r) - float(v.get("pass", 0.0)) + float(v.get("aside", 0.0)) + float(v.get("weave", 0.0))
	var mid := a.lerp(b, float(v["t"]))
	if r.has("ramps") and not "--noramppush" in OS.get_cmdline_user_args():   # (a flyover's ramp stands on part of this road: the lane
		lo = _ramp_clear(r["ramps"], mid, left, lo)        #  edged over clear of its wall, the user 2026-12-27)
	var c := mid + left * lo + Vector3(0, LIFT, 0)
	v["pos"] = c
	v["fwd"] = flat
	c += v.get("off", Vector3.ZERO)
	if v.has("ease"):                                      # (out of a U-turn: the last few cm to the lane, eased away)
		c += v["ease"]
		v["ease"] = (v["ease"] as Vector3) * 0.93
		if (v["ease"] as Vector3).length() < 0.01:
			v.erase("ease")
	var dt := maxf(_dt, 0.001)
	var hd: Vector3 = v.get("hd", flat)
	var turn_rate := 0.0
	if _old_turn:
		hd = flat
	else:
		var was := hd
		c = _steer(v, c, flat, dt)
		hd = v["hd"]
		v["pos"] = c - (v.get("off", Vector3.ZERO) as Vector3)
		turn_rate = signf(was.cross(hd).y) * was.angle_to(hd) / maxf(dt, 0.001)
	v["hd"] = hd
	var basis := Basis.looking_at(-hd, Vector3.UP).rotated(Vector3.UP, float(v.get("yaw", 0.0)))
	var pitch := atan2(b.y - a.y, Vector2(b.x - a.x, b.z - a.z).length())
	basis = basis.rotated(left, -pitch) if absf(pitch) < 0.3 else basis
	if v.has("crash") and is_inside_tree():            # (knocked off its line: on the ground where it is, not the road's
		var off_now: Vector3 = v.get("off", Vector3.ZERO)  #  height carried sideways: it hung over the kerb or sank)
		if off_now.length() < 0.05 and absf(float(v.get("yaw", 0.0))) < 0.01 and float(v["stunned"]) <= 0.0:
			v.erase("crash")
		else:
			var q := PhysicsRayQueryParameters3D.create(c + Vector3.UP * 2.5, c + Vector3.DOWN * 3.0)
			var ex: Array[RID] = [(v["body"] as CollisionObject3D).get_rid()]
			if player is CollisionObject3D:
				ex.append((player as CollisionObject3D).get_rid())
			q.exclude = ex
			var hit := get_world_3d().direct_space_state.intersect_ray(q)
			if not hit.is_empty() and (hit["normal"] as Vector3).y > 0.7:
				c.y = (hit["position"] as Vector3).y + LIFT - 0.09
				var up_n := basis.y.lerp(hit["normal"] as Vector3, 0.8).normalized()
				var tilt := Quaternion(basis.y.normalized(), up_n)
				basis = Basis(tilt) * basis
	_sway(v, turn_rate)
	if optimise and bool(v.get("far", false)) and (_tick + int(v.get("slot", 0))) % FAR_EVERY != 0:
		return                                                # (far off: where it is, kept every tick; its body moved
	var body: AnimatableBody3D = v["body"]                    #  a tick in FAR_EVERY, too far to see the difference)
	body.global_transform = Transform3D(basis, c)


## From its front axle to its back one (the middle of a lorry's two), in metres.
static func _wheelbase(wheels: Array, length: float) -> float:
	var f := 0.0
	var b := 0.0
	var nb := 0
	for w in wheels:
		if w[3]:
			f = (w[1] as Vector3).z
		else:
			b += (w[1] as Vector3).z
			nb += 1
	return f - b / nb if nb > 0 and f > 0.0 else length * 0.6


## The point in its lane `dist` metres further on, round the next corner too once it has chosen its way there: the two
## lanes run to where they cross, short of the junction's middle turning left, past it turning right.
func _lane_ahead(v: Dictionary, dist: float) -> Vector3:
	var r: Dictionary = v["road"]
	var p: PackedFloat32Array = r["p"]
	var d: int = v["dir"]
	var i: int = v["i"]
	var t: float = v["t"]
	var side := float(v.get("aside", 0.0)) - float(v.get("pass", 0.0)) + float(v.get("weave", 0.0))
	var lane := _lane(r) + side
	var pts := PackedVector2Array([Vector2((v["pos"] as Vector3).x, (v["pos"] as Vector3).z)])
	var way := Vector2((v["fwd"] as Vector3).x, (v["fwd"] as Vector3).z)
	var left := dist + 12.0
	for hop in 2:
		var n := p.size() / 3
		var first := true
		while i + d >= 0 and i + d < n and left > 0.0:
			var a := _pt(p, i)
			var b := _pt(p, i + d)
			var f := Vector2(b.x - a.x, b.z - a.z)
			var L := f.length()
			i += d
			if L < 0.01:
				t = 0.0
				continue
			var w := f / L
			var q := Vector2(a.x, a.z) + Vector2(w.y, -w.x) * lane      # (where this one's lane starts)
			if hop > 0 or not first:
				var x := way.cross(w)
				var from := pts[pts.size() - 1]
				if absf(x) > 0.2:                                       # (a corner: on to, or back to, where they cross)
					var s := (q - from).cross(w) / x
					if absf(s) < 12.0:
						pts[pts.size() - 1] = from + way * s
				elif hop > 0:
					pts.append(q)
			pts.append(q + f)
			way = w
			left -= L * (1.0 - t)
			t = 0.0
			first = false
		if hop > 0 or left <= 0.0 or not is_same(v.get("pick_road"), r) or (v.get("pick", []) as Array).is_empty():
			break
		var o: Array = v["pick"]
		p = o[1]["p"]
		d = o[2]
		i = o[3]
		lane = _lane(o[1]) + side
	for k in pts.size() - 1:
		var g := pts[k].distance_to(pts[k + 1])
		if dist <= g and g > 0.001:
			var m := pts[k].lerp(pts[k + 1], dist / g)
			return Vector3(m.x, 0, m.y)
		dist -= g
	var e := pts[pts.size() - 1] + way * dist
	return Vector3(e.x, 0, e.y)


## Where it stands and points, driven as a vehicle is (the user, 2026-12-24: "moving in traffic should be like using
## wheels turning and realistic, not object moving"): the front wheels turned towards its lane a little way ahead, no
## further than they go and no faster than hands turn them; the back wheels follow, never sideways, so it swings round
## a corner on its own wheelbase. `c` is its place in the lane, that the rest of this file goes by: it keeps up with it.
var _st_err := 0.0                                        # (testing: the furthest it has been off its place, --turnstat)
var _st_reset := 0
var _st_on := "--turnstat" in OS.get_cmdline_user_args()
var _st_trace := "--steertrace" in OS.get_cmdline_user_args()   # (testing: every vehicle's track, to draw)
var _st_n := 0
var _st_off := 0
func _steer(v: Dictionary, c: Vector3, flat: Vector3, dt: float) -> Vector3:
	var off: Vector3 = v.get("off", Vector3.ZERO)
	var lane := c - off
	if _ov_on:
		v["lane_at"] = lane
	var adv := float(v.get("adv", 0.0))
	v["adv"] = 0.0
	var wb: float = v.get("wb", 2.4)
	var hd: Vector3 = v.get("hd", flat)
	var at: Vector3 = v.get("rp", lane)
	if v.has("placed"):                                    # (a U-turn or a petrol bunk's forecourt had it till now)
		v.erase("placed")
		var xf: Transform3D = (v["body"] as Node3D).global_transform
		at = xf.origin
		hd = Vector3(xf.basis.z.x, 0, xf.basis.z.z).normalized()
	var err := Vector2(lane.x - at.x, lane.z - at.z).length()
	if not v.has("rp") or err > 7.0 or bool(v.get("far", false)):
		if err > 7.0 and v.has("rp") and not bool(v.get("far", false)):
			_st_reset += 1
		v["rp"] = lane
		v["hd"] = flat
		v["steer"] = 0.0
		return c
	if _st_on:
		_st_err = maxf(_st_err, err)
		_st_n += 1
		_st_off += 1 if err > 1.2 else 0
		if err > 2.5 and int(v.get("st_t", -999)) < _tick - 60:
			v["st_t"] = _tick
			print("OFFLANE %s %.1f m, speed %.1f steer %.2f heading off %d deg, wb %.1f, t %.2f i %d of %d road w %.1f, pick %s aside %.1f pass %.1f ease %s near %d" % [v["kind"], err, float(v["speed"]),
				float(v.get("steer", 0.0)), roundi(rad_to_deg(hd.angle_to(flat))), wb, float(v["t"]), int(v["i"]), (v["road"]["p"] as PackedFloat32Array).size() / 3, _lane(v["road"]),
				is_same(v.get("pick_road"), v["road"]), float(v.get("aside", 0.0)), float(v.get("pass", 0.0)), v.has("ease"), roundi(at.distance_to(get_viewport().get_camera_3d().global_position))])
	var steer := float(v.get("steer", 0.0))
	var ds := 0.0
	if adv > 0.00001:
		var room := clampf((float(v.get("gap", 99.0)) - 4.0) / 8.0, 0.0, 1.0)      # (no hurrying up behind another)
		ds = adv * clampf(1.0 + 0.3 * (lane - at).dot(hd), 0.4, 1.0 + 0.6 * room)
		var back := at - hd * wb * 0.5
		var see := clampf(wb * 0.8 + float(v["speed"]) * 0.4, 3.2, 11.0)
		var to := _lane_ahead(v, maxf(see - wb * 0.5, 1.0)) - back
		var want := atan(2.0 * wb * (to.x * hd.z - to.z * hd.x) / maxf(to.x * to.x + to.z * to.z, 1.0))
		var most := 0.75 if v["kind"] in ["auto", "bus", "lorry"] else 0.65
		steer = move_toward(steer, clampf(want, -most, most), dt * 1.8)
		var turn := ds * tan(steer) / wb
		hd = hd.rotated(Vector3.UP, turn).normalized()
		at = back + hd * (ds + wb * 0.5)
	at.y = lane.y
	if _st_trace and _tick % 6 == 0:
		var rd: Dictionary = v["road"]
		print("TRACE %d %s %.2f %.2f %.3f %.3f %.2f %.2f %.2f %.2f" % [(v["body"] as Object).get_instance_id() % 100000, v["kind"], at.x, at.z, atan2(hd.x, hd.z), steer, lane.x, lane.z, float(v["speed"]), float(rd.get("w", 6.0))])
	v["rp"] = at
	v["hd"] = hd
	v["steer"] = steer
	_roll(v, ds, steer)
	return at + off


## Its wheels: rolled as far as it went, the front ones turned as it steers.
func _roll(v: Dictionary, ds: float, steer: float) -> void:
	var wheels: Array = v.get("wheels", [])
	if wheels.is_empty() or (absf(ds) < 0.00001 and absf(steer - float(v.get("steer_was", 0.0))) < 0.001):
		return
	v["steer_was"] = steer
	var gone := fposmod(float(v.get("gone", 0.0)) + ds, 1000.0)
	v["gone"] = gone
	for w in wheels:
		var b := Basis(Vector3.RIGHT, fposmod(gone / float(w[2]), TAU))
		(w[0] as Node3D).transform = Transform3D(Basis(Vector3.UP, steer) * b if w[3] else b, w[1])


## The same where its path is laid out for it (a U-turn, a forecourt): the wheels as that path has them.
func _roll_along(v: Dictionary, xf: Transform3D) -> void:
	var was: Transform3D = (v["body"] as Node3D).global_transform
	var ds := (xf.origin - was.origin).dot(xf.basis.z)
	v["placed"] = true
	if absf(ds) > 2.0:
		return
	var steer := float(v.get("steer_was", 0.0))
	if absf(ds) > 0.002:
		var turn := was.basis.z.signed_angle_to(xf.basis.z, Vector3.UP)
		steer = lerpf(steer, clampf(atan(float(v.get("wb", 2.4)) * turn / ds), -0.7, 0.7), 0.25)
	_roll(v, ds, steer)


## The body on its springs (drawn only: the collision box stays level): it leans out of a turn (the faster and the
## tighter, the more), dips its nose braking and squats pulling away, and settles back; a bus or a lorry more slowly
## and further, an auto rocking quicker.
func _sway(v: Dictionary, turn_rate: float) -> void:
	var vis: Node3D = v.get("vis")
	if vis == null:
		var bd: Node3D = v["body"]
		if bd.get_child_count() < 2:
			return
		vis = bd.get_child(1) as Node3D
		v["vis"] = vis
		v["vis0"] = vis.transform
	var dt := get_physics_process_delta_time()
	if v.has("rockv") or v.has("rock"):                # (the blow's rock: a damped spring, about 1.4 Hz)
		var rk := float(v.get("rock", 0.0))
		var rv := float(v.get("rockv", 0.0))
		rv += (-rk * 78.0 - rv * 4.5) * dt
		rk += rv * dt
		if absf(rk) < 0.0005 and absf(rv) < 0.003:
			v.erase("rock")
			v.erase("rockv")
		else:
			v["rock"] = rk
			v["rockv"] = rv
	if bool(v.get("far", false)) and not v.has("rock"):
		return
	var spd: float = v["speed"]
	var acc := (spd - float(v.get("spd0", spd))) / maxf(dt, 0.001)
	v["spd0"] = spd
	var heavy: bool = v["kind"] in ["bus", "lorry"]
	var soft := 1.8 if heavy else (1.4 if v["kind"] == "auto" else 1.0)
	var want_roll := clampf(spd * turn_rate * 0.011 * soft, -0.07, 0.07)       # (lateral g · roll per g; out of the turn)
	var want_pitch := clampf(-acc * 0.006 * soft, -0.035, 0.035)               # (braking: the nose down)
	var k := 1.0 - exp(-dt * (4.0 if heavy else 7.0))
	v["roll"] = lerpf(float(v.get("roll", 0.0)), want_roll, k)
	v["pit"] = lerpf(float(v.get("pit", 0.0)), want_pitch, k)
	var t0: Transform3D = v["vis0"]
	var pivot := Vector3(0, 0.3, 0)                                            # (about its wheels' height, not its roof)
	var rot := Basis(Vector3.FORWARD, float(v["roll"]) + float(v.get("rock", 0.0))) * Basis(Vector3.RIGHT, float(v["pit"]))
	vis.transform = Transform3D(rot * t0.basis, pivot + rot * (t0.origin - pivot))
	if "--turnstat" in OS.get_cmdline_user_args() and (v["body"] as Node3D).global_position.distance_to(get_viewport().get_camera_3d().global_position) < 120.0:
		_ts_worst = maxf(_ts_worst, absf(turn_rate) * dt)
		_ts_n += 1
		if absf(turn_rate) * dt > deg_to_rad(3.0):
			_ts_snaps += 1


var _ts_worst := 0.0
var _old_turn := "--oldturn" in OS.get_cmdline_user_args()   # (testing: turned as before, to compare)
var _ts_n := 0
var _ts_snaps := 0
var _ts_t := 0.0


## Where to go at the end of this piece: another road meeting here (not straight back), mostly the straightest,
## big roads preferred; at a dead end, turn round.
func _next(v: Dictionary) -> bool:
	var r: Dictionary = v["road"]
	var p: PackedFloat32Array = r["p"]
	var n := p.size() / 3
	var idx := n - 1 if int(v["dir"]) > 0 else 0
	var o: Array = v["pick"] if is_same(v.get("pick_road"), r) else _choose(v)
	v.erase("pick_road")
	if o.is_empty():
		if int(r["o"]) == 1:
			return false
		if v.has("uturn"):
			return false
		# (where you might see it, within 150 m: turned round as a car does, _start_uturn; out of sight, or where the
		#  road is only cut by the edge of what's loaded, far off: round at once, as before, unseen)
		var me2: Vector3 = player.global_position if player else v["pos"]
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		var seen: bool = (cam == null or cam.is_position_in_frustum(v["pos"])) and (v["pos"] as Vector3).distance_to(me2) < 150.0
		if seen or v.get("test_uturn", false):
			var now_ms := Time.get_ticks_msec()
			if now_ms >= int(v.get("ut_retry", 0)):         # (blocked: tried again each second, not each step)
				if _start_uturn(v):
					v.erase("ut_retry")
					return false
				v["ut_retry"] = now_ms + 1000
			v["stuck_t"] = float(v.get("stuck_t", 0.0)) + 0.1   # (it doesn't fit: a while, then round when unseen)
			if float(v["stuck_t"]) < 20.0:
				return false
			stats["uturn_fallback"] += 1
		else:
			stats["uturn_unseen"] = int(stats.get("uturn_unseen", 0)) + 1
		v.erase("stuck_t")
		v["dir"] = -int(v["dir"])
		v["i"] = idx
		v["t"] = 0.0
		v.erase("rp")                                       # (put round at once: not driven there, _steer)
		v["replan"] = true
		v["replan_t"] = 0.0
		return true
	var here := _pt(p, idx)
	var r2: Dictionary = o[1]
	var start := _pt(r2["p"], int(o[3]))
	if here.distance_to(start) > 1.0 and not r.get("bridge", false):   # (across the junction to where it starts:
		var mid := here.lerp(start, 0.5)                                 #  a short piece of its own, _join_ends)
		var bp := PackedFloat32Array([here.x, here.y, here.z, mid.x, mid.y, mid.z, start.x, start.y, start.z])
		stats["bridges"] = int(stats.get("bridges", 0)) + 1
		stats["bridge_max"] = maxf(float(stats.get("bridge_max", 0.0)), snappedf(here.distance_to(start), 0.1))
		var bridge := {"p": bp, "c": r2["c"], "o": 1, "w": minf(float(r.get("w", 6.0)), float(r2.get("w", 6.0))),
			"node": r2["node"], "bridge": true, "lane_o": int(r2["o"])}
		v["road"] = bridge
		v["road_node"] = r2["node"]
		v["dir"] = 1
		v["i"] = 0
		v["t"] = 0.0
		v["pick"] = o
		v["pick_road"] = bridge
		v["turn_after"] = 2.0
		return true
	v["road"] = o[1]
	v["road_node"] = o[1]["node"]
	v["dir"] = o[2]
	v["i"] = o[3]
	v["t"] = 0.0
	v["turn_after"] = 2.0                                     # (the indicator a moment more, through the turn)
	return true


## Where to go at this piece's end (a road meeting there, not straight back; mostly the straightest, the big roads
## preferred): [weight, road, dir, start index], or [] at a dead end. Chosen ~30 m before (so it can indicate):
## v["pick"], and which way it turns, v["turn"] (+ left, - right).
func _choose(v: Dictionary) -> Array:
	var r: Dictionary = v["road"]
	var p: PackedFloat32Array = r["p"]
	var n := p.size() / 3
	var at_end: bool = int(v["dir"]) > 0
	var idx := n - 1 if at_end else 0
	var here := _pt(p, idx)
	var last_dir := here - _pt(p, idx - int(v["dir"]))
	last_dir = Vector3(last_dir.x, 0, last_dir.z).normalized()
	var opts: Array = []
	var nid: int = r.get("_n1" if at_end else "_n0", -1)     # (its junction: every piece with an end there; a piece of a
	var cands: Array = []                                    #  tile just loaded, before the worker's graph is in: the ends
	if nid >= 0 and nid < _node_ends.size():                 #  within a metre, as before)
		cands = _node_ends[nid]
	else:
		var key := Vector2i(roundi(here.x), roundi(here.z))
		for dk in DKS:
			cands.append_array(ends.get(key + dk, []))
	if true:
		for c in cands:
			var r2: Dictionary = c[0]
			if is_same(r2, r):
				continue
			var dir2 := -1 if c[1] else 1                    # leaving from that end
			if int(r2["o"]) == 1 and dir2 < 0:
				continue
			var p2: PackedFloat32Array = r2["p"]
			var i2: int = 0 if dir2 > 0 else p2.size() / 3 - 1
			if _pt(p2, i2).distance_to(here) > BRIDGE_MAX:
				continue                                         # (a junction joined wider than a junction: not across it)
			var out := _pt(p2, i2 + dir2) - _pt(p2, i2)
			out = Vector3(out.x, 0, out.z).normalized()
			var straight: float = out.dot(last_dir)
			if straight < -0.6:
				continue
			var w := (1.0 + 3.0 * maxf(straight, 0.0)) * float(BIG.get(r2["c"], 1.0))
			opts.append([w, r2, dir2, i2, last_dir.cross(out).y])
	
	# The plan's next piece, if it's on offer (the planner allows only what's offered here: _plan). Not on offer (a
	# piece unloaded, a junction joined differently): the plan is dropped and a new one made from here (_route_think).
	var pick: Array = []
	var route_matched := false
	if v.has("plan"):
		var plan: Array = v["plan"]
		var k: int = v["plan_i"]
		if k < plan.size():
			var want: Array = plan[k]
			for o in opts:
				if is_same(o[1], want[0]) and int(o[2]) == int(want[1]):
					pick = o
					route_matched = true
					break
			if route_matched:
				v["plan_i"] = k + 1
				stats["on_plan"] += 1
			else:
				stats["off_plan"] += 1
				v.erase("plan")
				v["replan"] = true
				v["replan_t"] = 0.0
	if not route_matched:
		# Fallback to original weighted random selection
		if not opts.is_empty():
			var total := 0.0
			for o in opts:
				total += o[0]
			var roll := _rng.randf() * total
			pick = opts[opts.size() - 1]
			for o in opts:
				roll -= o[0]
				if roll <= 0.0:
					pick = o
					break
	
	v["pick"] = pick
	v["pick_road"] = r
	v["turn"] = (-1.0 if float(pick[4]) < 0.0 else 1.0) if not pick.is_empty() and absf(float(pick[4])) > 0.35 else 0.0
	return pick


## You hit one: it is shoved the way you pushed it, as much as the two masses share it (a bus barely moves, an
## auto is knocked aside and spun), slides to a stop on its tyres, and its driver waits a few seconds before
## easing back into the lane. `vel` is your velocity just before, `normal` the way it pushed you back. Returns
## the speed your vehicle keeps along the hit (the share of a bodies-together crash), or −1 if it wasn't one of ours.
func struck(body: Object, vel: Vector3, normal: Vector3, my_mass: float, at := Vector3.ZERO) -> float:
	for v in vehicles:
		if v["body"] != body:
			continue
		var m: float = MASS.get(v["kind"], 1200.0)
		var n := Vector3(-normal.x, 0, -normal.z).normalized()        # (it goes the other way)
		var theirs: Vector3 = (v["fwd"] as Vector3) * float(v["speed"]) + (v["push"] as Vector3)
		var closing := maxf((vel - theirs).dot(n), 0.0)
		var common := closing * my_mass / (my_mass + m)                  # (a crumpling hit: they move off together)
		if common < 0.2:
			return -1.0
		v["push"] = theirs + n * common * 1.1                            # (a little faster: they part)
		var arm: Vector3 = v["fwd"]                                      # off-centre hits spin it
		var lever := 1.0                                                  # (where the blow lands along it: at its middle a
		if at != Vector3.ZERO and not "--oldcrash" in OS.get_cmdline_user_args():   #  shove, no spin; at an end, the most)
			var rel := at - (body as Node3D).global_position
			lever = clampf(rel.dot(arm) / maxf(float(v["half"]) * 0.7, 0.5), -1.0, 1.0)
		v["spin"] = clampf(float(v["spin"]) + arm.cross(n).y * common * 0.25 * lever, -2.0, 2.0)
		v["stunned"] = maxf(float(v["stunned"]), 3.0 + minf(closing, 10.0) * 0.4)
		v["speed"] = 0.0
		if not "--oldcrash" in OS.get_cmdline_user_args():     # (it rocks on its springs away from the blow: a light
			var lean := float({"auto": 0.09, "bike": 0.05}.get(v["kind"], 0.035))   #  three-wheeler most; the user 2026-12-27)
			var side := signf((v["fwd"] as Vector3).cross(Vector3.UP).dot(n))   # (+: shoved to its right)
			v["rockv"] = float(v.get("rockv", 0.0)) + side * minf(common, 8.0) * lean
			v["crash"] = true
		print("TRAFFIC struck %s: shoved %.1f m/s, spin %.2f rad/s" % [v["kind"], (v["push"] as Vector3).length(), v["spin"]])
		return theirs.dot(n) + common * 0.9
	return -1.0


## Its dented meshes (dents.gd keeps the originals there).
func dents_of(body: Object) -> Dictionary:
	for v in vehicles:
		if v["body"] == body:
			return v["dents"]
	return {}


func is_vehicle(body: Object) -> bool:
	for v in vehicles:
		if v["body"] == body:
			return true
	return false


## Is his car (driven, or left where he got out) up against this vehicle?
func _against_him(v: Dictionary) -> bool:
	var c: Node3D = player if _player_car() else _left_car(false)
	if c == null or "--oldsink" in OS.get_cmdline_user_args():
		return false
	var body: Node3D = v["body"]
	var rel := body.global_basis.inverse() * (c.global_position - body.global_position)
	var turn := absf(body.global_basis.z.dot(c.global_basis.z))        # (1: the same way, 0: across)
	var half := _mine_half(c)
	var wide := 1.0
	return absf(rel.z) < float(v["half"]) + lerpf(wide, half, turn) + 0.3 \
		and absf(rel.x) < float(v["w"]) + lerpf(half, wide, turn) + 0.3 and absf(rel.y) < 3.0


## After a hit: the shove slides out (tyres, about 0.7 g sideways), then the offset eases back.
func _knocked(v: Dictionary, delta: float) -> bool:
	var push: Vector3 = v["push"]
	var off: Vector3 = v["off"]
	if push.length() > 0.01 or absf(float(v["spin"])) > 0.01:
		var fwd: Vector3 = v["fwd"]
		var along := push.dot(fwd)                                        # (forward: on along its road)
		if along > 0.0:
			_advance(v, along * delta)
			off += (push - fwd * along) * delta
		else:
			off += push * delta
		v["yaw"] = float(v["yaw"]) + float(v["spin"]) * delta
		v["push"] = push.move_toward(Vector3.ZERO, (7.0 if "--oldcrash" in OS.get_cmdline_user_args() else 9.0) * delta)
		v["spin"] = move_toward(float(v["spin"]), 0.0, 3.0 * delta)
		v["off"] = off
		v["speed"] = 0.0
		_place(v)
		return true
	if float(v["stunned"]) > 0.0:
		v["stunned"] = float(v["stunned"]) - delta
		v["speed"] = 0.0
		_place(v)
		if float(v["stunned"]) <= 0.0 and v.has("out"):        # (back in: on his way)
			if is_instance_valid(v["out"]):
				v["out"].queue_free()
			v.erase("out")
			var seat := (v["body"] as Node).find_child("Driver", true, false) as Node3D
			if seat:
				seat.visible = true
		return true
	if (off.length() > 0.01 or absf(float(v["yaw"])) > 0.01) and _against_him(v):   # (his car beside it, in the way: it
		v["speed"] = 0.0                                                    #  waits; it went back through his car and
		_place(v)                                                           #  pressed it into the road, 2026-12-26)
		return true
	if off.length() > 0.01 or absf(float(v["yaw"])) > 0.01:              # back into the lane as it moves off
		var k := minf(1.0, delta * 0.6)
		v["off"] = off.lerp(Vector3.ZERO, k).move_toward(Vector3.ZERO, delta * 0.3)
		v["yaw"] = move_toward(lerpf(float(v["yaw"]), 0.0, k), 0.0, delta * 0.1)
	return false


func _drive(v: Dictionary, delta: float, me: Vector3, think := true) -> void:
	_aside_step(v, delta, me)
	if _knocked(v, delta):
		return
	if v.has("visit"):                                    # (at the petrol bunk: off the road, its own path)
		_visit(v, delta)
		return
	if v.has("uturn"):                                    # (turning round at a dead end: every step, its own path)
		var u: Dictionary = v["uturn"]
		if not _check_uturn_gap(v):                       # (someone where it's going: wait; a stand-off broken: out of
			u["waited"] = float(u.get("waited", 0.0)) + delta   #  sight after 12 s, in sight after 30, round at once)
			v["speed"] = 0.0
			var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
			var seen: bool = cam != null and cam.is_position_in_frustum(v["pos"])
			if float(u["waited"]) > (UTURN_MAX_WAIT if seen else 12.0):
				stats["uturn_blocked"] = int(stats.get("uturn_blocked", 0)) + 1
				_uturn_abort_flip(v)
			return
		_uturn_step(v, delta)
		return
	if think:
		_maybe_bunk(v)
		
		# Handle wait time for bus stops, taxi stands, auto stands
		if float(v.get("wait", 0.0)) > 0.0:
			v["wait"] = float(v["wait"]) - delta
			var cr := _creep_aside(v)                     # (honked at while it waits: it rolls over to the kerb)
			v["target"] = cr
			if cr > 0.0:
				_move(v, cr, delta)
			else:
				v["speed"] = 0.0
				_place(v)
			return
		
		_route_think(v, delta * float(v.get("every", 1.0)))   # (a plan when it has none; arriving)
	if not think:
		var i0: int = v["i"]
		if i0 != (int((v["road"]["p"] as PackedFloat32Array).size() / 3) - 1 if int(v["dir"]) > 0 else 0):
			_move(v, float(v["target"]), delta)
			return
	var r: Dictionary = v["road"]
	var p: PackedFloat32Array = r["p"]
	var n := p.size() / 3
	var dd: Dictionary = v["d"]
	var target: float = CRUISE.get(r["c"], 8.0) * (0.75 if v["kind"] in ["bus", "lorry", "auto"] else 1.0) * (1.0 - 0.2 * wet) \
		* float(dd["cruise"])
	var pos: Vector3 = v["pos"]
	var fwd: Vector3 = v["fwd"]
	# the road ahead: slow for the end of the piece when it bends
	var to_end := 0.0
	var i: int = v["i"]
	var last := n - 1 if int(v["dir"]) > 0 else 0
	if i == last:
		_place(v)
		if not _next(v):
			return
		r = v["road"]
		p = r["p"]
		n = p.size() / 3
		i = v["i"]
		last = n - 1 if int(v["dir"]) > 0 else 0
	to_end = _pt(p, i).distance_to(_pt(p, i + int(v["dir"]))) * (1.0 - float(v["t"]))
	var k := i + int(v["dir"])
	while k != last and to_end < 40.0:
		to_end += _pt(p, k).distance_to(_pt(p, k + int(v["dir"])))
		k += int(v["dir"])
	if to_end < 30.0 and not is_same(v.get("pick_road"), r):          # (the way it'll go, chosen now: the indicator on)
		_choose(v)
	if not is_same(v.get("pick_road"), r) and float(v.get("turn_after", 0.0)) <= 0.0:
		v["turn"] = 0.0
	v["turn_after"] = maxf(float(v.get("turn_after", 0.0)) - delta * (float(v.get("every", THINK_EVERY)) if think else 1.0), 0.0)
	if to_end < 18.0:                                     # (a bus or lorry slower into the turn: its size)
		target = minf(target, (6.0 + to_end * 0.35) * float(DYN.get(v["kind"], [0, 0, 1.0])[2]))
	# vehicles and you ahead in my lane
	var gap := 999.0
	var blocker = null
	var side := Vector3(fwd.z, 0, -fwd.x)
	var spd0: float = v["speed"]
	var look_m := maxf(12.0, spd0 * float(dd["look"]))
	for o in _near(_veh_grid, pos):
		if o == v:
			continue
		var rel: Vector3 = o["pos"] - pos
		var along := rel.dot(fwd)
		var tie := along > -0.5 and along <= 0.0 and (v["body"] as Object).get_instance_id() > (o["body"] as Object).get_instance_id()
		if (along > 0.0 or tie) and along < 40.0 and absf(rel.dot(side)) < 1.2 + float(o.get("w", 0.9)) + float(v.get("w", 0.9)) * 0.3:
			var g := along - float(o["half"]) - float(v["half"]) - (9.0 + _ut_backing(o) if o.has("uturn") else 0.0)   # (one turning round:
			#  kept clear of where it will back into)
			if g < gap:
				gap = g
				blocker = o
			continue
		# across my way at a junction: a vehicle coming over it. Where our two lines meet, who's there first? The
		# later one gives way (it waits for the other to be by), never both into the same place.
		var ofwd: Vector3 = o["fwd"]
		if absf(ofwd.dot(fwd)) > 0.6 or along < 0.0 or along > look_m + 10.0:
			continue
		var den := fwd.x * ofwd.z - fwd.z * ofwd.x
		if absf(den) < 0.05:
			continue
		var d0: Vector3 = o["pos"] - pos
		var tm := (d0.x * ofwd.z - d0.z * ofwd.x) / den           # (along my way to the crossing point, m)
		var to := (d0.x * fwd.z - d0.z * fwd.x) / den             # (along its way, m; negative: it's past it)
		if tm < 0.0 or tm > look_m + 6.0 or to < -float(o["half"]) - 2.0 or to > 30.0:
			continue
		var my_t := tm / maxf(spd0, 1.0)
		var its_t := maxf(to, 0.0) / maxf(float(o["speed"]), 0.5)
		if to < 2.5 or my_t > its_t - 0.3:                       # (it's there first, or it's in it now: I wait)
			var g2 := tm - 4.0 - float(v["half"])
			if g2 < gap:
				gap = g2
	for o in _near(_veh_grid, pos):                           # any other way two would meet in the next 1.5 s (a bus
		if o == v or ((o["pos"] as Vector3) - pos).length() > 25.0:   # swinging round a corner, one turning across): the
			continue                                              # one with the lesser claim waits for it to clear
		var tw := _will_meet(v, o)
		if tw >= 0.0 and (_claim(v) < _claim(o) or float(o["speed"]) < 1.0):   # (one standing in the way: always)
			gap = minf(gap, 0.0 if tw <= 1.6 else maxf(0.0, spd0 * tw - 2.0))   # (soon: stop and let it by)
	if to_end < 30.0:                                         # round the corner: one standing just past my road's end
		var endp := _pt(p, last)                              # (out of the straight line I look along)
		for o in _near(_veh_grid, endp):
			if o == v:
				continue
			var de := Vector2((o["pos"] as Vector3).x - endp.x, (o["pos"] as Vector3).z - endp.z).length()
			if de < 9.0 and ((o["pos"] as Vector3) - pos).dot(fwd) > -2.0 and float(o["speed"]) < 2.0:
				gap = minf(gap, to_end + de - float(o["half"]) - float(v["half"]))
	for pp in _peds:                                          # someone crossing in front of me: I stop for them
		var relq: Vector3 = (pp as Vector3) - pos
		var aq := relq.dot(fwd)
		if aq > 0.0 and aq < look_m + 8.0 and absf(relq.dot(side)) < float(v.get("w", 0.9)) + 1.6:
			gap = minf(gap, aq - float(v["half"]) - 1.5)
	var relp := me - pos
	var alongp := relp.dot(fwd)
	var latp := absf(relp.dot(Vector3(fwd.z, 0, -fwd.x)))
	var in_car := _player_car()
	if in_car and alongp > 0.0 and alongp < 30.0 and (player.call("forward") as Vector3).dot(fwd) < -0.5 \
			and latp < float(v["w"]) + 1.85:              # (him over the middle into my half: not just passing)
		v["mw"] = maxf(float(v.get("mw", 0.0)), 2.0)       # (him coming at me in my half, overtaking: over to my kerb,
		if latp < float(v["w"]) + 1.25:                      #  onto the shoulder if need be, and by him slowly; not
			gap = minf(gap, alongp - 2.4 - float(v["half"]))     #  nose to nose in the middle of the road, both stopped)
		else:
			target = minf(target, 2.5 + maxf(alongp - 8.0, 0.0) * 0.4)
	elif alongp > 0.0 and alongp < 40.0 and latp < (float(v["w"]) + 1.25 if in_car else 2.4):
		gap = minf(gap, alongp - (_mine_half(player) + 1.0 if in_car else 2.4) - float(v["half"]))   # (his car's own
	var left_car := _left_car()                            #  length behind him, not its middle: the user, 2026-12-22)
	if left_car:                                           # his own vehicle, left where he got off: solid to them too
		var relc := left_car.global_position - pos         # (they drove through it: "they are getting into vehicles")
		var alc := relc.dot(fwd)
		var hc := _mine_half(left_car)
		if alc > -hc and alc < 40.0 and absf(relc.dot(Vector3(fwd.z, 0, -fwd.x))) < float(v["w"]) + (0.5 if hc < 1.5 else 1.0) + 0.35:
			gap = minf(gap, alc - hc - float(v["half"]) - 1.0)
	if not "--oldparkstop" in OS.get_cmdline_user_args():   # a parked lorry, car or auto in my lane ahead: stop short of it
		var pg := _parked_ahead(v, pos, fwd)              # and go round when the other way is clear (they drove into the
		if pg < gap:                                      # lorries parked both sides of a narrow street: the user,
			gap = pg                                      # 2026-12-28)
	if gap < 40.0:                                        # (as far behind as this driver keeps: a time gap)
		target = minf(target, maxf(0.0, (gap - 3.0) / float(dd["headway"])))
		var can_brake: float = float(DYN.get(v["kind"], [2.0, 5.0, 1.0])[1]) * float(dd["brake"]) * 1.6
		target = minf(target, sqrt(2.0 * can_brake * maxf(gap - 2.0, 0.0)))   # (never faster than it can stop in)
	_pass(v, blocker, gap, delta * (THINK_EVERY if think else 1.0))
	# red (or amber, if not already committed) signals facing me, just ahead
	# Phase 1.4: Junction yield - check for cross traffic at un-signalized junctions
	var junction_gap := _check_junction_yield(v, pos, fwd, side, look_m, delta)
	if junction_gap >= 0.0:
		gap = minf(gap, junction_gap)
	# Phase 1.4: Signal coordination - adjust target speed for green wave
	var coordinated_target := _apply_signal_coordination(v, pos, fwd, target, delta)
	if coordinated_target >= 0.0:
		target = minf(target, coordinated_target)

	for s in _near(sig_grid, pos):
		var sp: Vector3 = s[0]
		var rel2: Vector3 = sp - pos
		var ahead2 := rel2.dot(fwd)
		if ahead2 < 2.0 or ahead2 > 30.0 or absf(rel2.dot(Vector3(fwd.z, 0, -fwd.x))) > 12.0:
			continue
		var face := Vector3(sin(float(s[1])), 0, cos(float(s[1])))
		if face.dot(fwd) > -0.7:
			continue
		var st: int = Streamer.signal_state(float(s[2]))
		var amber_go: bool = bool(dd["amber"]) and ahead2 < 12.0 + spd0 * 0.6   # (too near to stop: on through it)
		if st == 2 or (st == 1 and not amber_go):
			target = minf(target, maxf(0.0, (ahead2 - 6.0) * 0.5))
	if target < 1.5 and not _red_ahead(v):               # (told to make way, standing: it rolls forward slowly as it
		target = maxf(target, minf(_creep_aside(v), maxf(0.0, (gap - 3.0) / float(dd["headway"]))))   #  steers over)
	if v.has("blind"):                                     # (testing: a driver who doesn't look: --traffictest's crashes)
		target = float(v["blind"])
	v["target"] = target
	v["gap"] = gap
	if gap < 1.0 and float(v["speed"]) < 3.0 and not v.has("blind"):   # (creeping up to the one ahead: stopped, not into it)
		v["speed"] = 0.0
	_move(v, target, delta)


## ---- making way for him: the horn, or him held up behind something that isn't moving ----
## A vehicle told to make way (v["mw"], seconds) eases over towards its own kerb (v["aside"], metres to its left,
## onto the shoulder if the road is narrow), and back into its lane once he's by. Stopped at a bus stop or a stand it
## keeps its wait, by the kerb; a U-turn stand-off ends (it turns back the way it came); a driver sitting stunned
## after a knock gets going. Held up 12 s by one that still can't move and is out of sight: it's gone.
const MW_RANGE := 35.0
var _honk_seen := -1
var held := 0.0                                  # (seconds he's been stopped in his car)
var _mw_t := 0.0
var _test_noheld := false                       # (--horntest: the horn alone, him not counted as held up)
var _test_unseen := false                       # (--horntest: as if the camera looked away)
var tr_clock := 0.0                             # (seconds of traffic time: it falls behind when the frame rate does)


## His own vehicle when he's not in it (on foot, it left at the kerb or in the road), or null.
func _left_car(seen := true) -> Node3D:
	var city = get_parent()
	if city == null or not ("car" in city) or (_lc_off and seen):
		return null
	var c = city.car
	if c == null or not is_instance_valid(c) or c == player or not (c as Node3D).visible or not (c as Node3D).is_inside_tree():
		return null
	return c


## Half the length of his car or scooter (nose to its middle).
func _mine_half(c: Node3D) -> float:
	if c == null:
		return 1.2
	if c.get("two_wheeler") == true:
		return 1.0
	if not c.has_meta("half_len"):
		var h := 0.0
		for cs in c.find_children("*", "CollisionShape3D", false, false):
			var sh = (cs as CollisionShape3D).shape
			if sh is BoxShape3D:                     # (its boxes' farthest reach, nose or tail)
				h = maxf(h, absf((cs as CollisionShape3D).position.z) + (sh as BoxShape3D).size.z * 0.5)
		c.set_meta("half_len", h if h > 0.5 else 2.2)
	return float(c.get_meta("half_len"))


func _player_car() -> bool:
	return player != null and player.has_method("honk") and player.has_method("forward")


func _aside_step(v: Dictionary, delta: float, me: Vector3) -> void:
	var mw := float(v.get("mw", 0.0))
	var aside := float(v.get("aside", 0.0))
	if mw <= 0.0 and aside == 0.0:
		return
	if float(v.get("mw_react", 0.0)) > 0.0:              # (the driver hears it, looks, then moves: not all at once)
		v["mw_react"] = float(v["mw_react"]) - delta
		v["aside_v"] = 0.0
		return
	v["mw"] = maxf(mw - delta, 0.0)
	var want := 0.0
	if mw > 0.0:
		var r: Dictionary = v["road"]
		want = clampf(float(r["w"]) * 0.5 - _lane(r) - float(v["w"]) + 0.45, 0.0, 2.2)
	elif ((v["pos"] as Vector3) - me).length() < 9.0:     # (he's alongside: stay over till he's by)
		want = aside
	# A vehicle moves sideways only by steering as it rolls (the user 2026-12-21: after the horn they slid across,
	# stopped): a stopped one barely, a moving one up to ~0.3 m a metre (its wheels' angle), never faster than 1.1 m/s.
	var rate := clampf(0.06 + float(v["speed"]) * 0.3, 0.06, 1.1)
	var nxt := move_toward(aside, want, delta * rate)
	if aside > 0.05 and float(v["speed"]) > 0.3:          # (driving on by the kerb, a pole ahead: back towards the
		var reach := float(v["speed"]) * 1.0 + 1.0        #  lane in time, not into it; looked at here, halfway, and
		for k in 3:                                       #  a second on)
			if _side_blocked(v, 0.0, reach * float(k) / 2.0):
				v["aside"] = move_toward(aside, 0.0, delta * (4.0 if k == 0 else 2.5))
				v["mw"] = 0.0
				return
	if nxt > aside and _side_blocked(v, nxt - aside + 0.15):
		v["blocked_side"] = true                          # (a pole, a bench, a parked car, a wall: no further over)
		v["aside_v"] = 0.0
		return
	v["aside_v"] = (nxt - aside) / maxf(delta, 0.001)
	v["aside"] = nxt


## Something solid where the vehicle would be a little further to its left (or a little ahead) (parked cars, street furniture, walls;
## not other traffic, not the road or the footpath under it).
func _side_blocked(v: Dictionary, by: float, ahead := 0.0) -> bool:
	var body = v["body"]
	if not is_instance_valid(body):
		return false
	var q := PhysicsShapeQueryParameters3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(float(v["w"]) * 2.0 - 0.1, 1.0, float(v["half"]) * 2.0 - 0.2)
	q.shape = bx
	var f: Vector3 = v["fwd"]
	var left := Vector3(f.z, 0, -f.x)
	q.transform = Transform3D(Basis.looking_at(-f, Vector3.UP), (v["pos"] as Vector3) + left * by + f * ahead + Vector3.UP * 0.95)
	var ex: Array[RID] = [(body as CollisionObject3D).get_rid()]
	if player is CollisionObject3D:
		ex.append((player as CollisionObject3D).get_rid())
	q.exclude = ex
	for h in get_world_3d().direct_space_state.intersect_shape(q, 6):
		var c = h["collider"]
		if c != null and not (c as Object).has_meta("model"):   # (traffic bodies carry their model's name)
			return true
	return false


## Told to make way and not yet over by its kerb: the slow roll forward (m/s) it takes to steer there, a car can't
## step sideways; 0 if it needn't, can't (something solid or another vehicle just ahead) or the driver hasn't reacted.
func _creep_aside(v: Dictionary) -> float:
	if float(v.get("mw", 0.0)) <= 0.0 or float(v.get("mw_react", 0.0)) > 0.0 or float(v.get("stunned", 0.0)) > 0.0 \
			or bool(v.get("blocked_side", false)):
		return 0.0
	var r: Dictionary = v["road"]
	var want := clampf(float(r["w"]) * 0.5 - _lane(r) - float(v["w"]) + 0.45, 0.0, 2.2)
	if float(v.get("aside", 0.0)) >= want - 0.15:
		return 0.0
	var pos: Vector3 = v["pos"]
	var fwd: Vector3 = v["fwd"]
	for o in _near(_veh_grid, pos):
		if o == v:
			continue
		var rel: Vector3 = (o["pos"] as Vector3) - pos
		var ah := rel.dot(fwd)
		if ah > 0.0 and ah < float(v["half"]) + float(o["half"]) + 2.5 and absf(rel.dot(Vector3(fwd.z, 0, -fwd.x))) < 2.4:
			return 0.0
	if _side_blocked(v, 0.0, 1.5):
		return 0.0
	return 1.5


func _red_ahead(v: Dictionary) -> bool:
	var pos: Vector3 = v["pos"]
	var fwd: Vector3 = v["fwd"]
	for s in _near(sig_grid, pos):
		var rel2: Vector3 = (s[0] as Vector3) - pos
		var ahead2 := rel2.dot(fwd)
		if ahead2 < 2.0 or ahead2 > 40.0 or absf(rel2.dot(Vector3(fwd.z, 0, -fwd.x))) > 12.0:
			continue
		if Vector3(sin(float(s[1])), 0, cos(float(s[1]))).dot(fwd) <= -0.7 and Streamer.signal_state(float(s[2])) != 0:
			return true
	return false


func _make_way_scan(delta: float) -> void:
	tr_clock += delta
	if not _player_car():
		held = 0.0
		return
	var lv = player.get("linear_velocity")
	var spd: float = (lv as Vector3).length() if lv is Vector3 else 0.0
	held = held + delta if spd < 1.0 and not _test_noheld else 0.0
	var hk := int(player.get("last_honk_ms")) if player.get("last_honk_ms") != null else -1
	var honked := hk > 0 and hk != _honk_seen
	_honk_seen = hk
	_mw_t -= delta
	if not honked and (held < 3.0 or _mw_t > 0.0):
		return
	_mw_t = 0.5                                           # (held up: looked at twice a second)
	var me: Vector3 = player.global_position
	var pf: Vector3 = player.call("forward")
	pf = Vector3(pf.x, 0.0, pf.z).normalized()
	var ps := Vector3(pf.z, 0.0, -pf.x)
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var gone: Array = []
	for v in _near(_veh_grid, me):
		var rel: Vector3 = (v["pos"] as Vector3) - me
		var along := rel.dot(pf)
		if along < -3.0 or along > MW_RANGE or absf(rel.dot(ps)) > float(v["w"]) + 1.0 + (1.6 if honked else 0.6):
			continue                                      # (not in his way)
		if not honked and float(v["speed"]) > 1.0:
			continue                                      # (moving: it isn't what holds him)
		if not honked and _red_ahead(v) and not v.has("uturn"):
			continue                                      # (a queue at a red light: he waits like everyone)
		if float(v.get("mw", 0.0)) <= 0.0:
			v["mw_react"] = randf_range(0.35, 1.0) if honked else 0.2   # (a moment to hear it and look)
		v["mw"] = maxf(float(v.get("mw", 0.0)), 7.0)
		if v.has("uturn"):
			_uturn_abort_flip(v)
		if float(v["stunned"]) > 1.0 and not v.has("out"):
			v["stunned"] = 1.0
		if honked and float(v["wait"]) > 4.0:
			v["wait"] = 4.0                               # (the bus moves off a little sooner for the horn)
		if held > 12.0 and float(v["speed"]) < 0.5 and (_test_unseen or cam == null or not cam.is_position_in_frustum(v["pos"])):
			gone.append(v)
	for v in gone:
		stats["made_way_gone"] = int(stats.get("made_way_gone", 0)) + 1
		_remove(v)
	if honked:
		stats["honks"] = int(stats.get("honks", 0)) + 1


func _move(v: Dictionary, target: float, delta: float) -> void:
	var spd: float = v["speed"]
	var dy: Array = DYN.get(v["kind"], [2.0, 5.0, 1.0])
	var dd: Dictionary = v.get("d", DRIVERS["normal"])
	var brake: float = float(dy[1]) * float(dd["brake"])
	target = minf(target, float(v.get("chicane_slow", INF)))           # (by the barricades on a main road: road_chicanes.gd)
	if target < spd - 4.0:                                    # (a sudden need: harder, as hard as it can)
		brake *= 1.6
	var bend := absf(tan(float(v.get("steer", 0.0)))) / float(v.get("wb", 2.4))   # (no faster round than its tyres and
	if bend > 0.02:                                           #  passengers would have it: about a quarter g)
		target = minf(target, maxf(sqrt(2.6 / bend), 2.4))
	spd = move_toward(spd, target, delta * (brake if target < spd else float(dy[0]) * float(dd["accel"])))
	v["speed"] = spd
	_advance(v, spd * delta)
	_place(v)


## Round a vehicle stopped in my lane that isn't going anywhere (crashed, its driver out, broken down): after a few
## seconds behind it, out to the right as far as a lane, when nothing's coming the other way, by it, and back in.
func _pass(v: Dictionary, blocker, gap: float, dt: float) -> void:
	var want := 0.0
	var parked := float(v.get("park_gap", INF)) < 12.0 and absf(float(v.get("park_gap", INF)) - gap) < 0.5
	if parked or blocker != null and gap < 12.0 and float(blocker["speed"]) < 0.5 and float(blocker["stunned"]) > 0.0:
		v["held"] = float(v["held"]) + dt
		if float(v["held"]) > 3.0 and int(v["road"]["o"]) != 1 or float(v["held"]) > 3.0 and float(v["road"]["w"]) > 7.0:
			var clear := true
			var fwd: Vector3 = v["fwd"]
			for o in _near(_veh_grid, v["pos"]):           # (the other way, within 35 m: wait)
				if o != v and (o["fwd"] as Vector3).dot(fwd) < -0.6 and ((o["pos"] as Vector3) - (v["pos"] as Vector3)).dot(fwd) > -5.0 \
						and ((o["pos"] as Vector3) - (v["pos"] as Vector3)).length() < 35.0:
					clear = false
			if clear:
				want = 3.0
	elif float(v.get("pass", 0.0)) > 0.0 and (blocker != null and gap < 4.0 or float(v.get("park_side", 0.0)) > 0.0):
		want = float(v["pass"])                             # (still alongside it)
	else:
		v["held"] = 0.0
	v["pass"] = move_toward(float(v.get("pass", 0.0)), want, dt * 1.2)


## How far ahead (to its nearest end, less mine) a parked vehicle stands in my way: three boxes of my width along my
## lane, as I'd be in it (with any passing offset), out to 14 m, the parked bodies only. INF: none. Looked again each
## think, 0.4 s at most apart; meanwhile the last. While passing one, "park_side" keeps the offset till it's behind.
var _pk_q: PhysicsShapeQueryParameters3D
var _pk_box := BoxShape3D.new()

func _parked_ahead(v: Dictionary, pos: Vector3, fwd: Vector3) -> float:
	if streamer == null or streamer.parked_body == null or not is_inside_tree():
		return INF
	var now := Time.get_ticks_msec()
	if now - int(v.get("park_ms", -10000)) < 400:
		return float(v.get("park_gap", INF))
	v["park_ms"] = now
	if _pk_q == null:
		_pk_q = PhysicsShapeQueryParameters3D.new()
		_pk_q.shape = _pk_box
		_pk_q.collide_with_areas = false
	var half: float = float(v["half"])
	var w: float = float(v.get("w", 0.9))
	var left := Vector3(fwd.z, 0.0, -fwd.x)
	var c0: Vector3 = pos + left * -float(v.get("pass", 0.0)) + v.get("off", Vector3.ZERO)
	var basis := Basis.looking_at(-fwd, Vector3.UP)
	var found := INF
	var beside := false
	var space := get_world_3d().direct_space_state
	for seg in [[half, half + 1.5], [half + 1.5, half + 5.0], [half + 5.0, half + 14.0]]:   # (ahead of my nose)
		var a0: float = seg[0]
		var a1: float = seg[1]
		_pk_box.size = Vector3(w * 2.0 + 0.3, 1.2, a1 - a0)
		_pk_q.transform = Transform3D(basis, c0 + fwd * ((a0 + a1) * 0.5) + Vector3.UP * 1.0)
		if _pk_hit(space):
			found = a0 - half
			break
	if float(v.get("pass", 0.0)) > 0.0:                   # (out round one: alongside it still, keep out where I am)
		_pk_box.size = Vector3(w * 2.0 + 0.6, 1.2, half * 2.0 + 1.0)
		_pk_q.transform = Transform3D(basis, pos + Vector3.UP * 1.0)
		beside = _pk_hit(space)
	v["park_side"] = 1.0 if beside and float(v.get("pass", 0.0)) > 0.0 else 0.0
	v["park_gap"] = found
	return found


func _pk_hit(space: PhysicsDirectSpaceState3D) -> bool:
	for h in space.intersect_shape(_pk_q, 4):
		var o = h.get("collider")
		if o == streamer.parked_body or o is Node and (o as Node).is_in_group("traffic_obstacle"):
			return true                                   # (a parked one; a police check's barricades: the user,
	return false                                          #  2026-12-28, "vehicles getting into that")


## Two of them touching (their boxes overlap, flat): a crash, once (not again while they stay in contact). How
## hard by how fast they closed on each other along the hit, and their masses: low (a bump, a knock), medium (both
## shoved and turned, dented, the drivers out), high (spun, badly dented, a loud one). Momentum shared as in a real
## crumpling hit (they part at about their common speed), off-centre hits turning them.
func _collide(_delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for v in vehicles:
		for o in _near(_veh_grid, v["pos"]):
			if o == v or (o["body"] as Object).get_instance_id() < (v["body"] as Object).get_instance_id():
				continue
			var pa: Vector3 = v["pos"] + v.get("off", Vector3.ZERO)
			var pb: Vector3 = o["pos"] + o.get("off", Vector3.ZERO)
			if Vector2(pa.x - pb.x, pa.z - pb.z).length() > float(v["half"]) + float(o["half"]) + 0.5:
				continue
			var pv := _overlap_pen(v, o)
			var n := pv.normalized()
			var key := "%d,%d" % [(v["body"] as Object).get_instance_id(), (o["body"] as Object).get_instance_id()]
			if n == Vector3.ZERO:
				if _touching.has(key) and now - float(_touching[key]) > 1.5:
					_touching.erase(key)
				continue
			var fresh := not _touching.has(key)
			_touching[key] = now
			if fresh and _closing(v, o, n) >= 1.0:              # (a touch in a queue isn't a crash)
				_crash(v, o, n, (pa + pb) * 0.5)
			_part(v, o, pv, _delta)                              # (in each other, after a hit or eased back into each
			                                                     #  other: apart again, not through each other — the
			                                                     #  user, 2026-12-22, "they are getting into vehicles")


## When (s, within 1.5 s) `a` and `b` would be in each other going on as they are now; -1 if they won't. (Already in
## each other: not counted here, _collide has it.)
func _will_meet(a: Dictionary, b: Dictionary) -> float:
	if _overlap(a, b) != Vector3.ZERO:
		return -1.0
	var pa: Vector3 = a["pos"]
	var pb: Vector3 = b["pos"]
	var va: Vector3 = (a["fwd"] as Vector3) * maxf(float(a["speed"]), 1.5)    # (a stopped one as about to go)
	var vb: Vector3 = (b["fwd"] as Vector3) * float(b["speed"])
	for k in [0.4, 0.8, 1.2, 1.6, 2.0, 2.4]:
		a["pos"] = pa + va * k
		b["pos"] = pb + vb * k
		var hit := _overlap(a, b) != Vector3.ZERO
		a["pos"] = pa
		b["pos"] = pb
		if hit:
			return k
	return -1.0


## Right of way where two would meet: the bigger road's, then the one already going faster, then (a tie) a fixed
## order; a vehicle stopped after a crash claims nothing (it isn't moving off).
func _claim(v: Dictionary) -> float:
	if float(v["stunned"]) > 0.0:
		return 1e6                                            # (others must go round it, not wait for it to give way)
	return float(BIG.get(v["road"]["c"], 1.0)) * 100.0 + float(v["speed"]) * 5.0 + float((v["body"] as Object).get_instance_id() % 997) * 0.001


## The way to push `a` off `b` if their footprints overlap (flat boxes, separating axes), or ZERO.
func _overlap(a: Dictionary, b: Dictionary) -> Vector3:
	return _overlap_pen(a, b).normalized()


## As _overlap, its length how far they're in each other (m).
func _overlap_pen(a: Dictionary, b: Dictionary) -> Vector3:
	var ca: Vector3 = a["pos"] + a.get("off", Vector3.ZERO)
	var cb: Vector3 = b["pos"] + b.get("off", Vector3.ZERO)
	var fa: Vector3 = (a.get("hd", a["fwd"]) as Vector3).rotated(Vector3.UP, float(a.get("yaw", 0.0)))
	var fb: Vector3 = (b.get("hd", b["fwd"]) as Vector3).rotated(Vector3.UP, float(b.get("yaw", 0.0)))
	var axes := [fa, Vector3(fa.z, 0, -fa.x), fb, Vector3(fb.z, 0, -fb.x)]
	var ext_a := [float(a["half"]), float(a.get("w", 0.9))]
	var ext_b := [float(b["half"]), float(b.get("w", 0.9))]
	var d := cb - ca
	d.y = 0.0
	var best := INF
	var best_ax := Vector3.ZERO
	for ax in axes:
		var ra: float = ext_a[0] * absf(fa.dot(ax)) + ext_a[1] * absf(Vector3(fa.z, 0, -fa.x).dot(ax))
		var rb: float = ext_b[0] * absf(fb.dot(ax)) + ext_b[1] * absf(Vector3(fb.z, 0, -fb.x).dot(ax))
		var pen: float = ra + rb - absf(d.dot(ax))
		if pen <= 0.0:
			return Vector3.ZERO
		if pen < best:
			best = pen
			best_ax = ax if d.dot(ax) < 0.0 else -ax           # (from b toward a)
	return best_ax.normalized() * best


## Two left in each other: each moved off the other by its share (the lighter more), at most 1.5 m/s, in its offset
## (eased back into its lane later, _knocked), so they come apart over a few frames rather than at once.
func _part(a: Dictionary, b: Dictionary, pen: Vector3, dt: float) -> void:
	var ma: float = MASS.get(a["kind"], 1200.0)
	var mb: float = MASS.get(b["kind"], 1200.0)
	var step := minf(pen.length() + 0.05, 1.5 * dt)
	var n := pen.normalized()
	a["off"] = (a["off"] as Vector3) + n * step * mb / (ma + mb)
	b["off"] = (b["off"] as Vector3) - n * step * ma / (ma + mb)
	a["speed"] = minf(float(a["speed"]), 0.5) if (a["fwd"] as Vector3).dot(-n) > 0.5 else float(a["speed"])
	b["speed"] = minf(float(b["speed"]), 0.5) if (b["fwd"] as Vector3).dot(n) > 0.5 else float(b["speed"])
	_place(a)
	_place(b)


func _closing(a: Dictionary, b: Dictionary, n: Vector3) -> float:
	var va: Vector3 = (a["fwd"] as Vector3) * float(a["speed"]) + (a["push"] as Vector3)
	var vb: Vector3 = (b["fwd"] as Vector3) * float(b["speed"]) + (b["push"] as Vector3)
	return maxf((vb - va).dot(n), 0.0)


func _crash(a: Dictionary, b: Dictionary, n: Vector3, at: Vector3) -> void:
	var ma: float = MASS.get(a["kind"], 1200.0)
	var mb: float = MASS.get(b["kind"], 1200.0)
	var va: Vector3 = (a["fwd"] as Vector3) * float(a["speed"]) + (a["push"] as Vector3)
	var vb: Vector3 = (b["fwd"] as Vector3) * float(b["speed"]) + (b["push"] as Vector3)
	var closing := maxf((vb - va).dot(n), 0.0)                 # (n points from b to a: b coming on at a)
	var common := (ma * va + mb * vb) / (ma + mb)              # (a crumpling hit: they move off together)
	var sev := clampf(closing / 14.0, 0.0, 1.0)
	var level := "low" if closing < 3.0 else ("medium" if closing < 8.0 else "high")
	var info := "TRAFFIC crash %s %s-%s, closing %.1f m/s at %s (speeds %.1f/%.1f, headings %.2f, roads %s/%s same %s, i %d/%d, claims %.0f/%.0f, targets %.1f/%.1f)" % [
		level, a["kind"], b["kind"], closing, str(at.snapped(Vector3.ONE * 0.1)), float(a["speed"]), float(b["speed"]),
		(a["fwd"] as Vector3).dot(b["fwd"]), a["road"]["c"], b["road"]["c"], str(a["road"] == b["road"]), int(a["i"]), int(b["i"]),
		_claim(a), _claim(b), float(a.get("target", -1.0)), float(b.get("target", -1.0))]
	for pr in [[a, ma, mb, 1.0], [b, mb, ma, -1.0]]:
		var v: Dictionary = pr[0]
		var share: float = float(pr[2]) / (float(pr[1]) + float(pr[2]))   # (the lighter one moves more)
		var vel: Vector3 = (v["fwd"] as Vector3) * float(v["speed"]) + (v["push"] as Vector3)
		var shove := (common - vel) * minf(1.0, 0.6 + share) + n * float(pr[3]) * (0.6 + closing * share * 0.35)
		v["push"] = vel + shove
		v["speed"] = 0.0
		var arm: Vector3 = v["fwd"]
		v["spin"] = clampf(float(v["spin"]) + arm.cross(n * float(pr[3])).y * closing * share * 0.3, -2.5, 2.5)
		v["stunned"] = maxf(float(v["stunned"]), {"low": 2.5, "medium": 9.0, "high": 16.0}[level])
		if level != "low" and is_instance_valid(v["body"]):
			Dents.dent(v["body"], at + Vector3.UP * 0.7, n * float(pr[3]) * -1.0, 0.5 + sev * 0.8, 0.05 + sev * 0.28, v["dents"],
				(v.get("wheels", []) as Array).map(func(w): return w[0]))
			v["hurt"] = minf(1.0, float(v.get("hurt", 0.0)) + sev * 0.6)   # (its look: scuffed … wrecked, damage_stages.gd)
			if not v.has("stages"):
				v["stages"] = {}
			DamageStages.apply(v["body"], DamageStages.stage_of({"all": v["hurt"]}), v["stages"],
				[(v["body"] as Node).find_child("Driver", true, false), (v["body"] as Node).find_child("Riders", true, false)])   # (never the people)
		if level != "low":
			_driver_out(v, at)
	_crash_sound(at, sev)
	crashes.append([Time.get_ticks_msec() / 1000.0, "%s-%s" % [a["kind"], b["kind"]], level, closing])
	print(info)
	var city = get_parent()
	var w = city.get_node_or_null("Walkers") if city else null
	if w and w.has_method("look_at_crash"):
		w.look_at_crash(at, sev)
	if city and "car" in city and city.car and level == "high" and city.has_method("shake") \
			and (city.car as Node3D).global_position.distance_to(at) < 30.0:
		city.shake(0.4 * sev)


## A crash's sound: a thump and the crunch of panels, louder and longer the harder it was (made here, no file).
var _crash_wav: AudioStreamWAV

func _crash_sound(at: Vector3, sev: float) -> void:
	if _crash_wav == null:
		var rate := 22050
		var nsm := int(rate * 0.9)
		var data := PackedByteArray()
		data.resize(nsm * 2)
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var lp := 0.0
		for i in nsm:
			var t := float(i) / rate
			var thump := sin(TAU * 55.0 * t) * exp(-t * 18.0)
			lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.35)       # (the crunch: noise, darker)
			var crunch := lp * exp(-t * 5.0) * (0.6 + 0.4 * sin(TAU * 13.0 * t))
			var tink := rng.randf_range(-1.0, 1.0) * exp(-maxf(t - 0.12, 0.0) * 14.0) * (0.25 if t > 0.12 else 0.0)
			data.encode_s16(i * 2, int(clampf((thump * 0.9 + crunch * 0.7 + tink) * 0.8, -1.0, 1.0) * 32000.0))
		_crash_wav = AudioStreamWAV.new()
		_crash_wav.format = AudioStreamWAV.FORMAT_16_BITS
		_crash_wav.mix_rate = rate
		_crash_wav.data = data
	var pl := AudioStreamPlayer3D.new()
	pl.stream = _crash_wav
	pl.volume_db = lerpf(-14.0, 6.0, sev)
	pl.pitch_scale = lerpf(1.25, 0.85, sev)                       # (a big one deeper)
	pl.unit_size = 12.0
	add_child(pl)
	pl.global_position = at
	pl.play()
	pl.finished.connect(pl.queue_free)


## A driver out of the vehicle after a crash that wasn't a mere knock: standing by the door, arguing, looking at
## the damage, back in when it moves off again.
const CrowdClips := preload("res://scripts/city/crowd_clips.gd")

func _driver_out(v: Dictionary, at: Vector3) -> void:
	if v.has("out") and is_instance_valid(v["out"]):
		return
	var kk := "m%d" % (1 + _rng.randi() % 6)
	var path := "res://assets/people/crowd_%s.glb" % kk
	if not ResourceLoader.exists(path):
		return
	var person := (load(path) as PackedScene).instantiate() as Node3D
	add_child(person)
	var fwd: Vector3 = v["fwd"]
	var right := fwd.cross(Vector3.UP)
	var door: Vector3 = v["pos"] + v.get("off", Vector3.ZERO) + right * (float(v.get("w", 0.9)) + 0.6) + fwd * 0.4
	var g: float = streamer.height_at(door.x, door.z) if streamer else NAN
	person.global_position = Vector3(door.x, door.y if is_nan(g) else g, door.z)
	person.look_at(Vector3(at.x, person.global_position.y, at.z), Vector3.UP, true)
	var aps := person.find_children("*", "AnimationPlayer", true, false)
	if not aps.is_empty():
		var ap := aps[0] as AnimationPlayer
		var clip := "Talk"
		if CrowdClips.add(person, "m") and ap.has_animation("crowd/Argue"):
			clip = "crowd/Argue"
		if ap.has_animation(clip):
			ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
			ap.play(clip)
	v["out"] = person
	var seat := (v["body"] as Node).find_child("Driver", true, false) as Node3D
	if seat:
		seat.visible = false                             # (it's him standing there)


## Along the road by `step` metres: on to the next piece at its end.
func _advance(v: Dictionary, step: float) -> void:

	var r: Dictionary = v["road"]
	var p: PackedFloat32Array = r["p"]
	var n := p.size() / 3
	var last := n - 1 if int(v["dir"]) > 0 else 0
	var i: int = v["i"]
	if i == last:
		return
	v["adv"] = float(v.get("adv", 0.0)) + step               # (how far it drives: _steer)
	var guard := 0
	while step > 0.0 and guard < 8:
		guard += 1
		i = v["i"]
		var a := _pt(p, i)
		var b := _pt(p, i + int(v["dir"]))
		var L := maxf(a.distance_to(b), 0.01)
		var remain := L * (1.0 - float(v["t"]))
		if step < remain:
			v["t"] = float(v["t"]) + step / L
			step = 0.0
		else:
			step -= remain
			v["i"] = i + int(v["dir"])
			v["t"] = 0.0
			if int(v["i"]) == last:
				if not _next(v):
					v["speed"] = 0.0
					break
				r = v["road"]
				p = r["p"]
				n = p.size() / 3
				last = n - 1 if int(v["dir"]) > 0 else 0



## Phase 1.4: Check for cross traffic at un-signalized junctions
## Returns required gap distance (m) to yield, or -1.0 if no yield needed
func _check_junction_yield(v: Dictionary, pos: Vector3, fwd: Vector3, side: Vector3, look_ahead: float, delta: float) -> float:
	var r: Dictionary = v["road"]
	var road_class: String = r["c"]
	var road_width: float = float(r["w"])
	
	# Only check at junctions (near end of road piece)
	var p: PackedFloat32Array = r["p"]
	var n := p.size() / 3
	var idx := n - 1 if int(v["dir"]) > 0 else 0
	var i: int = v["i"]
	var dist_to_end: float = 0.0
	if i != idx:
		var next_pt: Vector3 = _pt(p, i + int(v["dir"]))
		dist_to_end = pos.distance_to(next_pt)
	
	# Only yield if within JUNCTION_YIELD_LOOK_AHEAD of junction
	if dist_to_end > JUNCTION_YIELD_LOOK_AHEAD:
		return -1.0
	
	# Get priority of current road
	var my_priority: float = BIG.get(road_class, 1.0) * JUNCTION_PRIORITY_WEIGHT
	
	# Check for cross traffic using the ends grid
	var key := Vector2i(roundi(pos.x), roundi(pos.z))
	var min_gap: float = INF
	var yield_needed: bool = false
	
	# Check connected roads at this junction
	for dk in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		for c in ends.get(key + dk, []):
			var r2: Dictionary = c[0]
			if is_same(r2, r):
				continue
			var their_class: String = r2["c"]
			var their_priority: float = BIG.get(their_class, 1.0) * JUNCTION_PRIORITY_WEIGHT
			
			# If cross road has higher or equal priority, we yield
			if their_priority >= my_priority:
				# Check for vehicles on the cross road near the junction
				var p2: PackedFloat32Array = r2["p"]
				var n2 := p2.size() / 3
				var check_idx: int = n2 - 1 if c[1] else 0
				var check_pos: Vector3 = _pt(p2, check_idx)
				
				for o in _near(_veh_grid, check_pos):
					if o == v:
						continue
					var rel: Vector3 = o["pos"] - pos
					var their_along: float = rel.dot(fwd)
					var their_lateral: float = absf(rel.dot(side))
					
					# Vehicle on cross road approaching junction
					if their_lateral < road_width * 2.0 and their_along > -10.0 and their_along < 50.0:
						var o_speed: float = float(o["speed"])
						if o_speed > 0.5:
							# Time for them to reach junction
							var dist_to_junction: float = their_along
							if dist_to_junction < 0.0:
								dist_to_junction = 0.0
							var time_to_junction: float = dist_to_junction / o_speed
							var required_gap: float = o_speed * JUNCTION_GAP_TIME
							if time_to_junction < JUNCTION_GAP_TIME:
								yield_needed = true
								if required_gap < min_gap:
									min_gap = required_gap
	
	if yield_needed:
		return min_gap
	return -1.0


## Phase 1.4: Apply signal coordination for green wave
## Returns adjusted target speed, or -1.0 if no coordination applies
func _apply_signal_coordination(v: Dictionary, pos: Vector3, fwd: Vector3, current_target: float, delta: float) -> float:
	# Look for signals ahead within coordination distance
	for s in _near(sig_grid, pos):
		var sp: Vector3 = s[0]
		var rel: Vector3 = sp - pos
		var ahead: float = rel.dot(fwd)
		if ahead < 5.0 or ahead > SIGNAL_COORDINATION_DISTANCE:
			continue
		var face := Vector3(sin(float(s[1])), 0, cos(float(s[1])))
		if face.dot(fwd) > -0.7:  # Signal not facing us
			continue
		
		var phase: float = float(s[2])
		var cycle_pos: float = fposmod(Time.get_ticks_msec() / 1000.0 + phase * Streamer.SIG_CYCLE, Streamer.SIG_CYCLE)
		
		# Calculate time to reach signal at green wave speed
		var travel_time: float = ahead / SIGNAL_GREEN_WAVE_SPEED
		var future_cycle_pos: float = fposmod(cycle_pos + travel_time, Streamer.SIG_CYCLE)
		
		# If we'll hit green, adjust speed to maintain green wave
		if future_cycle_pos < Streamer.SIG_GREEN:
			# We'll hit green - maintain or slightly adjust to green wave speed
			var desired_speed: float = SIGNAL_GREEN_WAVE_SPEED
			# Don't exceed current target (safety)
			return minf(current_target, desired_speed)
		elif future_cycle_pos < Streamer.SIG_AMBER:
			# We'll hit amber - only proceed if driver type allows
			var dd: Dictionary = v.get("d", DRIVERS["normal"])
			if bool(dd["amber"]):
				return minf(current_target, SIGNAL_GREEN_WAVE_SPEED * 0.8)
	
	return -1.0


## (testing) --uturntest: at the dead ends nearest you (a two-way piece whose far end meets nothing: one road at least
## 7 m wide and one narrower, where there are), a car set 25 m before the end, driving at it. Every physics step while
## it turns round and 4 s after: the most it moved and turned in one step; then which side of the road it ends on and
## which way it's going. "UTURNTEST ..." lines.
func _uturn_test() -> void:
	await get_tree().create_timer(16.0).timeout
	var me: Vector3 = player.global_position
	var cands: Array = []
	for e in _e_road.size():
		var r: Dictionary = _e_road[e]
		if int(r["o"]) == 1:
			continue
		var node: int = _e_to[e]
		var roads := {}
		for f in _gout[node]:
			roads[_e_road[f]["_rid"]] = true
		if roads.size() != 1 or float(_e_len[e]) < 30.0:
			continue                                         # (its end meets no other piece: a dead end, long enough)
		var d: float = (_gpos[node] as Vector3).distance_to(me)
		if d < 450.0:
			cands.append([d, e])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	print("UTURNTEST %d dead ends within 450 m" % cands.size())
	var done := {}
	for c in cands:
		var e: int = c[1]
		var wide: bool = float(_e_road[e].get("w", 6.0)) >= 7.0
		if done.has(wide):
			continue
		done[wide] = true
		await _uturn_try(e, "wide" if wide else "narrow")
		if not wide:
			await _uturn_try(e, "parked", true)            # (again, a car parked where the plain turn would swing)
		if done.size() == 2:
			break
	print("UTURNTEST done")


func _uturn_try(e: int, label: String, stage := false) -> void:
	var v: Dictionary = {}
	for o in vehicles:
		if o["kind"] in ["hatchback", "sedan", "taxi"] and not o.has("uturn") and not o.has("visit"):
			v = o
			break
	if v.is_empty():
		print("UTURNTEST %s: no car to use" % label)
		return
	var r: Dictionary = _e_road[e]
	var dir: int = _e_dir[e]
	var p: PackedFloat32Array = r["p"]
	var n := p.size() / 3
	var last := n - 1 if dir > 0 else 0
	var endp := _pt(p, last)                                 # (what's near this dead end: the nearest other junctions,
	var near: Array = []                                     #  how far, and how far off straight on)
	for id in _gpos.size():
		if id == _e_to[e]:
			continue
		var d3: Vector3 = (_gpos[id] as Vector3) - endp
		var dd := Vector2(d3.x, d3.z).length()
		if dd < 30.0:
			var ang := rad_to_deg(Vector2((_e_in[e] as Vector3).x, (_e_in[e] as Vector3).z).angle_to(Vector2(d3.x, d3.z)))
			near.append("%.1f m at %.0f°" % [dd, ang])
	print("UTURNTEST %s dead end at %s: other junctions within 30 m: %s" % [label, str(endp.snapped(Vector3.ONE * 0.1)), str(near)])
	var passing: Array = []                                  # (any road piece passing close, of any kind)
	for k in streamer.loaded:
		for r3 in (streamer.loaded[k] as Node).get_meta("roads", []):
			if is_same(r3, r):
				continue
			var p3: PackedFloat32Array = r3["p"]
			var n3 := p3.size() / 3
			var best := INF
			var bi := -1
			for q in n3:
				var dq := Vector2(_pt(p3, q).x - endp.x, _pt(p3, q).z - endp.z).length()
				if dq < best:
					best = dq
					bi = q
			if best < 15.0:
				passing.append("%s %.1f m (point %d of %d)%s%s" % [r3["c"], best, bi, n3, " fly" if r3.get("fly", false) else "", "" if r3["c"] in DRIVE else " NOT DRIVEN"])
	print("UTURNTEST %s road pieces within 15 m: %s" % [label, str(passing)])
	var i := last
	var gone := 0.0
	while i - dir >= 0 and i - dir < n and gone < 25.0:      # (25 m back from the end)
		gone += _pt(p, i).distance_to(_pt(p, i - dir))
		i -= dir
	v.erase("plan")
	v.erase("pick_road")
	v["road"] = r
	v["road_node"] = r["node"]
	v["dir"] = dir
	v["i"] = i
	v["t"] = 0.0
	v["speed"] = 5.0
	v["wait"] = 0.0
	v["replan_t"] = 999.0
	v["test_uturn"] = true
	_place(v)
	var start_dir: Vector3 = _e_in[e]
	var staged: StaticBody3D = null
	var touched := 0
	var car_q := PhysicsShapeQueryParameters3D.new()
	if stage:                                                # (a parked car by the kerb where the turn, as it was,
		var fe: Vector3 = _e_in[e]                           #  swings closest to it)
		var lf := Vector3(fe.z, 0, -fe.x)
		var hwid: float = float(r.get("w", 6.0)) * 0.5
		var plain := _uturn_path(_lane(r), hwid, float(UTURN_TURNING_RADIUS.get(v["kind"], 5.5)), float(v["half"]), float(v["w"]))
		var lowest := [0.0, 0.0]
		for sp in plain:
			if float(sp[1]) < float(lowest[1]):
				lowest = [float(sp[0]), float(sp[1])]
		var pd := Vector3(1.75, 1.45, 4.4)
		staged = StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = pd
		cs.shape = bs
		staged.add_child(cs)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = pd
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.85, 0.1, 0.1)
		bm.material = mat
		mi.mesh = bm
		staged.add_child(mi)
		add_child(staged)
		var at := endp + fe * float(lowest[0]) + lf * (-(hwid - pd.x * 0.5 + 0.2)) + Vector3(0, LIFT + pd.y * 0.5, 0)
		staged.global_transform = Transform3D(Basis.looking_at(-fe, Vector3.UP), at)
		print("UTURNTEST %s: a parked car staged by the right kerb %.1f m along from the end" % [label, float(lowest[0])])
		var dims: Vector3 = DIMS[v["kind"]]
		var cb := BoxShape3D.new()
		cb.size = dims - Vector3(0.1, 0.1, 0.1)
		car_q.shape = cb
	await get_tree().create_timer(0.5).timeout              # (set down there: its body caught up, then measured)
	var worst_move := 0.0
	var worst_turn := 0.0
	var prev_p: Vector3 = (v["body"] as Node3D).global_position
	var prev_f: Vector3 = -(v["body"] as Node3D).global_basis.z
	var t := 0.0
	var turned := false
	var after := 0.0
	var started_at := -1.0
	var shots := ""                                          # (--uturnshots=DIR: a picture from above every 2 s)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--uturnshots="):
			shots = a.get_slice("=", 1)
	var cam: Camera3D = null
	var end_w: Vector3 = _pt(p, last)
	if shots != "":
		cam = Camera3D.new()
		cam.fov = 50.0
		add_child(cam)
		var back: Vector3 = -(_e_in[e] as Vector3)
		cam.global_position = end_w + back * 14.0 + Vector3.UP * 26.0   # (the end and the 18 m it may back up)
		cam.look_at(end_w + back * 9.0, Vector3.UP)
		cam.make_current()
	var shot_t := 0.0
	var shot_n := 0
	while t < 120.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		if not vehicles.has(v) or not is_instance_valid(v["body"]):
			print("UTURNTEST %s: the car was recycled" % label)
			return
		var bp: Vector3 = (v["body"] as Node3D).global_position
		var bf: Vector3 = -(v["body"] as Node3D).global_basis.z
		worst_move = maxf(worst_move, bp.distance_to(prev_p))
		worst_turn = maxf(worst_turn, rad_to_deg(Vector2(prev_f.x, prev_f.z).angle_to(Vector2(bf.x, bf.z))) if t > 0.05 else 0.0)
		prev_p = bp
		prev_f = bf
		if staged != null:                                   # (its body against the staged car, each step)
			car_q.transform = Transform3D((v["body"] as Node3D).global_basis, bp + Vector3(0, DIMS[v["kind"]].y * 0.5 + 0.25, 0))
			for hit in get_world_3d().direct_space_state.intersect_shape(car_q, 8):
				if hit.get("collider") == staged:
					touched += 1
		if v.has("uturn") and started_at < 0.0:
			started_at = t
		if started_at >= 0.0 and not v.has("uturn"):
			turned = true
		if cam != null and (started_at >= 0.0 or t > 1.0):
			shot_t -= 1.0 / 60.0
			if shot_t <= 0.0 and (not turned or after < 2.5):
				shot_t = 2.0
				await RenderingServer.frame_post_draw
				var img := get_viewport().get_texture().get_image()
				img.resize(img.get_width() / 2, img.get_height() / 2)
				img.save_jpg(shots.path_join("uturn_%s_%02d.jpg" % [label, shot_n]), 0.85)
				shot_n += 1
		if turned:
			after += 1.0 / 60.0
			if after > 4.0:
				break
		if not vehicles.has(v):
			print("UTURNTEST %s: the car was recycled" % label)
			return
	var fwd: Vector3 = v["fwd"]
	var end_pt: Vector3 = _pt(p, last)
	var rel: Vector3 = (v["pos"] as Vector3) - end_pt
	var left_of_new := Vector3(fwd.z, 0, -fwd.x)
	print("UTURNTEST %s (road %.1f m wide, %s): turned round %s in %.1f s, heading now %.0f° from the way it came (180 = reversed), on the %s side of the road (%.2f m), most moved in one step %.3f m, most turned %.2f°, then going %.1f m/s" % [
		label, float(r.get("w", 0.0)), str(v["kind"]), str(turned), t - maxf(started_at, 0.0) - after,
		rad_to_deg(Vector2(start_dir.x, start_dir.z).angle_to(Vector2(fwd.x, fwd.z))) * -1.0 if false else rad_to_deg(acos(clampf(start_dir.dot(fwd), -1.0, 1.0))),
		"left (its own lane)" if rel.dot(left_of_new) > 0.0 else "right (the wrong lane)", rel.dot(left_of_new),
		worst_move, worst_turn, float(v["speed"])])
	if staged != null:
		print("UTURNTEST %s: steps touching the parked car %d" % [label, touched])
		staged.queue_free()


## (testing) --horntest: on a straight two-way road near him, his car (frozen) in its lane, and in front of it, each
## in turn: a car waiting (a bus stop's wait), a car stunned after a knock, the same waiting car with no horn (him
## held up), and one coming the other way with his car across the middle of the road. "HORNTEST ..." lines: how far
## it pulled aside, whether it moved off, whether the oncoming one got by.
func _horn_test() -> void:
	await get_tree().create_timer(16.0).timeout
	var me: Vector3 = player.global_position
	var best := -1
	var bd := INF
	for e in _e_road.size():
		var r: Dictionary = _e_road[e]
		if int(r["o"]) == 1 or float(r.get("w", 6.0)) < 6.5 or float(_e_len[e]) < 90.0 or not (r["c"] in DRIVE):
			continue
		var d := (_e_a[e] as Vector3).distance_to(me)
		if d < bd:
			bd = d
			best = e
	if best < 0:
		print("HORNTEST no straight two-way road near")
		get_tree().quit()
		return
	var r0: Dictionary = _e_road[best]
	var dir: int = _e_dir[best]
	var p: PackedFloat32Array = r0["p"]
	var n := p.size() / 3
	var i0 := 0 if dir > 0 else n - 1
	print("HORNTEST road %s %.1f m wide, %.0f m long, %.0f m from him" % [r0["c"], float(r0["w"]), float(_e_len[best]), bd])
	for sc in ["wait_horn", "stunned_horn", "wait_held", "oncoming"]:
		await _horn_case(sc, r0, dir, i0)
	await _horn_queue(r0, dir, i0, false)
	await _horn_queue(r0, dir, i0, true)
	await _horn_crossing()
	print("HORNTEST done")
	get_tree().quit()


func _horn_put(v: Dictionary, r: Dictionary, dir: int, i: int, ahead: float) -> void:
	var p: PackedFloat32Array = r["p"]
	var n := p.size() / 3
	var gone := 0.0
	while i + dir >= 0 and i + dir < n and gone + _pt(p, i).distance_to(_pt(p, i + dir)) <= ahead:
		gone += _pt(p, i).distance_to(_pt(p, i + dir))
		i += dir
	v.erase("plan")
	v.erase("pick_road")
	v.erase("uturn")
	v["road"] = r
	v["road_node"] = r["node"]
	v["dir"] = dir
	v["i"] = i
	v["t"] = clampf((ahead - gone) / maxf(_pt(p, i).distance_to(_pt(p, clampi(i + dir, 0, n - 1))), 0.1), 0.0, 0.95)
	v["speed"] = 0.0
	v["wait"] = 0.0
	v["stunned"] = 0.0
	v["mw"] = 0.0
	v["aside"] = 0.0
	v["replan_t"] = 999.0
	_place(v)


func _horn_case(sc: String, r: Dictionary, dir: int, i0: int) -> void:
	var p: PackedFloat32Array = r["p"]
	var a := _pt(p, i0)
	var b := _pt(p, i0 + dir)
	var f := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	var left := Vector3(f.z, 0, -f.x)
	var lat := _lane(r) if sc != "oncoming" else 0.0           # (his car in his lane; or across the middle)
	var at := a + left * lat + Vector3.UP * 0.6
	player.freeze = true
	player.global_transform = Transform3D(Basis.looking_at(-f * 1.0, Vector3.UP), at)
	var v: Dictionary = {}
	for o in vehicles:
		if o["kind"] in ["hatchback", "sedan", "taxi"] and not o.has("visit") and o["pos"].distance_to(at) > 60.0:
			v = o
			break
	if v.is_empty():
		print("HORNTEST %s: no car to use" % sc)
		return
	for o in vehicles:                                          # (the rest kept well away from the test)
		if o != v and (o["pos"] as Vector3).distance_to(at) < 70.0:
			_horn_put(o, r, dir, i0, 0.0)
			o["pos"] = Vector3(o["pos"]) + Vector3.UP * 500.0
			o["wait"] = 999.0
	if sc == "oncoming":
		var n := p.size() / 3
		_horn_put(v, r, -dir, i0, 0.0)                          # (from the far side, coming at him)
		var dist := 0.0
		var j := i0
		while j + dir >= 0 and j + dir < n and dist < 35.0:
			dist += _pt(p, j).distance_to(_pt(p, j + dir))
			j += dir
		_horn_put(v, r, -dir, j, 0.0)
		v["speed"] = 6.0
	else:
		_horn_put(v, r, dir, i0, 13.0)
		if sc.begins_with("wait"):
			v["wait"] = 60.0
		else:
			v["stunned"] = 20.0
	_test_noheld = sc != "wait_held"
	held = 0.0
	var start := (v["pos"] as Vector3)
	var t := 0.0
	var honked := false
	var max_aside := 0.0
	var moved_at := -1.0
	var stopped_for := 0.0
	var passed_at := -1.0
	var min_gap := INF
	var _tc := tr_clock
	var hits := 0
	var hit_what := {}
	while t < 14.0:
		await get_tree().physics_frame
		var dt := tr_clock - _tc
		_tc = tr_clock
		t += dt
		if not honked and sc.ends_with("_horn") and t > 1.0:
			honked = true
			player.set("last_honk_ms", Time.get_ticks_msec())
		max_aside = maxf(max_aside, float(v.get("aside", 0.0)))
		if Engine.get_physics_frames() % 15 == 0:
			var hw := _horn_overlaps(v)
			if not hw.is_empty():
				hits += 1
				for k in hw:
					hit_what[k] = true
		if moved_at < 0.0 and (v["pos"] as Vector3).distance_to(start) > 2.0 and sc != "oncoming":
			moved_at = t
		if sc == "oncoming":
			if float(v["speed"]) < 0.3:
				stopped_for += dt
			if passed_at < 0.0 and ((v["pos"] as Vector3) - at).dot(-(v["fwd"] as Vector3)) < -3.0:
				passed_at = t
			var rr: Vector3 = (v["pos"] as Vector3) - at
			if absf(rr.dot(f)) < float(v["half"]) + 2.4:        # (alongside him: how much room between the two)
				min_gap = minf(min_gap, absf(rr.dot(left)) - float(v["w"]) - 0.95)
	var rel: Vector3 = (v["pos"] as Vector3) - at
	if sc == "oncoming":
		print("HORNTEST %s: pulled aside %.2f m, stood %.1f s, got by him at %s, side gap going by %.2f m" % [sc, max_aside,
			stopped_for, ("%.1f s" % passed_at) if passed_at >= 0.0 else "never", min_gap])
	else:
		print("HORNTEST %s: pulled aside %.2f m, moved off at %s, wait left %.1f, stunned %.1f; into solid things %d times %s" % [sc, max_aside,
			("%.1f s" % moved_at) if moved_at >= 0.0 else "never", float(v["wait"]), float(v["stunned"]), hits, str(hit_what.keys())])
	_test_noheld = false
	player.freeze = false


## (testing) What solid a vehicle's body is in (parked cars, poles, walls: not the road or a footpath under it).
func _horn_overlaps(v: Dictionary) -> Array:
	var q := PhysicsShapeQueryParameters3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(float(v["w"]) * 2.0 - 0.1, 1.0, float(v["half"]) * 2.0 - 0.2)
	q.shape = bx
	var f: Vector3 = v["fwd"]
	q.transform = Transform3D(Basis.looking_at(-f, Vector3.UP), (v["pos"] as Vector3) + Vector3.UP * 0.95)
	var ex: Array[RID] = []
	for o in vehicles:
		if is_instance_valid(o["body"]):
			ex.append((o["body"] as CollisionObject3D).get_rid())
	ex.append((player as CollisionObject3D).get_rid())
	q.exclude = ex
	var out: Array = []
	for h in get_world_3d().direct_space_state.intersect_shape(q, 8):
		var c = h["collider"]
		out.append(str(c.name) if c else "?")
	return out


## (testing) A queue in front of him that isn't at a light: a car waiting 30 m on, two stopped behind it. Held up (no
## horn): does his way clear, how soon; with `unseen`, the one that can't move is taken away after 12 s.
func _horn_queue(r: Dictionary, dir: int, i0: int, unseen: bool) -> void:
	var p: PackedFloat32Array = r["p"]
	var a := _pt(p, i0)
	var b := _pt(p, i0 + dir)
	var f := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	var left := Vector3(f.z, 0, -f.x)
	var at := a + left * _lane(r) + Vector3.UP * 0.6
	player.freeze = true
	player.global_transform = Transform3D(Basis.looking_at(-f, Vector3.UP), at)
	var vs: Array = []
	for o in vehicles:
		if o["kind"] in ["hatchback", "sedan", "taxi"] and not o.has("visit") and vs.size() < 3:
			vs.append(o)
	if vs.size() < 3:
		print("HORNTEST queue: not enough cars")
		return
	for o in vehicles:
		if not (o in vs) and (o["pos"] as Vector3).distance_to(at) < 80.0:
			o["pos"] = Vector3(o["pos"]) + Vector3.UP * 500.0
			o["wait"] = 999.0
	_horn_put(vs[0], r, dir, i0, 30.0)
	vs[0]["wait"] = 999.0
	_horn_put(vs[1], r, dir, i0, 21.0)
	_horn_put(vs[2], r, dir, i0, 13.0)
	_test_noheld = false
	_test_unseen = unseen
	held = 0.0
	var t := 0.0
	var clear_at := -1.0
	var hits := 0
	var hit_what := {}
	var dur := 18.0 if unseen else 12.0
	var _tc := tr_clock
	while t < dur:
		await get_tree().physics_frame
		t += tr_clock - _tc
		_tc = tr_clock
		var in_way := 0
		for o in vs:
			if not (o in vehicles):
				continue
			var rel: Vector3 = (o["pos"] as Vector3) - at
			var free := _lane(o["road"]) - float(o.get("pass", 0.0)) + float(o.get("aside", 0.0)) - float(o["w"])
			if rel.dot(f) > -2.0 and rel.dot(f) < 35.0 and free < 1.9 + 0.5:   # (room for his car in his own half
				in_way += 1                                                      #  beside it, without crossing the middle)
			if Engine.get_physics_frames() % 15 == 0:
				var hw := _horn_overlaps(o)
				if not hw.is_empty():
					hits += 1
					for k in hw:
						hit_what[k] = true
		if in_way == 0 and clear_at < 0.0:
			clear_at = t
	var gone := vs.filter(func(o): return not (o in vehicles)).size()
	var asides: Array = []
	for o in vs:
		asides.append("%.2f" % float(o.get("aside", 0.0)))
	print("HORNTEST queue%s (held up, no horn): room in his half beside them all at %s; pulled aside %s m; taken away %d; into solid things %d times %s" % [
		"_unseen" if unseen else "", ("%.1f s" % clear_at) if clear_at >= 0.0 else "never", ", ".join(asides), gone, hits, str(hit_what.keys())])
	_test_unseen = false
	player.freeze = false


## (testing) Someone crossing the road in front of him: his car set 9 m short of them, facing them, and the horn. How
## soon they're over (and how fast they went), against the same walk at their own pace.
func _horn_crossing() -> void:
	var w = get_parent().get_node_or_null("Walkers")
	if w == null:
		print("HORNTEST crossing: no walkers")
		return
	var q: Dictionary = {}
	var t := 0.0
	while q.is_empty() and t < 90.0:
		await get_tree().create_timer(0.25).timeout
		t += 0.25
		for o in w.people:
			if o["state"] == "cross" and (o["node"] as Node3D).visible:
				var to: Vector3 = o["cross"]["to"]
				if (to - (o["node"] as Node3D).global_position).length() > 5.0:
					q = o
					break
	if q.is_empty():
		print("HORNTEST crossing: nobody crossed in 90 s")
		return
	var node: Node3D = q["node"]
	var to2: Vector3 = q["cross"]["to"]
	var way := Vector3(to2.x - node.global_position.x, 0.0, to2.z - node.global_position.z)
	var across := Vector3(-way.z, 0.0, way.x).normalized()           # (along the road)
	var at := node.global_position - across * 9.0 + Vector3.UP * 0.6
	player.freeze = true
	player.global_transform = Transform3D(Basis.looking_at(-across, Vector3.UP), at)
	_test_noheld = true
	var left := way.length()
	var pace := float(q["speed"]) * 1.15
	await get_tree().physics_frame
	player.set("last_honk_ms", Time.get_ticks_msec())
	var tt := 0.0
	var hurried_at := -1.0
	var top := 0.0
	while tt < 20.0 and q["state"] == "cross":
		await get_tree().physics_frame
		tt += get_physics_process_delta_time()
		if hurried_at < 0.0 and q.get("hurry", false):
			hurried_at = tt
		top = maxf(top, float(q.get("v", 0.0)))
	print("HORNTEST crossing: %.1f m to go; hurried at %s; over in %s (their own pace: %.1f s); fastest %.1f m/s" % [left,
		("%.2f s" % hurried_at) if hurried_at >= 0.0 else "never", ("%.1f s" % tt) if q["state"] != "cross" else "not over in 20 s",
		left / maxf(pace, 0.1), top])
	_test_noheld = false
	player.freeze = false
