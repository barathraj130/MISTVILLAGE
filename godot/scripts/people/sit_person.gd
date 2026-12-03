extends RefCounted
## A city person (the crowd's rig: crowd_cast.py, story_cast.py) sitting down on a seat and getting up again, as
## Karthik does (player.gd sit_down_at): walked to just in front of the seat, turned round, his back (her back) to
## it, down onto it (crowd/SitDown: the feet stay where they are, the hips go back SIT_BACK onto the seat), then
## seated (crowd/SitWait or another seated clip); and up again (crowd/StandUp), standing where the feet were.
##   await SitPerson.sit_down(person, seat, yaw)    seat: where the hips go; yaw: the way they face seated
##   await SitPerson.stand_up(person)
## The person's node stands at their feet and faces +Z (as the crowd's people are made). Awaitable.

const CrowdClips := preload("res://scripts/city/crowd_clips.gd")
const NpcLoco := preload("res://scripts/people/npc_loco.gd")
const SIT_BACK := 0.42               # (SitDown's hips travel back this far: the feet stand this far in front of the seat)
const WALK := 1.0                    # m/s to the seat
const TURN := 0.7                    # s to turn round in front of it


const HANDOFF := 0.25                # s: the crossfade between the clip that sits and the seated one (and back)


## The node moved to `to` over HANDOFF, evenly: while two clips cross-fade whose hips are SIT_BACK apart in the node's
## frame, the node moving the other way as evenly keeps the hips (and the feet) where they are. (Jumped instead, the
## hips were thrown 0.42 m for the crossfade: the legs shot out.)
static func _slide(person: Node3D, to: Vector3) -> void:
	var tw := person.create_tween()
	tw.tween_property(person, "global_position", to, HANDOFF)
	await tw.finished


static func _ap(person: Node3D) -> AnimationPlayer:
	var aps := person.find_children("*", "AnimationPlayer", true, false)
	return aps[0] as AnimationPlayer if not aps.is_empty() else null


static func _play(ap: AnimationPlayer, clip: String, blend: float, loop: bool) -> void:
	ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	ap.play(clip, blend)


static func _turn_to(person: Node3D, yaw: float, secs: float) -> void:
	var tw := person.create_tween()
	var from := person.rotation.y
	tw.tween_method(func(k: float): person.rotation.y = lerp_angle(from, yaw, k), 0.0, 1.0, secs) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished


static func sit_down(person: Node3D, seat: Vector3, yaw: float, sex := "w", then := "crowd/SitWait") -> void:
	var ap := _ap(person)
	if ap == null:
		return
	CrowdClips.add(person, sex)
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))           # (the way they'll face seated)
	var feet := seat + fwd * SIT_BACK
	feet.y = person.global_position.y
	var d := Vector2(feet.x - person.global_position.x, feet.z - person.global_position.z).length()
	if d > 0.15:                                          # (walked there, facing the way they go)
		var walk := NpcLoco.clip(person, "Walk")
		var stride := NpcLoco.stride(person, walk)
		await _turn_to(person, atan2(feet.x - person.global_position.x, feet.z - person.global_position.z), 0.35)
		if ap.has_animation(walk):
			_play(ap, walk, 0.3, true)
			ap.speed_scale = WALK / stride if stride > 0.0 else 1.0
		var tw := person.create_tween()
		tw.tween_property(person, "global_position", feet, d / WALK)
		await tw.finished
		ap.speed_scale = 1.0
	if ap.has_animation("Idle"):                          # (turned round, the seat behind)
		_play(ap, "Idle", 0.35, true)
	await _turn_to(person, yaw, TURN)
	if ap.has_animation("crowd/SitDown"):
		var a := ap.get_animation("crowd/SitDown")
		_play(ap, "crowd/SitDown", 0.25, false)
		await person.get_tree().create_timer(a.length - 0.05).timeout
	if ap.has_animation(then):                            # (into the seated clip, whose hips are its own place: the node
		_play(ap, then, HANDOFF, true)                    #  slid back the 0.42 m over the crossfade, as the clip's hips
	await _slide(person, Vector3(seat.x, feet.y, seat.z)) #  come forward: with the blend straight, the hips stay still)


static func stand_up(person: Node3D, then := "Idle") -> void:
	var ap := _ap(person)
	if ap == null:
		return
	var y := person.rotation.y
	if ap.has_animation("crowd/StandUp"):                 # (StandUp starts with the hips behind the feet: the node slid
		var a := ap.get_animation("crowd/StandUp")         #  forward to the feet over the crossfade, the hips still)
		_play(ap, "crowd/StandUp", HANDOFF, false)
		await _slide(person, person.global_position + Vector3(sin(y), 0.0, cos(y)) * SIT_BACK)
		await person.get_tree().create_timer(a.length - HANDOFF - 0.05).timeout
	if ap.has_animation(then):
		_play(ap, then, 0.3, true)
