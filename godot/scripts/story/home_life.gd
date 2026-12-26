extends Node
## Amma and Divya busy at home (the user, 2026-12-14: "make divya and amma do things at home"; they had stood
## still, staring): while the house is his to walk (the story's "home" steps) and the scene gave them nothing to do,
## each goes from one everyday thing to the next, with what it needs in her hand: Amma at the stove stirs with a
## ladle, wipes the counter, puts things in their place; elsewhere she folds clothes or sweeps; Divya looks at her
## phone, sweeps, folds. The clips are the crowd's (crowd_clips.gd, on their own rig). Talk and cutscenes leave them
## alone: the scene's own pose wins (story.gd removes this when a scene gives an "anim").

const CrowdClips := preload("res://scripts/city/crowd_clips.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")

## who, where → [clip, what's in her hand, seconds at it (min, max)]
const PLAN := {
	"amma_kitchen": [["Stir", "ladle", 14.0, 24.0], ["Wipe", "cloth", 8.0, 14.0], ["Arrange", "", 8.0, 12.0], ["Stir", "ladle", 10.0, 18.0]],
	# (no "Fold": with nothing in her hands it was her arms crossed and twisted — the user, 2026-12-19)
	"amma": [["Sweep", "broom", 10.0, 16.0], ["PhoneLook", "phone", 6.0, 10.0]],
	# (after sweeping she sits down in front of the TV and watches it, and stays: the user, 2026-12-20)
	# (no phone first: she stood with it among the empty chairs, the user 2026-12-26 "check their standing and sitting")
	"divya": [["Sweep", "broom", 10.0, 16.0], ["WatchTV", "", 1.0e9, 1.0e9]],
}
## After dark nobody sweeps the house: she's in front of the TV, seated already when he comes in.
const DIVYA_EVENING := [["WatchTV", "", 1.0e9, 1.0e9]]
var _seated := false                                     # (straight into the chair: the room has only just been cut to)
## Where the TV stands in the home's glb (tools/story_rooms.py: Blender (0, 2.7) at 0.92 m up; glTF/Godot (x, z) =
## (x, -y)), and the hall's chairs turned to it.
const TV_LOCAL := Vector3(0.0, 0.92, -2.7)
const TV_CHAIRS := ["Move_chair_4", "Move_chair_2", "Move_chair_3"]
const SeatFit := preload("res://scripts/story/seat_fit.gd")
const SEAT_LIFT := 0.165                                 # (the plastic chair's seat above where the clip sits her)
const HIPS_BACK := 0.05                                  # her hips this far behind the chair's middle (its own frame)
var _lifted := false

var actor: Node3D
var story: Node
var plan: Array = []
var _i := -1
var _t := 0.0
var _rng := RandomNumberGenerator.new()
var _mark := ""


## For this person at this mark; false if there's nothing for them to do there.
func setup(a: Node3D, st: Node, who: String, mark: String, at_cut := false) -> bool:
	actor = a
	story = st
	plan = PLAN.get(mark, PLAN.get(who, []))
	_mark = mark
	var hour: float = st.fines.sim.minute / 60.0 if st and st.get("fines") else 12.0
	if who == "divya" and (hour >= 18.0 or hour < 5.0):
		plan = DIVYA_EVENING
		_seated = at_cut
	if plan.is_empty() or a.get("model") == null:
		return false
	if not CrowdClips.add(a.model, "w", true):
		return false
	_rng.seed = hash(who + mark)
	_i = _rng.randi() % plan.size() - 1
	if who == "divya":                                   # (her morning in order: the phone, the sweeping, then the TV)
		_i = -1
	_t = 0.0
	return true


func _process(dt: float) -> void:
	if actor == null or not is_instance_valid(actor) or not actor.visible:
		return
	_steam_shot(dt)
	_broom_dust(dt)
	if story == null or str(story.cur.get("do", "")) != "home":      # (a talk, a cutscene: theirs to pose)
		return
	if _tv_phase != "":
		_watch(dt)
		return
	_t -= dt
	if _t > 0.0:
		return
	_i = (_i + 1) % plan.size()
	var p: Array = plan[_i]
	if str(p[0]) == "WatchTV":
		CrowdClips.hold(actor.model, "")
		_watch_start()
		return
	var clip := "crowd/" + str(p[0])
	var ap: AnimationPlayer = actor.get("anim")
	if ap and ap.has_animation(clip):                  # (a chore goes on as long as she's at it: some clips play once)
		ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	actor.play(clip)
	CrowdClips.hold(actor.model, str(p[1]))
	if _mark == "amma_kitchen" and actor.has_method("face"):   # (at the stove and the counter: facing them, not the room)
		var stove := actor.get_tree().current_scene.find_child("Look_kitchen", true, false) as Node3D
		if stove:
			actor.face(stove.global_position)
	_t = _rng.randf_range(float(p[2]), float(p[3]))
	_steam(str(p[0]) == "Stir" and _mark == "amma_kitchen")
	_kitchen_sound(str(p[0]))


