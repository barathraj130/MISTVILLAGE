extends RefCounted
## Papers as they are in Tamil Nadu (the user, 2026-12-15: "make it look like real"): every document the player
## holds is drawn here, from its story item ({"id", "kind", "title", "from", "body", "stamp", "ink"}), as the real
## thing would be: off-white paper with its grain, a little foxing and darker edges, the creases it was folded on, a
## dog-eared corner; a letterhead or the state's crest (a plain, generic crest: never a real department's emblem);
## the form's number and its headings in Tamil and English; the typed lines (a little uneven, as a ribbon or a
## dot-matrix prints) and the handwritten ones (in pen, slanted, not quite on the line); a signature (the same man
## signs the same way every time: it's seeded by his name); a rubber stamp in violet ink, its words round its rim.
## What matters to the story stays the biggest and darkest thing on the sheet: the rest is small grey print.
##   draw(c, r, item, lang)   the whole sheet, in r (the caller's rect; its width sets the scale)
##   has(item), base_size(item)   whether there's a template for it, and the shape of its sheet
##   template(item)   which: warrant, fir, patta, pm, jobcard, advocate, handnote, chats, ledger, lender, jail,
##                    cheque, scrap (a note on a scrap of paper), official (any other paper)
## Drawn, not textured (nothing to download): the only images are two tiny ones made once in code (the paper's
## blotches, and the grain hud's kit already has). base_xf: a caller drawing under its own transform (the wall's
## lean) sets it, so the stamp's turned words build on it.

const Hud := preload("res://scripts/ui/hud_style.gd")
const Kit := preload("res://scripts/ui/ui_kit.gd")

const PAPER := Color(0.955, 0.94, 0.895)          # an office sheet, a little aged
const PAPER_WHITE := Color(0.975, 0.97, 0.955)    # a printout
const PAPER_CARBON := Color(0.93, 0.92, 0.82)     # a carbon copy's thin yellow
const PAPER_PINK := Color(0.96, 0.9, 0.88)
const PRINT := Color(0.16, 0.16, 0.19)            # printed words
const FINE := Color(0.38, 0.37, 0.36)             # small print
const RULE := Color(0.3, 0.29, 0.28, 0.75)
const TYPE := Color(0.08, 0.08, 0.11)             # typed fill-ins
const PEN := Color(0.1, 0.17, 0.52)               # a blue ballpoint
const PEN_BLACK := Color(0.1, 0.1, 0.13)
const CARBON := Color(0.2, 0.24, 0.55, 0.85)      # writing come through the carbon
const PENCIL := Color(0.33, 0.33, 0.36, 0.8)
const VIOLET := Color(0.4, 0.19, 0.6)             # a government office's stamp pad
const RED := Color(0.66, 0.1, 0.1)
const MAROON := Color(0.45, 0.08, 0.1)
const NAVY := Color(0.1, 0.16, 0.36)

const TEMPLATES := {"warrant": "warrant", "fir": "fir", "e16_patta": "patta", "pm_fake": "pm", "e11_jobcard": "jobcard",
	"jobcard_senthil": "jobcard", "sundaram_letter": "advocate", "e09_note": "handnote", "e12_chats": "chats",
	"e15_ledger": "ledger", "e15_ledger_book": "ledger", "torn_letter": "lender", "property_slip": "jail",
	"selvi_note": "scrap", "pandi_msgs": "scrap"}

static var base_xf := Transform2D.IDENTITY
static var _blotch: ImageTexture
static var _hand_fonts := {}
static var _lay := {}


static func template(it: Dictionary) -> String:
	var id := str(it.get("id", ""))
	if TEMPLATES.has(id):
		return str(TEMPLATES[id])
	var kind := str(it.get("kind", ""))
	if kind == "cheque":
		return "cheque"
	if kind == "paper":
		return "official"
	return ""


static func has(it: Dictionary) -> bool:
	return template(it) != ""


## The sheet's shape (at 1080 lines): a cheque is long, a scrap is small, the jail's slip is half a page.
static func base_size(it: Dictionary) -> Vector2:
	match template(it):
		"cheque":
			return Vector2(820, 370)
		"scrap":
			return Vector2(400, 330)
		"jail":
			return Vector2(560, 640)
		"":
			return Vector2.ZERO
	return Vector2(560, 760)


static func t_(d, lang: String) -> String:
	if d is Dictionary:
		return str(d.get(lang, d.get("en", "")))
	return str(d) if d != null else ""


static func draw(c: CanvasItem, r: Rect2, it: Dictionary, lang: String) -> void:
	var tp := template(it)
	var s := r.size.x / base_size(it).x
	match tp:
		"warrant":
			_warrant(c, r, s, it, lang)
		"fir":
			_fir(c, r, s, it, lang)
		"patta":
			_patta(c, r, s, it, lang)
		"pm":
			_pm(c, r, s, it, lang)
		"jobcard":
			_jobcard(c, r, s, it, lang)
		"advocate":
			_advocate(c, r, s, it, lang)
		"handnote":
			_handnote(c, r, s, it, lang)
		"chats":
			_chats(c, r, s, it, lang)
		"ledger":
			_ledger(c, r, s, it, lang)
		"lender":
			_lender(c, r, s, it, lang, true)
		"jail":
			_jail(c, r, s, it, lang)
		"cheque":
			_cheque(c, r, s, it, lang)
		"scrap":
			_scrap(c, r, s, it, lang)
		_:
			_official(c, r, s, it, lang)


# ==== the paper itself ====

## The sheet: shadow, colour, grain, blotches and darker edges, the creases (fractions of its height / width), a
## dog-eared corner.
static func sheet(c: CanvasItem, r: Rect2, s: float, col: Color, h_folds: Array = [], v_folds: Array = [], wear := 1.0,
		dog_ear := true) -> void:
	Kit.paper(c, r, s, col)
	c.draw_texture_rect(_blotch_tex(), r, false, Color(1, 1, 1, 0.55 * wear))
	for f in h_folds:
		_crease(c, Vector2(r.position.x, r.position.y + r.size.y * float(f)), Vector2(r.end.x, r.position.y + r.size.y * float(f)), s)
	for f in v_folds:
		_crease(c, Vector2(r.position.x + r.size.x * float(f), r.position.y), Vector2(r.position.x + r.size.x * float(f), r.end.y), s)
	if dog_ear:                                            # the bottom-right corner, turned and pressed back
		var e := 22.0 * s
		var a := Vector2(r.end.x - e, r.end.y)
		var b := Vector2(r.end.x, r.end.y - e)
		c.draw_colored_polygon(PackedVector2Array([a, b, r.end]), Color(0.32, 0.3, 0.27, 0.55))
		c.draw_colored_polygon(PackedVector2Array([a, b, Vector2(r.end.x - e * 0.9, r.end.y - e * 0.9)]), col.darkened(0.08))
		c.draw_line(a, b, Color(0, 0, 0, 0.18), maxf(1.0, s))


## A fold pressed flat again: a soft shadow on one side, a lit edge on the other, the line itself.
static func _crease(c: CanvasItem, a: Vector2, b: Vector2, s: float) -> void:
	var n := (b - a).orthogonal().normalized()
	var w := 16.0 * s
	var dark := Color(0.25, 0.2, 0.12, 0.09)
	var none := Color(0.25, 0.2, 0.12, 0.0)
	c.draw_polygon(PackedVector2Array([a - n * w, b - n * w, b, a]), PackedColorArray([none, none, dark, dark]))
	c.draw_polygon(PackedVector2Array([a, b, b + n * w * 0.6, a + n * w * 0.6]),
		PackedColorArray([Color(1, 1, 1, 0.22), Color(1, 1, 1, 0.22), Color(1, 1, 1, 0), Color(1, 1, 1, 0)]))
	c.draw_line(a, b, Color(0.3, 0.25, 0.18, 0.16), maxf(1.0, 1.2 * s))


## Soft blotches and darker edges, made once (96 × 128, stretched: the stretch is what makes them soft).
static func _blotch_tex() -> ImageTexture:
	if _blotch:
		return _blotch
	var w := 96
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 412
	noise.frequency = 0.045
	noise.fractal_octaves = 3
	var rng := RandomNumberGenerator.new()
	rng.seed = 26
	var spots: Array = []
	for i in 7:
		spots.append([Vector2(rng.randf() * w, rng.randf() * h), rng.randf_range(1.0, 3.5)])
	for y in h:
		for x in w:
			var v := noise.get_noise_2d(x, y) * 0.5 + 0.5
			var edge := minf(minf(x, w - 1 - x) / float(w), minf(y, h - 1 - y) / float(h))
			var a := clampf((v - 0.45) * 0.35, 0.0, 0.12) + clampf(0.06 - edge, 0.0, 0.06) * 2.2
			for sp in spots:
				var d := Vector2(x, y).distance_to(sp[0])
				if d < float(sp[1]):
					a += 0.12 * (1.0 - d / float(sp[1]))
			img.set_pixel(x, y, Color(0.5, 0.38, 0.2, clampf(a, 0.0, 0.4)))
	_blotch = ImageTexture.create_from_image(img)
	return _blotch


# ==== type, and handwriting ====

static func font(weight := 400) -> Font:
	return Hud.font(weight)


## A hand: the same type, slanted and a little narrow, its Tamil too.
static func hand_font(slant := 0.2) -> Font:
	var key := int(slant * 100.0)
	if _hand_fonts.has(key):
		return _hand_fonts[key]
	var inter: FontFile = load("res://assets/fonts/Inter.ttf")
	var tamil: FontFile = load("res://assets/fonts/NotoSansTamil.ttf")
	if inter == null:
		return ThemeDB.fallback_font
	var tx := Transform2D(Vector2(1.0, 0.0), Vector2(slant, 1.0), Vector2.ZERO)
	var wght := TextServerManager.get_primary_interface().name_to_tag("wght")
	var ta := FontVariation.new()
	ta.base_font = tamil
	ta.variation_opentype = {wght: 450}
	ta.variation_transform = tx
	var f := FontVariation.new()
	f.base_font = inter
	f.variation_opentype = {wght: 430}
	f.variation_transform = tx
	f.fallbacks = [ta]
	_hand_fonts[key] = f
	return f


## One line of print.
static func text(c: CanvasItem, at: Vector2, t: String, size: float, col: Color, weight := 400,
		align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	c.draw_string(font(weight), at, t, align, width, maxi(int(size), 6), col)


## One handwritten line: each word a touch off the line, the line drifting up as the hand moves right.
static func hand(c: CanvasItem, at: Vector2, t: String, size: float, col: Color, seed := 0, width := -1.0) -> float:
	return flow(c, at, t, size, col, width if width > 0.0 else 4000.0, size * 1.45, "hand", seed)


static func width_of(t: String, size: float, weight := 400) -> float:
	return font(weight).get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(int(size), 6)).x


static func _hash(t: String) -> int:
	return absi(t.hash())


