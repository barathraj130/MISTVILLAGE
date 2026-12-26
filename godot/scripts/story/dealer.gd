extends Control
## The dealership's paperwork on screen (the prologue's "dealer" and "finance_desk" steps, story.gd):
##   card      a display vehicle's card, as on the stand beside it: the name, what kind, the specifications (engine,
##             power, mileage, tank, weight, seat height, brakes) and the on-road price broken down (ex-showroom,
##             registration, insurance, accessories). "Choose this one" or "Back".
##   finance   the finance officer's desk: for each vehicle chosen, its on-road price, a trade-in where there is one,
##             the down payment (a slider, from the lender's minimum), the tenure (12, 18, 24 or 36 months), the rate,
##             and the EMI worked out as you change them (finance.gd: P·r·(1+r)^n / ((1+r)^n − 1), rounded to the
##             rupee), the total interest, what he pays now against what he has. "Sign the loan papers" or "Not now".
## Mouse, or the keyboard: Enter confirms, Esc goes back.

const Finance := preload("res://scripts/city/finance.gd")
const Doc := preload("res://scripts/ui/doc_kit.gd")

signal card_closed(chosen: bool)
signal finance_done(result: Dictionary)      # {"ok": bool, "plans": [{"id", "down", "months", "emi"}]}

var lang := "en"
var mode := ""                               # "card" | "finance"
var _panel: PanelContainer
var _box: VBoxContainer
var _items: Array = []                       # finance: [{model, trade_in, down (₹), months}]
var _cfg := {}
var _cash := 0
var _sum: Label
var _ok_btn: Button
var _rows: Array = []                        # finance: per item, its labels to refresh


func L(en: String, ta: String) -> String:
	return ta if lang == "ta" else en


func t_(d) -> String:
	return str(d.get(lang, d.get("en", ""))) if d is Dictionary else str(d)


static func on_road(m: Dictionary) -> int:
	return int(m["ex_showroom"]) + int(m.get("rto", 0)) + int(m.get("insurance", 0)) + int(m.get("accessories", 0))


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


# ---- the paper: the stand's price card (white card stock, the dealer's red band) and the finance company's loan
# quotation (a printed form, its figures filled in by the officer's pen as you change them) ----
const RED_BAND := Color(0.68, 0.09, 0.1)
const GREEN_BAND := Color(0.06, 0.33, 0.27)
const HEAD_H := {"card": 104.0, "finance": 128.0}

var _style := "card"


