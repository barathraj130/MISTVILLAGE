extends Node3D
## What a car leaves in the air as it drives (the user, 2026-12-15: "vfx for everything", driving first), made here
## from particles (no files), small and quiet so it never pulls the eye from the road. jeep.gd adds one to itself.
##   tyre smoke   the tyres sliding on a hard road (jeep.slip): grey puffs off the rear wheels
##   dust         off the tarmac on dry ground (gravel, earth, shoulder): a brown trail by speed
##   spray        a wet road (the weather's grip): a fine mist off the wheels at speed
##   exhaust      a puff from the tailpipe when he opens the throttle low down (not on a scooter's quiet idle)
##   glow         a soft halo on each headlamp while the lights are on: the lamps read at night from outside
##   drops        rain hitting the bonnet and roof (the city's rain falling): small splashes
## --nodrivefx: off (testing).

const Sfx := preload("res://scripts/audio/sfx.gd")
var car                                  # the jeep.gd VehicleBody3D this sits on
const Vfx := preload("res://scripts/fx/vfx.gd")
const FWD := 1.0                         # (jeep.gd FWD: it drives along +Z)
var _smoke: Array = []                   # [CPUParticles3D] per rear wheel
var _dust: Array = []
var _spray: Array = []
var _exhaust: CPUParticles3D
var _drops: CPUParticles3D
var _glows: Array = []                   # [[MeshInstance3D, SpotLight3D]]
var _thr_prev := 0.0
var _puff_t := 0.0
var _look_t := 0.0
var _raining := false
var _ind_on := false                     # the indicator lamp's last state (a tick as it lights, a tock as it goes)
var _wipe_t := 0.0
var _roof: AudioStreamPlayer        # rain drumming on the roof (a car's, not a two-wheeler's)
var _front_was := 0.0                    # the front's damage before a hit (the lamps go past 0.45, the windscreen past 0.65)


static func attach(c: Node3D) -> void:
	if "--nodrivefx" in OS.get_cmdline_user_args():
		return
	var fx = (load("res://scripts/drive/drive_fx.gd") as GDScript).new()
	fx.name = "DriveFx"
	fx.car = c
	c.add_child(fx)


func _puffs(at: Vector3, amount: int, life: float, size: float, col: Color, vel: Vector2, grow: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.emitting = false
	p.local_coords = false                 # (left behind in the world as the car goes on)
	p.position = at
	p.direction = Vector3(0, 1, 0)
	p.spread = 35.0
	p.initial_velocity_min = vel.x
	p.initial_velocity_max = vel.y
	p.gravity = Vector3(0, 0.25, 0)
	p.damping_min = 1.5
	p.damping_max = 3.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.15
	p.mesh = Vfx.quad(size, col)
	var c := Curve.new()                    # (grows as it spreads)
	c.add_point(Vector2(0, 0.5))
	c.add_point(Vector2(1, grow))
	p.scale_amount_curve = c
	var g := Gradient.new()                 # (fades in quickly, out slowly)
	g.set_color(0, Color(1, 1, 1, 0))
	g.add_point(0.12, Color(1, 1, 1, 1))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0))
	p.color_ramp = g
	add_child(p)
	return p