## Words laid out in lines (cached): [[word, x], ...] per line; an empty line between paragraphs.
static func _layout(f: Font, t: String, size: int, width: float) -> Array:
	var key := "%d|%d|%d|%s" % [f.get_instance_id(), size, int(width), t]
	if _lay.has(key):
		return _lay[key]
	if _lay.size() > 400:
		_lay.clear()
	var out: Array = []
	var sp := f.get_string_size(" ", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	for para in t.split("\n"):
		if para.strip_edges() == "":
			out.append([])
			continue
		var line: Array = []
		var lead := minf((para.length() - para.lstrip(" ").length()) * sp, width * 0.5)
		var x := lead
		for w in para.strip_edges().split(" ", false):
			var ww := f.get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			if x + ww > width and not line.is_empty():
				out.append(line)
				line = []
				x = 0.0
			line.append([w, x])
			x += ww + sp
		out.append(line)
	_lay[key] = out
	return out


## Text in a column: "type" (each word a shade lighter or darker, as a ribbon prints), "hand" (slanted, each word
## off the line, the line climbing), "crooked" (type set crooked, each line at its own small angle). Returns the y
## below the last line.
static func flow(c: CanvasItem, at: Vector2, t: String, size: float, col: Color, width: float, line_h: float,
		mode := "type", seed := 0, weight := 400) -> float:
	var f: Font = hand_font() if mode == "hand" else font(weight)
	var isz := maxi(int(size), 6)
	var y := at.y
	var li := 0
	for line in _layout(f, t, isz, width):
		if (line as Array).is_empty():
			y += line_h * 0.55
			continue
		var ang := 0.0
		if mode == "crooked":
			ang = (float((seed + li * 37) % 7) - 3.0) * 0.011
		if ang != 0.0:
			c.draw_set_transform_matrix(base_xf * Transform2D(ang, Vector2(at.x, y)))
		var wi := 0
		for wd in line:
			var h := (seed + li * 131 + wi * 17) % 97
			var p := Vector2(at.x + float(wd[1]), y) if ang == 0.0 else Vector2(float(wd[1]), 0.0)
			var cc := col
			if mode == "hand":
				p.y += (float(h % 9) - 4.0) * size * 0.018 - float(wd[1]) * 0.012
				cc.a *= 0.86 + float(h % 5) * 0.035
			else:
				cc.a *= 0.9 + float(h % 5) * 0.025
			c.draw_string(f, p, str(wd[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, isz, cc)
			wi += 1
		if ang != 0.0:
			c.draw_set_transform_matrix(base_xf)
		y += line_h
		li += 1
	return y


## How tall `flow` would make it.
static func flow_height(t: String, size: float, width: float, line_h: float, mode := "type", weight := 400) -> float:
	var f: Font = hand_font() if mode == "hand" else font(weight)
	var h := 0.0
	for line in _layout(f, t, maxi(int(size), 6), width):
		h += line_h * 0.55 if (line as Array).is_empty() else line_h
	return h


## The largest size (down from `size`) at which it fits `height`: flow drawn there. Returns the y below it.
static func flow_fit(c: CanvasItem, at: Vector2, t: String, size: float, col: Color, width: float, height: float,
		mode := "type", seed := 0, lead := 1.45) -> float:
	var sz := size
	while sz > size * 0.6 and flow_height(t, sz, width, sz * lead, mode) > height:
		sz *= 0.94
	return flow(c, at, t, sz, col, width, sz * lead, mode, seed)


# ==== marks: signatures, stamps, the crest, rules ====

## A signature: a capital (a loop, a peak, or an S), a run of strokes along the line, some turning back on
## themselves, a tail, sometimes a stroke back under it all. Made from the name (the same man signs alike everywhere,
## and no two men alike), smoothed through its points; cached, one unit wide.
static var _sigs := {}


static func signature(c: CanvasItem, at: Vector2, w: float, name: String, col := PEN, s := 1.0) -> void:
	if not _sigs.has(name):
		_sigs[name] = _sig_points(name)
	var unit: PackedVector2Array = _sigs[name]
	var pts := PackedVector2Array()
	pts.resize(unit.size())
	for i in unit.size():
		pts[i] = at + unit[i] * w
	c.draw_polyline(pts, col, maxf(1.2, 1.6 * s), true)


static func _sig_points(name: String) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = _hash(name)
	var h := rng.randf_range(0.16, 0.24)                  # (of the width: the line's height)
	var slant := rng.randf_range(0.05, 0.35)
	var ctrl: Array = [Vector2(0.0, 0.02)]
	match rng.randi_range(0, 2):                           # the capital
		0:                                                 # a tall loop
			ctrl.append_array([Vector2(0.06, -h * 1.3), Vector2(0.01, -h * 1.1), Vector2(0.04, 0.03), Vector2(0.1, -h * 0.5)])
		1:                                                 # a peak and down again
			ctrl.append_array([Vector2(0.05, -h * 1.4), Vector2(0.09, 0.02), Vector2(0.12, -h * 0.7)])
		_:                                                 # an S
			ctrl.append_array([Vector2(0.09, -h * 1.2), Vector2(0.02, -h * 0.9), Vector2(0.1, -h * 0.3), Vector2(0.03, 0.04), Vector2(0.12, -h * 0.4)])
	var x: float = (ctrl[ctrl.size() - 1] as Vector2).x
	var n := rng.randi_range(5, 10)
	var step := (0.78 - x) / n
	for i in n:                                            # the run
		var up := i % 2 == 0
		var back := rng.randf() < 0.25
		x += step * (rng.randf_range(0.6, 1.4) if not back else -0.4)
		var y := -h * rng.randf_range(0.25, 0.75) if up else rng.randf_range(-0.04, 0.03)
		if rng.randf() < 0.15:
			y = -h * rng.randf_range(0.9, 1.2)                 # (a tall letter in the middle)
		ctrl.append(Vector2(x, y))
	ctrl.append(Vector2(x + rng.randf_range(0.06, 0.14), -h * rng.randf_range(-0.2, 0.5)))
	if rng.randf() < 0.6:                                  # a stroke back under it all
		ctrl.append(Vector2(x + 0.05, h * 0.25))
		ctrl.append(Vector2(rng.randf_range(0.1, 0.4), h * rng.randf_range(0.25, 0.4)))
	var out := PackedVector2Array()
	for i in ctrl.size() - 1:                              # Catmull-Rom through the points
		var p0: Vector2 = ctrl[maxi(i - 1, 0)]
		var p1: Vector2 = ctrl[i]
		var p2: Vector2 = ctrl[i + 1]
		var p3: Vector2 = ctrl[mini(i + 2, ctrl.size() - 1)]
		for j in 8:
			var t := j / 8.0
			var q := 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t)
			out.append(Vector2(q.x - q.y * slant, q.y))
	var last: Vector2 = ctrl[ctrl.size() - 1]
	out.append(Vector2(last.x - last.y * slant, last.y))
	return out


## A round rubber stamp: two rings, the words round the rim (one by one, turned), the middle's lines; a little
## faded and off true, and pressed unevenly (part of the rim fainter).
static func round_stamp(c: CanvasItem, centre: Vector2, radius: float, rim: String, middle: Array, s: float,
		col := VIOLET, rot := -0.25) -> void:
	var ink := Color(col, 0.62)
	for seg in 24:                                         # the rims, the ink heavier on one side
		var a0 := TAU * seg / 24.0
		var a1 := TAU * (seg + 1) / 24.0
		var k := 0.55 + 0.45 * (0.5 + 0.5 * cos(a0 - rot - 0.8))
		c.draw_arc(centre, radius, a0, a1, 4, Color(ink, ink.a * k), 2.6 * s, true)
		c.draw_arc(centre, radius * 0.66, a0, a1, 4, Color(ink, ink.a * k * 0.9), 1.4 * s, true)
	var f := font(700)
	var size := maxi(int(radius * 0.2), 6)
	var chars := rim.length()
	var step := TAU / maxf(chars, 1.0)
	var rr := radius * 0.83
	for i in chars:
		var a := rot - PI * 0.5 + i * step
		var p := centre + Vector2(cos(a), sin(a)) * rr
		c.draw_set_transform_matrix(base_xf * Transform2D(a + PI * 0.5, p))
		var ch := rim.substr(i, 1)
		var cw := f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		c.draw_string(f, Vector2(-cw * 0.5, size * 0.35), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size,
			Color(ink, ink.a * (0.75 + 0.25 * cos(a - rot - 0.8))))
	c.draw_set_transform_matrix(base_xf * Transform2D(rot * 0.4, centre))
	var n := middle.size()
	for i in n:
		var ms := radius * (0.22 if i == 0 else 0.16)
		var y := (i - (n - 1) * 0.5) * radius * 0.24 + ms * 0.35
		var mw := radius * 1.2
		c.draw_string(font(700), Vector2(-mw * 0.5, y), str(middle[i]), HORIZONTAL_ALIGNMENT_CENTER, mw, maxi(int(ms), 6), ink)
	c.draw_set_transform_matrix(base_xf)


## A rectangular rubber stamp (TRUE COPY, PAID, RECEIVED): a double border, its lines, turned a little.
static func box_stamp(c: CanvasItem, centre: Vector2, lines: Array, s: float, col := VIOLET, rot := -0.12, size := 20.0) -> void:
	var ink := Color(col, 0.66)
	var w := 0.0
	for l in lines:
		w = maxf(w, width_of(str(l), size * s, 800))
	var h := lines.size() * size * 1.25 * s + 14.0 * s
	var box := Rect2(Vector2(-w * 0.5 - 14.0 * s, -h * 0.5), Vector2(w + 28.0 * s, h))
	c.draw_set_transform_matrix(base_xf * Transform2D(rot, centre))
	c.draw_rect(box, ink, false, 2.6 * s)
	c.draw_rect(box.grow(-4.0 * s), Color(ink, ink.a * 0.7), false, 1.2 * s)
	for i in lines.size():
		var y := box.position.y + 7.0 * s + (i + 0.82) * size * 1.25 * s
		c.draw_string(font(800), Vector2(box.position.x, y), str(lines[i]), HORIZONTAL_ALIGNMENT_CENTER, box.size.x,
			maxi(int(size * s * (1.0 if i == 0 else 0.72)), 6), Color(ink, ink.a * (0.85 + 0.15 * sin(i * 2.0))))
	c.draw_set_transform_matrix(base_xf)


## The state's crest, as a printed form carries it: generic, not a real emblem. Two rings, a lamp (a kuthu
## vilakku: base, stem, bowl, flame) between two sprays of leaves, a star over it.
static func crest(c: CanvasItem, centre: Vector2, radius: float, col := NAVY, s := 1.0) -> void:
	var lw := maxf(1.0, 1.6 * s)
	c.draw_arc(centre, radius, 0.0, TAU, 48, col, lw * 1.4, true)
	c.draw_arc(centre, radius * 0.86, 0.0, TAU, 48, col, lw * 0.7, true)
	var u := radius / 30.0
	var o := centre
	c.draw_colored_polygon(PackedVector2Array([o + Vector2(-9, 17) * u, o + Vector2(9, 17) * u, o + Vector2(5, 13) * u, o + Vector2(-5, 13) * u]), col)
	c.draw_rect(Rect2(o + Vector2(-1.4, -2) * u, Vector2(2.8, 15) * u), col)
	c.draw_colored_polygon(PackedVector2Array([o + Vector2(-10, -4) * u, o + Vector2(10, -4) * u, o + Vector2(5, 1) * u, o + Vector2(-5, 1) * u]), col)
	c.draw_colored_polygon(PackedVector2Array([o + Vector2(0, -16) * u, o + Vector2(2.6, -8) * u, o + Vector2(0, -5) * u, o + Vector2(-2.6, -8) * u]), col)
	for side in [-1.0, 1.0]:                               # the leaves, up each side
		for i in 6:
			var a := deg_to_rad(110.0 - i * 22.0)
			var p := o + Vector2(cos(a) * side * -1.0, sin(a)) * radius * 0.66
			var dir := Vector2(-sin(a) * side * -1.0, cos(a)).normalized()
			c.draw_line(p - dir * 3.2 * u, p + dir * 3.2 * u, col, lw * 1.6, true)
	var st := o + Vector2(0, -radius * 0.68)
	var star := PackedVector2Array()
	for i in 10:
		var a := -PI * 0.5 + i * PI / 5.0
		star.append(st + Vector2(cos(a), sin(a)) * (3.6 if i % 2 == 0 else 1.5) * u)
	c.draw_colored_polygon(star, col)


## A printed field: the small label (Tamil over English, as government forms carry it), the dotted line, the
## value written in.
static func field(c: CanvasItem, at: Vector2, w: float, label: String, value: String, s: float, col := PEN,
		handwritten := true, label_w := 0.0) -> void:
	text(c, at, label, 11.0 * s, FINE, 600)
	var x := at.x + (label_w * s if label_w > 0.0 else width_of(label, 11.0 * s, 600) + 8.0 * s)
	dots(c, Vector2(x, at.y + 3.0 * s), Vector2(at.x + w, at.y + 3.0 * s), s)
	if handwritten:
		hand(c, Vector2(x + 6.0 * s, at.y - 1.0 * s), value, 17.0 * s, col, _hash(value))
	else:
		text(c, Vector2(x + 6.0 * s, at.y - 1.0 * s), value, 14.0 * s, TYPE, 500)


static func dots(c: CanvasItem, a: Vector2, b: Vector2, s: float, col := Color(0.3, 0.3, 0.3, 0.55)) -> void:
	var n := int(a.distance_to(b) / (4.0 * s))
	for i in n:
		c.draw_rect(Rect2(a.lerp(b, float(i) / maxf(n, 1)), Vector2(1.2, 1.2) * s), col)


static func rule(c: CanvasItem, y: float, x0: float, x1: float, s: float, double := false, col := RULE) -> void:
	c.draw_line(Vector2(x0, y), Vector2(x1, y), col, maxf(1.0, 1.4 * s))
	if double:
		c.draw_line(Vector2(x0, y + 3.0 * s), Vector2(x1, y + 3.0 * s), col, maxf(1.0, 0.7 * s))


## A machine-readable square (a patta's, a receipt's): a pattern from the seed, its three corner eyes.
static func qr(c: CanvasItem, r: Rect2, seed: int, col := PRINT) -> void:
	var n := 21
	var cs := r.size.x / n
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for y in n:
		for x in n:
			var eye := (x < 7 and y < 7) or (x >= n - 7 and y < 7) or (x < 7 and y >= n - 7)
			if eye:
				var ex := x % 14 if x < 7 else x - (n - 7)
				var ey := y if y < 7 else y - (n - 7)
				var ring := ex == 0 or ex == 6 or ey == 0 or ey == 6
				var core := ex >= 2 and ex <= 4 and ey >= 2 and ey <= 4
				if ring or core:
					c.draw_rect(Rect2(r.position + Vector2(x, y) * cs, Vector2(cs, cs)), col)
			elif rng.randf() < 0.48:
				c.draw_rect(Rect2(r.position + Vector2(x, y) * cs, Vector2(cs, cs)), col)


# ==== reading the body ====

## The body's paragraphs, and the signer's lines if the last paragraph is one (short lines, at most three), or a
## "– Name" at the very end of a paragraph.
static func split_sign(body: String) -> Array:
	var paras := body.strip_edges().split("\n\n")
	if paras.size() > 1:
		var last := paras[paras.size() - 1]
		var ok := last.split("\n").size() <= 3
		for l in last.split("\n"):
			ok = ok and l.length() <= 52
		if ok:
			return ["\n\n".join(paras.slice(0, paras.size() - 1)), last.strip_edges().trim_prefix("–").trim_prefix("-").strip_edges()]
	for dash in [" – ", " - ", "\n– ", "\n- "]:
		var i := body.rfind(dash)
		if i > 0 and body.length() - i < 48:
			return [body.substr(0, i).strip_edges(), body.substr(i + dash.length()).strip_edges()]
	var lines := body.strip_edges().split("\n")
	var tail := lines[lines.size() - 1].strip_edges()
	if tail.begins_with("–") or tail.begins_with("- "):
		return ["\n".join(lines.slice(0, lines.size() - 1)).strip_edges(), tail.trim_prefix("–").trim_prefix("-").strip_edges()]
	return [body.strip_edges(), ""]


## A last paragraph in brackets: his own thought, written in the margin in pencil, not part of the paper.
static func split_aside(body: String) -> Array:
	var paras := body.strip_edges().split("\n\n")
	var last := paras[paras.size() - 1].strip_edges()
	if paras.size() > 1 and last.begins_with("(") and last.ends_with(")"):
		return ["\n\n".join(paras.slice(0, paras.size() - 1)), last.substr(1, last.length() - 2)]
	return [body, ""]


## A signer's block: the signature over the typed name and post.
static func sign_block(c: CanvasItem, at: Vector2, w: float, who: String, s: float, col := PEN, size := 13.0) -> void:
	var lines := who.split("\n")
	var name := lines[lines.size() - 1]
	signature(c, at + Vector2(w * 0.15, -10.0 * s), w * 0.62, name, col, s)
	var y := at.y + 18.0 * s
	for l in lines:
		text(c, Vector2(at.x, y), l.strip_edges(), size * s, TYPE, 500, HORIZONTAL_ALIGNMENT_CENTER, w)
		y += size * 1.35 * s


# ==== the templates ====

## The state header: crest in the middle, the department in Tamil then English, the office under it.
static func _gov_head(c: CanvasItem, r: Rect2, s: float, y: float, dept_ta: String, dept_en: String, office: Dictionary,
		crest_r := 28.0) -> float:
	var cx := r.position.x + r.size.x * 0.5
	crest(c, Vector2(cx, y + crest_r * s), crest_r * s, NAVY, s)
	y += (crest_r * 2.0 + 22.0) * s
	text(c, Vector2(r.position.x, y), dept_ta, 14.0 * s, NAVY, 700, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	y += 19.0 * s
	text(c, Vector2(r.position.x, y), dept_en, 15.0 * s, NAVY, 800, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	if not office.is_empty():
		y += 18.0 * s
		text(c, Vector2(r.position.x, y), "%s  ·  %s" % [t_(office, "ta"), t_(office, "en")], 11.0 * s, PRINT, 500,
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	y += 12.0 * s
	rule(c, y, r.position.x + 30.0 * s, r.end.x - 30.0 * s, s, true, NAVY)
	return y + 10.0 * s


## A bilingual title: the Tamil, then the English in capitals, underlined.
static func _title(c: CanvasItem, r: Rect2, s: float, y: float, title: Dictionary, size := 22.0, col := PRINT) -> float:
	var ta := t_(title, "ta")
	var en := t_(title, "en").to_upper()
	text(c, Vector2(r.position.x, y + 18.0 * s), ta, (size - 5.0) * s, col, 700, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	y += 18.0 * s + size * 1.25 * s
	text(c, Vector2(r.position.x, y), en, size * s, col, 800, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	var w := minf(width_of(en, size * s, 800), r.size.x - 60.0 * s)
	c.draw_line(Vector2(r.get_center().x - w * 0.5, y + 6.0 * s), Vector2(r.get_center().x + w * 0.5, y + 6.0 * s), col, maxf(1.0, 1.3 * s))
	return y + 16.0 * s


## The warrant: Form No. 2, the police's header, the bilingual title, Cr. No. in its box, who it's to (written in),
## the order typed, the inspector's signature and the station's round seal over it. Folded in three, then in half.
static func _warrant(c: CanvasItem, r: Rect2, s: float, it: Dictionary, lang: String) -> void:
	sheet(c, r, s, PAPER, [0.34, 0.67], [0.5])
	var x0 := r.position.x + 40.0 * s
	var x1 := r.end.x - 40.0 * s
	text(c, Vector2(x0, r.position.y + 28.0 * s), "FORM No. 2", 11.0 * s, FINE, 700)
	text(c, Vector2(x0, r.position.y + 42.0 * s), "(See Section 72, B.N.S.S.)", 9.5 * s, FINE, 500)
	var cr := Rect2(x1 - 112.0 * s, r.position.y + 18.0 * s, 112.0 * s, 34.0 * s)
	c.draw_rect(cr, RULE, false, maxf(1.0, 1.2 * s))
	text(c, cr.position + Vector2(6.0 * s, 13.0 * s), "Cr. No. / குற்ற எண்", 8.5 * s, FINE, 600)
	hand(c, cr.position + Vector2(38.0 * s, 30.0 * s), "412", 17.0 * s, PEN, 412)
	var y := _gov_head(c, r, s, r.position.y + 30.0 * s, "தமிழ்நாடு காவல்துறை", "TAMIL NADU POLICE",
		it.get("from", {}) if it.get("from") is Dictionary else {})
	y = _title(c, r, s, y + 4.0 * s, it.get("title", {}), 22.0)
	var body := t_(it.get("body", ""), lang)
	var sp := split_sign(body)
	var main: String = sp[0]
	var paras := main.split("\n\n")
	y += 34.0 * s
	var first := paras[0].strip_edges()
	if first.length() < 110:                               # who it's to: a line written in
		var to := first.trim_prefix("To:").trim_prefix("பெறுநர்:").strip_edges()
		text(c, Vector2(x0, y), "To / பெறுநர்:", 12.0 * s, FINE, 600)
		y = hand(c, Vector2(x0 + 96.0 * s, y + 1.0 * s), to, 17.0 * s, PEN, 7, x1 - x0 - 96.0 * s) + 6.0 * s
		dots(c, Vector2(x0 + 92.0 * s, y - 20.0 * s), Vector2(x1, y - 20.0 * s), s)
		paras = paras.slice(1)
		y += 10.0 * s
	var rest := "\n\n".join(paras)
	y = flow_fit(c, Vector2(x0, y), rest, 16.5 * s, TYPE, x1 - x0, r.end.y - 230.0 * s - y, "type", 3) + 4.0 * s
	# the foot: place and date on the left, the signature and the seal on the right
	var fy := r.end.y - 150.0 * s
	field(c, Vector2(x0, fy + 40.0 * s), 200.0 * s, "Place / இடம்:", "Coimbatore" if lang == "en" else "கோயம்புத்தூர்", s, PEN)
	field(c, Vector2(x0, fy + 76.0 * s), 200.0 * s, "Date / தேதி:", "", s, PEN)
	if sp[1] != "":
		sign_block(c, Vector2(x1 - 220.0 * s, fy + 50.0 * s), 220.0 * s, str(sp[1]), s, PEN, 12.5)
	if it.get("stamp", false):
		round_stamp(c, Vector2(x1 - 232.0 * s, fy - 8.0 * s), 50.0 * s, "NAGAR POLICE STATION ★ COIMBATORE CITY ★ ",
			["S.H.O.", "நகர் கா.நி."], s, VIOLET, -0.3)
	rule(c, r.end.y - 34.0 * s, x0, x1, s, false, Color(RULE, 0.4))
	text(c, Vector2(x0, r.end.y - 20.0 * s), "Endorsement of service / சார்வு குறிப்பு: ............................................",
		9.5 * s, FINE, 500)


## The FIR: the integrated form's boxes (district, station, number, sections), the information typed in its box,
## the investigating officer's signature, the station seal and TRUE COPY.
static func _fir(c: CanvasItem, r: Rect2, s: float, it: Dictionary, lang: String) -> void:
	sheet(c, r, s, PAPER_WHITE, [0.5], [0.5])
	var x0 := r.position.x + 32.0 * s
	var x1 := r.end.x - 32.0 * s
	var y := r.position.y + 26.0 * s
	text(c, Vector2(x0, y), "FORM – IF1 (Integrated Form)", 10.5 * s, FINE, 700)
	text(c, Vector2(x0, y), "Page 1 of 1", 10.0 * s, FINE, 500, HORIZONTAL_ALIGNMENT_RIGHT, x1 - x0)
	crest(c, Vector2(x0 + 26.0 * s, y + 42.0 * s), 22.0 * s, NAVY, s)
	text(c, Vector2(x0 + 58.0 * s, y + 34.0 * s), "தமிழ்நாடு காவல்துறை  ·  TAMIL NADU POLICE", 12.0 * s, NAVY, 700)
	text(c, Vector2(x0 + 58.0 * s, y + 52.0 * s), t_(it.get("from", {}), "en"), 11.0 * s, PRINT, 500)
	y += 92.0 * s
	text(c, Vector2(r.position.x, y), "முதல் தகவல் அறிக்கை", 15.0 * s, PRINT, 700, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	y += 22.0 * s
	text(c, Vector2(r.position.x, y), "FIRST INFORMATION REPORT", 19.0 * s, PRINT, 800, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	y += 16.0 * s
	text(c, Vector2(r.position.x, y), "(Under Section 173 B.N.S.S.)", 10.0 * s, FINE, 500, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	y += 14.0 * s
	var cells := [["1. District / மாவட்டம்", "Coimbatore City"], ["P.S. / காவல் நிலையம்", "Nagar"],
		["FIR No. / எண்", "0412"], ["2. Act & Section", "BNS 103(1)"]]
	var cw := (x1 - x0) / cells.size()
	for i in cells.size():
		var cr := Rect2(x0 + i * cw, y, cw, 46.0 * s)
		c.draw_rect(cr, RULE, false, maxf(1.0, s))
		text(c, cr.position + Vector2(6.0 * s, 14.0 * s), str(cells[i][0]), 8.5 * s, FINE, 600)
		text(c, cr.position + Vector2(6.0 * s, 36.0 * s), str(cells[i][1]), 13.5 * s, TYPE, 600)
	y += 58.0 * s
	text(c, Vector2(x0, y), "3. Contents of the information / தகவல் விவரம்", 10.5 * s, FINE, 700)
	y += 8.0 * s
	var body := t_(it.get("body", ""), lang)
	var sp := split_sign(body)
	var box := Rect2(x0, y, x1 - x0, r.end.y - 176.0 * s - y)
	c.draw_rect(box, RULE, false, maxf(1.0, s))
	flow_fit(c, box.position + Vector2(12.0 * s, 24.0 * s), str(sp[0]), 15.0 * s, TYPE, box.size.x - 24.0 * s, box.size.y - 30.0 * s, "type", 5)
	var fy := r.end.y - 150.0 * s
	text(c, Vector2(x0, fy + 10.0 * s), "4. Signature of Officer in charge, Police Station", 9.5 * s, FINE, 600)
	if sp[1] != "":
		sign_block(c, Vector2(x1 - 240.0 * s, fy + 66.0 * s), 240.0 * s, str(sp[1]).replace(": ", ":\n"), s, PEN, 12.0)
	if it.get("stamp", false):
		round_stamp(c, Vector2(x0 + 190.0 * s, fy + 66.0 * s), 48.0 * s, "NAGAR POLICE STATION ★ COIMBATORE CITY ★ ",
			["S.H.O.", "நகர் கா.நி."], s, VIOLET, 0.2)
	if "copy" in t_(it.get("title", ""), "en").to_lower():
		box_stamp(c, Vector2(x0 + 68.0 * s, fy + 70.0 * s), ["TRUE COPY", "உண்மை நகல்"], s, VIOLET, -0.18, 17.0)


## The patta: the Revenue Department's computer extract: district, taluk and village in a grid, the entry typed in
## its box, the QR square to check it, the Tahsildar's seal.
static func _patta(c: CanvasItem, r: Rect2, s: float, it: Dictionary, lang: String) -> void:
	sheet(c, r, s, PAPER_WHITE, [0.5], [], 0.7)
	var x0 := r.position.x + 34.0 * s
	var x1 := r.end.x - 34.0 * s
	var y := _gov_head(c, r, s, r.position.y + 22.0 * s, "தமிழ்நாடு அரசு  ·  வருவாய்த் துறை", "GOVERNMENT OF TAMIL NADU · REVENUE DEPARTMENT",
		{}, 24.0)
	y = _title(c, r, s, y + 2.0 * s, {"en": "Patta / Chitta Extract", "ta": "பட்டா / சிட்டா நகல்"}, 20.0)
	y += 14.0 * s
	var cells := [["மாவட்டம் / District", "Coimbatore" if lang == "en" else "கோயம்புத்தூர்"],
		["கிராமம் / Village", "Pudhur Vayal" if lang == "en" else "புதூர் வயல்"], ["பட்டா எண் / Patta No.", "1127"]]
	var cw := (x1 - x0) / cells.size()
	for i in cells.size():
		var cr := Rect2(x0 + i * cw, y, cw, 44.0 * s)
		c.draw_rect(Rect2(cr.position, Vector2(cr.size.x, 16.0 * s)), Color(0.85, 0.86, 0.9, 0.6))
		c.draw_rect(cr, RULE, false, maxf(1.0, s))
		text(c, cr.position + Vector2(6.0 * s, 12.0 * s), str(cells[i][0]), 8.5 * s, PRINT, 600)
		text(c, cr.position + Vector2(6.0 * s, 35.0 * s), str(cells[i][1]), 14.0 * s, TYPE, 600)
	y += 56.0 * s
	var box := Rect2(x0, y, x1 - x0, r.end.y - 190.0 * s - y)
	c.draw_rect(box, RULE, false, maxf(1.0, s))
	flow_fit(c, box.position + Vector2(12.0 * s, 26.0 * s), t_(it.get("body", ""), lang), 15.5 * s, TYPE, box.size.x - 24.0 * s,
		box.size.y - 30.0 * s, "type", 9)
	var fy := r.end.y - 172.0 * s
	qr(c, Rect2(x0, fy + 20.0 * s, 84.0 * s, 84.0 * s), 214226)
	text(c, Vector2(x0, fy + 120.0 * s), "Ref. PV/214-226", 9.0 * s, FINE, 500)
	text(c, Vector2(x0, fy + 134.0 * s), "Computer-generated extract", 9.0 * s, FINE, 500)
	sign_block(c, Vector2(x1 - 200.0 * s, fy + 84.0 * s), 200.0 * s, "Tahsildar\nவட்டாட்சியர்", s, PEN, 11.5)
	if it.get("stamp", false):
		round_stamp(c, Vector2(x1 - 262.0 * s, fy + 74.0 * s), 50.0 * s, "TALUK OFFICE ★ COIMBATORE NORTH ★ ", ["TAHSILDAR", "வட்டாட்சியர்"], s, VIOLET, 0.35)


## The post-mortem certificate: the hospital's header, P.M. No., the findings typed crooked (as he noticed), his own
## note in pencil in the margin, the doctor's signature twice: the same squiggle, on the page and by the page number.
static func _pm(c: CanvasItem, r: Rect2, s: float, it: Dictionary, lang: String) -> void:
	sheet(c, r, s, PAPER, [0.34, 0.67], [], 1.2)
	var x0 := r.position.x + 40.0 * s
	var x1 := r.end.x - 40.0 * s
	var doc := "Dr. K. Mani"
	text(c, Vector2(x0, r.position.y + 26.0 * s), "P.M. No. 1093", 11.0 * s, FINE, 700)
	text(c, Vector2(x0, r.position.y + 26.0 * s), "Page 1 of 2", 10.0 * s, FINE, 500, HORIZONTAL_ALIGNMENT_RIGHT, x1 - x0 - 50.0 * s)
	signature(c, Vector2(x1 - 44.0 * s, r.position.y + 28.0 * s), 44.0 * s, doc, PEN, s * 0.6)
	var y := _gov_head(c, r, s, r.position.y + 34.0 * s, "கோயம்புத்தூர் அரசு மருத்துவக் கல்லூரி மருத்துவமனை",
		"COIMBATORE MEDICAL COLLEGE HOSPITAL", it.get("from", {}) if it.get("from") is Dictionary else {}, 24.0)
	y = _title(c, r, s, y + 2.0 * s, {"en": "Post-mortem certificate", "ta": "பிரேத பரிசோதனை சான்றிதழ்"}, 20.0)
	var asides := split_aside(t_(it.get("body", ""), lang))
	y += 34.0 * s
	y = flow(c, Vector2(x0 + 6.0 * s, y), str(asides[0]), 17.0 * s, TYPE, x1 - x0 - 20.0 * s, 30.0 * s, "crooked", 11)
	for i in 4:                                            # the rest of the form, left blank on this copy
		y += 6.0 * s
		dots(c, Vector2(x0, y), Vector2(x1, y), s, Color(0.3, 0.3, 0.3, 0.35))
		y += 20.0 * s
	if str(asides[1]) != "":                               # his own note, in pencil, slanting up the margin
		c.draw_set_transform_matrix(base_xf * Transform2D(-0.06, Vector2(x0 + 10.0 * s, r.end.y - 250.0 * s)))
		flow(c, Vector2.ZERO, str(asides[1]), 15.0 * s, PENCIL, x1 - x0 - 230.0 * s, 21.0 * s, "hand", 4)
		c.draw_set_transform_matrix(base_xf)
	var fy := r.end.y - 130.0 * s
	sign_block(c, Vector2(x1 - 220.0 * s, fy + 50.0 * s), 220.0 * s, "Assistant Professor\nForensic Medicine\n" + doc, s, PEN, 11.5)
	if it.get("stamp", false):
		round_stamp(c, Vector2(x1 - 250.0 * s, fy + 40.0 * s), 46.0 * s, "FORENSIC MEDICINE ★ C.M.C.H. COIMBATORE ★ ", ["P.M.", "தடயவியல்"], s, VIOLET, -0.5)


## A workshop's job card: its name printed in red, JOB CARD and the number, the lines ruled, each "Label: value"
## the label printed and the value in his pen (through the carbon), PAID stamped across, the mechanic's signature.
static func _jobcard(c: CanvasItem, r: Rect2, s: float, it: Dictionary, lang: String) -> void:
	sheet(c, r, s, PAPER_CARBON, [0.34, 0.67], [], 1.1)
	var x0 := r.position.x + 34.0 * s
	var x1 := r.end.x - 34.0 * s
	var title := t_(it.get("title", ""), lang)
	var shop := title.get_slice(",", 0).strip_edges()
	var no := title.get_slice("#", 1).strip_edges() if "#" in title else ""
	var y := r.position.y + 50.0 * s
	text(c, Vector2(r.position.x, y), shop.to_upper(), 28.0 * s, RED, 800, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	y += 22.0 * s
	var place := t_(it.get("from", ""), lang)
	text(c, Vector2(r.position.x, y), (place + ", Coimbatore") if lang == "en" and not "Coimbatore" in place else place, 12.0 * s, RED, 600,
		HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	y += 14.0 * s
	rule(c, y, x0, x1, s, true, RED)
	y += 30.0 * s
	var jb := Rect2(x0, y - 20.0 * s, 150.0 * s, 28.0 * s)
	c.draw_rect(jb, RED)
	text(c, jb.position + Vector2(0, 20.0 * s), "JOB CARD", 15.0 * s, Color(1, 0.96, 0.9), 800, HORIZONTAL_ALIGNMENT_CENTER, jb.size.x)
	text(c, Vector2(x0 + 170.0 * s, y), "No.", 13.0 * s, PRINT, 600)
	text(c, Vector2(x0 + 200.0 * s, y + 2.0 * s), no, 22.0 * s, RED, 700)
	text(c, Vector2(x0, y), "CUSTOMER COPY", 10.0 * s, FINE, 700, HORIZONTAL_ALIGNMENT_RIGHT, x1 - x0)
	y += 26.0 * s
	var sp := split_sign(t_(it.get("body", ""), lang))
	var lab_w := 0.0
	for line in str(sp[0]).split("\n"):
		if ":" in line and line.find(":") < 26:
			lab_w = maxf(lab_w, width_of(line.get_slice(":", 0), 12.0 * s, 700))
	lab_w = minf(lab_w + 14.0 * s, 170.0 * s)
	var lh := 27.0 * s
	var paid := false
	var bottom := r.end.y - 130.0 * s
	for line in str(sp[0]).split("\n"):
		if y > bottom:
			break
		line = line.strip_edges()
		if line == "":
			y += lh * 0.4
			continue
		var lab := ""
		var val := line
		if ":" in line and line.find(":") < 26:
			lab = line.get_slice(":", 0)
			val = line.substr(line.find(":") + 1).strip_edges()
		if "Paid" in line or "கட்டியாச்சு" in line or "கட்டணம்" in line:
			paid = true
		if lab != "":
			text(c, Vector2(x0, y), lab, 12.0 * s, PRINT, 700)
		var vx := x0 + (lab_w if lab != "" else 0.0)
		var nh := flow_height(val, 16.0 * s, x1 - vx, lh, "hand")
		for j in int(round(nh / lh)):                      # the card's printed rules under the writing
			c.draw_line(Vector2(x0, y + 6.0 * s + j * lh), Vector2(x1, y + 6.0 * s + j * lh), Color(RED, 0.25), maxf(1.0, 0.8 * s))
		y = flow(c, Vector2(vx, y), val, 16.0 * s, CARBON, x1 - vx, lh, "hand", _hash(line))
	var fy := r.end.y - 104.0 * s
	if paid:
		box_stamp(c, Vector2(x0 + 110.0 * s, fy + 44.0 * s), ["PAID", "செலுத்தப்பட்டது"], s, RED, -0.22, 24.0)
	var who := str(sp[1]).replace("(signed)", "").replace("(கையெழுத்து)", "").strip_edges()
	if who == "":
		who = shop
	signature(c, Vector2(x1 - 190.0 * s, fy + 40.0 * s), 150.0 * s, who, CARBON, s)
	dots(c, Vector2(x1 - 200.0 * s, fy + 56.0 * s), Vector2(x1, fy + 56.0 * s), s)
	text(c, Vector2(x1 - 200.0 * s, fy + 72.0 * s), "For " + shop + "  ·  " + who, 10.0 * s, FINE, 600, HORIZONTAL_ALIGNMENT_CENTER, 200.0 * s)


## An advocate's letter: his name and degrees at the head, the chambers, the reference and date, the letter typed,
## his signature. Folded in three, for the envelope.
static func _advocate(c: CanvasItem, r: Rect2, s: float, it: Dictionary, lang: String) -> void:
	sheet(c, r, s, PAPER_WHITE, [0.34, 0.67], [], 0.6)
	var x0 := r.position.x + 46.0 * s
	var x1 := r.end.x - 46.0 * s
	var y := r.position.y + 58.0 * s
	text(c, Vector2(x0, y), "S. SUNDARAM", 26.0 * s, MAROON, 800)
	text(c, Vector2(x0, y + 22.0 * s), "B.A., B.L.  ·  ADVOCATE", 12.0 * s, MAROON, 700)
	text(c, Vector2(x0, y + 38.0 * s), "எஸ். சுந்தரம், வழக்கறிஞர்", 12.0 * s, MAROON, 600)
	text(c, Vector2(x0, y), "Chambers:", 10.0 * s, FINE, 700, HORIZONTAL_ALIGNMENT_RIGHT, x1 - x0)
	text(c, Vector2(x0, y + 16.0 * s), "Combined Court Complex Road", 10.0 * s, FINE, 500, HORIZONTAL_ALIGNMENT_RIGHT, x1 - x0)
	text(c, Vector2(x0, y + 30.0 * s), "Coimbatore 641 018", 10.0 * s, FINE, 500, HORIZONTAL_ALIGNMENT_RIGHT, x1 - x0)
	y += 52.0 * s
	rule(c, y, x0, x1, s, true, MAROON)
	y += 30.0 * s
	text(c, Vector2(x0, y), "Ref: SS/Cr.412/D", 12.0 * s, TYPE, 500)
	text(c, Vector2(x0, y), "Date: ..................", 12.0 * s, TYPE, 500, HORIZONTAL_ALIGNMENT_RIGHT, x1 - x0)
	y += 24.0 * s
	text(c, Vector2(x0, y), "BY HAND", 12.0 * s, TYPE, 800)
	c.draw_line(Vector2(x0, y + 3.0 * s), Vector2(x0 + width_of("BY HAND", 12.0 * s, 800), y + 3.0 * s), TYPE, maxf(1.0, s))
	y += 36.0 * s
	var sp := split_sign(t_(it.get("body", ""), lang))
	flow_fit(c, Vector2(x0, y), str(sp[0]), 16.5 * s, TYPE, x1 - x0, r.end.y - 190.0 * s - y, "type", 13, 1.6)
	var fy := r.end.y - 150.0 * s
	text(c, Vector2(x0, fy + 10.0 * s), "Yours faithfully," if lang == "en" else "தங்கள் உண்மையுள்ள,", 13.0 * s, TYPE, 500)
	signature(c, Vector2(x0 + 10.0 * s, fy + 60.0 * s), 170.0 * s, "S. Sundaram", PEN_BLACK, s)
	text(c, Vector2(x0, fy + 92.0 * s), str(sp[1]) if str(sp[1]) != "" else "S. Sundaram, Advocate", 12.5 * s, TYPE, 600)
	text(c, Vector2(x0, fy + 108.0 * s), "Counsel for the accused, Cr. No. 412, Nagar P.S.", 10.0 * s, FINE, 500)


## A note in his own hand on the firm's notepad, in his green ink.
static func _handnote(c: CanvasItem, r: Rect2, s: float, it: Dictionary, lang: String) -> void:
	sheet(c, r, s, Color(0.97, 0.955, 0.9), [0.5], [], 0.8)
	var x0 := r.position.x + 64.0 * s
	var x1 := r.end.x - 36.0 * s
	var y := r.position.y + 44.0 * s
	text(c, Vector2(x0, y), "RAGHAVAN DEVELOPERS", 13.0 * s, Color(0.25, 0.35, 0.3), 800)
	text(c, Vector2(x0, y), "Memo", 11.0 * s, FINE, 600, HORIZONTAL_ALIGNMENT_RIGHT, x1 - x0)
	y += 10.0 * s
	rule(c, y, x0, x1, s, false, Color(0.25, 0.35, 0.3))
	c.draw_line(Vector2(x0 - 16.0 * s, r.position.y), Vector2(x0 - 16.0 * s, r.end.y), Color(0.85, 0.3, 0.3, 0.45), maxf(1.0, 1.2 * s))
	var lh := 34.0 * s
	var ly := y + lh
	while ly < r.end.y - 20.0 * s:
		c.draw_line(Vector2(r.position.x + 12.0 * s, ly + 6.0 * s), Vector2(r.end.x - 12.0 * s, ly + 6.0 * s), Color(0.45, 0.6, 0.8, 0.3), maxf(1.0, 0.8 * s))
		ly += lh
	var ink := Color.html(str(it["ink"])) if it.has("ink") else PEN
	var sp := split_sign(t_(it.get("body", ""), lang))
	var by := flow(c, Vector2(x0, y + lh), str(sp[0]), 20.0 * s, ink, x1 - x0, lh, "hand", 21)
	if str(sp[1]) != "":
		hand(c, Vector2(x1 - 140.0 * s, by + lh * 0.6), "– " + str(sp[1]), 24.0 * s, ink, 5)


## Screenshots printed out: the chat as it looked on Bala's phone, the bubbles, his name at the top; the date he
## noted under it in pencil.
static func _chats(c: CanvasItem, r: Rect2, s: float, it: Dictionary, lang: String) -> void:
	sheet(c, r, s, PAPER_WHITE, [0.5], [], 0.5)
	var asides := split_aside(t_(it.get("body", ""), lang))
	var ph := Rect2(r.position.x + 90.0 * s, r.position.y + 50.0 * s, r.size.x - 180.0 * s, r.size.y - 150.0 * s)
	c.draw_rect(ph, Color(0.9, 0.91, 0.9))
	c.draw_rect(Rect2(ph.position, Vector2(ph.size.x, 52.0 * s)), Color(0.13, 0.3, 0.27))
	c.draw_circle(ph.position + Vector2(28.0 * s, 26.0 * s), 14.0 * s, Color(0.7, 0.75, 0.72))
	var lines := str(asides[0]).split("\n")
	var other := ""
	for l in lines:
		if ":" in l:
			other = l.get_slice(":", 0).strip_edges()
			break
	text(c, ph.position + Vector2(52.0 * s, 24.0 * s), other, 15.0 * s, Color.WHITE, 700)
	text(c, ph.position + Vector2(52.0 * s, 40.0 * s), "online" if lang == "en" else "ஆன்லைன்", 10.0 * s, Color(1, 1, 1, 0.75), 500)
	var y := ph.position.y + 70.0 * s
	var bw := ph.size.x * 0.72
	for l in lines:
		if not ":" in l:
			continue
		var who := l.get_slice(":", 0).strip_edges()
		var msg := l.substr(l.find(":") + 1).strip_edges()
		var mine := who != other
		var h := flow_height(msg, 13.0 * s, bw - 20.0 * s, 18.0 * s) + 22.0 * s
		if y + h > ph.end.y - 10.0 * s:
			break
		var bx := ph.end.x - bw - 10.0 * s if mine else ph.position.x + 10.0 * s
		var bub := Rect2(bx, y, bw, h)
		c.draw_rect(bub, Color(0.86, 0.97, 0.78) if mine else Color.WHITE)
		flow(c, bub.position + Vector2(10.0 * s, 18.0 * s), msg, 13.0 * s, Color(0.1, 0.1, 0.1), bw - 20.0 * s, 18.0 * s, "plain")
		text(c, Vector2(bub.position.x, bub.end.y - 5.0 * s), "✓✓" if mine else "", 8.0 * s, Color(0.3, 0.55, 0.9), 600, HORIZONTAL_ALIGNMENT_RIGHT, bub.size.x - 8.0 * s)
		y += h + 8.0 * s
	c.draw_rect(ph, Color(0, 0, 0, 0.25), false, maxf(1.0, s))
	if str(asides[1]) != "":
		hand(c, Vector2(ph.position.x, r.end.y - 52.0 * s), str(asides[1]), 16.0 * s, PENCIL, 3, ph.size.x)


## A ledger page: the folio's printed head, blue lines, the red rules of its columns; the entries in his hand; a
## remark in the margin in another ink.
static func _ledger(c: CanvasItem, r: Rect2, s: float, it: Dictionary, lang: String) -> void:
	sheet(c, r, s, Color(0.95, 0.93, 0.84), [], [], 1.3, true)
	var x0 := r.position.x + 30.0 * s
	var x1 := r.end.x - 24.0 * s
	var y := r.position.y + 38.0 * s
	text(c, Vector2(x0, y), t_(it.get("from", ""), lang).to_upper(), 13.0 * s, Color(0.2, 0.25, 0.4), 800)
	text(c, Vector2(x0, y), "Folio 47", 11.0 * s, FINE, 600, HORIZONTAL_ALIGNMENT_RIGHT, x1 - x0)
	y += 18.0 * s
	text(c, Vector2(x0, y), "LEDGER  ·  பேரேடு", 10.0 * s, FINE, 700)
	y += 12.0 * s
	var cols := [x0 + 70.0 * s, x1 - 150.0 * s, x1 - 70.0 * s]
	var heads := ["Date", "Particulars", "Debit ₹", "Credit ₹"]
	c.draw_rect(Rect2(x0, y, x1 - x0, 22.0 * s), Color(0.8, 0.3, 0.3, 0.12))
	for i in heads.size():
		var hx: float = x0 if i == 0 else float(cols[i - 1])
		text(c, Vector2(hx + 6.0 * s, y + 16.0 * s), heads[i], 10.0 * s, Color(0.55, 0.15, 0.15), 700)
	var lh := 30.0 * s
	var ly := y + 22.0 * s
	while ly < r.end.y - 14.0 * s:
		c.draw_line(Vector2(r.position.x + 8.0 * s, ly), Vector2(r.end.x - 8.0 * s, ly), Color(0.35, 0.5, 0.75, 0.35), maxf(1.0, 0.8 * s))
		ly += lh
	for cx in cols:
		c.draw_line(Vector2(cx, y), Vector2(cx, r.end.y - 12.0 * s), Color(0.8, 0.2, 0.2, 0.55), maxf(1.0, 1.2 * s))
	c.draw_line(Vector2(float(cols[0]) - 3.0 * s, y), Vector2(float(cols[0]) - 3.0 * s, r.end.y - 12.0 * s), Color(0.8, 0.2, 0.2, 0.4), maxf(1.0, 0.8 * s))
	var by := y + 22.0 * s + lh - 8.0 * s
	var pw := float(cols[1]) - float(cols[0]) - 12.0 * s
	for line in t_(it.get("body", ""), lang).split("\n"):
		line = line.strip_edges()
		if line == "":
			by += lh * 0.5
			continue
		var margin := "'" in line or "‘" in line
		if margin:                                         # a remark, squeezed in later in red
			by = flow(c, Vector2(float(cols[0]) + 6.0 * s, by), line, 14.5 * s, Color(0.62, 0.1, 0.1, 0.92), x1 - float(cols[0]) - 12.0 * s, lh, "hand", _hash(line))
			continue
		var amt := ""
		var rupee := line.find("₹")
		if rupee >= 0:                                     # the first figure goes in the amount column too
			var after := line.substr(rupee + 1).split(" ", false)
			amt = str(after[0]).trim_suffix(".").trim_suffix(",") if after.size() > 0 else ""
		if amt != "":                                      # (paid in: the credit side)
			var credit := line.begins_with("Paid") or line.begins_with("Day") or line.contains("கட்டி") or line.contains("நாள்:")
			hand(c, Vector2(float(cols[2 if credit else 1]) + 6.0 * s, by), amt, 13.5 * s, PEN_BLACK, _hash(amt))
		by = flow(c, Vector2(float(cols[0]) + 6.0 * s, by), line, 14.5 * s, PEN_BLACK, pw, lh, "hand", _hash(line))


## The lender's letter: his firm's name printed at the head, the threat typed under it, his signature. When it was
## torn up and put back (pieces): the tears and the tape over them.
static func _lender(c: CanvasItem, r: Rect2, s: float, it: Dictionary, lang: String, pieces: bool) -> void:
	sheet(c, r, s, PAPER, [0.34, 0.67], [], 1.0)
	var x0 := r.position.x + 44.0 * s
	var x1 := r.end.x - 44.0 * s
	var from: Variant = it.get("from", {"en": "Om Sakthi Traders, Ukkadam", "ta": "ஓம் சக்தி டிரேடர்ஸ், உக்கடம்"})
	var name_ta := t_(from, "ta").get_slice(",", 0)
	var name_en := t_(from, "en").get_slice(",", 0).to_upper()
	var y := r.position.y + 54.0 * s
	text(c, Vector2(r.position.x, y), "ஓம்", 18.0 * s, MAROON, 700, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	y += 30.0 * s
	text(c, Vector2(r.position.x, y), name_en, 28.0 * s, MAROON, 800, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	y += 22.0 * s
	text(c, Vector2(r.position.x, y), name_ta + "  ·  Finance & Money Lenders  ·  Ukkadam, Coimbatore", 11.0 * s, MAROON, 600,
		HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	y += 12.0 * s
	rule(c, y, x0, x1, s, true, MAROON)
	y += 44.0 * s
	var sp := split_sign(t_(it.get("body", ""), lang))
	y = flow_fit(c, Vector2(x0, y), str(sp[0]), 20.0 * s, TYPE, x1 - x0, r.end.y - 200.0 * s - y, "type", 17, 1.7)
	var fy := r.end.y - 160.0 * s
	signature(c, Vector2(x1 - 180.0 * s, fy + 40.0 * s), 150.0 * s, str(sp[1]) if str(sp[1]) != "" else "K. Sakthivel", PEN_BLACK, s)
	text(c, Vector2(x1 - 220.0 * s, fy + 72.0 * s), str(sp[1]), 13.0 * s, TYPE, 600, HORIZONTAL_ALIGNMENT_CENTER, 220.0 * s)
	if pieces:                                             # torn in three by three, put back with tape
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for i in range(1, 3):
			var tx := r.position.x + r.size.x * i / 3.0
			var pts := PackedVector2Array()
			for j in 25:
				pts.append(Vector2(tx + rng.randf_range(-3.0, 3.0) * s, r.position.y + r.size.y * j / 24.0))
			c.draw_polyline(pts, Color(0.45, 0.4, 0.32, 0.6), maxf(1.0, 1.4 * s))
			var ty := r.position.y + r.size.y * i / 3.0
			pts = PackedVector2Array()
			for j in 25:
				pts.append(Vector2(r.position.x + r.size.x * j / 24.0, ty + rng.randf_range(-3.0, 3.0) * s))
			c.draw_polyline(pts, Color(0.45, 0.4, 0.32, 0.6), maxf(1.0, 1.4 * s))
		for i in range(1, 3):
			for j in range(1, 3):
				var p := r.position + Vector2(r.size.x * i / 3.0, r.size.y * j / 3.0)
				c.draw_set_transform_matrix(base_xf * Transform2D(rng.randf_range(-0.6, 0.6), p))
				c.draw_rect(Rect2(Vector2(-34, -10) * s, Vector2(68, 20) * s), Color(0.95, 0.92, 0.75, 0.38))
				c.draw_rect(Rect2(Vector2(-34, -10) * s, Vector2(68, 20) * s), Color(0.7, 0.65, 0.45, 0.3), false, 1.0)
				c.draw_set_transform_matrix(base_xf)


## The jail's property slip: the department's header, the remand number written in, the articles taken in a ruled
## table, the warder's and the prisoner's signatures. Thin carbon paper.
static func _jail(c: CanvasItem, r: Rect2, s: float, it: Dictionary, lang: String) -> void:
	sheet(c, r, s, Color(0.93, 0.93, 0.88), [0.5], [], 1.1)
	var x0 := r.position.x + 32.0 * s
	var x1 := r.end.x - 32.0 * s
	var y := _gov_head(c, r, s, r.position.y + 18.0 * s, "தமிழ்நாடு சிறைகள் மற்றும் சீர்திருத்தப் பணிகள் துறை", "TAMIL NADU PRISONS",
		{"en": "Central Prison, Coimbatore", "ta": "மத்திய சிறை, கோயம்புத்தூர்"}, 22.0)
	y = _title(c, r, s, y, {"en": "Prisoner's property slip", "ta": "கைதி பொருள் சீட்டு"}, 18.0)
	y += 26.0 * s
	field(c, Vector2(x0, y), (x1 - x0) * 0.45, "Remand No. / ரிமாண்ட் எண்:", "4127", s, PEN)
	field(c, Vector2(x0 + (x1 - x0) * 0.5, y), (x1 - x0) * 0.5, "Name / பெயர்:", "Karthik M." if lang == "en" else "கார்த்திக் ம.", s, PEN)
	y += 18.0 * s
	var rows: Array = [["Mobile phone", "மொபைல் போன்", "1"], ["Wallet (cash as counted)", "பர்ஸ் (எண்ணிய பணத்துடன்)", "1"],
		["Belt", "பெல்ட்", "1"], ["Chappals", "செருப்பு", "1 pair" if lang == "en" else "1 ஜோடி"]]
	var cx := [x0, x0 + 50.0 * s, x1 - 90.0 * s, x1]
	var rh := 30.0 * s
	c.draw_rect(Rect2(x0, y, x1 - x0, rh), Color(0.3, 0.3, 0.3, 0.1))
	for i in 3:
		text(c, Vector2(float(cx[i]) + 6.0 * s, y + 20.0 * s), ["Sl.", "Article / பொருள்", "Qty / எண்ணிக்கை"][i], 10.0 * s, PRINT, 700)
	for i in rows.size() + 1:
		var ry := y + rh * (i + 1)
		c.draw_line(Vector2(x0, ry), Vector2(x1, ry), RULE, maxf(1.0, s))
		if i < rows.size():
			hand(c, Vector2(float(cx[0]) + 14.0 * s, ry + 22.0 * s), str(i + 1), 15.0 * s, PEN, i)
			hand(c, Vector2(float(cx[1]) + 8.0 * s, ry + 22.0 * s), str(rows[i][0 if lang == "en" else 1]), 15.0 * s, PEN, i + 9)
			hand(c, Vector2(float(cx[2]) + 8.0 * s, ry + 22.0 * s), str(rows[i][2]), 15.0 * s, PEN, i + 4)
	var tb := Rect2(x0, y, x1 - x0, rh * (rows.size() + 1))
	c.draw_rect(tb, RULE, false, maxf(1.0, s))
	for i in [1, 2]:
		c.draw_line(Vector2(float(cx[i]), tb.position.y), Vector2(float(cx[i]), tb.end.y), RULE, maxf(1.0, s))
	y = tb.end.y + 26.0 * s
	text(c, Vector2(x0, y), "To be returned on release.  /  விடுதலையின் போது திருப்பி தரப்படும்.", 11.0 * s, PRINT, 600)
	var fy := r.end.y - 70.0 * s
	signature(c, Vector2(x0 + 20.0 * s, fy), 120.0 * s, "Warder Pandian", PEN, s)
	text(c, Vector2(x0, fy + 26.0 * s), "Warder / காப்பாளர்", 10.0 * s, FINE, 600, HORIZONTAL_ALIGNMENT_CENTER, 170.0 * s)
	signature(c, Vector2(x1 - 150.0 * s, fy), 120.0 * s, "Karthik M.", PEN, s)
	text(c, Vector2(x1 - 170.0 * s, fy + 26.0 * s), "Prisoner / கைதி", 10.0 * s, FINE, 600, HORIZONTAL_ALIGNMENT_CENTER, 170.0 * s)
	round_stamp(c, Vector2(r.get_center().x, fy - 10.0 * s), 40.0 * s, "CENTRAL PRISON ★ COIMBATORE ★ ", ["GATE", "வாயில்"], s, VIOLET, 0.6)


## A cheque, as Indian banks print them now: the faint safety pattern, the bank's name and branch, the date boxes,
## Pay / Rupees / ₹ written in, OR BEARER, the account number, the signature over "Please sign above", and the band
## of magnetic figures along the bottom.
static func _cheque(c: CanvasItem, r: Rect2, s: float, it: Dictionary, lang: String) -> void:
	Kit.paper(c, r, s, Color(0.86, 0.92, 0.9))
	for i in 46:                                           # the safety pattern: fine waves
		var pts := PackedVector2Array()
		for j in 41:
			var x := r.position.x + r.size.x * j / 40.0
			pts.append(Vector2(x, r.position.y + i * 8.0 * s + sin(j * 0.6 + i * 0.4) * 3.0 * s))
		c.draw_polyline(pts, Color(0.35, 0.6, 0.58, 0.12), maxf(1.0, 0.6 * s))
	c.draw_texture_rect(_blotch_tex(), r, false, Color(1, 1, 1, 0.3))
	_crease(c, Vector2(r.position.x + r.size.x * 0.5, r.position.y), Vector2(r.position.x + r.size.x * 0.5, r.end.y), s)
	var x0 := r.position.x + 24.0 * s
	var x1 := r.end.x - 24.0 * s
	var green := Color(0.06, 0.32, 0.3)
	var lines := t_(it.get("body", ""), lang).split("\n")
	var clean: Array = []
	for l in lines:
		if l.strip_edges() != "":
			clean.append(l.strip_edges())
	var pay := str(clean[0]).substr(str(clean[0]).find(":") + 1).strip_edges() if clean.size() > 0 else ""
	var words := ""
	var amount := ""
	if clean.size() > 1:
		var l1 := str(clean[1])
		words = l1.get_slice("₹", 0).strip_edges().trim_prefix("Rupees ").trim_prefix("ரூபாய் ")
		amount = l1.get_slice("₹", 1).strip_edges() if "₹" in l1 else ""
	var acct := str(clean[2]) if clean.size() > 2 else ""
	for pre in ["A/c ", "கணக்கு: ", "கணக்கு "]:
		acct = acct.trim_prefix(pre)
	var signer := str(clean[clean.size() - 1]) if clean.size() > 3 else ""
	# head: the bank
	var mono := Vector2(x0 + 22.0 * s, r.position.y + 34.0 * s)
	c.draw_circle(mono, 20.0 * s, green)
	text(c, mono + Vector2(-20.0 * s, 5.0 * s), "KN", 13.0 * s, Color(0.9, 0.95, 0.92), 800, HORIZONTAL_ALIGNMENT_CENTER, 40.0 * s)
	text(c, Vector2(x0 + 52.0 * s, r.position.y + 32.0 * s), t_(it.get("from", ""), "en").to_upper(), 17.0 * s, green, 800)
	text(c, Vector2(x0 + 52.0 * s, r.position.y + 48.0 * s), t_(it.get("from", ""), "ta") + "  ·  Gandhipuram Branch, Coimbatore  ·  IFSC KNCB0000412",
		9.5 * s, green, 600)
	text(c, Vector2(x0, r.position.y + 22.0 * s), "VALID FOR THREE MONTHS ONLY", 8.0 * s, green, 600, HORIZONTAL_ALIGNMENT_RIGHT, x1 - x0)
	for i in 8:                                            # the date boxes
		var db := Rect2(x1 - 8 * 22.0 * s + i * 22.0 * s, r.position.y + 30.0 * s, 20.0 * s, 24.0 * s)
		c.draw_rect(db, Color(green, 0.7), false, maxf(1.0, s))
		text(c, db.position + Vector2(0, 21.0 * s), "DDMMYYYY".substr(i, 1), 8.0 * s, Color(green, 0.35), 600, HORIZONTAL_ALIGNMENT_CENTER, db.size.x)
	# Pay ... OR BEARER
	var y := r.position.y + 100.0 * s
	text(c, Vector2(x0, y), "Pay", 13.0 * s, green, 700)
	c.draw_line(Vector2(x0 + 34.0 * s, y + 4.0 * s), Vector2(x1 - 90.0 * s, y + 4.0 * s), Color(green, 0.7), maxf(1.0, s))
	text(c, Vector2(x1 - 84.0 * s, y), "OR BEARER", 10.0 * s, green, 700)
	hand(c, Vector2(x0 + 50.0 * s, y - 2.0 * s), pay, 22.0 * s, PEN, 1)
	y += 44.0 * s
	text(c, Vector2(x0, y), "Rupees" if lang == "en" else "ரூபாய்", 13.0 * s, green, 700)
	c.draw_line(Vector2(x0 + 60.0 * s, y + 4.0 * s), Vector2(x1 - 220.0 * s, y + 4.0 * s), Color(green, 0.7), maxf(1.0, s))
	c.draw_line(Vector2(x0, y + 40.0 * s), Vector2(x1 - 220.0 * s, y + 40.0 * s), Color(green, 0.7), maxf(1.0, s))
	flow(c, Vector2(x0 + 68.0 * s, y - 2.0 * s), words, 19.0 * s, PEN, x1 - 290.0 * s - x0, 36.0 * s, "hand", 2)
	var ab := Rect2(x1 - 200.0 * s, y - 28.0 * s, 200.0 * s, 42.0 * s)
	c.draw_rect(ab, Color(1, 1, 1, 0.35))
	c.draw_rect(ab, Color(green, 0.8), false, maxf(1.0, 1.4 * s))
	text(c, ab.position + Vector2(8.0 * s, 30.0 * s), "₹", 20.0 * s, green, 700)
	hand(c, ab.position + Vector2(30.0 * s, 32.0 * s), amount, 22.0 * s, PEN, 3)
	y += 76.0 * s
	text(c, Vector2(x0, y), "A/c No.", 10.0 * s, green, 700)
	var acb := Rect2(x0 + 50.0 * s, y - 17.0 * s, 210.0 * s, 24.0 * s)
	c.draw_rect(acb, Color(green, 0.7), false, maxf(1.0, s))
	text(c, acb.position + Vector2(10.0 * s, 18.0 * s), "0047 112 5590", 15.0 * s, TYPE, 600)
	text(c, Vector2(x0, y + 22.0 * s), "CTS-2010", 9.0 * s, Color(green, 0.6), 700)
	# the signature
	text(c, Vector2(x1 - 260.0 * s, y - 18.0 * s), ("For " + acct.to_upper()) if lang == "en" else acct, 11.0 * s, green, 700, HORIZONTAL_ALIGNMENT_CENTER, 260.0 * s)
	signature(c, Vector2(x1 - 200.0 * s, y + 26.0 * s), 140.0 * s, "R. Raghavan", PEN, s)
	text(c, Vector2(x1 - 260.0 * s, y + 52.0 * s), signer if signer != "" else "", 10.0 * s, PRINT, 500, HORIZONTAL_ALIGNMENT_CENTER, 260.0 * s)
	text(c, Vector2(x1 - 260.0 * s, y + 66.0 * s), "Please sign above", 9.0 * s, green, 600, HORIZONTAL_ALIGNMENT_CENTER, 260.0 * s)
	# the magnetic band
	var band := Rect2(r.position.x, r.end.y - 38.0 * s, r.size.x, 38.0 * s)
	c.draw_rect(band, Color(1, 1, 1, 0.45))
	var no := {"cheque": "304417", "wage_cheque": "304402"}.get(str(it.get("id", "")), "304390") as String   # (the slip's)
	text(c, Vector2(r.position.x, band.position.y + 26.0 * s), "\" %s \"   641112003 :   004711 \"   29" % no, 17.0 * s, Color(0.1, 0.1, 0.12), 500,
		HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


## A scrap of paper: torn from a pad (the ragged top), its blue lines, folded twice, written in a hurry.
static func _scrap(c: CanvasItem, r: Rect2, s: float, it: Dictionary, lang: String) -> void:
	var col := Color(0.965, 0.955, 0.9)
	var sh := Rect2(r.position + Vector2(0, 8.0 * s), r.size - Vector2(0, 8.0 * s))
	Kit.paper(c, sh, s, col)
	var pts := PackedVector2Array([Vector2(sh.position.x, sh.position.y + 2.0 * s)])
	var rng := RandomNumberGenerator.new()
	rng.seed = _hash(str(it.get("id", "")))
	for i in 31:
		pts.append(Vector2(sh.position.x + sh.size.x * i / 30.0, sh.position.y - rng.randf_range(0.0, 7.0) * s))
	pts.append(Vector2(sh.end.x, sh.position.y + 2.0 * s))
	c.draw_colored_polygon(pts, col)
	c.draw_texture_rect(_blotch_tex(), sh, false, Color(1, 1, 1, 0.45))
	var ly := sh.position.y + 34.0 * s
	while ly < sh.end.y - 10.0 * s:
		c.draw_line(Vector2(sh.position.x + 4.0 * s, ly), Vector2(sh.end.x - 4.0 * s, ly), Color(0.45, 0.6, 0.8, 0.35), maxf(1.0, 0.8 * s))
		ly += 30.0 * s
	_crease(c, Vector2(sh.position.x, sh.get_center().y), Vector2(sh.end.x, sh.get_center().y), s)
	_crease(c, Vector2(sh.get_center().x, sh.position.y), Vector2(sh.get_center().x, sh.end.y), s)
	var y := sh.position.y + 30.0 * s
	if it.has("from"):                                     # (where he read it: a line at the top, smaller)
		y = flow(c, Vector2(sh.position.x + 24.0 * s, y), t_(it["from"], lang), 13.0 * s, PENCIL, sh.size.x - 48.0 * s, 30.0 * s, "hand", 2)
	flow_fit(c, Vector2(sh.position.x + 24.0 * s, y), t_(it.get("body", ""), lang), 21.0 * s, PEN, sh.size.x - 48.0 * s,
		sh.end.y - y - 10.0 * s, "hand", 9, 1.43)


## Any other official paper: its office's letterhead (or the state's, if it's a government one), the title in
## both languages, the body typed, the signer's block, the seal.
static func _official(c: CanvasItem, r: Rect2, s: float, it: Dictionary, lang: String) -> void:
	sheet(c, r, s, PAPER, [0.34, 0.67], [])
	var x0 := r.position.x + 42.0 * s
	var x1 := r.end.x - 42.0 * s
	var y := r.position.y + 50.0 * s
	if it.has("from"):
		text(c, Vector2(r.position.x, y), t_(it["from"], "en").to_upper(), 17.0 * s, NAVY, 800, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		y += 18.0 * s
		text(c, Vector2(r.position.x, y), t_(it["from"], "ta"), 12.0 * s, NAVY, 600, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		y += 12.0 * s
		rule(c, y, x0, x1, s, true, NAVY)
	y = _title(c, r, s, y + 6.0 * s, it.get("title", {}), 20.0) + 30.0 * s
	var sp := split_sign(t_(it.get("body", ""), lang))
	flow_fit(c, Vector2(x0, y), str(sp[0]), 17.0 * s, TYPE, x1 - x0, r.end.y - 180.0 * s - y, "type", 19)
	var fy := r.end.y - 130.0 * s
	if str(sp[1]) != "":
		sign_block(c, Vector2(x1 - 220.0 * s, fy + 50.0 * s), 220.0 * s, str(sp[1]), s, PEN, 12.0)
	if it.get("stamp", false):
		round_stamp(c, Vector2(x0 + 80.0 * s, fy + 50.0 * s), 48.0 * s, "OFFICE SEAL ★ COIMBATORE ★ ", ["SEAL", "முத்திரை"], s, VIOLET, -0.2)


# ==== the forms he signs (tasks.gd "sign": the box he signs in is the caller's, and stays where it is) ====

## Which form it is, by whose it is: the police's register, a bank's slip, a finance company's agreement.
static func form_kind(spec: Dictionary) -> String:
	var h := t_(spec.get("header", ""), "en").to_lower()
	if "police" in h:
		return "register"
	if "bank" in h:
		return "bank"
	return "agreement"


static func _val(spec_field: Array, lang: String) -> String:
	return t_(spec_field[1], lang) if spec_field.size() > 1 else ""


## The form, drawn in r (940 × 600 at 1080 lines), the signing box where the caller has it.
static func sign_form(c: CanvasItem, r: Rect2, spec: Dictionary, lang: String, box: Rect2) -> void:
	var s := r.size.x / 940.0
	match form_kind(spec):
		"register":
			_register(c, r, s, spec, lang, box)
		"bank":
			_bank_slip(c, r, s, spec, lang, box)
		_:
			_agreement(c, r, s, spec, lang, box)


## The bail attendance register: a bound book open at today's page (the stitching down the left), the station's
## head, the columns ruled, the evenings before signed by other men on bail, today's line written in by the
## constable, and the signature cell, his to sign.
static func _register(c: CanvasItem, r: Rect2, s: float, spec: Dictionary, lang: String, box: Rect2) -> void:
	sheet(c, r, s, Color(0.95, 0.93, 0.85), [], [], 1.1, false)
	var gut := Rect2(r.position, Vector2(26.0 * s, r.size.y))   # the binding
	c.draw_rect(gut, Color(0.25, 0.2, 0.15, 0.18))
	for i in int(r.size.y / (22.0 * s)):
		c.draw_line(Vector2(r.position.x + 13.0 * s, r.position.y + (8.0 + i * 22.0) * s), Vector2(r.position.x + 13.0 * s, r.position.y + (18.0 + i * 22.0) * s),
			Color(0.3, 0.25, 0.2, 0.5), maxf(1.0, 1.4 * s))
	var x0 := r.position.x + 48.0 * s
	var x1 := r.end.x - 30.0 * s
	var y := r.position.y + 22.0 * s
	crest(c, Vector2(x0 + 24.0 * s, y + 26.0 * s), 24.0 * s, NAVY, s)
	text(c, Vector2(x0 + 58.0 * s, y + 16.0 * s), "தமிழ்நாடு காவல்துறை  ·  TAMIL NADU POLICE", 12.0 * s, NAVY, 700)
	text(c, Vector2(x0 + 58.0 * s, y + 38.0 * s), t_(spec.get("header", ""), lang), 21.0 * s, NAVY, 800)
	text(c, Vector2(x0 + 58.0 * s, y + 54.0 * s), "Coimbatore City", 11.0 * s, PRINT, 500)
	var form: Variant = spec.get("form", {})
	text(c, Vector2(x0, y + 16.0 * s), t_(form, "ta"), 12.0 * s, PRINT, 700, HORIZONTAL_ALIGNMENT_RIGHT, x1 - x0)
	text(c, Vector2(x0, y + 36.0 * s), t_(form, "en"), 15.0 * s, PRINT, 800, HORIZONTAL_ALIGNMENT_RIGHT, x1 - x0)
	text(c, Vector2(x0, y + 54.0 * s), "Register No. 14  ·  Page 37", 10.5 * s, FINE, 600, HORIZONTAL_ALIGNMENT_RIGHT, x1 - x0)
	y += 70.0 * s
	rule(c, y, x0, x1, s, true, NAVY)
	# the columns: Sl. | Date / Day | Time | Name, Cr. No. | Signature (the signing box's own column)
	var sig_x := box.position.x - 6.0 * s
	var cols := [x0, x0 + 50.0 * s, x0 + 150.0 * s, x0 + 240.0 * s, sig_x, x1]
	var heads := [["Sl.", "வ.எ."], ["Day", "நாள்"], ["Time", "நேரம்"], ["Name · Cr. No.", "பெயர் · குற்ற எண்"], ["Signature", "கையொப்பம்"]]
	var top := y + 10.0 * s
	var hh := 36.0 * s
	c.draw_rect(Rect2(x0, top, x1 - x0, hh), Color(0.2, 0.25, 0.45, 0.1))
	for i in heads.size():
		text(c, Vector2(float(cols[i]) + 6.0 * s, top + 15.0 * s), str(heads[i][1]), 9.5 * s, PRINT, 600)
		text(c, Vector2(float(cols[i]) + 6.0 * s, top + 30.0 * s), str(heads[i][0]), 11.0 * s, PRINT, 700)
	# this evening's values (bail.gd sends Date "Day N" and Time; the story's steps send Day)
	var crime := ""
	var name := ""
	var day := ""
	var time := ""
	for f in spec.get("fields", []):
		var lab := t_(f[0], "en").to_lower()
		if "crime" in lab:
			crime = _val(f, lang)
		elif "name" in lab:
			name = _val(f, lang)
		elif "day" in lab or "date" in lab:
			day = _val(f, lang).trim_prefix("Day ").strip_edges()
		elif "time" in lab:
			time = _val(f, lang)
	var rows_top := top + hh
	var row_h := (box.position.y - 6.0 * s - rows_top) / 3.0
	var others := [["Ravi K.", "388"], ["Selvam P.", "401"], ["Manikandan S.", "377"]]
	var n0 := 112
	for i in 3:                                            # the evenings before: other men, their signatures
		var ry := rows_top + row_h * i
		var o: Array = others[i]
		hand(c, Vector2(float(cols[0]) + 10.0 * s, ry + row_h * 0.62), str(n0 + i), 15.0 * s, PEN, i)
		hand(c, Vector2(float(cols[1]) + 8.0 * s, ry + row_h * 0.62), day if day != "" else "-", 15.0 * s, PEN, i + 3)
		hand(c, Vector2(float(cols[2]) + 8.0 * s, ry + row_h * 0.62), ["6:05 PM", "6:12 PM", "6:31 PM"][i], 15.0 * s, PEN, i + 6)
		hand(c, Vector2(float(cols[3]) + 8.0 * s, ry + row_h * 0.62), "%s · %s" % [o[0], o[1]], 15.0 * s, PEN, i + 9)
		signature(c, Vector2(float(cols[4]) + 40.0 * s, ry + row_h * 0.7), 170.0 * s, str(o[0]), PEN_BLACK, s)
		c.draw_line(Vector2(x0, ry + row_h), Vector2(x1, ry + row_h), RULE, maxf(1.0, s))
	var cy := box.position.y + box.size.y * 0.62           # today's line: written in by the constable
	hand(c, Vector2(float(cols[0]) + 10.0 * s, cy), str(n0 + 3), 16.0 * s, PEN, 1)
	hand(c, Vector2(float(cols[1]) + 8.0 * s, cy), day, 16.0 * s, PEN, 2)
	hand(c, Vector2(float(cols[2]) + 8.0 * s, cy), time if time != "" else "", 16.0 * s, PEN, 3)
	flow(c, Vector2(float(cols[3]) + 8.0 * s, cy - 10.0 * s), "%s · %s" % [name, crime], 16.0 * s, PEN, sig_x - float(cols[3]) - 14.0 * s, 20.0 * s, "hand", 4)
	var bottom := box.end.y + 6.0 * s
	c.draw_line(Vector2(x0, bottom), Vector2(x1, bottom), RULE, maxf(1.0, s))
	for i in range(1, cols.size() - 1):
		c.draw_line(Vector2(float(cols[i]), top), Vector2(float(cols[i]), bottom), RULE, maxf(1.0, s))
	c.draw_rect(Rect2(x0, top, x1 - x0, bottom - top), RULE, false, maxf(1.0, 1.4 * s))
	text(c, Vector2(x0, r.end.y - 14.0 * s), "Accused on bail to sign between 6 and 7 PM daily  ·  ஜாமீனில் உள்ளவர் தினமும் மாலை 6 முதல் 7 மணிக்குள் கையொப்பமிட வேண்டும்",
		10.0 * s, FINE, 500)
	round_stamp(c, Vector2(float(cols[3]) + 150.0 * s, rows_top + row_h * 1.4), 46.0 * s, "NAGAR POLICE STATION ★ COIMBATORE CITY ★ ",
		["S.H.O.", "நகர் கா.நி."], s, VIOLET, 0.4)


## A co-operative bank's slip (a withdrawal, a jewel loan's pledge form): pale green paper, the counterfoil torn
## along its perforation on the left, the bank's monogram and name, the date boxes, each field printed in green
## and filled in in pen, the amount in its box, the account number in its boxes.
static func _bank_slip(c: CanvasItem, r: Rect2, s: float, spec: Dictionary, lang: String, box: Rect2) -> void:
	var green := Color(0.06, 0.33, 0.27)
	Kit.paper(c, r, s, Color(0.9, 0.95, 0.9))
	for i in int(r.size.y / (7.0 * s)):                    # the safety pattern
		var pts := PackedVector2Array()
		for j in 33:
			pts.append(Vector2(r.position.x + r.size.x * j / 32.0, r.position.y + i * 7.0 * s + sin(j * 0.7 + i * 0.5) * 2.5 * s))
		c.draw_polyline(pts, Color(0.3, 0.6, 0.45, 0.08), maxf(1.0, 0.6 * s))
	c.draw_texture_rect(_blotch_tex(), r, false, Color(1, 1, 1, 0.35))
	var cf := 200.0 * s                                     # the counterfoil
	var px := r.position.x + cf
	for i in int(r.size.y / (9.0 * s)):
		c.draw_circle(Vector2(px, r.position.y + (5.0 + i * 9.0) * s), 1.6 * s, Color(0.3, 0.4, 0.35, 0.55))
	c.draw_rect(Rect2(r.position, Vector2(r.size.x, 8.0 * s)), green)
	var fields: Array = spec.get("fields", [])
	var cx := r.position.x + 18.0 * s
	text(c, Vector2(cx, r.position.y + 38.0 * s), "COUNTERFOIL", 11.0 * s, green, 800)
	text(c, Vector2(cx, r.position.y + 54.0 * s), "அடிச்சீட்டு", 10.0 * s, green, 600)
	var fy := r.position.y + 94.0 * s
	for f in fields.slice(0, 4):
		text(c, Vector2(cx, fy), t_(f[0], lang), 10.0 * s, green, 600)
		dots(c, Vector2(cx, fy + 26.0 * s), Vector2(px - 16.0 * s, fy + 26.0 * s), s, Color(green, 0.5))
		hand(c, Vector2(cx + 4.0 * s, fy + 22.0 * s), _val(f, lang).substr(0, 18), 14.0 * s, PEN, _hash(_val(f, lang)))
		fy += 50.0 * s
	# the slip itself
	var x0 := px + 28.0 * s
	var x1 := r.end.x - 30.0 * s
	var mono := Vector2(x0 + 26.0 * s, r.position.y + 50.0 * s)
	c.draw_circle(mono, 24.0 * s, green)
	c.draw_arc(mono, 19.0 * s, 0.0, TAU, 40, Color(0.95, 0.97, 0.92, 0.8), 1.2 * s, true)
	var initials := ""
	for w in t_(spec.get("header", ""), "en").replace("-", " ").split(" ", false):
		if initials.length() < 2 and w.length() > 0 and w.unicode_at(0) < 128 and w[0] == w[0].to_upper():
			initials += w.substr(0, 1)
	text(c, mono + Vector2(-24.0 * s, 5.0 * s), initials, 14.0 * s, Color(0.95, 0.97, 0.92), 800, HORIZONTAL_ALIGNMENT_CENTER, 48.0 * s)
	text(c, Vector2(x0 + 60.0 * s, r.position.y + 46.0 * s), t_(spec.get("header", ""), "en").to_upper(), 20.0 * s, green, 800)
	text(c, Vector2(x0 + 60.0 * s, r.position.y + 66.0 * s), t_(spec.get("header", ""), "ta") + "  ·  Gandhipuram Branch, Coimbatore", 11.0 * s, green, 600)
	for i in 8:                                            # the date boxes
		var db := Rect2(x1 - (8 - i) * 22.0 * s, r.position.y + 28.0 * s, 20.0 * s, 24.0 * s)
		c.draw_rect(db, Color(green, 0.7), false, maxf(1.0, s))
		text(c, db.position + Vector2(0, 34.0 * s), "DDMMYYYY".substr(i, 1), 8.0 * s, Color(green, 0.55), 600, HORIZONTAL_ALIGNMENT_CENTER, db.size.x)
	var form: Variant = spec.get("form", {})
	var fw := maxf(width_of(t_(form, "en"), 13.0 * s, 800), width_of(t_(form, "ta"), 11.0 * s, 700)) + 28.0 * s
	var fb := Rect2(x1 - fw, r.position.y + 74.0 * s, fw, 40.0 * s)
	c.draw_rect(fb, green)
	text(c, fb.position + Vector2(0, 17.0 * s), t_(form, "en"), 13.0 * s, Color(0.95, 0.97, 0.92), 800, HORIZONTAL_ALIGNMENT_CENTER, fw)
	text(c, fb.position + Vector2(0, 33.0 * s), t_(form, "ta"), 11.0 * s, Color(0.95, 0.97, 0.92), 700, HORIZONTAL_ALIGNMENT_CENTER, fw)
	var y := r.position.y + 150.0 * s
	var lab_w := 150.0 * s
	for f in fields:
		if y > box.position.y - 20.0 * s:
			break
		var val := _val(f, lang)
		text(c, Vector2(x0, y), t_(f[0], lang), 12.0 * s, green, 700)
		if val.begins_with("₹"):                            # the amount, in its box
			var ab := Rect2(x0 + lab_w, y - 26.0 * s, 230.0 * s, 38.0 * s)
			c.draw_rect(ab, Color(1, 1, 1, 0.5))
			c.draw_rect(ab, Color(green, 0.9), false, maxf(1.0, 1.5 * s))
			text(c, ab.position + Vector2(10.0 * s, 28.0 * s), "₹", 20.0 * s, green, 700)
			hand(c, ab.position + Vector2(34.0 * s, 29.0 * s), val.trim_prefix("₹") + "/-", 21.0 * s, PEN, 3)
			y += 50.0 * s
			continue
		var digits := val.replace(" ", "")
		if digits.is_valid_int() and digits.length() >= 6:  # an account number: a box for each figure
			for i in digits.length():
				var db := Rect2(x0 + lab_w + i * 22.0 * s, y - 20.0 * s, 20.0 * s, 26.0 * s)
				c.draw_rect(db, Color(green, 0.7), false, maxf(1.0, s))
				hand(c, db.position + Vector2(5.0 * s, 21.0 * s), digits.substr(i, 1), 16.0 * s, PEN, i)
			y += 42.0 * s
			continue
		dots(c, Vector2(x0 + lab_w, y + 4.0 * s), Vector2(x1, y + 4.0 * s), s, Color(green, 0.55))
		hand(c, Vector2(x0 + lab_w + 6.0 * s, y), val, 18.0 * s, PEN, _hash(val))
		y += 40.0 * s
	text(c, Vector2(box.position.x, box.end.y + 20.0 * s), t_(spec.get("sign_label", {"en": "Signature", "ta": "கையொப்பம்"}), lang), 11.0 * s, green, 700,
		HORIZONTAL_ALIGNMENT_CENTER, box.size.x)
	var seal := t_(spec.get("seal", {"en": "BANK SEAL"}), "en")
	round_stamp(c, Vector2(r.position.x + 110.0 * s, r.end.y - 84.0 * s), 46.0 * s, "KOVAI NAGAR CO-OP BANK ★ GANDHIPURAM ★ ",
		[seal.get_slice(" ", 0), "வங்கி"], s, VIOLET, -0.4)
	text(c, Vector2(x0, r.end.y - 16.0 * s), "For bank use: Token No. ........  Passed by ........  Cashier ........", 10.0 * s, Color(green, 0.75), 600)


## A finance company's agreement: the stamp duty franked in red at the top, the company's letterhead, the
## agreement's title in both languages, the terms typed into the printed form, the fine print as the grey lines it
## is to everyone who signs it, the borrower's box and a witness.
static func _agreement(c: CanvasItem, r: Rect2, s: float, spec: Dictionary, lang: String, box: Rect2) -> void:
	sheet(c, r, s, PAPER_WHITE, [], [], 0.6, false)
	var blue := Color(0.1, 0.22, 0.5)
	var x0 := r.position.x + 40.0 * s
	var x1 := r.end.x - 40.0 * s
	var y := r.position.y + 46.0 * s
	text(c, Vector2(x0, y), t_(spec.get("header", ""), "en").to_upper(), 24.0 * s, blue, 800)
	text(c, Vector2(x0, y + 20.0 * s), t_(spec.get("header", ""), "ta") + "  ·  Vehicle loans  ·  Avinashi Road, Coimbatore", 11.0 * s, blue, 600)
	box_stamp(c, Vector2(x1 - 90.0 * s, y - 4.0 * s), ["STAMP DUTY PAID", "₹ 100.00", "FRANKED"], s, RED, 0.06, 12.0)
	y += 34.0 * s
	rule(c, y, x0, x1, s, true, blue)
	var form: Variant = spec.get("form", {})
	y += 30.0 * s
	text(c, Vector2(r.position.x, y), t_(form, "ta"), 14.0 * s, PRINT, 700, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	y += 22.0 * s
	text(c, Vector2(r.position.x, y), t_(form, "en"), 18.0 * s, PRINT, 800, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	y += 14.0 * s
	text(c, Vector2(r.position.x, y), "(Loan-cum-Hypothecation)  ·  Agreement No. KTF/%d" % (20000 + _hash(t_(form, "en")) % 9000), 10.0 * s, FINE, 500,
		HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	y += 30.0 * s
	var lab_w := 160.0 * s
	var i := 1
	for f in spec.get("fields", []):
		text(c, Vector2(x0, y), "%d.  %s" % [i, t_(f[0], lang)], 12.0 * s, PRINT, 700)
		y = flow(c, Vector2(x0 + lab_w, y), _val(f, lang), 15.0 * s, TYPE, x1 - x0 - lab_w, 20.0 * s, "type", i, 500) + 10.0 * s
		c.draw_line(Vector2(x0, y - 12.0 * s), Vector2(x1, y - 12.0 * s), Color(RULE, 0.35), maxf(1.0, 0.8 * s))
		i += 1
	y += 6.0 * s                                           # the fine print, as it reads to him: grey lines
	var fx1 := box.position.x - 30.0 * s
	while y < box.end.y - 4.0 * s:
		var w := (fx1 - x0) * (0.6 + 0.4 * float((_hash(str(y)) % 10)) / 10.0)
		c.draw_rect(Rect2(x0, y - 4.0 * s, w, 3.0 * s), Color(0.4, 0.4, 0.42, 0.22))
		y += 9.0 * s
	text(c, Vector2(box.position.x, box.end.y + 20.0 * s), t_(spec.get("sign_label", {"en": "Signature", "ta": "கையொப்பம்"}), lang), 11.0 * s, PRINT, 700,
		HORIZONTAL_ALIGNMENT_CENTER, box.size.x)
	text(c, Vector2(x0, r.end.y - 30.0 * s), "Witness / சாட்சி:", 11.0 * s, FINE, 600)
	signature(c, Vector2(x0 + 110.0 * s, r.end.y - 34.0 * s), 110.0 * s, "Ganesh R. (sales)", PEN, s)
	text(c, Vector2(x0, r.end.y - 12.0 * s), "Terms and conditions overleaf form part of this agreement.", 9.5 * s, FINE, 500)
