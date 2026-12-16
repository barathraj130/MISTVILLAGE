extends RefCounted
## Small sounds made here, no recordings (the user, 2026-12-15: the effects made in code first): sfx.gd plays one of
## these when a name has no file in assets/sfx/, so a recording can replace any of them later by name alone.
## All our own: no real phone's or app's sound copied. Quiet and short.
##   ui_tap ui_back ui_confirm        menus and the phone's screen
##   key_beep key_wrong lock_open     a keypad, a code that's wrong, a lock giving
##   dial_click                       a safe's wheel, one notch
##   pay_ok pay_fail                  a payment gone through (three rising bell notes) / refused
##   shutter                          the phone's camera
##   clue                             something found: two soft bell notes
##   chapter                          a chapter card: a low, warm swell
##   call_end                         the line gone: three short tones
##   thunder                          a crack and a long low roll (lightning.gd)
##   tick, tock                       the indicator's relay (drive_fx.gd)
##   wiper                            a blade across wet glass (drive_fx.gd, in the rain)
##   tv_babble                        a TV through a wall, no words (an 8 s loop: the home at night)

const RATE := 22050
static var _made := {}


static func has(sound: String) -> bool:
	return sound in ["ui_tap", "ui_back", "ui_confirm", "key_beep", "key_wrong", "lock_open", "dial_click", "pay_ok",
		"pay_fail", "shutter", "clue", "chapter", "call_end", "thunder", "tick", "tock", "wiper", "tv_babble"]


static func make(sound: String) -> AudioStreamWAV:
	if _made.has(sound):
		return _made[sound]
	var s := PackedFloat32Array()
	match sound:
		"ui_tap":
			_add(s, 0.0, _noise(0.012, 0.35, 0.6))
			_add(s, 0.0, _tone(1900.0, 0.03, 0.18, 60.0))
		"ui_back":
			_add(s, 0.0, _tone(1100.0, 0.05, 0.2, 50.0))
		"ui_confirm":
			_add(s, 0.0, _tone(660.0, 0.09, 0.22, 25.0))
			_add(s, 0.07, _tone(880.0, 0.14, 0.22, 18.0))
		"key_beep":
			_add(s, 0.0, _tone(1250.0, 0.07, 0.25, 8.0))
		"key_wrong":
			_add(s, 0.0, _tone(220.0, 0.14, 0.3, 4.0, 0.35))
			_add(s, 0.19, _tone(196.0, 0.2, 0.3, 4.0, 0.35))
		"lock_open":
			_add(s, 0.0, _noise(0.03, 0.55, 0.2))
			_add(s, 0.0, _tone(90.0, 0.12, 0.5, 30.0))
			_add(s, 0.09, _noise(0.02, 0.4, 0.5))
			_add(s, 0.16, _bell(1320.0, 0.5, 0.12))
		"dial_click":
			_add(s, 0.0, _noise(0.006, 0.5, 0.85))
			_add(s, 0.0, _tone(2600.0, 0.012, 0.15, 200.0))
		"pay_ok":
			_add(s, 0.0, _bell(659.0, 0.5, 0.22))
			_add(s, 0.11, _bell(831.0, 0.5, 0.22))
			_add(s, 0.22, _bell(988.0, 0.8, 0.24))
		"pay_fail":
			_add(s, 0.0, _bell(523.0, 0.35, 0.22))
			_add(s, 0.16, _bell(415.0, 0.6, 0.22))
		"shutter":
			_add(s, 0.0, _noise(0.025, 0.6, 0.55))
			_add(s, 0.0, _tone(140.0, 0.04, 0.35, 60.0))
			_add(s, 0.075, _noise(0.02, 0.45, 0.65))
		"clue":
			_add(s, 0.0, _bell(880.0, 1.1, 0.14))
			_add(s, 0.16, _bell(1319.0, 1.4, 0.12))
		"chapter":
			_add(s, 0.0, _swell(110.0, 2.2, 0.18))
			_add(s, 0.0, _swell(165.0, 2.2, 0.1))
		"thunder":
			_add(s, 0.0, _rumble(4.5, 0.32))
			_add(s, 0.0, _noise(0.35, 0.22, 0.1))
		"tick":                                          # the indicator's relay, on
			_add(s, 0.0, _noise(0.005, 0.45, 0.9))
			_add(s, 0.0, _tone(1900.0, 0.018, 0.16, 160.0))
		"tock":                                          # and off, a little lower
			_add(s, 0.0, _noise(0.005, 0.4, 0.9))
			_add(s, 0.0, _tone(1350.0, 0.02, 0.16, 140.0))
		"wiper":                                         # a blade across wet glass: a soft swoosh, rising and falling
			_add(s, 0.0, _swoosh(0.55, 0.22))
		"tv_babble":                                     # a TV through a wall: muffled voices and music, no words
			_add(s, 0.0, _babble(8.0, 0.2))
		"call_end":
			for i in 3:
				_add(s, i * 0.32, _tone(480.0, 0.2, 0.2, 2.0))
		_:
			return null
	var w := _wav(s)
	_made[sound] = w
	return w


