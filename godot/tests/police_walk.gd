extends Node
## On foot from the footpath through Nagar Police Station's gate, across its yard and up the porch steps to its door
## (--policewalk on city_test.tscn): his height every half second, and whether he got there (the steps climbable,
## nothing in the way). Then E at the door: the station's room.

var city: Node


func _ready() -> void:
	_go.call_deferred()


func _go() -> void:
	var tree := get_tree()
	await tree.create_timer(10.0).timeout
	var lm := {}
	for l in city.streamer.landmarks:
		if l["name"] == "police_station":
			lm = l
	if lm.is_empty():
		print("POLICEWALK no police_station landmark")
		tree.quit()
		return
	var c := cos(float(lm["yaw"]))
	var sn := sin(float(lm["yaw"]))
	var out := Vector3(sn, 0, c)                          # the station's front: towards the street
	var at := func(bx: float, by: float) -> Vector3:      # a point of the design (Blender x, y) in the world
		return Vector3(float(lm["x"]) + bx * c - by * sn, float(lm["y"]), float(lm["z"]) - bx * sn - by * c)
	var door: Vector3 = at.call(float(lm["door"][0]), float(lm["door"][1]))
	var start: Vector3 = at.call(float(lm["door"][0]), -15.6)   # on the footpath before the gate
	var car: VehicleBody3D = city.car                    # (the car brought to the street before the gate, and left there)
	car.global_position = at.call(float(lm["door"][0]) - 6.0, -18.5) + Vector3.UP * 1.0
	car.rotation.y = float(lm["yaw"]) + PI / 2
	await tree.create_timer(8.0).timeout
	car.linear_velocity = Vector3.ZERO
	city.toggle_on_foot()
	await tree.create_timer(2.0).timeout
	var w = city.walker
	city.streamer.target = w
	w.global_position = start + Vector3.UP * 1.5
	w.velocity = Vector3.ZERO
	await tree.create_timer(14.0).timeout               # (the station and its collision streamed in round him)
	w.rotation.y = atan2(out.x, out.z)                   # (the keys' forward: towards the door)
	w.auto_input = Vector2(0, -1)
	var t := 0.0
	var next := 0.0
	var reached := false
	while t < 20.0:
		await tree.physics_frame
		t += get_physics_process_delta_time()
		var flat := Vector2(w.global_position.x - door.x, w.global_position.z - door.z)
		if t >= next:
			next += 0.5
			print("POLICEWALK t %.1f  %.1f m from the door  y %+.2f over the yard" % [t, flat.length(), w.global_position.y - float(lm["y"])])
		if flat.length() < 1.0:
			reached = true
			break
	w.auto_input = Vector2.ZERO
	print("POLICEWALK %s: %.1f m from the door, y %+.2f, in %.1f s" % ["REACHED" if reached else "STUCK",
		Vector2(w.global_position.x - door.x, w.global_position.z - door.z).length(), w.global_position.y - float(lm["y"]), t])
	await tree.create_timer(0.5).timeout
	var d: Dictionary = city.doors.door_near(w.global_position)
	print("POLICEWALK door here: %s" % str(d.get("room", "none")))
	tree.quit()
