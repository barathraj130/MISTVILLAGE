extends Control
## Karthik's bag (B): what he has bought and carries (goods.gd), each with how many (a kit or a strip: the uses left),
## a picture of the food (the shop counter's, store.gd). ↑↓ choose; Enter: eat or drink it (food_shops.gd: he sits at
## the nearest table and eats it there, his own way for each thing) or use it (first aid heals what hurts: life.gd);
## Space: put it on the tray too (a puff and a tea, eaten together: up to two foods and a drink); D twice: throw one
## away (food, drink, first aid; never the safety things by accident: they're kept); B or Esc close.
## The safety things are for carrying (the torch: T at night; the whistle and spray do their part on their own).

const Goods := preload("res://scripts/city/goods.gd")
const Style := preload("res://scripts/ui/hud_style.gd")
const IVORY := Color("#F4F0E6")
const CARD := Color("#FFFDF7")
const FOREST := Color("#174B35")
const GOLD := Color("#C69A45")
const INK := Color("#252923")
const INK2 := Color("#77776E")
const WARN := Color("#B85C45")

var city                                     # city_test.gd: life, fines, hud, story, store, food_shops
var lang := "en"
var font: Font
var _sel := 0
var _t := 0.0
var msg := ""
var tray: Array = []                         # ids chosen to eat together
var _discard := ""                           # the id D was pressed on (D again within 2 s throws one away)
var _discard_t := 0.0


func L(en: String, ta: String) -> String:
	return ta if lang == "ta" else en


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = ThemeDB.fallback_font


func _items() -> Array:
	var b: Dictionary = Goods.bag(city.fines._save_data)
	var out: Array = b.keys().filter(func(id): return not Goods.item(str(id)).is_empty())
	out.sort_custom(func(a, c): return _order(str(a)) < _order(str(c)))
	return out


func _order(id: String) -> String:                 # food, then drink, then the rest; by name within
	var k := str(Goods.item(id).get("kind", ""))
	return "%d%s" % [{"food": 0, "drink": 1, "aid": 2}.get(k, 3), Goods.name_of(id, "en")]


func toggle() -> void:
	visible = not visible
	_sel = 0
	_t = 0.0
	msg = ""
	tray.clear()
	_discard = ""
	lang = city.story.lang if city.story else "en"
	var st = city.get("store")                      # (the city's counter; the hill drive's bag has none)
	if visible and st:                              # (pictures of what's in it: drawn by the counter's kit)
		var want: Array = []
		for id in _items():
			want.append({"id": str(id), "price": 0, "left": -1, "note": ""})
		st.call("_thumbs_for", want)


## Use one (by id): food and drink go to a table (food_shops.gd); first aid now; the safety things stay in the bag.
func use(id: String) -> String:
	var g: Dictionary = Goods.item(id)
	var life = city.life
	match str(g.get("kind", "")):
		"food", "drink":
			if life and life.energy > 92.0 and float(g.get("energy", 0.0)) > 8.0 and str(g["kind"]) == "food":
				return L("(Not hungry now.)", "(இப்போ பசிக்கல.)")
			var fs = city.get("food_shops")
			if fs and str(g.get("dish", "")) != "":
				var ids: Array = tray.duplicate()
				if not id in ids:
					ids.push_front(id)
				var why: String = fs.eat(ids)
				if why == "":
					tray.clear()
					visible = false
					print("BAG eat %s" % str(ids))
					return ""
				return why
		"aid":
			if life and life.hurt < 3.0:
				return L("(Nothing hurts. Keep it for later.)", "(எதுவும் வலிக்கல. அப்புறத்துக்கு வச்சுக்கலாம்.)")
		"safety":
			return L("(In the bag, for when it's needed.)", "(பையில இருக்கு, தேவைப்படும்போது.)")
	Goods.take(city.fines._save_data, id)
	if life:
		life.energy = clampf(life.energy + float(g.get("energy", 0.0)), 0.0, 100.0)
		life.hurt = clampf(life.hurt + float(g.get("hurt", 0.0)), 0.0, 100.0)
		life.add_stress(float(g.get("stress", 0.0)))
		life.save()
	city.fines.save()
	print("BAG used %s: energy %.0f hurt %.0f" % [id, life.energy if life else 0.0, life.hurt if life else 0.0])
	return L("Used: %s" % Goods.name_of(id, "en"), "பயன்படுத்தியாச்சு: %s" % Goods.name_of(id, "ta"))


