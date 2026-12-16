extends Node3D
## The city's small moving things, made here (the effects list's B items, 2026-12-16; street_sound.gd adds it):
##   outdoors, at night   moths round the street lamps nearest him (city_streamer.gd's "Lamps", a lamp head each)
##   outdoors, by day     now and then a few leaves and a little dust carried on the wind past him
##   tea stalls           steam off the kettle at the tea and bajji stalls near him (food_shops.gd's stalls)
##   rain                 rings on the ground round him where the drops land
##   traffic              a dark puff from a bus or a lorry pulling away near him
##   rooms                the home's pooja lamp: a thin thread of incense smoke; the prison's and the godown's light:
##                        dust turning in it; and both echo (a reverb on the voices and effects while he's in them);
##                        at home in the evening, the neighbours' TV through the wall (synth.gd tv_babble, no words)
## And their sounds (recordings, assets/sfx): the tea stall's spoon in a tumbler, tumblers set down, milk poured, the
## kettle on the boil; shop shutters going up in the morning and down at night; now and then by day a wedding's
## nadaswaram far off (instrumental); rain on the roof while he's indoors; a story room's own sound (room_sound.gd,
## as the rooms he walks into have: the station's stamps, the office's typing, the bank's token bell, the godown's
## pigeons); at home in the early morning a bucket filling in the bathroom.
## Everything is off indoors where it's an outdoor thing, and looked at a few times a second, not every frame.
##   --ambientlog   what's on, every two seconds

const Vfx := preload("res://scripts/fx/vfx.gd")
const Synth := preload("res://scripts/audio/synth.gd")
const LAMP_HEAD := Vector3(0, 7.82, 1.75)            # (city_streamer.gd _lamp: the head, in the pole's frame)
const ECHO_ROOMS := ["prison", "godown"]
const Sfx := preload("res://scripts/audio/sfx.gd")
const RoomSound := preload("res://scripts/city/room_sound.gd")
const STALL_SOUNDS := ["tea_stir", "steel_clatter", "milk_pour", "tea_stir"]
var _stall_t := 3.0
var _shutter_t := 12.0
var _nada_t := 150.0
var _kettle: AudioStreamPlayer3D
var _rain_in: AudioStreamPlayer

var city
var street                                           # street_sound.gd (its clock and listener)
var _moths: Array = []
var _steam: Array = []
var _wind: CPUParticles3D
var _ripples: CPUParticles3D
var _look := 0.0
var _gust := 8.0
var _log := 0.0
var _room_done: Node3D = null
var _echo := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	for i in 3:
		var m := _particles(12, 1.6, Vfx.quad(0.05, Color(1.0, 0.95, 0.8, 0.9), true))
		m.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		m.emission_sphere_radius = 0.55
		m.direction = Vector3.UP
		m.spread = 180.0
		m.initial_velocity_min = 0.4
		m.initial_velocity_max = 1.1
		m.gravity = Vector3.ZERO
		m.orbit_velocity_min = 0.6
		m.orbit_velocity_max = 1.4
		m.tangential_accel_min = -2.0
		m.tangential_accel_max = 2.0
		_moths.append(m)
	for i in 3:
		var s := _particles(12, 2.2, Vfx.quad(0.18, Color(1, 1, 1, 0.3)))
		s.direction = Vector3.UP
		s.spread = 12.0
		s.initial_velocity_min = 0.25
		s.initial_velocity_max = 0.45
		s.gravity = Vector3(0.15, 0.1, 0)
		s.scale_amount_curve = _grow(0.5, 3.0)
		s.color_ramp = _fade()
		_steam.append(s)
	_wind = _particles(14, 4.0, Vfx.quad(0.12, Color(0.55, 0.45, 0.28, 0.85)))
	_wind.one_shot = true
	_wind.explosiveness = 0.6
	_wind.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_wind.emission_box_extents = Vector3(3.0, 0.3, 3.0)
	_wind.direction = Vector3(1, 0.25, 0.3)
	_wind.spread = 25.0
	_wind.initial_velocity_min = 2.5
	_wind.initial_velocity_max = 4.5
	_wind.gravity = Vector3(0, -0.6, 0)
	_wind.angular_velocity_min = -180.0
	_wind.angular_velocity_max = 180.0
	_wind.color_ramp = _fade()
	var rq := QuadMesh.new()                            # (a ring lying on the ground: a flat disc, faded at its middle)
	rq.size = Vector2(0.25, 0.25)
	rq.orientation = PlaneMesh.FACE_Y
	var rm := StandardMaterial3D.new()
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_texture = _ring()
	rm.albedo_color = Color(0.85, 0.9, 0.95, 0.5)
	rm.vertex_color_use_as_albedo = true
	rq.material = rm
	_ripples = _particles(70, 0.45, rq)
	_ripples.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_ripples.emission_box_extents = Vector3(7.0, 0.0, 7.0)
	_ripples.gravity = Vector3.ZERO
	_ripples.initial_velocity_max = 0.0
	_ripples.scale_amount_curve = _grow(0.3, 2.2)
	_ripples.color_ramp = _fade()


