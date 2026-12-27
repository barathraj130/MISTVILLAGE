extends Node
## A picture of a place from a point (--lookat=x,y,z>x,y,z[>name] on city_test.tscn; heights above the ground there):
## the car parked under it so the city streams in round it, a camera set there, a picture after the tiles are in
## (build/test_logs/look_<name>.jpg). For checking a bit of the city by eye: a flyover's wall, a junction.

var city: Node
var spec := ""


func _ready() -> void:
	_go.call_deferred()


func _go() -> void:
	var tree := get_tree()
	var parts := spec.split(">")
	var a := parts[0].split_floats(",")
	var b := parts[1].split_floats(",")
	var nm := parts[2] if parts.size() > 2 else "view"
	var car: VehicleBody3D = city.car
	car.freeze = true
	car.global_position = Vector3(a[0], 600.0, a[2])
	await tree.create_timer(20.0).timeout
	if parts.size() > 3 and parts[3] == "profile":       # (heights along the line a → b: what a car rolls over)
		var sp := car.get_world_3d().direct_space_state
		for k in 41:
			var w := Vector3(a[0], 0, a[2]).lerp(Vector3(b[0], 0, b[2]), k / 40.0)
			var rq := PhysicsRayQueryParameters3D.create(Vector3(w.x, 460.0, w.z), Vector3(w.x, 380.0, w.z))
			rq.exclude = [car.get_rid()]
			var h: Dictionary = sp.intersect_ray(rq)
			print("PROFILE %.2f  %.3f  %s" % [k / 40.0, float(h["position"].y) if h else NAN, str(h["collider"].name) if h else "-"])
		tree.quit()
		return
	var ga: float = city.streamer.height_at(a[0], a[2])
	var gb: float = city.streamer.height_at(b[0], b[2])
	if parts.size() > 3 and parts[3] == "fire":           # (the car itself at the far point, on fire: its smoke)
		car.global_position = Vector3(b[0], gb + 0.05, b[2])
		car.set("_fire_t", 0.0)
	else:
		car.global_position = Vector3(a[0], 900.0, a[2])     # (out of the picture)
	var cam := Camera3D.new()
	cam.fov = 60.0
	city.add_child(cam)
	cam.global_position = Vector3(a[0], ga + a[1], a[2])
	cam.look_at(Vector3(b[0], gb + b[1], b[2]), Vector3.UP)
	cam.make_current()
	for hud in tree.root.find_children("*", "CanvasLayer", true, false):
		(hud as CanvasLayer).visible = false
	if parts.size() > 3 and parts[3] == "knock":           # (someone struck at the far point: knockdown.gd, pictures
		var at := Vector3(b[0], gb, b[2])                 #  through the fall, lying, getting up)
		var dir := Vector3(b[0] - a[0], 0, b[2] - a[2]).normalized().cross(Vector3.UP)
		await tree.create_timer(2.0).timeout
		load("res://scripts/city/knockdown.gd").make(city, "m", Transform3D(Basis.looking_at(dir, Vector3.UP), at),
			dir * 6.0 + Vector3.UP * 1.4, dir * 4.0, cam, Callable())
		var t0 := Time.get_ticks_msec()
		for w in [0.15, 0.35, 0.7, 1.5, 3.0, 5.5, 6.6, 7.6, 9.0]:
			while Time.get_ticks_msec() - t0 < int(w * 1000.0):
				await tree.process_frame
			get_viewport().get_texture().get_image().save_jpg("res://../build/test_logs/knock_%04.1f.jpg" % w, 0.8)
		tree.quit()
		return
	await tree.create_timer(6.0 if parts.size() <= 3 else 4.0).timeout
	get_viewport().get_texture().get_image().save_jpg("res://../build/test_logs/look_%s.jpg" % nm, 0.85)
	print("LOOKAT saved look_%s.jpg" % nm)
	tree.quit()
