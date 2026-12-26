extends Control
## A shop's counter (the food shopping brief): the shop's own menu as cards (a picture of each thing, rendered from
## food_kit.gd for food; its name, a line about it, the price in ₹, how many are left today, − n +), the categories as
## tabs, the basket on the right (each line, the total, the wallet and what it leaves), then Pay: a confirmation (the
## total, the wallet after) and the vendor hands it over. Not enough money: said plainly, nothing taken. Sold out or
## not served at this hour: the card says so and can't be added. Mouse or keys: Tab / ← → the category, ↑ ↓ the card,
## + − (or ← → with Shift) how many, Enter pay / confirm, Esc back or leave.
##   open(title, ids, wallet)       a plain counter (goods.gd STOCK, the GOODS prices): the medical, the hardware
##                                  shop, the mountain towns' shops
##   open_shop(spec)                a food business (story/shops.json): {title, kind, shop_id, sub, greet, wallet,
##                                  menu: [{cat, items: [{id, price, left (-1: never runs out), note ("": on sale)}]}]}
## finished(bought) with {id: count} (empty if he left); price_of(id) what it cost here.

const Goods := preload("res://scripts/city/goods.gd")
const Kit := preload("res://scripts/story/food_kit.gd")
const Food := preload("res://scripts/story/food.gd")
const Style := preload("res://scripts/ui/hud_style.gd")
const IVORY := Color("#F4F0E6")
const CARD := Color("#FFFDF7")
const FOREST := Color("#174B35")
const SAGE := Color("#A9B9A1")
const GOLD := Color("#C69A45")
const INK := Color("#252923")
const INK2 := Color("#77776E")
const WARN := Color("#B85C45")

signal finished(bought: Dictionary)          # {id: count}, empty if he left

var lang := "en"
var font: Font
var title := ""
var sub := ""                                # the kind of shop, its hours
var greet := ""                              # what the vendor said as he came up
var shelf: Array = []                        # the ids on sale (a plain counter)
var menu: Array = []                         # [{cat, items: [{id, price, left, note}]}]
var counts: Dictionary = {}
var money := 0
var msg := ""
var msg_bad := false
var state := "menu"                          # menu | confirm
var tab := 0
var _sel := 0
var _t := 0.0
var _thumbs := {}
var _rects := {}
var _hover := ""
var _prices := {}


func L(en: String, ta: String) -> String:
	return ta if lang == "ta" else en


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_ALL
	font = ThemeDB.fallback_font


## A plain counter: the ids, each at its GOODS price, never running out.
func open(shop_title: String, ids: Array, wallet: int) -> void:
	var items := []
	for id in ids:
		items.append({"id": str(id), "price": int(Goods.item(str(id)).get("price", 0)), "left": -1, "note": ""})
	open_shop({"title": shop_title, "menu": [{"cat": "", "items": items}], "wallet": wallet})
	shelf = ids


func open_shop(spec: Dictionary) -> void:
	title = str(spec.get("title", ""))
	sub = str(spec.get("sub", ""))
	greet = str(spec.get("greet", ""))
	menu = spec.get("menu", [])
	shelf = []
	_prices.clear()
	for c in menu:
		for it in c["items"]:
			_prices[str(it["id"])] = int(it["price"])
	counts = {}
	money = int(spec.get("wallet", 0))
	msg = ""
	state = "menu"
	tab = 0
	_sel = 0
	_t = 0.0
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	grab_focus()
	_make_thumbs()


func price_of(id: String) -> int:
	return int(_prices.get(id, Goods.item(id).get("price", 0)))


func _items() -> Array:
	return menu[tab]["items"] if tab < menu.size() else []


func _find(id: String) -> Dictionary:
	for c in menu:
		for it in c["items"]:
			if str(it["id"]) == id:
				return it
	return {}


func total() -> int:
	var n := 0
	for id in counts:
		n += price_of(id) * int(counts[id])
	return n


