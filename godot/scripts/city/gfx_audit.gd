extends Node
## (testing) --gfxaudit[=low|medium|high|ultra via --graphics=]: the graphics audit's evidence, from the game itself.
## At each test location (the car set down on its road, the chase camera, the city loaded round it) and each hour
## (morning, evening, night, and night in rain) a screenshot (user://gfx/<place>_<hour>.jpg) and three seconds
## measured: frames a second, the median frame's CPU time (process) and the GPU's render time, draw calls, objects
## and primitives in the frame, video memory and static memory. One line each, "GFX ...", and a summary at the end.
## --gfxonly=place,place: just those; --gfxhours=09:00,18:00: just those hours.

const PLACES := [
	{"id": "gandhipuram", "en": "Commercial road, Gandhipuram", "x": -560.0, "z": 250.0},
	{"id": "ganapathy", "en": "Residential street, Ganapathy", "x": 700.0, "z": -1990.0},
	{"id": "bunk", "en": "Kongu Fuels, Sathy Road", "x": 1197.0, "z": -2045.0},
	{"id": "police", "en": "Nagar police station", "x": 262.0, "z": -101.0},
	{"id": "hospital", "en": "Government hospital", "x": 236.0, "z": 2400.0},
	{"id": "race_course", "en": "Race Course: trees", "x": 962.0, "z": 1987.0},
	# on the street itself (story drive targets, which are road points): for the road widths (only with --gfxonly)
	{"id": "st_saibaba", "en": "Saibaba Colony street (Kathir's)", "x": -2769.4, "z": -676.9, "only": true},
	{"id": "st_ashwin", "en": "Saravanampatti street (Ashwin's)", "x": 3234.6, "z": -6648.6, "only": true},
	# fixed cameras on the baked-AO test landmarks (tools/bake/bake_ao.py): the camera 8 m up over a road spot, looking
	# at the landmark ("at"), the same every run (only with --gfxonly naming them)
	# "lm": in front of that landmark (its door side, local -Z), "dist" m off; "bld": the generated building nearest
	# (x, z), seen from the street side
	{"id": "lm_hospital", "en": "Government hospital (baked AO test)", "x": 236.0, "z": 2470.0, "lm": "hospital", "dist": 60.0, "cam": true},
	{"id": "lm_hotel", "en": "The Siruvani Grand (baked AO test)", "x": 2920.0, "z": -440.0, "lm": "hotel_grand", "dist": 45.0, "up": 15.0, "cam": true},
	{"id": "lm_bunk", "en": "Kongu Fuels, Ganapathy (baked AO test)", "x": 1197.0, "z": -2040.0, "lm": "bunk_ganapathy", "dist": 26.0, "up": 9.0, "cam": true},
	{"id": "lm_police", "en": "Nagar police station (shader AO test)", "x": 261.7, "z": -101.3, "bld": true, "dist": 26.0, "up": 14.0, "cam": true},
]
const HOURS := ["07:15", "13:00", "18:10", "21:30", "21:30r"]

