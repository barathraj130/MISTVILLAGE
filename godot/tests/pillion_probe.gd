extends Node
## The test ride (the user, 2026-12-26): the new scooter at the showroom's kerb, the salesman by it, then behind him on
## the back seat, and the way back on the map with him saying where to turn. Pictures to build/test_logs/pillion_*.jpg.
## (--pillionprobe with --story --storyfrom=41 --storyflags=bought_scooter; "PILLION ...")
var city: Node
var _t := 0.0
var _go := false


func _process(dt: float) -> void:
	_t += dt
	if _t > 120.0:
		print("PILLION timeout")
		get_tree().quit()
		return
	var st = city.story
	if _go or st == null or str(st.cur.get("do", "")) != "learn" or int(st._lesson) < 0:
		return
	_go = true
	await get_tree().create_timer(4.0).timeout
	var car: Node3D = city.car
	st._park_vehicle(st.data["places"]["dealer"]["park"])   # (again, the street loaded now: as when he's ridden there)
	st._learn_home = car.global_transform
	st._pillion_wait("salesman")
	await get_tree().create_timer(2.0).timeout
	print("PILLION start: %s at %s, on foot %s" % [str(car.vehicle), str(car.global_position.snapped(Vector3.ONE * 0.1)), str(city.walker != null)])
	await _shot("pillion_1_kerb", car, Vector3(-4.5, 2.2, 3.5))
	city.toggle_on_foot()                                 # (F: on it)
	await get_tree().create_timer(3.5).timeout
	await _shot("pillion_2_side", car, Vector3(-3.2, 1.4, -0.6))
	await _shot("pillion_3_behind", car, Vector3(-1.2, 2.0, -4.0))
	await _shot("pillion_5_back", car, Vector3(0.0, 1.5, -3.0))
	await _shot("pillion_6_right", car, Vector3(3.0, 1.3, -0.6))
	var ls: Array = st.cur["lessons"]
	st._lesson = ls.size() - 2                              # (on to the last lesson: back to the box)
	car.global_position += car.forward() * 60.0            # (as if he'd ridden off along the street)
	car.reset_physics_interpolation()
	st._next_lesson()
	await get_tree().create_timer(4.0).timeout
	print("PILLION park: pin %s route %d points, say \"%s\"" % [str(city.map.pin), city.map.route.size(), str(st.hud.get("_say_text")) if st.hud.get("_say_text") != null else "?"])
	var img := get_viewport().get_texture().get_image()
	img.save_jpg(ProjectSettings.globalize_path("res://").path_join("../build/test_logs/pillion_4_map.jpg"), 0.85)
	print("PILLION done")
	get_tree().quit()


func _shot(name: String, car: Node3D, off: Vector3) -> void:
	var cam := Camera3D.new()
	city.add_child(cam)
	cam.global_position = car.global_transform * off
	cam.look_at(car.global_position + Vector3.UP * 0.9)
	cam.current = true
	for i in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("res://").path_join("../build/test_logs/%s.jpg" % name), 0.85)
	cam.queue_free()
	if city.walker == null:
		city.cam.make_current()
	else:
		city.walker.camera.make_current()
