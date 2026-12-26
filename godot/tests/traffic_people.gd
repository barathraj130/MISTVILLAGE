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
		none += 0 if _there(v) else 1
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
		print("PEOPLE picture %d: %s, driver there %s" % [i, m, _there(v)])
		i += 1
	# a wrecked one: the people in it left as they were
	var h: Dictionary = by.values()[mini(1, by.size() - 1)]
	var hb := h["body"] as Node3D
	# (by the game's own crash, one with passengers and one with nobody but its driver: both skip lists)
	var alone: Dictionary = by.values()[mini(2, by.size() - 1)]
	var rid := (alone["body"] as Node).find_child("Riders", true, false)
	if rid:
		rid.get_parent().remove_child(rid)
		rid.free()
	var faces := func(v: Dictionary) -> Array:
		var d := (v["body"] as Node).find_child("Driver", true, false) as MeshInstance3D
		return [d.mesh.get_rid(), d.material_override, d.material_overlay, d.get_surface_override_material(0)]
	var was := [faces.call(h), faces.call(alone)]
	h["speed"] = 0.0
	alone["speed"] = 12.0
	alone["push"] = Vector3.ZERO
	h["push"] = Vector3.ZERO
	var n: Vector3 = alone["fwd"]
	tr._crash(h, alone, n, hb.global_transform * Vector3(-0.4, 0.8, float(h["half"])))
	print("PEOPLE crashed: hurt %.2f and %.2f, their people unmarked %s" % [float(h.get("hurt", 0)), float(alone.get("hurt", 0)), was == [faces.call(h), faces.call(alone)]])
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


## His driver in his seat and drawn (a seat that's there but hidden, or an empty mesh, doesn't count).
func _there(v: Dictionary) -> bool:
	var d := (v["body"] as Node).find_child("Driver", true, false) as MeshInstance3D
	var ok := d != null and d.is_visible_in_tree() and d.mesh != null and d.mesh.get_faces().size() > 300
	if not ok:
		print("PEOPLE no driver: %s %s, node %s, shown %s, out %s, stunned %.1f, faces %s" % [v["kind"], (v["body"] as Node).get_meta("model", ""), d != null,
			d != null and d.visible, v.has("out"), float(v["stunned"]), d.mesh.get_faces().size() / 3 if d and d.mesh else 0])
	return ok


func _show(tr: Node, on: bool) -> void:
	for v in tr.vehicles:
		for nm in ["Driver", "Riders"]:
			var n := (v["body"] as Node).find_child(nm, true, false) as Node3D
			if n:
				n.visible = on
