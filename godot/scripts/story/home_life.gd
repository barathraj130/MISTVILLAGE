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
	"divya": [["PhoneLook", "phone", 12.0, 22.0], ["Sweep", "broom", 8.0, 14.0], ["PhoneLook", "phone", 10.0, 16.0]],
}

var actor: Node3D
var story: Node
var plan: Array = []
var _i := -1
var _t := 0.0
var _rng := RandomNumberGenerator.new()
var _mark := ""


## For this person at this mark; false if there's nothing for them to do there.
func setup(a: Node3D, st: Node, who: String, mark: String) -> bool:
	actor = a
	story = st
	plan = PLAN.get(mark, PLAN.get(who, []))
	_mark = mark
	if plan.is_empty() or a.get("model") == null:
		return false
	if not CrowdClips.add(a.model, "w", true):
		return false
	_rng.seed = hash(who + mark)
	_i = _rng.randi() % plan.size() - 1
	_t = 0.0
	return true


func _process(dt: float) -> void:
	if actor == null or not is_instance_valid(actor) or not actor.visible:
		return
	_steam_shot(dt)
	_broom_dust(dt)
	if story == null or str(story.cur.get("do", "")) != "home":      # (a talk, a cutscene: theirs to pose)
		return
	_t -= dt
	if _t > 0.0:
		return
	_i = (_i + 1) % plan.size()
	var p: Array = plan[_i]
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
	if actor and is_instance_valid(actor) and actor.get("model"):
		CrowdClips.hold(actor.model, "")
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
