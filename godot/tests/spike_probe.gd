extends Node
## Where a frame's main-thread time goes, by the city's parts (--spikeprobe on city_test.tscn): a marker after each
## top-level part, in the process and physics orders, stamps the time; the gaps are the parts. Spike frames (over
## 90 ms) print their three biggest; at the end, each part's average and worst. "SPIKE" lines.
var city: Node
var _marks: Array = []          # [marker, name]
var _stamps := {}               # name → usec, this frame (process) / tick (physics)
var _sum := {}
var _worst := {}
var _n := 0
var _last_frame := 0
var _frame_parts := {}
var _start := 0


class Mark extends Node:
	var probe
	var label := ""
	var phys := false
	func _process(_dt: float) -> void:
		if not phys: probe._stamp(label)
	func _physics_process(_dt: float) -> void:
		if phys: probe._stamp(label)


func _ready() -> void:
	_go.call_deferred()


func _go() -> void:
	var wait := 50.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fcwait="):
			wait = float(a.get_slice("=", 1))
	await get_tree().create_timer(wait).timeout
	var kids := city.get_children().filter(func(c): return c != self)
	for phys in [false, true]:
		var first := Mark.new()
		first.probe = self
		first.phys = phys
		first.label = ("P:" if phys else "") + "<start>"
		first.process_priority = -1000000
		first.process_physics_priority = -1000000
		city.add_child(first)
		city.move_child(first, 0)
		var last := Mark.new()
		last.probe = self
		last.phys = phys
		last.label = ("P:" if phys else "") + "<end>"
		last.process_priority = 1000000
		last.process_physics_priority = 1000000
		city.add_child(last)
		for c in kids:
			var m := Mark.new()
			m.probe = self
			m.phys = phys
			m.label = ("P:" if phys else "") + String(c.name)
			m.process_priority = c.process_priority
			m.process_physics_priority = c.process_physics_priority
			city.add_child(m)
			city.move_child(m, c.get_index() + 1)
	_start = Time.get_ticks_msec()
	_last_frame = Time.get_ticks_usec()
	set_process(true)
	if "--spiketoggle" in OS.get_cmdline_user_args():
		_toggle_run()


var _toggles = null
## Each change on and off three times, 1.5 s each: the render's time (after process), and the whole frame.
func _toggle_run() -> void:
	var mmis: Array = []
	for g in get_tree().root.find_children("*", "MultiMeshInstance3D", true, false):
		if (g as Node3D).is_visible_in_tree():
			mmis.append(g)
	var sun: DirectionalLight3D = null
	for l in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
		if (l as Node3D).visible and (l as DirectionalLight3D).shadow_enabled:
			sun = l
	var vp := get_viewport()
	var sc := vp.scaling_3d_scale
	var big := 0
	for g in mmis:
		if (g as MultiMeshInstance3D).multimesh and (g as MultiMeshInstance3D).multimesh.instance_count <= 2:
			big += 1
	print("SPIKE %d street batches (MultiMeshInstance3D), %d of them with 1-2 instances" % [mmis.size(), big])
	var by := {}
	for g in mmis:
		var mm: MultiMesh = (g as MultiMeshInstance3D).multimesh
		if mm == null or mm.instance_count > 2:
			continue
		var key := "%s | parent %s | mesh %s" % [String(g.name).rstrip("0123456789_@"), String(g.get_parent().name).rstrip("0123456789_@"), mm.mesh.resource_name if mm.mesh else "-"]
		by[key] = by.get(key, 0) + 1
	var ks := by.keys()
	ks.sort_custom(func(a, b): return by[a] > by[b])
	for k in ks.slice(0, 15):
		print("SPIKE   small batch %5d × %s" % [by[k], k])
	if "--census" in OS.get_cmdline_user_args():
		get_tree().quit()
		return
	_toggles = {
		"street batches hidden": func(on): for g in mmis: if is_instance_valid(g): g.visible = on,
		"no shadows": func(on): if sun: sun.shadow_enabled = on,
		"half resolution": func(on): vp.scaling_3d_scale = sc if on else sc * 0.5,
		"no 3D": func(on): vp.disable_3d = not on,
	}
	for nm in _toggles:
		var on_r: Array = []
		var off_r: Array = []
		for turn in 3:
			on_r.append(await _window(1.5))
			_toggles[nm].call(false)
			off_r.append(await _window(1.5))
			_toggles[nm].call(true)
		on_r.sort_custom(func(a, b): return a.y < b.y)
		off_r.sort_custom(func(a, b): return a.y < b.y)
		print("SPIKE %-24s render %5.1f → %5.1f ms, frame %5.1f → %5.1f ms" % [nm, on_r[1].x, off_r[1].x, on_r[1].y, off_r[1].y])
	get_tree().quit()


