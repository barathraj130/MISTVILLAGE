extends Node
## (testing) --nodesweep: where the frame goes, the engine's side too. --profsweep (city_test.gd) switches scripts
## off; this switches off, in turn, each kind of node that works every frame on its own (animation players and
## trees, skeletons and their modifiers, particles, sub-viewports that render, 3D sounds), and also each script, a
## few seconds each, three times, and prints how much the median frame (wall clock), its process time and its
## physics time drop. Counts of each kind first. Largest first at the end, then quits.

var city
const KINDS := ["AnimationPlayer", "AnimationTree", "Skeleton3D", "SkeletonModifier3D", "GPUParticles3D",
	"CPUParticles3D", "SubViewport", "AudioStreamPlayer3D", "VisibleOnScreenNotifier3D", "RigidBody3D",
	"CharacterBody3D", "Area3D", "MultiMeshInstance3D", "MeshInstance3D", "OmniLight3D", "SpotLight3D"]


func _ready() -> void:
	_run.call_deferred()


func _frame_ms(secs: float) -> Vector3:                # median wall frame, process, physics (ms)
	var tree := get_tree()
	var wall: Array = []
	var pr: Array = []
	var ph: Array = []
	var last := Time.get_ticks_usec()
	var t_end := Time.get_ticks_msec() + int(secs * 1000.0)
	await tree.process_frame
	last = Time.get_ticks_usec()
	while Time.get_ticks_msec() < t_end:
		await tree.process_frame
		var now := Time.get_ticks_usec()
		wall.append((now - last) / 1000.0)
		last = now
		pr.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		ph.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	for a in [wall, pr, ph]:
		a.sort()
	if wall.is_empty():
		return Vector3.ZERO
	return Vector3(wall[wall.size() / 2], pr[pr.size() / 2], ph[ph.size() / 2])


func _off(nodes: Array, kind: String, on: bool, was: Dictionary, script := false) -> void:
	for n in nodes:
		if not is_instance_valid(n):
			continue
		if kind == "MeshInstance3D" or kind == "MultiMeshInstance3D" or kind.ends_with("Light3D") or kind.ends_with("Particles3D"):
			if on:
				(n as Node3D).visible = was.get(n, true)
			else:
				was[n] = (n as Node3D).visible
				(n as Node3D).visible = false
		elif kind == "SubViewport":
			if on:
				(n as SubViewport).render_target_update_mode = was.get(n, SubViewport.UPDATE_WHEN_VISIBLE)
			else:
				was[n] = (n as SubViewport).render_target_update_mode
				(n as SubViewport).render_target_update_mode = SubViewport.UPDATE_DISABLED
		elif script:                                   # (a script: only its own callbacks, never its children's)
			if on:
				var w: Array = was.get(n, [true, true])
				n.set_process(w[0])
				n.set_physics_process(w[1])
			else:
				was[n] = [n.is_processing(), n.is_physics_processing()]
				n.set_process(false)
				n.set_physics_process(false)
		else:
			if on:
				n.process_mode = was.get(n, Node.PROCESS_MODE_INHERIT)
			else:
				was[n] = n.process_mode
				n.process_mode = Node.PROCESS_MODE_DISABLED


## (testing) --mmcensus: the MultiMeshInstance3Ds by kind (their name without digits, and their parent's), how many,
## their instances, how many are visible and in range of the camera.
func _census() -> void:
	var tree := get_tree()
	await tree.create_timer(35.0).timeout
	var cam := get_viewport().get_camera_3d()
	var by := {}
	var re := RegEx.create_from_string("[0-9_\\-]+$")
	for n in tree.root.find_children("*", "MultiMeshInstance3D", true, false):
		var m := n as MultiMeshInstance3D
		var mesh: Mesh = m.multimesh.mesh if m.multimesh else null
		var mn := "none"
		if mesh:
			mn = mesh.resource_name if mesh.resource_name != "" else (mesh.resource_path.get_file() if mesh.resource_path != "" else "%s(%d surf)" % [mesh.get_class(), mesh.get_surface_count()])
		var key := "%s/%s · %s" % [re.sub(str(m.get_parent().name), "", true), re.sub(str(m.name), "", true), mn]
		if not by.has(key):
			by[key] = [0, 0, 0, 0]
		var c: Array = by[key]
		c[0] += 1
		c[1] += m.multimesh.visible_instance_count if m.multimesh and m.multimesh.visible_instance_count >= 0 else (m.multimesh.instance_count if m.multimesh else 0)
		if m.is_visible_in_tree():
			c[2] += 1
			if cam and (m.visibility_range_end <= 0.0 or cam.global_position.distance_to(m.global_position) < m.visibility_range_end + 300.0):
				c[3] += 1
	var keys := by.keys()
	keys.sort_custom(func(a, b): return by[a][0] > by[b][0])
	for k in keys.slice(0, 40):
		print("MMCENSUS %-46s nodes %6d  instances %8d  visible %6d  near %6d" % [k, by[k][0], by[k][1], by[k][2], by[k][3]])
	tree.quit()


