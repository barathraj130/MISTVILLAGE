extends Node
## (testing) people_size_probe: added by --peoplesizes; 20 s in, every visible person (a model with a Skeleton3D)
## within 40 m of Karthik's vehicle or him: its node path, its global scale and its height in the world.
func _ready() -> void:
	await get_tree().create_timer(35.0).timeout
	var c = get_parent()
	var me: Vector3 = c.walker.global_position if c.walker else c.car.global_position
	var seen := {}
	for sk in get_tree().root.find_children("*", "Skeleton3D", true, false):
		var top: Node3D = sk.get_parent() as Node3D
		if top == null or not top.is_visible_in_tree() or seen.has(top):
			continue
		seen[top] = true
		var d := top.global_position.distance_to(me)
		if d > 80.0:
			continue
		var lo := INF
		var hi := -INF
		for mi in sk.find_children("*", "MeshInstance3D", true, false):
			var a: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
			lo = minf(lo, a.position.y)
			hi = maxf(hi, a.end.y)
		var blo := INF
		var bhi := -INF
		for bi in sk.get_bone_count():
			var y: float = (sk.global_transform * sk.get_bone_global_pose(bi)).origin.y
			blo = minf(blo, y)
			bhi = maxf(bhi, y)
		var ap := top.find_children("*", "AnimationPlayer", true, false)
		var an: String = (ap[0] as AnimationPlayer).current_animation if not ap.is_empty() else "-"
		print("PSIZE bones %.2f m tall, playing %s" % [bhi - blo, an])
		print("PSIZE %5.1f m  h %.2f  scale %s  %s" % [d, hi - lo, str(top.global_basis.get_scale().snapped(Vector3.ONE * 0.01)), str(sk.get_path()).right(90)])
	get_tree().quit()
