extends RefCounted
## A fight's sounds, made here (no files): what a blow sounds like by where it lands and how hard, a blow taken on
## the guard, a man hitting the floor, and the swish of a big one being wound up (the cue to get out of its way).
##   head    a sharp slap with a crack in it (a fist on a face)
##   body    a deep, short thump (into the middle)
##   heavy   the body thump, lower and longer, with a grunt of breath in it
##   block   a dull tap on forearms
##   fall    a body on concrete: a low thud and the scuff after
##   swish   air past a fist or a foot, rising (a wind-up you can hear)
## play(kind, at, parent): a one-shot 3D sound at `at`, freed when done, and what it shows (_show: dust, a shake).

const Vfx := preload("res://scripts/fx/vfx.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
static var _cache := {}


static func play(kind: String, at: Vector3, parent: Node, db := 0.0) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = sound(kind)
	p.unit_size = 5.0
	p.volume_db = db
	p.pitch_scale = randf_range(0.9, 1.1)
	parent.get_tree().current_scene.add_child(p)
	p.global_position = at
	p.play()
	p.finished.connect(p.queue_free)
	_show(kind, at, parent)
	if kind in ["head", "body", "heavy"] and randf() < (0.8 if kind == "heavy" else 0.45):   # (the man hit: a grunt, no words)
		Sfx.play(parent, "grunt", at + Vector3.UP * 0.2, db - (2.0 if kind == "heavy" else 6.0), 0.06)
	elif kind == "swish" and randf() < 0.35:                        # (the one swinging: the effort in it)
		Sfx.play(parent, "exertion", at, db - 8.0, 0.06)


## What a blow shows (the user, 2026-12-15: effects for everything; vfx.gd): a small burst of dust where it lands, a
## bigger one where a man hits the floor, and a short shake of the view for the heavy ones when it's close.
static func _show(kind: String, at: Vector3, parent: Node) -> void:
	match kind:
		"head", "body":
			Vfx.spawn(parent, "hit", at, Vector3.UP, 0.7 if kind == "head" else 0.9)
			Vfx.shake(parent, 0.025 if kind == "head" else 0.03, 0.18, at)
		"heavy":
			Vfx.spawn(parent, "hit", at, Vector3.UP, 1.3)
			Vfx.shake(parent, 0.07, 0.3, at)
		"fall":
			Vfx.spawn(parent, "dust", Vector3(at.x, at.y - 0.5, at.z) if at.y > 0.4 else at, Vector3.UP, 1.4)
			Vfx.shake(parent, 0.045, 0.25, at)


static func sound(kind: String) -> AudioStreamWAV:
	if _cache.has(kind):
		return _cache[kind]
	var rate := 22050
	var len: float = {"head": 0.14, "body": 0.18, "heavy": 0.32, "block": 0.1, "fall": 0.55, "swish": 0.22}.get(kind, 0.15)
	var n := int(rate * len)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = kind.hash()
	var lp := 0.0                                        # (a one-pole low-pass for the noise: its body, not hiss)
	for i in n:
		var t := float(i) / rate
		var nz := rng.randf_range(-1.0, 1.0)
		var s := 0.0
		match kind:
			"head":
				lp = lerpf(lp, nz, 0.55)
				s = lp * exp(-t * 70.0) * 1.1 + sin(TAU * (180.0 - 400.0 * t) * t) * exp(-t * 45.0) * 0.6
			"body":
				lp = lerpf(lp, nz, 0.18)
				s = sin(TAU * (85.0 - 150.0 * t) * t) * exp(-t * 26.0) * 0.95 + lp * exp(-t * 60.0) * 0.8
			"heavy":
				lp = lerpf(lp, nz, 0.12)
				var breath := lerpf(0.0, nz, 0.3) * exp(-pow((t - 0.12) * 18.0, 2.0)) * 0.35
				s = sin(TAU * (70.0 - 90.0 * t) * t) * exp(-t * 14.0) * 1.0 + lp * exp(-t * 35.0) * 0.9 + breath
			"block":
				lp = lerpf(lp, nz, 0.3)
				s = lp * exp(-t * 80.0) * 0.7 + sin(TAU * 140.0 * t) * exp(-t * 60.0) * 0.4
			"fall":
				lp = lerpf(lp, nz, 0.1)
				var scuff := lerpf(0.0, nz, 0.5) * exp(-pow((t - 0.25) * 9.0, 2.0)) * 0.25
				s = sin(TAU * (60.0 - 40.0 * t) * t) * exp(-t * 11.0) * 1.0 + lp * exp(-t * 18.0) * 1.0 + scuff
			"swish":
				lp = lerpf(lp, nz, 0.25 + 0.6 * t / len)
				s = lp * sin(PI * t / len) * 0.55
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 28000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	_cache[kind] = w
	return w