static func _tris(mesh: Mesh) -> int:
	if mesh == null:
		return 0
	var n := 0
	for i in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(i)
		var idx = arr[Mesh.ARRAY_INDEX]
		n += (idx.size() if idx != null and idx.size() > 0 else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return n


## (testing) --tricensus: the triangles in view range of the camera, by mesh: copies × triangles, and how many of
## those also cast shadows (drawn again for the sun's shadow). Largest first.
func _tri_census() -> void:
	var tree := get_tree()
	var wait := 35.0
	for a in OS.get_cmdline_user_args():             # --tricensus=N: after N seconds (default 35)
		if a.begins_with("--tricensus="):
			wait = float(a.get_slice("=", 1))
	await tree.create_timer(wait).timeout
	var cam := get_viewport().get_camera_3d()
	var cp := cam.global_position
	var by := {}
	var cache := {}
	var total := 0
	var total_sh := 0
	for n in tree.root.find_children("*", "GeometryInstance3D", true, false):
		var gi := n as GeometryInstance3D
		if not gi.is_visible_in_tree():
			continue
		var mesh: Mesh = null
		var copies := 1
		if gi is MultiMeshInstance3D:
			var mm := (gi as MultiMeshInstance3D).multimesh
			if mm == null:
				continue
			mesh = mm.mesh
			copies = mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
		elif gi is MeshInstance3D:
			mesh = (gi as MeshInstance3D).mesh
		if mesh == null:
			continue
		var d := cp.distance_to(gi.global_transform * gi.get_aabb().get_center())   # (as the engine measures a visibility range)
		if gi.visibility_range_end > 0.0 and d > gi.visibility_range_end:
			continue
		if d < gi.visibility_range_begin:
			continue
		if not cache.has(mesh):
			cache[mesh] = _tris(mesh)
		var t: int = cache[mesh] * copies
		var nm := str(gi.get_meta("layer")) if gi.has_meta("layer") else \
			mesh.resource_name if mesh.resource_name != "" else (mesh.resource_path.get_file() if mesh.resource_path != "" else "%s:%s" % [gi.get_parent().name.left(10), gi.name.left(18)])
		var shadow := gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var only := gi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		if not by.has(nm):
			by[nm] = [0, 0, 0, cache[mesh]]
		by[nm][0] += 0 if only else t
		by[nm][1] += t if shadow else 0
		by[nm][2] += copies
		total += 0 if only else t
		total_sh += t if shadow else 0
	var keys := by.keys()
	keys.sort_custom(func(a, b): return by[a][0] + by[a][1] > by[b][0] + by[b][1])
	print("TRICENSUS in range: %d k triangles drawn, %d k more for shadows" % [total / 1000, total_sh / 1000])
	for k in keys.slice(0, 35):
		print("TRICENSUS %-44s %7d k  shadow %7d k  copies %6d  each %6d" % [k.left(44), by[k][0] / 1000, by[k][1] / 1000, by[k][2], by[k][3]])
	tree.quit()


func _run() -> void:
	var tree := get_tree()
	if " ".join(OS.get_cmdline_user_args()).contains("--tricensus"):
		await _tri_census()
		return
	if "--mmcensus" in OS.get_cmdline_user_args():
		await _census()
		return
	var wait := 40.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--nodesweep="):
			wait = float(a.get_slice("=", 1))
	await tree.create_timer(wait).timeout
	var groups := {}
	for n in tree.root.find_children("*", "", true, false):
		if n == self or n == city:                     # (the city itself: its callbacks are timed as "script city_test.gd")
			if n == city:
				pass
			else:
				continue
		for k in KINDS:
			if n.is_class(k) and not (k == "MeshInstance3D" and n.is_class("MultiMeshInstance3D")):
				if not groups.has(k):
					groups[k] = []
				groups[k].append(n)
				break
		var sc: Script = n.get_script()
		if sc != null and (n.is_processing() or n.is_physics_processing()):
			var key := "script " + (sc.resource_path.get_file() if sc.resource_path != "" else n.get_class())
			if not groups.has(key):
				groups[key] = []
			groups[key].append(n)
	var base0: Vector3 = await _frame_ms(3.0)
	print("NODESWEEP base: frame %.1f ms, process %.1f, physics %.1f · %d objects, %d draws" % [base0.x, base0.y, base0.z,
		int(Performance.get_monitor(Performance.OBJECT_COUNT)), int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))])
	for k in groups:
		print("NODESWEEP count %-28s %d" % [k, groups[k].size()])
	var out: Array = []
	for k in groups:
		var d: Array = []
		for rep in 3:
			var base: Vector3 = await _frame_ms(1.5)
			var was := {}
			_off(groups[k], k.trim_prefix("script "), false, was, k.begins_with("script "))
			await tree.create_timer(0.3).timeout
			var off: Vector3 = await _frame_ms(1.5)
			_off(groups[k], k.trim_prefix("script "), true, was, k.begins_with("script "))
			await tree.create_timer(0.3).timeout
			d.append(base - off)
		d.sort_custom(func(a, b): return a.x < b.x)
		var med: Vector3 = d[1]
		out.append([k, groups[k].size(), med])
		print("NODESWEEP %-34s ×%-5d frame −%6.1f  process −%6.1f  physics −%5.1f ms" % [k, groups[k].size(), med.x, med.y, med.z])
	out.sort_custom(func(a, b): return a[2].x > b[2].x)
	print("NODESWEEP ---- largest first (the median frame, wall clock) ----")
	for o in out.slice(0, 25):
		print("NODESWEEP %-34s ×%-5d frame %6.1f  process %6.1f  physics %5.1f ms" % [o[0], o[1], o[2].x, o[2].y, o[2].z])
	tree.quit()
