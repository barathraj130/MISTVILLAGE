extends Node3D
## A story character in the world: one of the animated people (tools/people.py: Idle, Walk, Run, Sit, Talk; the
## story cast also SitTalk, talking from a chair),
## standing on the ground, who can face a point, talk, sit, or walk to a spot. Used by cutscenes and by people
## you walk up to and talk to (E).

const PEOPLE := "res://assets/people/%s.glb"
const NpcLoco := preload("res://scripts/people/npc_loco.gd")
const HandRelax := preload("res://scripts/people/hand_relax.gd")
const CrowdClips := preload("res://scripts/city/crowd_clips.gd")
const WOMEN := ["story_amma", "story_divya", "story_selvi"]
const WALK_STRIDE := {}                     # m a Walk cycle where it isn't the cast's 1.18 (Raghavan's veshti, gone 2026-12-10: trousers)

var model: Node3D
var anim: AnimationPlayer
var ground: Callable                   # (x, z) -> ground height (the city streamer's height_at)
var who := ""                          # the person's key in the chapter (raghavan, amma, ...)
var _target := Vector3.INF
var _speed := 1.4
var _stride := 1.18                    # metres the Walk clip covers in a cycle at speed 1 (story_cast.py --walkstrip)
var _after := "Idle"
var floor_y := NAN                     # standing in a room: its floor height (the city's ground isn't there)
var _person := ""
var _crowd := false                    # the crowd's gestures (crowd_clips.gd) added: on the first one asked for
var seated := false                    # on a chair (Sit, SitTalk): keeps facing the way the chair does


const HAIR_MARKS := ["short0", "braid", "bob0", "long0", "ponytail", "afro", "hair"]


func setup(person: String, key: String, height_fn: Callable, hair := Color(0, 0, 0, 0)) -> void:
	who = key
	_person = person
	ground = height_fn
	_stride = WALK_STRIDE.get(person, 1.18 if person.begins_with("story_") else 1.5)
	var path := PEOPLE % person
	if not ResourceLoader.exists(path):
		push_warning("actor: no model " + path)
		return
	model = (load(path) as PackedScene).instantiate() as Node3D
	add_child(model)
	if hair.a > 0.0:
		_tint_hair(hair)
	var aps := model.find_children("*", "AnimationPlayer", true, false)
	if not aps.is_empty():
		anim = aps[0] as AnimationPlayer
		NpcLoco.add_for(model, person, false)           # (the foot-path walk on their own legs: npc_loco.gd; always
		                                                 #  animated every frame: the story's people are watched)
		for a in anim.get_animation_list():             # (every clip loops: Sit breathes, SitEat goes on eating)
			anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		HandRelax.apply(anim)                           # (their hands relaxed, not claws: people/hand_relax.gd)
	play("Idle")


## A garment's colour, the same way (the people's "top"/"pants" in the chapter: the warder's khaki on a crowd
## model's shirt and trousers): the material whose name starts with "Top "/"Pants " multiplies its texture.
func tint_cloth(part: String, c: Color) -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false) if model else []:
		var m3 := mi as MeshInstance3D
		for i in m3.mesh.get_surface_count():
			var mat := m3.get_active_material(i)
			if mat is BaseMaterial3D and mat.resource_name.to_lower().begins_with(part + " "):
				var dup := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
				dup.albedo_color = c
				m3.set_surface_override_material(i, dup)


## The clothes' own colour again (as the model came).
func untint_cloth(part: String) -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false) if model else []:
		var m3 := mi as MeshInstance3D
		for i in m3.mesh.get_surface_count():
			var mat := m3.mesh.surface_get_material(i)
			if mat is BaseMaterial3D and mat.resource_name.to_lower().begins_with(part + " "):
				m3.set_surface_override_material(i, null)


## The hair's colour (the exported hair texture is a light brown; Blender's tint doesn't survive the export): the
## hair material's albedo multiplies its texture.
func _tint_hair(c: Color) -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		for i in m3.mesh.get_surface_count():
			var mat := m3.get_active_material(i)
			if mat == null:
				continue
			var nm := mat.resource_name.to_lower()
			if HAIR_MARKS.any(func(k): return nm.contains(k)) and mat is BaseMaterial3D:
				var dup := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
				dup.albedo_color = c
				m3.set_surface_override_material(i, dup)


