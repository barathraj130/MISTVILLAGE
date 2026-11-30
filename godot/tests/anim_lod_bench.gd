extends Node3D
## (testing) The animation-by-distance benchmark (stage A8): 150 crowd people walking in place, 120 spread from 5 to
## 150 m in front of the camera and 30 behind it, each on the foot-path walk (npc_loco.gd). After 3 s to settle, 10 s
## measured: the median frame's process time, the frames a second, how many players were advanced a frame.
##   Godot --path godot scenes/anim_lod_bench.tscn [-- --noanimlod]    → "ANIMLODBENCH {json}"

const NpcLoco := preload("res://scripts/people/npc_loco.gd")
const AnimLod := preload("res://scripts/people/anim_lod.gd")
const WHO := ["m1", "m2", "m3", "m4", "m5", "m6", "w1", "w2", "w3", "w4", "w5", "w6"]


func _ready() -> void:
	var cam := Camera3D.new()
	cam.fov = 60.0
	add_child(cam)
	cam.position = Vector3(0, 1.6, 0)
	cam.look_at(Vector3(0, 1.4, 50), Vector3.UP)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	ground.mesh = pm
	add_child(ground)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var scenes := {}
	for k in WHO:
		scenes[k] = load("res://assets/people/crowd_%s.glb" % k)
	for i in 150:
		var k: String = WHO[i % WHO.size()]
		var p := (scenes[k] as PackedScene).instantiate() as Node3D
		add_child(p)
		var d := lerpf(5.0, 150.0, float(i) / 119.0) if i < 120 else rng.randf_range(4.0, 40.0)
		var side := rng.randf_range(-0.5, 0.5) * (8.0 + d * 0.5)
		p.position = Vector3(side, 0, d if i < 120 else -d)
		p.rotation.y = rng.randf_range(0.0, TAU)
		NpcLoco.add_for(p, "crowd_" + k)
		var ap := p.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		var clip := NpcLoco.clip(p, "Walk")
		ap.play(clip)
		ap.seek(rng.randf_range(0.0, 1.0), false)
		ap.speed_scale = 1.3 / maxf(NpcLoco.stride(p, clip), 0.5)
	_measure.call_deferred()


func _measure() -> void:
	await get_tree().create_timer(3.0).timeout
	for a in OS.get_cmdline_user_args():                 # (--benchshot=DIR: four pictures of the nearest, as they walk)
		if a.begins_with("--benchshot="):
			var cam := get_viewport().get_camera_3d()
			cam.position = Vector3(3.5, 1.2, 2.0)
			cam.look_at(Vector3(0, 0.9, 9.0), Vector3.UP)
			for k in 4:
				await get_tree().create_timer(0.23).timeout
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_jpg(a.get_slice("=", 1).path_join("bench_%d.jpg" % k), 0.85)
			get_tree().quit()
			return
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var gpu: Array = []
	var rcpu: Array = []
	var pr: Array = []
	var up := 0
	var frames := 0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 10000:
		await get_tree().process_frame
		pr.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		rcpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu())
		var r = AnimLod.runner()
		up += int(r.updated) if r and is_instance_valid(r) else 150
		frames += 1
	pr.sort()
	gpu.sort()
	rcpu.sort()
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	print("ANIMLODBENCH " + JSON.stringify({"lod": not AnimLod.off, "people": 150, "process_ms_median": snappedf(pr[pr.size() / 2], 0.01),
		"process_ms_p90": snappedf(pr[int(pr.size() * 0.9)], 0.01), "fps": snappedf(frames / secs, 0.1),
		"gpu_ms_median": snappedf(gpu[gpu.size() / 2], 0.01), "render_cpu_ms_median": snappedf(rcpu[rcpu.size() / 2], 0.01),
		"players_advanced_per_frame": snappedf(float(up) / maxf(frames, 1), 0.1)}))
	get_tree().quit()
