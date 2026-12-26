extends Control
## The wall in Karthik's room (GAME_DESIGN.md §8 rule 5): the deduction board as a cork board he works at himself.
## Along the bottom, what he has to pin: papers from his pocket (the warrant, the FIR), photos and recordings off his
## phone, and cards he wrote from memory (what the inspector put on the table). Drag one up onto the board to pin it;
## drag a pin to move it; drag with the right button from one pin to another to tie a red thread between them (again
## to untie it), or drag from a card's pushpin; click a thread to cut it; double-click a card to hold it up and read it
## (a photo big). Across the top, four questions he wants answered: who, how, when, why. Esc or E: step back.
## A claim tied to what breaks it is stamped BROKEN, with a thump. Sized to the window (hud_style.gd's scale).
## What's on the wall stays (state), and the story can ask how much is pinned and tied.

signal closed

const CORK := Color(0.71, 0.55, 0.36)
const CORK2 := Color(0.64, 0.48, 0.3)
const INK := Color(0.1, 0.1, 0.14)
const THREAD := Color(0.8, 0.08, 0.08)
const CARD0 := Vector2(230, 160)           # a card at 1080 lines (scaled: _cs())
const Style := preload("res://scripts/ui/hud_style.gd")
const Doc := preload("res://scripts/ui/doc_kit.gd")
const RoomSound := preload("res://scripts/city/room_sound.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")

var lang := "en"
var pool: Array = []                       # [{"id", "title": {en, ta}, "kind": paper | note | card | photo | recording,
                                           #   "tex"?, "body"?}]
var status_fn: Callable                    # story.gd evidence_status: a card's stamp (two legs, one leg, bought)
var state := {"pins": {}, "threads": []}   # pins: id → Vector2 (board fraction); threads: [[a, b]]
var font: Font
var _drag := ""
var _drag_off := Vector2.ZERO
var _tie := ""
var _mouse := Vector2.ZERO
var _t := 0.0
var _hover := ""                           # the card under the mouse
var _hover_thread := -1                    # the thread under the mouse (a click cuts it)
var _inspect := ""                         # a card held up to read (double-click)
var _press_at := Vector2.ZERO
var _broke_t := {}                         # claim id → when it was broken (the stamp comes down)
var _was_broken := {}
var _thump: AudioStreamPlayer


func open(language: String) -> void:
	lang = language
	Sfx.play(self, "paper_shuffle", null, -12.0)         # (the wall's papers: a rustle as he comes to it)
	font = Style.font()
	_was_broken = broken()
	_inspect = ""
	if _thump == null:
		_thump = AudioStreamPlayer.new()
		_thump.volume_db = -6.0
		add_child(_thump)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	visible = true


func L(en: String, ta: String) -> String:
	return ta if lang == "ta" else en


func t_(d) -> String:
	if d is Dictionary:
		return str(d.get(lang, d.get("en", "")))
	return str(d)


func add(item: Dictionary) -> void:
	for p in pool:
		if str(p["id"]) == str(item["id"]):
			if item.has("hint") and not p.has("hint"):   # (a claim card from an older save: its nudge added)
				p["hint"] = item["hint"]
			return
	pool.append(item)


## A claim card's nudge: its own, or (a card from a save made before there were nudges) the story's, by its number.
func _hint_of(it: Dictionary) -> String:
	if it.has("hint"):
		return t_(it["hint"])
	var id := str(it.get("id", ""))
	if str(it.get("kind", "")) != "claim" or not id.begins_with("claim_"):
		return ""
	var hs: Array = load("res://scripts/story/story.gd").CLAIM_HINTS
	var i := int(id.get_slice("_", 1))
	return str((hs[i] as Array)[0 if lang == "en" else 1]) if i >= 0 and i < hs.size() else ""


## Gone from what he has (taken from him): the card, its pin and any threads tied to it.
func remove(id: String) -> void:
	for i in range(pool.size() - 1, -1, -1):
		if str(pool[i]["id"]) == id:
			pool.remove_at(i)
	state["pins"].erase(id)
	var keep: Array = []
	for t in state["threads"]:
		if not (id in [str(t[0]), str(t[1])] if t is Array else str(t).contains(id)):
			keep.append(t)
	state["threads"] = keep
	queue_redraw()


