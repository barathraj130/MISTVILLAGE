extends Node
## Falling as a body falls (stage A5, docs/HUMANS_AUDIT_2026-11-27.md): a hard knock lets his skeleton go limp under
## physics (Jolt) instead of tipping the whole model over stiff as a plank (player.gd's old pendulum, still there for a
## model without these bones). Walking and running stay animation-driven; only a fall is physics.
##   the body   twelve physical bones: pelvis, chest (spine_02), head, upper arms, forearms, thighs, shins; capsules
##              the size of each part, about 65 kg in all; joints as a person's go: cone joints at the hips, shoulders,
##              neck and waist (limited swing and twist), hinges at the knees and elbows (bend one way only); damped so
##              he doesn't bounce or flail. The bones between (spine_01/03, clavicles, neck, hands, feet) follow theirs.
##   a fall     go(push): his capsule set aside (the ragdoll collides with the world, not with him), the simulation
##              started from the pose he's in, the push given to the chest and pelvis. settled() once he's still.
##   getting up up(): the pose he came to rest in kept, his body moved under where his hips lie and turned the way he
##              lies, the physics stopped; then the get-up clip (on his back GetUp, on his front GetUpF) plays from
##              that pose (pose_fade.gd fades from it), and the tree has him again.
## It's in the game for Karthik (player.gd knock, hard): a car's hit, a shove in a fight, a fall from a height.

var p: CharacterBody3D
var sk: Skeleton3D
var sim: PhysicalBoneSimulator3D
var bones := {}                       # bone name → PhysicalBone3D
var active := false
var still_t := 0.0                    # seconds it has lain still
var _t := 0.0

## bone, its child (where the capsule ends), radius (m), mass (kg), joint, swing / bend limits (degrees)
const PARTS := [
	["pelvis", "spine_01", 0.13, 11.0, "none", 0.0, 0.0],
	["spine_02", "neck_01", 0.14, 16.0, "cone", 30.0, 20.0],
	["head", "", 0.10, 5.0, "cone", 40.0, 35.0],
	["upperarm_l", "lowerarm_l", 0.05, 2.0, "cone", 75.0, 40.0],
	["upperarm_r", "lowerarm_r", 0.05, 2.0, "cone", 75.0, 40.0],
	["lowerarm_l", "hand_l", 0.04, 1.6, "hinge", 140.0, 0.0],
	["lowerarm_r", "hand_r", 0.04, 1.6, "hinge", 140.0, 0.0],
	["thigh_l", "calf_l", 0.08, 7.0, "cone", 50.0, 20.0],
	["thigh_r", "calf_r", 0.08, 7.0, "cone", 50.0, 20.0],
	["calf_l", "foot_l", 0.055, 4.0, "hinge", 140.0, 0.0],
	["calf_r", "foot_r", 0.055, 4.0, "hinge", 140.0, 0.0],
]


static func attach(player: CharacterBody3D, skel: Skeleton3D) -> Node:
	for part in PARTS:
		if skel.find_bone(part[0]) < 0:
			return null
	var r: Node = load("res://scripts/ragdoll.gd").new()
	r.name = "Ragdoll"
	r.p = player
	r.sk = skel
	player.add_child(r)
	r._build()
	return r


func _build() -> void:
	sim = PhysicalBoneSimulator3D.new()
	sim.name = "Ragdoll"
	sk.add_child(sim)
	for part in PARTS:
		var b := sk.find_bone(part[0])
		var rest := sk.get_bone_global_rest(b)
		var tip: Vector3
		if part[1] != "":
			tip = sk.get_bone_global_rest(sk.find_bone(part[1])).origin
		else:
			tip = rest.origin + rest.basis.y.normalized() * 0.22          # (the head: up to its crown)
		var length := maxf(rest.origin.distance_to(tip), 0.05)
		var pb := PhysicalBone3D.new()
		pb.name = "PB_" + part[0]
		pb.set("bone_name", part[0])
		pb.mass = part[3]
		pb.friction = 0.9
		pb.bounce = 0.0
		pb.linear_damp = 0.6
		pb.angular_damp = 3.0
		pb.can_sleep = true
		pb.collision_layer = 0
		pb.collision_mask = 1                                         # (the world: ground, walls, cars)
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = part[2]
		cap.height = maxf(length + part[2] * 0.6, part[2] * 2.0 + 0.01)
		cs.shape = cap
		pb.add_child(cs)
		# the capsule lies along the bone, centred halfway to the child, in the bone's own frame
		var local_tip := rest.affine_inverse() * tip
		var axis := local_tip.normalized()
		var centre := local_tip * 0.5
		var along := Basis(Quaternion(Vector3.UP, axis)) if axis.cross(Vector3.UP).length() > 1e-4 else Basis()
		var body := Transform3D(along, centre)                         # (the capsule's frame, in the bone's)
		pb.body_offset = body                                         # (Godot's convention: the body in the bone's
		                                                              #  frame; inverted, the capsules sat off the limbs
		                                                              #  and the shins sank 40-50 cm into the floor)
		pb.joint_offset = Transform3D(Basis(), body.affine_inverse() * Vector3.ZERO)   # (the joint at the bone's head)
		match part[4]:
			"cone":
				pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
				pb.set("joint_constraints/swing_span", float(part[5]))
				pb.set("joint_constraints/twist_span", float(part[6]))
				pb.set("joint_constraints/softness", 0.9)
				pb.set("joint_constraints/relaxation", 1.0)
			"hinge":
				pb.joint_type = PhysicalBone3D.JOINT_TYPE_HINGE
				pb.set("joint_constraints/angular_limit_enabled", true)
				pb.set("joint_constraints/angular_limit_upper", 0.0)          # (straight)
				pb.set("joint_constraints/angular_limit_lower", -float(part[5]))   # (bent, one way)
			_:
				pb.joint_type = PhysicalBone3D.JOINT_TYPE_NONE
		sim.add_child(pb)
		bones[part[0]] = pb
	sim.active = false
	sk.skeleton_updated.connect(_cache)