func _ready() -> void:
	if car.has_signal("impacted"):
		car.impacted.connect(_on_impacted)
		_front_was = float((car.get("damage") as Dictionary).get("front", 0.0)) if car.get("damage") is Dictionary else 0.0
	var rear: Array = []
	for w in car.get("_wheels"):
		var wn := w as Node3D
		if wn and wn.position.z * FWD < 0.0:
			rear.append(wn)
	if rear.is_empty():
		for w in car.get("_wheels"):
			rear.append(w)
	var back := 0.0
	for w in rear:
		var at: Vector3 = (w as Node3D).position
		var r := float((w as VehicleWheel3D).wheel_radius) if w is VehicleWheel3D else 0.33
		var ground := at - Vector3(0, r * 0.9, 0)
		back = minf(back, at.z * FWD)
		_smoke.append(_puffs(ground, 26, 1.8, 0.9, Color(0.82, 0.82, 0.84, 0.32), Vector2(0.4, 1.2), 3.0))
		_dust.append(_puffs(ground, 22, 2.2, 1.0, Color(0.62, 0.5, 0.36, 0.28), Vector2(0.3, 1.0), 3.2))
		_spray.append(_puffs(ground + Vector3(0, 0.1, 0), 18, 0.8, 0.6, Color(0.85, 0.88, 0.9, 0.18), Vector2(0.8, 1.8), 2.2))
	var two: bool = car.get("two_wheeler")
	var tail := Vector3(0.0 if two else 0.35, 0.28, (back - (0.25 if two else 0.75)) * FWD)
	_exhaust = _puffs(tail, 10, 1.1, 0.35, Color(0.55, 0.56, 0.6, 0.22), Vector2(0.2, 0.6), 2.6)
	_exhaust.direction = Vector3(0, 0.3, -FWD)
	_exhaust.spread = 15.0
	if not two:                              # rain on the bonnet and the roof
		_drops = CPUParticles3D.new()
		_drops.amount = 40
		_drops.lifetime = 0.18
		_drops.emitting = false
		_drops.local_coords = true
		_drops.position = Vector3(0, 1.45, 0.4 * FWD)
		_drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_drops.emission_box_extents = Vector3(0.75, 0.25, 1.3)
		_drops.direction = Vector3(0, 1, 0)
		_drops.spread = 60.0
		_drops.initial_velocity_min = 0.6
		_drops.initial_velocity_max = 1.2
		_drops.gravity = Vector3(0, -9.8, 0)
		_drops.mesh = Vfx.quad(0.05, Color(0.85, 0.9, 1.0, 0.5), true)
		add_child(_drops)
	for l in car.get("_headlights"):          # a halo on each main lamp (the low beam's fill has none)
		var s := l as SpotLight3D
		if s == null or s.spot_range < 60.0:
			continue
		var g := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.32, 0.32)
		var m := StandardMaterial3D.new()
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_texture = Vfx.soft_dot()
		m.albedo_color = Color(0.9, 0.94, 1.0, 0.4)
		m.no_depth_test = false
		qm.material = m
		g.mesh = qm
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.position = s.position - Vector3(0, 0, 0.32) * FWD   # (just on the lens: the light itself sits 0.35 m ahead of it)
		g.visible = false
		add_child(g)
		_glows.append([g, s])


func _process(dt: float) -> void:
	var v := absf(float(car.speed))
	var surf := str(car.get("surface"))
	var paved := surf in ["asphalt", "concrete"]
	var wet01 := clampf((1.0 - float(car.get("_weather_grip"))) / 0.28, 0.0, 1.0)
	var slip := float(car.get("slip"))
	var burnt: bool = car.get("burnt")
	_look_t -= dt
	if _look_t <= 0.0:                       # (the city's rain, looked at twice a second)
		_look_t = 0.5
		var w = get_tree().current_scene.get("weather") if get_tree().current_scene else null
		var r = w.get("_rain") if w else null
		_raining = r != null and (r as GPUParticles3D).emitting
	for p in _smoke:
		(p as CPUParticles3D).emitting = not burnt and paved and wet01 < 0.4 and slip > 0.35 and v > 2.0   # (a wet road throws water, not smoke)
	for p in _dust:
		(p as CPUParticles3D).emitting = not burnt and not paved and wet01 < 0.35 and v > 3.0
		(p as CPUParticles3D).speed_scale = clampf(0.6 + v / 20.0, 0.6, 1.6)
	for p in _spray:
		(p as CPUParticles3D).emitting = not burnt and wet01 > 0.4 and v > 7.0
	var thr := float(car.get("in_throttle"))
	_puff_t -= dt
	if thr > 0.55 and _thr_prev <= 0.55 and v < 8.0 and not burnt:
		_puff_t = 0.6                        # (a puff as he puts his foot down from slow)
	_thr_prev = thr
	_exhaust.emitting = _puff_t > 0.0
	if _drops:
		_drops.emitting = _raining and not bool(car.get("cockpit"))
	if "--fxlog" in OS.get_cmdline_user_args() and int(Time.get_ticks_msec() / 1000) != int((Time.get_ticks_msec() - dt * 1000.0) / 1000):
		print("FX v=%.1f %s wet=%.2f slip=%.2f thr=%.2f smoke=%s dust=%s spray=%s exhaust=%s drops=%s" % [v, surf, wet01, slip, thr,
			(_smoke[0] as CPUParticles3D).emitting if _smoke else false, (_dust[0] as CPUParticles3D).emitting if _dust else false,
			(_spray[0] as CPUParticles3D).emitting if _spray else false, _exhaust.emitting, _drops.emitting if _drops else false])
	_ticks_and_wipers(dt, v)
	_rain_roof(dt)
	var on: bool = car.get("lights_on")
	for gs in _glows:
		(gs[0] as MeshInstance3D).visible = on and (gs[1] as SpotLight3D).visible


