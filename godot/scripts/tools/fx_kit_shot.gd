extends SceneTree
## (testing) A picture of every vfx.gd preset in a row, mid-burst, to judge them by eye:
##   godot --audio-driver Dummy --path godot --script res://scripts/tools/fx_kit_shot.gd -- --out=/abs/file.jpg

const Vfx := preload("res://scripts/fx/vfx.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "/tmp/fx_kit.jpg"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.get_slice("=", 1)
	var scene := Node3D.new()
	root.add_child(scene)
	current_scene = scene
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.52, 0.6, 0.68)
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	scene.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	scene.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 20)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.25, 0.24, 0.23)
	ground.material_override = gm
	scene.add_child(ground)
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.position = Vector3(0, 2.2, 9.0)
	cam.look_at(Vector3(0, 0.9, 0))
	var names: Array = Vfx.PRESETS.keys()
	for i in names.size():
		var x := (i - (names.size() - 1) * 0.5) * 2.2
		Vfx.spawn(scene, names[i], Vector3(x, 0.3, 0))
		var l := Label3D.new()
		l.text = names[i]
		l.position = Vector3(x, -0.05, 0.8)
		l.pixel_size = 0.006
		l.rotation_degrees.x = -30
		scene.add_child(l)
	await create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(out, 0.88)
	print("FXKIT SHOT ", out)
	quit()