func _say(s: String, bad := true) -> void:
	msg = s
	msg_bad = bad


## One more (or fewer) of a thing in the basket: never past what the shop has left, never something not on sale now.
func change_id(id: String, by: int) -> void:
	var it := _find(id)
	if it.is_empty():
		return
	if by > 0 and str(it.get("note", "")) != "":
		_say(str(it["note"]))
		return
	if by > 0 and int(it.get("left", -1)) == 0:
		_say(L("Sold out today.", "இன்னைக்கு தீர்ந்துடுச்சு."))
		return
	var cap := 9 if int(it.get("left", -1)) < 0 else mini(9, int(it["left"]))
	if by > 0 and int(counts.get(id, 0)) >= cap:
		_say(L("That's all they have left today.", "இன்னைக்கு அவ்ளோதான் இருக்கு.") if cap < 9 else L("Nine at most.", "ஒன்பது வரைதான்."))
		return
	counts[id] = clampi(int(counts.get(id, 0)) + by, 0, cap)
	if int(counts[id]) == 0:
		counts.erase(id)
	msg = ""


func change(i: int, by: int) -> void:                # (a plain counter's row; kept for the old callers)
	var its := _items()
	if i >= 0 and i < its.size():
		change_id(str(its[i]["id"]), by)


func pay() -> void:
	if counts.is_empty():
		_say(L("Nothing in the basket yet.", "கூடையில இன்னும் எதுவும் இல்ல."))
		return
	if total() > money:
		_say(L("Not enough money: ₹%d short. Take something out." % (total() - money), "பணம் போதல: ₹%d குறையுது. ஏதாவது எடுத்துடுங்க." % (total() - money)))
		print("STORE not enough: total %d, wallet %d" % [total(), money])
		return
	state = "confirm"
	msg = ""


func confirm() -> void:
	if state != "confirm":
		return
	var out := counts.duplicate()
	_close()
	finished.emit(out)


func leave() -> void:
	if state == "confirm":
		state = "menu"
		return
	_close()
	finished.emit({})


func _close() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	state = "menu"


## Pictures of the food: each dish built from food_kit.gd on a teak table and rendered once.
func _make_thumbs() -> void:
	var all: Array = []
	for c in menu:
		all.append_array(c["items"])
	_thumbs_for(all)


var _drawing := false


## Pictures for these items ({id}), the ones not drawn yet (the bag asks for its own too).
func _thumbs_for(items: Array) -> void:
	var todo := []
	for it in items:
		var d := str(Goods.item(str(it["id"])).get("dish", ""))
		if d != "" and not _thumbs.has(d) and not d in todo:
			todo.append(d)
	if todo.is_empty() or _drawing:
		return
	_drawing = true
	var vp := SubViewport.new()
	vp.size = Vector2i(280, 180)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.36, 0.25, 0.17)
	env.ambient_light_color = Color(1.0, 0.95, 0.88)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-60), deg_to_rad(25), 0)
	sun.light_energy = 2.0
	sun.shadow_enabled = true
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 38.0
	vp.add_child(cam)
	for d in todo:
		var dish := Kit.build(d)
		vp.add_child(dish)
		var tall: bool = d in Kit.DRINKS or d in Kit.PACKETS     # (a bottle, a glass, a packet stands up: seen from lower)
		var small: bool = d in Kit.PAPER                      # (a puff, a samosa on its paper: closer)
		cam.position = Vector3(0, 0.22, 0.42) if tall else (Vector3(0, 0.2, 0.2) if small else Vector3(0, 0.33, 0.36))
		cam.look_at(Vector3(0, 0.09 if tall else 0.0, -0.025))
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		if not is_instance_valid(vp) or not is_inside_tree():
			_drawing = false
			return
		_thumbs[d] = ImageTexture.create_from_image(vp.get_texture().get_image())
		dish.queue_free()
		queue_redraw()
	vp.queue_free()
	_drawing = false