## Watching TV: to the nearest of the hall's chairs turned to the TV, round in front of it, down onto it facing the
## screen, and sitting there; the screen on (its light changing as the pictures do) while she watches.
var _tv_phase := ""
var _chair := Vector3.ZERO
var _seat: Node3D                                       # the chair she sits on
var _tv := Vector3.ZERO
var _screen: MeshInstance3D
var _screen_mat: StandardMaterial3D
var _tv_glow: OmniLight3D
var _tv_t := 0.0
var _tv_vp: SubViewport                                  # the programmes (tv_show.gd) and the picture they make
var _tv_pic: MeshInstance3D
var _tv_root: Node3D                                     # the room's glb: the TV's own frame
var _screen_box := AABB()                                # the screen panel, in its mesh's own space


func _watch_start() -> void:
	var scene := actor.get_tree().current_scene
	var best: Node3D = null
	for nm in TV_CHAIRS:
		var c := scene.find_child(nm, true, false) as Node3D
		if c and (best == null or c.global_position.distance_to(actor.global_position) < best.global_position.distance_to(actor.global_position)):
			best = c
	if best == null:
		_tv_phase = ""
		actor.play("Idle")
		return
	_seat = best
	_tv_root = best.get_parent() as Node3D
	_tv = _tv_root.global_transform * TV_LOCAL
	_chair = Vector3(best.global_position.x, actor.global_position.y, best.global_position.z)
	var to_tv := Vector3(_tv.x - _chair.x, 0.0, _tv.z - _chair.z).normalized()
	if _seated:
		_seated = false
		actor.global_position = _chair + to_tv * 0.45
		actor.face(_tv, true)
		_sit_in(actor.get("anim"))
		actor.play("Sit")
		if actor.has_method("pose_now"):
			actor.pose_now()
		if _fit:
			_fit.on = true
		_tv_on(true)
		_tv_phase = "watching"
		print("HOMELIFE seated at the TV at %.2f, %.2f" % [actor.global_position.x, actor.global_position.z])
		return
	actor.walk_to(_chair + to_tv * 0.45, 1.0)           # (round to the chair's front)
	_tv_phase = "going"


func _watch(dt: float) -> void:
	match _tv_phase:
		"going":
			if actor.walking():
				return
			actor.face(_tv)
			_tv_phase = "turning"
			_tv_t = 0.6
		"turning":
			_tv_t -= dt
			if _tv_t > 0.0:
				return
			var ap: AnimationPlayer = actor.get("anim")
			_sit_in(ap)
			if ap and ap.has_animation("crowd/SitDown"):
				ap.get_animation("crowd/SitDown").loop_mode = Animation.LOOP_NONE
				actor.play("crowd/SitDown")
				_tv_t = ap.get_animation("crowd/SitDown").length / maxf(ap.speed_scale, 0.1)
			else:
				_tv_t = 0.0
			_tv_phase = "sitting"
			_tv_on(true)
		"sitting":
			_tv_t -= dt
			if _tv_t > 0.0:
				return
			actor.play("Sit")
			if _fit:
				_fit.on = true
			_tv_phase = "watching"
			print("HOMELIFE watching TV, seated at %.2f, %.2f" % [actor.global_position.x, actor.global_position.z])
			for arg in OS.get_cmdline_user_args():           # (testing) --tvshot=/abs/file.jpg: from the room's wide view
				if arg.begins_with("--tvshot="):
					await actor.get_tree().create_timer(2.0).timeout
					var cam := Camera3D.new()
					actor.get_tree().current_scene.add_child(cam)
					var back := Vector3(actor.global_position.x - _tv.x, 0.0, actor.global_position.z - _tv.z).normalized()
					cam.global_position = actor.global_position + back * 1.1 + Vector3.UP * 1.45   # (behind her, the TV beyond)
					cam.look_at(_tv)
					if "--tvshotside" in OS.get_cmdline_user_args():   # (from her side: how she sits on the chair)
						cam.global_position = actor.global_position + Vector3(-back.z, 0.0, back.x) * 1.5 + Vector3.UP * 0.8
						cam.look_at(actor.global_position + Vector3.UP * 0.6)
					if "--tvshotfront" in OS.get_cmdline_user_args():   # (from in front: centred between the arms?)
						cam.global_position = actor.global_position - back * 1.7 + Vector3.UP * 1.1
						cam.look_at(actor.global_position + Vector3.UP * 0.55)
					_seat_probe()
					cam.make_current()
					await RenderingServer.frame_post_draw
					await RenderingServer.frame_post_draw
					actor.get_viewport().get_texture().get_image().save_jpg(arg.get_slice("=", 1), 0.85)
					print("HOMELIFE tv shot")
					actor.get_tree().quit()
		"watching":
			_tv_flicker(dt)
			_blocking(dt)


