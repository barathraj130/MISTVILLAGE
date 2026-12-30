extends Node
## What a frame's time goes on, in the city as it's played (run it at the player's own window size): each thing
## switched off in turn and back on, the frame timed. (--framecost on city_test.tscn; not headless. "FRAMECOST" lines.)

const Fleet := preload("res://scripts/drive/fleet.gd")
var city: Node
var _draws := 0
var _n := 0


func _ready() -> void:
	_go.call_deferred()


func _go() -> void:
	var wait := 22.0
	for a in OS.get_cmdline_user_args():                 # (--fcwait=S: longer, once the city's loading is over)
		if a.begins_with("--fcwait="):
			wait = float(a.get_slice("=", 1))
	await get_tree().create_timer(wait).timeout
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var vp := get_viewport()
	print("FRAMECOST window %s, scale %.2f, %d vehicles" % [vp.get_visible_rect().size * vp.get_screen_transform().get_scale(), vp.scaling_3d_scale, city.traffic.vehicles.size()])
	var sun: DirectionalLight3D = null
	for l in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
		if (l as Node3D).visible and (l as DirectionalLight3D).shadow_enabled:
			sun = l
	var scale := vp.scaling_3d_scale
	var bodies := func(on: bool) -> void:
		for v in city.traffic.vehicles:
			if is_instance_valid(v["body"]):
				(v["body"] as Node3D).visible = on
	var people := func(on: bool) -> void:
		for v in city.traffic.vehicles:
			for nm in ["Driver", "Riders"]:
				var n := (v["body"] as Node).find_child(nm, true, false) as Node3D
				if n:
					n.visible = on
	var glass := func(on: bool) -> void:
		var m = Fleet._mats.get("clear")
		if m:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if on else BaseMaterial3D.TRANSPARENCY_DISABLED
	var env: Environment = null
	for we in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		if (we as WorldEnvironment).environment:
			env = (we as WorldEnvironment).environment
	var was_glow := env.glow_enabled if env else false
	var layers := get_tree().root.find_children("*", "CanvasLayer", true, false).filter(func(l): return l.visible)
	var subs := get_tree().root.find_children("*", "SubViewport", true, false).filter(func(x):
		return x.render_target_update_mode == SubViewport.UPDATE_ALWAYS or x.render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE)
	for l in layers:
		print("FRAMECOST layer %s (%s)" % [l.get_path(), l.get_script().resource_path if l.get_script() else ""])
	for x in subs:
		print("FRAMECOST view %s %s own world %s cameras %d" % [x.get_path(), x.size, x.own_world_3d, x.find_children("*", "Camera3D", true, false).size()])
	var mode3d := vp.scaling_3d_mode
	var things := {
		"no 2D layers": func(on): for l in layers: l.visible = on,
		"no small views": func(on): for x in subs: x.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED,
		"no glow": func(on): if env: env.glow_enabled = on and was_glow,
		"no 3D at all": func(on): vp.disable_3d = not on,
		"no upscaler": func(on): vp.scaling_3d_mode = mode3d if on else Viewport.SCALING_3D_MODE_BILINEAR,
		"no people": people, "glass solid": glass, "no traffic": bodies,
		"no shadows": func(on): if sun: sun.shadow_enabled = on,
		"half the resolution": func(on): vp.scaling_3d_scale = scale if on else scale * 0.5,
		"driver's seat": func(on):
			city.cam_mode = 0 if on else 1,
	}
	if "--spikes" in OS.get_cmdline_user_args():         # (each frame's main-thread time for 20 s: the slow ones, and when)
		var t0 := Time.get_ticks_msec()
		var all: Array = []
		var last := Time.get_ticks_usec()
		while Time.get_ticks_msec() - t0 < 20000:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			var pr := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
			var ph := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
			all.append((now - last) / 1000.0)
			if (now - last) / 1000.0 > 70.0:
				print("FRAMECOST spike at %6d ms: frame %.0f ms (process %.0f, physics %.0f)" % [Time.get_ticks_msec() - t0, (now - last) / 1000.0, pr, ph])
			last = now
		all.sort()
		print("FRAMECOST frames %d: median %.1f ms, 90%% %.1f, 99%% %.1f, worst %.1f" % [all.size(), all[all.size() / 2], all[int(all.size() * 0.9)], all[int(all.size() * 0.99)], all[-1]])
		print("FRAMECOST done")
		get_tree().quit()
		return
	if "--cpu" in OS.get_cmdline_user_args():            # (the main thread: each part of the city stopped, by turns)
		var parts := {}
		for c in city.get_children():
			if c is Node and c != self and not c is CanvasLayer and c.process_mode != Node.PROCESS_MODE_DISABLED:
				parts["stop %s" % c.name] = [c]
		var anims: Array = get_tree().root.find_children("*", "AnimationMixer", true, false)
		parts["stop every animation (%d)" % anims.size()] = anims
		var skels: Array = get_tree().root.find_children("*", "Skeleton3D", true, false)
		parts["stop every skeleton (%d)" % skels.size()] = skels
		var res := []
		for nm in parts:
			var list: Array = parts[nm]
			var was := list.map(func(n): return n.process_mode if is_instance_valid(n) else 0)
			var offs: Array = []
			var ons: Array = []
			for turn in 3:
				ons.append(await _cpu(0.7))
				for n in list:
					if is_instance_valid(n):
						n.process_mode = Node.PROCESS_MODE_DISABLED
				offs.append(await _cpu(0.7))
				for i in list.size():
					if is_instance_valid(list[i]):
						list[i].process_mode = was[i]
			offs.sort_custom(func(a, b): return a.x + a.y < b.x + b.y)
			ons.sort_custom(func(a, b): return a.x + a.y < b.x + b.y)
			res.append([nm, (ons[1].x + ons[1].y) - (offs[1].x + offs[1].y), ons[1], offs[1]])
		res.sort_custom(func(a, b): return a[1] > b[1])
		for r in res:
			print("FRAMECOST %-34s saves %5.1f ms  (process %.1f→%.1f, physics %.1f→%.1f)" % [r[0], r[1], r[2].x, r[3].x, r[2].y, r[3].y])
		print("FRAMECOST done")
		get_tree().quit()
		return
	if "--groups" in OS.get_cmdline_user_args():         # (what kind of thing in the 3D costs the GPU: each kind hidden, by turns)
		var groups := {}
		for g in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
			if not (g as Node3D).is_visible_in_tree():
				continue
			var key := _kind(g)
			if not groups.has(key):
				groups[key] = []
			groups[key].append(g)
		var keys := groups.keys()
		keys.sort_custom(func(a, b): return groups[a].size() > groups[b].size())
		var tests := {}
		for k in keys.slice(0, 14):
			var list: Array = groups[k]
			tests["hide %s (%d)" % [k, list.size()]] = func(on): for g in list: if is_instance_valid(g): g.visible = on
		if env:
			var bg := env.background_mode
			var fog := env.fog_enabled
			var vf := env.volumetric_fog_enabled
			tests["plain sky colour"] = func(on): env.background_mode = bg if on else Environment.BG_COLOR
			tests["no fog"] = func(on): env.fog_enabled = fog and on; env.volumetric_fog_enabled = vf and on
		tests["no shadows"] = things["no shadows"]
		tests["no 3D at all"] = things["no 3D at all"]
		tests["half the resolution"] = things["half the resolution"]
		for nm in tests:
			var offs: Array = []
			var ons: Array = []
			for turn in 3:
				ons.append(await _time(0.8))
				tests[nm].call(false)
				offs.append(await _time(0.8))
				tests[nm].call(true)
			offs.sort()
			ons.sort()
			print("FRAMECOST %-34s %6.1f ms off, %6.1f ms on: saves %5.1f" % [nm, offs[1], ons[1], ons[1] - offs[1]])
		print("FRAMECOST done")
		get_tree().quit()
		return
	if "--timeline" in OS.get_cmdline_user_args():       # (nothing changed: does it hold its rate?)
		var start := Time.get_ticks_msec()
		while Time.get_ticks_msec() - start < 45000:
			var m := await _time(1.7)
			print("FRAMECOST at %3d s  %.1f ms, draws %d, objects %d, video memory %d MB, nodes %d" % [Time.get_ticks_msec() / 1000, m,
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.OBJECT_COUNT),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
		print("FRAMECOST done")
		get_tree().quit()
		return
	if "--seat" in OS.get_cmdline_user_args():           # (the driver's seat against outside, by turns: draws and time)
		for turn in 6:
			city.cam_mode = turn % 2
			await get_tree().create_timer(0.5).timeout
			_draws = 0
			_n = 0
			var m := await _time(3.0)
			print("FRAMECOST %s: %.1f ms, %d draws a frame" % [["outside", "driver's seat"][turn % 2], m, _draws / maxi(_n, 1)])
		print("FRAMECOST done")
		get_tree().quit()
		return
	# (each against the frame as it is just before and after it: the machine's own load drifts)
	var plain := await _time(1.0)
	for nm in things:
		things[nm].call(false)
		var t := await _time(1.4)
		things[nm].call(true)
		var after := await _time(1.0)
		print("FRAMECOST %-20s %6.1f ms, against %.1f / %.1f as it is" % [nm, t, plain, after])
		plain = after
	print("FRAMECOST done")
	get_tree().quit()


## The main thread's process and physics time (ms), each frame's averaged over `secs`, after a moment to settle.
func _cpu(secs: float) -> Vector2:
	await get_tree().create_timer(0.25).timeout
	var p := 0.0
	var f := 0.0
	var n := 0
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < secs * 1e6:
		await get_tree().process_frame
		p += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		f += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		n += 1
	return Vector2(p / n, f / n)


## The median frame over `secs`, after a moment to settle.
func _time(secs: float) -> float:
	await get_tree().create_timer(0.3).timeout
	var ms: Array = []
	var t0 := Time.get_ticks_usec()
	var last := t0
	while last - t0 < secs * 1e6:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		_draws += int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		_n += 1
		ms.append((now - last) / 1000.0)
		last = now
	ms.sort()
	return ms[ms.size() / 2]


## A thing's kind, by its name or the first named parent: digits and Godot's @ names left out.
func _kind(n: Node) -> String:
	var at := n
	for i in 4:
		var nm := String(at.name)
		if not nm.begins_with("@"):
			var r := RegEx.create_from_string("[0-9_@\\-]+$")
			nm = r.sub(nm, "")
			if nm.length() > 1:
				var pn := String(at.get_parent().name) if at.get_parent() else ""
				return nm if at == n else "%s/%s" % [nm, String(n.get_class())]
		at = at.get_parent()
		if at == null:
			break
	return n.get_class()