## The prosecution's claims he has broken here: a thread from a claim card (kind "claim", its "answers") to a card
## of the evidence that answers it. claim id → the evidence tag that broke it.
func broken() -> Dictionary:
	var out := {}
	for th in state["threads"]:
		if not (th is Array) or th.size() < 2:
			continue
		for pair in [[th[0], th[1]], [th[1], th[0]]]:
			var c := _item(str(pair[0]))
			var e := _item(str(pair[1]))
			if c.is_empty() or e.is_empty() or str(c.get("kind", "")) != "claim":
				continue
			var tag := str(e.get("tag", e.get("id", "")))
			if tag in c.get("answers", []):
				out[str(c["id"])] = tag
	return out


func pinned() -> int:
	return state["pins"].size()


func tied() -> int:
	return state["threads"].size()


# ---- layout ----
func _k() -> float:
	return Style.s(self)


func _cs() -> Vector2:
	return CARD0 * _k()


func _tray_h() -> float:
	return 210.0 * _k()


func _board() -> Rect2:
	var vs := get_viewport_rect().size
	var k := _k()
	return Rect2(40.0 * k, 92.0 * k, vs.x - 80.0 * k, vs.y - 92.0 * k - _tray_h() - 28.0 * k)


func _pin_rect(id: String) -> Rect2:
	var b := _board()
	var f: Vector2 = state["pins"][id]
	var cs := _cs()
	return Rect2(b.position + f * b.size - cs * 0.5, cs)


## Where a card's pushpin is (a thread is tied there; drag from it to tie one).
func _pin_head(id: String) -> Vector2:
	var r := _pin_rect(id)
	return r.position + Vector2(r.size.x * 0.5, 8.0 * _k())


func _loose() -> Array:
	var out: Array = []
	for p in pool:
		if not state["pins"].has(str(p["id"])):
			out.append(p)
	return out


## The tray: side by side, or fanned over each other when he carries a lot.
func _slot(i: int, n: int) -> Rect2:
	var vs := get_viewport_rect().size
	var k := _k()
	var w := _cs().x * 0.85
	var h := _cs().y * 0.85
	var room := vs.x - 120.0 * k
	var step := minf(w + 16.0 * k, (room - w) / maxf(n - 1, 1))
	var total := step * (n - 1) + w
	var x0 := (vs.x - total) * 0.5
	var r := Rect2(x0 + i * step, vs.y - _tray_h() + 34.0 * k, w, h)
	if _hover != "" and i < _loose().size() and str(_loose()[i]["id"]) == _hover:
		r.position.y -= 18.0 * k
	return r


func _item(id: String) -> Dictionary:
	for p in pool:
		if str(p["id"]) == id:
			return p
	return {}


## A card's lean as pinned (its own, from its id): a few degrees either way; straight under the mouse.
func _lean(id: String) -> float:
	if id == _hover or id == _drag:
		return 0.0
	return deg_to_rad(float(absi(id.hash()) % 9) - 4.0)


func _thread_pts(th: Array) -> PackedVector2Array:
	var a: Vector2 = _pin_head(str(th[0]))
	var c: Vector2 = _pin_head(str(th[1]))
	var mid: Vector2 = (a + c) * 0.5 + Vector2(0, a.distance_to(c) * 0.08)
	var pts := PackedVector2Array()
	for j in 17:
		var u := j / 16.0
		pts.append(a.lerp(mid, u).lerp(mid.lerp(c, u), u))
	return pts


# ---- input ----
func _card_at(p: Vector2) -> String:
	var loose := _loose()
	for i in range(loose.size() - 1, -1, -1):           # (the top of the fan first)
		if _slot(i, loose.size()).has_point(p):
			return str(loose[i]["id"])
	var ids: Array = state["pins"].keys()
	for j in range(ids.size() - 1, -1, -1):
		if _pin_rect(ids[j]).has_point(p):
			return str(ids[j])
	return ""


