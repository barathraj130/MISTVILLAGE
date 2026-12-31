extends Node
## Tired at the wheel, and shaken after a crash (the user, 2026-12-31: "even tired he should drive the vehicle, can
## get a crash, and in that shock he should be a little careful and drive").
##   nodding off  Rest low (tiredness over 85): every half a minute to a minute (more often the more tired) his eyes
##                shut for a second or so as he drives: the wheel goes its own way a little, the throttle stays where
##                it was; then he jerks awake. Your hands put it right, or it goes into whatever's there.
##   shaken       a hard knock at the wheel (or a crash that took him to hospital): for a while of driving after it he
##                keeps it slow, 30 km/h on two wheels, 45 in a car, and the throttle comes in gently. The time runs
##                only while he drives: let out of hospital, it's his first minutes back on the road.
##   --dozetest   testing: he drives straight, very tired, then shaken; the nod-offs and his top speed printed.

var city
var shaken := 0.0                          # seconds of driving left shaken
var dozing := false
var _next := 30.0                          # seconds of tired driving till the next nod-off
var _said_doze := false
var _rng := RandomNumberGenerator.new()

const SHAKEN_CAP := {true: 30.0, false: 45.0}      # km/h, two-wheeler or not
const TIRED_FROM := 85.0


func _ready() -> void:
	_rng.randomize()
	if "--dozetest" in OS.get_cmdline_user_args():
		_run_test.call_deferred()


## A hit at the wheel, 0..1: shaken for one to three minutes of driving.
## The user, 2026-12-31: "no speed reduce at any cost" - a hit never slows him now; shaken stays off.
func shock(severity: float) -> void:
	if not OS.get_cmdline_user_args().has("--dozetest") and not OS.get_cmdline_args().has("--dozetest"):
		return
	var was := shaken
	shaken = maxf(shaken, lerpf(60.0, 180.0, clampf(severity, 0.0, 1.0)))
	if was <= 0.0 and city.get("hud") and city.hud.has_method("say"):
		city.hud.say("", "His hands are shaking. He takes it slowly for a while.", 4.0)
	print("DROWSY shaken for %.0f s of driving (a %.2f hit)" % [shaken, severity])


func _driving() -> bool:
	return city.car != null and is_instance_valid(city.car) and city.walker == null and city.get("life") != null


func _process(dt: float) -> void:
	var car = city.car
	if car == null or not is_instance_valid(car) or not "cap_kmh" in car:
		return
	var on := _driving()
	if on and shaken > 0.0:
		shaken = maxf(shaken - dt, 0.0)
		if shaken <= 0.0:
			print("DROWSY no longer shaken")
	var two: bool = car.get("two_wheeler") == true
	car.cap_kmh = SHAKEN_CAP[two] if shaken > 0.0 else 0.0
	car.throttle_cap = 0.55 if shaken > 0.0 else 1.0
	if not on or dozing:
		return
	var tired: float = float(city.life.tiredness)
	if tired < TIRED_FROM or absf(float(car.speed)) < 4.0 or city.life._story_busy():
		_next = maxf(_next, 20.0)
		return
	_next -= dt
	if _next <= 0.0:
		var k := clampf((tired - TIRED_FROM) / (100.0 - TIRED_FROM), 0.0, 1.0)
		_next = _rng.randf_range(30.0, 60.0) * lerpf(1.0, 0.45, k)
		_nod(lerpf(0.8, 1.6, k))


## His eyes shut for `secs` at the wheel.
func _nod(secs: float) -> void:
	var car = city.car
	dozing = true
	car.doze = true
	car.doze_steer = _rng.randf_range(0.12, 0.3) * (1.0 if _rng.randf() < 0.5 else -1.0)
	var body = city.life.body if city.life and "body" in city.life else null
	if body:
		var tw := create_tween()
		tw.tween_property(body, "lids_hold", 0.95, 0.25)
	print("DROWSY he nods off for %.1f s at %.0f km/h (tiredness %.0f)" % [secs, absf(float(car.speed)) * 3.6, float(city.life.tiredness)])
	await get_tree().create_timer(secs).timeout
	if is_instance_valid(car):
		car.doze = false
	if body:
		var tw2 := create_tween()
		tw2.tween_property(body, "lids_hold", 0.0, 0.12)        # (awake with a start)
	city.life.add_stress(2.0)
	if not _said_doze and city.get("hud"):
		_said_doze = true
		city.hud.warn("He nodded off at the wheel. Pull over and rest: home, or a hotel.", 5.0)
	dozing = false