## a sine with a quick decay (k: how fast it dies), a little square in it if buzz
static func _tone(f: float, dur: float, amp: float, k: float, buzz := 0.0) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var a := PackedFloat32Array()
	a.resize(n)
	for i in n:
		var t := float(i) / RATE
		var ph := TAU * f * t
		var v := sin(ph) * (1.0 - buzz) + signf(sin(ph)) * buzz * 0.5
		a[i] = v * amp * exp(-k * t) * minf(1.0, t * 400.0) * minf(1.0, (dur - t) * 200.0)
	return a


## a bell: the note, its octave and a twelfth, fading
static func _bell(f: float, dur: float, amp: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var a := PackedFloat32Array()
	a.resize(n)
	for i in n:
		var t := float(i) / RATE
		var v := sin(TAU * f * t) + 0.35 * sin(TAU * f * 2.0 * t) * exp(-6.0 * t) + 0.15 * sin(TAU * f * 3.0 * t) * exp(-9.0 * t)
		a[i] = v * amp * exp(-4.5 * t / dur) * minf(1.0, t * 600.0) * minf(1.0, (dur - t) * 60.0)
	return a


## a soft swell: up and away
static func _swell(f: float, dur: float, amp: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var a := PackedFloat32Array()
	a.resize(n)
	for i in n:
		var t := float(i) / RATE
		var env := sin(PI * clampf(t / dur, 0.0, 1.0)) ** 2
		a[i] = (sin(TAU * f * t) + 0.3 * sin(TAU * f * 2.0 * t)) * amp * env
	return a


## a swoosh: filtered noise under a sine-shaped swell
static func _swoosh(dur: float, amp: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var a := PackedFloat32Array()
	a.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var lo := 0.0
	var lo2 := 0.0
	for i in n:
		var u := float(i) / n
		lo = lerpf(lo, rng.randf_range(-1.0, 1.0), 0.25 + 0.2 * u)
		lo2 = lerpf(lo2, lo, 0.5)
		a[i] = (lo - lo2 * 0.6) * amp * 2.5 * sin(u * PI) * sin(u * PI)
	return a


## voices and a little music heard through a wall: syllable-shaped bands of noise, muffled; loops cleanly (whole cycles)
static func _babble(dur: float, amp: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var a := PackedFloat32Array()
	a.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var lo := 0.0
	var lo2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var syl := maxf(sin(t * TAU * 4.0 + 1.3 * sin(t * TAU * 0.5)), 0.0) * (0.5 + 0.5 * maxf(sin(t * TAU * 0.25), 0.0))
		lo = lerpf(lo, rng.randf_range(-1.0, 1.0), 0.12)
		lo2 = lerpf(lo2, lo, 0.2)
		var music := 0.25 * sin(t * TAU * 220.0) * (0.5 + 0.5 * sin(t * TAU * 0.5)) + 0.15 * sin(t * TAU * 330.0) * maxf(sin(t * TAU * 1.0), 0.0)
		a[i] = (lo2 * 3.0 * syl + music * 0.4) * amp
	return a


## a long low roll: brown noise swelling and dying in waves
static func _rumble(dur: float, amp: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var a := PackedFloat32Array()
	a.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var b := 0.0
	var lo := 0.0
	for i in n:
		var t := float(i) / RATE
		b = clampf(b + rng.randf_range(-1.0, 1.0) * 0.04, -1.0, 1.0)   # brown: a walk
		lo = lerpf(lo, b, 0.08)
		var env := minf(1.0, t * 12.0) * exp(-1.1 * t) * (0.75 + 0.25 * sin(t * 5.3) * sin(t * 2.1))
		a[i] = lo * amp * 3.0 * env
	return a


## noise, bright (hp 0..1: how much of the low end is taken out), fading fast
static func _noise(dur: float, amp: float, hp: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var a := PackedFloat32Array()
	a.resize(n)
	var lo := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7                                       # (the same click every time)
	for i in n:
		var x := rng.randf_range(-1.0, 1.0)
		lo = lerpf(lo, x, 0.3)
		var v := x - lo * hp
		a[i] = v * amp * exp(-float(i) / maxf(1.0, n * 0.35))
	return a


static func _add(into: PackedFloat32Array, at: float, a: PackedFloat32Array) -> void:
	var o := int(at * RATE)
	if into.size() < o + a.size():
		into.resize(o + a.size())
	for i in a.size():
		into[o + i] += a[i]


static func _wav(s: PackedFloat32Array) -> AudioStreamWAV:
	var b := PackedByteArray()
	b.resize(s.size() * 2)
	for i in s.size():
		b.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = b
	return w
