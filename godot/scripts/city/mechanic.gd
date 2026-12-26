extends Node
## A mechanic who comes to him (the user, 2026-12-26: "if car / two wheeler get very damage make him to call mechanic
## and fix with fees"). Past 60 % on any side the screen says so; stopped (in it, or on foot beside it), K calls him,
## or "Roadside mechanic" in the phone's contacts. He names his price first (a call-out and the work, by the damage and the
## vehicle); cash or UPI, or what he hasn't got as a bill for the week (money.gd). Then he comes on his motorcycle,
## works beside it, and it's mended: the panels, the glass, the lamps, the pull of the engine.
## Not while the story has its own breakdown and its own mechanic (its "breakdown", "dial" and "find_map" steps).
##   --mechanictest[=kind]   wrecked, called, paid for, checked; pictures user://mechanic_*.jpg; quits

const Sfx := preload("res://scripts/audio/sfx.gd")
const Clips := preload("res://scripts/city/crowd_clips.gd")
const BAD := 0.6                      # told about it from here
const SOME := 0.2                     # and he'll come for this much
const STORY_OWN := ["breakdown", "dial", "find_map", "contact", "choose"]
const WORK_SECS := 7.0

signal mended(rupees: int)

var city
var _state := ""                      # "" | "ask" | "work"
var _label: Label
var _ui: Control
var _shade: ColorRect
var _k_down := false
var _told := 0.0
var _dialled_on := false


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 22
	add_child(layer)
	_shade = ColorRect.new()
	_shade.color = Color(0, 0, 0, 0)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_shade)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 20)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_label.add_theme_constant_override("outline_size", 7)
	_label.anchor_left = 0.0
	_label.anchor_right = 1.0
	_label.anchor_top = 0.7                             # (clear of the talk's box below)
	_label.anchor_bottom = 0.74
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_label)
	_ui = Control.new()
	_ui.visible = false
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_ui)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mechanictest"):
			_test.call_deferred(a.get_slice("=", 1) if a.contains("=") else "luxury_suv")


func L(en: String, ta: String) -> String:
	return ta if city.story and str(city.story.lang) == "ta" else en


func worst() -> float:
	var w := 0.0
	for z in city.car.damage:
		w = maxf(w, float(city.car.damage[z]))
	return 1.0 if city.car.burnt else w


## ₹: his call-out and the work.
func fee() -> int:
	var car = city.car
	var s := 0.0
	for z in car.damage:
		s += float(car.damage[z])
	s = clampf(s, 0.0, 2.0)
	var f := 150.0 + s * 600.0 if car.two_wheeler else 400.0 + s * 2000.0
	if str(car.vehicle).begins_with("luxury"):
		f *= 1.6
	if car.burnt:
		f *= 1.5
	return roundi(f / 10.0) * 10


## The story's own breakdown: Senthil's to mend.
func _story_has_it() -> bool:
	if city.story and city.story.playing() and str(city.story.cur.get("do", "")) in STORY_OWN:
		return true
	return city.get("garage") and not str(city.garage.current).is_empty() \
			and float(city.garage.vehicle(str(city.garage.current)).get("engine_k", 1.0)) < 0.05


## Can he be called now? (the vehicle his to have mended: he's in it, or standing by it)
func _by_it() -> bool:
	if city.car == null or city.fines == null or bool(city.indoors):
		return false
	if city.life and city.life.busy:
		return false
	if _story_has_it():
		return false
	if city.story and city.story.said and city.story.said.is_visible_in_tree():
		return false                                     # (someone's speaking)
	if city.phone and (bool(city.phone.is_open) or not city.phone.ringing.is_empty()):
		return false
	return city.walker == null or (city.walker as Node3D).global_position.distance_to(city.car.global_position) < 8.0


func _process(dt: float) -> void:
	if city == null or city.car == null:
		return
	if not _dialled_on and city.phone and city.phone.has_signal("dialled"):
		_dialled_on = true
		city.phone.dialled.connect(_dialled)
	_told = maxf(_told - dt, 0.0)
	_label.text = ""
	var k := Input.is_key_pressed(KEY_K)
	var hit := k and not _k_down
	_k_down = k
	if _state != "" or not _by_it():
		return
	var w := worst()
	if w < SOME:
		return
	var still := absf(float(city.car.speed)) < 1.0
	if w >= BAD:
		if still:
			_label.text = L("K: call a mechanic (about ₹%d)" % fee(), "K: மெக்கானிக்கை கூப்பிடு (சுமார் ₹%d)" % fee())
		elif _told <= 0.0:
			_told = 45.0
			city.hud.warn(L("Badly damaged. Stop and press K to call a mechanic.", "வண்டி ரொம்ப சேதம். நிறுத்தி K அழுத்தி மெக்கானிக்கை கூப்பிடு."), 5.0)
	if hit:
		if still:
			_ask()
		else:
			city.hud.warn(L("Stop first.", "முதல்ல நிறுத்து."), 2.0)