func _particles(amount: int, life: float, mesh: Mesh) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.mesh = mesh
	p.emitting = false
	p.local_coords = false
	add_child(p)
	return p


func _grow(a: float, b: float) -> Curve:
	var c := Curve.new()                               # (its range first: a point outside it is clipped)
	c.max_value = maxf(a, b)
	c.add_point(Vector2(0, a))
	c.add_point(Vector2(1, b))
	return c


func _fade() -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.add_point(0.15, Color(1, 1, 1, 1))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0))
	return g


static var _ring_tex: ImageTexture
static func _ring() -> ImageTexture:
	if _ring_tex:
		return _ring_tex
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x - n / 2.0 + 0.5, y - n / 2.0 + 0.5).length() / (n / 2.0)
			var a := clampf(1.0 - absf(d - 0.8) / 0.12, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_ring_tex = ImageTexture.create_from_image(img)
	return _ring_tex


func _process(dt: float) -> void:
	if city == null or street == null:
		return
	_rooms()
	_look -= dt
	if _look > 0.0:
		return
	_look = 0.33
	var inside: bool = bool(city.indoors) or (city.doors != null and not (city.doors.inside as Dictionary).is_empty())
	var at: Vector3 = street._listener()
	var h: float = street._hour()
	var night := h < 6.0 or h > 19.0
	var rain := 0.0
	if city.fines and city.fines.sim:
		rain = float(city.fines.sim.wx["rain"])
	# moths: the nearest lamps' heads within 45 m, at night, not in the rain
	var heads: Array = []
	if night and not inside and rain < 0.3:
		heads = _lamp_heads(at, 45.0)
	for i in _moths.size():
		var m: CPUParticles3D = _moths[i]
		if i < heads.size():
			if not m.emitting or m.global_position.distance_to(heads[i]) > 0.5:
				m.global_position = heads[i] - Vector3(0, 0.1, 0)
			m.emitting = true
		else:
			m.emitting = false
	# steam off the tea and bajji stalls near him, by day and evening (their hours: food_shops.gd)
	var stalls: Array = []
	if not inside and city.get("food_shops") != null:
		for st in city.food_shops.stalls:
			if str(st["kind"]) in ["tea_stall", "bajji_stall", "tea"] and (st["pos"] as Vector3).distance_to(at) < 35.0:
				stalls.append(st)
	stalls.sort_custom(func(a, b): return (a["pos"] as Vector3).distance_to(at) < (b["pos"] as Vector3).distance_to(at))
	for i in _steam.size():
		var s: CPUParticles3D = _steam[i]
		if i < stalls.size() and h > 5.5 and h < 22.0:
			s.global_position = (stalls[i]["pos"] as Vector3) + Vector3(0, 1.15, 0)
			s.emitting = true
		else:
			s.emitting = false
	_sounds(at, h, inside, rain, stalls)
	# the wind: a gust of leaves and dust past him now and then, by day, dry
	_gust -= 0.33
	if _gust <= 0.0:
		_gust = _rng.randf_range(10.0, 25.0)
		if not inside and not night and rain < 0.05:
			_wind.global_position = at - Vector3(2.5, 0.6, 1.0)
			_wind.restart()
			_wind.emitting = true
	# rain rings round him on the ground
	_ripples.emitting = rain > 0.15 and not inside
	if _ripples.emitting:
		var gy: float = at.y - 1.5
		if city.get("walker") != null and is_instance_valid(city.walker):
			gy = city.walker.global_position.y + 0.03
		elif city.get("car") != null:
			gy = city.car.global_position.y - 0.45
		_ripples.global_position = Vector3(at.x, gy, at.z)
		_ripples.speed_scale = clampf(0.5 + rain, 0.6, 1.4)
	# exhaust: buses and lorries pulling away near him
	if not inside and city.traffic:
		for v in city.traffic.vehicles:
			var k := str(v["kind"])
			if k != "bus" and k != "lorry":
				continue
			var p: Vector3 = v["pos"]
			var sp := float(v["speed"])
			var was := float(v.get("_fx_sp", sp))
			v["_fx_sp"] = sp
			if was < 0.8 and sp >= 0.8 and p.distance_to(at) < 40.0:
				var back: Vector3 = p - (v["fwd"] as Vector3) * (float(v["half"]) + 0.2) + Vector3(0, 0.5, 0)
				Vfx.spawn(self, "smoke", back, -(v["fwd"] as Vector3) + Vector3.UP * 0.4, 0.9)
	if "--ambientlog" in OS.get_cmdline_user_args():
		_log -= 0.33
		if _log <= 0.0:
			_log = 2.0
			var near := INF
			var groups := get_tree().get_nodes_in_group("city_lamps")
			var near_at := Vector3.ZERO
			for e in _lamp_heads(at, 400.0).slice(0, 1):
				near = (e as Vector3).distance_to(at)
				near_at = e
			print("AMBIENT h %.1f inside %s rain %.2f moths %d steam %d ripples %s echo %s (lamp sets %d, nearest lamp %.0f m at %.0f,%.0f)" % [h, str(inside), rain,
				heads.size(), mini(stalls.size(), 3), str(_ripples.emitting), str(_echo), groups.size(), near, near_at.x, near_at.z])
	for a in OS.get_cmdline_user_args():                 # (testing: --ambientshot=/abs/file.jpg, the moths round a lamp)
		if a.begins_with("--ambientshot=") and (_moths[0] as CPUParticles3D).emitting and not has_meta("shot"):
			set_meta("shot", true)
			await get_tree().create_timer(2.5).timeout
			var cam := Camera3D.new()
			add_child(cam)
			var m: Vector3 = (_moths[0] as CPUParticles3D).global_position
			cam.global_position = m + Vector3(1.0, -0.5, 1.0)
			cam.look_at(m + Vector3(0, -0.3, 0))
			cam.make_current()
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(a.get_slice("=", 1), 0.85)
			print("AMBIENT shot")
			get_tree().quit()


## The street's and the rooms' recorded sounds (see the top), looked at three times a second.
func _sounds(at: Vector3, h: float, inside: bool, rain: float, stalls: Array) -> void:
	# the tea stall nearest him, within 14 m: its kettle on the boil and now and then a tumbler, a pour
	var st: Vector3 = (stalls[0]["pos"] as Vector3) if not stalls.is_empty() and h > 5.5 and h < 22.0 else Vector3.INF
	var near := st != Vector3.INF and st.distance_to(at) < 14.0
	if near and _kettle == null:
		var k := Sfx.looped("kettle")
		if k:
			_kettle = AudioStreamPlayer3D.new()
			_kettle.stream = k
			_kettle.volume_db = -20.0
			_kettle.unit_size = 2.5
			_kettle.top_level = true
			add_child(_kettle)
			_kettle.global_position = st + Vector3(0, 1.0, 0)
			_kettle.play(_rng.randf() * 15.0)
	elif not near and _kettle:
		_kettle.queue_free()
		_kettle = null
	elif near and _kettle and _kettle.global_position.distance_to(st + Vector3(0, 1.0, 0)) > 0.5:
		_kettle.global_position = st + Vector3(0, 1.0, 0)
	_stall_t -= 0.33
	if near and _stall_t <= 0.0:
		_stall_t = _rng.randf_range(3.5, 9.0)
		Sfx.play(self, STALL_SOUNDS[_rng.randi() % STALL_SOUNDS.size()], st + Vector3(0, 1.0, 0), -12.0, 0.05)
	# shutters: shops opening (7 to 9.30) and closing (20.30 to 22.30), somewhere along the road near him
	_shutter_t -= 0.33
	var opening := h > 7.0 and h < 9.5
	var closing := h > 20.5 and h < 22.5
	if _shutter_t <= 0.0:
		_shutter_t = _rng.randf_range(18.0, 45.0)
		if not inside and (opening or closing):
			var a := _rng.randf() * TAU
			var where := at + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(12.0, 28.0)
			where.y = at.y - 0.5
			Sfx.play(self, "shutter_up" if opening else "shutter_down", where, -6.0, 0.05)
	# a wedding's nadaswaram far off, by day, now and then (every few minutes; instrumental)
	_nada_t -= 0.33
	if _nada_t <= 0.0:
		_nada_t = _rng.randf_range(240.0, 480.0)
		if not inside and h > 7.0 and h < 19.0 and rain < 0.1:
			var t := Sfx.takes("nadaswaram")
			if not t.is_empty():
				var pl := AudioStreamPlayer.new()
				pl.stream = t[0]
				pl.volume_db = -30.0
				add_child(pl)
				pl.play()
				pl.finished.connect(pl.queue_free)
	# rain on the roof while he's in
	var want := inside and rain > 0.2
	if want and _rain_in == null:
		var rr := Sfx.looped("rain_roof")
		if rr:
			_rain_in = AudioStreamPlayer.new()
			_rain_in.stream = rr
			_rain_in.volume_db = -50.0
			add_child(_rain_in)
			_rain_in.play(_rng.randf() * 5.0)
	if _rain_in:
		var to := (-24.0 + rain * 8.0) if want else -60.0
		_rain_in.volume_db = move_toward(_rain_in.volume_db, to, 6.0)
		if not want and _rain_in.volume_db <= -59.0:
			_rain_in.queue_free()
			_rain_in = null


## The lamp heads nearest `at` (world positions), from the streamed chunks' "Lamps" multimeshes.
func _lamp_heads(at: Vector3, r: float) -> Array:
	var out: Array = []
	for mmi in get_tree().get_nodes_in_group("city_lamps"):
		var mm: MultiMesh = (mmi as MultiMeshInstance3D).multimesh
		if mm == null:
			continue
		var gx: Transform3D = (mmi as MultiMeshInstance3D).global_transform
		for i in mm.instance_count:
			var head: Vector3 = gx * (mm.get_instance_transform(i) * LAMP_HEAD)
			var d := head.distance_to(at)
			if d < r:
				out.append([d, head])
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out.map(func(e): return e[1]).slice(0, 3)


## The room he's in (a story scene's or a door's): its own things, once per room; the echo while he's in one.
func _rooms() -> void:
	var room: Node3D = null
	var rname := ""
	if city.story != null and city.story.get("room") != null and is_instance_valid(city.story.room):
		room = city.story.room
		rname = str(city.story.cur.get("room", ""))
	elif city.doors != null and city.doors.get("_room") != null and is_instance_valid(city.doors._room):
		room = city.doors._room
		rname = str((city.doors.inside as Dictionary).get("room", ""))
	var echo := room != null and rname in ECHO_ROOMS
	if echo != _echo:
		_echo = echo
		_set_echo(echo)
	if room == null or room == _room_done:
		return
	_room_done = room
	if rname != "" and rname != "home" and room.get_node_or_null("Sound") == null:
		var snd := RoomSound.new()                      # (a story room's own sound, as city_doors.gd gives the rooms he walks into)
		snd.name = "Sound"
		room.add_child(snd)
		snd.setup(rname, room.find_children("*", "Skeleton3D", true, false).size())
	if "--ambientlog" in OS.get_cmdline_user_args():
		print("AMBIENT room '%s' (%s): pooja lamp %s, windows %d" % [rname, room.name, str(room.find_child("Light_lamp_0", true, false) != null),
			room.find_children("Light_window_*", "", true, false).size()])
	if rname == "home":
		var lamp := room.find_child("Light_lamp_0", true, false) as Node3D
		if lamp:
			var inc := _incense(Vector3(0, -0.12, 0))
			lamp.add_child(inc)
			for a in OS.get_cmdline_user_args():             # (testing: --poojashot=/abs/file.jpg, close on the smoke)
				if a.begins_with("--poojashot="):
					_pooja_shot.call_deferred(inc, a.get_slice("=", 1))
		var h: float = street._hour()
		var by := room.find_child("Look_room", true, false) as Node3D
		if by and h > 5.5 and h < 8.0:                   # (early morning: a bucket filling in the bathroom)
			var b := Sfx.takes("bucket")
			if not b.is_empty():
				var bp := AudioStreamPlayer3D.new()
				bp.stream = b[0]
				bp.volume_db = -22.0
				bp.unit_size = 2.0
				bp.attenuation_filter_cutoff_hz = 2500.0
				bp.top_level = true
				room.add_child(bp)
				bp.global_position = by.global_position + Vector3(-2.0, 0.6, 1.0)
				bp.play()
				bp.finished.connect(bp.queue_free)
		if by and h > 18.5 and h < 22.5:                 # (evenings: a TV through the wall, the neighbours', no words)
			var tv := AudioStreamPlayer3D.new()
			tv.name = "NeighboursTV"
			var w := (Synth.make("tv_babble") as AudioStreamWAV).duplicate() as AudioStreamWAV
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_end = int(round(w.get_length() * w.mix_rate))
			tv.stream = w
			tv.volume_db = -24.0
			tv.unit_size = 2.0
			tv.attenuation_filter_cutoff_hz = 1200.0
			tv.top_level = true
			room.add_child(tv)
			tv.global_position = by.global_position + Vector3(1.5, 0.8, 0)
			tv.play()
	if rname in ECHO_ROOMS:
		for n in room.find_children("Light_window_*", "", true, false):
			room.add_child(_motes((n as Node3D).global_position))
		if rname == "godown":
			for n in room.find_children("Light_lamp_*", "", true, false):
				room.add_child(_motes((n as Node3D).global_position))


## A thin thread of grey smoke rising and spreading (the pooja's agarbatti by the lamp).
func _incense(at: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "PoojaSmoke"
	p.amount = 24
	p.lifetime = 3.5
	p.mesh = Vfx.quad(0.16, Color(0.3, 0.32, 0.37, 0.85))
	p.direction = Vector3.UP
	p.spread = 4.0
	p.initial_velocity_min = 0.12
	p.initial_velocity_max = 0.18
	p.gravity = Vector3(0.02, 0.02, 0)
	p.tangential_accel_min = -0.15
	p.tangential_accel_max = 0.15
	p.scale_amount_curve = _grow(0.4, 3.0)
	p.color_ramp = _fade()
	p.position = at
	return p


## Dust turning slowly in a shaft of light below `at` (a window high up, a bulb).
func _motes(at: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Motes"
	p.amount = 40
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.mesh = Vfx.quad(0.02, Color(1.0, 0.97, 0.88, 0.7), true)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.6, 0.9, 0.6)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 0.01
	p.initial_velocity_max = 0.05
	p.gravity = Vector3(0, -0.01, 0)
	p.color_ramp = _fade()
	p.top_level = true
	p.position = at - Vector3(0, 1.0, 0)
	return p


## A big bare room's echo: a reverb on the voices' and the effects' buses while he's in one (audio_bus.gd's buses).
func _set_echo(on: bool) -> void:
	for bus_name in ["SFX", "Voice"]:
		var b := AudioServer.get_bus_index(bus_name)
		if b < 0:
			continue
		for i in range(AudioServer.get_bus_effect_count(b) - 1, -1, -1):
			if AudioServer.get_bus_effect(b, i).resource_name == "room_echo":
				AudioServer.remove_bus_effect(b, i)
		if on:
			var rv := AudioEffectReverb.new()
			rv.resource_name = "room_echo"
			rv.room_size = 0.7
			rv.damping = 0.35
			rv.wet = 0.22
			rv.dry = 1.0
			rv.predelay_msec = 40.0
			AudioServer.add_bus_effect(b, rv)


func _exit_tree() -> void:
	if _echo:
		_set_echo(false)


func _pooja_shot(inc: Node3D, file: String) -> void:
	await get_tree().create_timer(4.0).timeout
	var cam := Camera3D.new()
	add_child(cam)
	var at := inc.global_position
	var ck := inc.get_parent().get_parent().find_child("Cam_kitchen", true, false) as Node3D
	cam.global_position = ck.global_position if ck else at + Vector3(0.9, 0.3, 0.9)
	cam.look_at(at + Vector3(0, 0.3, 0))
	cam.fov = 40.0
	cam.make_current()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(file, 0.85)
	print("AMBIENT shot")
	get_tree().quit()
