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
			await call("_" + {"starts": "starts_stops", "crouch": "crouch", "sit": "sit", "jump": "jump", "snap": "snap_walk", "fall": "falls", "reach": "reaches", "look": "looks", "acts": "acts", "pick": "picks", "struck": "struck"}.get(part, part))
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
	await _falls()
	_world_mode = false
	await _reaches()
	await _looks()
	await _acts()
	await _picks()
	await _struck()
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


var _world_mode := false                                   # (falls: compare bones in the world, not each against
                                                            #  its parent: turning his body to lie along the ragdoll
                                                            #  changes every local angle while nothing moves on screen)


func _grab() -> void:
	var sk: Skeleton3D = w.gait._sk
	_shown.resize(sk.get_bone_count())
	for i in sk.get_bone_count():
		_shown[i] = (sk.global_transform.basis * sk.get_bone_global_pose(i).basis).get_rotation_quaternion() if _world_mode \
			else sk.get_bone_pose_rotation(i)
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
	for b in ["pelvis", "spine_02", "head", "thigh_l", "thigh_r", "calf_l", "calf_r", "foot_l", "foot_r", "ball_l", "ball_r", "hand_l", "hand_r"]:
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


# ---- falls (stage A5): a hard knock, limp under physics, lying still, getting up ----
func _falls() -> void:
	_world_mode = true
	for case in [["back", Vector3(0, 0, 5.0)], ["front", Vector3(0, 0, -5.0)], ["wall", Vector3(4.0, 0, 0)]]:
		await _place(Vector3(80, 0, -100 - 8 * ["back", "front", "wall"].find(case[0])))
		if case[0] == "wall":
			_box(w.global_position + Vector3(0.9, 1.0, 0), Vector3(0.3, 2.0, 3.0))
		_prev_q = {}
		_drawn_low = INF
		var states: Array = []
		var fastest := 0.0
		var low := INF
		var low_b := ""
		var worst: Array = []
		var t := 0.0
		var settled_at := -1.0
		var body_low := INF
		var body_low_b := ""
		var up_at := -1.0
		var shots := OS.get_environment("LABSHOTS") != ""
		var shot_at := [0.25, 0.4, 0.45, 0.5, 0.55, 0.6, 1.2, 2.2, 3.4, 3.9, 4.4, 5.2] if OS.get_environment("LABSHOTS") == "early" else [0.25, 0.6, 1.2, 2.2, 3.4, 3.9, 4.4, 5.2]
		if shots:
			_shot_setup()
		w.knock(case[1], true)
		while t < 9.0:
			if shots and not shot_at.is_empty() and t >= float(shot_at[0]):
				shot_at.pop_front()
				await _shot("fall_%s_%.1f" % [case[0], t])
			await get_tree().process_frame
			t += get_process_delta_time()
			var st := "down%d" % int(w._down)
			if states.is_empty() or states[-1] != st:
				states.append(st)
			if w.ragdoll and w.ragdoll.active:
				for n in w.ragdoll.bones:
					var pbn: PhysicalBone3D = w.ragdoll.bones[n]
					fastest = maxf(fastest, pbn.linear_velocity.length())
					var r := ((pbn.get_child(0) as CollisionShape3D).shape as CapsuleShape3D).radius
					if pbn.global_position.y - r < body_low:
						body_low = pbn.global_position.y - r
						body_low_b = n + " at %.2f" % t
			if settled_at < 0.0 and int(w._down) >= 2:
				settled_at = t
			if int(w._down) == 3 or (up_at < 0.0 and settled_at > 0.0):
				var stp := _bone_step()
				worst.append(stp)
				if stp > 40.0:
					print("FALLSNAP %s t %.2f down %d %.1f° ap %s %.2f fades %d" % [case[0], t, int(w._down), stp, w.anim.current_animation,
						w.anim.current_animation_position if w.anim.is_playing() else -1.0, w.gait.fader.fades if w.gait.fader else -1])
			else:
				_bone_step()
			if _drawn_low < low:                         # (the drawn pose: after the simulation)
				low = _drawn_low
				low_b = low_bone + " at %.2f down%d" % [t, int(w._down)]
			_drawn_low = INF
			if up_at < 0.0 and settled_at > 0.0 and w._down == 0.0:
				up_at = t
				break
		_report("fall_" + case[0], {"states": states, "fastest_bone_ms": snappedf(fastest, 0.1), "settled_s": snappedf(settled_at, 0.01),
			"up_s": snappedf(up_at, 0.01), "lowest_bone_cm": snappedf(low * 100.0, 0.1), "lowest_bone": low_b,
			"body_low_cm": snappedf(body_low * 100.0, 0.1), "body_low": body_low_b,
			"getup_worst_deg": _worst(worst), "tree_back": w.gait.tree.active, "capsule_on": not w._shape.disabled,
			"moved_m": snappedf(Vector2(w.global_position.x - 80, w.global_position.z + 100 + 8 * ["back", "front", "wall"].find(case[0])).length(), 0.01)})
		await _watch(1.0)