func _gui_input(e: InputEvent) -> void:
	var k := _k()
	if _inspect != "":                                   # (held up: any click or key puts it back)
		if e is InputEventMouseButton and e.pressed:
			_inspect = ""
		accept_event()
		return
	if e is InputEventMouseMotion:
		_mouse = e.position
		if _drag == "":
			_hover = _card_at(_mouse)
			_hover_thread = -1
			if _hover == "":
				for i in state["threads"].size():
					var th: Array = state["threads"][i]
					if not (state["pins"].has(th[0]) and state["pins"].has(th[1])):
						continue
					var pts := _thread_pts(th)
					for j in pts.size() - 1:
						if Geometry2D.get_closest_point_to_segment(_mouse, pts[j], pts[j + 1]).distance_to(_mouse) < 7.0 * k:
							_hover_thread = i
		mouse_default_cursor_shape = Control.CURSOR_DRAG if _drag != "" else (Control.CURSOR_POINTING_HAND if _hover != "" or _hover_thread >= 0 else Control.CURSOR_ARROW)
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		if e.double_click and _card_at(e.position) != "":
			_inspect = _card_at(e.position)
			_drag = ""
			accept_event()
			return
		if _hover_thread >= 0 and _hover_thread < state["threads"].size():   # (a click on a thread: cut)
			state["threads"].remove_at(_hover_thread)
			_hover_thread = -1
			accept_event()
			return
		for id in state["pins"].keys():                  # (from the pushpin: a thread)
			if _pin_head(id).distance_to(e.position) < 11.0 * k:
				_tie = id
				accept_event()
				return
		var loose := _loose()
		for i in range(loose.size() - 1, -1, -1):
			if _slot(i, loose.size()).has_point(e.position):
				_drag = str(loose[i]["id"])
				_drag_off = Vector2.ZERO
				accept_event()
				return
		var ids: Array = state["pins"].keys()
		for j in range(ids.size() - 1, -1, -1):
			if _pin_rect(ids[j]).has_point(e.position):
				_drag = str(ids[j])
				_drag_off = _pin_rect(ids[j]).get_center() - e.position
				accept_event()
				return
	elif e is InputEventMouseButton and not e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		if _tie != "":                                   # (a thread from a pushpin, let go on a card)
			var at := _pin_at(e.position)
			if at != "" and at != _tie:
				_toggle_thread(_tie, at)
			_tie = ""
		elif _drag != "":
			var b := _board()
			var c: Vector2 = e.position + _drag_off
			if b.has_point(c):
				state["pins"][_drag] = ((c - b.position) / b.size).clamp(Vector2(0.06, 0.2), Vector2(0.94, 0.9))
				Sfx.play(self, "pin", null, -10.0, 0.05)       # (the pushpin into the cork)
			else:
				state["pins"].erase(_drag)                # (taken down again)
				_untie_all(_drag)
			_drag = ""
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT:
		var at := _pin_at(e.position)
		if e.pressed:
			_tie = at
		elif _tie != "":
			if at != "" and at != _tie:
				_toggle_thread(_tie, at)
			_tie = ""
	accept_event()


func _pin_at(p: Vector2) -> String:
	var ids: Array = state["pins"].keys()
	for j in range(ids.size() - 1, -1, -1):
		if _pin_rect(ids[j]).has_point(p):
			return str(ids[j])
	return ""


func _toggle_thread(a: String, b: String) -> void:
	for th in state["threads"]:
		if (th[0] == a and th[1] == b) or (th[0] == b and th[1] == a):
			state["threads"].erase(th)
			return
	state["threads"].append([a, b])


func _untie_all(id: String) -> void:
	var keep: Array = []
	for th in state["threads"]:
		if th[0] != id and th[1] != id:
			keep.append(th)
	state["threads"] = keep


func _unhandled_key_input(e: InputEvent) -> void:
	if visible and e is InputEventKey and e.pressed and not e.echo and e.keycode in [KEY_ESCAPE, KEY_E]:
		if _inspect != "":
			_inspect = ""
			get_viewport().set_input_as_handled()
			return
		visible = false
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		get_viewport().set_input_as_handled()
		closed.emit()


func _process(dt: float) -> void:
	if visible:
		_t += dt
		var now := broken()                              # (a claim just broken: its stamp comes down, a thump)
		for id in now:
			if not _was_broken.has(id):
				_broke_t[id] = _t
				if _thump:
					_thump.stream = RoomSound.sound("thud")
					_thump.play()
		_was_broken = now
		queue_redraw()