## Called from the phone's contacts.
func _dialled(c: Dictionary) -> void:
	if str(c.get("id", "")) != "road_mechanic" or _state != "":
		return
	var who := L("Mechanic", "மெக்கானிக்")
	if _story_has_it():
		city.hud.say(who, L("I'm tied up today, sir. Try your own mechanic.", "இன்னிக்கு வேலை அதிகம் சார். உங்க மெக்கானிக்கை கேளுங்க."), 4.0)
	elif not _by_it():
		city.hud.say(who, L("Stand by the vehicle and call me, sir. I'll have to see it.", "வண்டி பக்கத்துல நின்னு கூப்பிடுங்க சார். பாக்கணும்ல."), 4.0)
	elif worst() < SOME:
		city.hud.say(who, L("A scratch? That's nothing, sir. Drive on.", "கீறல் தானே சார்? ஒண்ணும் இல்ல, ஓட்டுங்க."), 4.0)
	elif absf(float(city.car.speed)) >= 1.0:
		city.hud.say(who, L("Stop somewhere first, sir. Then call.", "முதல்ல ஓரமா நிறுத்துங்க சார். அப்புறம் கூப்பிடுங்க."), 4.0)
	else:
		_ask()


func _btn(box: Control, t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_size_override("font_size", 18)
	b.custom_minimum_size = Vector2(0, 40)
	b.pressed.connect(cb)
	box.add_child(b)
	return b


func _ask() -> void:
	_state = "ask"
	city.car.linear_velocity = Vector3.ZERO
	for c in _ui.get_children():
		c.queue_free()
	_ui.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.08, 0.95)
	sb.border_color = Color(0.95, 0.65, 0.2)
	sb.border_width_top = 4
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(20)
	pc.add_theme_stylebox_override("panel", sb)
	pc.custom_minimum_size = Vector2(500, 0)
	pc.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	pc.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pc.grow_vertical = Control.GROW_DIRECTION_BOTH
	_ui.add_child(pc)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	pc.add_child(box)
	var rs := fee()
	var cash := maxi(int(city.fines.sim.money), 0)
	for t in [[L("Mechanic, on the phone", "மெக்கானிக், ஃபோனில்"), 15, Color(0.98, 0.75, 0.35)],
			[L("I'll come to you and put it right there. ₹%d, sir: the call-out and the work." % rs,
				"நான் அங்கேயே வந்து சரி பண்ணித் தரேன். ₹%d சார்: வர்றதுக்கும் வேலைக்கும்." % rs), 19, Color(0.94, 0.94, 0.94)],
			[L("You have ₹%d." % cash, "கையில் ₹%d." % cash), 15, Color(0.7, 0.72, 0.75)]]:
		var l := Label.new()
		l.text = t[0]
		l.add_theme_font_size_override("font_size", t[1])
		l.add_theme_color_override("font_color", t[2])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(l)
	var first: Button
	if cash >= rs:
		first = _btn(box, L("Come. Cash, ₹%d" % rs, "வாங்க. கேஷ், ₹%d" % rs), _work.bind(rs, "cash"))
		if not (city.money and bool(city.money.frozen)):
			_btn(box, L("Come. UPI, ₹%d" % rs, "வாங்க. UPI, ₹%d" % rs), _work.bind(rs, "upi"))
	else:                                              # (never stuck with a wreck: the rest within the week)
		first = _btn(box, L("Come. ₹%d now, ₹%d within a week" % [cash, rs - cash], "வாங்க. இப்போ ₹%d, ஒரு வாரத்துல ₹%d" % [cash, rs - cash]),
			_work.bind(rs, "later"))
	_btn(box, L("Not now", "இப்போ வேண்டாம்"), _close)
	first.grab_focus()


func _close() -> void:
	for c in _ui.get_children():
		c.queue_free()
	_ui.visible = false
	_state = ""
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(e: InputEvent) -> void:
	if _state == "ask" and e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
		_close()
		get_viewport().set_input_as_handled()


func _fade(to: float) -> void:
	var tw := create_tween()
	tw.tween_property(_shade, "color:a", to, 0.6)
	await tw.finished


