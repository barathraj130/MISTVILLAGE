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
		city.cam_mode = 1
		car.set_cockpit(true)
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
	print("COCKPIT done")
	tree.quit()


func _snap(nm: String) -> void:
	for f in 2:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("res://").path_join("../build/test_logs/cockpit_%s.jpg" % nm), 0.88)
