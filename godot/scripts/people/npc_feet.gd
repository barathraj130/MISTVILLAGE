extends SkeletonModifier3D
## A city person's feet on the ground under each one (stage A7): on a kerb, a step, a slope, the foot over the higher
## ground is set on it and the hips come down for the one over the lower, the knee bending to suit (TwoBoneIK3D, the
## foot kept as the clip laid it: foot_align.gd). On flat ground it changes nothing. Only near the camera: anim_lod.gd
## makes it for a person who comes within 20 m and switches it off beyond (and for anyone not on the crowd's rig).
## The ground comes from `ground` (x, y, z) -> height or NAN: the city's ground_near, which looks through vehicles,
## so a foot is never set on a parked car.

const MAX_DROP := 0.25
const STEP := 0.45                   # (a foot's ground is looked for this far above and below the person's)

var ground: Callable
var person: Node3D
var ik: TwoBoneIK3D
var align: Node
var _targets := {}
var _poles := {}
var _bones := {}
var _pelvis := -1
var _g := {"l": 0.0, "r": 0.0}
var _drop := 0.0
var _w := 0.0
var on := true


static func attach(person: Node3D, ground_fn: Callable) -> Node:
	var sks := person.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return null
	var sk := sks[0] as Skeleton3D
	for b in ["pelvis", "thigh_l", "calf_l", "foot_l", "thigh_r", "calf_r", "foot_r"]:
		if sk.find_bone(b) < 0:
			return null
	var me: SkeletonModifier3D = load("res://scripts/people/npc_feet.gd").new()
	me.name = "NpcFeet"
	me.ground = ground_fn
	me.person = person
	sk.add_child(me)
	me._setup(sk, person)
	return me


func _setup(sk: Skeleton3D, person: Node3D) -> void:
	_pelvis = sk.find_bone("pelvis")
	ik = TwoBoneIK3D.new()
	ik.name = "NpcLegIK"
	ik.setting_count = 2
	sk.add_child(ik)
	align = load("res://scripts/foot_align.gd").new()
	align.name = "NpcFootAlign"
	sk.add_child(align)
	for i in 2:
		var s: String = ["l", "r"][i]
		_bones[s] = [sk.find_bone("thigh_" + s), sk.find_bone("calf_" + s), sk.find_bone("foot_" + s)]
		ik.set_root_bone_name(i, "thigh_" + s)
		ik.set_middle_bone_name(i, "calf_" + s)
		ik.set_end_bone_name(i, "foot_" + s)
		var t := Node3D.new()
		t.top_level = true
		person.add_child(t)
		_targets[s] = t
		var pl := Node3D.new()
		pl.top_level = true
		person.add_child(pl)
		_poles[s] = pl
		ik.set_target_node(i, ik.get_path_to(t))
		ik.set_pole_node(i, ik.get_path_to(pl))
	ik.influence = 0.0


func set_on(v: bool) -> void:
	on = v
	if not v:
		_w = 0.0
		_drop = 0.0
		if ik:
			ik.influence = 0.0
		if align:
			align.weight = 0.0


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or not on or not ground.is_valid() or not is_instance_valid(person):
		return
	var xf := sk.global_transform
	var root_y := person.global_position.y
	var feet := {}
	var differ := false
	for s in ["l", "r"]:
		var f: Vector3 = xf * sk.get_bone_global_pose(_bones[s][2]).origin
		feet[s] = f
		var gy = ground.call(f.x, root_y + STEP, f.z)
		var off := 0.0
		if typeof(gy) == TYPE_FLOAT and not is_nan(gy):
			off = clampf(float(gy) - root_y, -STEP, STEP)
		_g[s] = lerpf(float(_g[s]), off, 1.0 - exp(-delta * 15.0))
		differ = differ or absf(float(_g[s])) > 0.015
	_w = move_toward(_w, 1.0 if differ else 0.0, delta * 4.0)
	if _w <= 0.001:
		ik.influence = 0.0
		align.weight = 0.0
		return
	var want := clampf(-minf(float(_g["l"]), float(_g["r"])), 0.0, MAX_DROP) * _w
	_drop = lerpf(_drop, want, 1.0 - exp(-delta * 10.0))
	if _drop > 0.001:                                    # (the hips down, in the pelvis's parent's space)
		var par := sk.get_bone_parent(_pelvis)
		var pb := (xf.basis * (sk.get_bone_global_pose(par).basis if par >= 0 else Basis())).inverse()
		sk.set_bone_pose_position(_pelvis, sk.get_bone_pose_position(_pelvis) + pb * Vector3(0, -_drop, 0))
	var fwd := person.global_basis.z.normalized()
	for s in ["l", "r"]:
		align.want[_bones[s][2]] = sk.get_bone_global_pose(_bones[s][2]).basis
		(_targets[s] as Node3D).global_position = (feet[s] as Vector3) + Vector3(0, float(_g[s]), 0)
		var knee: Vector3 = xf * sk.get_bone_global_pose(_bones[s][1]).origin
		(_poles[s] as Node3D).global_position = knee + fwd * 0.6
	ik.influence = _w
	align.weight = _w