## Put on the tray (or off it): what's eaten together at one table (two foods and a drink at most).
func toggle_tray(id: String) -> void:
	var g := Goods.item(id)
	if not str(g.get("kind", "")) in ["food", "drink"]:
		msg = L("(Only food and drink go on the tray.)", "(சாப்பாடும் பானமும் மட்டும்.)")
		return
	if id in tray:
		tray.erase(id)
		return
	var foods := tray.filter(func(t): return str(Goods.item(str(t)).get("kind", "")) == "food").size()
	var drinks := tray.size() - foods
	if (str(g["kind"]) == "food" and foods >= 2) or (str(g["kind"]) == "drink" and drinks >= 1):
		msg = L("(Two foods and a drink at a time.)", "(ஒரு தடவைக்கு ரெண்டு சாப்பாடு, ஒரு பானம்.)")
		return
	tray.append(id)
	msg = ""


func discard(id: String) -> String:
	var g := Goods.item(id)
	if str(g.get("kind", "")) == "safety":
		return L("(Better kept.)", "(வச்சுக்கறது நல்லது.)")
	if _discard != id or _discard_t <= 0.0:
		_discard = id
		_discard_t = 2.0
		return L("D again to throw away one %s." % Goods.name_of(id, "en"), "இன்னொரு தடவை D: ஒரு %s தூக்கிப் போடு." % Goods.name_of(id, "ta"))
	_discard = ""
	Goods.take(city.fines._save_data, id)
	tray.erase(id)
	city.fines.save()
	print("BAG threw away one %s" % id)
	return L("Thrown away: one %s." % Goods.name_of(id, "en"), "தூக்கிப் போட்டாச்சு: ஒரு %s." % Goods.name_of(id, "ta"))


func _unhandled_key_input(e: InputEvent) -> void:
	if not visible or not e.pressed or e.echo or _t < 0.2:
		return
	var items := _items()
	match (e as InputEventKey).keycode:
		KEY_UP:
			_sel = maxi(_sel - 1, 0)
		KEY_DOWN:
			_sel = mini(_sel + 1, maxi(items.size() - 1, 0))
		KEY_ENTER, KEY_KP_ENTER:
			if _sel < items.size():
				msg = use(str(items[_sel]))
				_sel = mini(_sel, maxi(_items().size() - 1, 0))
		KEY_SPACE:
			if _sel < items.size():
				toggle_tray(str(items[_sel]))
		KEY_D:
			if _sel < items.size():
				msg = discard(str(items[_sel]))
				_sel = mini(_sel, maxi(_items().size() - 1, 0))
		KEY_ESCAPE:
			visible = false
		_:
			return
	get_viewport().set_input_as_handled()


func _process(dt: float) -> void:
	if not visible:
		return
	_t += dt
	_discard_t -= dt
	queue_redraw()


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


