extends Node3D
## Lightning in heavy rain (the user, 2026-12-15: the effects list, made in code): now and then, outdoors, a cold
## flash over everything (its own light, two quick flickers, so the clock's sun and sky are left alone), then the
## thunder 1–4 s later, louder and sharper the sooner it comes (sfx.gd "thunder": synth.gd's roll until a recording).
## city_weather.gd adds it and calls step() each frame. --lightningtest: a flash every 6 s (testing, with --weather=rain).

const Sfx := preload("res://scripts/audio/sfx.gd")
var _light: DirectionalLight3D
var _wait := 25.0
var _t := -1.0                           # time into the flash, -1 when none
var _pattern: Array = []                 # [start, length, strength] flickers
var _thunder_in := -1.0
var _near := 0.5


func _ready() -> void:
	_light = DirectionalLight3D.new()
	_light.light_color = Color(0.78, 0.84, 1.0)
	_light.light_energy = 0.0
	_light.shadow_enabled = false
	_light.rotation_degrees = Vector3(-62.0, randf_range(0.0, 360.0), 0.0)
	_light.visible = false
	add_child(_light)
	_wait = randf_range(12.0, 30.0)


## rain: 0..1 how hard it rains; indoors: no flashes seen (the thunder is still heard, softer)
func step(rain: float, indoors: bool, dt: float) -> void:
	var test := "--lightningtest" in OS.get_cmdline_user_args()
	if rain > 0.55 or test:
		_wait -= dt
		if _wait <= 0.0:
			_wait = 6.0 if test else randf_range(20.0, 70.0) / clampf(rain, 0.55, 1.0)
			_flash(indoors)
	if _t >= 0.0:
		_t += dt
		var e := 0.0
		for f in _pattern:
			var u := (_t - float(f[0])) / float(f[1])
			if u >= 0.0 and u <= 1.0:
				e = maxf(e, float(f[2]) * (1.0 - u) * (1.0 - u))
		_light.light_energy = e
		_light.visible = e > 0.01
		for a in OS.get_cmdline_user_args():                # (testing: --lightningshot=/abs/file.jpg, the first flash)
			if a.begins_with("--lightningshot=") and _t > 0.03 and _t < 0.05 + dt:
				get_viewport().get_texture().get_image().save_jpg(a.get_slice("=", 1), 0.85)
				print("LIGHTNING shot")
				get_tree().quit()
		if _t > 0.8:
			_t = -1.0
			_light.visible = false
	if _thunder_in >= 0.0:
		_thunder_in -= dt
		if _thunder_in < 0.0:
			var db := lerpf(-16.0, -4.0, _near) - (8.0 if indoors else 0.0)
			Sfx.play(self, "thunder", null, db, 0.12)
			if "--lightningtest" in OS.get_cmdline_user_args():
				print("LIGHTNING thunder %.1f dB" % db)


func _flash(indoors: bool) -> void:
	_near = randf()
	_thunder_in = lerpf(4.0, 0.9, _near)            # (light first, sound after: further off, later)
	if indoors:
		return
	_t = 0.0
	var s := lerpf(1.6, 3.2, _near)
	_pattern = [[0.0, 0.12, s], [0.18, 0.09, s * 0.55], [0.3, 0.35, s * 0.8]]
	_light.rotation_degrees.y = randf_range(0.0, 360.0)
	if "--lightningtest" in OS.get_cmdline_user_args():
		print("LIGHTNING flash near=%.2f" % _near)
