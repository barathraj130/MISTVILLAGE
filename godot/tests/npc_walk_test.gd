extends SceneTree
## NPC walks (stage A7), measured: every crowd and story person of the crowd's rig walked forward at a walker's pace
## (1.3 m/s) with the AnimationPlayer driven as the city drives it, twice: their own Walk clip on the stride the city
## assumed for them (crowd.gd STRIDE, city_walkers' 1.25, actor.gd's), and the foot-path Walk from npc_loco.gd on the
## stride it gives. Each drawn frame: the planted foot's slide over the ground (the stillest of heel, ball and toe tip
## while within 2.5 cm of where it rests standing), and how far the lowest foot is from the ground (float + / sink -).
## One line each: "NPCWALK {json}".
##   godot --headless --path godot --script tests/npc_walk_test.gd

const NpcLoco := preload("res://scripts/people/npc_loco.gd")
const CrowdClips := preload("res://scripts/city/crowd_clips.gd")
const PACE := 1.3
const OLD_STRIDE := {"crowd_m3": 1.0, "crowd_w1": 0.85, "crowd_w2": 0.85, "crowd_w3": 0.85, "crowd_w6": 0.85,
	"story_amma": 0.85, "story_raghavan": 1.0}
const TOE := 0.077


func _initialize() -> void:
	var models: Array = []
	for f in DirAccess.get_files_at("res://assets/people/"):
		if f.ends_with(".glb") and (f.begins_with("crowd_m") or f.begins_with("crowd_w") or f.begins_with("story_")) \
				and not "clips" in f and not "_morning" in f and not "_loco" in f:
			models.append(f.get_basename())
	models.sort()
	var tot := {}
	for m in models:
		for c in ["Walk", "crowd/WalkPhone", "crowd/WalkCarry"]:
			if c != "Walk" and not m.begins_with("crowd_"):
				continue
			for mode in ["old", "new"]:
				var r := _walk(m, mode, c)
				if r.is_empty():
					continue
				r["model"] = m
				r["mode"] = mode
				r["clip"] = c
				print("NPCWALK " + JSON.stringify(r))
				var key: String = mode + " " + c
				if not tot.has(key):
					tot[key] = []
				tot[key].append(r)
	for mode in tot:
		var n: int = tot[mode].size()
		if n == 0:
			continue
		var sl := 0.0
		var fl := 0.0
		var wo := 0.0
		for r in tot[mode]:
			sl += float(r["slide"]) / n
			fl = maxf(fl, absf(float(r["foot_off_cm"])))
			wo = maxf(wo, absf(float(r["slide"])))
		print("NPCWALK_ALL %s: %d people, slide mean %.2f m/s, worst %.2f m/s, foot off the ground worst %.1f cm" % [mode, n, sl, wo, fl])
	quit()


