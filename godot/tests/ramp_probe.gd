extends Node
## Can a car get off Avinashi Road into the Siruvani Grand's forecourt and up to its car park ramp (the story's
## grand_parking: tools/hotel_grand.py ramp())? The luxury SUV set on the road in front of the hotel, then driven with
## the player's own keys, slowly, along a few points in the hotel lot's own frame (Blender x, -y: front at y -22):
## how near the ramp's mouth it gets, what it hits on the way, and a picture at the end
## (build/test_logs/ramp_probe.jpg). (--rampprobe on city_test.tscn; "RAMPPROBE ...")

var city: Node
const LOT := Vector3(2927.85, 0.0, -408.95)
const YAW := 0.2625
## the way in, lot frame (x, godot z = -blender y): along the road, a swing right, in over the forecourt to the mouth
const WAY := [Vector2(-14.0, 28.5), Vector2(0.0, 28.5), Vector2(7.0, 26.0), Vector2(9.7, 22.0), Vector2(9.7, 17.8)]


func _w(p: Vector2) -> Vector2:
	var c := cos(YAW)
	var s := sin(YAW)
	return Vector2(LOT.x + p.x * c + p.y * s, LOT.z - p.x * s + p.y * c)


func _l(p: Vector2) -> Vector2:
	var d := p - Vector2(LOT.x, LOT.z)
	var c := cos(YAW)
	var s := sin(YAW)
	return Vector2(d.x * c - d.y * s, d.x * s + d.y * c)


func _ready() -> void:
	_go.call_deferred()


func _go() -> void:
	var tree := get_tree()
	await tree.create_timer(8.0).timeout
	var car: VehicleBody3D = city.car
	if car.vehicle != "luxury_suv":
		car.configure("luxury_suv")
	var p0 := _w(WAY[0])
	car.freeze = true
	car.global_position = Vector3(p0.x, 600.0, p0.y)
	await tree.create_timer(12.0).timeout
	var d0 := (_w(WAY[1]) - p0).normalized()
	var g: float = city.streamer.height_at(p0.x, p0.y)
	car.global_transform = Transform3D(Basis.looking_at(Vector3(-d0.x, 0, -d0.y), Vector3.UP), Vector3(p0.x, g + 0.8, p0.y))
	car.linear_velocity = Vector3.ZERO
	car.freeze = false
	await tree.create_timer(2.0).timeout
	var hits: Array = []
	car.impacted.connect(func(z: String, sev: float, o: Object) -> void:
		hits.append("%s %.2f %s at %s" % [z, sev, str((o as Node).name) if o is Node else "?",
			str(_l(Vector2(car.global_position.x, car.global_position.z)).snapped(Vector2.ONE * 0.1))]))
	var i := 1
	var t := 0.0
	var stuck := 0.0
	var best := 1e9
	while t < 60.0 and stuck < 6.0:
		await tree.physics_frame
		t += 1.0 / 60.0
		var at := Vector2(car.global_position.x, car.global_position.z)
		stuck = stuck + 1.0 / 60.0 if absf(car.speed) < 0.3 and t > 3.0 else 0.0
		best = minf(best, at.distance_to(_w(WAY[-1])))
		if i < WAY.size() - 1 and at.distance_to(_w(WAY[i])) < 3.0:
			i += 1
		if at.distance_to(_w(WAY[-1])) < 1.0:
			break
		var to := _w(WAY[i]) - at
		var fwd := Vector2(car.global_basis.z.x, car.global_basis.z.z).normalized()
		var err := rad_to_deg(fwd.angle_to(to.normalized()))
		_key("steer_right", err > 4.0)
		_key("steer_left", err < -4.0)
		var v_want := 4.0 if i < WAY.size() - 1 else clampf(to.length() * 0.6, 0.0, 2.5)
		_key("accelerate", car.speed < v_want - 0.3)
		_key("brake", car.speed > v_want + 0.8)
	for k in ["accelerate", "steer_left", "steer_right"]:
		Input.action_release(k)
	Input.action_press("brake")
	await tree.create_timer(2.0).timeout
	Input.action_release("brake")
	var at := Vector2(car.global_position.x, car.global_position.z)
	print("RAMPPROBE %s" % JSON.stringify({"s": snappedf(t, 0.1), "reached_point": i, "end_lot": str(_l(at).snapped(Vector2.ONE * 0.1)),
		"to_mouth_m": snappedf(at.distance_to(_w(WAY[-1])), 0.1), "nearest_m": snappedf(best, 0.1), "stuck": stuck >= 6.0, "hits": hits}))
	await tree.create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_jpg("res://../build/test_logs/ramp_probe.jpg", 0.85)
	tree.quit()


func _key(k: String, on: bool) -> void:
	if on:
		Input.action_press(k)
	else:
		Input.action_release(k)
