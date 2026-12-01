extends SceneTree
## The women for review (tools/humans/women.py → assets/people/preview/woman_<key>.glb) in the game's renderer: each
## from the front, the side and the back, her face close, the cloth close, walking (three moments) and talking (her
## face moving), in daylight and indoors under a tube light. Pictures: <out>/<key>_<view>.jpg.
##   Godot --resolution 1200x900 --script res://tests/women_preview.gd -- --out=DIR [--who=meena,valli] [--old=crowd_w1]

const Face := preload("res://scripts/story/face.gd")

var out := "user://women"
var who: Array = ["meena", "lakshmi", "valli", "paati"]
var w: Node3D
var cam: Camera3D
var sun: DirectionalLight3D
var tube: OmniLight3D
var env: Environment


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.get_slice("=", 1)
		if a.begins_with("--who="):
			who = Array(a.get_slice("=", 1).split(","))
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _shot(name: String) -> void:
	for f in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [out, name], 0.9)


func _look(pos: Vector3, at: Vector3, fov := 34.0) -> void:
	cam.fov = fov
	cam.position = pos
	cam.look_at(at)


func _indoor(on: bool) -> void:
	sun.visible = not on
	tube.visible = on
	env.background_color = Color(0.86, 0.84, 0.78) if on else Color(0.62, 0.7, 0.8)
	env.ambient_light_energy = 0.35 if on else 0.55


func _run() -> void:
	w = Node3D.new()
	root.add_child(w)
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_color = Color(0.95, 0.92, 0.88)
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var we := WorldEnvironment.new()
	we.environment = env
	w.add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-40), deg_to_rad(30), 0)
	sun.light_energy = 2.0
	sun.shadow_enabled = true
	w.add_child(sun)
	tube = OmniLight3D.new()
	tube.position = Vector3(0.6, 2.6, 1.0)
	tube.light_energy = 2.2
	tube.omni_range = 6.0
	tube.light_color = Color(1.0, 0.97, 0.9)
	tube.shadow_enabled = true
	w.add_child(tube)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	fl.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.55, 0.5, 0.44)
	fl.material_override = fm
	w.add_child(fl)
	cam = Camera3D.new()
	w.add_child(cam)
	for k in who:
		var path := "res://assets/people/preview/woman_%s.glb" % k
		if k.begins_with("crowd_") or k.begins_with("story_") or k.begins_with("sf_"):
			path = "res://assets/people/%s.glb" % k
		if not ResourceLoader.exists(path):
			print("WOMEN no ", path)
			continue
		var m := (load(path) as PackedScene).instantiate() as Node3D
		w.add_child(m)
		var ap := m.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		for c in ap.get_animation_list():
			ap.get_animation(c).loop_mode = Animation.LOOP_LINEAR
		ap.play("Idle")
		var sk := m.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		await process_frame
		var hb := sk.find_bone("head")
		for i in sk.get_bone_count():                    # (a Mixamo skeleton: "mixamorig_Head_05")
			if hb < 0 and sk.get_bone_name(i).to_lower().contains("head") and not sk.get_bone_name(i).to_lower().contains("top"):
				hb = i
		var head := (sk.global_transform * sk.get_bone_global_pose(hb)).origin
		_indoor(false)
		_look(Vector3(0.0, 1.0, 3.2), Vector3(0, 0.85, 0))
		await _shot(k + "_front")
		_look(Vector3(3.0, 1.0, 0.4), Vector3(0, 0.85, 0))
		await _shot(k + "_side")
		_look(Vector3(-0.4, 1.1, -3.0), Vector3(0, 0.85, 0))
		await _shot(k + "_back")
		_look(head + Vector3(0.12, 0.07, 0.62), head + Vector3(0, 0.07, 0), 22.0)
		await _shot(k + "_face")
		_look(Vector3(0.2, 0.75, 0.75), Vector3(0, 0.55, 0), 30.0)
		await _shot(k + "_cloth")
		ap.play("Walk")                                 # walking: three moments of the stride
		for i in 3:
			ap.seek(ap.current_animation_length * (0.15 + 0.3 * i), true)
			_look(Vector3(2.4, 1.0, 1.6), Vector3(0, 0.85, 0))
			await _shot("%s_walk%d" % [k, i])
		ap.play("Talk")                                  # talking, her face moving with it
		var f := Face.new(m)
		f.put("mouth-open", 0.22)
		f.put("mouth-corner-puller", 0.25)
		_look(head + Vector3(0.5, -0.25, 1.4), head + Vector3(0, -0.35, 0), 30.0)
		await _shot(k + "_talk")
		f.put("mouth-open", 0.0)
		f.put("mouth-corner-puller", 0.0)
		ap.play("Idle")
		_indoor(true)
		_look(Vector3(0.6, 1.2, 2.6), Vector3(0, 0.95, 0))
		await _shot(k + "_indoor")
		print("WOMEN ", k)
		m.queue_free()
		await process_frame
	quit()
