extends Node
## Who's in the traffic, in the city: pictures of the vehicles nearest you (build/test_logs/people_<n>.jpg), every one
## counted with its driver, what they cost a frame (shown and hidden in turns), and a driver who gets out after a
## crash gone from his seat till he's back. (--trafficpeople on city_test.tscn; not headless.)

var city: Node


func _ready() -> void:
	_go.call_deferred()


func _go() -> void:
	var tree := get_tree()
	await tree.create_timer(24.0).timeout
	var tr = city.traffic
	var at: Vector3 = city.car.global_position
	var none := 0
	var riders := 0
	for v in tr.vehicles:
		none += 0 if (v["body"] as Node).find_child("Driver", true, false) else 1
		riders += 1 if (v["body"] as Node).find_child("Riders", true, false) else 0
	print("PEOPLE %d vehicles, %d without a driver, %d with seats or passengers" % [tr.vehicles.size(), none, riders])
	# the cost: shown and hidden in turns
	var ms := [[], []]
	for turn in 8:
		var on := turn % 2 == 0
		_show(tr, on)
		for f in 6:
			await tree.process_frame
		var t0 := Time.get_ticks_usec()
		for f in 30:
			await tree.process_frame
		ms[0 if on else 1].append((Time.get_ticks_usec() - t0) / 30000.0)
	_show(tr, true)
	for a in ms:
		a.sort()
	print("PEOPLE frame %.1f ms with them, %.1f ms without (middle of 4 turns; %s / %s)" % [(ms[0][1] + ms[0][2]) * 0.5, (ms[1][1] + ms[1][2]) * 0.5, str(ms[0]), str(ms[1])])
	# pictures: the nearest of each kind, from ahead and beside
	var cam := Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	cam.make_current()
	var by := {}
	for v in tr.vehicles:
		var m := String((v["body"] as Node).get_meta("model", v["kind"]))
		if not by.has(m) or (v["pos"] as Vector3).distance_to(at) < (by[m]["pos"] as Vector3).distance_to(at):
			by[m] = v
	var i := 0
	for m in by:
		var v: Dictionary = by[m]
		if not is_instance_valid(v["body"]) or i >= 9:
			continue
		var b := v["body"] as Node3D
		for f in 5:
			var x := b.global_transform
			var far: float = 1.0 + float(v["half"]) * 1.25
			cam.global_position = x * Vector3(-far * 0.75, 1.9, far + 1.2)
			cam.look_at(x * Vector3(0, 1.1 if float(v["half"]) < 3.0 else 1.7, float(v["half"]) * 0.2))
			cam.make_current()
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("res://").path_join("../build/test_logs/people_%d.jpg" % i), 0.88)
		print("PEOPLE picture %d: %s" % [i, m])
		i += 1
	# a wrecked one: the people in it left as they were
	var h: Dictionary = by.values()[mini(1, by.size() - 1)]
	var hb := h["body"] as Node3D
	h["stunned"] = 9.0
	h["speed"] = 0.0
	var Dents = load("res://scripts/drive/dents.gd")
	Dents.dent(hb, hb.global_transform * Vector3(-0.4, 0.8, float(h["half"])), -hb.global_basis.z, 1.2, 0.3, h["dents"], [])
	h["stages"] = {}
	load("res://scripts/drive/damage_stages.gd").apply(hb, 3, h["stages"], [hb.find_child("Driver", true, false), hb.find_child("Riders", true, false)])
	for f in 5:
		var hx := hb.global_transform
		cam.global_position = hx * Vector3(-2.6, 1.8, 4.6)
		cam.look_at(hx * Vector3(0, 0.9, 0.5))
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("res://").path_join("../build/test_logs/people_hurt.jpg"), 0.88)
	# out of the car, and back in
	var w: Dictionary = tr.vehicles[0]
	w["stunned"] = 2.0
	tr._driver_out(w, w["pos"])
	var seat := (w["body"] as Node).find_child("Driver", true, false) as Node3D
	var gone := not seat.visible
	for k in 80:
		await tree.create_timer(0.1).timeout
		if not is_instance_valid(seat) or seat.visible:
			break
	print("PEOPLE driver out: his seat empty %s, back in it %s" % [gone, is_instance_valid(seat) and seat.visible])
	print("PEOPLE done")
	tree.quit()


func _show(tr: Node, on: bool) -> void:
	for v in tr.vehicles:
		for nm in ["Driver", "Riders"]:
			var n := (v["body"] as Node).find_child(nm, true, false) as Node3D
			if n:
				n.visible = on
