extends Node3D
## How a car behaves in the player's own hands: the real keys (Input actions), not the autopilot, on a flat test
## ground, through the real physics. The vehicle lab (vehicle_lab.gd) measures what a car can do; this, whether it
## stays under control. One line per run ("HANDLE {json}"):
##   straight  full throttle for 20 s, nothing steered: how far off its line it wanders
##   tap       at 40/60/80 km/h a key tapped 0.5 s, then let go: the turn left after 1 s, how far the car's nose and
##             its path part (slip, degrees), how much it swings back past straight (overshoot)
##   hold      the key held 3 s at the throttle, then let go: does it spin, does it straighten out
##   weave     left, right, left, right (0.6 s each), then nothing: still under control after?
##   brakebend the brake and the key together at 60 km/h
##   kerb      its left wheels over a 12 cm kerb at 40 km/h, nothing steered: how far it's thrown aside
##   lift      the key held, the throttle let go in the bend
##   hurt      the same after a crash like a player's (front 1.0, right 0.6): straight and tap
## Run: Godot --headless --fixed-fps 60 --audio-driver Dummy --path godot scenes/car_handling.tscn -- --vehicles=sedan

const Jeep := preload("res://scripts/drive/jeep.gd")
const KEYS := ["accelerate", "brake", "steer_left", "steer_right", "handbrake"]
var car: VehicleBody3D
var _slip := 0.0
var _yaw := 0.0
var _roll := 0.0
var _hd := 0.0


func _ready() -> void:
	for a in KEYS + ["indicate_left", "indicate_right", "hazards"]:   # (the city makes them as it starts; here, the names)
		if not InputMap.has_action(a):
			InputMap.add_action(a)
	_solid(Vector3(6000, 2, 6000), Vector3(0, -1, 0))
	_solid(Vector3(6, 0.24, 60), Vector3(1000 + 3.0, 0.0, 200))        # the kerb: 12 cm, on his left (+x)
	var kinds := ["luxury_suv", "sedan", "hatchback"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--vehicles="):
			kinds = Array(a.get_slice("=", 1).split(","))
	for k in kinds:
		await _vehicle(str(k))
	print("HANDLE done")
	get_tree().quit()


func _solid(size: Vector3, at: Vector3) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	cs.shape = bx
	b.add_child(cs)
	b.position = at
	add_child(b)


func _vehicle(kind: String) -> void:
	if car:
		car.queue_free()
		await get_tree().physics_frame
	car = Jeep.new()
	add_child(car)
	car.configure(kind)
	await _straight(kind, "straight")
	for v in [40.0, 60.0, 80.0]:
		await _keys(kind, "tap", v, [["steer_left", 0.5]], false)
	for v in [40.0, 60.0, 80.0]:
		await _keys(kind, "hold", v, [["steer_left", 3.0]], true)
	await _keys(kind, "lift", 60.0, [["steer_left", 3.0]], false)
	for v in [50.0, 80.0]:
		await _keys(kind, "weave", v, [["steer_left", 0.6], ["steer_right", 0.6], ["steer_left", 0.6], ["steer_right", 0.6]], true)
	await _keys(kind, "brakebend", 60.0, [["steer_left", 2.5]], false, true)
	await _keys(kind, "handbrake", 50.0, [["steer_left", 1.0]], false, false, true)
	await _kerb(kind)
	for g in [0.7]:
		await _keys(kind, "wet_tap", 60.0, [["steer_left", 0.5]], false, false, false, g)
		await _keys(kind, "wet_hold", 60.0, [["steer_left", 3.0]], true, false, false, g)
	await _keys(kind, "swerve", 40.0, [["steer_left", 0.7], ["steer_right", 0.7]], false)
	await _straight(kind, "hurt_straight", true)
	await _keys(kind, "hurt_tap", 50.0, [["steer_left", 0.5]], false, false, false, 1.0, true)


func _place(at: Vector3, hurt := false) -> void:
	for k in KEYS:
		Input.action_release(k)
	car.freeze = true
	car.global_transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.6)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.steering = 0.0
	car._steer_in = 0.0
	car.gear = 1
	car.repair()
	if hurt and not car.two_wheeler:
		car.damage["front"] = 1.0
		car.damage["right"] = 0.6
		car._apply_damage()
	car.set_grip(1.0)
	await get_tree().physics_frame
	car.freeze = false
	await _wait(1.5)


func _wait(s: float) -> void:
	for i in int(s * 60.0):
		await get_tree().physics_frame