# ---- input ----

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var h := ""
		for key in _rects:
			if (_rects[key] as Rect2).has_point(e.position):
				h = key
		if h != _hover:
			_hover = h
			queue_redraw()
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		for key in _rects:
			if (_rects[key] as Rect2).has_point(e.position):
				press(str(key))
				break
	accept_event()


func press(key: String) -> void:
	if key.begins_with("tab:"):
		tab = int(key.get_slice(":", 1))
		_sel = 0
	elif key.begins_with("add:"):
		change_id(key.get_slice(":", 1), 1)
	elif key.begins_with("sub:"):
		change_id(key.get_slice(":", 1), -1)
	elif key.begins_with("card:"):
		_sel = int(key.get_slice(":", 1))
	match key:
		"pay":
			pay()
		"confirm":
			confirm()
		"back", "leave":
			leave()
	queue_redraw()


func _unhandled_key_input(e: InputEvent) -> void:
	if not visible or not e.pressed or e.echo or _t < 0.25:
		return
	var k := (e as InputEventKey).keycode
	var its := _items()
	match k:
		KEY_TAB:
			if menu.size() > 1:
				tab = (tab + 1) % menu.size()
				_sel = 0
		KEY_LEFT:
			if e.shift_pressed and _sel < its.size():
				change_id(str(its[_sel]["id"]), -1)
			elif menu.size() > 1:
				tab = posmod(tab - 1, menu.size())
				_sel = 0
		KEY_RIGHT:
			if e.shift_pressed and _sel < its.size():
				change_id(str(its[_sel]["id"]), 1)
			elif menu.size() > 1:
				tab = (tab + 1) % menu.size()
				_sel = 0
		KEY_UP:
			_sel = maxi(_sel - 1, 0)
		KEY_DOWN:
			_sel = mini(_sel + 1, maxi(its.size() - 1, 0))
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			if _sel < its.size():
				change_id(str(its[_sel]["id"]), 1)
		KEY_MINUS, KEY_KP_SUBTRACT:
			if _sel < its.size():
				change_id(str(its[_sel]["id"]), -1)
		KEY_ENTER, KEY_KP_ENTER:
			if state == "confirm":
				confirm()
			else:
				pay()
		KEY_ESCAPE:
			leave()
		_:
			return
	get_viewport().set_input_as_handled()
	queue_redraw()


func _process(dt: float) -> void:
	if visible:
		_t += dt
		queue_redraw()


# ---- drawing ----

func _box(r: Rect2, col: Color, radius: float, border := Color(0, 0, 0, 0), bw := 0.0, shadow := 0.0) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(radius))
	if bw > 0.0:
		sb.border_color = border
		sb.set_border_width_all(int(maxf(bw, 1.0)))
	if shadow > 0.0:
		sb.shadow_color = Color(0, 0, 0, 0.16)
		sb.shadow_size = int(shadow)
	draw_style_box(sb, r)