## He comes, he works, it's paid for.
func _work(rs: int, how: String) -> void:
	_close()
	_state = "work"
	var car = city.car
	var kind := str(car.vehicle)
	var was_frozen: bool = car.freeze
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.freeze = true
	var w = city.walker
	if w:
		w.set_physics_process(false)
	await _fade(1.0)
	var set_node := _on_the_spot(car)
	await get_tree().create_timer(0.5).timeout
	await _fade(0.0)
	city.hud.say(L("Mechanic", "மெக்கானிக்"), L("Give me a little while, sir.", "கொஞ்ச நேரம் குடுங்க சார்."), 3.5)
	for i in 3:
		Sfx.play(city, "steel_clatter", car.global_position + Vector3.UP * 0.5, -14.0)
		await get_tree().create_timer(WORK_SECS / 3.0).timeout
	await _fade(1.0)
	if is_instance_valid(set_node):
		set_node.queue_free()
	if is_instance_valid(car) and str(car.vehicle) == kind:   # (still the same one under him)
		car.repair()
		if city.get("garage") and not str(city.garage.current).is_empty():
			city.garage.service(str(city.garage.current), 60.0)   # (what the crash took; the wear of years stays)
	_pay(rs, how)
	if city.story == null or not city.story.playing():   # (a chapter playing keeps its own time)
		city.fines.sim.minute = minf(float(city.fines.sim.minute) + 25.0, 1439.0)
	city.fines.save()
	car.freeze = was_frozen
	if w and is_instance_valid(w):
		w.set_physics_process(true)
	await _fade(0.0)
	city.hud.say(L("Mechanic", "மெக்கானிக்"), L("Done, sir. Lights, body, all right now. Go slowly.",
		"முடிஞ்சது சார். லைட், பாடி எல்லாம் சரி. மெதுவா போங்க."), 4.0)
	print("MECHANIC mended %s for ₹%d (%s); ₹%d left" % [kind, rs, how, int(city.fines.sim.money)])
	_state = ""
	mended.emit(rs)


func _pay(rs: int, how: String) -> void:
	if how == "upi" and city.money and city.money.pay_online(rs, "Mechanic"):
		return
	var paid: int = city.fines.pay(rs)
	if paid < rs and city.money:
		city.money.add_bill({"id": "mechanic_%d_%d" % [int(city.fines.sim.day), int(city.fines.sim.minute)], "kind": "other",
			"amount": rs - paid, "in_days": 7, "label": {"en": "The mechanic's work", "ta": "மெக்கானிக் வேலை"},
			"from": {"en": "Mechanic", "ta": "மெக்கானிக்"},
			"text": {"en": "₹%d still to pay, sir. Within the week is fine." % (rs - paid), "ta": "இன்னும் ₹%d பாக்கி சார். ஒரு வாரத்துல குடுங்க." % (rs - paid)}})


## The mechanic on one knee beside it, on the kerb side where he is seen, his motorcycle near.
func _on_the_spot(car) -> Node3D:
	var root := Node3D.new()
	city.add_child(root)
	var f: Vector3 = car.global_basis.z
	f = Vector3(f.x, 0.0, f.z).normalized()
	var left := Vector3.UP.cross(f)                     # (his side of the road: the kerb)
	var sp: Dictionary = car.SPECS[car.vehicle]
	var size := Vector3(float(sp.get("w", 1.85)), 0.0, float(sp.get("len", 4.6)))
	if sp.has("boxes"):                                  # (our own models: the body's box)
		size = sp["boxes"][0][0]
	var half := 1.0 if car.two_wheeler else size.z * 0.5
	var at: Vector3 = car.global_position + (left * 0.75 if car.two_wheeler else left * (size.x * 0.5 + 0.5) - f * half * 0.45)
	var man := (load("res://assets/people/crowd_m2.glb") as PackedScene).instantiate() as Node3D
	root.add_child(man)
	Clips.add(man, "m")
	man.global_position = _ground(at, car)
	var to: Vector3 = car.global_position
	man.look_at(Vector3(to.x, man.global_position.y, to.z), Vector3.UP)
	man.rotate_y(PI)                                     # (the people's models face their +Z)
	var aps := man.find_children("*", "AnimationPlayer", true, false)
	if not aps.is_empty():
		var ap := aps[0] as AnimationPlayer
		for n in ["crowd/KneelIdle", "KneelIdle", "Idle"]:
			if ap.has_animation(n):
				ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
				ap.play(n)
				break
	var bike := (load("res://assets/vehicles/bike_motorcycle_1.glb") as PackedScene).instantiate() as Node3D
	root.add_child(bike)
	bike.global_position = _ground(car.global_position + (f * 3.6 + left * 1.4 if car.two_wheeler else left * 2.0 - f * (half + 0.6)), car)
	bike.rotation.y = atan2(f.x, f.z) - PI * 0.5
	return root


func _ground(p: Vector3, car) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.5, p + Vector3.DOWN * 3.0)
	q.exclude = [car.get_rid()]
	var r: Dictionary = car.get_world_3d().direct_space_state.intersect_ray(q)
	return r["position"] if not r.is_empty() else Vector3(p.x, car.global_position.y - 0.5, p.z)


