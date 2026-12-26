extends Node
## Does he walk, or slide in a pose? (the user, 2026-12-26: "he moves like camera, not walking".) In the story, whenever
## he's on foot and his own: walked by the real input, his feet's swing about his hips measured against the ground he
## covers, and who has his body then. (--walkprobe[=seconds] with --story; "WALKPROBE ...")
var city: Node
var _t := 0.0
var _phase := 0.0
var _way := 0
var _last := Vector3.INF
var _far := 0.0
var _lo := {}
var _hi := {}
var _stage := ""
var _wait := 0.0
var _slid := 0
var _n := 0
var secs := 60.0


func _physics_process(dt: float) -> void:
	_t += dt
	if _t > secs:
		print("WALKPROBE done: %d of %d walks slid" % [_slid, _n])
		get_tree().quit()
		return
	var w = city.walker
	if w == null or not w.active or w.gait == null or w.model == null or city.story == null:
		_phase = 0.0
		_far = 0.0
		if w and not w.active:
			w.auto_input = Vector2.INF
		return
	_phase += dt
	var sk: Skeleton3D = w.model.find_children("*", "Skeleton3D", true, false)[0]
	if _phase < 0.4:
		_lo = {}
		_hi = {}
		_far = 0.0
		_last = w.global_position
		w.auto_input = Vector2(0, -1)
		return
	_far += Vector2(w.global_position.x - _last.x, w.global_position.z - _last.z).length()
	_last = w.global_position
	var hip := sk.get_bone_global_pose(sk.find_bone("pelvis")).origin
	for b in ["foot_l", "foot_r"]:
		var o := sk.get_bone_global_pose(sk.find_bone(b)).origin - hip
		var v := Vector2(o.x, o.z).length() * (1.0 if o.z > 0.0 else -1.0)
		_lo[b] = minf(_lo.get(b, INF), v)
		_hi[b] = maxf(_hi.get(b, -INF), v)
	if _phase > 1.2 and _way < 3 and DisplayServer.get_name() != "headless" and not get_meta("s%d" % _way, false):
		set_meta("s%d" % _way, true)
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("WALKSHOTS") + "_%d.jpg" % _way, 0.88)
	if _phase > 1.8:
		var swing: float = maxf(_hi["foot_l"] - _lo["foot_l"], _hi["foot_r"] - _lo["foot_r"])
		var g = w.gait
		if _far > 0.5:
			_n += 1
			var bad := swing < 0.2
			if bad:
				_slid += 1
				var kids := []
				for c in sk.get_children():
					kids.append("%s(%s%s)" % [c.name, c.get_class(), "" if not c is SkeletonModifier3D else " active=" + str((c as SkeletonModifier3D).active) + " infl=" + str((c as SkeletonModifier3D).influence)])
				var aps := []
				for ap in w.model.find_children("*", "AnimationPlayer", true, false):
					aps.append("%s:'%s' playing=%s active=%s" % [ap.get_path(), ap.current_animation, ap.is_playing(), ap.active])
				for at in w.model.find_children("*", "AnimationTree", true, false):
					aps.append("TREE %s active=%s player=%s" % [at.get_path(), at.active, at.anim_player])
				print("WALKPROBE skeleton %s kids %s" % [sk.get_path(), str(kids)])
				print("WALKPROBE players %s" % str(aps))
			print("WALKPROBE %s step %d %s: %.2f m, feet swing %.2f m, tree %s held %s acting %s scripted %s clip '%s' machine %s move %.2f fps %d cam %s" % [
				"SLID" if bad else "ok", city.story.step, str(city.story.cur.get("do", "")), _far, swing, g.tree.active, g.held, g.acting,
				w.scripted, g.ap.current_animation, g.machine, g._move_w, Engine.get_frames_per_second(), str(w.get("third_person"))])
		_way += 1
		w.rotation.y += 2.2
		_phase = 0.0