func _txt(at: Vector2, s: String, size: float, col: Color, weight := 400, w := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(Style.font(weight), at, s, align, w, int(size), col)


func _button(key: String, r: Rect2, label: String, primary: bool, k: float, enabled := true) -> void:
	var hov := _hover == key and enabled
	var col := (FOREST.lightened(0.08) if hov else FOREST) if primary else (Color(INK, 0.06) if hov else Color(0, 0, 0, 0))
	if not enabled:
		col = Color(SAGE, 0.5) if primary else Color(0, 0, 0, 0)
	_box(r, col, 10 * k, Color(INK, 0.25) if not primary else Color(0, 0, 0, 0), 0.0 if primary else maxf(k, 1.0))
	_txt(r.position + Vector2(0, r.size.y * 0.5 + 6.0 * k), label, 16 * k, (Color.WHITE if enabled else Color(1, 1, 1, 0.8)) if primary else INK,
		600, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	if enabled:
		_rects[key] = r


func _name(id: String) -> String:
	return Goods.name_of(id, lang)


## A thing without a food picture (a torch, ORS): a plain round badge with its first letter, in the kit's colours.
func _badge(r: Rect2, id: String, k: float) -> void:
	_box(r, Color(SAGE, 0.35), 10 * k)
	var c := r.get_center()
	draw_circle(c, minf(r.size.x, r.size.y) * 0.28, Color(FOREST, 0.85))
	_txt(Vector2(r.position.x, c.y + 12 * k), _name(id).left(1).to_upper(), 32 * k, Color.WHITE, 700, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)


func _draw() -> void:
	_rects.clear()
	var k := Style.s(self)
	var vs := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.45))
	var pw := minf(vs.x - 60 * k, 1400 * k)
	var ph := minf(vs.y - 60 * k, 840 * k)
	var p := Rect2((vs - Vector2(pw, ph)) * 0.5, Vector2(pw, ph))
	_box(p, IVORY, 18 * k, Color(0, 0, 0, 0), 0, 24 * k)
	var pad := 32 * k
	_txt(p.position + Vector2(pad, pad + 26 * k), title, 30 * k, INK, 700, pw * 0.6)
	if sub != "":
		_txt(p.position + Vector2(pad, pad + 52 * k), sub, 15 * k, INK2, 500, pw * 0.6)
	var wr := Rect2(Vector2(p.end.x - pad - 220 * k, p.position.y + pad + 2 * k), Vector2(220 * k, 44 * k))
	_box(wr, Color("#1d211f"), 22 * k, Color(GOLD, 0.6), maxf(k, 1.0))
	_txt(wr.position + Vector2(0, 29 * k), L("Wallet  ₹", "பர்ஸ்  ₹") + str(money), 17 * k, Color("#F4F0E6"), 600, wr.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	var top := p.position.y + pad + 70 * k
	if greet != "":                                       # the vendor's words, as a speech line
		var gr := Rect2(Vector2(p.position.x + pad, top), Vector2(pw * 0.6, 34 * k))
		_box(gr, Color(GOLD, 0.16), 17 * k)
		_txt(gr.position + Vector2(16 * k, 23 * k), "“" + greet + "”", 15 * k, INK, 500, gr.size.x - 32 * k)
		top += 46 * k
	if state == "confirm":
		_draw_confirm(p, k)
		return
	# tabs
	var x := p.position.x + pad
	if menu.size() > 1:
		for i in menu.size():
			var cat := str(menu[i]["cat"])
			var nm := Food.category(cat, lang) if cat != "other" else L("Other things", "மற்றவை")
			var tw := Style.width_of(nm, 15 * k, 600) + 34 * k
			var tr := Rect2(Vector2(x, top), Vector2(tw, 38 * k))
			var on := i == tab
			_box(tr, FOREST if on else (Color(INK, 0.07) if _hover == "tab:%d" % i else Color(0, 0, 0, 0)), 19 * k, Color(INK, 0.2), 0.0 if on else maxf(k, 1.0))
			_txt(tr.position + Vector2(0, 25 * k), nm, 15 * k, Color.WHITE if on else INK, 600, tw, HORIZONTAL_ALIGNMENT_CENTER)
			_rects["tab:%d" % i] = tr
			x += tw + 10 * k
		top += 54 * k
	# the cards
	var sum_w := 360 * k
	var area := Rect2(Vector2(p.position.x + pad, top), Vector2(pw - pad * 3 - sum_w, p.end.y - top - pad - 30 * k))
	var cols := maxi(int(area.size.x / (230 * k)), 1)
	var cw := (area.size.x - (cols - 1) * 14 * k) / cols
	var ch := 236 * k
	var its := _items()
	for i in its.size():
		var it: Dictionary = its[i]
		var id := str(it["id"])
		var cx := area.position.x + (i % cols) * (cw + 14 * k)
		var cy := area.position.y + (i / cols) * (ch + 14 * k)
		if cy + ch > area.end.y + 1:
			break
		var cr := Rect2(Vector2(cx, cy), Vector2(cw, ch))
		var off := str(it.get("note", "")) != ""
		var sold := int(it.get("left", -1)) == 0
		_box(cr, CARD if not (off or sold) else Color(CARD, 0.6), 12 * k, FOREST if i == _sel else Color(INK, 0.12), (2.0 if i == _sel else 1.0) * k)
		_rects["card:%d" % i] = cr
		var ir := Rect2(cr.position + Vector2(10 * k, 10 * k), Vector2(cw - 20 * k, 112 * k))
		var dish := str(Goods.item(id).get("dish", ""))
		if _thumbs.has(dish):
			draw_texture_rect(_thumbs[dish], ir, false, Color(1, 1, 1, 0.45) if (off or sold) else Color.WHITE)
		else:
			_badge(ir, id, k)
		_txt(cr.position + Vector2(12 * k, 146 * k), _name(id), 15 * k, INK if not (off or sold) else INK2, 600, cw - 24 * k)
		var desc = Food.dish(dish).get("desc", {}) if dish != "" else {}
		if desc is Dictionary:
			_txt(cr.position + Vector2(12 * k, 166 * k), str(desc.get(lang, desc.get("en", ""))), 12 * k, INK2, 400, cw - 24 * k)
		_txt(cr.position + Vector2(12 * k, 196 * k), "₹%d" % int(it["price"]), 18 * k, FOREST, 700)
		var left := int(it.get("left", -1))
		if sold:
			_txt(cr.position + Vector2(12 * k, 220 * k), L("Sold out today", "இன்னைக்கு தீர்ந்துடுச்சு"), 12 * k, WARN, 600)
		elif off:
			_txt(cr.position + Vector2(12 * k, 220 * k), str(it["note"]), 12 * k, WARN, 600, cw - 24 * k)
		elif left > 0 and left <= 5:
			_txt(cr.position + Vector2(12 * k, 220 * k), L("Only %d left", "%d தான் இருக்கு") % left, 12 * k, GOLD.darkened(0.25), 600)
		var n := int(counts.get(id, 0))
		var by := cr.position.y + 176 * k
		if not (off or sold):
			if n == 0:
				_button("add:" + id, Rect2(Vector2(cr.end.x - 92 * k, by), Vector2(80 * k, 32 * k)), L("Add", "சேர்"), true, k)
			else:
				_button("sub:" + id, Rect2(Vector2(cr.end.x - 112 * k, by), Vector2(32 * k, 32 * k)), "−", false, k)
				_txt(Vector2(cr.end.x - 80 * k, by + 23 * k), str(n), 17 * k, INK, 700, 32 * k, HORIZONTAL_ALIGNMENT_CENTER)
				_button("add:" + id, Rect2(Vector2(cr.end.x - 46 * k, by), Vector2(32 * k, 32 * k)), "+", true, k)
	# the basket
	var sr := Rect2(Vector2(p.end.x - pad - sum_w, top), Vector2(sum_w, p.end.y - top - pad - 30 * k))
	_box(sr, CARD, 14 * k, Color(INK, 0.12), maxf(k, 1.0))
	_txt(sr.position + Vector2(20 * k, 34 * k), L("Your basket", "உங்க கூடை"), 19 * k, INK, 700)
	var y := sr.position.y + 66 * k
	if counts.is_empty():
		_txt(Vector2(sr.position.x + 20 * k, y), L("Nothing yet. Add something from the shelf.", "இன்னும் எதுவும் இல்ல."), 14 * k, INK2, 400, sum_w - 40 * k)
	for id in counts:
		_txt(Vector2(sr.position.x + 20 * k, y), "%d × %s" % [int(counts[id]), _name(id)], 14 * k, INK, 500, sum_w - 130 * k)
		_txt(Vector2(sr.end.x - 110 * k, y), "₹%d" % (price_of(id) * int(counts[id])), 14 * k, INK, 600, 90 * k, HORIZONTAL_ALIGNMENT_RIGHT)
		y += 26 * k
	var tot := total()
	var ty := sr.end.y - 132 * k
	draw_line(Vector2(sr.position.x + 20 * k, ty), Vector2(sr.end.x - 20 * k, ty), Color(INK, 0.12), maxf(k, 1.0))
	_txt(Vector2(sr.position.x + 20 * k, ty + 32 * k), L("Total", "மொத்தம்"), 18 * k, INK, 700)
	_txt(Vector2(sr.end.x - 150 * k, ty + 32 * k), "₹%d" % tot, 20 * k, WARN if tot > money else INK, 700, 130 * k, HORIZONTAL_ALIGNMENT_RIGHT)
	_txt(Vector2(sr.position.x + 20 * k, ty + 54 * k), L("Left in wallet after: ₹%d", "மீதி: ₹%d") % maxi(money - tot, 0) if tot <= money else L("₹%d short", "₹%d குறையுது") % (tot - money), 13 * k, INK2 if tot <= money else WARN, 500)
	_button("pay", Rect2(Vector2(sr.position.x + 20 * k, sr.end.y - 60 * k), Vector2(sum_w * 0.55, 42 * k)), L("Pay", "கட்டு"), true, k, not counts.is_empty())
	_button("leave", Rect2(Vector2(sr.position.x + 30 * k + sum_w * 0.55, sr.end.y - 60 * k), Vector2(sum_w * 0.45 - 50 * k, 42 * k)), L("Leave", "வெளியே"), false, k)
	if msg != "":
		_txt(Vector2(p.position.x + pad, p.end.y - pad + 2 * k), msg, 15 * k, WARN if msg_bad else FOREST, 600, pw - pad * 2)
	else:
		_txt(Vector2(p.position.x + pad, p.end.y - pad + 2 * k), L("Tab: category · ↑↓ choose · + − how many · Enter pay · Esc leave", "Tab: வகை · ↑↓ தேர்வு · + − எத்தனை · Enter கட்டு · Esc வெளியே"), 13 * k, INK2, 400, pw - pad * 2)


func _draw_confirm(p: Rect2, k: float) -> void:
	var w := 520 * k
	var lines := counts.size()
	var h := 210 * k + lines * 28 * k
	var r := Rect2(p.get_center() - Vector2(w, h) * 0.5, Vector2(w, h))
	_box(r, CARD, 16 * k, Color(INK, 0.12), maxf(k, 1.0), 16 * k)
	_txt(r.position + Vector2(28 * k, 44 * k), L("Pay ₹%d?" % total(), "₹%d கட்டலாமா?" % total()), 24 * k, INK, 700)
	var y := r.position.y + 82 * k
	for id in counts:
		_txt(Vector2(r.position.x + 28 * k, y), "%d × %s" % [int(counts[id]), _name(id)], 15 * k, INK, 500, w - 160 * k)
		_txt(Vector2(r.end.x - 130 * k, y), "₹%d" % (price_of(id) * int(counts[id])), 15 * k, INK, 600, 100 * k, HORIZONTAL_ALIGNMENT_RIGHT)
		y += 28 * k
	_txt(Vector2(r.position.x + 28 * k, y + 8 * k), L("Wallet ₹%d → ₹%d", "பர்ஸ் ₹%d → ₹%d") % [money, money - total()], 14 * k, INK2, 500)
	_button("confirm", Rect2(Vector2(r.position.x + 28 * k, r.end.y - 66 * k), Vector2(w * 0.5 - 40 * k, 44 * k)), L("Pay and take it", "கட்டி வாங்கு"), true, k)
	_button("back", Rect2(Vector2(r.position.x + w * 0.5 + 12 * k, r.end.y - 66 * k), Vector2(w * 0.5 - 40 * k, 44 * k)), L("Back", "பின்னால"), false, k)
