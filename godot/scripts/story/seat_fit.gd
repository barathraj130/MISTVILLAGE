extends SkeletonModifier3D
## Someone on the plastic chair sitting back in it, over their "Sit" clip (made for a stool: bolt upright, the feet
## under the knees): the back leaning to the backrest, the neck bringing the head up again, the shins a little forward
## of the seat's front edge and the toes down to the floor. home_life.gd puts the hips where the chair has them.
## (The user, 2026-12-23: Divya sat on the front edge, her back well off the backrest.)

var back := 0.0                      # the trunk's lean back (rad)
var shin := 0.0                      # the shins forward (rad)
var toe := 0.0                       # the feet pointed down (rad)
var weight := 0.0                    # eased up to 1 as she settles
var on := true


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	weight = move_toward(weight, 1.0 if on else 0.0, get_process_delta_time() * 1.6)
	var w := smoothstep(0.0, 1.0, weight)
	if w <= 0.0:
		return
	_turn(sk, "spine_01", -back * 0.6 * w)               # (skeleton space: +Z ahead, +Y up; + about X bows forward)
	_turn(sk, "spine_03", -back * 0.4 * w)
	_turn(sk, "neck_01", back * 0.8 * w)
	for s in ["l", "r"]:
		_turn(sk, "calf_" + s, -shin * w)
		_turn(sk, "foot_" + s, (shin + toe) * w)


func _turn(sk: Skeleton3D, bone: String, ang: float) -> void:
	var b := sk.find_bone(bone)
	if b < 0:
		return
	var g := sk.get_bone_global_pose(b)
	sk.set_bone_global_pose(b, Transform3D(Basis(Vector3.RIGHT, ang) * g.basis, g.origin))