## Inside the car, by sound: the indicator's relay ticks as the lamp lights and tocks as it goes out (in step with
## jeep.gd's blink); in the rain the wipers swish across the glass (a car's, not a two-wheeler's), quicker when fast.
func _ticks_and_wipers(dt: float, v: float) -> void:
	var ind := int(car.get("indicator"))
	var lit := ind != 0 and fmod(float(car.get("_blink")), 0.66) < 0.36
	if lit != _ind_on:
		_ind_on = lit
		Sfx.play(self, "tick" if lit else "tock", null, -16.0, 0.0)
	if _raining and not bool(car.get("two_wheeler")) and not bool(car.get("burnt")):
		_wipe_t -= dt
		if _wipe_t <= 0.0:
			_wipe_t = 0.85 if v > 12.0 else 1.25
			Sfx.play(self, "wiper", null, -22.0, 0.04)
	else:
		_wipe_t = 0.0


## Rain drumming on the roof, from inside (a recording: assets/sfx/rain_car_roof), fading in and out with the rain.
func _rain_roof(dt: float) -> void:
	var want: bool = _raining and not bool(car.get("two_wheeler")) and not bool(car.get("burnt"))
	if want and _roof == null:
		var s := Sfx.looped("rain_car_roof")
		if s == null:
			return
		_roof = AudioStreamPlayer.new()
		_roof.stream = s
		_roof.volume_db = -60.0
		add_child(_roof)
		_roof.play(randf() * 10.0)
	if _roof:
		var to := -15.0 if want else -60.0
		_roof.volume_db = move_toward(_roof.volume_db, to, dt * 20.0)
		if not want and _roof.volume_db <= -59.0:
			_roof.queue_free()
			_roof = null


## Glass in a crash: the headlamps breaking (the front past 0.45, jeep.gd) and the windscreen cracking (past 0.65).
func _on_impacted(zone: String, _severity: float, _other: Object) -> void:
	if zone != "front" or bool(car.get("two_wheeler")):
		return
	var now := float((car.get("damage") as Dictionary).get("front", 0.0))
	var at: Vector3 = car.global_position + car.global_basis.z * FWD * 1.8 + Vector3.UP * 0.7
	if _front_was < 0.65 and now >= 0.65:
		Sfx.play(self, "glass_break", at, -6.0, 0.03)
		Vfx.spawn(self, "glass", at, car.global_basis.z * FWD + Vector3.UP * 0.3, 0.8)
	elif _front_was < 0.45 and now >= 0.45:
		Sfx.play(self, "bottle_smash", at, -8.0, 0.05)
		Vfx.spawn(self, "glass", at, car.global_basis.z * FWD, 0.5)
	_front_was = now


## (testing) --fxshot=/abs/dir: every effect on at once, the lights on, then a picture from behind and one from the
## front (fx_rear.jpg, fx_front.jpg), and quit. With --clock=21:00 for the glow, --weather=rain for the drops.
var _shot_t := 0.0
var _shot_dir := ""
var _cam: Camera3D


func _enter_tree() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fxshot="):
			_shot_dir = a.get_slice("=", 1)
			process_priority = 1000                  # (after the camera rig: the shot's camera wins)


func _physics_process(dt: float) -> void:
	if _shot_dir == "":
		return
	_shot_t += dt
	if _shot_t < 6.0:
		return
	if car.has_method("set_lights") and not car.get("lights_on"):
		car.set_lights(true)
	for p in _smoke + _dust + _spray + [_exhaust] + ([_drops] if _drops else []):
		(p as CPUParticles3D).emitting = true
	set_process(false)                               # (held on: _process would switch them by the road)
	for gs in _glows:
		(gs[0] as MeshInstance3D).visible = true
	if _cam == null:                                 # (its own camera: the game's rig would move the view back)
		_cam = Camera3D.new()
		get_tree().current_scene.add_child(_cam)
	var cam := _cam
	cam.make_current()
	var ct: Transform3D = car.global_transform
	var front := _shot_t > 9.0
	cam.global_position = ct.origin + ct.basis.z * FWD * (7.0 if front else -7.0) + ct.basis.x * 3.0 + Vector3.UP * 1.8
	cam.look_at(ct.origin + Vector3.UP * 0.6)
	if absf(_shot_t - 8.5) < dt * 0.6 or absf(_shot_t - 11.5) < dt * 0.6:
		var f := _shot_dir + ("/fx_front.jpg" if front else "/fx_rear.jpg")
		get_viewport().get_texture().get_image().save_jpg(f, 0.85)
		print("FXSHOT %s smoke %d dust %d spray %d glows %d drops %s" % [f, _smoke.size(), _dust.size(), _spray.size(), _glows.size(), _drops != null])
	if _shot_t > 12.0:
		get_tree().quit()