func play(name: String) -> void:
	seated = name.begins_with("Sit")
	var npc := NpcLoco.clip(model, name) if model else name   # (the foot-path walk on their own legs: npc_loco.gd)
	if anim and npc != name and anim.has_animation(npc):
		if anim.current_animation != npc:
			anim.play(npc, 0.3)
		anim.speed_scale = _speed / NpcLoco.stride(model, npc)   # (a cycle covers exactly their stride)
		return
	if anim and not anim.has_animation(name) and not _crowd:   # (a gesture of the crowd's, not his own: Argue, Nod,
		_crowd = true                                    #  a slap (HookR), a blow taken (HitReact): they're added)
		var sex := "w" if (_person.begins_with("crowd_w") or _person in WOMEN) else "m"
		CrowdClips.add(model, sex, _person.begins_with("story_"))
		for a in anim.get_animation_list():
			if a.begins_with("crowd/"):
				anim.get_animation(a).loop_mode = Animation.LOOP_NONE
		anim.animation_finished.connect(func(n: StringName):   # (a gesture once, then back to standing)
			if String(n).begins_with("crowd/") and is_instance_valid(anim):
				anim.play("Sit" if seated and anim.has_animation("Sit") else "Idle", 0.35))
	if anim and not anim.has_animation(name) and anim.has_animation("crowd/" + name):
		name = "crowd/" + name
	if anim and anim.has_animation(name) and anim.current_animation != name:
		anim.play(name, 0.3)
	if anim:
		# each cycle covers a stride (Walk 1.18 m a second, less for Amma and Raghavan; Run 3.9 at speed 1): no sliding feet
		anim.speed_scale = (_speed / _stride) if name == "Walk" else ((_speed / 3.9) if name == "Run" else 1.0)


## Be in the clip's pose now, not blending into it (someone the scene cuts to, already sitting on the mat).
func pose_now() -> void:
	if anim == null or anim.current_animation == "":
		return
	var c := anim.current_animation
	var t := anim.current_animation_position
	var sp := anim.speed_scale
	anim.stop()
	anim.play(c, 0.0)
	anim.seek(t, true)
	anim.speed_scale = sp


## Stand at (x, z) on the ground, facing towards `look` (a point).
func place(at: Vector3, look: Vector3) -> void:
	global_position = Vector3(at.x, _h(at.x, at.z), at.z)
	face(look, true)
	_target = Vector3.INF


## Turn to face a point: at once (put somewhere) or, by default, as a person turns, over a moment (in talk: to
## whoever speaks, to Karthik coming up).
var _turn_to := INF


func face(look: Vector3, instant := false) -> void:
	if seated:                               # on a chair: turning would leave the chair behind
		return
	var d := Vector3(look.x - global_position.x, 0.0, look.z - global_position.z)
	if d.length() > 0.01:
		if instant:
			rotation.y = atan2(d.x, d.z)      # the people models face +Z (as player.gd)
			_turn_to = INF
		else:
			_turn_to = atan2(d.x, d.z)


func walk_to(at: Vector3, speed := 1.4, then := "Idle") -> void:
	_target = Vector3(at.x, 0.0, at.z)
	_speed = speed
	_after = then
	play("Walk" if speed < 2.5 else "Run")


func walking() -> bool:
	return _target != Vector3.INF


func _h(x: float, z: float) -> float:
	if not is_nan(floor_y):
		return floor_y
	if ground.is_valid():
		var g: float = ground.call(x, z)
		if not is_nan(g):
			return g
	return global_position.y


var _reground := 0.0


func _process(dt: float) -> void:
	if _turn_to != INF and _target == Vector3.INF:          # turning, 200° a second
		rotation.y = rotate_toward(rotation.y, _turn_to, dt * 3.5)
		if absf(angle_difference(rotation.y, _turn_to)) < 0.01:
			_turn_to = INF
	if _target == Vector3.INF:
		_reground -= dt                                  # standing: now and then, the ground under him again (the
		if _reground <= 0.0 and is_nan(floor_y):         #  footpath's collision may load after he was put there)
			_reground = 0.5
			global_position.y = _h(global_position.x, global_position.z)
		return
	var p := global_position
	var d := Vector3(_target.x - p.x, 0.0, _target.z - p.z)
	if d.length() < 0.15:
		_target = Vector3.INF
		play(_after)
		return
	var step := d.normalized() * minf(_speed * dt, d.length())
	global_position = Vector3(p.x + step.x, _h(p.x + step.x, p.z + step.z), p.z + step.z)
	rotation.y = lerp_angle(rotation.y, atan2(d.x, d.z), 1.0 - exp(-dt * 10.0))