func _frame(width: float, style := "card") -> void:
	_style = style
	for c in get_children():
		c.queue_free()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.size = get_viewport_rect().size
	add_child(dim)
	_panel = PanelContainer.new()
	var sb := StyleBoxEmpty.new()
	sb.content_margin_left = 34
	sb.content_margin_right = 34
	sb.content_margin_top = 14
	sb.content_margin_bottom = 26
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.custom_minimum_size = Vector2(width, 0)
	_panel.draw.connect(_paint)
	var vp := get_viewport_rect().size
	position = Vector2.ZERO
	size = vp
	var cc := CenterContainer.new()                 # (the paper in the middle of the screen, whatever its size)
	cc.position = Vector2.ZERO
	cc.size = vp
	add_child(cc)
	var scroll := ScrollContainer.new()             # (a tall desk scrolls on a small window)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(width + 60, minf(get_viewport_rect().size.y - 40.0, 880.0))
	cc.add_child(scroll)
	var pad := MarginContainer.new()                # (room for the paper's shadow)
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 30 if side != "top" else 12)
	scroll.add_child(pad)
	pad.add_child(_panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 6)
	_panel.add_child(_box)
	var head := Control.new()                       # (the letterhead is drawn here)
	head.custom_minimum_size = Vector2(0, HEAD_H[style])
	_box.add_child(head)
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _paint() -> void:
	var r := Rect2(Vector2.ZERO, _panel.size)
	var c: CanvasItem = _panel
	if _style == "card":
		Doc.sheet(c, r, 1.0, Doc.PAPER_WHITE, [], [], 0.35, false)
		c.draw_rect(Rect2(r.position, Vector2(r.size.x, 62.0)), RED_BAND)
		c.draw_rect(Rect2(Vector2(0, 62.0), Vector2(r.size.x, 3.0)), Color(0.95, 0.75, 0.2))
		var mono := Vector2(40.0, 31.0)               # the dealer's KT wheel
		c.draw_arc(mono, 19.0, 0.0, TAU, 40, Color(1, 1, 1, 0.92), 3.0, true)
		for i in 6:
			c.draw_line(mono, mono + Vector2.from_angle(TAU * i / 6.0) * 17.0, Color(1, 1, 1, 0.5), 1.4)
		c.draw_circle(mono, 9.0, RED_BAND)
		Doc.text(c, Vector2(mono.x - 8.0, mono.y + 5.0), "KT", 12.0, Color.WHITE, 800)
		Doc.text(c, Vector2(70.0, 30.0), "KONGU TWO-WHEELERS", 22.0, Color.WHITE, 800)
		Doc.text(c, Vector2(70.0, 50.0), "கொங்கு டூ-வீலர்ஸ்  ·  Sales · Service · Spares", 12.0, Color(1, 0.9, 0.85), 500)
		Doc.text(c, Vector2(r.size.x - 434.0, 30.0), "VELA", 18.0, Color.WHITE, 800, HORIZONTAL_ALIGNMENT_RIGHT, 400.0)
		Doc.text(c, Vector2(r.size.x - 434.0, 48.0), "Authorised dealer", 10.0, Color(1, 0.9, 0.85), 500, HORIZONTAL_ALIGNMENT_RIGHT, 400.0)
		Doc.text(c, Vector2(34.0, 86.0), "418, Avinashi Road, Peelamedu, Coimbatore 641 004", 11.0, Doc.FINE, 500)
		Doc.text(c, Vector2(r.size.x - 434.0, 86.0), "PRICE CARD  ·  விலை அட்டை", 11.0, RED_BAND, 800, HORIZONTAL_ALIGNMENT_RIGHT, 400.0)
		Doc.rule(c, 96.0, 34.0, r.size.x - 34.0, 1.0)
	else:
		Doc.sheet(c, r, 1.0, Doc.PAPER, [0.5], [], 0.8, true)
		c.draw_rect(Rect2(r.position, Vector2(r.size.x, 8.0)), GREEN_BAND)
		var mono := Vector2(58.0, 52.0)
		c.draw_circle(mono, 24.0, GREEN_BAND)
		c.draw_arc(mono, 19.0, 0.0, TAU, 40, Color(0.95, 0.97, 0.92, 0.8), 1.2, true)
		Doc.text(c, Vector2(mono.x - 13.0, mono.y + 6.0), "KTF", 13.0, Color(0.95, 0.97, 0.92), 800)
		var lender := str(_cfg.get("lender", ""))
		Doc.text(c, Vector2(96.0, 46.0), lender.to_upper(), 21.0, GREEN_BAND, 800)
		Doc.text(c, Vector2(96.0, 66.0), "கொங்கு டூ-வீலர் ஃபைனான்ஸ் லிமிடெட்  ·  Regd. office: Gandhipuram, Coimbatore", 11.0, Doc.FINE, 500)
		Doc.text(c, Vector2(r.size.x - 434.0, 40.0), "Desk: Kongu Two-Wheelers,", 10.0, Doc.FINE, 500, HORIZONTAL_ALIGNMENT_RIGHT, 400.0)
		Doc.text(c, Vector2(r.size.x - 434.0, 54.0), "Avinashi Road", 10.0, Doc.FINE, 500, HORIZONTAL_ALIGNMENT_RIGHT, 400.0)
		Doc.rule(c, 82.0, 34.0, r.size.x - 34.0, 1.0, true)
		Doc.text(c, Vector2(0.0, 106.0), "LOAN QUOTATION  /  கடன் விலைப்புள்ளி", 16.0, Doc.PRINT, 800, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		Doc.text(c, Vector2(34.0, 106.0), "Form KTF-Q2", 10.0, Doc.FINE, 600)
		Doc.text(c, Vector2(r.size.x - 434.0, 106.0), "Quotation No.", 10.0, Doc.FINE, 600, HORIZONTAL_ALIGNMENT_RIGHT, 400.0)
		Doc.hand(c, Vector2(r.size.x - 120.0, 124.0), "Q/1124/318", 14.0, Doc.PEN, 318)


func _paper_btn(b: Button, toggle := false) -> void:
	var col := GREEN_BAND if _style == "finance" else RED_BAND
	for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		var s := StyleBoxFlat.new()
		s.bg_color = Color(1, 1, 1, 0.0)
		s.border_color = Color(col, 0.75)
		s.set_border_width_all(2 if st != "disabled" else 1)
		s.set_corner_radius_all(4)
		s.content_margin_left = 12
		s.content_margin_right = 12
		s.content_margin_top = 6
		s.content_margin_bottom = 6
		if st == "hover":
			s.bg_color = Color(col, 0.1)
		elif st == "pressed" or st == "hover_pressed":
			s.bg_color = Color(col, 0.16) if not toggle else Color(Doc.PEN, 0.08)
			if toggle:                              # (a choice ringed in the officer's pen)
				s.border_color = Doc.PEN
				s.set_corner_radius_all(14)
		elif st == "focus":
			s.draw_center = false
			s.border_color = Color(col, 0.35)
		elif st == "disabled":
			s.border_color = Color(0.5, 0.5, 0.5, 0.4)
		if toggle and (st == "normal" or st == "hover" or st == "disabled"):
			s.border_color = Color(0, 0, 0, 0.0) if st == "normal" else Color(col, 0.3)
		b.add_theme_stylebox_override(st, s)
	b.add_theme_color_override("font_color", Doc.PRINT if toggle else col)
	b.add_theme_color_override("font_hover_color", col.darkened(0.2))
	b.add_theme_color_override("font_pressed_color", Doc.PEN if toggle else col.darkened(0.3))
	b.add_theme_color_override("font_hover_pressed_color", Doc.PEN if toggle else col.darkened(0.3))
	b.add_theme_color_override("font_focus_color", Doc.PEN if toggle and b.button_pressed else (Doc.PRINT if toggle else col))
	b.add_theme_color_override("font_disabled_color", Color(0.5, 0.5, 0.5, 0.7))


func _sep(double := false) -> void:
	var s := HSeparator.new()
	var line := StyleBoxLine.new()
	line.color = Doc.RULE
	line.thickness = 2 if double else 1
	s.add_theme_stylebox_override("separator", line)
	s.add_theme_constant_override("separation", 10)
	_box.add_child(s)


func _label(text: String, sz := 18, col := Doc.PRINT, parent: Control = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if parent == null else TextServer.AUTOWRAP_OFF
	(parent if parent else _box).add_child(l)
	return l


## A printed row: what it is (small print) and its value, the value typed, or in pen where the officer writes it in.
func _row(parent: Control, left: String, right: String, col := Doc.PRINT, pen := false) -> Label:
	var h := HBoxContainer.new()
	parent.add_child(h)
	var a := _label(left, 15, Doc.FINE, h)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var b := _label(right, 19 if pen else 16, col, h)
	if pen:
		b.add_theme_font_override("font", Doc.hand_font())
	return b


func _button(text: String, cb: Callable, parent: Control) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 17)
	b.custom_minimum_size = Vector2(190, 40)
	b.pressed.connect(cb)
	parent.add_child(b)
	_paper_btn(b)
	return b


func _close() -> void:
	visible = false
	mode = ""
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ---- the card ----
func open_card(m: Dictionary, already_chosen := false) -> void:
	mode = "card"
	_frame(560, "card")
	_label(t_(m["name"]), 27, Doc.PRINT).add_theme_font_override("font", Doc.font(800))
	_label(t_(m.get("kind_label", {})), 15, RED_BAND)
	_sep()
	_label(L("SPECIFICATIONS", "விவரக்குறிப்புகள்"), 12, Doc.FINE).add_theme_font_override("font", Doc.font(800))
	for s in m.get("specs", []):
		_row(_box, t_(s[0]), str(s[1]))
	_sep()
	_label(L("PRICE BREAK-UP", "விலை விவரம்"), 12, Doc.FINE).add_theme_font_override("font", Doc.font(800))
	_row(_box, L("Ex-showroom", "ஷோரூம் விலை"), Finance.rupees(int(m["ex_showroom"]) * 100, false))
	_row(_box, L("Registration (RTO)", "பதிவு (RTO)"), Finance.rupees(int(m.get("rto", 0)) * 100, false))
	_row(_box, L("Insurance (1 + 5 years)", "காப்பீடு (1 + 5 ஆண்டு)"), Finance.rupees(int(m.get("insurance", 0)) * 100, false))
	if int(m.get("accessories", 0)) > 0:
		_row(_box, L("Accessories (guard, mats, helmet)", "உபகரணங்கள் (கார்டு, மேட், ஹெல்மெட்)"), Finance.rupees(int(m["accessories"]) * 100, false))
	var box := PanelContainer.new()                  # (the on-road price, boxed in the band's red)
	var bs := StyleBoxFlat.new()
	bs.bg_color = Color(RED_BAND, 0.07)
	bs.border_color = RED_BAND
	bs.set_border_width_all(2)
	bs.content_margin_left = 12
	bs.content_margin_right = 12
	bs.content_margin_top = 6
	bs.content_margin_bottom = 6
	box.add_theme_stylebox_override("panel", bs)
	_box.add_child(box)
	var ph := HBoxContainer.new()
	box.add_child(ph)
	var pl := _label(L("ON-ROAD PRICE", "ஆன்-ரோடு விலை"), 16, RED_BAND, ph)
	pl.add_theme_font_override("font", Doc.font(800))
	pl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(Finance.rupees(on_road(m) * 100, false), 24, RED_BAND, ph).add_theme_font_override("font", Doc.font(800))
	_label(L("Prices subject to change without notice. Finance available on the spot. E.&O.E.",
		"விலைகள் முன்னறிவிப்பின்றி மாறலாம். உடனடி கடன் வசதி உண்டு."), 12, Doc.FINE)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	_box.add_child(h)
	if m.get("display_only", false):                  # (on show, not within what he came for: look, and back)
		var nl := _label(t_(m.get("note", {"en": "More than he came to spend.", "ta": "அவர் செலவழிக்க வந்ததை விட அதிகம்."})), 15, Doc.PENCIL, h)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nl.add_theme_font_override("font", Doc.hand_font())
		_button(L("Back", "திரும்ப"), func() -> void:
			_close()
			card_closed.emit(false), h)
		return
	_button(L("Chosen ✓", "தேர்ந்தெடுத்தது ✓") if already_chosen else L("Choose this one", "இதை தேர்வு செய்"), func() -> void:
		_close()
		card_closed.emit(true), h)
	_button(L("Back", "திரும்ப"), func() -> void:
		_close()
		card_closed.emit(false), h)


static var _grab: ImageTexture


## The slider's knob: a ballpoint's blue dot.
static func _grabber() -> ImageTexture:
	if _grab:
		return _grab
	var img := Image.create(20, 20, false, Image.FORMAT_RGBA8)
	for y in 20:
		for x in 20:
			var d := Vector2(x - 9.5, y - 9.5).length()
			var a := clampf(8.5 - d, 0.0, 1.0)
			var rim := clampf(d - 6.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(Doc.PEN.lerp(Color(0.05, 0.08, 0.3), rim), a))
	_grab = ImageTexture.create_from_image(img)
	return _grab


# ---- the finance desk ----
## items: [{"model", "trade_in" (₹)}]; cfg: {"lender", "rate_pa", "tenures", "min_down_pct", "default_months"}.
func open_finance(items: Array, cfg: Dictionary, cash: int) -> void:
	mode = "finance"
	_cfg = cfg
	_cash = cash
	_items = []
	_rows = []
	_frame(760, "finance")
	_label(L("Rate of interest %.1f%% p.a. on reducing balance. Minimum down payment %d%% of the on-road price. Subject to credit approval." % [float(cfg["rate_pa"]) * 100.0, int(cfg["min_down_pct"])],
		"வட்டி ஆண்டுக்கு %.1f%%, குறையும் இருப்பு. குறைந்தபட்ச முன்பணம் ஆன்-ரோடு விலையில் %d%%. கடன் ஒப்புதலுக்கு உட்பட்டது." % [float(cfg["rate_pa"]) * 100.0, int(cfg["min_down_pct"])]), 13, Doc.FINE)
	var who := HBoxContainer.new()
	_box.add_child(who)
	_label(L("Applicant:", "விண்ணப்பதாரர்:"), 15, Doc.FINE, who)
	var nm := _label("  Karthik M.", 20, Doc.PEN, who)
	nm.add_theme_font_override("font", Doc.hand_font())
	var n := 0
	for it in items:
		n += 1
		var m: Dictionary = it["model"]
		var price := on_road(m)
		var trade := int(it.get("trade_in", 0))
		var min_down := maxi(int(ceil(float(price) * float(cfg["min_down_pct"]) / 100.0 / 500.0)) * 500 - trade, 0)
		var rec := {"model": m, "trade_in": trade, "down": maxi(min_down, 0), "min_down": min_down, "months": int(cfg.get("default_months", 24))}
		_items.append(rec)
		_sep()
		var title := _label("%d.  %s" % [n, t_(m["name"]) + (L("  (for Divya)", "  (திவ்யாவுக்கு)") if str(it.get("rider", "")) == "divya" else "")], 19, Doc.PRINT)
		title.add_theme_font_override("font", Doc.font(800))
		_row(_box, L("On-road price", "ஆன்-ரோடு விலை"), Finance.rupees(price * 100, false))
		if trade > 0:
			_row(_box, L("Less: old scooter taken in exchange", "கழிவு: பழைய ஸ்கூட்டர் மாற்று மதிப்பு"), "− " + Finance.rupees(trade * 100, false), Doc.PEN, true)
		var dl := _row(_box, L("Down payment (margin money)", "முன்பணம்"), "", Doc.PEN, true)
		var sl := HSlider.new()
		sl.min_value = min_down
		sl.max_value = maxi(price - trade - 5000, min_down)
		sl.step = 500
		sl.value = min_down
		sl.custom_minimum_size = Vector2(0, 26)
		var track := StyleBoxFlat.new()                 # (the slider: a ruled line the pen moves along)
		track.bg_color = Color(Doc.RULE, 0.35)
		track.content_margin_top = 2
		track.content_margin_bottom = 2
		var filled := StyleBoxFlat.new()
		filled.bg_color = Color(Doc.PEN, 0.75)
		filled.content_margin_top = 2
		filled.content_margin_bottom = 2
		sl.add_theme_stylebox_override("slider", track)
		sl.add_theme_stylebox_override("grabber_area", filled)
		sl.add_theme_stylebox_override("grabber_area_highlight", filled)
		sl.add_theme_icon_override("grabber", _grabber())
		sl.add_theme_icon_override("grabber_highlight", _grabber())
		_box.add_child(sl)
		var th := HBoxContainer.new()
		th.add_theme_constant_override("separation", 6)
		_box.add_child(th)
		var tl := _label(L("Tenure:", "காலம்:"), 15, Doc.FINE, th)
		tl.custom_minimum_size = Vector2(70, 0)
		var group := ButtonGroup.new()
		for t in cfg["tenures"]:
			var b := Button.new()
			b.toggle_mode = true
			b.button_group = group
			b.text = L("%d months" % int(t), "%d மாதம்" % int(t))
			b.add_theme_font_size_override("font_size", 15)
			b.button_pressed = int(t) == int(rec["months"])
			b.pressed.connect(func() -> void:
				rec["months"] = int(t)
				_refresh())
			th.add_child(b)
			_paper_btn(b, true)
		var loan_l := _row(_box, L("Loan amount", "கடன் தொகை"), "", Doc.PEN, true)
		var emi_l := _row(_box, L("EMI (equated monthly instalment)", "மாத தவணை (EMI)"), "", Doc.PEN, true)
		emi_l.add_theme_font_size_override("font_size", 22)
		var int_l := _row(_box, L("Total interest over the loan", "மொத்த வட்டி"), "", Doc.PEN, true)
		sl.value_changed.connect(func(v: float) -> void:
			rec["down"] = int(v)
			_refresh())
		_rows.append({"rec": rec, "down": dl, "loan": loan_l, "emi": emi_l, "interest": int_l})
	_sep(true)
	_sum = _label("", 19, Doc.PEN)
	_sum.add_theme_font_override("font", Doc.hand_font())
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	_box.add_child(h)
	_ok_btn = _button(L("Sign the loan papers", "கடன் ஆவணங்களில் கையெழுத்து"), _confirm, h)
	_button(L("Not now", "இப்போ வேண்டாம்"), func() -> void:
		_close()
		finance_done.emit({"ok": false, "plans": []}), h)
	_refresh()


func plan_of(rec: Dictionary) -> Dictionary:
	var price := on_road(rec["model"])
	var p := (price - int(rec["trade_in"]) - int(rec["down"])) * 100
	var sch := Finance.schedule(p, float(_cfg["rate_pa"]), int(rec["months"]))
	var interest := 0
	for r in sch:
		interest += int(r["interest"])
	return {"principal": p, "emi": Finance.emi_rounded(p, float(_cfg["rate_pa"]), int(rec["months"])), "interest": interest}


func now_due() -> int:
	var n := 0
	for rec in _items:
		n += int(rec["down"])
	return n


func _refresh() -> void:
	var monthly := 0
	for r in _rows:
		var rec: Dictionary = r["rec"]
		var pl := plan_of(rec)
		(r["down"] as Label).text = Finance.rupees(int(rec["down"]) * 100, false)
		(r["loan"] as Label).text = Finance.rupees(int(pl["principal"]), false)
		(r["emi"] as Label).text = L("%s a month × %d" % [Finance.rupees(int(pl["emi"]), false), int(rec["months"])],
			"மாதம் %s × %d" % [Finance.rupees(int(pl["emi"]), false), int(rec["months"])])
		(r["interest"] as Label).text = Finance.rupees(int(pl["interest"]), true)
		monthly += int(pl["emi"])
	var due := now_due()
	_sum.text = L("To pay now: %s of the %s he has.   Every month from now: %s in EMIs." % [Finance.rupees(due * 100, false), Finance.rupees(_cash * 100, false), Finance.rupees(monthly, false)],
		"இப்போ கட்ட வேண்டியது: %s (கையில் %s).   இனி மாதா மாதம் EMI: %s." % [Finance.rupees(due * 100, false), Finance.rupees(_cash * 100, false), Finance.rupees(monthly, false)])
	_sum.add_theme_color_override("font_color", Doc.RED if due > _cash else Doc.PEN)
	_ok_btn.disabled = due > _cash


func _confirm() -> void:
	if now_due() > _cash:
		return
	var plans: Array = []
	for rec in _items:
		var pl := plan_of(rec)
		plans.append({"id": str(rec["model"]["id"]), "down": int(rec["down"]), "months": int(rec["months"]), "emi": int(pl["emi"]),
			"principal": int(pl["principal"]), "trade_in": int(rec["trade_in"])})
	_close()
	finance_done.emit({"ok": true, "plans": plans})


## (testing) the lender's minimum down payments, the default tenure, confirmed.
func auto() -> void:
	if mode == "card":
		_close()
		card_closed.emit(true)
	elif mode == "finance":
		_confirm()


func _unhandled_key_input(e: InputEvent) -> void:
	if not visible or not (e is InputEventKey) or not e.pressed:
		return
	var k := (e as InputEventKey).keycode
	if k == KEY_ESCAPE:
		var was := mode
		_close()
		if was == "card":
			card_closed.emit(false)
		else:
			finance_done.emit({"ok": false, "plans": []})
		get_viewport().set_input_as_handled()
	elif k == KEY_ENTER or k == KEY_KP_ENTER:
		if mode == "card":
			_close()
			card_closed.emit(true)
		elif mode == "finance" and not _ok_btn.disabled:
			_confirm()
		get_viewport().set_input_as_handled()