# ---- drawing ----
func _text(pos: Vector2, s: String, size: float, col: Color, w := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT, weight := 400) -> void:
	var f := Style.font(weight)
	if align != HORIZONTAL_ALIGNMENT_LEFT and w > 0.0:  # (placed by hand: draw_string's own centring is in a width)
		var tw := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, int(size)).x
		pos.x += (w - tw) * (0.5 if align == HORIZONTAL_ALIGNMENT_CENTER else 1.0)
		w = -1.0
	draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, w, int(size), col)


func _draw() -> void:
	var vs := get_viewport_rect().size
	var k := _k()
	var cs := _cs()
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.1, 0.085, 0.075))
	var b := _board()
	draw_rect(b.grow(16.0 * k), Color(0.33, 0.21, 0.12))         # the frame
	draw_rect(b.grow(6.0 * k), Color(0.25, 0.15, 0.08))
	draw_rect(b, CORK)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 1400:                                            # the cork's grain
		draw_circle(b.position + Vector2(rng.randf() * b.size.x, rng.randf() * b.size.y), rng.randf_range(1.0, 2.6) * k, CORK2)
	# his four questions, in marker on index cards
	var qs := [L("WHO?", "யார்?"), L("HOW?", "எப்படி?"), L("WHEN?", "எப்போ?"), L("WHY?", "ஏன்?")]
	for i in 4:
		var r := Rect2(b.position.x + b.size.x * (0.07 + i * 0.235), b.position.y + 14.0 * k, b.size.x * 0.16, 56.0 * k)
		draw_set_transform(r.get_center(), deg_to_rad([-2.0, 1.5, -1.0, 2.0][i]), Vector2.ONE)
		var rr := Rect2(-r.size * 0.5, r.size)
		draw_rect(Rect2(rr.position + Vector2(3, 5) * k, rr.size), Color(0, 0, 0, 0.25))
		draw_rect(rr, Color(0.97, 0.97, 0.94))
		draw_line(rr.position + Vector2(0, 14.0 * k), rr.position + Vector2(rr.size.x, 14.0 * k), Color(0.85, 0.3, 0.3, 0.5), maxf(1.0, k))
		_text(rr.position + Vector2(0, 44.0 * k), qs[i], 28.0 * k, Color(0.15, 0.2, 0.55), rr.size.x, HORIZONTAL_ALIGNMENT_CENTER, 700)
		draw_set_transform(Vector2.ZERO)
		draw_circle(r.position + Vector2(r.size.x * 0.5, 4.0 * k), 6.0 * k, Color(0.85, 0.15, 0.15))
	# the header: what's up, how much is tied, the claims broken; Step back
	draw_rect(Rect2(0, 0, vs.x, 64.0 * k), Color(0.06, 0.05, 0.045))
	_text(Vector2(32.0 * k, 41.0 * k), L("The wall", "சுவர்"), 22.0 * k, Color(0.95, 0.88, 0.7), -1, HORIZONTAL_ALIGNMENT_LEFT, 700)
	var claims := 0
	for p in pool:
		if str(p.get("kind", "")) == "claim":
			claims += 1
	var bits := [L("%d pinned", "%d குத்தியது") % pinned(), L("%d threads", "%d நூல்") % tied()]
	if claims > 0:
		bits.append(L("claims broken %d of %d", "உடைஞ்ச குற்றச்சாட்டு %d / %d") % [broken().size(), claims])
	_text(Vector2(32.0 * k + Style.width_of(L("The wall", "சுவர்"), 22.0 * k, 700) + 28.0 * k, 40.0 * k), "   ·   ".join(bits), 16.0 * k, Style.DIM)
	var back := L("E  Step back", "E  பின்னால")
	_text(Vector2(vs.x - 32.0 * k - Style.width_of(back, 16.0 * k, 600), 40.0 * k), back, 16.0 * k, Style.AMBER, -1, HORIZONTAL_ALIGNMENT_LEFT, 600)
	# threads: red string, sagging a little; the one under the mouse brighter (a click cuts it)
	for i in state["threads"].size():
		var th: Array = state["threads"][i]
		if state["pins"].has(th[0]) and state["pins"].has(th[1]):
			var pts := _thread_pts(th)
			var shadow := PackedVector2Array()
			for q in pts:
				shadow.append(q + Vector2(2, 4) * k)
			draw_polyline(shadow, Color(0, 0, 0, 0.25), 3.0 * k, true)
			draw_polyline(pts, Color(1, 0.35, 0.3) if i == _hover_thread else THREAD, (4.0 if i == _hover_thread else 2.8) * k, true)
	if _hover_thread >= 0:
		_text(_mouse + Vector2(14, -10) * k, L("click: cut the thread", "கிளிக்: நூல வெட்டு"), 14.0 * k, Color(1, 0.9, 0.85), -1, HORIZONTAL_ALIGNMENT_LEFT, 600)
	if _tie != "" and state["pins"].has(_tie):
		draw_line(_pin_head(_tie), _mouse, THREAD, 2.5 * k, true)
	# the pinned cards (the one under the mouse last: on top)
	for id in state["pins"].keys():
		if id != _drag and id != _hover:
			_card_at_rect(_item(id), _pin_rect(id), true, _lean(id))
	if _hover != "" and state["pins"].has(_hover) and _hover != _drag:
		_card_at_rect(_item(_hover), _pin_rect(_hover).grow(6.0 * k), true, 0.0, true)
	# the tray: what's in his pocket
	draw_rect(Rect2(0, vs.y - _tray_h(), vs.x, _tray_h()), Color(0, 0, 0, 0.4))
	var loose := _loose()
	_text(Vector2(60.0 * k, vs.y - _tray_h() + 22.0 * k), L("IN YOUR POCKET  ·  %d", "உங்க பாக்கெட்டுல  ·  %d") % loose.size(), 15.0 * k, Style.DIM, -1, HORIZONTAL_ALIGNMENT_LEFT, 600)
	var keys := L("drag up to pin  ·  drag from a pushpin, or right-drag, to another card: a thread  ·  click a thread: cut  ·  double-click: read",
		"இழுத்து குத்துங்க  ·  குண்டூசியிலிருந்து இழுத்தா: நூல்  ·  நூல கிளிக்: வெட்டு  ·  ரெண்டு கிளிக்: படிக்க")
	_text(Vector2(0, vs.y - 12.0 * k), keys, 15.0 * k, Color(1, 1, 1, 0.6), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	for i in loose.size():
		var id := str(loose[i]["id"])
		if id != _drag and id != _hover:
			_card_at_rect(loose[i], _slot(i, loose.size()), false, 0.0)
	for i in loose.size():
		if str(loose[i]["id"]) == _hover and _hover != _drag:
			_card_at_rect(loose[i], _slot(i, loose.size()), false, 0.0, true)
	if loose.is_empty():
		_text(Vector2(0, vs.y - _tray_h() * 0.5), L("Everything he has is on the wall.", "அவர் கிட்ட இருக்கறது எல்லாம் சுவத்துல."), 18.0 * k, Color(1, 1, 1, 0.5), vs.x, HORIZONTAL_ALIGNMENT_CENTER)
	# the card in his hand: where it would go (a shadow on the cork), or "take it down" over the tray
	if _drag != "":
		var c := _mouse + _drag_off
		var on_board := b.has_point(c)
		if on_board:
			draw_rect(Rect2(c - cs * 0.5 + Vector2(10, 14) * k, cs), Color(0, 0, 0, 0.3))
		elif state["pins"].has(_drag):
			_text(c + Vector2(-cs.x * 0.5, -cs.y * 0.5 - 12.0 * k), L("let go: take it down", "விடுங்க: கீழ எடுக்க"), 14.0 * k, Color(1, 0.85, 0.6), -1, HORIZONTAL_ALIGNMENT_LEFT, 600)
		_card_at_rect(_item(_drag), Rect2(c - cs * 0.5 - Vector2(0, 6) * k, cs), false, deg_to_rad(-3.0), true)
	# the card under the mouse: all of its words, under the header
	if _hover != "" and _drag == "" and _tie == "":
		var it := _item(_hover)
		var body := t_(it.get("body", ""))
		var tl := t_(it.get("title", ""))
		var line := tl + ("  —  " + body if body != "" else "")
		var tw := minf(Style.width_of(line, 16.0 * k) + 40.0 * k, vs.x - 80.0 * k)
		var src := _pin_rect(_hover) if state["pins"].has(_hover) else Rect2(vs.x * 0.5, vs.y - _tray_h(), 0, 0)
		var below := src.end.y + 14.0 * k                    # (under the card it's about; over the tray, above it)
		if not state["pins"].has(_hover) or below + 40.0 * k > _board().end.y:
			below = (src.position.y if state["pins"].has(_hover) else vs.y - _tray_h()) - 54.0 * k
		var hint := _hint_of(it) if not broken().has(str(it.get("id", ""))) else ""
		if hint != "":                                   # (a claim still standing: what would answer it, a second line)
			tw = minf(maxf(tw, Style.width_of("? " + hint, 16.0 * k) + 40.0 * k), vs.x - 80.0 * k)
			if not state["pins"].has(_hover) or below + 70.0 * k > _board().end.y:
				below = (src.position.y if state["pins"].has(_hover) else vs.y - _tray_h()) - 84.0 * k
		var hr := Rect2(clampf(src.get_center().x - tw * 0.5, 40.0 * k, vs.x - 40.0 * k - tw), below, tw, (70.0 if hint != "" else 40.0) * k)
		Style.panel(self, hr, k, 0.96, Style.AMBER)
		_text(hr.position + Vector2(20.0 * k, 26.0 * k), line, 16.0 * k, Style.INK, hr.size.x - 30.0 * k)
		if hint != "":
			_text(hr.position + Vector2(20.0 * k, 56.0 * k), "? " + hint, 16.0 * k, Style.AMBER, hr.size.x - 30.0 * k)
	if _inspect != "":
		_draw_inspect(vs, k)


## A card held up to read: large, all of it; a photo as big as it'll go.
func _draw_inspect(vs: Vector2, k: float) -> void:
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.7))
	var it := _item(_inspect)
	if it.is_empty():
		return
	var r := Rect2(vs.x * 0.5 - 420.0 * k, vs.y * 0.5 - 280.0 * k, 840.0 * k, 520.0 * k)
	if it.has("tex"):
		var tex: Texture2D = it["tex"]
		var ts := tex.get_size()
		var sc := minf((r.size.x - 40.0 * k) / ts.x, (r.size.y - 110.0 * k) / ts.y)
		var pr := Rect2(r.get_center() - ts * sc * 0.5 - Vector2(0, 30.0 * k), ts * sc)
		draw_rect(pr.grow(16.0 * k), Color(0.97, 0.97, 0.97))
		draw_texture_rect(tex, pr, false)
		_text(Vector2(r.position.x, pr.end.y + 52.0 * k), t_(it.get("title", "")), 24.0 * k, Style.INK, r.size.x, HORIZONTAL_ALIGNMENT_CENTER, 700)
	elif Doc.has(it):                                     # a paper: held up whole, as it is (doc_kit.gd)
		var bs := Doc.base_size(it)
		var fit := minf((vs.x - 80.0 * k) / bs.x, (vs.y - 110.0 * k) / bs.y)
		Doc.draw(self, Rect2(vs * 0.5 - bs * fit * 0.5 - Vector2(0, 20.0 * k), bs * fit), it, lang)
	else:
		_card_at_rect(it, r, false, 0.0, true, 2.2)
	_text(Vector2(0, vs.y - 40.0 * k), L("click, or Esc: put it back", "கிளிக், அல்லது Esc: திரும்ப வை"), 15.0 * k, Style.DIM, vs.x, HORIZONTAL_ALIGNMENT_CENTER)


