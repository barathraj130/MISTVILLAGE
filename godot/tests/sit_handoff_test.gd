extends SceneTree
## The hand-over between a clip that sits (crowd/SitDown) and the seated clip, and from seated into crowd/StandUp, on a
## woman and a man of the crowd and on Karthik: played at fixed 1/60 s steps, the node moved as sit_person.gd moves it, the hips
## measured each step against where they were when it began (they should stay put: the person is sitting, not moving
## across the seat). "jump": the node jumped SIT_BACK at the start of the crossfade (as before: 42 cm, the legs shot
## out); "slide": moved evenly across it (sit_person.gd _slide: ~3 cm, one step's lag of the blend behind the node).
##   godot --headless --path godot --script tests/sit_handoff_test.gd

const CrowdClips := preload("res://scripts/city/crowd_clips.gd")
const SitPerson := preload("res://scripts/people/sit_person.gd")
const DT := 1.0 / 60.0


func _initialize() -> void:
	_all.call_deferred()


func _all() -> void:                                      # (in a running tree: the player poses the skeleton only there)
	for who in [["crowd_w1", "w"], ["crowd_m1", "m"], ["story_karthik", "m"]]:   # (Karthik: player.gd sit_down_at)
		for way in ["jump", "slide"]:
			var a: float = await _run(who, way, true)
			var b: float = await _run(who, way, false)
			print("HANDOFF %s %s: the hips at most %.1f cm from where they were, sitting; %.1f cm, getting up" % [who[0], way, a * 100.0, b * 100.0])
	quit()


func _hips(n: Node3D, sk: Skeleton3D, p: int) -> Vector3:
	sk.force_update_all_bone_transforms()
	return n.transform * (sk.transform * sk.get_bone_global_pose(p).origin)


func _run(who: Array, way: String, sitting: bool) -> float:
	var n := (load("res://assets/people/%s.glb" % who[0]) as PackedScene).instantiate() as Node3D
	root.add_child(n)
	CrowdClips.add(n, who[1], true)                       # (same_rig: no AnimLod, the player driven here)
	var ap := n.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var sk := n.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var p := sk.find_bone("pelvis")
	var first := "crowd/SitDown" if sitting else "Sit"
	var second := "Sit" if sitting else "crowd/StandUp"
	for c in [first, second]:
		ap.get_animation(c).loop_mode = Animation.LOOP_NONE if c.begins_with("crowd/") else Animation.LOOP_LINEAR
	ap.play(first)
	ap.advance(ap.get_animation(first).length - 0.01 if sitting else 0.5)
	await process_frame
	var back := Vector3(0, 0, -1) * SitPerson.SIT_BACK   # (the node faces +Z: the seat is behind)
	var move := back if sitting else -back
	var start := n.position
	var prev := _hips(n, sk, p)
	ap.play(second, SitPerson.HANDOFF)
	var most := 0.0
	var t := 0.0
	for k in int(ceil(SitPerson.HANDOFF / DT)):           # (the crossfade only: after it StandUp lifts her, as it should)
		t += DT
		if way == "jump":
			n.position = start + move
		else:
			n.position = start + move * minf(t / SitPerson.HANDOFF, 1.0)
		ap.advance(DT)
		await process_frame
		var h := _hips(n, sk, p)
		most = maxf(most, h.distance_to(prev))          # (from where they were when it began)
	n.free()
	return most
