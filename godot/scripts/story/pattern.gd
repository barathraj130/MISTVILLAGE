extends Control
## A phone with a pattern lock, held up to the light (story.gd, the "pattern" step; the user's puzzle list,
## 2026-12-14): the nine dots, and over them the grease a thumb leaves, the same strokes over and over, thickest
## where it starts. He draws a pattern with the mouse (press on a dot, through the others, let go). Wrong: it
## shakes, "Wrong pattern"; after three, his thought and the start shows a little plainer. Right: the phone opens on
## its messages (the "messages", one after another), then E, Enter or a click puts it down.

signal solved
signal closed

const Style := preload("res://scripts/ui/hud_style.gd")

var lang := "en"
var owner_name := ""
var answer: Array = []                    # the dots in order (0..8, row by row)
var messages: Array = []                  # [who, text]
var nudge := ""

var _path: Array = []
var _drawing := false
var _mouse := Vector2.ZERO
var _tries := 0
var _shake := 0.0
var _wrong := 0.0
var _open := false
var _t := 0.0


func L(en: String, ta: String) -> String:
	return ta if lang == "ta" else en


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func open(who: String, pattern: Array, msgs: Array, hint: String) -> void:
	owner_name = who
	answer = pattern
	messages = msgs
	nudge = hint
	_path.clear()
	_tries = 0
	_open = false
	_t = 0.0
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if get_parent():
		get_parent().move_child(self, -1)


func close() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()


func _phone() -> Rect2:
	var vs := get_viewport_rect().size
	var h := minf(vs.y * 0.86, 760.0 * Style.s(self))
	return Rect2(vs.x / 2.0 - h * 0.25, vs.y / 2.0 - h / 2.0, h * 0.5, h)


func _dot(i: int) -> Vector2:
	var p := _phone()
	var gap := p.size.x * 0.27
	var c := Vector2(p.get_center().x, p.position.y + p.size.y * 0.64)
	return c + Vector2((i % 3 - 1) * gap, (i / 3 - 1) * gap)


func _dot_at(at: Vector2) -> int:
	for i in 9:
		if _dot(i).distance_to(at) < _phone().size.x * 0.08:
			return i
	return -1


func _gui_input(e: InputEvent) -> void:
	if _open:
		if e is InputEventMouseButton and e.pressed and _t > 1.0:
			close()
		accept_event()
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			var d := _dot_at(e.position)
			if d >= 0:
				_drawing = true
				_path = [d]
		elif _drawing:
			_drawing = false
			_check()
	elif e is InputEventMouseMotion:
		_mouse = e.position
		if _drawing:
			var d := _dot_at(e.position)
			if d >= 0 and not d in _path:
				_path.append(d)
	accept_event()


func _unhandled_key_input(e: InputEvent) -> void:
	if not visible or not (e is InputEventKey and e.pressed and not e.echo):
		return
	if e.keycode == KEY_ESCAPE and not _open:
		close()
	elif e.keycode in [KEY_E, KEY_ENTER, KEY_KP_ENTER] and _open and _t > 1.0:
		close()
	get_viewport().set_input_as_handled()


func _check() -> void:
	if _path.size() < 2:
		_path.clear()
		return
	if _path == answer:
		_open = true
		_t = 0.0
		solved.emit()
	else:
		_tries += 1
		_shake = 0.5
		_wrong = 1.5
		_path.clear()


## (testing) as if drawn right.
func draw_answer() -> void:
	_path = answer.duplicate()
	_check()


func _process(dt: float) -> void:
	if not visible:
		return
	_t += dt
	_shake = maxf(0.0, _shake - dt)
	_wrong = maxf(0.0, _wrong - dt)
	queue_redraw()


