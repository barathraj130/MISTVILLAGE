extends Node
## The sound of a thing hitting something (the world-physics brief, stage 4): put under a RigidBody3D (physics_
## profiles.gd does, for every movable). Each physics tick it reads the impulses at the body's contacts (the
## physics engine's own) and the change of its velocity: a sudden one (a fall landing, a chair knocked over, a crate
## shoved into a wall) is an impact, as hard as the speed it took off the body (m/s), summed over the few ticks a
## landing takes (a corner, then a face), or the sharpest tick's change, whichever is more. The sound is made here, from the thing's material (no recordings): wood knocks (a few low
## partials, quick), plastic clacks (hollow, quicker, a click of noise), steel rings (high partials, long), cardboard
## thumps (noise, very short); heavier things sound lower; harder hits louder. Quiet below 0.7 m/s; at most one every
## 0.12 s from one body.
##   impacts.material      wood | plastic | metal | card | stone
##   signal hit(strength)  (testing, and for anyone who wants to hear of it: the change of speed, m/s)
## Approximation: the sound is one of a few made-up timbres, pitched by mass; not the true shape's modes.

signal hit(strength: float)

const RATE := 22050
const Vfx := preload("res://scripts/fx/vfx.gd")
static var _bank := {}                 # material → AudioStreamWAV

var material := "wood"
var body: RigidBody3D
var _cool := 0.0
var _player: AudioStreamPlayer3D
var count := 0
var strongest := 0.0


func _ready() -> void:
	body = get_parent() as RigidBody3D
	if body == null:
		return
	body.contact_monitor = true
	body.max_contacts_reported = maxi(body.max_contacts_reported, 2)
	_player = AudioStreamPlayer3D.new()
	_player.stream = sound(material)
	_player.unit_size = 4.0
	_player.max_distance = 30.0
	add_child(_player)


func _physics_process(dt: float) -> void:
	if body == null or body.sleeping:
		_acc = 0.0
		_win = 0
		return
	_cool -= dt
	# the contacts' impulses this tick (the physics engine's own): over the body's mass, the speed the contacts took
	# off it; less what holding it up against gravity takes, resting or sliding
	var st := PhysicsServer3D.body_get_direct_state(body.get_rid())
	if st == null:
		return
	var j := 0.0
	for i in st.get_contact_count():
		j += st.get_contact_impulse(i).length()
	var dvt := j / maxf(body.mass, 0.01) - 9.81 * dt * 1.15
	# and the velocity's own change in the tick (a round thing rolling onto its rim, a side hit: the impulses there
	# undercount it)
	var v := body.linear_velocity
	var dv1 := (v - _v_prev).length() - 9.81 * dt * 1.5
	_v_prev = v
	if _win == 0 and (dvt > 0.3 or dv1 > 0.5) and _cool <= 0.0 and st.get_contact_count() > 0:
		_win = 1                                              # (a hit begins: summed over a few ticks, a corner then a face)
		_acc = 0.0
		_peak = 0.0
	if _win > 0:
		_acc += maxf(dvt, 0.0)
		_peak = maxf(_peak, dv1)
		_win += 1
		if _win > 6:
			_win = 0
			var strength := maxf(_acc, _peak)
			if strength >= 0.7:
				_play(strength)


var _acc := 0.0
var _peak := 0.0
var _win := 0
var _v_prev := Vector3.ZERO


func _play(dv: float) -> void:
	_cool = 0.12
	count += 1
	strongest = maxf(strongest, dv)
	_player.pitch_scale = clampf(pow(5.0 / maxf(body.mass, 0.2), 0.22), 0.55, 1.8) * randf_range(0.94, 1.06)
	_player.volume_db = clampf(-26.0 + 20.0 * log(dv / 0.7) / log(10.0) * 1.2, -26.0, 2.0)
	_player.play()
	if dv > 2.2 and body.is_inside_tree():               # (a hard knock: a puff of dust, bits of it for wood and cardboard)
		Vfx.spawn(body, "debris" if material in ["wood", "cardboard"] else "dust", body.global_position, Vector3.UP,
			clampf(dv / 5.0, 0.4, 1.2) * clampf(pow(body.mass / 10.0, 0.3), 0.5, 1.5))
	hit.emit(dv)


## A material's knock, made once: partials (Hz) each decaying at its rate, a burst of noise at the start.
static func sound(mat: String) -> AudioStreamWAV:
	if _bank.has(mat):
		return _bank[mat]
	var spec: Dictionary = {
		"wood": {"len": 0.28, "partials": [[180.0, 1.0, 22.0], [410.0, 0.6, 30.0], [760.0, 0.35, 45.0]], "noise": 0.35, "ndecay": 80.0},
		"plastic": {"len": 0.22, "partials": [[310.0, 0.8, 30.0], [640.0, 0.6, 38.0], [1150.0, 0.4, 55.0]], "noise": 0.5, "ndecay": 90.0},
		"metal": {"len": 0.9, "partials": [[520.0, 0.7, 6.0], [1310.0, 0.55, 7.5], [2490.0, 0.35, 9.0], [3700.0, 0.2, 12.0]], "noise": 0.25, "ndecay": 120.0},
		"card": {"len": 0.15, "partials": [[120.0, 0.5, 40.0]], "noise": 0.8, "ndecay": 45.0},
		"stone": {"len": 0.2, "partials": [[240.0, 0.7, 35.0], [530.0, 0.4, 50.0]], "noise": 0.6, "ndecay": 70.0},
	}.get(mat, {})
	if spec.is_empty():
		spec = {"len": 0.28, "partials": [[180.0, 1.0, 22.0]], "noise": 0.35, "ndecay": 80.0}
	var n := int(float(spec["len"]) * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(mat)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var s := 0.0
		for p in spec["partials"]:
			s += float(p[1]) * sin(TAU * float(p[0]) * t) * exp(-float(p[2]) * t)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.35)       # (a softened noise: the contact's click)
		s += float(spec["noise"]) * lp * exp(-float(spec["ndecay"]) * t)
		var attack := clampf(t / 0.002, 0.0, 1.0)
		data.encode_s16(i * 2, int(clampf(s * 0.45 * attack, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	_bank[mat] = w
	return w
