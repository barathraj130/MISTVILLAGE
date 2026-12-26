extends Control
## The questioning (GAME_DESIGN.md §8.3): Karthik at the table across from the inspector, whose face fills the view
## above (story.gd's face-to-face camera); the table top is the lower part of the screen. The inspector puts things
## down one at a time as he speaks ("lines": each may bring an "exhibit"); then he waits for an answer, and the
## answer is what Karthik does:
##   show       drag his own phone from Selvi's tray (the delivery app's trips) up to the inspector and hold it
##              there, steady, until he takes it: the truth (told_truth). His hand shakes with his stress (life.gd):
##              over 85 the phone won't stay up, it slips back. Holding Space, he breathes, slowly, and it eases.
##   say        the one thing he can only say: "I was at home all night." (lied_home)
##   nothing    the inspector's patience runs out (his fingers drumming), and Karthik asks for a lawyer (kept_silent)
## Moving the mouse over a thing on the table brings it closer, to read.

signal said(line: Dictionary)
signal finished(result: Dictionary)

const Kit := preload("res://scripts/ui/ui_kit.gd")
const Hud := preload("res://scripts/ui/hud_style.gd")
const Doc := preload("res://scripts/ui/doc_kit.gd")
const PK := preload("res://scripts/ui/phone_kit.gd")
const WOOD := Color(0.36, 0.22, 0.12)
const WOOD2 := Color(0.3, 0.18, 0.1)
const PAPER := Color(0.96, 0.95, 0.9)
const INK := Color(0.1, 0.1, 0.14)

var lang := "en"
var life                                   # life.gd (stress: the shaking hand)
var skip := false
var choice := 0                             # (testing: 1 show, 2 say, 3 nothing)
var lines: Array = []
var font: Font
var _i := -1                                # the inspector's line now
var _line_t := 0.0
var _on_table: Array = []                   # exhibit ids, in the order they were put down
var _arrive := {}                           # id → 0..1 sliding in
var _waiting := false                       # all said: his answer now
var _wait_t := 0.0
var _drag := false
var _held := Vector2.ZERO                   # where his hand holds the phone
var _steady := 0.0                          # 0..1 held up there long enough
var _slip_t := 0.0
var _hover := ""
var _breath := 0.0                          # 0..1 one slow breath
var _t := 0.0
var _done := false
var _tap: AudioStreamPlayer

const PATIENCE := 28.0                      # seconds he'll wait in silence


func start(spec: Dictionary, language: String, testing: bool, pick: int) -> void:
	lang = language
	skip = testing
	choice = pick
	lines = spec.get("lines", [])
	font = Hud.font(500)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_i = -1
	_on_table.clear()
	_arrive.clear()
	_waiting = false
	_done = false
	_steady = 0.0
	visible = true
	if _tap == null:
		_tap = AudioStreamPlayer.new()
		_tap.stream = _knuckle()
		_tap.volume_db = -10.0
		add_child(_tap)
	_next_line()


func L(en: String, ta: String) -> String:
	return ta if lang == "ta" else en


func t_(d) -> String:
	if d is Dictionary:
		return str(d.get(lang, d.get("en", "")))
	return str(d)


func _next_line() -> void:
	_i += 1
	_line_t = 0.0
	if _i >= lines.size():
		_waiting = true
		_wait_t = 0.0
		return
	var ln: Dictionary = lines[_i]
	if ln.has("exhibit"):
		_on_table.append(str(ln["exhibit"]))
		_arrive[str(ln["exhibit"])] = 0.0
	said.emit(ln)


# ---- layout ----
## The table in three: his answer on the left (or, while the inspector speaks, how to go on), the exhibits in the
## middle, Selvi's tray with his phone on the right. Nothing overlaps whatever the window (the user, 2026-12-16).
func _k() -> float:
	return Hud.s(self)


func _top() -> float:
	return get_viewport_rect().size.y * 0.56


func _left_col() -> Rect2:
	var vs := get_viewport_rect().size
	var k := _k()
	var w := clampf(vs.x * 0.24, 300.0 * k, 430.0 * k)
	return Rect2(32.0 * k, _top() + 26.0 * k, w, vs.y - _top() - 52.0 * k)


func _tray() -> Rect2:
	var vs := get_viewport_rect().size
	var k := _k()
	var h := minf(vs.y - _top() - 70.0 * k, 330.0 * k)
	var w := h * 0.74
	return Rect2(vs.x - 36.0 * k - w, _top() + 30.0 * k, w, h)


func _ex_rect(id: String) -> Rect2:
	var k := _k()
	var lc := _left_col()
	var x0 := lc.end.x + 40.0 * k
	var x1 := _tray().position.x - 40.0 * k
	var i := _on_table.find(id)
	var n := maxi(_on_table.size(), 3)
	var gap := 26.0 * k
	var hmax := get_viewport_rect().size.y - _top() - 80.0 * k
	var w := minf(minf(250.0 * k, ((x1 - x0) - gap * (n - 1)) / n), hmax / 1.22)
	var start := (x0 + x1) * 0.5 - (n * w + (n - 1) * gap) * 0.5
	var y := _top() + 44.0 * k - (1.0 - _ease(float(_arrive.get(id, 1.0)))) * 120.0 * k
	var tilt: float = [-1.0, 0.5, -0.4, 0.8][i % 4] * 4.0 * k     # (put down by hand: not quite in a row)
	return Rect2(start + i * (w + gap), y + tilt, w, w * 1.22)


