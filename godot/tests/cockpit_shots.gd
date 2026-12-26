extends Node
## The driver's view of each car in the city, standing and in a bend, looked left and right too:
## build/test_logs/cockpit_<kind>_<what>.jpg. (--cockpitshots=luxury_suv,sedan on city_test.tscn; not headless.)

var city: Node
var kinds: PackedStringArray


func _ready() -> void:
	_go.call_deferred()


func _go() -> void:
	var tree := get_tree()
	await tree.create_timer(9.0).timeout
	var car: VehicleBody3D = city.car
	for k in kinds:
		if car.vehicle != k:
			car.configure(k)
			await tree.create_timer(0.5).timeout
		city._place_car(Vector3(0, 0, 0))
		car.autopilot = true
		city.cam_mode = 0                                      # (by the V key itself, as he does)
		await tree.create_timer(0.3).timeout
		for press in 5:
			if city.cam_mode == 1:
				break
			var e := InputEventKey.new()
			e.keycode = KEY_V
			e.pressed = true
			Input.parse_input_event(e)
			await tree.create_timer(0.2).timeout
		print("COCKPIT %s by V: view %d, seat view %s, head hidden %s" % [k, city.cam_mode, car.cockpit, car._rik != null and car._rik.hide_head])
		await tree.create_timer(2.0).timeout
		await _snap(k + "_still")
		car.in_throttle = 0.45
		await tree.create_timer(1.8).timeout
		car.in_steer = 0.5
		await tree.create_timer(0.35).timeout
		await _snap(k + "_turn")
		car.in_steer = -0.5
		await tree.create_timer(0.7).timeout
		await _snap(k + "_turnr")
		car.in_steer = 0.0
		car.in_throttle = 0.0
		car.in_brake = 1.0
		await tree.create_timer(0.8).timeout
		car.in_brake = 0.0
		for lk in [["left", 1.35], ["right", -1.35]]:
			city._look_force = lk[1]
			await tree.create_timer(0.8).timeout
			await _snap("%s_%s" % [k, lk[0]])
		city._look_force = 0.0
		if "--hurt" in OS.get_cmdline_user_args():             # (badly damaged: his cabin stays clean)
			for z in car.damage:
				car.damage[z] = 0.6
			car._apply_damage()
			await tree.create_timer(0.5).timeout
			await _snap(k + "_hurt")
	# out for a walk in the driver's view and back in: his head hidden again
	car.in_throttle = 0.0
	car.in_steer = 0.0
	car.in_handbrake = true
	for i in 40:
		await tree.create_timer(0.2).timeout
		if absf(car.speed) < 0.2:
			break
	city.toggle_on_foot()
	await tree.create_timer(2.5).timeout
	var was_out: bool = city.walker != null
	var out_ok: bool = was_out and not car.cockpit
	city.toggle_on_foot()
	for i in 20:
		await tree.create_timer(0.2).timeout
		if city.walker == null:
			break
	await tree.create_timer(0.5).timeout
	print("COCKPIT got out %s, back in %s" % [was_out, city.walker == null])
	print("COCKPIT on foot: seat view off %s; back in: view %d, seat view %s, head hidden %s" % [out_ok, city.cam_mode, car.cockpit, car._rik != null and car._rik.hide_head])
	print("COCKPIT done")
	tree.quit()


func _snap(nm: String) -> void:
	for f in 2:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("res://").path_join("../build/test_logs/cockpit_%s.jpg" % nm), 0.88)