## Onto the chair as it stands now (it may have been pushed): facing the way it does, her hips over the back of its
## seat and midway between its arms, the model raised to sit on the plastic and not sunk in it (the actor's own height
## is the floor's), and her back let down against the backrest (seat_fit.gd).
func _sit_in(ap: AnimationPlayer) -> void:
	var seat := _seat if _seat and is_instance_valid(_seat) else null
	var fwd := Vector3(_tv.x - _chair.x, 0.0, _tv.z - _chair.z).normalized()
	if seat:
		_chair = Vector3(seat.global_position.x, actor.global_position.y, seat.global_position.z)
		var cf := -seat.global_basis.z                   # (tools/story_rooms.py chair_poly: the seat opens to its -Z)
		cf.y = 0.0
		if cf.length() > 0.5:
			fwd = cf.normalized()
	actor.face(actor.global_position + fwd * 3.0, true)
	var hips := 0.0                                      # (how far ahead of the actor's middle the clip has the hips)
	var sk := _skeleton()
	if sk and ap and ap.has_animation("Sit"):
		var a := ap.get_animation("Sit")
		for t in a.get_track_count():
			if a.track_get_type(t) == Animation.TYPE_POSITION_3D and str(a.track_get_path(t)).ends_with(":pelvis"):
				var b := sk.find_bone("pelvis")
				var up := sk.get_bone_parent(b)
				var at: Vector3 = a.position_track_interpolate(t, 0.0) * sk.motion_scale
				if up >= 0:
					at = sk.get_bone_global_rest(up) * at
				hips = (actor.global_transform.affine_inverse() * (sk.global_transform * at)).z
	actor.global_position = _chair - fwd * (HIPS_BACK + hips)
	(actor.model as Node3D).position.y += SEAT_LIFT
	_lifted = true
	if sk and _fit == null:
		_fit = SeatFit.new()
		_fit.back = 0.34
		_fit.shin = 0.3
		_fit.toe = 0.55
		_fit.on = false                                      # (as she comes down onto it, from _watch)
		sk.add_child(_fit)


var _fit: SkeletonModifier3D


func _skeleton() -> Skeleton3D:
	for n in actor.model.find_children("*", "Skeleton3D", true, false):
		return n
	return null