func _draw() -> void:
	var k := Style.s(self)
	var vs := get_viewport_rect().size
	var items := _items()
	var row := 64 * k
	var w := 520 * k
	var h := 150 * k + maxf(items.size(), 1) * row
	h = minf(h, vs.y - 60 * k)
	var box := Rect2(Vector2(vs.x - w - 36 * k, (vs.y - h) * 0.5), Vector2(w, h))
	_box(box, IVORY, 16 * k, Color(0, 0, 0, 0), 0, 20 * k)
	_txt(box.position + Vector2(24 * k, 40 * k), L("Bag", "பை"), 24 * k, INK, 700)
	var money := int(city.fines.sim.money) if city and city.fines else 0
	_txt(box.position + Vector2(w - 200 * k, 40 * k), L("Wallet ₹%d", "பர்ஸ் ₹%d") % money, 15 * k, INK2, 600, 176 * k, HORIZONTAL_ALIGNMENT_RIGHT)
	if items.is_empty():
		_txt(box.position + Vector2(24 * k, 84 * k), L("Empty. Stalls and shops sell snacks, tea, water, first aid.", "காலி. கடைகள்ல சாப்பாடு, டீ, தண்ணீர், முதலுதவி எல்லாம் கிடைக்கும்."), 15 * k, INK2, 400, w - 48 * k)
	var st2 = city.get("store")
	var thumbs: Dictionary = st2.get("_thumbs") if st2 else {}
	var shown := int((h - 150 * k) / row)
	var first := clampi(_sel - shown + 1, 0, maxi(items.size() - shown, 0))
	for j in mini(shown, items.size() - first):
		var i := first + j
		var id := str(items[i])
		var g := Goods.item(id)
		var r := Rect2(Vector2(box.position.x + 14 * k, box.position.y + 62 * k + j * row), Vector2(w - 28 * k, row - 8 * k))
		_box(r, CARD, 10 * k, FOREST if i == _sel else Color(INK, 0.1), (2.0 if i == _sel else 1.0) * k)
		var ir := Rect2(r.position + Vector2(6 * k, 6 * k), Vector2(70 * k, r.size.y - 12 * k))
		var dish := str(g.get("dish", ""))
		if thumbs.has(dish):
			draw_texture_rect(thumbs[dish], ir, false)
		else:
			_box(ir, Color(FOREST, 0.15), 6 * k)
			_txt(Vector2(ir.position.x, ir.get_center().y + 8 * k), Goods.name_of(id, lang).left(1).to_upper(), 22 * k, FOREST, 700, ir.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		_txt(r.position + Vector2(90 * k, 24 * k), Goods.name_of(id, lang), 15 * k, INK, 600, w - 250 * k)
		var kind := str(g.get("kind", ""))
		var tag: String = {"food": L("Food", "சாப்பாடு"), "drink": L("Drink", "பானம்"), "aid": L("First aid", "முதலுதவி"), "safety": L("Safety", "பாதுகாப்பு")}.get(kind, "")
		_txt(r.position + Vector2(90 * k, 44 * k), tag + ("  ·  " + L("on the tray", "தட்டில") if id in tray else ""), 12 * k, GOLD.darkened(0.2) if id in tray else INK2, 500)
		var n := int(Goods.bag(city.fines._save_data)[id])
		var kit := int(g.get("uses", 1)) > 1
		_txt(Vector2(r.end.x - 110 * k, r.position.y + 34 * k), (L("%d left", "%d மீதி") % n) if kit else "× %d" % n, 17 * k, INK, 700, 96 * k, HORIZONTAL_ALIGNMENT_RIGHT)
	var hint := L("↑↓ · Enter: eat / drink / use · Space: with it · D: throw away · B: close", "↑↓ · Enter: சாப்பிடு · Space: கூட · D: தூக்கிப் போடு · B: மூடு")
	_txt(Vector2(box.position.x + 24 * k, box.end.y - 50 * k), msg if msg != "" else hint, 13 * k, (WARN if msg.begins_with("(") or msg.begins_with("Find") or msg.begins_with("உட்கார") else FOREST) if msg != "" else INK2, 500, w - 48 * k)
	if not tray.is_empty():
		var names: Array = tray.map(func(t): return Goods.name_of(str(t), lang))
		_txt(Vector2(box.position.x + 24 * k, box.end.y - 26 * k), L("Tray: ", "தட்டு: ") + ", ".join(names), 13 * k, GOLD.darkened(0.25), 600, w - 48 * k)
