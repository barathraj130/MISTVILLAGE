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
	if parts.size() > 3 and parts[3] == "shove":           # (the nearest traffic vehicle hit hard from the side, as his car
		var tr = city.traffic                              #  does: its height over the road logged, pictures)
		var best = null
		var bd := 1e9
		for tries in 40:                                  # (one near enough to watch: within 30 m)
			for v in tr.vehicles:
				var d := (v["body"] as Node3D).global_position.distance_to(cam.global_position)
				if d < bd and d > 6.0 and d < 30.0 and (parts.size() < 5 or v["kind"] == parts[4]):
					bd = d
					best = v
			if best != null:
				break
			await tree.create_timer(0.5).timeout
		if best == null:
			print("SHOVE none")
			tree.quit()
			return
		var body: Node3D = best["body"]
		cam.look_at(body.global_position + Vector3.UP * 0.6, Vector3.UP)
		var side: Vector3 = (best["fwd"] as Vector3).cross(Vector3.UP)
		var nrm := side                                   # (the normal his car feels: back from it)
		var hit_v := -side * 14.0
		var hp := body.global_position + side * 0.8 + Vector3.UP * 0.6 + (best["fwd"] as Vector3) * 0.6
		var keep: float = tr.struck(body, hit_v, nrm, 1900.0, hp)
		load("res://scripts/drive/dents.gd").dent(body, hp, -nrm, 1.2, 0.3, tr.dents_of(body))
		print("SHOVE %s at %.0f m, keep %.2f rockv %s" % [best["kind"], bd, keep, str(best.get("rockv"))])
		var t0 := Time.get_ticks_msec()
		var k := 0
		var mx := 0.0
		while Time.get_ticks_msec() - t0 < 4000:
			await tree.process_frame
			mx = maxf(mx, absf(float(best.get("rock", 0.0))))
			var el := Time.get_ticks_msec() - t0
			if el > k * 250:
				var g: float = city.streamer.height_at(body.global_position.x, body.global_position.z)
				print("SHOVE t=%.2f y over the road %.2f  up %s rock %.3f" % [el / 1000.0, body.global_position.y - g, str(body.global_basis.y.snapped(Vector3.ONE * 0.01)), float(best.get("rock", 0.0))])
				if k % 2 == 0 and k < 12:
					get_viewport().get_texture().get_image().save_jpg("res://../build/test_logs/shove_%d.jpg" % (k / 4), 0.8)
				k += 1
		print("SHOVE most rock %.1f deg; rockv %s far %s vis %s kids %d" % [rad_to_deg(mx), str(best.get("rockv")), str(best.get("far")), str(best.get("vis")), body.get_child_count()])
		tree.quit()
		return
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
	for arg in OS.get_cmdline_user_args():             # (--nearlist=x,z,r: every MultiMesh instance and mesh within r of x,z)
		if arg.begins_with("--nearlist="):
			var q := arg.get_slice("=", 1).split(",")
			var c := Vector2(float(q[0]), float(q[1]))
			var r := float(q[2])
			for mm in get_tree().root.find_children("*", "MultiMeshInstance3D", true, false):
				var m: MultiMesh = (mm as MultiMeshInstance3D).multimesh
				if m == null or m.mesh == null:
					continue
				for i in m.instance_count:
					var o: Vector3 = (mm as Node3D).global_transform * m.get_instance_transform(i).origin
					if Vector2(o.x, o.z).distance_to(c) < r:
						print("NEAR mm %s [%s] %d at %.1f,%.1f,%.1f size %s %s" % [mm.get_path(), m.mesh.resource_name, i, o.x, o.y, o.z, m.mesh.get_aabb().size, m.mesh.resource_path])
			for mi in city.streamer.find_children("*", "MeshInstance3D", true, false):
				var o2: Vector3 = (mi as Node3D).global_position
				if Vector2(o2.x, o2.z).distance_to(c) < r and (mi as MeshInstance3D).get_aabb().size.y > 4.0:
					print("NEAR mesh %s at %.1f,%.1f,%.1f h %.1f" % [mi.get_path(), o2.x, o2.y, o2.z, (mi as MeshInstance3D).get_aabb().size.y])
	tree.quit()