## (testing) Where her hips are in the chair's own frame, and how the chair stands: its seat, its back, its arms.
func _seat_probe() -> void:
	if _seat == null or not is_instance_valid(_seat):
		return
	var sk := _skeleton()
	var inv := _seat.global_transform.affine_inverse()
	var tri: TriangleMesh = (_seat as MeshInstance3D).mesh.generate_triangle_mesh() if _seat is MeshInstance3D else null
	var low := INF                                       # her skin over the seat, her back before the backrest
	var rear := -INF
	var wide := 0.0
	var toes := INF
	for mi in actor.model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.skin == null or not m.is_visible_in_tree() or m.name.to_lower().contains("hair"):
			continue
		var bk := m.bake_mesh_from_current_skeleton_pose()
		for si in bk.get_surface_count():
			for v in bk.surface_get_arrays(si)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
				var w: Vector3 = m.global_transform * v
				var c: Vector3 = inv * w
				toes = minf(toes, w.y - actor.global_position.y)
				if absf(c.x) < 0.2 and c.z > -0.2 and c.z < 0.16:
					low = minf(low, c.y)
				if absf(c.x) < 0.1 and c.y > 0.1 and c.y < 0.4:
					rear = maxf(rear, c.z)
				if c.y > 0.0 and c.y < 0.25 and c.z > -0.25:
					wide = maxf(wide, absf(c.x))
	if tri:
		var hs := tri.intersect_ray(Vector3(0.02, 0.4, -0.02), Vector3.DOWN)
		var hb := tri.intersect_ray(Vector3(0.0, 0.25, -0.1), Vector3.BACK)
		print("SEATPROBE seat top %s, her lowest there %.3f; backrest %s, her back %.3f; half width %.3f; toes %.3f over the floor" % [
			str(hs.get("position", "?")), low, str(hb.get("position", "?")), rear, wide, toes])
	var box := _seat_box(_seat)
	print("SEATPROBE chair %s at %s yaw %.2f size %s" % [_seat.name, str(_seat.global_position), _seat.global_rotation.y, str(box)])
	var to_tv := (_tv - _seat.global_position) * Vector3(1, 0, 1)
	print("SEATPROBE tv dir %.2f, she faces %.2f" % [atan2(to_tv.x, to_tv.z), actor.global_rotation.y])
	if sk:
		for b in ["pelvis", "spine_03", "head", "thigh_l", "thigh_r", "calf_l", "calf_r", "foot_l", "hand_l", "hand_r"]:
			var i := sk.find_bone(b)
			if i >= 0:
				var g := sk.global_transform * sk.get_bone_global_pose(i).origin
				print("SEATPROBE %s chair-local %s world y over floor %.2f" % [b, str((_seat.global_transform.affine_inverse() * g).snapped(Vector3.ONE * 0.01)), g.y - actor.global_position.y])


func _seat_box(c: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var inv := c.global_transform.affine_inverse()
	var ms := c.find_children("*", "MeshInstance3D", true, false)
	if c is MeshInstance3D:
		ms.append(c)
	for m in ms:
		var bb: AABB = (inv * (m as MeshInstance3D).global_transform) * (m as MeshInstance3D).get_aabb()
		out = bb if first else out.merge(bb)
		first = false
	return out


## Him standing between her and the screen while she watches: she tells him (once in a while, not every second).
## (The user, 2026-12-22: "if i cross if she watches tv make her to tell don't hide".)
const BLOCK_LINES := [["Anna, move! I can't see.", "அண்ணா, மறைக்காத! தெரியல."],
	["Anna, you're not glass. Move.", "அண்ணா, நீ கண்ணாடி இல்ல. நகரு."],
	["Anna! The match!", "அண்ணா! மேட்ச்!"]]
var _block_t := 0.0
var _block_n := 0


func _blocking(dt: float) -> void:
	_block_t -= dt
	var city = story.get("city") if story else null
	if city == null or city.get("walker") == null or _block_t > 0.0:
		return
	if "--tvblock" in OS.get_cmdline_user_args() and _block_n == 0:   # (testing: him walked into her view)
		var mid := actor.global_position.lerp(Vector3(_tv.x, actor.global_position.y, _tv.z), 0.5)
		city.walker.spawn_at(mid + Vector3.UP * 0.2, _tv)
	var me: Vector3 = city.walker.global_position
	var a := Vector2(actor.global_position.x, actor.global_position.z)
	var b := Vector2(_tv.x, _tv.z)
	var p := Vector2(me.x, me.z)
	var ab := b - a
	var k := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.01), 0.0, 1.0)
	if k > 0.12 and k < 0.95 and p.distance_to(a + ab * k) < 0.45:     # (in the line from her eyes to the screen)
		var ln: Array = BLOCK_LINES[_block_n % BLOCK_LINES.size()]
		_block_n += 1
		var ta: bool = str(story.get("lang")) == "ta"
		if city.get("hud") and city.hud.has_method("say"):
			city.hud.say("Divya" if not ta else "திவ்யா", str(ln[1] if ta else ln[0]), 2.5)
		print("HOMELIFE Divya: he's in front of the TV")
		_block_t = 8.0


