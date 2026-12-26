extends Control
## A torn letter put back together (story.gd, the "jigsaw" step; the user's puzzle list, 2026-12-14): the pieces of a
## sheet he found torn up, scattered and turned on the table; he drags each to where it belongs (right-click or R
## turns it a quarter), and a piece set the right way round close to its place snaps in. The paper's outline is
## faint on the table, so where the edges go can be worked out; after a while without progress his thought points at
## where to start, and one more piece settles itself. When every piece is in, the whole letter is read, then E/Enter.
## Played, not read: no counters, no timer.

signal solved
signal closed

const Style := preload("res://scripts/ui/hud_style.gd")
const Doc := preload("res://scripts/ui/doc_kit.gd")

var lang := "en"
var title := ""
var letter: Array = []                    # its lines (the heading first)
var nudge := ""                           # his thought, when stuck
var cols := 3
var rows := 3

var _pieces: Array = []                   # {cell: Vector2i, pos: Vector2 (centre), rot: int (quarters), placed: bool}
var _drag := -1
var _drag_off := Vector2.ZERO
var _since := 0.0                         # seconds since the last piece went in
var _done := false
var _done_t := 0.0
var _helped := 0
var _rng := RandomNumberGenerator.new()
var _art: SubViewport                     # the whole letter, drawn once as the real one looks (doc_kit.gd): the pieces
                                          # are cut from it


## The letter, whole, in a viewport drawn once: the first line is whose letterhead it's on, the rest its words.
class LetterArt extends Control:
	var lines: Array = []
	var lang := "en"
	func _draw() -> void:
		var head := str(lines[0]) if lines.size() > 0 else ""
		var from := {"en": head, "ta": head if lang == "ta" else "ஓம் சக்தி டிரேடர்ஸ், உக்கடம்"}   # (the lender's: Tamil and English)
		var body := "\n".join(lines.slice(1))
		Doc._lender(self, Rect2(Vector2.ZERO, size), size.x / 560.0, {"from": from, "body": {lang: body, "en": body}}, lang, false)


func L(en: String, ta: String) -> String:
	return ta if lang == "ta" else en


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func open(t: String, lines: Array, hint: String, c := 3, r := 3, seed := 7) -> void:
	title = t
	letter = lines
	nudge = hint
	cols = c
	rows = r
	_rng.seed = seed
	_done = false
	_since = 0.0
	_helped = 0
	_pieces.clear()
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if get_parent():
		get_parent().move_child(self, -1)                # (over the story's own labels)
	await get_tree().process_frame                       # (the window's size known)
	_render_letter()
	var tray := _tray()
	for y in rows:
		for x in cols:
			_pieces.append({"cell": Vector2i(x, y), "rot": _rng.randi_range(1, 3) if _rng.randf() < 0.7 else 0, "placed": false,
				"pos": tray.position + Vector2(_rng.randf_range(0.12, 0.88) * tray.size.x, _rng.randf_range(0.15, 0.85) * tray.size.y)})
	_pieces.shuffle()


func _render_letter() -> void:
	if _art:
		_art.queue_free()
	var sz := Vector2i(_sheet().size)
	_art = SubViewport.new()
	_art.size = sz
	_art.transparent_bg = true
	_art.render_target_update_mode = SubViewport.UPDATE_ONCE
	var la := LetterArt.new()
	la.lines = letter
	la.lang = lang
	la.size = Vector2(sz)
	_art.add_child(la)
	add_child(_art)


func close() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()


func _k() -> float:
	return Style.s(self)


func _sheet() -> Rect2:                                  # where the letter goes back together
	var vs := get_viewport_rect().size
	var k := _k()
	var h := minf(vs.y * 0.72, 620.0 * k)
	var w := h * 0.72
	return Rect2(vs.x * 0.3 - w * 0.5, (vs.y - h) * 0.5, w, h)


func _tray() -> Rect2:                                   # where the pieces lie, scattered
	var vs := get_viewport_rect().size
	var s := _sheet()
	return Rect2(s.end.x + 60.0 * _k(), s.position.y, vs.x - s.end.x - 120.0 * _k(), s.size.y)


func _cell_size() -> Vector2:
	var s := _sheet()
	return Vector2(s.size.x / cols, s.size.y / rows)


func _home(p: Dictionary) -> Vector2:                   # the centre of its place on the sheet
	var cs := _cell_size()
	var c: Vector2i = p["cell"]
	return _sheet().position + Vector2((c.x + 0.5) * cs.x, (c.y + 0.5) * cs.y)


func _piece_at(at: Vector2) -> int:
	var cs := _cell_size()
	for i in range(_pieces.size() - 1, -1, -1):
		var p: Dictionary = _pieces[i]
		if p["placed"]:
			continue
		var d: Vector2 = (at - Vector2(p["pos"])).rotated(-float(p["rot"]) * PI / 2)
		if absf(d.x) < cs.x * 0.5 and absf(d.y) < cs.y * 0.5:
			return i
	return -1


func _gui_input(e: InputEvent) -> void:
	if _done:
		if e is InputEventMouseButton and e.pressed and _done_t > 0.8:
			close()
		accept_event()
		return
	if e is InputEventMouseButton and e.pressed:
		var i := _piece_at(e.position)
		if i >= 0 and e.button_index == MOUSE_BUTTON_LEFT:
			var p: Dictionary = _pieces[i]
			_pieces.remove_at(i)
			_pieces.append(p)                              # (picked up: on top)
			_drag = _pieces.size() - 1
			_drag_off = Vector2(p["pos"]) - e.position
		elif i >= 0 and e.button_index == MOUSE_BUTTON_RIGHT:
			_pieces[i]["rot"] = (int(_pieces[i]["rot"]) + 1) % 4
			_try_place(i)
	elif e is InputEventMouseButton and not e.pressed and e.button_index == MOUSE_BUTTON_LEFT and _drag >= 0:
		_try_place(_drag)
		_drag = -1
	elif e is InputEventMouseMotion and _drag >= 0:
		_pieces[_drag]["pos"] = e.position + _drag_off
	accept_event()