## Up to a speed with the throttle key, then it's held there roughly by tapping it.
func _to(kmh: float) -> bool:
	var t := 0.0
	while car.speed < kmh / 3.6 and t < 35.0:
		Input.action_press("accelerate")
		await get_tree().physics_frame
		t += 1.0 / 60.0
	return car.speed >= kmh / 3.6 - 0.5


func _look(reset := false) -> void:
	if reset:
		_slip = 0.0
		_yaw = 0.0
		_roll = 0.0
	var v := car.linear_velocity
	var h := Vector2(car.global_basis.z.x, car.global_basis.z.z)
	if car.speed > 2.0:
		_slip = maxf(_slip, absf(rad_to_deg(h.angle_to(Vector2(v.x, v.z)))))
	_yaw = maxf(_yaw, absf(rad_to_deg(car.angular_velocity.y)))
	_roll = maxf(_roll, absf(rad_to_deg(asin(clampf(car.global_basis.x.y, -1.0, 1.0)))))


func _heading() -> float:
	return rad_to_deg(atan2(car.global_basis.z.x, car.global_basis.z.z))


func _say(kind: String, test: String, d: Dictionary) -> void:
	for k in d:
		if d[k] is float:
			d[k] = snappedf(d[k], 0.01)
	d["max_slip"] = snappedf(_slip, 0.1)
	d["max_roll"] = snappedf(_roll, 0.1)
	print("HANDLE %s %s %s" % [kind, test, JSON.stringify(d)])


func _straight(kind: String, test: String, hurt := false) -> void:
	await _place(Vector3(0, 0, -2500), hurt)
	_look(true)
	Input.action_press("accelerate")
	for i in 1200:
		await get_tree().physics_frame
		_look()
	_say(kind, test, {"kmh": car.speed * 3.6, "aside_m": car.global_position.x, "heading": _heading()})


func _keys(kind: String, test: String, kmh: float, seq: Array, gas: bool, brake := false, hand := false, grip := 1.0, hurt := false) -> void:
	await _place(Vector3(-1500, 0, -2000), hurt)
	car.set_grip(grip)
	if not await _to(kmh):
		_say(kind, "%s%d" % [test, int(kmh)], {"note": "never reached it", "kmh": car.speed * 3.6})
		return
	if not gas:
		Input.action_release("accelerate")
	if brake:
		Input.action_press("brake")
	if hand:
		Input.action_press("handbrake")
	_look(true)
	var h0 := _heading()
	var t_turn := -1.0
	for s in seq:
		Input.action_press(s[0])
		for i in int(float(s[1]) * 60.0):
			await get_tree().physics_frame
			_look()
			var got: float = absf(wrapf(_heading() - h0, -180.0, 180.0))
			if t_turn < 0.0 and got > 1.0:
				t_turn = i / 60.0
		Input.action_release(s[0])
	Input.action_release("handbrake")
	var v1: float = car.speed * 3.6
	var h1 := _heading()
	var yaw_peak := _yaw
	var settle := 0.0
	var back := 0.0
	for i in 180:                                             # (3 s, nothing steered: does it go straight again)
		await get_tree().physics_frame
		_look()
		if absf(rad_to_deg(car.angular_velocity.y)) > 2.0:
			settle = i / 60.0
	back = absf(wrapf(_heading() - h1, -180.0, 180.0))
	_say(kind, "%s%d" % [test, int(kmh)], {"turned": absf(wrapf(h1 - h0, -180.0, 180.0)), "after": back, "settle_s": settle,
		"yaw_peak": yaw_peak, "yaw_left": rad_to_deg(car.angular_velocity.y), "kmh_after": v1, "first_1deg_s": t_turn,
		"lat_g": deg_to_rad(yaw_peak) * v1 / 3.6 / 9.81})


func _kerb(kind: String) -> void:
	await _place(Vector3(1000 - 0.3, 0, 100))
	_look(true)
	var t := 0.0
	var seen := false
	while car.global_position.z < 260.0 and t < 25.0:
		if car.speed < 40.0 / 3.6:
			Input.action_press("accelerate")
		else:
			Input.action_release("accelerate")
		await get_tree().physics_frame
		t += 1.0 / 60.0
		if car.global_position.z > 165.0:
			if not seen:
				seen = true
			_look()
	_say(kind, "kerb", {"aside_m": car.global_position.x - (1000 - 0.3), "heading": _heading(), "kmh": car.speed * 3.6, "damage": car.damage["front"]})