## The TV's screen lit (the room's "tv_black" panel), and its light on the room in front of it.
func _tv_on(on: bool) -> void:
	if _screen == null:
		for mi in actor.get_tree().current_scene.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			if m.mesh == null:
				continue
			for i in m.mesh.get_surface_count():
				var mat := m.mesh.surface_get_material(i)
				if mat and mat.resource_name == "tv_black":
					_screen = m
					var vs: PackedVector3Array = m.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
					var lo := Vector3.INF
					var hi := -Vector3.INF
					for v in vs:
						lo = lo.min(v)
						hi = hi.max(v)
					_screen_box = AABB(lo, hi - lo)
					_screen_mat = StandardMaterial3D.new()
					_screen_mat.albedo_color = Color(0.05, 0.05, 0.06)
					_screen_mat.emission_enabled = true
					_screen_mat.emission_energy_multiplier = 1.4
					m.set_surface_override_material(i, _screen_mat)
					break
			if _screen:
				break
	if _screen_mat:
		_screen_mat.emission = Color(0.35, 0.45, 0.6) if on else Color.BLACK
	if on and _tv_pic == null and _screen and _screen_box.size != Vector3.ZERO:   # the picture on the screen's face
		#  (the panel's own shape: the face towards the room, +Z in the room's model)
		_tv_vp = preload("res://scripts/story/tv_show.gd").make(actor.get_tree().current_scene)
		_tv_pic = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(_screen_box.size.x * 0.93, _screen_box.size.y * 0.9)
		_tv_pic.mesh = q
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # (it gives light, it isn't lit)
		m.albedo_texture = _tv_vp.get_texture()
		_tv_pic.material_override = m
		_tv_pic.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_screen.add_child(_tv_pic)
		var c := _screen_box.get_center()
		_tv_pic.position = Vector3(c.x, c.y, _screen_box.end.z + 0.004)
	if _tv_pic:
		_tv_pic.visible = on
		if _tv_vp:
			_tv_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if on and _tv_glow == null:
		_tv_glow = OmniLight3D.new()
		_tv_glow.omni_range = 3.0
		_tv_glow.light_energy = 0.35
		_tv_glow.shadow_enabled = false
		actor.get_tree().current_scene.add_child(_tv_glow)
		var to_room := Vector3(_chair.x - _tv.x, 0.0, _chair.z - _tv.z).normalized()
		_tv_glow.global_position = _tv + to_room * 0.4
	if _tv_glow:
		_tv_glow.visible = on


const TV_COLOURS := [Color(0.35, 0.45, 0.6), Color(0.6, 0.45, 0.3), Color(0.3, 0.55, 0.35), Color(0.55, 0.3, 0.35),
	Color(0.5, 0.5, 0.55), Color(0.25, 0.3, 0.55)]


func _tv_flicker(dt: float) -> void:
	_tv_t -= dt
	if _tv_t > 0.0 or _screen_mat == null:
		return
	_tv_t = _rng.randf_range(0.6, 2.5)                  # (a cut to the next shot)
	var c: Color = TV_COLOURS[_rng.randi() % TV_COLOURS.size()] * _rng.randf_range(0.8, 1.2)
	if _tv_vp and _tv_vp.get_child_count() > 0:          # (the light the programme on now gives)
		c = (_tv_vp.get_child(0) as Node).call("glow") * _rng.randf_range(0.85, 1.15)
	_screen_mat.emission = c
	if _tv_glow:
		_tv_glow.light_color = c.lightened(0.3)
		_tv_glow.light_energy = _rng.randf_range(0.25, 0.45)


## A little dust off the floor where the broom goes, while she sweeps.
var _dust_t := 0.0


func _broom_dust(dt: float) -> void:
	if _i < 0 or str(plan[_i][0]) != "Sweep" or str(story.cur.get("do", "")) != "home":
		return
	_dust_t -= dt
	if _dust_t <= 0.0:
		_dust_t = _rng.randf_range(0.9, 1.5)
		var xf := actor.global_transform
		preload("res://scripts/fx/vfx.gd").spawn(actor, "dust", xf.origin + xf.basis.z * 0.55 + Vector3(0, 0.05, 0), Vector3.UP, 0.35)


## What her cooking sounds like, from the stove (assets/sfx): the gas lit the first time she stirs, then now and
## then the pressure cooker's whistle; the mixie, sometimes, when she sets things out.
var _lit := false


func _kitchen_sound(chore: String) -> void:
	if _mark != "amma_kitchen":
		return
	var stove := actor.get_tree().current_scene.find_child("Look_kitchen", true, false) as Node3D
	var at: Vector3 = stove.global_position if stove else actor.global_position + Vector3.UP
	if chore == "Stir" and not _lit:
		_lit = true
		Sfx.play(actor, "stove_click", at, -12.0)
	elif chore == "Stir" and _rng.randf() < 0.3:
		Sfx.play(actor, "cooker_whistle", at, -14.0, 0.03)
	elif chore == "Stir":                                   # (the ladle in the pot, a lid on or off)
		Sfx.play(actor, "ladle" if _rng.randf() < 0.6 else "pot_lid", at, -16.0, 0.05)
	elif chore == "Arrange" and _rng.randf() < 0.3:
		Sfx.play(actor, "mixie", at, -18.0, 0.02)
	elif chore == "Arrange" and _rng.randf() < 0.5:         # (steel vessels put away)
		Sfx.play(actor, "steel_clatter", at, -16.0, 0.06)
	elif chore == "Wipe" and _rng.randf() < 0.6:            # (the tap run a moment to rinse the cloth)
		_tap(at, 2.5)