# ---- testing ----
func _run_test() -> void:
	var tree := get_tree()
	while not city.get("placed") or city.car == null:
		await tree.process_frame
	await tree.create_timer(8.0).timeout
	if city.walker != null and city.has_method("toggle_on_foot"):
		city.toggle_on_foot()
		await tree.create_timer(3.0).timeout
	_face_clear()
	await tree.create_timer(1.0).timeout
	city.life.tiredness = 99.0
	_next = 3.0
	Input.action_press("accelerate")
	var t := 0.0
	var top := 0.0
	var nods := 0
	var was := false
	var lp := 0.0
	while t < 20.0:
		await tree.process_frame
		t += get_process_delta_time()
		if t - lp > 1.0:
			lp = t
			print("DOZETEST t %.0f: %.0f km/h at %.0f,%.0f, steer %.2f, shaken %.0f" % [t, absf(float(city.car.speed)) * 3.6,
				city.car.global_position.x, city.car.global_position.z, float(city.car.get("_steer_in")), shaken])
		if not has_meta("primed") and absf(float(city.car.speed)) * 3.6 > 15.0:
			set_meta("primed", true)                  # (moving: the next nod-off a second off)
			_next = 1.0
		if dozing and not was:
			nods += 1
		was = dozing
		top = maxf(top, absf(float(city.car.speed)) * 3.6)
	print("DOZETEST tired: %d nod-off(s) in 20 s, top %.0f km/h" % [nods, top])
	city.life.tiredness = 20.0
	Input.action_release("accelerate")
	await tree.create_timer(4.0).timeout
	_face_clear()
	await tree.create_timer(1.0).timeout
	shock(0.5)
	Input.action_press("accelerate")
	t = 0.0
	top = 0.0
	while t < 15.0:
		await tree.process_frame
		t += get_process_delta_time()
		top = maxf(top, absf(float(city.car.speed)) * 3.6)
	Input.action_release("accelerate")
	print("DOZETEST shaken: top %.0f km/h (cap %.0f), %.0f s of it left" % [top, float(city.car.cap_kmh), shaken])
	tree.quit()


## (testing: the car turned the way with the most clear road ahead, of sixteen)
func _face_clear() -> void:
	var car: Node3D = city.car
	var space := car.get_world_3d().direct_space_state
	var best := -1.0
	var best_d := Vector3.FORWARD
	for k in 16:
		var a := TAU * k / 16.0
		var d := Vector3(sin(a), 0.0, cos(a))
		var from := car.global_position + Vector3.UP * 1.0 + d * 3.0
		var q := PhysicsRayQueryParameters3D.create(from, from + d * 150.0)
		q.exclude = [(car as CollisionObject3D).get_rid()]
		var hit := space.intersect_ray(q)
		var free := 150.0 if hit.is_empty() else from.distance_to(hit["position"])
		if free > best:
			best = free
			best_d = d
	(car as RigidBody3D).linear_velocity = Vector3.ZERO
	(car as RigidBody3D).angular_velocity = Vector3.ZERO
	var fw: Vector3 = car.forward() if car.has_method("forward") else -car.global_basis.z
	var turn := atan2(fw.x, fw.z) - atan2(best_d.x, best_d.z)
	car.global_transform = Transform3D(car.global_basis.rotated(Vector3.UP, -turn), car.global_position + Vector3.UP * 0.3)
	print("DOZETEST facing the clearest way: %.0f m free" % best)
