extends Node
## Can he sign? (the user, 2026-12-26: "i can't sign here", the scooter loan slip.) Waits for a "sign" task to be up,
## then drags the mouse through its box as real input would, and prints what took the events and how much ink went down.
## (--signprobe with --story; "SIGNPROBE ...")
var city: Node
var _t := 0.0
var _done := false


func _process(dt: float) -> void:
	_t += dt
	if _t > 90.0:
		print("SIGNPROBE timeout: no sign task came up")
		get_tree().quit()
		return
	if _done or city.story == null:
		return
	var tk = city.story.get("tasks")
	if tk == null or not tk.visible or str(tk.get("kind")) != "sign":
		return
	_done = true
	await get_tree().create_timer(1.5).timeout
	var box: Rect2 = tk._sign_box()
	var gp: Vector2 = tk.get_global_transform_with_canvas() * box.get_center()
	print("SIGNPROBE up: box=%s global=%s mouse_mode=%d tasks_filter=%d" % [box, gp, Input.mouse_mode, tk.mouse_filter])
	var hov = get_viewport().gui_get_hovered_control() if get_viewport().has_method("gui_get_hovered_control") else null
	_move(gp + Vector2(-120, 0))
	await get_tree().process_frame
	_press(gp + Vector2(-120, 0), true)
	for i in 24:
		_move(gp + Vector2(-120 + i * 10, sin(i * 0.8) * 20.0))
		await get_tree().process_frame
	_press(gp + Vector2(120, 0), false)
	await get_tree().process_frame
	hov = get_viewport().gui_get_hovered_control() if get_viewport().has_method("gui_get_hovered_control") else null
	_list(get_tree().root, gp)
	print("SIGNPROBE tasks rect=%s in_tree_visible=%s parent=%s psize=%s" % [tk.get_global_rect(), tk.is_visible_in_tree(), tk.get_parent().get_path(), (tk.get_parent() as Control).size])
	print("SIGNPROBE after: ink=%.0f strokes=%d mouse_mode=%d hovered=%s" % [float(tk.get("_ink")), (tk.get("strokes") as Array).size(),
			Input.mouse_mode, (str(hov.get_path()) + " filter=" + str(hov.mouse_filter)) if hov else "none"])
	var sb: Vector2 = tk.get_global_transform_with_canvas() * (tk._button(1, 2) as Rect2).get_center()
	_move(sb)
	_press(sb, true)
	await get_tree().process_frame
	_press(sb, false)
	await get_tree().create_timer(1.0).timeout
	print("SIGNPROBE submitted: tasks visible=%s" % tk.visible)
	get_tree().quit()


func _move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) else 0
	get_viewport().push_input(e)


func _press(p: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = p
	e.global_position = p
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	get_viewport().push_input(e)


func _list(n: Node, p: Vector2) -> void:
	if n is Control and (n as Control).is_visible_in_tree() and (n as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE \
			and (n as Control).get_global_rect().has_point(p):
		var cl = n.get_parent()
		while cl and not (cl is CanvasLayer):
			cl = cl.get_parent()
		print("SIGNPROBE under: %s filter=%d layer=%s" % [n.get_path(), (n as Control).mouse_filter, str(cl.layer) if cl else "-"])
	for c in n.get_children():
		_list(c, p)