## The kitchen tap run for `secs` (a recorded loop, assets/sfx/tap), faded off.
func _tap(at: Vector3, secs: float) -> void:
	var s := Sfx.looped("tap")
	if s == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.volume_db = -18.0
	p.unit_size = 3.0
	actor.get_tree().current_scene.add_child(p)
	p.global_position = at
	p.play(_rng.randf() * 8.0)
	var tw := p.create_tween()
	tw.tween_interval(secs)
	tw.tween_property(p, "volume_db", -60.0, 0.4)
	tw.tween_callback(p.queue_free)


## Steam off the pot while she cooks (the effects list, 2026-12-15): a soft plume rising off the stove (the room's
## Look_kitchen point, the stove top), only while she stirs, fading when she turns to something else.
var _plume: CPUParticles3D


func _steam(on: bool) -> void:
	if _plume == null and on:
		var stove := actor.get_tree().current_scene.find_child("Look_kitchen", true, false) as Node3D
		if stove == null:
			return
		var Vfx := preload("res://scripts/fx/vfx.gd")
		_plume = CPUParticles3D.new()
		_plume.amount = 18
		_plume.lifetime = 2.6
		_plume.direction = Vector3.UP
		_plume.spread = 10.0
		_plume.initial_velocity_min = 0.18
		_plume.initial_velocity_max = 0.32
		_plume.gravity = Vector3(0.02, 0.1, 0)
		_plume.damping_min = 0.05
		_plume.damping_max = 0.1
		_plume.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		_plume.emission_sphere_radius = 0.06
		_plume.mesh = Vfx.quad(0.2, Color(1, 1, 1, 0.38))
		var c := Curve.new()
		c.add_point(Vector2(0, 0.5))
		c.add_point(Vector2(1, 3.0))
		_plume.scale_amount_curve = c
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 0))
		g.add_point(0.15, Color(1, 1, 1, 1))
		g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0))
		_plume.color_ramp = g
		stove.add_child(_plume)
		_plume.position = Vector3(0, 0.05, 0)
	if _plume:
		_plume.emitting = on


## Done: nothing in her hands any more (the scene takes her over).
func stop() -> void:
	if _plume and is_instance_valid(_plume):
		_plume.queue_free()
	if _tv_phase != "":                                  # (the TV off when the scene takes her)
		_tv_on(false)
	if _tv_glow and is_instance_valid(_tv_glow):
		_tv_glow.queue_free()
	if _tv_pic and is_instance_valid(_tv_pic):
		_tv_pic.queue_free()
	if _tv_vp and is_instance_valid(_tv_vp):
		_tv_vp.queue_free()
	if actor and is_instance_valid(actor) and actor.get("model"):
		CrowdClips.hold(actor.model, "")
		if _lifted:
			(actor.model as Node3D).position.y -= SEAT_LIFT
			_lifted = false
		if _fit and is_instance_valid(_fit):
			_fit.queue_free()
	if get_parent():
		get_parent().remove_child(self)                  # (its name free at once for the next)
	queue_free()


## (testing) --steamshot=/abs/file.jpg: a picture of her at the pot, 3 s into the steam, then quit.
var _shot_t := 0.0


func _steam_shot(dt: float) -> void:
	if _plume == null or not _plume.emitting:
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--steamshot="):
			_shot_t += dt
			if _shot_t > 3.0:
				_shot_t = -1000.0
				var cam := Camera3D.new()
				actor.get_tree().current_scene.add_child(cam)
				var ck := actor.get_tree().current_scene.find_child("Cam_kitchen", true, false) as Node3D
				cam.global_position = ck.global_position if ck else _plume.global_position + Vector3(1.2, 0.6, 1.2)
				cam.look_at(_plume.global_position + Vector3.UP * 0.3)
				cam.make_current()
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				actor.get_viewport().get_texture().get_image().save_jpg(a.get_slice("=", 1), 0.85)
				print("HOMELIFE steam shot")
				actor.get_tree().quit()