func _walk(model: String, mode: String, want := "Walk") -> Dictionary:
	var n := (load("res://assets/people/%s.glb" % model) as PackedScene).instantiate() as Node3D
	root.add_child(n)
	var aps := n.find_children("*", "AnimationPlayer", true, false)
	var sks := n.find_children("*", "Skeleton3D", true, false)
	if aps.is_empty() or sks.is_empty():
		n.free()
		return {}
	var ap := aps[0] as AnimationPlayer
	var sk := sks[0] as Skeleton3D
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var clip := want
	var stride := float(OLD_STRIDE.get(model, 1.18 if model.begins_with("story_") else 1.25))
	if want != "Walk":                                   # (the crowd's phone and bag walks: crowd_clips.gd, walked
		CrowdClips.add(n, model.substr(6, 1))           #  at city_walkers' 1.25)
		stride = 1.25
	if mode == "new":
		if not NpcLoco.add_for(n, model, false):
			n.free()
			return {}
		clip = NpcLoco.clip(n, want)
		if not clip.begins_with("npc/"):
			n.free()
			return {}
		stride = NpcLoco.stride(n, clip)
	if not ap.has_animation(clip):
		n.free()
		return {}
	ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	var bones := {}
	for b in ["foot_l", "foot_r", "ball_l", "ball_r"]:
		bones[b] = sk.find_bone(b)
	if ap.has_animation("Idle"):                         # (standing: where heel, ball and toe rest)
		_apply(sk, ap.get_animation("Idle"), 0.0)
	var rest := _pts(sk, bones, n)
	var ground := INF
	for k in rest:
		ground = minf(ground, (rest[k] as Vector3).y)
	var anim := ap.get_animation(clip)
	var rate := PACE / stride                            # (cycles a second, as the city sets speed_scale)
	var dt := 1.0 / 60.0
	var prev := {}
	var sum := 0.0
	var fwd := 0.0
	var cnt := 0
	var lo := INF
	var hi := -INF
	for f in 240:
		_apply(sk, anim, fmod(f * dt * rate, anim.length))
		n.position.z += PACE * dt                         # (they face +Z)
		var now := _pts(sk, bones, n)
		if f > 30:
			var low := INF
			for k in now:
				low = minf(low, (now[k] as Vector3).y)
			lo = minf(lo, low - ground)
			hi = maxf(hi, low - ground)
			var best := INF
			var bf := 0.0
			for k in now:
				if prev.has(k) and (now[k] as Vector3).y - (rest[k] as Vector3).y < 0.025:
					var d: Vector3 = (now[k] as Vector3) - (prev[k] as Vector3)
					var v := Vector2(d.x, d.z).length() / dt
					if v < best:
						best = v
						bf = d.z / dt
			if best != INF:
				sum += best
				fwd += bf
				cnt += 1
		prev = now
	n.free()
	return {"stride": snappedf(stride, 0.01), "slide": snappedf(sum / maxf(cnt, 1), 0.01), "slide_fwd": snappedf(fwd / maxf(cnt, 1), 0.01),
		"foot_off_cm": snappedf((lo if absf(lo) > absf(hi) else hi) * 100.0, 0.1), "lowest_cm": snappedf(lo * 100.0, 0.1), "samples": cnt}


## The clip at time t straight onto the skeleton (the tracks sampled as the AnimationPlayer would; in a script run
## the player doesn't apply).
func _apply(sk: Skeleton3D, a: Animation, t: float) -> void:
	for i in a.get_track_count():
		var b := sk.find_bone(String(a.track_get_path(i)).get_slice(":", 1))
		if b < 0:
			continue
		match a.track_get_type(i):
			Animation.TYPE_ROTATION_3D:
				sk.set_bone_pose_rotation(b, a.rotation_track_interpolate(i, t))
			Animation.TYPE_POSITION_3D:
				sk.set_bone_pose_position(b, a.position_track_interpolate(i, t))


## A bone's pose in the skeleton's space, from the local poses up its parents (the skeleton's own global poses wait for
## its process, which a script run doesn't give it).
func _gpose(sk: Skeleton3D, b: int) -> Transform3D:
	var t := Transform3D()
	while b >= 0:
		t = Transform3D(Basis(sk.get_bone_pose_rotation(b)).scaled(sk.get_bone_pose_scale(b)), sk.get_bone_pose_position(b)) * t
		b = sk.get_bone_parent(b)
	return t


func _pts(sk: Skeleton3D, bones: Dictionary, n: Node3D) -> Dictionary:
	var out := {}
	var xf := Transform3D()                              # (the skeleton's place, from the nodes' own transforms: in a
	var node: Node = sk                                  #  script run there are no global transforms)
	while node != null and node != n.get_parent():
		if node is Node3D:
			xf = (node as Node3D).transform * xf
		node = node.get_parent()
	for b in bones:
		if bones[b] < 0:
			continue
		var g := xf * _gpose(sk, bones[b])
		out[b] = g.origin
		if b.begins_with("ball"):
			out["tip" + b.substr(4)] = g * Vector3(0.0, TOE, 0.0)
	return out