func _draw() -> void:
	var vs := get_viewport_rect().size
	var k := Style.s(self)
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.72))
	var p := _phone()
	p.position.x += sin(_shake * 70.0) * 8.0 * _shake
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.05, 0.06)
	sb.set_corner_radius_all(int(28 * k))
	draw_style_box(sb, p.grow(8 * k))
	var scr := p.grow(-6 * k)
	var sb2 := StyleBoxFlat.new()
	sb2.bg_color = Color(0.1, 0.13, 0.2) if not _open else Color(0.94, 0.94, 0.92)
	sb2.set_corner_radius_all(int(22 * k))
	draw_style_box(sb2, scr)
	if _open:
		_draw_messages(scr, k)
		return
	draw_string(Style.font(300), Vector2(scr.position.x, scr.position.y + 90 * k), "22:47", HORIZONTAL_ALIGNMENT_CENTER, scr.size.x, int(46 * k), Color(1, 1, 1, 0.9))
	draw_string(Style.font(), Vector2(scr.position.x, scr.position.y + 124 * k), owner_name, HORIZONTAL_ALIGNMENT_CENTER, scr.size.x, int(15 * k), Color(1, 1, 1, 0.55))
	# the grease: the pattern's strokes, faint and wide, the first dot's blot the thickest
	var smear := Color(0.85, 0.82, 0.75, 0.13 + (0.08 if _tries >= 3 else 0.0))
	for i in answer.size() - 1:
		draw_line(_dot(answer[i]), _dot(answer[i + 1]), smear, 26.0 * k, true)
	draw_circle(_dot(answer[0]), 24.0 * k, Color(0.85, 0.82, 0.75, 0.22 + (0.15 if _tries >= 3 else 0.0)))
	draw_circle(_dot(answer[-1]), 16.0 * k, Color(0.85, 0.82, 0.75, 0.12))
	for i in 9:
		draw_circle(_dot(i), 7.0 * k, Color(1, 1, 1, 0.85))
		if i in _path:
			draw_arc(_dot(i), 20.0 * k, 0, TAU, 28, Color(0.45, 0.75, 1.0), 3.0 * k, true)
	for i in _path.size() - 1:
		draw_line(_dot(_path[i]), _dot(_path[i + 1]), Color(0.45, 0.75, 1.0, 0.9), 5.0 * k, true)
	if _drawing and not _path.is_empty():
		draw_line(_dot(_path[-1]), _mouse, Color(0.45, 0.75, 1.0, 0.6), 4.0 * k, true)
	var msg := L("Draw the pattern", "பேட்டர்ன் வரையுங்க")
	var col := Color(1, 1, 1, 0.7)
	if _wrong > 0.0:
		msg = L("Wrong pattern", "தப்பான பேட்டர்ன்")
		col = Color(1.0, 0.5, 0.45)
	draw_string(Style.font(500), Vector2(scr.position.x, scr.position.y + scr.size.y * 0.4), msg, HORIZONTAL_ALIGNMENT_CENTER, scr.size.x, int(17 * k), col)
	var help := L("press on a dot and draw through the others  ·  Esc: give it back", "ஒரு புள்ளியில அழுத்தி மத்ததுக்கு இழுங்க  ·  Esc: திருப்பி குடு")
	draw_string(Style.font(), Vector2(0, p.end.y + 34 * k), help, HORIZONTAL_ALIGNMENT_CENTER, vs.x, int(15 * k), Color(1, 1, 1, 0.55))
	if _tries >= 3 and nudge != "":
		draw_string(Style.font(500), Vector2(0, p.position.y - 22 * k), nudge, HORIZONTAL_ALIGNMENT_CENTER, vs.x, int(17 * k), Color(0.95, 0.85, 0.6))


func _draw_messages(scr: Rect2, k: float) -> void:
	draw_rect(Rect2(scr.position + Vector2(0, 30 * k), Vector2(scr.size.x, 52 * k)), Color(0.12, 0.45, 0.35))
	draw_string(Style.font(600), scr.position + Vector2(18 * k, 64 * k), "S.", HORIZONTAL_ALIGNMENT_LEFT, -1, int(19 * k), Color.WHITE)
	var y := scr.position.y + 110 * k
	var shown := mini(messages.size(), int(_t * 1.6) + 1)
	for i in shown:
		var m: Array = messages[i]
		var mine := str(m[0]) == "me"
		var w := scr.size.x * 0.74
		var text := str(m[1])
		var f := Style.font()
		var h := f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, w - 24 * k, int(15 * k)).y + 18 * k
		var x := scr.end.x - w - 12 * k if mine else scr.position.x + 12 * k
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.85, 0.95, 0.8) if mine else Color(1, 1, 1)
		sb.set_corner_radius_all(int(10 * k))
		draw_style_box(sb, Rect2(x, y, w, h))
		draw_multiline_string(f, Vector2(x + 12 * k, y + 22 * k), text, HORIZONTAL_ALIGNMENT_LEFT, w - 24 * k, int(15 * k), -1, Color(0.1, 0.1, 0.12))
		y += h + 10 * k
	if _t > 1.0:
		draw_string(Style.font(), Vector2(scr.position.x, scr.end.y - 18 * k), L("click, or E: give it back", "கிளிக், அல்லது E: திருப்பி குடு"), HORIZONTAL_ALIGNMENT_CENTER, scr.size.x, int(14 * k), Color(0.3, 0.3, 0.32))