var _cam: Camera3D


func _shot_setup() -> void:
	if _cam:
		return
	_cam = Camera3D.new()
	_cam.fov = 50.0
	add_child(_cam)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.25, 0.27, 0.3)
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.6)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	add_child(env)
	var floor_mesh := MeshInstance3D.new()                     # (the ground, seen: the boxes are collision only)
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	floor_mesh.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.62, 0.62, 0.6)
	floor_mesh.material_override = fm
	add_child(floor_mesh)


func _shot(name: String) -> void:
	var at := w.global_position + Vector3(0, 0.6, 0)
	if w.ragdoll and w.ragdoll.active:
		at = w.ragdoll.hips()
	_cam.global_position = at + Vector3(3.2, 1.4, 0.6)
	_cam.look_at(at, Vector3.UP)
	_cam.make_current()
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.resize(img.get_width() / 2, img.get_height() / 2)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../build/lab_shots"))
	img.save_jpg(ProjectSettings.globalize_path("res://../build/lab_shots/%s.jpg" % name), 0.85)


# ---- the hand on a surface, the look (stage A5) ----
var _tips := {}                                             # bone → world position as drawn
var _tip_side := "r"


func _grab_tips() -> void:
	var sk: Skeleton3D = w.gait._sk
	_tips.clear()
	for b0 in ["hand_", "index_03_", "middle_03_", "ring_03_", "pinky_03_", "thumb_03_"]:
		for sd2 in ["l", "r"]:
			var b: String = b0 + sd2
			var g := sk.global_transform * sk.get_bone_global_pose(sk.find_bone(b))
			_tips[b] = g.origin
			_tips[b + "_tip"] = g * Vector3(0, 0.025, 0)


func _reaches() -> void:
	var sk: Skeleton3D = w.gait._sk
	if not sk.skeleton_updated.is_connected(_grab_tips):
		sk.skeleton_updated.connect(_grab_tips)
	var cases := [["old", false, 1.0], ["contact+", true, 1.0], ["contact-", true, -1.0]]
	if OS.get_environment("LEFTHAND") != "":
		cases = [["left+", true, 1.0], ["left-", true, -1.0]]
	for case in cases:
		await _place(Vector3(100, 0, -120 - 6 * cases.find(case)))
		var lh: bool = str(case[0]).begins_with("left")
		var sd := "l" if lh else "r"
		var wall_x := w.global_position.x + (-0.55 if lh else 0.55)   # (his right: +X, facing -Z)
		_box(Vector3(wall_x + (-0.1 if lh else 0.1), 1.2, w.global_position.z), Vector3(0.2, 2.4, 2.0))
		await get_tree().physics_frame
		_tip_side = sd
		if lh:
			w.hand_reach.palm_sign_l = case[2]
		else:
			w.hand_reach.palm_sign_r = case[2]
		var point := Vector3(wall_x, 1.15, w.global_position.z - 0.15)
		await get_tree().process_frame
		w.hand_reach.go(point, "open", 1.2, case[1])
		var t := 0.0
		var deepest := -INF
		var deep_b := ""
		var tip_gap := INF
		while t < 1.3:
			await get_tree().process_frame
			t += get_process_delta_time()
			if t < 0.5:
				continue
			for b in _tips:
				var inside: float = ((_tips[b] as Vector3).x - wall_x) * (-1.0 if lh else 1.0)   # (+: into the wall)
				if inside > deepest:
					deepest = inside
					deep_b = b
			tip_gap = minf(tip_gap, ((_tips["middle_03_%s_tip" % sd] as Vector3) - point).length())
		_report("reach_" + case[0], {"deepest_into_wall_cm": snappedf(deepest * 100.0, 0.1), "bone": deep_b,
			"middle_tip_to_point_cm": snappedf(tip_gap * 100.0, 0.1), "ik_error_cm": snappedf(w.hand_reach.ik.error * 100.0, 0.1)})
		await _watch(1.0)


