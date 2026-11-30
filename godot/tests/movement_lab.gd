extends Node3D
## The movement lab: a test ground where a scripted walker (player.gd's auto_input) moves Karthik through measured
## runs, through the real character physics, and prints one line per run ("MOVE {json}"):
##   start/stop    walking, jogging and sprinting: seconds to 90% of the pace, metres to a stop after letting go
##   reverse       running, then the way back: seconds until going the other way at a walk, the slowest moment
##   slope10/20    up and down a 10° and a 20° ramp: the pace kept, whether he got up
##   stairs        up and down a flight (16 cm risers): whether he got to the top, the biggest rise in one frame
##                 (a "teleport" if over 20 cm), the time
##   kerb          a 15 cm kerb at a walk
##   corridor      a 0.9 m passage: through, or stuck
##   slide         the planted foot's slide over the ground (m/s) and along his way (+ creeps forward), walk/jog/sprint
## Run: Godot --headless --fixed-fps 60 --path godot scenes/movement_lab.tscn

const Walker := preload("res://scripts/player.gd")

var w: CharacterBody3D


func _ready() -> void:
	for act in ["move_forward", "move_back", "move_left", "move_right", "jump", "run", "release_mouse"]:
		if not InputMap.has_action(act):                         # (the game's actions, with no keys: the walker is scripted)
			InputMap.add_action(act)
	_box(Vector3(0, -1, 0), Vector3(400, 2, 400))                   # the ground
	_ramp(Vector3(-60, 0, 0), 10.0)
	_ramp(Vector3(-90, 0, 0), 20.0)
	for i in 10:                                                   # a flight of ten steps, 16 cm × 30 cm, then a landing
		var top := 0.16 * (i + 1)
		_box(Vector3(60, top * 0.5, -2.0 - i * 0.3 - 0.15), Vector3(2.0, top, 0.3))
	_box(Vector3(60, 0.8, -2.0 - 3.0 - 2.0 + 0.0), Vector3(2.0, 1.6, 4.0))
	_box(Vector3(90, 0.075, -6.0), Vector3(4.0, 0.15, 6.0))          # a kerb onto a pavement
	_box(Vector3(119.0 - 0.45 - 0.1, 1.2, -8.0), Vector3(0.2, 2.4, 12.0))   # a 0.9 m passage
	_box(Vector3(119.0 + 0.45 + 0.1, 1.2, -8.0), Vector3(0.2, 2.4, 12.0))
	Walker.avatar = "res://assets/people/story_karthik.glb"
	w = Walker.new()
	add_child(w)
	w.active = true
	_run()


