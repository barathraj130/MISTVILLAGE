extends SkeletonModifier3D
## After the leg IK (foot_ik.gd's TwoBoneIK3D): each foot turned back to the way the clip laid it (in the skeleton's
## space), as much as the IK has the leg. The IK places the ankle and turns the thigh and shin to reach it; the foot,
## hanging from the shin, turned with them, so a foot lifted out of the ground could still put its toes into it, and a
## held foot rolled as the knee moved. foot_ik.gd keeps `want` (the clip's foot, before the IK) and `weight`.

var want := {}                       # bone index → the clip's global basis of that foot (skeleton space)
var weight := 0.0


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or weight <= 0.001:
		return
	for b in want:
		var now := sk.get_bone_global_pose(b)
		var q_now := now.basis.get_rotation_quaternion()
		var q_want := (want[b] as Basis).get_rotation_quaternion()
		var sc := now.basis.get_scale()
		var q := q_now.slerp(q_want, weight)
		sk.set_bone_global_pose(b, Transform3D(Basis(q).scaled(sc), now.origin))
