extends Node3D
## Pictures of the traffic's vehicles close up, as city_traffic.gd draws them (Fleet.merged), who's in them included:
## from the front three-quarter, the side and the windscreen. Not headless.
## Run: Godot --audio-driver Dummy --path godot scenes/fleet_studio.tscn -- --out=DIR [--models=hatchback,sedan]

const Occupants := preload("res://scripts/drive/occupants.gd")
const Fleet := preload("res://scripts/drive/fleet.gd")
const ALL := [["hatchback", ""], ["hatchback", "hatch2"], ["sedan", ""], ["taxi", "kovira_heritage"], ["sedan", "kovira_sereno"], ["sedan", "zyren_meridian"],
	["sedan", "kovira_heritage"], ["sedan", "zyren_solenne"], ["hatchback", "zyren_vanta"], ["auto", ""], ["bus", ""], ["bus", "bus_private"],
	["lorry", ""], ["lorry", "minitruck"], ["lorry", "tanker"], ["ambulance", ""]]


func _ready() -> void:
	var out := ProjectSettings.globalize_path("res://").path_join("../build/test_logs/fleet")
	var only: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.get_slice("=", 1)
		if a.begins_with("--models="):
			only = Array(a.get_slice("=", 1).split(","))
	DirAccess.make_dir_recursive_absolute(out)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.66, 0.74, 0.82)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.84, 0.9)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 35, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.3, 0.3, 0.31)
	ground.material_override = gm
	add_child(ground)
	var cam := Camera3D.new()
	cam.fov = 38.0 if not "--near" in OS.get_cmdline_user_args() else 17.0
	add_child(cam)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for e in ALL:
		var nm: String = e[1] if e[1] != "" else e[0]
		var file: String = nm if e[0] != "taxi" else "taxi"
		if not only.is_empty() and not nm in only:
			continue
		var parked := "--parked" in OS.get_cmdline_user_args()          # (as they stand at the kerb: dark glass, empty)
		var car: Node3D
		if nm == "ambulance":
			car = (load("res://assets/vehicles/ambulance.glb") as PackedScene).instantiate()
			Fleet.see_through(car)
		else:
			car = (Fleet.model if parked else Fleet.merged).call(e[0], Color(0.86, 0.86, 0.84) if e[0] != "taxi" else Color(0.9, 0.72, 0.05), e[1])
		if not parked:
			Occupants.seat(car, nm, rng)
		add_child(car)
		var bb := AABB()
		for mi in car.find_children("*", "MeshInstance3D", true, false):
			var b: AABB = (mi as Node3D).global_transform * (mi as MeshInstance3D).get_aabb()
			bb = b if bb.size == Vector3.ZERO else bb.merge(b)
		print("STUDIO %s %s" % [nm, str(bb)])
		var h := bb.size.y
		var l := bb.size.z
		for view in [["front", Vector3(l * 0.55 + 0.8, h * 1.0, l * 0.75 + 1.2)], ["side", Vector3(l * 0.9 + 1.6, h * 0.95, 0.4)],
				["screen", Vector3(-0.5, h * 1.05, l * 0.5 + 3.4)], ["street", Vector3(-(1.0 + l * 0.625) * 0.75, 1.9, l * 0.625 + 2.2)],
				["ahead", Vector3(-1.2, 1.7, l * 0.5 + 9.0)]]:
			cam.global_position = view[1]
			var mid := Vector3(0, h * 0.62, l * 0.08 if view[0] != "side" else 0.0)
			if "--near" in OS.get_cmdline_user_args() and Occupants.SEATS.has(nm):      # (the driver)
				mid = Occupants.SEATS[nm]["at"][0] * Vector3(0, 1, 1) + Vector3(0, -0.2, 0)
				if not view[0] in ["street", "ahead"]:         # (those two from a man's eyes in the road)
					cam.global_position.y = mid.y + 0.45
			cam.look_at(mid)
			for i in 5:
				await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(out + "/%s_%s.jpg" % [file, view[0]], 0.85)
		car.queue_free()
		await get_tree().process_frame
	print("STUDIO done")
	get_tree().quit()
