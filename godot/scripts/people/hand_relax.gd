extends RefCounted
## The story cast's hands, corrected without rebuilding them: their own clips (story_<key>.glb, built 13 November)
## curled the fingers on top of the rest pose's bend, each joint's side guessed from a point by the palm, so their hands
## hung as claws (the knuckles straight, the other joints bent, the thumb poking out). tools/humans/story_cast.py now
## sets each joint (curl_finger: about the bone's own X); Karthik's clips were re-exported with it
## (story_karthik_loco.glb, with his hand clips). Here every character's everyday clips take their finger turns from
## his HandRelaxed:
## only the fingers' rotation tracks are replaced, the body's motion stays as it is. The clips that hold something
## (SitEat, Ride) keep their own grips. All the cast share the 53-bone game rig, so one hand fits each of them.
##   HandRelax.apply(anim)      once, after the actor's AnimationPlayer is set up

const SRC := "res://assets/people/story_karthik_loco.glb"
const CLIPS := ["Idle", "IdlePocket", "Talk", "Walk", "Run", "Sit", "SitTalk", "Tired"]
const FINGERS := ["thumb", "index", "middle", "ring", "pinky"]

static var _pose := {}                                  # bone name → its relaxed rotation (Quaternion)


static func _relaxed() -> Dictionary:
	if not _pose.is_empty() or not ResourceLoader.exists(SRC):
		return _pose
	var src := (load(SRC) as PackedScene).instantiate()
	var aps := src.find_children("*", "AnimationPlayer", true, false)
	if not aps.is_empty() and (aps[0] as AnimationPlayer).has_animation("HandRelaxed"):
		var a := (aps[0] as AnimationPlayer).get_animation("HandRelaxed")
		for t in a.get_track_count():
			if a.track_get_type(t) != Animation.TYPE_ROTATION_3D or a.track_get_key_count(t) == 0:
				continue
			var bone := String(a.track_get_path(t)).get_slice(":", 1)
			if _is_finger(bone):
				_pose[bone] = a.track_get_key_value(t, 0)
	src.free()
	return _pose


static func _is_finger(bone: String) -> bool:
	for f in FINGERS:
		if bone.begins_with(f + "_0"):
			return true
	return false


## Every finger rotation key in the everyday clips set to the relaxed hand. Returns how many tracks were changed.
static func apply(anim: AnimationPlayer) -> int:
	var hand := _relaxed()
	if hand.is_empty() or anim == null:
		return 0
	var n := 0
	for clip in CLIPS:
		if not anim.has_animation(clip):
			continue
		var a := anim.get_animation(clip)
		for t in a.get_track_count():
			if a.track_get_type(t) != Animation.TYPE_ROTATION_3D:
				continue
			var bone := String(a.track_get_path(t)).get_slice(":", 1)
			if not hand.has(bone):
				continue
			for k in a.track_get_key_count(t):
				a.track_set_key_value(t, k, hand[bone])
			n += 1
	return n
