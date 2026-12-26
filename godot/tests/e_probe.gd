extends Node
## (testing, --eprobe=<mark>) The evening at home as a player has it: E by the mark in each home step (dinner at the
## kitchen), the dinner finished, the talk read on with E; at bedtime E by the mark again, and what the story does
## then ("EPROBE ..."). The user, 2026-12-26: "i typed e again and it goes to dinner again".
var city: Node
var mark := "kitchen"
var _t := 0.0
var _busy := false
var _pressed := {}
var _talk_t := 0.0


func _press() -> void:
	var k := InputEventKey.new()
	k.keycode = KEY_E
	k.physical_keycode = KEY_E
	k.pressed = true
	Input.parse_input_event(k)
	await get_tree().create_timer(0.25).timeout
	var u := k.duplicate() as InputEventKey
	u.pressed = false
	Input.parse_input_event(u)


func _process(dt: float) -> void:
	_t += dt
	if _t > 170.0:
		print("EPROBE timeout")
		get_tree().quit()
		return
	var st = city.story
	if st == null or _busy:
		return
	var d := str(st.cur.get("do", ""))
	if st.step >= 48:
		print("EPROBE reached step %d" % st.step)
		get_tree().quit()
		return
	if d == "talk":
		_talk_t += dt
		if _talk_t > 1.5:
			_talk_t = 0.0
			_press()
		return
	if st.tasks.visible and st.tasks.get("_away") and st.tasks.scene_meal and st.tasks.scene_meal.get("cam") != null:
		_busy = true
		await get_tree().create_timer(3.0).timeout
		print("EPROBE dinner on: finishing it")
		st.tasks.scene_meal._finish()
		await get_tree().create_timer(3.0).timeout
		_busy = false
		return
	if d != "home" or st.room == null or city.walker == null or st._in_task or st.t_step < 2.0:
		return
	var key := "%d" % st.step
	if int(_pressed.get(key, 0)) >= 1:
		return
	_pressed[key] = 1
	_busy = true
	var m: Node3D = st._mark(mark)
	print("EPROBE step %d visit %d of %d: E by %s" % [st.step, st._visit, (st.cur["visits"] as Array).size(), mark])
	if m:
		city.walker.spawn_at(m.global_position + Vector3.UP * 0.1, m.global_position + m.global_basis.z)
	await get_tree().create_timer(1.0).timeout
	print("EPROBE goal: %s" % str(st.goal.text).replace("\n", " | "))
	await _press()
	await get_tree().create_timer(4.0).timeout
	print("EPROBE after E: step %d %s visit %d in_task %s tasks %s kind %s meal3d %s" % [st.step, str(st.cur.get("do", "")), st._visit,
		str(st._in_task), str(st.tasks.visible), str(st.tasks.kind), str(st.tasks.scene_meal.get("cam") != null if st.tasks.scene_meal else false)])
	_busy = false
