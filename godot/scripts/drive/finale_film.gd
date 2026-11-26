extends Node
## Part 1's last ride as a film (the user: "make the uphill driving a cutscene"): story.gd's "finale" hands over to
## the mountain drive at dawn, and instead of the whole climb at the wheel, a short film of it, cut between cameras
## along the ghat: the foot of the ghat at sunrise, hairpin 1 from above, into the forest, the valley from hairpin 3,
## alongside him on the climb, hairpin 6 from above, the forest check post waving him through, the upper valley, the
## high slopes, and The Mist Village's gate. Karthik rides his own scooter in every shot (jeep.gd's autopilot on the
## real road, each shot starting him a little before its camera: the cuts hide the jumps); letterbox bars, no HUD,
## no input. At the gate the game's own ending plays (drive_game.gd _arrive: the title, "Part 2 begins here"), then
## the bars lift and he's his own again: park, F, walk in. Hold Enter (or Esc) to skip to the gate.
##
## The cameras use route.gd's frame along the road (frame_at: +Z forward, +X left, +Y up), as ghat_shots.gd does:
##   d       metres along the route where the camera stands; side (left +), up
##   look    metres ahead of d it looks at (lside, lup there), or "watch": it turns to follow him
##   track   rides alongside him (side, up, ahead), looking at him
##   jeep    where he's put at the cut: metres before the camera's d (lead), at what speed (m/s)
##   secs    how long the shot holds
## approximation: a shot whose road isn't there (a short route in a test) is left out.

signal finished

const SHOTS := [
	{"id": "dawn_foot", "at": "start", "d": 70.0, "side": -3.2, "up": 1.3, "watch": true, "lead": 70.0, "secs": 8.0},
	{"id": "hp1_above", "d": 11656.0, "side": -30.0, "up": 26.0, "watch": true, "lead": 75.0, "secs": 9.0},
	{"id": "forest_edge", "d": 12200.0, "side": 4.5, "up": 1.7, "watch": true, "lead": 45.0, "secs": 7.0},
	{"id": "hp3_valley", "d": 13081.0, "side": 6.0, "up": 1.7, "look": 10.0, "lside": 120.0, "lup": -30.0, "lead": 30.0, "secs": 7.0},
	{"id": "alongside", "d": 15560.0, "track": true, "side": 5.5, "up": 1.6, "ahead": 2.5, "lead": 0.0, "secs": 8.0},
	{"id": "hp6_above", "d": 16919.0, "side": -30.0, "up": 26.0, "watch": true, "lead": 75.0, "secs": 9.0},
	{"id": "checkpost", "at": "checkpost", "d": 12.0, "side": -5.0, "up": 2.0, "watch": true, "lead": 70.0, "secs": 7.0},
	{"id": "high_slopes", "d": 18800.0, "side": 3.0, "up": 12.0, "watch": true, "lead": 50.0, "secs": 6.0},
	{"id": "gate", "at": "end", "d": -14.0, "side": 5.0, "up": 2.2, "watch": true, "lead": 150.0, "secs": 40.0, "last": true},
]
const SPEED := 9.0                     # m/s he's riding at when a shot starts (the autopilot carries on from there)
const AFTER_GATE := 7.0                # seconds the gate shot holds once he's there (the title over it)

var game                               # drive_game.gd
var playing := false
var cam: Camera3D
var shots: Array = []
var shot_i := -1
var shot_t := 0.0
var _arrived_t := -1.0
var _bars: CanvasLayer
var _skip_t := 0.0
var _skip_label: Label
var _hidden: Array = []
var log_shots := false                 # (testing: --finale --filmtest: each shot printed, a picture of each)
var shot_dir := ""


