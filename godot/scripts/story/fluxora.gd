extends Control
## Fluxora ERP on the office computer (story.gd, the "erp" step; the user's own product, 2026-12-15: "add my Fluxora
## erp advertisement as game play"). Its look is ours (the user: "Design it yourself"): a light, modern business app,
## a navy sidebar with the Fluxora mark, white cards, teal for what you act on. The app's own words are English, as
## such software is; the hints follow the game's language. Three screens, one per "mode":
##   "cash"       a cash entry: the paper beside the screen says what came from the bank; he picks each field's
##                value (chips) and types the amount; Save checks it, a wrong field glows red, twice wrong his nudge
##                shows. Saved: the entry in today's cash book, the balance moves.
##   "bill"       a bill: the customer, the items the note asks for (added from the price list, a click takes one
##                off), the total working itself out as he goes; Create bill checks it. Right: the bill, numbered,
##                sent on WhatsApp.
##   "dashboard"  the weeks after (a cutscene, not played): the figures count up, the weeks' bars grow. Closes itself.
## A click, E or Enter puts it away when it's done. Testing: solve() fills it in right.

signal solved
signal closed

const Style := preload("res://scripts/ui/hud_style.gd")

const NAVY := Color(0.06, 0.09, 0.16)
const NAVY2 := Color(0.10, 0.14, 0.24)
const TEAL := Color(0.08, 0.72, 0.65)
const INDIGO := Color(0.39, 0.40, 0.95)
const BG := Color(0.945, 0.96, 0.975)
const CARD := Color(1, 1, 1)
const TXT := Color(0.06, 0.09, 0.16)
const MUTED := Color(0.39, 0.45, 0.55)
const LINE := Color(0.89, 0.91, 0.94)
const BAD := Color(0.88, 0.25, 0.25)
const GOOD := Color(0.09, 0.64, 0.36)
const Doc := preload("res://scripts/ui/doc_kit.gd")
const Kit := preload("res://scripts/ui/ui_kit.gd")
const PAPER := Color(0.97, 0.94, 0.84)

var lang := "en"
var mode := "cash"
var spec := {}

var _hits: Array = []                     # [Rect2, id] for this frame's clickable things
var _pick := {}                           # field index → chosen option (cash); "customer" → index (bill)
var _amount := ""                         # typed digits (cash)
var _typing := false
var _lines: Array = []                    # item indices on the bill
var _wrong := {}                          # what glows red after a wrong Save
var _tries := 0
var _done := false
var _t := 0.0
var _shake := 0.0
var _toast := 0.0
var _hover := ""


func L(en: String, ta: String) -> String:
	return ta if lang == "ta" else en


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func open(m: String, s: Dictionary) -> void:
	mode = m
	spec = s
	_pick = {}
	_amount = ""
	_typing = false
	_lines = []
	_wrong = {}
	_tries = 0
	_done = false
	_t = 0.0
	_toast = 0.0
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if get_parent():
		get_parent().move_child(self, -1)


func close() -> void:
	if not visible:
		return
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()


## (testing) fill it in right and save
func solve() -> void:
	if mode == "cash":
		var fs: Array = spec.get("fields", [])
		for i in fs.size():
			_pick[i] = int(fs[i]["answer"])
		_amount = str(int(spec.get("amount", 0)))
	elif mode == "bill":
		_pick["customer"] = int(spec.get("customer", 0))
		_lines = []
		for w in spec.get("want", []):
			_lines.append(int(w))
	_submit()


func _process(dt: float) -> void:
	if not visible:
		return
	_t += dt
	_shake = maxf(0.0, _shake - dt * 3.0)
	_toast = maxf(0.0, _toast - dt)
	if mode == "dashboard" and _t > float(spec.get("secs", 10.0)):
		close()
	queue_redraw()


# ---- input ----
func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		_hover = _hit_at(e.position)
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		if _done or mode == "dashboard":
			if _t > 0.6:
				close()
			return
		_click(_hit_at(e.position))
		accept_event()