func _unhandled_key_input(e: InputEvent) -> void:
	if not visible or not (e is InputEventKey and e.pressed and not e.echo):
		return
	if e.keycode == KEY_R and _drag >= 0:
		_pieces[_drag]["rot"] = (int(_pieces[_drag]["rot"]) + 1) % 4
	elif e.keycode == KEY_ESCAPE and not _done:
		close()                                          # (stepped back: from the table again next time)
	elif (e.keycode in [KEY_E, KEY_ENTER, KEY_KP_ENTER]) and _done and _done_t > 0.8:
		close()
	get_viewport().set_input_as_handled()


## Set in if it's the right way round and close to its place.
func _try_place(i: int) -> void:
	var p: Dictionary = _pieces[i]
	if int(p["rot"]) == 0 and Vector2(p["pos"]).distance_to(_home(p)) < _cell_size().x * 0.28:
		p["pos"] = _home(p)
		p["placed"] = true
		_since = 0.0
		_check()


func _check() -> void:
	for p in _pieces:
		if not p["placed"]:
			return
	_done = true
	_done_t = 0.0
	solved.emit()


## (testing) every piece home, one by one.
func solve_all() -> void:
	for p in _pieces:
		p["rot"] = 0
		p["pos"] = _home(p)
		p["placed"] = true
	_check()


func _process(dt: float) -> void:
	if not visible:
		return
	_since += dt
	if _done:
		_done_t += dt
	elif _since > 45.0 and _helped < 3:                  # (stuck: one more corner settles itself)
		for p in _pieces:
			var c: Vector2i = p["cell"]
			if not p["placed"] and (c.x == 0 or c.x == cols - 1) and (c.y == 0 or c.y == rows - 1):
				p["rot"] = 0
				p["pos"] = _home(p)
				p["placed"] = true
				break
		_helped += 1
		_since = 20.0
		_check()
	queue_redraw()


func _draw() -> void:
	var vs := get_viewport_rect().size
	var k := _k()
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.18, 0.13, 0.09))                      # the table's wood, dim
	for i in 14:
		draw_line(Vector2(0, vs.y * i / 14.0 + 7.0), Vector2(vs.x, vs.y * i / 14.0 + 3.0), Color(0, 0, 0, 0.12), 2.0)
	var s := _sheet()
	draw_rect(s, Color(1, 1, 1, 0.05))                    # its outline, faint: where it goes
	draw_rect(s, Color(1, 1, 1, 0.16), false, 2.0)
	Style.text(self, Vector2(40 * k, 52 * k), title, 22.0 * k, Color(0.95, 0.88, 0.7), 600)
	var help := L("drag a piece to its place  ·  right-click or R: turn it", "துண்ட அதோட இடத்துக்கு இழுங்க  ·  ரைட்-கிளிக் அல்லது R: திருப்ப")
	if _done:
		help = L("click, or E: keep it", "கிளிக், அல்லது E: வச்சுக்கோ")
	Style.text(self, Vector2(40 * k, vs.y - 30 * k), help, 15.0 * k, Color(1, 1, 1, 0.55))
	if not _done and _since > 25.0 and nudge != "":
		Style.text(self, Vector2(40 * k, vs.y - 64 * k), nudge, 17.0 * k, Color(0.95, 0.85, 0.6, 0.9), 500)
	for p in _pieces:                                      # (placed ones first: under the loose)
		if p["placed"]:
			_draw_piece(p)
	for p in _pieces:
		if not p["placed"]:
			_draw_piece(p)


## One piece: its part of the letter, turned as it lies, a torn edge where it isn't the sheet's own.
func _draw_piece(p: Dictionary) -> void:
	var cs := _cell_size()
	var c: Vector2i = p["cell"]
	draw_set_transform(Vector2(p["pos"]), float(p["rot"]) * PI / 2, Vector2.ONE)
	var r := Rect2(-cs * 0.5, cs)
	if not p["placed"]:
		draw_rect(Rect2(r.position + Vector2(6, 8), r.size), Color(0, 0, 0, 0.35))
	if _art:                                               # its part of the letter, cut from the whole
		var ts := Vector2(_art.size)
		var src := Rect2(Vector2(c.x * ts.x / cols, c.y * ts.y / rows), Vector2(ts.x / cols, ts.y / rows))
		draw_texture_rect_region(_art.get_texture(), r, src)
	else:
		draw_rect(r, Color(0.97, 0.95, 0.88))
	# torn edges: a ragged darker line on the sides that were torn (inside the sheet)
	var torn := Color(0.6, 0.55, 0.45)
	if c.x > 0:
		_rag(Vector2(r.position.x, r.position.y), Vector2(r.position.x, r.end.y), torn)
	if c.x < cols - 1:
		_rag(Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.end.y), torn)
	if c.y > 0:
		_rag(Vector2(r.position.x, r.position.y), Vector2(r.end.x, r.position.y), torn)
	if c.y < rows - 1:
		_rag(Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.end.y), torn)
	draw_set_transform(Vector2.ZERO)


func _rag(a: Vector2, b: Vector2, col: Color) -> void:
	var n := 14
	var pts := PackedVector2Array()
	var side := (b - a).orthogonal().normalized()
	for i in n + 1:
		var t := float(i) / n
		pts.append(a.lerp(b, t) + side * (2.5 if i % 2 == 0 else -2.5))
	draw_polyline(pts, col, 2.0)