func start() -> void:
	var r = game.route
	var start_d: float = float(r.marks.get("ghat_start", 300.0)) - 300.0   # (where the finale puts him: drive_game.gd)
	for s in SHOTS:
		var sh: Dictionary = (s as Dictionary).duplicate()
		var base := 0.0
		match str(sh.get("at", "")):
			"start":
				base = start_d
			"checkpost":
				base = float(r.marks.get("checkpost", -1.0))
				if base < 0.0:
					continue
			"end":
				base = r.length
		sh["d"] = base + float(sh["d"])
		sh["jd"] = float(sh["d"]) - float(sh["lead"])
		if float(sh["jd"]) < start_d - 1.0 or float(sh["d"]) > r.length + 1.0:
			continue
		shots.append(sh)
	shots.sort_custom(func(a, b): return float(a["jd"]) < float(b["jd"]))
	var keep: Array = []                                   # (two shots in the same stretch of road: the first)
	for sh in shots:
		if keep.is_empty() or float(sh["jd"]) > float(keep[-1]["d"]) + 20.0 or sh.get("last", false):
			keep.append(sh)
	shots = keep
	cam = Camera3D.new()
	cam.fov = 50.0
	cam.far = 4000.0
	add_child(cam)
	_make_bars()
	for n in [game.ui_speed, game.ui_meta, game.ui_objective, game.ui_status, game.ui_help, game.ui_progress, game.ui_message,
			game.get("map_ui"), game.get("minimap"), game.get("ui_debug")]:
		if n is CanvasItem and (n as CanvasItem).visible:
			(n as CanvasItem).visible = false
			_hidden.append(n)
	for n in [game.ui_title, game.ui_subtitle]:          # (the road's stage captions: not over the film)
		(n as CanvasItem).visible = false
	if game.elephants:
		game.elephants.state = "done"                    # (the herd isn't on the road this morning)
	game.jeep.autopilot = true
	playing = true
	print("FINALE film: %d shots, %s" % [shots.size(), ", ".join(shots.map(func(s): return str(s["id"])))])
	_cut(0)


func _make_bars() -> void:
	_bars = CanvasLayer.new()
	_bars.layer = 30
	add_child(_bars)
	for top in [true, false]:
		var b := ColorRect.new()
		b.color = Color.BLACK
		b.anchor_left = 0.0
		b.anchor_right = 1.0
		b.anchor_top = 0.0 if top else 0.885
		b.anchor_bottom = 0.115 if top else 1.0
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bars.add_child(b)
	_skip_label = Label.new()
	_skip_label.text = "Hold Enter to skip" if str(game._finale.get("lang", "en")) == "en" else "தவிர்க்க Enter-ஐ அழுத்திப் பிடிங்க"
	_skip_label.add_theme_font_size_override("font_size", 14)
	_skip_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	_skip_label.anchor_left = 1.0
	_skip_label.anchor_right = 1.0
	_skip_label.anchor_top = 1.0
	_skip_label.anchor_bottom = 1.0
	_skip_label.offset_left = -260.0
	_skip_label.offset_top = -40.0
	_skip_label.offset_right = -24.0
	_skip_label.offset_bottom = -14.0
	_skip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_bars.add_child(_skip_label)


## A cut: he's put on the road where this shot needs him (unless he's already there, riding on), the camera there.
func _cut(i: int) -> void:
	shot_i = i
	shot_t = 0.0
	if i >= shots.size():
		_end()
		return
	var sh: Dictionary = shots[i]
	var jd: float = float(sh["jd"])
	if absf(float(game.d) - jd) > 25.0 or i == 0:
		game._place_jeep(jd)
		game.jeep.linear_velocity = game.jeep.forward() * SPEED
		game.d = jd
	_place_cam(sh, true)
	if log_shots:
		print("FINALE shot %d %s at d=%.0f (he's at %.0f)" % [i, sh["id"], float(sh["d"]), float(game.d)])
		if shot_dir != "":
			get_tree().create_timer(minf(float(sh["secs"]) * 0.6, 4.0)).timeout.connect(_picture.bind(str(sh["id"])))


