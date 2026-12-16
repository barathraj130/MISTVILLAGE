extends Node
## The city's own sound outdoors (made here, no recordings, as room_sound.gd's rooms; the user's sound plan,
## 2026-12-09): under everything the traffic's rumble, as loud as the traffic round him; other drivers' horns, from
## their cars (a car's double tap, an auto's reedy peep, a bus's blare), more the busier the road; by day the crows
## and the mynahs, from the roofs and trees round about; after dark the crickets, and a dog somewhere; at dawn and
## dusk a temple bell, far off. Indoors (a room, a story scene in one) it all fades out. By the game clock.
##   --streetsoundtest   a day minute and a night minute at the start spot: STREETSOUND lines, what played and how
##                       loud; every sound written to user://street_sound/*.wav, to listen to

const RoomSound := preload("res://scripts/city/room_sound.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
const RATE := 16000.0
const LOOP_SECS := 8.0

var city
var _hum: AudioStreamPlayer
var _night: AudioStreamPlayer
var _bed: AudioStreamPlayer                 # a recorded Indian street under the made rumble (assets/sfx/street_india)
var _market: AudioStreamPlayer              # a market's crowd where the road is busiest, by day (assets/sfx/market_crowd)
var _autos: Array = []                      # AudioStreamPlayer3D: the putter of the nearest autos, following them
var _pass_cd := 0.0                         # (a car going close past: not two at once)
var _ready_sounds := false
var _task := -1
var _rng := RandomNumberGenerator.new()
var _t := {"horn": 4.0, "crow": 3.0, "mynah": 6.0, "dog": 12.0, "bell": 20.0}
var _pool: Array = []                       # AudioStreamPlayer3D, reused
var _out := 0.0                             # 1 outdoors, 0 indoors (faded)
var counts := {}                            # (testing) what played


func _ready() -> void:
	_rng.randomize()
	_task = WorkerThreadPool.add_task(_make_all)  # (the sounds made off the main thread: ~0.5 s of maths)
	if "--streetsoundtest" in OS.get_cmdline_user_args():
		_test.call_deferred()


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


static func _make_all() -> void:
	for k in ["hum", "night"]:
		_loop_sound(k)
	for k in ["carhorn", "autohorn", "crow", "mynah", "bark"]:
		_oneshot(k)


## (room_sound.gd's bus horn and bell are made on the main thread, in _start: its cache isn't ours to share)


func _start() -> void:
	RoomSound.sound("horn")
	RoomSound.sound("bell")
	_hum = AudioStreamPlayer.new()
	_hum.stream = _loop_sound("hum")
	_hum.volume_db = -80.0
	add_child(_hum)
	_hum.play(_rng.randf() * LOOP_SECS * 0.9)
	_night = AudioStreamPlayer.new()
	_night.stream = _loop_sound("night")
	_night.volume_db = -80.0
	add_child(_night)
	_night.play(_rng.randf() * LOOP_SECS * 0.9)
	var putter := Sfx.looped("auto_putter")
	if putter:
		for i in 2:
			var ap := AudioStreamPlayer3D.new()
			ap.stream = putter
			ap.unit_size = 3.0
			ap.max_distance = 40.0
			ap.volume_db = -80.0
			add_child(ap)
			ap.play(_rng.randf() * 9.0)
			_autos.append(ap)
	_bed = _bed_player("street_india")
	_market = _bed_player("market_crowd")
	for i in 6:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 6.0
		p.max_distance = 140.0
		p.attenuation_filter_cutoff_hz = 6000.0
		add_child(p)
		_pool.append(p)
	var amb := preload("res://scripts/city/city_ambient_fx.gd").new()   # (the small moving things: city_ambient_fx.gd)
	amb.name = "AmbientFx"
	amb.city = city
	amb.street = self
	add_child(amb)
	_ready_sounds = true


## The hour now (0..24), by the game clock; noon without one.
func _hour() -> float:
	if city and city.fines and city.fines.sim:
		return fmod(float(city.fines.sim.minute) / 60.0, 24.0)
	return 12.0


func _listener() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	return cam.global_position if cam else Vector3.ZERO


## How busy the road is round him: 0 nothing near, 1 a busy road (traffic within 70 m).
func _busy(at: Vector3) -> float:
	if city == null or city.traffic == null:
		return 0.3
	var n := 0
	for v in city.traffic.vehicles:
		if (v["pos"] as Vector3).distance_to(at) < 70.0:
			n += 1
	return clampf(n / 8.0, 0.0, 1.0)


func _process(dt: float) -> void:
	if not _ready_sounds:
		if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1
			_start()
		return
	var inside: bool = city != null and (bool(city.indoors) or (city.doors != null and not (city.doors.inside as Dictionary).is_empty()))
	_out = move_toward(_out, 0.0 if inside else 1.0, dt / 0.8)
	var h := _hour()
	var at := _listener()
	var busy := _busy(at)
	var day := clampf(smoothstep(5.5, 7.0, h) - smoothstep(18.5, 20.0, h), 0.0, 1.0)
	var rush := 1.0 if (h > 8.5 and h < 11.0) or (h > 17.0 and h < 20.5) else 0.0
	var late := 1.0                                     # (the small hours: the rumble a quarter of what it is)
	if h >= 22.0:
		late = lerpf(1.0, 0.25, smoothstep(22.0, 23.5, h))
	elif h < 5.5:
		late = lerpf(0.25, 1.0, smoothstep(4.5, 5.5, h))
	var hum_lin := (0.25 + 0.75 * busy) * (0.75 + 0.25 * rush) * late * _out
	_hum.volume_db = move_toward(_hum.volume_db, linear_to_db(maxf(hum_lin, 0.0001)) - 14.0, dt * 20.0)
	var night_lin := (1.0 - day) * (1.0 - 0.6 * busy) * _out
	_night.volume_db = move_toward(_night.volume_db, linear_to_db(maxf(night_lin, 0.0001)) - 22.0, dt * 20.0)
	if _bed:                                            # (the recording has its own horns: under the rumble, by day mostly)
		_bed.volume_db = move_toward(_bed.volume_db, linear_to_db(maxf(hum_lin * (0.35 + 0.65 * day), 0.0001)) - 12.0, dt * 20.0)
	if _market:
		var m := smoothstep(0.55, 0.9, busy) * day * _out
		_market.volume_db = move_toward(_market.volume_db, linear_to_db(maxf(m, 0.0001)) - 10.0, dt * 20.0)
	_traffic_sounds(at, dt)
	if _out < 0.2:
		return
	for k in _t:
		_t[k] -= dt
	if _t["horn"] <= 0.0:                               # (Coimbatore: horns, often; more where it's busy, at rush hour)
		_t["horn"] = _rng.randf_range(2.0, 9.0) / maxf(0.25, busy * (1.0 + 0.6 * rush) * late)
		_horn(at)
	if _t["crow"] <= 0.0:
		_t["crow"] = _rng.randf_range(6.0, 18.0)
		if day > 0.5:
			_play("crow", _around(at, 14.0, 40.0, 7.0), -8.0, _rng.randf_range(0.92, 1.08))
	if _t["mynah"] <= 0.0:
		_t["mynah"] = _rng.randf_range(8.0, 22.0) * (0.6 if h < 10.0 else 1.0)
		if day > 0.5:
			_play("mynah", _around(at, 8.0, 25.0, 5.0), -12.0, _rng.randf_range(0.9, 1.15))
	if _t["dog"] <= 0.0:
		_t["dog"] = _rng.randf_range(18.0, 50.0)
		if day < 0.5:
			_play("bark", _around(at, 35.0, 90.0, 1.0), -6.0, _rng.randf_range(0.85, 1.15))
	if _t["bell"] <= 0.0:
		_t["bell"] = _rng.randf_range(35.0, 80.0)
		if (h > 5.5 and h < 8.0) or (h > 18.0 and h < 20.0):
			_play_flat(RoomSound.sound("bell"), -20.0)


## What the traffic round him does (assets/sfx): the nearest autos putter as they go (two players that follow them);
## a bus or a lorry pulling up hisses its air brakes; a car about to go close past him (within 6 m, quick) plays a
## recorded pass-by from where it will pass, timed so its loudest is as it goes by. Indoors: the autos fade.
func _traffic_sounds(at: Vector3, dt: float) -> void:
	_pass_cd -= dt
	var autos: Array = []
	if city and city.traffic:
		for v in city.traffic.vehicles:
			var pos: Vector3 = v["pos"]
			var d := pos.distance_to(at)
			if d > 60.0:
				continue
			var k := str(v["kind"])
			var sp := float(v["speed"])
			if k == "auto" and d < 40.0:
				autos.append([d, pos])
			elif k == "bus" or k == "lorry":                # (pulled up from going along: the brakes' hiss)
				var was := float(v.get("_snd_sp", sp))
				v["_snd_sp"] = sp
				if was > 3.0 and sp < 0.4 and d < 45.0 and _out > 0.2:
					Sfx.play(self, "air_brake", pos + Vector3.UP * 0.8, -6.0, 0.05)
					counts["air_brake"] = int(counts.get("air_brake", 0)) + 1
			elif sp > 7.0 and _pass_cd <= 0.0 and _out > 0.2 and d < 35.0 and Time.get_ticks_msec() - int(v.get("_snd_pass", -99999)) > 15000:
				var vel: Vector3 = (v["fwd"] as Vector3) * sp
				var rel := pos - at
				var tc := -rel.dot(vel) / maxf(vel.length_squared(), 0.01)
				var miss := (rel + vel * tc).length()
				if tc > 1.6 and tc < 2.4 and miss < 6.0:      # (the recording's loudest is ~2 s in)
					v["_snd_pass"] = Time.get_ticks_msec()
					_pass_cd = 2.5
					Sfx.play(self, "traffic_pass", at + rel + vel * tc + Vector3.UP * 0.6, -8.0, 0.06)
					counts["pass"] = int(counts.get("pass", 0)) + 1
	autos.sort_custom(func(a, b): return a[0] < b[0])
	for i in _autos.size():
		var ap: AudioStreamPlayer3D = _autos[i]
		var want := -80.0
		if i < autos.size():
			ap.global_position = (autos[i][1] as Vector3) + Vector3.UP * 0.6
			want = -4.0 + linear_to_db(maxf(_out, 0.0001))
			if not ap.has_meta("on"):                         # (testing: how many times an auto was taken up)
				ap.set_meta("on", true)
				counts["auto"] = int(counts.get("auto", 0)) + 1
		elif ap.has_meta("on"):
			ap.remove_meta("on")
		ap.volume_db = move_toward(ap.volume_db, want, dt * 40.0)


func _bed_player(sound: String) -> AudioStreamPlayer:
	var st := Sfx.looped(sound)
	if st == null:
		return null
	var p := AudioStreamPlayer.new()
	p.stream = st
	p.volume_db = -80.0
	add_child(p)
	p.play(_rng.randf() * 15.0)
	return p


## A horn from a car about him (the nearest few, one at random), its kind by the vehicle; from the street if none.
func _horn(at: Vector3) -> void:
	var near: Array = []
	if city and city.traffic:
		for v in city.traffic.vehicles:
			var d := (v["pos"] as Vector3).distance_to(at)
			if d > 6.0 and d < 90.0:
				near.append(v)
	var kind := "carhorn"
	var vkind := ""
	var pos := _around(at, 20.0, 60.0, 1.0)
	if not near.is_empty():
		var v: Dictionary = near[_rng.randi() % near.size()]
		pos = (v["pos"] as Vector3) + Vector3.UP
		vkind = str(v["kind"])
		kind = {"auto": "autohorn", "bus": "bushorn", "lorry": "bushorn"}.get(str(v["kind"]), "carhorn")
	if kind == "bushorn":                               # (a bus's or a lorry's own horn when there's a recording of it)
		var rec := Sfx.takes("lorry_horn" if vkind == "lorry" else "bus_horn")
		_play_at(rec[0] if not rec.is_empty() else RoomSound.sound("horn"), pos, -8.0 if not rec.is_empty() else -4.0, _rng.randf_range(0.94, 1.03), "bushorn")
	else:
		_play(kind, pos, -6.0, _rng.randf_range(0.92, 1.08))


func _around(at: Vector3, r0: float, r1: float, up: float) -> Vector3:
	var a := _rng.randf() * TAU
	var r := _rng.randf_range(r0, r1)
	return at + Vector3(cos(a) * r, up, sin(a) * r)


func _play(kind: String, pos: Vector3, db: float, pitch := 1.0) -> void:
	_play_at(_oneshot(kind), pos, db, pitch, kind)


func _play_at(w: AudioStream, pos: Vector3, db: float, pitch: float, kind: String) -> void:
	var p: AudioStreamPlayer3D = null
	for q in _pool:
		if not (q as AudioStreamPlayer3D).playing:
			p = q
			break
	if p == null:
		return                                          # (six at once is plenty)
	p.stream = w
	p.global_position = pos
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()
	counts[kind] = int(counts.get(kind, 0)) + 1


func _play_flat(w: AudioStreamWAV, db: float) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = w
	p.volume_db = db
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
	counts["bell"] = int(counts.get("bell", 0)) + 1


# ----------------------------------------------------------------------------- the sounds
static var _cache := {}


static func _loop_sound(kind: String) -> AudioStreamWAV:
	var key := "street_" + kind
	if _cache.has(key):
		return _cache[key]
	var n := int(RATE * LOOP_SECS)
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41 if kind == "hum" else 42
	if kind == "hum":
		# the rumble of a road: low brown noise, cars swelling past (each a slow rise and fall), tyres' hiss on top
		var lp := RoomSound._Biquad.lowpass(170.0)
		var lp2 := RoomSound._Biquad.lowpass(900.0)
		var eng := RoomSound._Biquad.bandpass(95.0, 0.8)
		var brown := 0.0
		var passes: Array = []
		for k in 7:
			passes.append([rng.randf_range(0.0, LOOP_SECS), rng.randf_range(0.8, 2.2), rng.randf_range(0.4, 1.0)])
		for i in n:
			var t := i / RATE
			brown = clampf(brown * 0.995 + rng.randf_range(-1.0, 1.0) * 0.06, -1.0, 1.0)
			var sw := 0.35
			for ps in passes:                               # (wrapped round the loop, so it meets itself)
				var d := absf(t - float(ps[0]))
				d = minf(d, LOOP_SECS - d)
				sw += float(ps[2]) * exp(-d * d / (float(ps[1]) * float(ps[1]) * 0.25))
			var w := rng.randf_range(-1.0, 1.0)
			s[i] = lp.step(brown) * 2.2 + eng.step(w) * 0.5 * sw + lp2.step(w) * 0.06 * sw
	else:
		# night: crickets (three, each its own pitch and chirp rate), a frog now and then
		var crick := [[4300.0, 2.1, 0.0], [4650.0, 2.7, 0.3], [3950.0, 1.6, 0.55]]
		for i in n:
			var t := i / RATE
			var v := 0.0
			for c in crick:
				var cyc: float = fmod(t * float(c[1]) + float(c[2]), 1.0)
				var on := 1.0 if cyc < 0.22 else 0.0
				var pulse := maxf(sin(t * 38.0 * TAU), 0.0)       # (the wing's rasp: pulses within a chirp)
				v += sin(t * float(c[0]) * TAU) * on * pulse * 0.3
			var fr := fmod(t, 2.9)
			if fr < 0.09:                                   # (a frog: a short low croak)
				v += sin(t * 210.0 * TAU + 3.0 * sin(t * 30.0 * TAU)) * (1.0 - fr / 0.09) * 0.5
			s[i] = v
	return _keep(key, s, true)


static func _oneshot(kind: String) -> AudioStreamWAV:
	var key := "street_" + kind
	if _cache.has(key):
		return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = kind.hash()
	var s := PackedFloat32Array()
	match kind:
		"carhorn":                                         # two tones a third apart, a quick double tap
			s.resize(int(RATE * 0.72))
			var bp := RoomSound._Biquad.bandpass(1100.0, 0.9)
			for i in s.size():
				var t := i / RATE
				var on := (t < 0.16) or (t > 0.26 and t < 0.6)
				if not on:
					continue
				var sq := signf(sin(t * 415.0 * TAU)) + signf(sin(t * 523.0 * TAU))
				s[i] = bp.step(sq) * (1.0 - exp(-fmod(t, 0.26) * 120.0))
		"autohorn":                                        # an auto's bulb-reed peep, twice
			s.resize(int(RATE * 0.6))
			var bp := RoomSound._Biquad.bandpass(1600.0, 1.4)
			for i in s.size():
				var t := i / RATE
				var on := (t < 0.18) or (t > 0.27 and t < 0.45)
				if not on:
					continue
				var f := 640.0 + 20.0 * sin(t * 30.0 * TAU)
				s[i] = bp.step(fmod(t * f, 1.0) * 2.0 - 1.0 + rng.randf_range(-0.15, 0.15))
		"crow":                                            # the house crow: two or three harsh, falling "kaa"s
			var caws := 2 + rng.randi() % 2
			s.resize(int(RATE * (0.5 * caws + 0.1)))
			var f1 := RoomSound._Biquad.bandpass(1250.0, 1.6)
			var f2 := RoomSound._Biquad.bandpass(2500.0, 2.2)
			for i in s.size():
				var t := i / RATE
				var c := fmod(t, 0.5)
				if c > 0.32:
					continue
				var f := lerpf(640.0, 520.0, c / 0.32)
				var saw := fmod(t * f, 1.0) * 2.0 - 1.0
				var x := saw + rng.randf_range(-0.4, 0.4)
				var env := minf(c / 0.03, 1.0) * (1.0 - c / 0.32)
				s[i] = (f1.step(x) + f2.step(x) * 0.6) * env
		"mynah":                                           # a mynah's run of whistles and chuckles
			var notes := 5 + rng.randi() % 4
			var plan: Array = []
			var tt := 0.0
			for k in notes:
				var d := rng.randf_range(0.05, 0.13)
				plan.append([tt, d, rng.randf_range(1800.0, 3600.0), rng.randf_range(-1.0, 1.0)])
				tt += d + rng.randf_range(0.03, 0.09)
			s.resize(int(RATE * (tt + 0.1)))
			for nt in plan:
				var i0 := int(float(nt[0]) * RATE)
				var len := int(float(nt[1]) * RATE)
				var ph := 0.0
				for j in len:
					var u := float(j) / len
					var f: float = float(nt[2]) * (1.0 + 0.35 * float(nt[3]) * u)
					ph += f / RATE
					if i0 + j < s.size():
						s[i0 + j] += sin(ph * TAU) * sin(u * PI) * 0.7
		"bark":                                            # a dog, far off: two barks
			s.resize(int(RATE * 0.75))
			var bp := RoomSound._Biquad.bandpass(850.0, 1.1)
			for i in s.size():
				var t := i / RATE
				var c := fmod(t, 0.38)
				if c > 0.17:
					continue
				var f := lerpf(420.0, 300.0, c / 0.17)
				var x := (fmod(t * f, 1.0) * 2.0 - 1.0) * 0.7 + rng.randf_range(-1.0, 1.0) * 0.5
				s[i] = bp.step(x) * minf(c / 0.01, 1.0) * exp(-c * 14.0)
	return _keep(key, s, false)


## Normalised to a peak; a loop's ends crossfaded (room_sound.gd's way), kept.
static func _keep(key: String, s: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var w: AudioStreamWAV = RoomSound._store(key, s, loop)
	_cache[key] = w
	return w


# ----------------------------------------------------------------------------- testing
func _test() -> void:
	var tree := get_tree()
	await tree.create_timer(14.0).timeout
	var dir := ProjectSettings.globalize_path("user://street_sound")
	DirAccess.make_dir_recursive_absolute(dir)
	for k in ["hum", "night"]:
		_loop_sound(k).save_to_wav("%s/%s.wav" % [dir, k])
	for k in ["carhorn", "autohorn", "crow", "mynah", "bark"]:
		_oneshot(k).save_to_wav("%s/%s.wav" % [dir, k])
	for when in [[10.0, "a morning"], [23.0, "a night"]]:
		if city and city.fines and city.fines.sim:
			city.fines.sim.minute = float(when[0]) * 60.0
		counts.clear()
		var t := 0.0
		var hum_db := 0.0
		var night_db := 0.0
		var k := 0
		while t < 60.0:
			await tree.process_frame
			t += get_process_delta_time()
			if city and city.fines and city.fines.sim:
				city.fines.sim.minute = float(when[0]) * 60.0       # (held: the clock runs on otherwise)
			if _ready_sounds:
				hum_db += _hum.volume_db
				night_db += _night.volume_db
				k += 1
		print("STREETSOUND %s (%.0f h): ready %s, busy %.2f, rumble %.0f dB, crickets %.0f dB, street bed %.0f dB, market %.0f dB, played %s" % [when[1], when[0],
			str(_ready_sounds), _busy(_listener()), hum_db / maxf(k, 1), night_db / maxf(k, 1),
			_bed.volume_db if _bed else -999.0, _market.volume_db if _market else -999.0, str(counts)])
	tree.quit()