## The pose as drawn (after the simulation): read outside the modifiers, a bone's pose is the animation's again.
var drawn: Array[Transform3D] = []


func _cache() -> void:
	if not active:
		return
	var n := sk.get_bone_count()
	drawn.resize(n)
	for i in n:
		drawn[i] = sk.get_bone_global_pose(i)


func _pose(i: int) -> Transform3D:
	return drawn[i] if i < drawn.size() else sk.get_bone_global_pose(i)


## Limp: the simulation from the pose he's in now, `push` (m/s, the world) given to his chest and hips.
func go(push: Vector3) -> void:
	if active:
		return
	active = true
	drawn.clear()
	still_t = 0.0
	_t = 0.0
	var shape := p.get("_shape") as CollisionShape3D
	if shape:
		shape.disabled = true                                         # (the ragdoll is him now)
	sim.active = true
	sim.physical_bones_start_simulation()
	await get_tree().physics_frame
	var v: Vector3 = p.velocity
	for n in bones:
		var pb: PhysicalBone3D = bones[n]
		pb.linear_velocity = Vector3(v.x, maxf(v.y, 0.0), v.z)
	for n in ["spine_02", "pelvis"]:
		var pb2: PhysicalBone3D = bones[n]
		pb2.apply_central_impulse(push * pb2.mass * (0.8 if n == "spine_02" else 0.4))


## Lying still: the bones' speeds small for half a second.
func _physics_process(delta: float) -> void:
	if not active:
		return
	_t += delta
	var fastest := 0.0
	for n in bones:
		fastest = maxf(fastest, (bones[n] as PhysicalBone3D).linear_velocity.length())
	still_t = still_t + delta if fastest < 0.25 else 0.0


func settled() -> bool:
	return active and (still_t > 0.5 or _t > 6.0)


## Where his hips lie (the world).
func hips() -> Vector3:
	return sk.global_transform * _pose(sk.find_bone("pelvis")).origin


## On his front? (his chest's forward, toward the ground)
func face_down() -> bool:
	var chest := sk.global_transform.basis * _pose(sk.find_bone("spine_02")).basis
	return chest.z.y < 0.0


## Up from where he lies: his body under his hips and turned along him, the pose kept, the physics off; then the
## get-up clip from that pose (the fader), the tree back after. Awaitable.
func up(fader: Node, anim: AnimationPlayer, gait: Node) -> void:
	if not active:
		return
	var down_front := face_down()
	var n := sk.get_bone_count()
	var world: Array[Transform3D] = []
	for i in n:                                                       # (the pose as it lies, in the world)
		world.append(sk.global_transform * _pose(i))
	var hip := hips()
	var head: Vector3 = sk.global_transform * _pose(sk.find_bone("head")).origin
	var along := Vector3(head.x - hip.x, 0.0, head.z - hip.z)          # (feet to head, flat)
	var space := p.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(hip + Vector3.UP * 0.5, hip + Vector3.DOWN * 2.0)
	q.exclude = [p.get_rid()]
	var hit := space.intersect_ray(q)
	var ground := float(hit["position"].y) if not hit.is_empty() else hip.y - 0.12
	sim.physical_bones_stop_simulation()
	sim.active = false
	active = false
	p.global_position = Vector3(hip.x, ground, hip.z)
	var model := p.get("model") as Node3D
	if along.length() > 0.05:                                         # (the get-up clips rise facing the way his
		var yaw := atan2(along.x, along.z) + (0.0 if down_front else PI)   #  head lay from his feet, on his back;
		model.global_rotation = Vector3(0.0, yaw, 0.0)                #  his front: the other way)
		p.set("_model_yaw", yaw)
		p.rotation.y = yaw + PI
	model.position = Vector3.ZERO
	var local: Array[Transform3D] = []                                # (that pose in his new place, bone by bone; the
	var inv := sk.global_transform.affine_inverse()                   #  Root left at its rest: given the turn instead,
	var g_new: Array[Transform3D] = []                                #  the whole body swung as it faded to the clip)
	for i in n:
		g_new.append(sk.get_bone_rest(i) if sk.get_bone_parent(i) < 0 else inv * world[i])
	for i in n:
		var par := sk.get_bone_parent(i)
		local.append(g_new[i] if par < 0 else g_new[par].affine_inverse() * g_new[i])
	var clip := "crowd/GetUpF" if down_front else "crowd/GetUp"
	var shape := p.get("_shape") as CollisionShape3D
	if anim.has_animation(clip):
		gait.release(clip)                                            # (the clip first: then the fade from the pose
	if fader and fader.has_method("fade_from"):                       #  he lay in, not a second one for the clip)
		fader.fade_from(local, 0.45)
	if anim.has_animation(clip):
		await get_tree().create_timer(anim.get_animation(clip).length - 0.05).timeout
	if shape:
		shape.disabled = false
	gait.resume()