var city
var lines: Array = []
var _visits := {}                                          # (place → visits so far: --gfxrevisit goes round twice)


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://gfx"))
	var only: Array = []
	var hours: Array = HOURS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--gfxonly="):
			only = a.get_slice("=", 1).split(",")
		if a.begins_with("--gfxhours="):
			hours = Array(a.get_slice("=", 1).split(","))
	await tree.create_timer(6.0).timeout
	city.set("_free_clock", true)                         # (the sky by the clock set below: without it the sun stayed at
	                                                      #  noon in free roam and every hour was measured by day)
	print("GFX adapter %s · %s · window %s · preset %s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version(),
		str(DisplayServer.window_get_size()), str(load("res://scripts/graphics.gd").preset())])
	var places: Array = PLACES.duplicate()
	for a in OS.get_cmdline_user_args():               # --gfxlm=name,name: a fixed camera before each landmark named
		if a.begins_with("--gfxlm="):                  #  (landmarks.json), 60 m off its door side, 25 m up
			for entry in a.get_slice("=", 1).split(","):
				var nm := entry.get_slice(":", 0)            # (name:metres for a big one: the camera farther off)
				var dd := float(entry.get_slice(":", 1)) if entry.contains(":") else 60.0
				for lm in city.streamer.landmarks:
					if str(lm.get("name", "")) == nm:
						var fx := float(lm["x"]) + sin(float(lm["yaw"])) * dd
						var fz := float(lm["z"]) + cos(float(lm["yaw"])) * dd
						places.append({"id": "lm_" + nm, "en": nm, "x": fx, "z": fz, "lm": nm, "dist": dd, "up": 25.0 + dd * 0.25, "cam": true})
						only.append("lm_" + nm)
	if "--gfxrevisit" in OS.get_cmdline_user_args():       # (each place twice: the first visit cold, the second warm)
		places = places + places
	for p in places:
		if (not only.is_empty() and not str(p["id"]) in only) or (only.is_empty() and (p.has("cam") or p.has("only"))):
			continue
		var car = city.car
		car.freeze = true
		car.global_position = Vector3(float(p["x"]), 500.0, float(p["z"]))
		var arr: Array = []                                # (arriving: every frame's time until the tiles are in)
		var built0: int = int(city.streamer.stats.get("built", 0))
		var a_last := Time.get_ticks_usec()
		var a_start := a_last
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 26000:            # (the tiles round it in)
			await tree.process_frame
			var nu := Time.get_ticks_usec()
			arr.append((nu - a_last) / 1000.0)
			a_last = nu
			if Time.get_ticks_msec() - t0 > 1000 and city.streamer.loaded.size() >= 9 and city.streamer.pending.is_empty() \
					and city.streamer.queued.is_empty():
				break
		arr.sort()
		var an := arr.size()
		if an > 0:
			var aline := "GFXARRIVE %-14s visit %d · %.1f s to load %d tiles · %d frames · frame p50 %.1f p95 %.1f p99 %.1f max %.1f ms · over 100 ms: %d" % [
				str(p["id"]), int(_visits.get(p["id"], 0)) + 1, (a_last - a_start) / 1e6, int(city.streamer.stats.get("built", 0)) - built0, an,
				arr[an / 2], arr[mini(int(an * 0.95), an - 1)], arr[mini(int(an * 0.99), an - 1)], arr[an - 1], arr.filter(func(x): return x > 100.0).size()]
			print(aline)
			lines.append(aline)
		_visits[p["id"]] = int(_visits.get(p["id"], 0)) + 1
		var g: float = city.streamer.height_at(float(p["x"]), float(p["z"]))
		car.global_position = Vector3(float(p["x"]), (g if not is_nan(g) else 400.0) + 0.6, float(p["z"]))
		car.linear_velocity = Vector3.ZERO
		await tree.create_timer(3.0).timeout
		var fixed: Camera3D = null
		if p.has("cam"):                                  # (the same pose every run: before and after comparable)
			fixed = Camera3D.new()
			fixed.fov = 60.0
			add_child(fixed)
			var gy: float = g if not is_nan(g) else 400.0
			var ax := float(p["x"])
			var az := float(p["z"])
			var ly := gy
			var away := Vector2(0, 1)
			for lm in city.streamer.landmarks:               # (a landmark: from its door side; its own ground)
				if str(lm.get("name", "")) == str(p.get("lm", "")):
					ax = float(lm["x"])
					az = float(lm["z"])
					ly = float(lm["y"])
					away = Vector2(sin(float(lm["yaw"])), cos(float(lm["yaw"])))   # (its door: Blender -Y, Godot +Z)
			if p.has("bld"):                                 # (a generated building: the nearest one's centre)
				var bd := 30.0
				var here := Vector2(ax, az)
				var best := here
				for node in city.streamer.loaded.values():
					for b in (node as Node3D).get_meta("bldinfo", []):
						var c: Vector2 = b[1]
						if c.distance_to(here) < bd:
							bd = c.distance_to(here)
							best = c
				away = (here - best).normalized() if best != here else Vector2(0, 1)
				ax = best.x
				az = best.y
			away *= float(p.get("dist", 55.0))
			fixed.global_position = Vector3(ax + away.x, ly + float(p.get("up", 30.0)), az + away.y)   # (high: over the
			fixed.look_at(Vector3(ax, ly + 4.0, az), Vector3.UP)                                     #  neighbours)
			fixed.make_current()
		for h in hours:
			var rain := str(h).ends_with("r")
			var hm: PackedStringArray = str(h).trim_suffix("r").split(":")
			city.fines.sim.minute = float(hm[0]) * 60.0 + float(hm[1])
			if city.weather and city.weather.has_method("set_weather"):
				city.weather.set_weather("rain" if rain else "clear")
			await tree.create_timer(2.5).timeout
			var m := await _measure(3.0)
			var name := "%s_%s%s" % [p["id"], str(h).replace(":", ""), "_v%d" % int(_visits.get(p["id"], 1)) if "--gfxrevisit" in OS.get_cmdline_user_args() else ""]
			for f in 2:
				await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://gfx/%s.jpg" % name), 0.85)
			if fixed:
				fixed.make_current()
			var line := "GFX %-22s %5.1f fps · frame p50 %5.1f p95 %5.1f p99 %5.1f max %5.1f ms · CPU %5.1f ms · GPU %5.1f ms · %5d draws · %5d objects · %6.0f k prims · VRAM %4.0f MB (textures %4.0f, buffers %4.0f) · RAM %4.0f MB" % [name,
				m["fps"], m["p50"], m["p95"], m["p99"], m["fmax"], m["cpu"], m["gpu"], m["draws"], m["objects"], m["prims"] / 1000.0, m["vram"], m["tex"], m["buf"], m["ram"]]
			print(line)
			lines.append(line)
		if "--gfxsplit" in OS.get_cmdline_user_args():
			await _split()
		if fixed:
			fixed.queue_free()
	print("GFX done: %d captures" % lines.size())
	tree.quit()