func _phone_rect(p: Vector2) -> Rect2:
	var t := _tray()
	var h := t.size.y * 0.8
	return Rect2(p - Vector2(h * 0.25, h * 0.5), Vector2(h * 0.5, h))


func _own_phone_home() -> Vector2:
	return _tray().get_center()


func _show_zone() -> Rect2:
	var vs := get_viewport_rect().size
	var k := _k()
	return Rect2(vs.x * 0.5 - 180.0 * k, _top() - 230.0 * k, 360.0 * k, 250.0 * k)


func _answer_panel() -> Rect2:
	var lc := _left_col()
	var k := _k()
	lc.size.y = minf(lc.size.y, (318.0 if _breath > 0.0 or _stress() > 60.0 else 272.0) * k)   # (as tall as what's in it)
	return lc


func _say_btn() -> Rect2:
	var ap := _answer_panel()
	var k := _k()
	return Rect2(ap.position.x + 18.0 * k, ap.position.y + 150.0 * k, ap.size.x - 36.0 * k, 50.0 * k)


func _ease(x: float) -> float:
	return 1.0 - pow(1.0 - clampf(x, 0.0, 1.0), 3.0)


# ---- the hands ----
func _stress() -> float:
	return float(life.stress) if life else 50.0


func _shake() -> Vector2:
	var a := maxf(0.0, _stress() - 40.0) * 1.3
	return Vector2(sin(_t * 21.0) + 0.6 * sin(_t * 47.0 + 1.0), cos(_t * 17.0) + 0.6 * sin(_t * 39.0)) * a * 0.5


func _phone_pos() -> Vector2:
	if _drag:
		return _held + _shake()
	return _own_phone_home()


func _gui_input(e: InputEvent) -> void:
	if _done:
		return
	if e is InputEventMouseMotion:
		_held = e.position
		_hover = ""
		for id in _on_table:
			if _ex_rect(id).has_point(e.position):
				_hover = id
	if not _waiting:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and _line_t > 0.6:
			_next_line()                                 # (a click, like Enter: he goes on)
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			if _phone_rect(_own_phone_home()).grow(8.0).has_point(e.position):
				_drag = true
				_held = e.position
			elif _say_btn().has_point(e.position):
				_finish("lied_home")
		elif _drag:
			_drag = false
			_steady = 0.0
	accept_event()


func _unhandled_key_input(e: InputEvent) -> void:
	if not visible or _done or not (e is InputEventKey) or not e.pressed or e.echo:
		return
	if not _waiting and (e.keycode == KEY_ENTER or e.keycode == KEY_KP_ENTER) and _line_t > 0.4:
		_next_line()
		get_viewport().set_input_as_handled()


func _process(dt: float) -> void:
	if not visible or _done:
		return
	_t += dt
	_line_t += dt
	for id in _arrive:
		_arrive[id] = minf(float(_arrive[id]) + dt * 2.5, 1.0)
	if not _waiting and skip and _line_t > 1.0:
		_next_line()
	if _waiting:
		_wait_t += dt
		if Input.is_key_pressed(KEY_SPACE):            # a slow breath in, and out: it eases him
			_breath = minf(_breath + dt / 4.0, 1.0)
			if life:
				life.stress = maxf(float(life.stress) - dt * 3.0, 0.0)
		else:
			_breath = maxf(_breath - dt, 0.0)
		if skip:
			_test_pick(dt)
		if _drag:
			var held_at := _phone_pos()
			if _stress() > 85.0:                           # his hand won't hold it up
				_slip_t += dt
				if _slip_t > 1.2:
					_slip_t = 0.0
					_drag = false
					_steady = 0.0
			elif _show_zone().has_point(held_at):
				_steady += dt / 2.2
				_wait_t = 0.0
				if _steady >= 1.0:
					_finish("told_truth")
			else:
				_steady = maxf(_steady - dt, 0.0)
		elif _wait_t > PATIENCE * 0.45 and fmod(_wait_t, 0.5) < dt:   # his fingers on the table
			_tap.play()
		if _wait_t > PATIENCE:
			_finish("kept_silent")
	queue_redraw()


func _test_pick(dt: float) -> void:
	if _wait_t < 1.5:
		return
	match choice:
		1:
			_drag = true
			_held = _show_zone().get_center()
		2:
			_finish("lied_home")
		3:
			_wait_t += dt * 20.0                        # (the wait, quickly)


func _finish(flag: String) -> void:
	if _done:
		return
	_done = true
	_drag = false
	get_tree().create_timer(0.4).timeout.connect(func():
		visible = false
		finished.emit({flag: true}))