func _card_at_rect(it: Dictionary, r: Rect2, pin: bool, lean: float, lifted := false, big := 1.0) -> void:
	if it.is_empty():
		return
	var k := _k() * big
	var ctr := r.get_center()
	draw_set_transform(ctr, lean, Vector2.ONE)
	_xf = Transform2D(lean, ctr)                       # (the card's own place and lean: what's drawn on it builds on it)
	var rr := Rect2(-r.size * 0.5, r.size)
	_card(it, rr, pin, k, lifted)
	draw_set_transform(Vector2.ZERO)


var _xf := Transform2D.IDENTITY              # the card being drawn: its place and lean on the screen


func _card(it: Dictionary, r: Rect2, pin: bool, k: float, lifted: bool) -> void:
	var kind := str(it.get("kind", "card"))
	var sh := (14.0 if lifted else 5.0) * k
	draw_rect(Rect2(r.position + Vector2(sh * 0.6, sh), r.size), Color(0, 0, 0, 0.3 if lifted else 0.25))
	var col := {"note": Color(0.98, 0.93, 0.62), "photo": Color(0.97, 0.97, 0.97), "recording": Color(0.92, 0.9, 0.95),
		"card": Color(0.98, 0.98, 0.95), "claim": Color(0.8, 0.24, 0.2), "noticed": Color(0.86, 0.93, 0.98)}.get(kind, Color(0.96, 0.95, 0.9)) as Color
	draw_rect(r, col)
	if lifted:
		draw_rect(r, Color(1, 0.8, 0.4, 0.9), false, 2.0 * k)
	var ink := Color(1, 0.94, 0.9) if kind == "claim" else INK
	if it.has("tex"):
		draw_texture_rect(it["tex"], Rect2(r.position + Vector2(8, 8) * k, Vector2(r.size.x - 16.0 * k, r.size.y - 44.0 * k)), false)
	elif kind == "recording":
		for j in 16:
			var h := (6.0 + 22.0 * absf(sin(j * 1.9))) * k
			draw_rect(Rect2(r.position.x + 18.0 * k + j * 10.5 * k, r.position.y + 48.0 * k - h * 0.5, 5.0 * k, h), Color(0.75, 0.2, 0.2))
	elif kind == "claim":                                  # (their claim against him: red, their words)
		_text(r.position + Vector2(12, 22) * k, L("THEY SAY", "அவங்க சொல்றது"), 12.5 * k, Color(1, 0.85, 0.8, 0.8), -1, HORIZONTAL_ALIGNMENT_LEFT, 700)
		draw_multiline_string(Style.font(500), r.position + Vector2(12, 42) * k, t_(it.get("body", "")), HORIZONTAL_ALIGNMENT_LEFT,
			r.size.x - 24.0 * k, int(15.0 * k), 4, ink)
		var hint := _hint_of(it)
		if hint != "" and not broken().has(str(it["id"])):  # (a nudge waits under the mouse: what would answer it)
			var qc := r.end - Vector2(18.0, 18.0) * k
			draw_circle(qc, 11.0 * k, Color(1, 0.85, 0.45, 0.95))
			_text(qc + Vector2(-11.0 * k, 6.0 * k), "?", 16.0 * k, Color(0.45, 0.1, 0.08), 22.0 * k, HORIZONTAL_ALIGNMENT_CENTER, 800)
		if broken().has(str(it["id"])):                    # (broken: struck through, stamped in his hand, coming down)
			for ln in 3:
				var y := r.position.y + (37.0 + ln * 16.0) * k
				draw_line(Vector2(r.position.x + 10.0 * k, y), Vector2(r.end.x - 10.0 * k, y), Color(0.1, 0.1, 0.12, 0.8), 2.0 * k)
			var a := _t - float(_broke_t.get(str(it["id"]), -9.0))
			var sc := 1.0 + maxf(0.0, 0.25 - a) * 3.0
			var stamp := L("BROKEN", "உடைஞ்சது")
			var sz := 24.0 * k
			var sw := Style.width_of(stamp, sz, 800)
			var c := r.get_center() + Vector2(0, r.size.y * 0.22)
			draw_set_transform_matrix(_xf * Transform2D(-0.18, Vector2(sc, sc), 0.0, c))   # (on the card: set alone, it
			# replaced the card's transform, the stamp came down in the screen's top-left corner over the title, and the
			# card's own status stamp and pin after it were drawn there too)
			draw_rect(Rect2(Vector2(-sw * 0.5 - 8.0 * k, -sz * 0.8), Vector2(sw + 16.0 * k, sz * 1.2)), Color(0.98, 0.95, 0.9, 0.9))
			draw_rect(Rect2(Vector2(-sw * 0.5 - 8.0 * k, -sz * 0.8), Vector2(sw + 16.0 * k, sz * 1.2)), Color(0.08, 0.3, 0.12), false, 2.5 * k)
			_text(Vector2(-sw * 0.5, sz * 0.18), stamp, sz, Color(0.08, 0.3, 0.12), -1, HORIZONTAL_ALIGNMENT_LEFT, 800)
			draw_set_transform_matrix(_xf)
	elif kind == "card" or kind == "noticed":
		for j in 4:
			draw_line(r.position + Vector2(10.0 * k, (52.0 + j * 18.0) * k), r.position + Vector2(r.size.x - 10.0 * k, (52.0 + j * 18.0) * k), Color(0.6, 0.75, 0.9, 0.6), maxf(1.0, k * 0.8))
		draw_multiline_string(Style.font(500), r.position + Vector2(12.0 * k, 48.0 * k), t_(it.get("body", "")), HORIZONTAL_ALIGNMENT_LEFT,
			r.size.x - 24.0 * k, int(15.5 * k), 4, Color(0.15, 0.2, 0.5))
	elif Doc.has(it):                                     # a paper pinned up: the sheet itself, small
		var bs := Doc.base_size(it)
		var room := Rect2(r.position + Vector2(8.0, 6.0) * k, r.size - Vector2(16.0, 40.0) * k)
		var fit := minf(room.size.x / bs.x, room.size.y / bs.y)
		Doc.base_xf = _xf
		Doc.draw(self, Rect2(room.get_center() - bs * fit * 0.5, bs * fit), it, lang)
		Doc.base_xf = Transform2D.IDENTITY
	else:
		for j in 4:
			draw_line(r.position + Vector2(14.0 * k, (34.0 + j * 15.0) * k), r.position + Vector2(r.size.x - (14.0 + (34.0 if j == 3 else 0.0)) * k, (34.0 + j * 15.0) * k), Color(0, 0, 0, 0.15), 2.0 * k)
	if kind != "claim":
		draw_multiline_string(Style.font(600), Vector2(r.position.x + 10.0 * k, r.end.y - (26.0 if kind == "photo" else 12.0) * k), t_(it.get("title", "")),
			HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 20.0 * k, int(15.5 * k), 2, ink)
	if it.has("tag") and status_fn.is_valid():          # where it stands: a rubber stamp in the corner, his own hand
		var st: String = status_fn.call(str(it["tag"]))
		if st != "":
			var scol: Color = {"two legs": Color(0.1, 0.5, 0.2), "one leg": Color(0.75, 0.5, 0.05), "bought": Color(0.75, 0.12, 0.1),
				"bought, backed": Color(0.6, 0.35, 0.1), "before the court": Color(0.15, 0.25, 0.6)}.get(st, INK)
			var label: String = st.to_upper() if lang == "en" else {"two legs": "இரண்டு கால்", "one leg": "ஒரு கால்",
				"bought": "விலைக்கு வாங்கியது", "bought, backed": "வாங்கியது, துணையுடன்", "before the court": "நீதிமன்றத்தில்"}.get(st, st)
			var sr := Rect2(r.position + Vector2(r.size.x - 122.0 * k, 12.0 * k), Vector2(112.0, 22.0) * k)
			draw_rect(sr, Color(scol, 0.12))
			draw_rect(sr, Color(scol, 0.85), false, 1.5 * k)
			_text(sr.position + Vector2(0, 16.0 * k), label, 12.0 * k, scol, sr.size.x, HORIZONTAL_ALIGNMENT_CENTER, 700)
	if pin:
		var hp := r.position + Vector2(r.size.x * 0.5, 8.0 * k)
		draw_circle(hp + Vector2(2, 3) * k, 7.0 * k, Color(0, 0, 0, 0.3))
		draw_circle(hp, 7.0 * k, Color(0.85, 0.15, 0.15))
		draw_circle(hp - Vector2(2, 2) * k, 2.5 * k, Color(1, 0.6, 0.6))