func _measure(secs: float) -> Dictionary:
	var tree := get_tree()
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)   # (else the GPU's time reads 0)
	var cpu: Array = []
	var gpu: Array = []
	var draws := 0.0
	var objs := 0.0
	var prims := 0.0
	var n := 0
	var frames0 := Engine.get_frames_drawn()
	var t0 := Time.get_ticks_usec()
	var t_end := Time.get_ticks_msec() + int(secs * 1000.0)
	var ft: Array = []                                     # (each frame's wall time: the percentiles)
	var last := Time.get_ticks_usec()
	while Time.get_ticks_msec() < t_end:
		await tree.process_frame
		var nu := Time.get_ticks_usec()
		ft.append((nu - last) / 1000.0)
		last = nu
		cpu.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		objs += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		n += 1
	var fps := float(Engine.get_frames_drawn() - frames0) / (float(Time.get_ticks_usec() - t0) / 1e6)
	cpu.sort()
	gpu.sort()
	ft.sort()
	var fn := ft.size()
	var pct := func(q: float) -> float: return ft[mini(int(fn * q), fn - 1)] if fn > 0 else 0.0
	return {"p50": pct.call(0.5), "p95": pct.call(0.95), "p99": pct.call(0.99), "fmax": ft[fn - 1] if fn > 0 else 0.0,"fps": fps, "cpu": cpu[cpu.size() / 2] if not cpu.is_empty() else 0.0, "gpu": gpu[gpu.size() / 2] if not gpu.is_empty() else 0.0,
		"draws": int(draws / maxi(n, 1)), "objects": int(objs / maxi(n, 1)), "prims": prims / maxi(n, 1),
		"vram": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"tex": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		"buf": Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0,
		"ram": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0}