# ---- drawing ----
func _text(pos: Vector2, s: String, size: int, col: Color, w := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(font, pos, s, align, w, size, col)


func _draw() -> void:
	var vs := get_viewport_rect().size
	var top := _top()
	var k := _k()
	# the table top: the wood's grain, its near edge lit, the far edge under his elbows' shadow
	PK.rr_grad(self, Rect2(0, top, vs.x, vs.y - top + 40.0), 2.0, [Color(0.4, 0.25, 0.14), WOOD, WOOD2.darkened(0.15)])
	for i in 14:
		var y := top + (vs.y - top) * (i + 0.5) / 14.0
		var pts := PackedVector2Array()
		for j in 25:
			var x := vs.x * j / 24.0
			pts.append(Vector2(x, y + sin(j * 0.7 + i * 1.9) * 3.0 * k + sin(j * 0.23 + i) * 6.0 * k))
		draw_polyline(pts, Color(0.2, 0.11, 0.05, 0.28 if i % 3 else 0.45), maxf(1.0, 1.4 * k), true)
	draw_rect(Rect2(0, top - 7.0 * k, vs.x, 9.0 * k), Color(0.2, 0.12, 0.06))
	draw_rect(Rect2(0, top + 2.0 * k, vs.x, 2.0 * k), Color(0.6, 0.42, 0.26, 0.5))
	_draw_tray(k)
	for id in _on_table:
		if id != _hover:
			_draw_exhibit(id, _ex_rect(id), false)
	if _waiting:
		_draw_answer(k)
	else:
		_draw_going_on(k)
	if _hover != "":                                         # (brought close, to read: over everything but his hand)
		var r := _ex_rect(_hover)
		var big := Rect2(r.get_center() - r.size * 0.9, r.size * 1.8)
		big.position.y = clampf(big.position.y, 24.0 * k, vs.y - big.size.y - 16.0 * k)
		big.position.x = clampf(big.position.x, 16.0 * k, vs.x - big.size.x - 16.0 * k)
		_draw_exhibit(_hover, big, true)
	if _waiting and _drag:
		_draw_show_zone(k)
	_draw_own_phone(_phone_pos())
	if _waiting and _drag:
		var rr := _phone_rect(_phone_pos())
		var c := Vector2(rr.end.x + 34.0 * k, rr.get_center().y)          # (beside it: how long he's held it steady)
		draw_circle(c, 22.0 * k, Color(0, 0, 0, 0.45))
		draw_arc(c, 18.0 * k, 0, TAU, 40, Color(1, 1, 1, 0.18), 4.0 * k, true)
		draw_arc(c, 18.0 * k, -PI * 0.5, -PI * 0.5 + TAU * _steady, 40, Kit.AMBER, 4.0 * k, true)


## Selvi's steel tray: a pressed lip and a dull inner floor; his phone lies in it (or its place shows, held up).
func _draw_tray(k: float) -> void:
	var t := _tray()
	PK.rr(self, Rect2(t.position + Vector2(6, 10) * k, t.size), Color(0, 0, 0, 0.35), 16.0 * k)
	PK.rr_grad(self, t, 16.0 * k, [Color(0.78, 0.8, 0.83), Color(0.6, 0.62, 0.66), Color(0.5, 0.52, 0.56)])
	var floor_r := t.grow(-11.0 * k)
	PK.rr_grad(self, floor_r, 10.0 * k, [Color(0.46, 0.48, 0.52), Color(0.56, 0.58, 0.62), Color(0.6, 0.62, 0.66)])
	PK.rr(self, floor_r, Color(0, 0, 0, 0), 10.0 * k, Color(0.3, 0.31, 0.34, 0.6), 1.5 * k)
	for i in 5:                                              # (brushed steel)
		var y := floor_r.position.y + floor_r.size.y * (0.15 + i * 0.18)
		draw_line(Vector2(floor_r.position.x + 10.0 * k, y), Vector2(floor_r.end.x - 10.0 * k, y + 2.0 * k), Color(1, 1, 1, 0.06), 2.0 * k)
	if _drag:                                                # (where the phone lay)
		PK.rr(self, _phone_rect(_own_phone_home()), Color(0, 0, 0, 0.14), _phone_rect(_own_phone_home()).size.x * 0.16)
	Hud.text(self, Vector2(t.position.x - 20.0 * k, t.end.y + 22.0 * k), L("Selvi's tray · your phone", "செல்வியோட தட்டு · உங்க ஃபோன்"), 13.0 * k,
		Color(1, 0.93, 0.85, 0.7), 600, HORIZONTAL_ALIGNMENT_CENTER, t.size.x + 40.0 * k)


## While the inspector speaks: how to go on, and how to read what he puts down.
func _draw_going_on(k: float) -> void:
	if _on_table.is_empty():
		return
	var lc := _left_col()
	var y := lc.position.y + 14.0 * k
	var rows := [["Enter", L("go on", "அடுத்து")], [L("Mouse", "மவுஸ்"), L("point at a thing to read it", "படிக்க ஒண்ண சுட்டுங்க")]]
	for row in rows:
		var w := Hud.width_of(str(row[0]), 13.0 * k, 700) + 22.0 * k
		var cap := Rect2(lc.position.x, y, w, 30.0 * k)
		PK.rr(self, Rect2(cap.position + Vector2(0, 3.0 * k), cap.size), Color(0, 0, 0, 0.35), 7.0 * k)
		PK.rr(self, cap, Color(0.12, 0.12, 0.13, 0.9), 7.0 * k, Color(1, 1, 1, 0.14), k)
		Hud.text(self, Vector2(cap.position.x, cap.position.y + 20.0 * k), str(row[0]), 13.0 * k, Kit.INK, 700, HORIZONTAL_ALIGNMENT_CENTER, cap.size.x)
		Hud.text(self, Vector2(cap.end.x + 12.0 * k, cap.position.y + 20.0 * k), str(row[1]), 14.0 * k, Color(1, 0.95, 0.88, 0.85), 500)
		y += 42.0 * k


## His answer: three ways, each a row; the words he can say a button; how long the inspector will wait under
## "say nothing"; his breath at the foot when his hand shakes.
func _draw_answer(k: float) -> void:
	var ap := _answer_panel()
	Hud.panel(self, ap, k, 0.96)
	var x := ap.position.x + 18.0 * k
	var w := ap.size.x - 36.0 * k
	Hud.text(self, Vector2(x, ap.position.y + 30.0 * k), L("YOUR ANSWER", "உங்க பதில்"), 12.0 * k, Kit.AMBER, 800)
	Hud.text(self, Vector2(x, ap.position.y + 30.0 * k), L("he is waiting", "அவர் காத்திருக்கார்"), 12.0 * k, Kit.DIM, 500, HORIZONTAL_ALIGNMENT_RIGHT, w)
	# 1. show him
	var r1 := Rect2(x - 6.0 * k, ap.position.y + 44.0 * k, w + 12.0 * k, 66.0 * k)
	var near := _drag or _phone_rect(_own_phone_home()).grow(8.0).has_point(_held)
	if near:
		PK.rr(self, r1, Color(Kit.AMBER, 0.12), 8.0 * k, Color(Kit.AMBER, 0.5), k)
	_icon(Rect2(x, r1.position.y + 13.0 * k, 40.0 * k, 40.0 * k), "phone", k)
	Hud.text(self, Vector2(x + 54.0 * k, r1.position.y + 29.0 * k), L("Show him your phone", "உங்க ஃபோன காட்டுங்க"), 16.0 * k, Kit.INK, 700)
	Hud.text(self, Vector2(x + 54.0 * k, r1.position.y + 50.0 * k), L("Drag it from the tray to him; hold it steady", "தட்டிலிருந்து இழுத்து அவர்கிட்ட அசையாம பிடிங்க"),
		12.5 * k, Kit.DIM, 500, HORIZONTAL_ALIGNMENT_LEFT, w - 54.0 * k)
	# 2. say it
	var sb := _say_btn()
	Hud.text(self, Vector2(x, sb.position.y - 10.0 * k), L("OR SAY IT", "அல்லது சொல்லுங்க"), 11.0 * k, Hud.fade(Kit.DIM, 0.9), 700)
	Kit.button(self, sb, "“" + L("I was at home, sir. All night.", "நான் வீட்லதான் இருந்தேன் சார். ராத்திரி முழுக்க.") + "”", k,
		Kit.state_of(sb, _held), "secondary")
	# 3. say nothing: his patience running down
	var y3 := sb.end.y + 22.0 * k
	_icon(Rect2(x, y3, 40.0 * k, 40.0 * k), "wait", k)
	Hud.text(self, Vector2(x + 54.0 * k, y3 + 17.0 * k), L("Say nothing", "பேசாம இருங்க"), 16.0 * k, Kit.INK, 700)
	var pat := clampf(1.0 - _wait_t / PATIENCE, 0.0, 1.0)
	Hud.text(self, Vector2(x + 54.0 * k, y3 + 17.0 * k), L("his patience", "அவர் பொறுமை"), 12.0 * k, Kit.DIM, 500, HORIZONTAL_ALIGNMENT_RIGHT, w - 54.0 * k)
	Kit.progress(self, Rect2(x + 54.0 * k, y3 + 30.0 * k, w - 54.0 * k, 5.0 * k), pat, k, Kit.GREY if pat > 0.45 else (Kit.AMBER if pat > 0.2 else Kit.RED))
	# his breath, when his hand shakes
	if _breath > 0.0 or _stress() > 60.0:
		var c := Vector2(x + 20.0 * k, ap.end.y - 26.0 * k)
		draw_circle(c, (8.0 + 9.0 * sin(_breath * PI)) * k, Color(0.7, 0.85, 1.0, 0.35))
		draw_arc(c, 17.0 * k, 0, TAU, 32, Color(0.7, 0.85, 1.0, 0.4), 1.5 * k, true)
		Hud.text(self, Vector2(x + 54.0 * k, c.y + 5.0 * k), L("Hold Space: breathe, his hand steadies", "Space அழுத்திப் பிடிங்க: மூச்சு, கை நிக்கும்"), 12.5 * k,
			Color(0.75, 0.87, 1.0, 0.9), 500, HORIZONTAL_ALIGNMENT_LEFT, w - 54.0 * k)


func _icon(r: Rect2, kind: String, k: float) -> void:
	PK.rr(self, r, Color(1, 1, 1, 0.07), 9.0 * k, Color(1, 1, 1, 0.1), k)
	var c := r.get_center()
	match kind:
		"phone":
			PK.rr(self, Rect2(c - Vector2(8, 13) * k, Vector2(16, 26) * k), Color(0, 0, 0, 0), 3.0 * k, Kit.INK, 1.6 * k)
			draw_line(c + Vector2(-3, 9) * k, c + Vector2(3, 9) * k, Kit.INK, 1.6 * k)
		"wait":
			draw_arc(c, 11.0 * k, 0, TAU, 32, Kit.INK, 1.6 * k, true)
			draw_line(c, c + Vector2(0, -7) * k, Kit.INK, 1.6 * k)
			draw_line(c, c + Vector2(5, 3) * k, Kit.INK, 1.6 * k)


func _draw_show_zone(k: float) -> void:
	var z := _show_zone()
	var on := z.has_point(_phone_pos())
	PK.rr(self, z, Color(1, 1, 1, 0.04 + 0.03 * sin(_t * 4.0)), 16.0 * k, Hud.fade(Kit.AMBER, 0.95 if on else 0.45), 2.0 * k)
	var lbl := L("Hold it up to him, steady", "அவர்கிட்ட நீட்டிப் பிடிங்க, அசையாம")
	var lw := Hud.width_of(lbl, 14.0 * k, 700) + 28.0 * k
	var pr := Rect2(z.get_center().x - lw * 0.5, z.position.y - 46.0 * k, lw, 30.0 * k)   # (above the phone held up)
	PK.rr(self, pr, Color(0.08, 0.08, 0.09, 0.85), 15.0 * k)
	Hud.text(self, Vector2(pr.position.x, pr.position.y + 20.0 * k), lbl, 14.0 * k, Kit.AMBER, 700, HORIZONTAL_ALIGNMENT_CENTER, pr.size.x)


## His own phone: the delivery app open on last night's trip (picked up 9:50 in Gandhipuram, delivered 10:20 in
## Saravanampatti, the customer's OTP taken): the alibi in his hand.
func _draw_own_phone(p: Vector2) -> void:
	var r := _phone_rect(p)
	var f := r.size.x / 132.0
	var rad := r.size.x * 0.16
	PK.rr(self, Rect2(r.position + Vector2(5, 9) * f, r.size), Color(0, 0, 0, 0.38), rad + 2.0)
	PK.rr(self, r, PK.BODY, rad, PK.RIM, 1.5 * f)
	var g := r.grow(-5.0 * f)
	PK.rr(self, g, Color(0.97, 0.965, 0.96), rad - 4.0 * f)
	var orange := Color(0.93, 0.38, 0.1)
	var hb := Rect2(g.position, Vector2(g.size.x, 46.0 * f))
	PK.rr(self, hb, orange, rad - 4.0 * f)
	draw_rect(Rect2(hb.position.x, hb.position.y + 20.0 * f, hb.size.x, hb.size.y - 20.0 * f), orange)
	Hud.text(self, Vector2(g.position.x + 10.0 * f, g.position.y + 14.0 * f), "10:41", 8.5 * f, Color(1, 1, 1, 0.9), 600)
	Hud.text(self, Vector2(g.position.x + 10.0 * f, g.position.y + 36.0 * f), "QuickBite", 13.0 * f, Color.WHITE, 800)
	Hud.text(self, Vector2(g.position.x, g.position.y + 36.0 * f), "Trips  ", 10.0 * f, Color(1, 1, 1, 0.85), 600, HORIZONTAL_ALIGNMENT_RIGHT, g.size.x - 6.0 * f)
	var x := g.position.x + 10.0 * f
	var y := hb.end.y + 20.0 * f
	Hud.text(self, Vector2(x, y), L("Trip", "பயணம்") + " #4471", 11.0 * f, INK, 800)
	var dl := L("Delivered", "டெலிவரி ஆச்சு")
	var dw := Hud.width_of(dl, 8.5 * f, 700) + 12.0 * f
	var chip := Rect2(x, y + 6.0 * f, dw, 15.0 * f)
	y += 16.0 * f
	PK.rr(self, chip, Color(0.16, 0.66, 0.38, 0.16), 7.5 * f)
	Hud.text(self, Vector2(chip.position.x, chip.position.y + 11.0 * f), dl, 8.5 * f, Color(0.1, 0.5, 0.28), 700, HORIZONTAL_ALIGNMENT_CENTER, chip.size.x)
	var stops := [[Color(0.16, 0.66, 0.38), "9:50 PM", L("Gandhipuram", "காந்திபுரம்")], [Color(0.9, 0.27, 0.24), "10:20 PM", L("Saravanampatti", "சரவணம்பட்டி")]]
	var sy := y + 26.0 * f
	for i in stops.size():
		var dot := Vector2(x + 5.0 * f, sy - 4.0 * f)
		if i == 0:
			for d in 6:
				draw_circle(dot + Vector2(0, (9.0 + d * 5.0) * f), 1.1 * f, Color(0.6, 0.6, 0.65))
		draw_circle(dot, 4.5 * f, stops[i][0])
		draw_circle(dot, 2.0 * f, Color.WHITE)
		Hud.text(self, Vector2(x + 16.0 * f, sy), str(stops[i][1]), 11.0 * f, INK, 700)
		Hud.text(self, Vector2(x + 16.0 * f, sy + 14.0 * f), str(stops[i][2]), 10.0 * f, Color(0.4, 0.4, 0.45), 500, HORIZONTAL_ALIGNMENT_LEFT, g.end.x - x - 20.0 * f)
		sy += 38.0 * f
	var otp := Rect2(x, g.end.y - 46.0 * f, g.size.x - 20.0 * f, 26.0 * f)
	PK.rr(self, otp, Color(0.92, 0.95, 0.93), 6.0 * f, Color(0.16, 0.66, 0.38, 0.5), f)
	Hud.text(self, Vector2(otp.position.x + 8.0 * f, otp.position.y + 17.0 * f), "OTP", 8.5 * f, Color(0.4, 0.4, 0.45), 700)
	Hud.text(self, Vector2(otp.position.x, otp.position.y + 18.0 * f), "5512 ✓", 12.0 * f, Color(0.1, 0.5, 0.28), 800, HORIZONTAL_ALIGNMENT_RIGHT, otp.size.x - 8.0 * f)
	PK.rr(self, Rect2(g.get_center().x - 18.0 * f, g.end.y - 9.0 * f, 36.0 * f, 3.0 * f), Color(0.1, 0.1, 0.12, 0.45), 1.5 * f)


## A thing the inspector put down: its card (sized to the table, or brought close), its exhibit tag tied on.
func _draw_exhibit(id: String, r: Rect2, close: bool) -> void:
	var k := r.size.x / 260.0
	PK.rr(self, Rect2(r.position + Vector2(5, 9) * k, r.size), Color(0, 0, 0, 0.4), 8.0 * k)
	match id:
		"workphone":                                       # his work phone, the message open
			var rad := 20.0 * k
			PK.rr(self, r, PK.BODY, rad, PK.RIM, 1.5 * k)
			var g := r.grow(-7.0 * k)
			PK.rr(self, g, Color(0.93, 0.94, 0.96), rad - 5.0 * k)
			var hb := Rect2(g.position, Vector2(g.size.x, 58.0 * k))
			PK.rr(self, hb, Color(1, 1, 1), rad - 5.0 * k)
			draw_rect(Rect2(hb.position.x, hb.end.y - 1.0 * k, hb.size.x, 1.0 * k), Color(0, 0, 0, 0.08))
			PK.avatar(self, hb.position + Vector2(30, 32) * k, 16.0 * k, "Raghavan")
			Hud.text(self, hb.position + Vector2(56, 30) * k, L("Raghavan sir", "ராகவன் சார்"), 15.0 * k, INK, 700)
			Hud.text(self, hb.position + Vector2(56, 47) * k, L("last seen 9:58 PM", "கடைசியா 9:58 PM"), 10.5 * k, Color(0.45, 0.45, 0.5), 500)
			Hud.text(self, Vector2(g.position.x, hb.end.y + 24.0 * k), L("Yesterday", "நேத்து"), 10.0 * k, Color(0.45, 0.45, 0.5), 600, HORIZONTAL_ALIGNMENT_CENTER, g.size.x)
			var b := Rect2(g.position.x + g.size.x * 0.3, hb.end.y + 40.0 * k, g.size.x * 0.66, 54.0 * k)
			PK.rr(self, b, Color(0.22, 0.52, 0.95), 14.0 * k)
			Hud.text(self, b.position + Vector2(12, 22) * k, L("I'll come with", "கார்ல"), 14.0 * k, Color.WHITE, 500)
			Hud.text(self, b.position + Vector2(12, 41) * k, L("the car.", "வரேன்."), 14.0 * k, Color.WHITE, 500)
			Hud.text(self, Vector2(b.position.x, b.end.y + 16.0 * k), "9:52 PM  ✓✓", 10.5 * k, Color(0.3, 0.5, 0.85), 600, HORIZONTAL_ALIGNMENT_RIGHT, b.size.x - 4.0 * k)
		"still":                                           # the camera's still, printed: the car at night, a man in a cap
			PK.rr(self, r, Color(0.95, 0.95, 0.93), 4.0 * k)
			_draw_cctv(r.grow(-10.0 * k), k)
		"slip":                                            # the withdrawal slip, his signature (doc_kit.gd's look)
			var green := Color(0.06, 0.33, 0.27)
			Kit.paper(self, r, k * 0.5, Color(0.9, 0.95, 0.9))
			draw_texture_rect(Doc._blotch_tex(), r, false, Color(1, 1, 1, 0.35))
			draw_rect(Rect2(r.position, Vector2(r.size.x, 5.0 * k)), green)
			var s := r.grow(-12.0 * k)
			draw_circle(s.position + Vector2(14, 24) * k, 13.0 * k, green)
			Doc.text(self, s.position + Vector2(1, 28) * k, "KN", 10.0 * k, Color(0.95, 0.97, 0.92), 800, HORIZONTAL_ALIGNMENT_CENTER, 26.0 * k)
			Doc.text(self, s.position + Vector2(34, 22) * k, L("KOVAI NAGAR CO-OP BANK", "கோவை நகர் கூட்டுறவு வங்கி"), 10.0 * k, green, 800)
			Doc.text(self, s.position + Vector2(34, 36) * k, L("CASH WITHDRAWAL SLIP", "பணம் எடுப்பு சீட்டு"), 9.0 * k, green, 700)
			Doc.text(self, s.position + Vector2(0, 66) * k, L("Account", "கணக்கு"), 9.0 * k, green, 600)
			Doc.hand(self, s.position + Vector2(50, 66) * k, L("Raghavan Developers", "ராகவன் டெவலப்பர்ஸ்"), 13.0 * k, Doc.PEN, 2)
			var ab := Rect2(s.position.x, s.position.y + 84.0 * k, s.size.x, 40.0 * k)
			draw_rect(ab, Color(1, 1, 1, 0.5))
			draw_rect(ab, green, false, 1.5 * k)
			Doc.text(self, ab.position + Vector2(8, 28) * k, "₹", 18.0 * k, green, 700)
			Doc.hand(self, ab.position + Vector2(30, 29) * k, "4,00,000/-", 22.0 * k, Doc.PEN, 3)
			var y := s.end.y - 40.0 * k
			Doc.signature(self, Vector2(s.position.x + 20.0 * k, y), s.size.x * 0.6, "Karthik M.", Doc.PEN, k)   # (as he signs everywhere)
			Doc.dots(self, Vector2(s.position.x, y + 12.0 * k), Vector2(s.end.x, y + 12.0 * k), k)
			Doc.text(self, Vector2(s.position.x, s.end.y), L("Signature of the authorised person: Karthik M.", "அதிகாரம் பெற்றவர்: கார்த்திக் ம."), 8.5 * k, green, 600)
			Doc.round_stamp(self, Vector2(s.end.x - 34.0 * k, s.position.y + 160.0 * k), 30.0 * k, "KOVAI NAGAR CO-OP BANK ★ PAID ★ ", ["PAID"], k * 0.6, Doc.VIOLET, 0.5)
		_:
			Kit.paper(self, r, k * 0.5)
	if id == _hover and not close:
		PK.rr(self, r.grow(5.0 * k), Color(0, 0, 0, 0), 10.0 * k, Kit.AMBER, 2.0 * k)
	var n := _on_table.find(id) + 1                       # the station's exhibit tag, tied on
	var label := L("EXH. %d", "சான்று %d") % n
	var tw := Hud.width_of(label, 11.0 * k, 700) + 16.0 * k
	var tag := Rect2(r.end.x - tw - 10.0 * k, r.position.y - 13.0 * k, tw, 24.0 * k)
	draw_line(Vector2(tag.position.x + 6.0 * k, tag.get_center().y), Vector2(tag.position.x - 10.0 * k, tag.position.y + 30.0 * k), Color(0.85, 0.82, 0.75), 1.5 * k)
	PK.rr(self, Rect2(tag.position + Vector2(1, 3) * k, tag.size), Color(0, 0, 0, 0.3), 3.0 * k)
	PK.rr(self, tag, Color(0.95, 0.9, 0.74), 3.0 * k, Color(0.55, 0.45, 0.3), k)
	draw_circle(Vector2(tag.position.x + 6.0 * k, tag.get_center().y), 2.2 * k, Color(0.55, 0.45, 0.3))
	Hud.text(self, Vector2(tag.position.x + 4.0 * k, tag.position.y + 16.5 * k), label, 11.0 * k, Color(0.25, 0.2, 0.15), 800,
		HORIZONTAL_ALIGNMENT_CENTER, tag.size.x)


## The Lawley Road camera's frame at 22:12: the street at night under one lamp, a white car coming, its lights
## on, a man in a cap at the wheel; grain, scan lines, the camera's own writing.
func _draw_cctv(s: Rect2, k: float) -> void:
	var w := s.size.x
	var h := s.size.y
	PK.rr_grad(self, s, 2.0, [Color(0.05, 0.06, 0.08), Color(0.1, 0.11, 0.13), Color(0.17, 0.18, 0.19)])
	var hz := s.position.y + h * 0.42
	for b in [[0.0, 0.2, 0.3], [0.18, 0.36, 0.24], [0.66, 0.8, 0.32], [0.8, 1.0, 0.22]]:   # the buildings along it
		draw_rect(Rect2(s.position.x + w * float(b[0]), hz - h * float(b[2]), w * (float(b[1]) - float(b[0])), h * float(b[2])), Color(0.08, 0.085, 0.1))
	draw_colored_polygon(PackedVector2Array([Vector2(s.position.x + w * 0.44, hz), Vector2(s.position.x + w * 0.56, hz),
		Vector2(s.end.x, s.end.y), Vector2(s.position.x, s.end.y)]), Color(0.2, 0.205, 0.21))
	for i in 4:                                              # the dashes down its middle
		var a := 0.12 + i * 0.22
		var b := a + 0.1
		var ya := hz + (s.end.y - hz) * a
		var yb := hz + (s.end.y - hz) * b
		draw_colored_polygon(PackedVector2Array([Vector2(s.get_center().x - w * 0.004 * (1 + a * 4), ya), Vector2(s.get_center().x + w * 0.004 * (1 + a * 4), ya),
			Vector2(s.get_center().x + w * 0.004 * (1 + b * 4), yb), Vector2(s.get_center().x - w * 0.004 * (1 + b * 4), yb)]), Color(0.55, 0.55, 0.5, 0.5))
	var lamp := Vector2(s.position.x + w * 0.16, s.position.y + h * 0.14)
	draw_line(lamp, Vector2(lamp.x, hz + h * 0.2), Color(0.25, 0.26, 0.28), 2.5 * k)
	draw_line(lamp, lamp + Vector2(w * 0.08, 0), Color(0.25, 0.26, 0.28), 2.0 * k)
	for i in 6:
		draw_circle(lamp + Vector2(w * 0.08, 3.0 * k), (6.0 + i * 9.0) * k, Color(1.0, 0.85, 0.55, 0.12 - i * 0.015))
	draw_circle(lamp + Vector2(w * 0.08, 3.0 * k), 4.0 * k, Color(1, 0.95, 0.8))
	# the car, coming: white, its lights on, the man at the wheel
	var cx := s.position.x + w * 0.52
	var cy := s.position.y + h * 0.68
	var cw := w * 0.42
	for side in [-1.0, 1.0]:                                 # the beams on the road
		var hl := Vector2(cx + side * cw * 0.34, cy + h * 0.02)
		draw_colored_polygon(PackedVector2Array([hl, hl + Vector2(side * w * 0.2 - w * 0.12, h * 0.34), hl + Vector2(side * w * 0.2 + w * 0.12, h * 0.34)]),
			Color(1, 0.95, 0.8, 0.1))
	var cab := PackedVector2Array([Vector2(cx - cw * 0.34, cy - h * 0.07), Vector2(cx - cw * 0.26, cy - h * 0.17), Vector2(cx + cw * 0.26, cy - h * 0.17),
		Vector2(cx + cw * 0.34, cy - h * 0.07)])
	draw_colored_polygon(cab, Color(0.7, 0.71, 0.7))
	var glass := PackedVector2Array([Vector2(cx - cw * 0.3, cy - h * 0.075), Vector2(cx - cw * 0.235, cy - h * 0.155), Vector2(cx + cw * 0.235, cy - h * 0.155),
		Vector2(cx + cw * 0.3, cy - h * 0.075)])
	draw_colored_polygon(glass, Color(0.09, 0.1, 0.12))
	var head := Vector2(cx - cw * 0.12, cy - h * 0.1)        # the driver (the right-hand seat, seen from the front: our left)
	draw_circle(head, h * 0.026, Color(0.03, 0.03, 0.035))
	draw_colored_polygon(PackedVector2Array([head + Vector2(-h * 0.03, -h * 0.012), head + Vector2(h * 0.03, -h * 0.012),
		head + Vector2(h * 0.048, -h * 0.002), head + Vector2(-h * 0.03, -h * 0.002)]), Color(0.02, 0.02, 0.025))   # the cap's peak
	draw_rect(Rect2(head.x - h * 0.035, head.y + h * 0.02, h * 0.07, h * 0.04), Color(0.03, 0.03, 0.035))
	PK.rr(self, Rect2(cx - cw * 0.5, cy - h * 0.075, cw, h * 0.11), Color(0.82, 0.82, 0.8), 6.0 * k)
	draw_rect(Rect2(cx - cw * 0.18, cy - h * 0.035, cw * 0.36, h * 0.03), Color(0.25, 0.26, 0.28))   # the grille
	for side in [-1.0, 1.0]:
		var hl := Vector2(cx + side * cw * 0.36, cy - h * 0.025)
		draw_circle(hl, 11.0 * k, Color(1, 0.96, 0.85, 0.25))
		draw_circle(hl, 5.5 * k, Color(1, 0.98, 0.92))
	draw_rect(Rect2(cx - cw * 0.46, cy + h * 0.035, cw * 0.14, h * 0.035), Color(0.06, 0.06, 0.07))   # the tyres
	draw_rect(Rect2(cx + cw * 0.32, cy + h * 0.035, cw * 0.14, h * 0.035), Color(0.06, 0.06, 0.07))
	# the camera's own: grain, scan lines, its writing
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 + int(_t * 12.0)
	for i in 140:
		draw_rect(Rect2(s.position + Vector2(rng.randf() * w, rng.randf() * h), Vector2(1.5, 1.5) * k), Color(1, 1, 1, rng.randf() * 0.09))
	var ly := s.position.y
	while ly < s.end.y:
		draw_line(Vector2(s.position.x, ly), Vector2(s.end.x, ly), Color(0, 0, 0, 0.14), 1.0)
		ly += 3.0 * k
	draw_circle(s.position + Vector2(13, 15) * k, 4.0 * k, Color(0.95, 0.2, 0.2, 0.6 + 0.4 * sin(_t * 5.0)))
	Hud.text(self, s.position + Vector2(22, 19) * k, "REC", 10.0 * k, Color(1, 1, 1, 0.9), 700)
	Hud.text(self, s.position + Vector2(0, 19) * k, "LAWLEY RD CAM-03", 10.0 * k, Color(1, 1, 1, 0.85), 600, HORIZONTAL_ALIGNMENT_RIGHT, w - 10.0 * k)
	Hud.text(self, Vector2(s.position.x + 10.0 * k, s.end.y - 9.0 * k), "22:12:41", 12.0 * k, Color(1, 1, 1, 0.95), 700)
	Hud.text(self, Vector2(s.position.x, s.end.y - 9.0 * k), "CH 03", 10.0 * k, Color(1, 1, 1, 0.7), 600, HORIZONTAL_ALIGNMENT_RIGHT, w - 10.0 * k)


static func _knuckle() -> AudioStreamWAV:
	var rate := 16000
	var data := PackedByteArray()
	var n := int(0.12 * rate)
	data.resize(n * 2)
	for i in n:
		var t := float(i) / rate
		var v := (sin(TAU * 210.0 * t) + randf_range(-0.6, 0.6)) * exp(-t * 60.0) * 0.6
		data.encode_s16(i * 2, clampi(int(v * 32767.0), -32768, 32767))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w