func _looks() -> void:
	await _place(Vector3(120, 0, -120))
	var sk: Skeleton3D = w.gait._sk
	var fwd0: Vector3 = (w.model as Node3D).global_basis.z
	_prev_q = {}
	w.gait.look_back(2.5)
	var worst: Array = []
	var t := 0.0
	while t < 2.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		worst.append(_bone_step())
	var hb := sk.find_bone("head")
	var face: Vector3 = await _face_dir(sk, hb)
	var yaw := rad_to_deg(atan2(fwd0.cross(face).y, fwd0.dot(face)))
	_report("look_back", {"face_turned_deg": snappedf(yaw, 1.0), "worst_deg": _worst(worst)})
	await _watch(1.5)
	face = await _face_dir(sk, hb)
	_report("look_ahead_again", {"face_turned_deg": snappedf(rad_to_deg(atan2(fwd0.cross(face).y, fwd0.dot(face))), 1.0)})


var _face_basis := Basis()


func _face_dir(sk: Skeleton3D, hb: int) -> Vector3:
	var drawn: Array = []
	var cb := func(): drawn.append(sk.global_transform.basis * sk.get_bone_global_pose(hb).basis)
	sk.skeleton_updated.connect(cb)
	await get_tree().process_frame
	await get_tree().process_frame
	sk.skeleton_updated.disconnect(cb)
	var hb_rest := sk.global_transform.basis * sk.get_bone_global_rest(hb).basis
	var b: Basis = drawn[-1] if not drawn.is_empty() else hb_rest
	var model_fwd: Vector3 = (w.model as Node3D).global_basis.z
	var f := (b * hb_rest.inverse()) * model_fwd                     # (the face's forward: the rest's turned as the head is)
	return Vector3(f.x, 0.0, f.z).normalized()


# ---- gestures, reactions, picking up (stage A6) ----
func _acts() -> void:
	await _place(Vector3(140, 0, -120))
	var only := OS.get_environment("ACTSONLY")
	for kind in w.ACTS:
		if only != "" and not (kind in only.split(",")):
			continue
		_prev_q = {}
		_drawn_low = INF
		var worst: Array = []
		var low := INF
		var flag := {"done": false}
		var go := func():
			await w.act(kind)
			flag["done"] = true
		go.call()
		var t := 0.0
		while not flag["done"] and t < 8.0:
			await get_tree().process_frame
			t += get_process_delta_time()
			worst.append(_bone_step())
			low = minf(low, _drawn_low)
			_drawn_low = INF
		var after := await _watch(0.6)
		_report("act_" + kind, {"secs": snappedf(t, 0.01), "worst_deg": _worst(worst), "after_worst_deg": _worst(after),
			"lowest_cm": snappedf(low * 100.0, 0.1), "tree_back": w.gait.tree.active})
	# walking off in the middle of one
	var go2 := func(): await w.act("wave")
	go2.call()
	await _watch(0.6)
	w.auto_pace = "walk"
	w.auto_input = Vector2(0, -1)
	var walk := await _watch(1.0)
	w.auto_input = Vector2.ZERO
	w.auto_pace = ""
	_report("act_walk_off", {"tree_back": w.gait.tree.active, "acting": w.gait.acting, "worst_deg": _worst(walk), "speed": snappedf(_hsp(), 0.01)})


func _picks() -> void:
	var sk: Skeleton3D = w.gait._sk
	if not sk.skeleton_updated.is_connected(_grab_tips):
		sk.skeleton_updated.connect(_grab_tips)
	for case in [["ahead", Vector3(0.1, 0.03, -0.45)], ["side", Vector3(0.35, 0.03, -0.25)], ["far", Vector3(0, 0.03, -1.2)]]:
		await _place(Vector3(160, 0, -120 - 6 * ["ahead", "side", "far"].find(case[0])))
		var point: Vector3 = w.global_position + case[1]
		_prev_q = {}
		var flag := {"done": false, "ok": false}
		var go := func():
			flag["ok"] = await w.pick_up(point)
			flag["done"] = true
		go.call()
		var t := 0.0
		var gap := INF
		var under := -INF
		var worst: Array = []
		while not flag["done"] and t < 6.0:
			await get_tree().process_frame
			t += get_process_delta_time()
			worst.append(_bone_step())
			for b in _tips:
				under = maxf(under, -((_tips[b] as Vector3).y - w.global_position.y))
			var hand_mid: Vector3 = ((_tips.get("middle_03_r", point) as Vector3) + (_tips.get("hand_r", point) as Vector3)) * 0.5
			var hand_mid_l: Vector3 = ((_tips.get("middle_03_l", point) as Vector3) + (_tips.get("hand_l", point) as Vector3)) * 0.5
			gap = minf(gap, minf(hand_mid.distance_to(point), hand_mid_l.distance_to(point)))
		_report("pick_" + case[0], {"done": flag["ok"], "secs": snappedf(t, 0.01), "hand_to_object_cm": snappedf(gap * 100.0, 0.1),
			"finger_under_floor_cm": snappedf(under * 100.0, 0.1), "worst_deg": _worst(worst), "stood": not w.gait.crouched,
			"tree_back": w.gait.tree.active})