# ---- testing ----
func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("user://mechanic_%s.jpg" % n, 0.88)


func _story_test() -> void:
	var car = city.car
	var id := str(city.garage.current)
	var v: Dictionary = city.garage.vehicle(id)
	var k0 := float(v.get("engine_k", 1.0))
	var c0 := float(v.get("condition", 100.0))
	var step0: int = city.story.step
	car.set_lights(true)
	car.damage["front"] = 0.63
	car._apply_damage()
	city.fines.sim.money = 9000
	for i in 40:                                         # (till he's stopped and nobody's speaking)
		car.linear_velocity = Vector3.ZERO
		await get_tree().create_timer(0.5).timeout
		if not _label.text.is_empty():
			break
	print("MECHANICTEST story step %d %s, %s (%s), label: %s" % [step0, str(city.story.cur.get("do", "")), car.vehicle, id, _label.text])
	var rs := fee()
	if DisplayServer.get_name() != "headless":
		await _shot("story_1")
	await _key(KEY_K)
	await get_tree().create_timer(0.5).timeout
	if _state != "ask":
		print("MECHANICTEST story: not asked: FAIL")
	else:
		await _key(KEY_ENTER)
		await mended
		var k1 := float(v.get("engine_k", 1.0))
		var c1 := float(v.get("condition", 100.0))
		var ok: bool = worst() == 0.0 and int(city.fines.sim.money) == 9000 - rs and k1 == k0 and c1 >= c0 and city.story.step == step0 and not car.freeze
		print("MECHANICTEST story: fee %d, left %d, engine_k %.2f to %.2f, condition %.0f to %.0f, step %d, torque %.2f: %s" % [rs,
			int(city.fines.sim.money), k0, k1, c0, c1, city.story.step, float(car.torque_mul), "ok" if ok else "FAIL"])
	get_tree().quit()


func _key(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		await get_tree().create_timer(0.2).timeout


func _test(kind: String) -> void:
	var tree := get_tree()
	var look: bool = DisplayServer.get_name() != "headless"
	city.fines.persist = false                            # (his save left alone)
	await tree.create_timer(14.0).timeout
	var car = city.car
	if kind == "story":                                  # (with --story --storyfrom=N: the step's own vehicle, as he has it)
		await _story_test()
		return
	if str(car.vehicle) != kind:
		car.configure(kind)
		city._place_car(car.global_position)
	await tree.create_timer(3.0).timeout
	car.set_lights(true)
	if look:
		car.set_lights(false)
		await tree.create_timer(0.5).timeout
		await _shot(kind + "_0_unlit")
		car.set_lights(true)
		await tree.create_timer(0.5).timeout
		await _shot(kind + "_0_whole")
	car.damage["front"] = 1.0
	car.damage["left"] = 0.4
	car._apply_damage()
	var beams := func() -> int: return car._headlights.filter(func(l): return l.visible).size()
	print("MECHANICTEST %s wrecked: worst %.2f, lamps lit %d of %d, offered: %s" % [kind, worst(), beams.call(), car._headlights.size(), str(_by_it())])
	await tree.create_timer(1.5).timeout
	print("MECHANICTEST label: ", _label.text)
	if look:
		await _shot(kind + "_1_wrecked")
	for money in [100000, 500]:
		car.damage["front"] = 1.0
		if money == 500:                                 # (burnt out: no pull at all, and still he comes)
			car.burnt = true
		car._apply_damage()
		city.fines.sim.money = money
		var rs := fee()
		if money == 100000:                             # (the K key itself, then the panel's first button by Enter)
			await _key(KEY_K)
		else:                                           # (and the phone's contact)
			_dialled({"id": "road_mechanic"})
		await tree.create_timer(0.6).timeout
		print("MECHANICTEST asked by %s: %s" % ["K" if money == 100000 else "phone", "ok" if _state == "ask" and _ui.visible else "FAIL"])
		if look and money == 100000:
			await _shot(kind + "_2_ask")
		await _key(KEY_ENTER)
		if _state != "work":
			print("MECHANICTEST Enter did not call him: FAIL")
			break
		await tree.create_timer(4.0).timeout
		if look and money == 100000:
			await _shot(kind + "_3_work")
		await mended
		var owed := 0
		for b in city.money.bills:
			if str(b["id"]).begins_with("mechanic_"):
				owed += int(b["amount"])
		print("MECHANICTEST fee %d, had %d, left %d, owed %d, worst now %.2f, lamps %d, moves %s: %s" % [rs, money, int(city.fines.sim.money), owed,
			worst(), beams.call(), str(not car.freeze), "ok" if worst() == 0.0 and car.torque_mul > 0.05 and int(city.fines.sim.money) == maxi(money - rs, 0) and owed == maxi(rs - money, 0) else "FAIL"])
	tree.quit()