func _unhandled_key_input(e: InputEvent) -> void:
	if not visible or not (e is InputEventKey) or not e.pressed:
		return
	var k: int = e.keycode
	if _done or mode == "dashboard":
		if k in [KEY_E, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE] and _t > 0.6:
			close()
		get_viewport().set_input_as_handled()
		return
	if mode == "cash" and _typing:
		if k >= KEY_0 and k <= KEY_9 and _amount.length() < 9:
			_amount += str(k - KEY_0)
		elif k >= KEY_KP_0 and k <= KEY_KP_9 and _amount.length() < 9:
			_amount += str(k - KEY_KP_0)
		elif k == KEY_BACKSPACE:
			_amount = _amount.substr(0, maxi(0, _amount.length() - 1))
		_wrong.erase("amount")
	if k in [KEY_ENTER, KEY_KP_ENTER]:
		_submit()
	get_viewport().set_input_as_handled()


func _hit_at(p: Vector2) -> String:
	for h in _hits:
		if (h[0] as Rect2).has_point(p):
			return str(h[1])
	return ""


func _click(id: String) -> void:
	_typing = false
	if id == "":
		return
	if id == "save":
		_submit()
	elif id == "amount":
		_typing = true
	elif id.begins_with("f"):                          # "f<field>_<option>"
		var parts := id.substr(1).split("_")
		_pick[int(parts[0])] = int(parts[1])
		_wrong.erase(int(parts[0]))
	elif id.begins_with("c"):                          # a customer
		_pick["customer"] = int(id.substr(1))
		_wrong.erase("customer")
	elif id.begins_with("add"):
		var i := int(id.substr(3))
		if not i in _lines:
			_lines.append(i)
		_wrong.erase("items")
	elif id.begins_with("del"):
		_lines.erase(int(id.substr(3)))
		_wrong.erase("items")


func _submit() -> void:
	_wrong = {}
	if mode == "cash":
		var fs: Array = spec.get("fields", [])
		for i in fs.size():
			if int(_pick.get(i, -1)) != int(fs[i]["answer"]):
				_wrong[i] = true
		if int("0" + _amount) != int(spec.get("amount", 0)):
			_wrong["amount"] = true
	elif mode == "bill":
		if int(_pick.get("customer", -1)) != int(spec.get("customer", 0)):
			_wrong["customer"] = true
		var want: Array = []
		for w in spec.get("want", []):
			want.append(int(w))
		var have := _lines.duplicate()
		want.sort()
		have.sort()
		if want != have:
			_wrong["items"] = true
	if _wrong.is_empty():
		_done = true
		_t = 0.0
		_toast = 3.0
		solved.emit()
	else:
		_tries += 1
		_shake = 1.0


# ---- money ----
static func rupees(n: int) -> String:                 # Indian grouping: 1,86,000
	var s := str(absi(n))
	if s.length() > 3:
		var head := s.substr(0, s.length() - 3)
		var tail := s.substr(s.length() - 3)
		var parts: Array = []
		while head.length() > 2:
			parts.push_front(head.substr(head.length() - 2))
			head = head.substr(0, head.length() - 2)
		if head != "":
			parts.push_front(head)
		s = ",".join(parts) + "," + tail
	return ("-" if n < 0 else "") + "₹" + s


func _bill_sums() -> Array:                            # [subtotal, gst, total]
	var items: Array = spec.get("items", [])
	var sub := 0
	var gst := 0
	for i in _lines:
		var it: Dictionary = items[i]
		sub += int(it["price"])
		gst += int(round(float(it["price"]) * float(it.get("gst", 0)) / 100.0))
	return [sub, gst, sub + gst]


# ---- drawing helpers ----
func _box(r: Rect2, col: Color, rad: float, border := Color(0, 0, 0, 0), bw := 1.0) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(rad))
	if border.a > 0.0:
		sb.border_color = border
		sb.set_border_width_all(maxi(1, int(bw)))
	sb.anti_aliasing = true
	draw_style_box(sb, r)


