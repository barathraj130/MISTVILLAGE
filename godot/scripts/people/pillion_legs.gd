extends SkeletonModifier3D
## Someone on the back seat of a two-wheeler, sitting (the cast's Sit clip): the knees apart, either side of the rider
## in front, not through his back. Each thigh turned out about the vertical, after the clip has posed it.
## (The user, 2026-12-26: "place the sales manager in back seat to guide him", the test ride.)

var spread := deg_to_rad(24.0)


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for side in [["thigh_l", 1.0], ["thigh_r", -1.0]]:
		var b := sk.find_bone(str(side[0]))
		if b < 0:
			continue
		var g := sk.get_bone_global_pose(b)
		g.basis = Basis(Vector3.UP, spread * float(side[1])) * g.basis
		sk.set_bone_global_pose(b, g)
