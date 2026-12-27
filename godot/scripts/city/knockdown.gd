extends CharacterBody3D
## Someone on the street struck by a car falls as a body falls (the user, 2026-12-27: "their falling down after
## accident should be more realistic"). The still figure that was hit (a MultiMesh person, city_bystanders.gd) is
## swapped for one of the crowd people, a man for a man, a woman for a woman (the ones city_living.gd brings to life
## near him), standing where the figure stood. ragdoll.gd lets the body go limp under physics with the car's push:
## the legs taken out, thrown along the hit, rolling to rest. A few seconds down, then up again by the get-up clip
## from the pose it lies in (on the back GetUp, on the front GetUpF: pose_fade.gd fades into it), a hand to the
## head, standing there shaken. When he's gone off (past FAR), the figure is put back where the person stood up.

const Ragdoll := preload("res://scripts/ragdoll.gd")
const PoseFade := preload("res://scripts/pose_fade.gd")
const CrowdClips := preload("res://scripts/city/crowd_clips.gd")
const MEN := ["crowd_m1", "crowd_m2", "crowd_m3", "crowd_m4", "crowd_m5", "crowd_m6"]
const WOMEN := ["crowd_w1", "crowd_w2", "crowd_w3", "crowd_w4", "crowd_w5", "crowd_w6"]
const DOWN := 3.5                          # seconds lying still before getting up
const FAR := 60.0                          # put back as a figure once the car is this far

var model: Node3D
var _ap: AnimationPlayer
var _rd: Node
var _fade: Node
var _state := "fall"                       # fall, down, getting_up, standing
var _t := 0.0
var _back: Callable                        # called with the standing transform when it's put back
var _watch: Node3D                         # what he's in (the car): how far it has gone


## A body where xf is (a standing figure's place and turn), thrown by push (m/s), moving with vel at the hit.
static func make(parent: Node, sex: String, xf: Transform3D, push: Vector3, vel: Vector3, watch: Node3D, back: Callable) -> Node:
	var list: Array = WOMEN if sex == "w" else MEN
	var seed := absi(int(xf.origin.x * 7.0 + xf.origin.z * 13.0))
	var path := "res://assets/people/%s.glb" % list[seed % list.size()]
	if not ResourceLoader.exists(path):
		return null
	var me: CharacterBody3D = load("res://scripts/city/knockdown.gd").new()
	me.name = "Knocked"
	me.collision_layer = 0
	me.collision_mask = 0
	parent.add_child(me)
	var flat := Vector3(xf.basis.z.x, 0.0, xf.basis.z.z)
	me.global_position = xf.origin
	me.model = (load(path) as PackedScene).instantiate() as Node3D
	me.add_child(me.model)
	if flat.length() > 0.01:
		me.model.global_rotation = Vector3(0.0, atan2(flat.x, flat.z), 0.0)
	me.velocity = vel
	me._back = back
	me._watch = watch
	me._start(sex, push)
	return me


func _start(sex: String, push: Vector3) -> void:
	var aps := model.find_children("*", "AnimationPlayer", true, false)
	var sks := model.find_children("*", "Skeleton3D", true, false)
	if aps.is_empty() or sks.is_empty():
		queue_free()
		return
	_ap = aps[0]
	CrowdClips.add(model, sex)
	_ap.play("Idle")
	var sk: Skeleton3D = sks[0]
	_fade = PoseFade.attach(sk, _ap, null)
	_rd = Ragdoll.attach(self, sk)
	if _rd == null:
		queue_free()
		return
	await get_tree().physics_frame                      # (the standing pose on the bones first: the fall starts from it)
	if is_instance_valid(_rd):
		_rd.go(push)
	if "--knocklog" in OS.get_cmdline_user_args():
		print("KNOCK %s down at %s push %s" % [model.scene_file_path.get_file(), str(global_position.snapped(Vector3.ONE * 0.1)), str(push.snapped(Vector3.ONE * 0.1))])


func _physics_process(dt: float) -> void:
	if _rd == null:
		return
	_t += dt
	match _state:
		"fall":
			if _rd.settled():
				_state = "down"
				_t = 0.0
				if "--knocklog" in OS.get_cmdline_user_args():
					print("KNOCK lying at %s, %s" % [str(_rd.hips().snapped(Vector3.ONE * 0.1)), "face down" if _rd.face_down() else "on the back"])
		"down":
			if _t > DOWN:
				_state = "getting_up"
				_get_up()
		"standing":
			if _t > 1.0:
				_t = 0.0
				if _watch == null or not is_instance_valid(_watch) or _watch.global_position.distance_to(global_position) > FAR:
					if _back.is_valid():
						_back.call(Transform3D(model.global_transform.basis.orthonormalized(), global_position))
					queue_free()


func _get_up() -> void:
	var g := _Gait.new()
	g.ap = _ap
	add_child(g)
	await _rd.up(_fade, _ap, g)
	g.queue_free()
	_ap.play("Idle", 0.4)
	_state = "standing"
	_t = 0.0
	if "--knocklog" in OS.get_cmdline_user_args():
		print("KNOCK up again at %s" % str(global_position.snapped(Vector3.ONE * 0.1)))


## What ragdoll.gd's up() asks of a gait: the get-up clip played, then nothing more to hand back to.
class _Gait:
	extends Node
	var ap: AnimationPlayer

	func release(clip: String) -> void:
		if ap.has_animation(clip):
			ap.get_animation(clip).loop_mode = Animation.LOOP_NONE
			ap.play(clip, 0.0)

	func resume() -> void:
		pass