var _w_render := 0
var _w_frames := 0
var _w_time := 0.0
func _window(secs: float) -> Vector2:
	await get_tree().create_timer(0.4).timeout
	var r0: int = _sum.get("(after process: render, skeletons)", 0)
	var n0 := _n
	var t0 := Time.get_ticks_usec()
	await get_tree().create_timer(secs).timeout
	var frames := maxi(_n - n0, 1)
	return Vector2((_sum.get("(after process: render, skeletons)", 0) - r0) / 1000.0 / frames, (Time.get_ticks_usec() - t0) / 1000.0 / frames)


var _prev := 0
var _after := ""                 # the gap after an <end>: the physics engine's step, or the render's
func _stamp(label: String) -> void:
	var now := Time.get_ticks_usec()
	if label.ends_with("<start>"):
		if _after != "":
			_frame_parts[_after] = _frame_parts.get(_after, 0) + (now - _prev)
			_after = ""
		_prev = now
		return
	if label.ends_with("<end>"):
		_frame_parts[label] = _frame_parts.get(label, 0) + (now - _prev)
		_prev = now
		_after = "(after physics: the engine's step)" if label.begins_with("P:") else "(after process: render, skeletons)"
		return
	var d := now - _prev
	_prev = now
	_frame_parts[label] = _frame_parts.get(label, 0) + d


func _process(_dt: float) -> void:
	if _start == 0:
		return
	var now := Time.get_ticks_usec()
	var frame := (now - _last_frame) / 1000.0
	_last_frame = now
	var known := 0
	for k in _frame_parts:
		known += _frame_parts[k]
		_sum[k] = _sum.get(k, 0) + _frame_parts[k]
		_worst[k] = maxi(_worst.get(k, 0), _frame_parts[k])
	var rest := int(frame * 1000.0) - known
	_frame_parts["(render, engine, other)"] = rest
	_sum["(render, engine, other)"] = _sum.get("(render, engine, other)", 0) + rest
	_worst["(render, engine, other)"] = maxi(_worst.get("(render, engine, other)", 0), rest)
	_n += 1
	if frame > 90.0 and _n > 3:
		var ks := _frame_parts.keys()
		ks.sort_custom(func(a, b): return _frame_parts[a] > _frame_parts[b])
		print("SPIKE frame %.0f ms at %d s: %s" % [frame, (Time.get_ticks_msec() - _start) / 1000, ", ".join(ks.slice(0, 4).map(func(k): return "%s %.0f" % [k, _frame_parts[k] / 1000.0]))])
	_frame_parts.clear()
	if _toggles != null:
		return
	if Time.get_ticks_msec() - _start > 30000:
		var ks := _sum.keys()
		ks.sort_custom(func(a, b): return _sum[a] > _sum[b])
		print("SPIKE %d frames, %.1f ms a frame on average" % [_n, 30000.0 / _n])
		for k in ks.slice(0, 22):
			print("SPIKE   %-34s avg %6.2f ms   worst %6.1f ms" % [k, _sum[k] / 1000.0 / _n, _worst[k] / 1000.0])
		get_tree().quit()
