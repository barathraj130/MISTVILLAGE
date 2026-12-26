extends "res://tests/road_test.gd"
## Can a car be pressed down through the road? (The user, 2026-12-26: "car gone inside": a sedan he'd hit, shoved and
## then going back to its lane, pressed his SUV against the kerb; traffic can't be pushed back, so the SUV went down.)
## The real car on the real street, a vehicle's box moved into it from each side at each height and speed, with and
## without a wall behind; then the box taken away: is the car on the road?
##   godot --headless --audio-driver Dummy --fixed-fps 60 --path godot --script res://tests/sink_test.gd -- [--oldsink] [--vehicle=luxury_suv]
const Jeep := preload("res://scripts/drive/jeep.gd")


func _run() -> void:
	city = City.new()
	root.add_child(city)
	space = root.world_3d.space
	st = root.world_3d.direct_space_state
	q.hit_back_faces = true
	var at := Vector3(274.0, 0, 1698.0)
	var k := Vector2i(floori(at.x / float(city.tile)), floori(at.z / float(city.tile)))
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			_need(k + Vector2i(dx, dz))
	await physics_frame
	await physics_frame
	var car: Node = Jeep.new()
	root.add_child(car)
	await process_frame
	car.configure(_arg("vehicle", "luxury_suv"))
	car.autopilot = true
	var box := AnimatableBody3D.new()                          # (as city_traffic.gd builds one)
	box.sync_to_physics = false
	var bs := CollisionShape3D.new()
	bs.shape = BoxShape3D.new()
	(bs.shape as BoxShape3D).size = Vector3(1.75, 1.5, 4.4)
	bs.position.y = 1.0
	box.add_child(bs)
	root.add_child(box)
	var wall := StaticBody3D.new()
	var ws := CollisionShape3D.new()
	ws.shape = BoxShape3D.new()
	(ws.shape as BoxShape3D).size = Vector3(0.4, 3.0, 12.0)
	wall.add_child(ws)
	root.add_child(wall)
	var road := PhysicsRayQueryParameters3D.new()
	var sunk := 0
	var n := 0
	var deepest := 0.0
	for walled in [true, false]:
		for ang in [0.0, 25.0, 90.0]:
			for sp in [1.5, 4.0, 9.0]:
				for tall in [0.0, 0.45]:
					box.global_position = Vector3(at.x, -500, at.z)
					wall.global_position = Vector3(at.x, -600, at.z)
					road.from = Vector3(at.x, 600, at.z)
					road.to = Vector3(at.x, 300, at.z)
					road.exclude = [car.get_rid()]
					await physics_frame
					var hit := root.world_3d.direct_space_state.intersect_ray(road)
					var y: float = hit["position"].y
					car.global_transform = Transform3D(Basis(), Vector3(at.x, y + 0.35, at.z))
					car.linear_velocity = Vector3.ZERO
					car.angular_velocity = Vector3.ZERO
					for i in 60:
						await physics_frame
					var rest: float = car.global_position.y
					if walled:
						wall.global_position = Vector3(at.x + 1.3, y + 1.0, at.z)
					var dir := Vector3(1, 0, 0)
					var x := -3.6
					for i in int(3.2 / sp * 60.0):             # (in to 0.4 m from its middle)
						x += sp / 60.0
						box.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(ang)), Vector3(at.x, y + tall, at.z) + dir * x)
						await physics_frame
					for i in 30:
						await physics_frame
					var low: float = rest - car.global_position.y
					box.global_position = Vector3(at.x, -500, at.z)
					wall.global_position = Vector3(at.x, -600, at.z)
					for i in 90:
						await physics_frame
					var under: float = car.sunk_by()
					if absf(car.global_position.y - rest) > 0.9 and car.global_position.y < rest:   # (right through, its roof too)
						under = maxf(under, rest - car.global_position.y)
					n += 1
					deepest = maxf(deepest, under)
					if under > 0.12:
						sunk += 1
						print("SINK wall %s, turned %.0f, %.1f m/s, lifted %.2f: %.2f m under the road after (pressed %.2f m down)" % [walled, ang, sp, tall, under, low])
	print("SINK %d of %d left under the road, the deepest %.2f m" % [sunk, n, deepest])
	quit()