func _tx(at: Vector2, t: String, size: float, col: Color, w := 400, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string(Style.font(w), at, t, align, width, int(size), col)


func _logo(at: Vector2, size: float, k: float) -> void:
	# the Fluxora mark: a rounded square, teal into indigo, and three flowing strokes making an F
	var r := Rect2(at, Vector2(size, size))
	_box(r, INDIGO, size * 0.26)
	var steps := 10
	for i in steps:                                    # (the teal coming in from the top left)
		var a := 1.0 - float(i) / steps
		var rr := Rect2(at, Vector2(size * a, size * a))
		_box(rr, Color(TEAL.r, TEAL.g, TEAL.b, 0.14), size * 0.26 * a)
	var w := size * 0.11
	var x0 := at.x + size * 0.3
	var y0 := at.y + size * 0.25
	draw_line(Vector2(x0, y0), Vector2(x0, at.y + size * 0.77), Color.WHITE, w, true)
	var pts := PackedVector2Array()
	for i in 12:
		var u := float(i) / 11.0
		pts.append(Vector2(x0 + u * size * 0.42, y0 + sin(u * PI) * -size * 0.04))
	draw_polyline(pts, Color.WHITE, w, true)
	var pts2 := PackedVector2Array()
	for i in 12:
		var u := float(i) / 11.0
		pts2.append(Vector2(x0 + u * size * 0.3, at.y + size * 0.5 + sin(u * PI) * -size * 0.04))
	draw_polyline(pts2, Color(1, 1, 1, 0.85), w, true)


func _button(r: Rect2, label: String, id: String, k: float, primary := true) -> void:
	var hov := _hover == id
	var col := TEAL if primary else CARD
	if hov and primary:
		col = TEAL.darkened(0.12)
	_box(r, col, 8 * k, LINE if not primary else Color(0, 0, 0, 0))
	_tx(Vector2(r.position.x, r.position.y + r.size.y * 0.5 + 6 * k), label, 15 * k, Color.WHITE if primary else TXT, 600,
		HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	_hits.append([r, id])


# ---- the screen ----
func _draw() -> void:
	_hits.clear()
	var vs := get_viewport_rect().size
	var k := Style.s(self)
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.78))
	# the office monitor: a black bezel, the stand's neck below
	var sw := minf(vs.x * 0.86, 1560 * k)
	var sh := minf(vs.y * 0.8, sw * 0.58)
	var mon := Rect2((vs.x - sw) / 2.0, (vs.y - sh) / 2.0 - 16 * k, sw, sh)
	if _shake > 0.0:
		mon.position.x += sin(_t * 60.0) * 7.0 * k * _shake
	_box(Rect2(mon.position.x + sw * 0.46, mon.end.y, sw * 0.08, 26 * k), Color(0.12, 0.12, 0.13), 2)
	_box(mon.grow(14 * k), Color(0.05, 0.05, 0.06), 14 * k)
	draw_rect(mon, BG)
	_draw_app(mon, k)
	# under the screen: what to do (the game's words), and his nudge after two wrong tries
	var help := ""
	if mode == "dashboard":
		help = ""
	elif _done:
		help = L("click, E or Enter: done", "கிளிக், E அல்லது Enter: முடிஞ்சுது")
	elif mode == "cash":
		help = L("pick each field from the bank slip · click the amount and type it · Save", "பேங்க் ஸ்லிப் பாத்து ஒவ்வொன்னா தேர்ந்தெடுங்க · தொகைய டைப் பண்ணுங்க · Save")
	else:
		help = L("the customer, then the items on the note · Create bill", "வாடிக்கையாளர், அப்புறம் குறிப்புல உள்ள ஐட்டம்ஸ் · Create bill")
	if help != "":
		_tx(Vector2(0, mon.end.y + 58 * k), help, 15 * k, Color(1, 1, 1, 0.6), 400, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	var nudge: String = str(spec.get("nudge", ""))
	if _tries >= 2 and not _done and nudge != "":
		_tx(Vector2(0, mon.position.y - 30 * k), nudge, 17 * k, Color(0.95, 0.85, 0.6), 500, HORIZONTAL_ALIGNMENT_CENTER, vs.x)


func _draw_app(s: Rect2, k: float) -> void:
	# the sidebar
	var side := Rect2(s.position, Vector2(230 * k, s.size.y))
	draw_rect(side, NAVY)
	_logo(side.position + Vector2(22 * k, 24 * k), 38 * k, k)
	_tx(side.position + Vector2(72 * k, 50 * k), "Fluxora", 22 * k, Color.WHITE, 700)
	_tx(side.position + Vector2(73 * k, 68 * k), "ERP", 11 * k, Color(1, 1, 1, 0.5), 600)
	var nav := [["Dashboard", "dashboard"], ["Sales & Bills", "bill"], ["Cash & Bank", "cash"], ["Payroll", ""],
		["Inventory", ""], ["GST & Reports", ""]]
	for i in nav.size():
		var y := side.position.y + 118 * k + i * 44 * k
		var on: bool = nav[i][1] == mode
		if on:
			_box(Rect2(side.position.x + 12 * k, y - 26 * k, side.size.x - 24 * k, 38 * k), NAVY2, 8 * k)
			draw_rect(Rect2(side.position.x + 12 * k, y - 20 * k, 3 * k, 26 * k), TEAL)
		_tx(Vector2(side.position.x + 30 * k, y), nav[i][0], 15 * k, Color.WHITE if on else Color(1, 1, 1, 0.55), 500 if on else 400)
	_tx(Vector2(side.position.x + 22 * k, side.end.y - 46 * k), "Raghavan Developers", 13 * k, Color(1, 1, 1, 0.8), 600)
	_tx(Vector2(side.position.x + 22 * k, side.end.y - 26 * k), "Gandhipuram · FY 2026-27", 11 * k, Color(1, 1, 1, 0.45))
	# the top bar
	var main := Rect2(side.end.x, s.position.y, s.size.x - side.size.x, s.size.y)
	draw_rect(Rect2(main.position, Vector2(main.size.x, 58 * k)), CARD)
	draw_line(Vector2(main.position.x, main.position.y + 58 * k), Vector2(main.end.x, main.position.y + 58 * k), LINE, 1)
	var title: String = {"cash": "Cash & Bank  ›  New cash entry", "bill": "Sales & Bills  ›  New bill", "dashboard": "Dashboard"}.get(mode, "")
	_tx(main.position + Vector2(28 * k, 36 * k), title, 17 * k, TXT, 600)
	_box(Rect2(main.end.x - 140 * k, main.position.y + 14 * k, 30 * k, 30 * k), TEAL, 15 * k)
	_tx(Vector2(main.end.x - 140 * k, main.position.y + 35 * k), "K", 14 * k, Color.WHITE, 700, HORIZONTAL_ALIGNMENT_CENTER, 30 * k)
	_tx(Vector2(main.end.x - 102 * k, main.position.y + 35 * k), "Karthik", 14 * k, TXT, 500)
	var body := Rect2(main.position + Vector2(28 * k, 82 * k), main.size - Vector2(56 * k, 106 * k))
	match mode:
		"cash":
			_draw_cash(body, k)
		"bill":
			_draw_bill(body, k)
		"dashboard":
			_draw_dash(body, k)
	if _done and _toast > 0.0 and mode != "dashboard":
		var msg := "Saved · Cash book updated" if mode == "cash" else "Bill created · Sent on WhatsApp"
		var tw := Style.width_of(msg, 15 * k, 600) + 60 * k
		var tr := Rect2(main.get_center().x - tw / 2, main.end.y - 70 * k, tw, 44 * k)
		_box(tr, NAVY, 10 * k)
		draw_circle(tr.position + Vector2(24 * k, 22 * k), 8 * k, GOOD)
		_tx(tr.position + Vector2(42 * k, 28 * k), msg, 15 * k, Color.WHITE, 600)


# the paper beside the keyboard: what to put in, as it came (the bank slip, Joseph's note)
func _draw_paper(r: Rect2, k: float) -> void:
	var lines: Array = spec.get("paper", [])
	if lines.is_empty():
		return
	var head := str(lines[0])
	var s := r.size.x / 330.0
	if head == head.to_upper():                          # the bank's counterfoil: green print, filled in in pen
		var green := Color(0.06, 0.33, 0.27)
		Kit.paper(self, r, s * 0.6, Color(0.9, 0.95, 0.9))
		draw_texture_rect(Doc._blotch_tex(), r, false, Color(1, 1, 1, 0.35))
		draw_rect(Rect2(r.position, Vector2(r.size.x, 5 * s)), green)
		draw_circle(r.position + Vector2(26, 30) * s, 13 * s, green)
		Doc.text(self, r.position + Vector2(13, 34) * s, "KN", 10 * s, Color(0.95, 0.97, 0.92), 800, HORIZONTAL_ALIGNMENT_CENTER, 26 * s)
		Doc.text(self, r.position + Vector2(46, 30) * s, head, 13 * s, green, 800)
		Doc.text(self, r.position + Vector2(46, 44) * s, "COUNTERFOIL  ·  அடிச்சீட்டு", 9 * s, green, 700)
		var y := r.position.y + 80 * s
		for i in range(1, lines.size()):
			var ln := str(lines[i])
			if ln.begins_with("₹"):
				var ab := Rect2(r.position.x + 18 * s, y - 24 * s, 170 * s, 34 * s)
				draw_rect(ab, Color(1, 1, 1, 0.5))
				draw_rect(ab, green, false, 1.4 * s)
				Doc.text(self, ab.position + Vector2(8, 25) * s, "₹", 17 * s, green, 700)
				Doc.hand(self, ab.position + Vector2(28, 26) * s, ln.trim_prefix("₹") + "/-", 19 * s, Doc.PEN, i)
				y += 44 * s
			else:
				Doc.dots(self, Vector2(r.position.x + 18 * s, y + 4 * s), Vector2(r.end.x - 18 * s, y + 4 * s), s, Color(green, 0.5))
				Doc.hand(self, Vector2(r.position.x + 20 * s, y), ln, 15 * s, Doc.PEN, i)
				y += 32 * s
	else:                                                # a note torn off a pad, in Joseph's pen
		Kit.paper(self, r, s * 0.6, Color(0.97, 0.96, 0.9))
		draw_texture_rect(Doc._blotch_tex(), r, false, Color(1, 1, 1, 0.4))
		var ly := r.position.y + 40 * s
		while ly < r.end.y - 8 * s:
			draw_line(Vector2(r.position.x + 6 * s, ly + 5 * s), Vector2(r.end.x - 6 * s, ly + 5 * s), Color(0.45, 0.6, 0.8, 0.35), maxf(1.0, 0.8 * s))
			ly += 30 * s
		draw_line(Vector2(r.position.x + 34 * s, r.position.y), Vector2(r.position.x + 34 * s, r.end.y), Color(0.85, 0.3, 0.3, 0.4), maxf(1.0, s))
		var y := r.position.y + 40 * s
		for ln in lines:
			Doc.hand(self, Vector2(r.position.x + 42 * s, y), str(ln), 17 * s, Doc.PEN, int(y))
			y += 30 * s


func _draw_cash(b: Rect2, k: float) -> void:
	var paper := Rect2(b.end.x - 330 * k, b.position.y, 330 * k, 250 * k)
	_draw_paper(paper, k)
	var card := Rect2(b.position, Vector2(b.size.x - 360 * k, b.size.y * 0.62))
	_box(card, CARD, 12 * k, LINE)
	var y := card.position.y + 40 * k
	_tx(Vector2(card.position.x + 26 * k, y), "Voucher  CV-0001", 13 * k, MUTED, 500)
	y += 26 * k
	var fs: Array = spec.get("fields", [])
	for i in fs.size():
		_tx(Vector2(card.position.x + 26 * k, y + 22 * k), str(fs[i]["label"]), 14 * k, MUTED, 500)
		var x := card.position.x + 190 * k
		var opts: Array = fs[i]["options"]
		for j in opts.size():
			var t := str(opts[j])
			var w := Style.width_of(t, 14 * k, 500) + 30 * k
			var rr := Rect2(x, y, w, 34 * k)
			var on := int(_pick.get(i, -1)) == j
			var red: bool = on and _wrong.has(i)
			_box(rr, Color(TEAL.r, TEAL.g, TEAL.b, 0.12) if on else CARD, 17 * k, (BAD if red else (TEAL if on else LINE)), 2 if on else 1)
			_tx(Vector2(rr.position.x, rr.position.y + 23 * k), t, 14 * k, (BAD if red else (TEAL.darkened(0.3) if on else TXT)), 500,
				HORIZONTAL_ALIGNMENT_CENTER, w)
			_hits.append([rr, "f%d_%d" % [i, j]])
			x += w + 10 * k
		if _wrong.has(i) and not _pick.has(i):
			draw_rect(Rect2(card.position.x + 190 * k, y + 36 * k, 140 * k, 2 * k), BAD)
		y += 54 * k
	# the amount: click it, type
	_tx(Vector2(card.position.x + 26 * k, y + 26 * k), "Amount", 14 * k, MUTED, 500)
	var ar := Rect2(card.position.x + 190 * k, y, 260 * k, 40 * k)
	var bad: bool = _wrong.has("amount")
	_box(ar, CARD, 8 * k, BAD if bad else (TEAL if _typing else LINE), 2 if (_typing or bad) else 1)
	var shown := rupees(int("0" + _amount)) if _amount != "" else ""
	var caret := "|" if _typing and fmod(_t, 1.0) < 0.55 else ""
	_tx(Vector2(ar.position.x + 14 * k, ar.position.y + 27 * k), (shown + caret) if (shown != "" or _typing) else "₹ type here",
		17 * k, TXT if shown != "" else MUTED, 600 if shown != "" else 400)
	_hits.append([ar, "amount"])
	if not _done:
		_button(Rect2(card.end.x - 150 * k, card.end.y - 62 * k, 124 * k, 42 * k), "Save", "save", k)
	# today's cash book, under it
	var book := Rect2(b.position.x, card.end.y + 20 * k, card.size.x, b.end.y - card.end.y - 20 * k)
	_box(book, CARD, 12 * k, LINE)
	_tx(book.position + Vector2(22 * k, 32 * k), "Today's cash book", 15 * k, TXT, 600)
	var opening := int(spec.get("opening", 0))
	var rows: Array = [["Opening balance", "", opening]]
	if _done:
		rows.append([str(spec.get("entry", "Cash withdrawn")), rupees(int(spec.get("amount", 0))), opening + int(spec.get("amount", 0))])
	var ry := book.position.y + 62 * k
	for r in rows:
		_tx(Vector2(book.position.x + 22 * k, ry), r[0], 14 * k, TXT)
		_tx(Vector2(book.position.x + book.size.x * 0.55, ry), r[1], 14 * k, GOOD, 600)
		_tx(Vector2(book.position.x, ry), rupees(r[2]), 14 * k, TXT, 600, HORIZONTAL_ALIGNMENT_RIGHT, book.size.x - 22 * k)
		ry += 28 * k


func _draw_bill(b: Rect2, k: float) -> void:
	var paper := Rect2(b.end.x - 300 * k, b.position.y, 300 * k, 210 * k)
	_draw_paper(paper, k)
	var left := Rect2(b.position, Vector2(b.size.x * 0.42, b.size.y))
	# customers
	var ch: float = 58.0 * k + spec.get("customers", []).size() * 34.0 * k
	_box(Rect2(left.position, Vector2(left.size.x, ch)), CARD, 12 * k, LINE if not _wrong.has("customer") else BAD, 1 if not _wrong.has("customer") else 2)
	_tx(left.position + Vector2(20 * k, 30 * k), "Customer", 14 * k, MUTED, 600)
	var cs: Array = spec.get("customers", [])
	for i in cs.size():
		var rr := Rect2(left.position.x + 12 * k, left.position.y + 44 * k + i * 34 * k, left.size.x - 24 * k, 30 * k)
		var on := int(_pick.get("customer", -1)) == i
		if on:
			_box(rr, Color(TEAL.r, TEAL.g, TEAL.b, 0.12), 6 * k)
		elif _hover == "c%d" % i:
			_box(rr, BG, 6 * k)
		draw_circle(rr.position + Vector2(16 * k, 15 * k), 6 * k, TEAL if on else LINE)
		_tx(rr.position + Vector2(32 * k, 21 * k), str(cs[i]), 14 * k, TXT, 600 if on else 400)
		_hits.append([rr, "c%d" % i])
	# the price list
	var pl := Rect2(left.position.x, left.position.y + ch + 16 * k, left.size.x, left.size.y - ch - 16 * k)
	_box(pl, CARD, 12 * k, LINE)
	_tx(pl.position + Vector2(20 * k, 30 * k), "Items", 14 * k, MUTED, 600)
	var items: Array = spec.get("items", [])
	for i in items.size():
		var rr := Rect2(pl.position.x + 12 * k, pl.position.y + 44 * k + i * 40 * k, pl.size.x - 24 * k, 36 * k)
		var has := i in _lines
		if _hover == "add%d" % i and not has:
			_box(rr, BG, 6 * k)
		_tx(rr.position + Vector2(10 * k, 23 * k), str(items[i]["name"]), 14 * k, MUTED if has else TXT)
		_tx(Vector2(rr.position.x, rr.position.y + 23 * k), rupees(int(items[i]["price"])), 14 * k, MUTED, 500, HORIZONTAL_ALIGNMENT_RIGHT, rr.size.x - 50 * k)
		var mc := Vector2(rr.end.x - 26 * k, rr.position.y + 18 * k)
		if has:                                        # (a tick, drawn: not every font has one)
			draw_polyline(PackedVector2Array([mc + Vector2(-7, 0) * k, mc + Vector2(-2, 5) * k, mc + Vector2(7, -6) * k]), GOOD, 2.5 * k, true)
		else:
			draw_line(mc + Vector2(-7, 0) * k, mc + Vector2(7, 0) * k, TEAL, 2.5 * k)
			draw_line(mc + Vector2(0, -7) * k, mc + Vector2(0, 7) * k, TEAL, 2.5 * k)
		_hits.append([rr, "add%d" % i])
	# the bill, building
	var bill := Rect2(left.end.x + 20 * k, b.position.y, b.size.x - left.size.x - 340 * k, b.size.y)
	_box(bill, CARD, 12 * k, LINE if not _wrong.has("items") else BAD, 1 if not _wrong.has("items") else 2)
	var bx := bill.position.x + 24 * k
	_tx(Vector2(bx, bill.position.y + 36 * k), "TAX INVOICE", 13 * k, MUTED, 700)
	_tx(Vector2(bill.position.x, bill.position.y + 36 * k), "FX/26-27/0001" if _done else "Draft", 13 * k, TEAL if _done else MUTED, 600,
		HORIZONTAL_ALIGNMENT_RIGHT, bill.size.x - 24 * k)
	var who := str(cs[int(_pick["customer"])]) if _pick.has("customer") else "—"
	_tx(Vector2(bx, bill.position.y + 66 * k), "Bill to:  " + who, 15 * k, TXT, 600)
	draw_line(Vector2(bx, bill.position.y + 84 * k), Vector2(bill.end.x - 24 * k, bill.position.y + 84 * k), LINE, 1)
	var ly := bill.position.y + 112 * k
	for i in _lines:
		var rr := Rect2(bx - 8 * k, ly - 22 * k, bill.size.x - 32 * k, 32 * k)
		if _hover == "del%d" % i and not _done:
			_box(rr, Color(BAD.r, BAD.g, BAD.b, 0.07), 6 * k)
		_tx(Vector2(bx, ly), str(items[i]["name"]), 14 * k, TXT)
		_tx(Vector2(bill.position.x, ly), rupees(int(items[i]["price"])), 14 * k, TXT, 500, HORIZONTAL_ALIGNMENT_RIGHT, bill.size.x - 24 * k)
		if not _done:
			_hits.append([rr, "del%d" % i])
		ly += 32 * k
	if _lines.is_empty():
		_tx(Vector2(bx, ly), "Add items from the list", 14 * k, MUTED)
	var sums := _bill_sums()
	var ty := bill.end.y - 150 * k
	draw_line(Vector2(bx, ty), Vector2(bill.end.x - 24 * k, ty), LINE, 1)
	for row in [["Subtotal", sums[0], 14, 400], ["GST", sums[1], 14, 400], ["Total", sums[2], 20, 700]]:
		ty += (26 if row[2] == 14 else 34) * k
		_tx(Vector2(bx, ty), row[0], row[2] * k, TXT if row[3] == 700 else MUTED, row[3])
		_tx(Vector2(bill.position.x, ty), rupees(row[1]), row[2] * k, TXT, row[3], HORIZONTAL_ALIGNMENT_RIGHT, bill.size.x - 24 * k)
	if not _done:
		_button(Rect2(bill.end.x - 170 * k, bill.end.y - 56 * k, 146 * k, 40 * k), "Create bill", "save", k)
	else:
		_tx(Vector2(bx, bill.end.y - 28 * k), "Powered by Fluxora ERP", 12 * k, MUTED, 500)


func _draw_dash(b: Rect2, k: float) -> void:
	var grow := clampf(_t / 6.0, 0.0, 1.0)
	grow = 1.0 - pow(1.0 - grow, 3.0)
	var tiles: Array = spec.get("tiles", [])
	var tw := (b.size.x - 3 * 18 * k) / 4.0
	for i in mini(tiles.size(), 4):
		var t: Dictionary = tiles[i]
		var r := Rect2(b.position.x + i * (tw + 18 * k), b.position.y, tw, 118 * k)
		_box(r, CARD, 12 * k, LINE)
		_tx(r.position + Vector2(20 * k, 32 * k), str(t["label"]), 13 * k, MUTED, 600)
		var v := lerpf(float(t.get("from", 0)), float(t["to"]), grow)
		var vs := rupees(int(v)) if bool(t.get("money", false)) else ("%d%s" % [int(round(v)), str(t.get("unit", ""))])
		_tx(r.position + Vector2(20 * k, 76 * k), vs, 30 * k, TXT, 700)
		var up: bool = float(t["to"]) >= float(t.get("from", 0))
		var good: bool = up != bool(t.get("lower_better", false))
		_tx(r.position + Vector2(20 * k, 102 * k), str(t.get("note", "")), 12 * k, GOOD if good else BAD, 600)
	# the weeks: bills made, a bar each, growing
	var ch := Rect2(b.position.x, b.position.y + 140 * k, b.size.x, b.size.y - 140 * k)
	_box(ch, CARD, 12 * k, LINE)
	_tx(ch.position + Vector2(22 * k, 34 * k), str(spec.get("chart", "Bills per week")), 15 * k, TXT, 600)
	var weeks: Array = spec.get("weeks", [])
	var top := 1.0
	for w in weeks:
		top = maxf(top, float(w[1]))
	var area := Rect2(ch.position.x + 50 * k, ch.position.y + 60 * k, ch.size.x - 100 * k, ch.size.y - 110 * k)
	for g in 4:
		var gy := area.end.y - area.size.y * g / 3.0
		draw_line(Vector2(area.position.x, gy), Vector2(area.end.x, gy), LINE, 1)
	var n := weeks.size()
	var bw := area.size.x / maxf(1.0, n) * 0.5
	for i in n:
		var appear := clampf(grow * n - i * 0.6, 0.0, 1.0)
		var h := area.size.y * float(weeks[i][1]) / top * appear
		var x := area.position.x + (i + 0.5) * area.size.x / n - bw / 2
		var col := TEAL if i == n - 1 else Color(INDIGO.r, INDIGO.g, INDIGO.b, 0.75)
		_box(Rect2(x, area.end.y - h, bw, h), col, 6 * k)
		_tx(Vector2(x - 20 * k, area.end.y + 26 * k), str(weeks[i][0]), 13 * k, MUTED, 500, HORIZONTAL_ALIGNMENT_CENTER, bw + 40 * k)
		if appear >= 1.0:
			_tx(Vector2(x - 20 * k, area.end.y - h - 10 * k), str(int(weeks[i][1])), 14 * k, TXT, 700, HORIZONTAL_ALIGNMENT_CENTER, bw + 40 * k)