## Struck (player.gd _struck_check): things sent at him standing, and a vehicle edging into him; and he walks into a
## parked car (a man leaning on it doesn't roll it). "MOVE {test: struck_<case>}": what he did (nothing, stumbled,
## down), the kick momentum gave him, and the car's drift.
const Profiles := preload("res://scripts/world/physics_profiles.gd")
func _struck() -> void:
	var cases := [["bottle", 0.5, Vector3(0.08, 0.25, 0.08), 10.0], ["crate_slow", 18.0, Vector3(0.5, 0.4, 0.5), 2.0],
		["crate_fast", 18.0, Vector3(0.5, 0.4, 0.5), 8.0], ["drum", 25.0, Vector3(0.55, 0.85, 0.55), 3.0],
		["sack", 50.0, Vector3(0.6, 0.35, 0.45), 6.0], ["car_crawl", 1200.0, Vector3(1.8, 1.4, 4.2), 0.8], ["car_bump", 1200.0, Vector3(1.8, 1.4, 4.2), 4.0]]
	for i in cases.size():
		var cs: Array = cases[i]
		await _place(Vector3(-140 - i * 12.0, 0, -40))
		var sz: Vector3 = cs[2]
		var start := w.global_position + Vector3(-(2.6 + sz.x * 0.5), sz.y * 0.5 + 0.02, 0)
		var body: Node3D
		var speed: float = cs[3]
		if str(cs[0]).begins_with("car"):                 # (a traffic car: kinematic, as city_traffic.gd's)
			var ab := AnimatableBody3D.new()
			ab.sync_to_physics = false
			var c := CollisionShape3D.new()
			var bx := BoxShape3D.new()
			bx.size = Vector3(sz.z, sz.y, sz.x)
			c.shape = bx
			ab.add_child(c)
			add_child(ab)
			ab.global_position = w.global_position + Vector3(-(sz.z * 0.5 + 0.5), sz.y * 0.5, 0)
			body = ab
		else:
			var rb := RigidBody3D.new()
			var c := CollisionShape3D.new()
			var bx := BoxShape3D.new()
			bx.size = sz
			c.shape = bx
			rb.add_child(c)
			Profiles.apply(rb, "crate")
			rb.mass = float(cs[1])
			rb.gravity_scale = 0.0                         # (sent flat at him: a thing thrown, not a fall)
			add_child(rb)
			rb.global_position = start
			rb.linear_velocity = Vector3(speed, 0, 0)
			body = rb
		var t := 0.0
		var stumbled := false
		var down := false
		while t < 2.5:
			if body is AnimatableBody3D:
				body.global_position += Vector3(speed / 60.0, 0, 0)
			await get_tree().physics_frame
			t += 1.0 / 60.0
			stumbled = stumbled or w._stumble > 0.0
			down = down or w._down > 0.0
		var kick := 1.2 * float(cs[1]) / (float(cs[1]) + 70.0) * speed
		_report("struck_" + str(cs[0]), {"kg": cs[1], "at_ms": speed, "kick_ms": snappedf(kick, 0.01),
			"did": "down" if down else ("stumbled" if stumbled else "nothing")})
		body.queue_free()
		while w._down > 0.0 and t < 14.0:                  # (let him get up)
			await get_tree().physics_frame
			t += 1.0 / 60.0
	# leaning on a parked car (a VehicleBody3D on its brake)
	await _place(Vector3(-240, 0, -40))
	var car := VehicleBody3D.new()
	var cc := CollisionShape3D.new()
	var cb := BoxShape3D.new()
	cb.size = Vector3(1.8, 1.4, 4.2)
	cc.shape = cb
	car.add_child(cc)
	car.mass = 1200.0
	add_child(car)
	car.global_position = w.global_position + Vector3(0, 0.71, -3.4)
	for i in 30:
		await get_tree().physics_frame
	var c0 := car.global_position
	w.auto_input = Vector2(0, -1)                         # (forward: -Z, toward the car)
	var t2 := 0.0
	while t2 < 3.0:
		await get_tree().physics_frame
		t2 += 1.0 / 60.0
	w.auto_input = Vector2.ZERO
	_report("struck_lean_on_car", {"car_moved_m": snappedf(Vector2(car.global_position.x - c0.x, car.global_position.z - c0.z).length(), 0.001),
		"he_reached_it": w.global_position.z < c0.z + 2.6, "he_stood": w._down == 0.0})
	car.queue_free()
