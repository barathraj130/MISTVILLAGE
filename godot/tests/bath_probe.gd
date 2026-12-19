extends SceneTree
## (testing) Can Karthik walk from the hall into the bathroom at home? Builds the room's walls as story.gd does
## (a trimesh per mesh) and sweeps his capsule from the hall to the bathroom mark, naming what stops it.

func _init() -> void:
	var room := (load("res://assets/interiors/room_home.glb") as PackedScene).instantiate() as Node3D
	root.add_child(room)
	var body := StaticBody3D.new()
	room.add_child(body)
	for mi in room.find_children("*", "MeshInstance3D", true, false):
		var cs := CollisionShape3D.new()
		cs.shape = (mi as MeshInstance3D).mesh.create_trimesh_shape()
		cs.transform = room.global_transform.affine_inverse() * (mi as MeshInstance3D).global_transform
		cs.name = "W_" + str(mi.name)
		body.add_child(cs)
	await physics_frame
	await physics_frame
	var bath := room.find_child("Mark_bathroom", true, false) as Node3D
	print("BATHPROBE mark ", bath.global_position if bath else "none")
	var space := root.get_world_3d().direct_space_state
	var cap := CapsuleShape3D.new()
	cap.radius = float(OS.get_environment("R")) if OS.get_environment("R") != "" else 0.3
	cap.height = 1.75
	for dy in [0.0, 0.2, -0.2]:
		var from := Vector3(-2.8, 0.95, 0.45 + dy)
		var to := Vector3(-4.75, 0.95, 0.45 + dy)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = cap
		q.transform = Transform3D(Basis(), from)
		q.motion = to - from
		var r := space.cast_motion(q)
		var stop := from + (to - from) * r[0]
		q.transform = Transform3D(Basis(), from + (to - from) * minf(r[1], 1.0))
		var hits := space.intersect_shape(q, 8)
		var names := []
		for h in hits:
			names.append(str(body.shape_owner_get_owner(body.shape_find_owner(h["shape"])).name))
		print("BATHPROBE z+%.1f free %.2f stop at x=%.2f hits %s" % [dy, r[0], stop.x, names])
	for zz in [0.1, 0.25, 0.45, 0.65, 0.8]:
		for hh in [0.05, 0.3, 1.0, 1.7]:
			var rq := PhysicsRayQueryParameters3D.create(Vector3(-2.8, hh, zz), Vector3(-4.75, hh, zz))
			var hit := space.intersect_ray(rq)
			print("BATHRAY z=%.2f h=%.2f %s" % [zz, hh, ("hit x=%.3f n=%s" % [hit["position"].x, hit["normal"]]) if not hit.is_empty() else "clear"])
	quit()