func _picture(id: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/finale_%02d_%s.jpg" % [shot_dir, shot_i, id], 0.88)


func _place_cam(sh: Dictionary, snap: bool) -> void:
	var r = game.route
	var target: Vector3 = game.jeep.global_position + Vector3.UP * 1.0
	var pos: Vector3
	if sh.get("track", false):
		var jt: Transform3D = r.frame_at(float(game.d))
		pos = game.jeep.global_position + jt.basis.x * float(sh["side"]) + Vector3.UP * float(sh["up"]) + jt.basis.z * float(sh.get("ahead", 0.0))
		pos.y = maxf(pos.y, game.jeep.global_position.y + 0.8)
		cam.global_position = pos if snap else cam.global_position.lerp(pos, 0.18)
		cam.look_at(target, Vector3.UP)
		cam.make_current()
		return
	var f: Transform3D = r.frame_at(float(sh["d"]))
	pos = f.origin + f.basis.x * float(sh["side"]) + Vector3.UP * float(sh["up"])
	cam.global_position = pos
	if sh.get("watch", false):
		if pos.distance_to(target) > 0.5:
			cam.look_at(target, Vector3.UP)
	else:
		var lf: Transform3D = r.frame_at(float(sh["d"]) + float(sh.get("look", 10.0)))
		cam.look_at(lf.origin + lf.basis.x * float(sh.get("lside", 0.0)) + Vector3.UP * float(sh.get("lup", 1.4)), Vector3.UP)
	cam.make_current()


func _process(dt: float) -> void:
	if not playing:
		return
	shot_t += dt
	var sh: Dictionary = shots[shot_i]
	_place_cam(sh, false)
	# skip: Enter or Esc held a second: to the gate
	if Input.is_key_pressed(KEY_ENTER) or Input.is_key_pressed(KEY_KP_ENTER) or Input.is_key_pressed(KEY_ESCAPE):
		_skip_t += dt
		if _skip_t > 1.0 and not sh.get("last", false):
			_skip_t = 0.0
			print("FINALE skipped to the gate")
			_cut(shots.size() - 1)
			return
	else:
		_skip_t = 0.0
	if sh.get("last", false):
		if game.arrived and _arrived_t < 0.0:
			_arrived_t = shot_t
			game.jeep.in_throttle = 0.0                   # (he rolls to a stop at the gate)
			game.jeep.in_brake = 0.6
			for n in [game.ui_title, game.ui_subtitle]:       # (the ending's title, the bars lifted off it)
				(n as CanvasItem).visible = true
			if is_instance_valid(_bars):
				var tw := create_tween()
				for b in _bars.get_children():
					tw.parallel().tween_property(b, "modulate:a", 0.0, 1.2)
			if log_shots and shot_dir != "":
				get_tree().create_timer(2.5).timeout.connect(_picture.bind("gate_title"))
		if (_arrived_t >= 0.0 and shot_t - _arrived_t > AFTER_GATE) or shot_t > float(sh["secs"]) + AFTER_GATE:
			_end()
		return
	if shot_t >= float(sh["secs"]):
		_cut(shot_i + 1)


## The film's over: the bars lift, the HUD back, the drive's camera, the scooter his again (stopped).
func _end() -> void:
	if not playing:
		return
	playing = false
	game.jeep.autopilot = false
	game.jeep.in_throttle = 0.0
	game.jeep.in_brake = 0.0
	game.jeep.linear_velocity = Vector3.ZERO
	for n in _hidden:
		if is_instance_valid(n):
			(n as CanvasItem).visible = true
	if is_instance_valid(_bars):
		_bars.queue_free()
	game.cam.make_current()
	if not game.arrived:                                 # (ended before the gate: the gate's ending still plays)
		game._place_jeep(game.route.length - 25.0)
	print("FINALE film over (arrived %s, d=%.0f of %.0f)" % [str(game.arrived), float(game.d), float(game.route.length)])
	finished.emit()
	if log_shots:                                        # (testing: a last look at him at the gate, his own again)
		await get_tree().create_timer(3.0).timeout
		if shot_dir != "":
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("%s/finale_99_after.jpg" % shot_dir, 0.88)
		get_tree().quit()