## --gfxsplit: what the frame is made of, here. Everything drawn is grouped (a MultiMesh by its mesh, an imported model
## by its file, the rest by its parent's name), the biggest groups listed, then each hidden in turn and the frame
## measured without it: "GFXSPLIT group: N nodes (M instances) · without it: draws -d, objects -o, CPU -c ms, GPU -g ms".
func _group_of(n: Node) -> String:
	if n is MultiMeshInstance3D:
		var mm := (n as MultiMeshInstance3D).multimesh
		var mn := mm.mesh.resource_name if mm and mm.mesh and mm.mesh.resource_name != "" else ""
		if mn == "" and mm and mm.mesh:                    # (no name: by its file, its first material, its parent)
			mn = mm.mesh.resource_path.get_file()
			if mn == "" and mm.mesh.get_surface_count() > 0 and mm.mesh.surface_get_material(0):
				var mat := mm.mesh.surface_get_material(0)
				mn = "mat " + (mat.resource_name if mat.resource_name != "" else mat.resource_path.get_file())
			mn += " in " + (str(n.get_parent().name).rstrip("0123456789@") if n.get_parent() else "?")
		return "mm:" + mn
	var p: Node = n
	while p != null and p != city:
		if p.scene_file_path != "":
			var f := p.scene_file_path.get_file().get_basename()
			for pre in ["crowd_", "story_", "person_", "sf_"]:
				if f.begins_with(pre):
					return "people:" + pre.trim_suffix("_")
			return "scene:" + f
		p = p.get_parent()
	var par := n.get_parent()
	return "node:" + (str(par.name).rstrip("0123456789@") if par else "?") + "/" + n.get_class()


func _split() -> void:
	var groups := {}                                       # key → [nodes, instances]
	var stack: Array = [city]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		for c in nd.get_children():
			stack.append(c)
		if nd is GeometryInstance3D and (nd as GeometryInstance3D).is_visible_in_tree():
			var k := _group_of(nd)
			if not groups.has(k):
				groups[k] = [[], 0]
			groups[k][0].append(nd)
			groups[k][1] += (nd as MultiMeshInstance3D).multimesh.visible_instance_count if nd is MultiMeshInstance3D and (nd as MultiMeshInstance3D).multimesh and (nd as MultiMeshInstance3D).multimesh.visible_instance_count >= 0 else ((nd as MultiMeshInstance3D).multimesh.instance_count if nd is MultiMeshInstance3D and (nd as MultiMeshInstance3D).multimesh else 1)
	var keys := groups.keys()
	keys.sort_custom(func(a, b): return (groups[a][0] as Array).size() > (groups[b][0] as Array).size())
	var base := await _measure(3.0)
	print("GFXSPLIT all: %d groups · %d draws · %d objects · CPU %.1f ms · GPU %.1f ms · %.1f fps" % [keys.size(), base["draws"], base["objects"], base["cpu"], base["gpu"], base["fps"]])
	var tried := 0
	for k in keys:
		if tried >= 18:
			break
		tried += 1
		var nodes: Array = groups[k][0]
		for nd in nodes:
			if is_instance_valid(nd):
				(nd as Node3D).visible = false
		var m := await _measure(2.0)
		for nd in nodes:
			if is_instance_valid(nd):
				(nd as Node3D).visible = true
		print("GFXSPLIT %-40s %5d nodes %7d inst · without it: draws -%d, objects -%d, CPU -%.1f ms, GPU -%.1f ms" % [k, nodes.size(), groups[k][1],
			base["draws"] - m["draws"], base["objects"] - m["objects"], base["cpu"] - m["cpu"], base["gpu"] - m["gpu"]])
	var mmk := keys.filter(func(k): return str(k).begins_with("mm:"))   # (and the MultiMesh groups by instances)
	mmk.sort_custom(func(a, b): return int(groups[a][1]) > int(groups[b][1]))
	for k in mmk.slice(0, 8):
		print("GFXSPLIT-MM %-40s %5d nodes %7d instances" % [k, (groups[k][0] as Array).size(), groups[k][1]])