func _box(at: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	b.add_child(cs)
	b.position = at
	add_child(b)


func _ramp(at: Vector3, deg: float) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(3.0, 0.4, 30.0)
	cs.shape = sh
	b.add_child(cs)
	b.position = at + Vector3(0, sin(deg_to_rad(deg)) * 15.0 - 0.2, -15.0 * cos(deg_to_rad(deg)))
	b.rotation.x = deg_to_rad(deg)
	add_child(b)


func _report(test: String, d: Dictionary) -> void:
	d["test"] = test
	print("MOVE " + JSON.stringify(d))


func _place(at: Vector3) -> void:
	w.auto_input = Vector2.ZERO
	w.auto_run = false
	w.spawn_at(at, at + Vector3(0, 0, -5))                          # facing -Z, the way the runs go
	for i in 40:
		await get_tree().physics_frame
	if w.gait and w._rest_y.is_empty():
		w.learn_rest_feet()                                        # (standing: where his heels and balls rest)


func _hsp() -> float:
	return Vector2(w.velocity.x, w.velocity.z).length()


func _run() -> void:
	var only := OS.get_environment("LABONLY")             # (e.g. LABONLY=starts,crouch: just those)
	if only != "":
		for part in only.split(","):
			await call("_" + {"starts": "starts_stops", "crouch": "crouch", "sit": "sit", "jump": "jump", "snap": "snap_walk"}.get(part, part))
		print("MOVE done")
		get_tree().quit()
		return
	await _start_stop("walk")
	await _start_stop("jog")
	await _start_stop("sprint")
	await _reverse()
	await _slope(-60.0, 10)
	await _slope(-90.0, 20)
	await _stairs()
	await _kerb()
	await _corridor()
	await _snap_walk()
	await _sit()
	await _jump()
	await _starts_stops()
	await _crouch()
	print("MOVE done")
	get_tree().quit()


## A pace held (gait.gd's: walk 1.4, jog 3.6, sprint 5.6 m/s): seconds to 90% of it, the planted foot's slide
## (player.gd _measure_slide, the lower foot's ankle over the ground each drawn frame), then letting go: the stop.
func _start_stop(pace_name: String) -> void:
	await _place(Vector3({"walk": 0.0, "jog": 6.0, "sprint": 12.0}[pace_name], 0, 100))
	w.auto_pace = pace_name
	w.auto_run = pace_name != "walk"
	w.auto_input = Vector2(0, -1)
	var pace: float = {"walk": 1.4, "jog": 3.6, "sprint": 5.6}[pace_name] if w.gait else (w.run_speed if w.auto_run else w.walk_speed)
	var t := 0.0
	var t90 := -1.0
	var top := 0.0
	w._slide_sum = 0.0
	w._slide_fwd = 0.0
	w._slide_n = 0
	w._slide_prev = {}
	while t < 6.0:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t += dt
		top = maxf(top, _hsp())
		if t90 < 0.0 and _hsp() >= pace * 0.9:
			t90 = t
		if t > 3.0 and w.gait:
			w._measure_slide(dt)
			if OS.get_environment("FOOTTRACE") == pace_name:
				var pn: Dictionary = w._pose_now
				print("FT %.3f body %.3f  Lh %.3f %.3f  Lb %.3f %.3f  Rh %.3f %.3f  Rb %.3f %.3f" % [t, w.global_position.z,
					pn["foot_l"].z, pn["foot_l"].y, pn["ball_l"].z, pn["ball_l"].y, pn["foot_r"].z, pn["foot_r"].y, pn["ball_r"].z, pn["ball_r"].y])
	var from: Vector3 = w.global_position
	var state: String = str(w.gait.state) if w.gait else (w.anim.current_animation if w.anim else "")
	w.auto_input = Vector2.ZERO
	w.auto_pace = ""
	var ts := 0.0
	while _hsp() > 0.05 and ts < 5.0:
		await get_tree().physics_frame
		ts += 1.0 / 60.0
	_report(pace_name, {"pace": pace, "top": snappedf(top, 0.01), "t_to_90": snappedf(t90, 0.01),
		"stop_m": snappedf(from.distance_to(w.global_position), 0.01), "stop_s": snappedf(ts, 0.01),
		"slide": snappedf(w._slide_sum / maxf(w._slide_n, 1), 0.01), "slide_fwd": snappedf(w._slide_fwd / maxf(w._slide_n, 1), 0.01),
		"samples": w._slide_n, "state": state})


func _reverse() -> void:
	await _place(Vector3(20, 0, 100))
	w.auto_run = true
	w.auto_input = Vector2(0, -1)
	for i in 180:
		await get_tree().physics_frame
	w.auto_input = Vector2(0, 1)
	var t := 0.0
	var slowest := 99.0
	while t < 6.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		slowest = minf(slowest, _hsp())
		if w.velocity.z > w.walk_speed * 0.9:
			break
	_report("reverse", {"t_to_walk_back": snappedf(t, 0.01), "slowest": snappedf(slowest, 0.02)})


func _slope(x: float, deg: int) -> void:
	await _place(Vector3(x, 0, 3.0))
	w.auto_input = Vector2(0, -1)
	var t := 0.0
	var paces: Array = []
	while t < 30.0 and w.global_position.z > -27.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		if t > 2.0:
			paces.append(_hsp())
	var avg := 0.0
	for p in paces:
		avg += p / maxf(paces.size(), 1)
	_report("slope%d" % deg, {"up": w.global_position.z <= -27.0, "pace_up": snappedf(avg, 0.02), "height": snappedf(w.global_position.y, 0.01), "t": snappedf(t, 0.1)})


func _stairs() -> void:
	await _place(Vector3(60, 0, 0.0))
	w.auto_input = Vector2(0, -1)
	var t := 0.0
	var jump := 0.0                                                # the body you see (the capsule hops a step; the body
	var y0: float = w.global_position.y                              #  catches up with it over a fifth of a second)
	while t < 15.0 and w.global_position.z > -6.0:
		var y: float = w.model.global_position.y if w.model else w.global_position.y
		await get_tree().physics_frame
		t += 1.0 / 60.0
		jump = maxf(jump, (w.model.global_position.y if w.model else w.global_position.y) - y)
		if "--movetrace" in OS.get_cmdline_user_args() and (w.model.global_position.y - y) > 0.05:
			print("POP t=%.2f z=%.2f capsule=%.3f body=%.3f drop=%.3f" % [t, w.global_position.z, w.global_position.y, w.model.global_position.y, w._step_drop])
		if "--movetrace" in OS.get_cmdline_user_args() and int(t * 60.0) % 10 == 0 and t < 4.0:
			print("TRACE t=%.2f z=%.2f y=%.2f floor=%s wall=%s v=%.2f" % [t, w.global_position.z, w.global_position.y, w.is_on_floor(), w.is_on_wall(), Vector2(w.velocity.x, w.velocity.z).length()])
	var top: bool = w.global_position.y > 1.5
	_report("stairs_up", {"top": top, "rise_m": snappedf(w.global_position.y - y0, 0.02), "body_max_rise_per_frame": snappedf(jump, 0.03),
		"teleport": jump > 0.1, "t": snappedf(t, 0.1)})
	w.auto_input = Vector2(0, 1)
	t = 0.0
	while t < 15.0 and w.global_position.z < 0.5:
		await get_tree().physics_frame
		t += 1.0 / 60.0
	_report("stairs_down", {"bottom": w.global_position.y < 0.2, "t": snappedf(t, 0.1)})


func _kerb() -> void:
	await _place(Vector3(90, 0, 0.0))
	w.auto_input = Vector2(0, -1)
	var t := 0.0
	var minsp := 99.0
	while t < 6.0 and w.global_position.z > -5.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		if t > 1.0:
			minsp = minf(minsp, _hsp())
	_report("kerb", {"onto": w.global_position.y > 0.12, "slowest": snappedf(minsp, 0.02), "t": snappedf(t, 0.1)})


func _corridor() -> void:
	await _place(Vector3(119, 0, 0.0))
	w.auto_input = Vector2(0, -1)
	var t := 0.0
	while t < 15.0 and w.global_position.z > -14.5:
		await get_tree().physics_frame
		t += 1.0 / 60.0
	_report("corridor", {"through": w.global_position.z <= -14.5, "t": snappedf(t, 0.1)})


# ---- snapping: how far any bone turns in one frame (degrees), the worst frames, against walking's own ----
var _prev_q := {}


var _t_all := 0.0
var _shown: Array[Quaternion] = []                         # the pose as drawn (after the modifiers: the fade, the IK)


var _drawn_low := INF                                      # the lowest a leg/hand bone is drawn over his feet (m)


func _grab() -> void:
	var sk: Skeleton3D = w.gait._sk
	_shown.resize(sk.get_bone_count())
	for i in sk.get_bone_count():
		_shown[i] = sk.get_bone_pose_rotation(i)
	_drawn_low = minf(_drawn_low, _lowest(sk))


func _bone_step() -> float:
	var sk: Skeleton3D = w.gait._sk if w.gait else null
	if sk == null:
		return 0.0
	if not sk.skeleton_updated.is_connected(_grab):
		sk.skeleton_updated.connect(_grab)
	if _shown.size() != sk.get_bone_count():
		return 0.0
	var worst := 0.0
	var wb := -1
	for i in sk.get_bone_count():
		var q := _shown[i]
		if _prev_q.has(i):
			var d := rad_to_deg((_prev_q[i] as Quaternion).angle_to(q))
			if d > worst:
				worst = d
				wb = i
		_prev_q[i] = q
	_t_all += get_process_delta_time()
	if worst > 15.0 and OS.get_environment("SNAPTRACE") != "":
		print("SNAP %.2f s %.1f° %s  ap %s %s  tree %s  sp %.2f %s  feet %s  move_w %.2f turn_w %.2f" % [_t_all, worst, sk.get_bone_name(wb), w.anim.current_animation,
			w.anim.is_playing(), w.gait.tree.active, _hsp(), str(w.gait.debug_data()), w.feet.debug if w.feet else "-", w.gait._move_w, w.gait._turn_w])
	return worst


func _watch(secs: float) -> Array:
	var out: Array = []
	var t := 0.0
	while t < secs:
		await get_tree().process_frame
		t += get_process_delta_time()
		out.append(_bone_step())
	return out


func _worst(a: Array) -> Array:
	var b := a.duplicate()
	b.sort()
	b.reverse()
	return b.slice(0, 3).map(func(x): return snappedf(x, 0.1))


func _snap_walk() -> void:
	await _place(Vector3(140, 0, 100))
	w.auto_pace = "walk"
	w.auto_input = Vector2(0, -1)
	await _watch(1.0)
	var walk := await _watch(3.0)
	w.auto_input = Vector2.ZERO
	w.auto_pace = ""
	var stop := await _watch(1.5)
	_report("snap_walk", {"walking_worst_deg": _worst(walk), "stopping_worst_deg": _worst(stop)})


## Sitting down on a chair a metre behind him and getting up (player.gd sit_down_at / stand_up_from_seat: the tree
## gives him to the clips and takes him back).
func _sit() -> void:
	await _place(Vector3(160, 0, 100))
	_prev_q = {}
	await _watch(0.5)
	var seat := w.global_position + Vector3(0, 0.45, 1.0)
	var fr: Array = []
	var flag := {"going": true, "up": true}               # (a lambda captures values: a dictionary is shared)
	var sit_call := func():
		await w.sit_down_at(seat, 0.0, "Sit")
		flag["going"] = false
	sit_call.call()
	while flag["going"]:
		fr.append_array(await _watch(0.1))
	fr.append_array(await _watch(1.5))
	var downs := fr.duplicate()
	var up_call := func():
		await w.stand_up_from_seat()
		flag["up"] = false
	up_call.call()
	var ups: Array = []
	while flag["up"]:
		ups.append_array(await _watch(0.1))
	ups.append_array(await _watch(1.5))
	_report("sit", {"down_worst_deg": _worst(downs), "up_worst_deg": _worst(ups), "tree_back": w.gait.tree.active if w.gait else false})


## Jumping on the spot and walking off a 1.2 m ledge: the machine's states as they go.
func _jump() -> void:
	await _place(Vector3(180, 0, 100))
	if w.gait == null:
		return
	_prev_q = {}
	var seen: Array = []
	Input.action_press("jump")                             # (Space, as the player presses it)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("jump")
	var fr: Array = []
	var t := 0.0
	while t < 2.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		fr.append(_bone_step())
		if seen.is_empty() or seen[-1] != w.gait.machine:
			seen.append(w.gait.machine)
	_report("jump", {"states": seen, "worst_deg": _worst(fr)})
	_box(Vector3(200, 0.6, 100), Vector3(4, 1.2, 4))
	await _place(Vector3(200, 1.3, 100))
	_prev_q = {}
	seen = []
	fr = []
	w.auto_pace = "walk"
	w.auto_input = Vector2(0, -1)
	t = 0.0
	while t < 4.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		fr.append(_bone_step())
		if seen.is_empty() or seen[-1] != w.gait.machine:
			seen.append(w.gait.machine)
	w.auto_input = Vector2.ZERO
	w.auto_pace = ""
	_report("ledge", {"states": seen, "worst_deg": _worst(fr), "landed_y": snappedf(w.global_position.y, 0.01)})


# ---- starts, stops, the crouch (stages A3-A4): each window's planted-foot slide, worst bone turn in a frame, and the
# lowest any bone comes over the floor (the floor is y 0 here; under it: into the ground) ----
func _window(name: String, secs: float, input: Vector2, pace: String, extra := {}) -> void:
	w.auto_input = input
	w.auto_pace = pace
	w._slide_sum = 0.0
	w._slide_fwd = 0.0
	w._slide_n = 0
	w._slide_prev = {}
	var worst: Array = []
	var low := INF
	var low_at := 0.0
	_drawn_low = INF                                       # (not the frames before this window: a teleport into place)
	var sk: Skeleton3D = w.gait._sk
	var t := 0.0
	while t < secs:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t += dt
		if extra.has("turn"):                                  # (a crouched turn: the keys sweeping round)
			w.auto_input = Vector2(sin(t * float(extra["turn"])), -cos(t * float(extra["turn"]))) * input.length()
		w._measure_slide(dt)
		worst.append(_bone_step())
		for i in sk.get_bone_count():
			if _shown.size() == sk.get_bone_count():
				pass
		if _drawn_low < low:
			low = _drawn_low
			low_at = t
		_drawn_low = INF
	var d := {"secs": secs, "speed": snappedf(_hsp(), 0.01), "slide": snappedf(w._slide_sum / maxf(w._slide_n, 1), 0.01),
		"slide_fwd": snappedf(w._slide_fwd / maxf(w._slide_n, 1), 0.01), "samples": w._slide_n, "worst_deg": _worst(worst),
		"lowest_cm": snappedf(low * 100.0, 0.1), "low_at_s": snappedf(low_at, 0.01), "low_bone": low_bone, "machine": w.gait.machine, "state": w.gait.state}
	_report(name, d)


var low_bone := ""


func _lowest(sk: Skeleton3D) -> float:
	var lo := INF
	for b in ["pelvis", "thigh_l", "thigh_r", "calf_l", "calf_r", "foot_l", "foot_r", "ball_l", "ball_r", "hand_l", "hand_r"]:
		var i := sk.find_bone(b)
		if i >= 0:
			var y := (sk.global_transform * sk.get_bone_global_pose(i)).origin.y - w.global_position.y
			if y < lo:
				lo = y
				low_bone = b
	return lo


func _starts_stops() -> void:
	for pace in ["walk", "jog", "sprint"]:
		await _place(Vector3(6 * ["walk", "jog", "sprint"].find(pace), 0, -100))
		_prev_q = {}
		await _window("start_" + pace, 1.2, Vector2(0, -1), pace)
		await _window("cruise_" + pace, 1.5, Vector2(0, -1), pace)
		await _window("stop_" + pace, 1.4, Vector2.ZERO, "")


func _crouch() -> void:
	await _place(Vector3(30, 0, -100))
	_prev_q = {}
	await _window("stand", 1.0, Vector2.ZERO, "")
	var skk: Skeleton3D = w.gait._sk
	_report("stand_heights", {"body_y": snappedf(w.global_position.y, 0.001), "model_y": snappedf(w.model.position.y, 0.001),
		"skel_y": snappedf(skk.global_position.y, 0.001), "ball_l_y": snappedf((skk.global_transform * skk.get_bone_global_pose(skk.find_bone("ball_l"))).origin.y, 0.001),
		"foot_l_y": snappedf((skk.global_transform * skk.get_bone_global_pose(skk.find_bone("foot_l"))).origin.y, 0.001),
		"pelvis_y": snappedf((skk.global_transform * skk.get_bone_global_pose(skk.find_bone("pelvis"))).origin.y, 0.001),
		"ball_r_y": snappedf((skk.global_transform * skk.get_bone_global_pose(skk.find_bone("ball_r"))).origin.y, 0.001), "ik": w.feet.debug})
	w.set_crouch(true)
	await _window("crouch_down", 0.8, Vector2.ZERO, "")
	await _window("crouch_still", 1.5, Vector2.ZERO, "")
	await _window("crouch_walk", 3.0, Vector2(0, -1), "")
	await _window("crouch_stop", 1.0, Vector2.ZERO, "")
	await _window("crouch_turn", 2.0, Vector2(0, -0.5), "", {"turn": 1.5})
	await _window("crouch_settle", 0.8, Vector2.ZERO, "")
	var up: bool = not w.set_crouch(false)
	await _window("crouch_up", 1.0, Vector2.ZERO, "")
	_report("crouch_capsule", {"stood_up": up, "capsule_h": snappedf(w._capsule.height, 0.01)})
	# under a low bar (1.3 m: a lorry's tail, a counter): in crouched, can't stand there, out the far side, up
	_box(Vector3(60, 1.3 + 0.1, -100 - 4.0), Vector3(3.0, 0.2, 3.0))
	await _place(Vector3(60, 0, -100))
	w.set_crouch(true)
	await _window("crouch_in", 6.5, Vector2(0, -1), "")       # (0.6 m/s: to the bar's middle, z -104)
	w.auto_input = Vector2.ZERO
	await _window("crouch_under", 0.5, Vector2.ZERO, "")
	var z_under := w.global_position.z
	var refused: bool = w.set_crouch(false)                    # (true: still crouched, no room)
	w.auto_input = Vector2(0, -1)
	var t := 0.0
	while w.global_position.z > -100 - 6.2 and t < 6.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
	w.auto_input = Vector2.ZERO
	var stood: bool = not w.set_crouch(false)
	_report("crouch_bar", {"under_at_z": snappedf(z_under, 0.01), "stand_refused_under": refused, "stood_out": stood,
		"head_y": snappedf(w.global_position.y + w._capsule.height, 0.01), "out_z": snappedf(w.global_position.z, 0.01)})
