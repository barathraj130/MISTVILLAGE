extends RefCounted
## Karthik's phone as it looks (phone.gd, and the alarm in tasks.gd "ready"): a slim Android handset, graphite with
## a lit rim, a punch-hole camera, rounded glass; the status bar (the time, the signal, 4G, the battery); a dusk
## wallpaper of misty hills; rounded cards, pill buttons. Drawing only: what is where to tap stays with the caller.

const Hud := preload("res://scripts/ui/hud_style.gd")

const BODY := Color(0.11, 0.115, 0.13)
const RIM := Color(0.42, 0.44, 0.48)
const DARK_BG := Color(0.055, 0.06, 0.075)
const CARD := Color(0.13, 0.14, 0.17)
const CARD_HI := Color(0.17, 0.18, 0.22)
const FG := Color(0.95, 0.95, 0.97)
const DIM := Color(0.62, 0.64, 0.7)
const ACCENT := Color(0.45, 0.7, 1.0)
const GREEN := Color(0.16, 0.66, 0.38)
const RED := Color(0.9, 0.27, 0.24)
const RADIUS := 36.0


static func rr(c: CanvasItem, r: Rect2, col: Color, radius: float, border := Color(0, 0, 0, 0), bw := 0.0) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(radius))
	sb.corner_detail = 10
	sb.anti_aliasing = true
	if bw > 0.0:
		sb.border_color = border
		sb.set_border_width_all(int(maxf(bw, 1.0)))
	c.draw_style_box(sb, r)


## A rounded rectangle filled with a gradient from top to bottom (its corners as round as the glass's).
static func rr_grad(c: CanvasItem, r: Rect2, radius: float, cols: Array) -> void:
	radius = minf(radius, minf(r.size.x, r.size.y) * 0.5 - 1.0)
	var pts := PackedVector2Array()
	var vc := PackedColorArray()
	var corners := [[Vector2(r.end.x - radius, r.position.y + radius), -PI * 0.5], [Vector2(r.end.x - radius, r.end.y - radius), 0.0],
		[Vector2(r.position.x + radius, r.end.y - radius), PI * 0.5], [Vector2(r.position.x + radius, r.position.y + radius), PI]]
	for cn in corners:
		for k in 7:
			var a: float = float(cn[1]) + PI * 0.5 * k / 6.0
			var p: Vector2 = cn[0] + Vector2.from_angle(a) * radius
			pts.append(p)
			vc.append(_ramp(cols, (p.y - r.position.y) / r.size.y))
	c.draw_polygon(pts, vc)


static func _ramp(cols: Array, f: float) -> Color:
	f = clampf(f, 0.0, 1.0) * (cols.size() - 1)
	var i := mini(int(f), cols.size() - 2)
	return (cols[i] as Color).lerp(cols[i + 1], f - i)


## The handset: its shadow, the graphite body and lit rim, the side keys, the black glass (returned: where the
## screen's light is), the punch-hole camera.
static func body(c: CanvasItem, r: Rect2) -> Rect2:
	rr(c, Rect2(r.position + Vector2(8, 14), r.size), Color(0, 0, 0, 0.32), RADIUS + 4.0)
	rr(c, Rect2(r.end.x - 1.0, r.position.y + r.size.y * 0.2, 4.0, 46.0), RIM.darkened(0.2), 2.0)      # power
	rr(c, Rect2(r.end.x - 1.0, r.position.y + r.size.y * 0.32, 4.0, 74.0), RIM.darkened(0.2), 2.0)     # volume
	rr(c, r, BODY, RADIUS, RIM, 2.0)
	var glass := r.grow(-7.0)
	rr(c, glass, Color(0.01, 0.01, 0.015), RADIUS - 6.0)
	return glass


static func camera_hole(c: CanvasItem, glass: Rect2) -> void:
	var p := Vector2(glass.get_center().x, glass.position.y + 15.0)
	c.draw_circle(p, 6.0, Color(0.0, 0.0, 0.0))
	c.draw_circle(p + Vector2(-1.5, -1.5), 1.6, Color(0.25, 0.3, 0.45, 0.8))


## The dusk wallpaper: deep blue into a warm haze, the Nilgiri hills in mist layer behind layer.
static func wallpaper(c: CanvasItem, glass: Rect2) -> void:
	rr_grad(c, glass, RADIUS - 6.0, [Color(0.07, 0.1, 0.22), Color(0.16, 0.22, 0.38), Color(0.55, 0.42, 0.45), Color(0.86, 0.6, 0.45)])
	c.draw_circle(Vector2(glass.position.x + glass.size.x * 0.7, glass.position.y + glass.size.y * 0.62), 26.0, Color(1, 0.86, 0.6, 0.55))
	var layers := [[0.6, Color(0.3, 0.3, 0.42, 0.75), 0.9], [0.7, Color(0.2, 0.22, 0.33, 0.85), 1.7], [0.8, Color(0.12, 0.14, 0.22, 0.95), 2.6]]
	for L in layers:
		var top: float = glass.position.y + glass.size.y * float(L[0])
		var pts := PackedVector2Array()
		var n := 24
		for i in n + 1:
			var x := glass.position.x + glass.size.x * i / n
			pts.append(Vector2(x, top + sin(i * 0.55 + float(L[2])) * 14.0 + sin(i * 1.3 + float(L[2]) * 2.0) * 6.0))
		pts.append(Vector2(glass.end.x, glass.end.y - RADIUS * 0.75))
		pts.append(Vector2(glass.position.x, glass.end.y - RADIUS * 0.75))
		c.draw_colored_polygon(pts, L[1])
		c.draw_rect(Rect2(Vector2(glass.position.x, top + 18.0), Vector2(glass.size.x, 10.0)), Color(0.85, 0.85, 0.95, 0.06))   # (mist)
	rr_grad(c, Rect2(glass.position.x, glass.end.y - RADIUS * 1.5, glass.size.x, RADIUS * 1.5), RADIUS - 6.0,
		[Color(0.12, 0.14, 0.22, 0.95), Color(0.1, 0.11, 0.18, 1.0)])


## The status bar: the time on the left; the signal, 4G and the battery on the right (dark on a light app).
static func status(c: CanvasItem, glass: Rect2, time: String, light := true, extra := "") -> void:
	var col := FG if light else Color(0.12, 0.12, 0.14)
	var y := glass.position.y + 21.0
	Hud.text(c, Vector2(glass.position.x + 22.0, y), time, 12.0, col, 600)
	var x := glass.end.x - 22.0
	rr(c, Rect2(x - 20.0, y - 10.0, 20.0, 10.0), Color(0, 0, 0, 0), 2.5, Color(col, 0.8), 1.0)        # the battery
	rr(c, Rect2(x - 18.0, y - 8.0, 13.0, 6.0), col, 1.5)
	c.draw_rect(Rect2(x, y - 7.0, 2.0, 4.0), Color(col, 0.8))
	x -= 28.0
	Hud.text(c, Vector2(x - 16.0, y), "4G", 9.0, col, 700)
	x -= 22.0
	for b in 4:                                            # the signal
		c.draw_rect(Rect2(x - 16.0 + b * 4.5, y - 3.0 - b * 2.5, 3.0, 3.0 + b * 2.5), Color(col, 1.0 if b < 3 else 0.35))
	if extra != "":
		Hud.text(c, Vector2(glass.get_center().x + 14.0, y), extra, 11.0, Color(col, 0.85), 600)


## The navigation pill at the bottom (tap: back).
static func nav(c: CanvasItem, r: Rect2, light := true) -> void:
	var col := Color(1, 1, 1, 0.75) if light else Color(0.1, 0.1, 0.12, 0.6)
	rr(c, Rect2(r.get_center() - Vector2(36, 2.5), Vector2(72, 5)), col, 2.5)


## An app icon: a rounded square, lit from above, its glyph drawn by the caller.
static func icon(c: CanvasItem, r: Rect2, col: Color) -> void:
	rr(c, Rect2(r.position + Vector2(0, 3), r.size), Color(0, 0, 0, 0.3), r.size.x * 0.28)
	rr_grad(c, r, r.size.x * 0.26, [col.lightened(0.22), col, col.darkened(0.18)])


## A pill button (filled, or a quiet outline), its label centred.
static func pill(c: CanvasItem, r: Rect2, label: String, col: Color, filled := true, size := 16.0, txt := Color.WHITE) -> void:
	if filled:
		rr(c, r, col, r.size.y * 0.5)
	else:
		rr(c, r, Color(col, 0.12), r.size.y * 0.5, Color(col, 0.6), 1.5)
	Hud.text(c, Vector2(r.position.x, r.get_center().y + size * 0.36), label, size, txt if filled else col, 700, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


## A round action (call answer / decline, alarm stop / snooze): a filled circle with its glyph, a soft halo.
static func round_button(c: CanvasItem, centre: Vector2, radius: float, col: Color, glyph: String, halo := 0.0) -> void:
	if halo > 0.0:
		c.draw_circle(centre, radius + 8.0 + halo * 10.0, Color(col, 0.18 * (1.0 - halo * 0.5)))
	c.draw_circle(centre, radius, col)
	var w := Color(1, 1, 1, 0.95)
	match glyph:
		"phone", "hangup":                                  # a handset, tilted as on every phone's button
			var xf := Transform2D(-PI * 0.25 if glyph == "phone" else PI * 0.5, centre)
			var q := radius * 0.5
			var line := PackedVector2Array()
			for k in 11:
				line.append(xf * (Vector2.from_angle(PI * 0.62 + PI * 0.76 * k / 10.0) * q * 0.9 + Vector2(q * 0.35, 0)))
			c.draw_polyline(line, w, radius * 0.2, true)
			for e in [line[0], line[line.size() - 1]]:
				c.draw_circle(e, radius * 0.17, w)
		"alarm_off":                                        # a bell
			var pts := PackedVector2Array()
			var bw := radius * 0.42
			for k in 9:                                     # (the dome)
				pts.append(centre + Vector2(-cos(PI * k / 8.0) * bw * 0.72, -sin(PI * k / 8.0) * bw * 0.9 - bw * 0.05))
			pts.append(centre + Vector2(bw * 0.78, bw * 0.45))
			pts.append(centre + Vector2(bw * 1.05, bw * 0.62))
			pts.append(centre + Vector2(-bw * 1.05, bw * 0.62))
			pts.append(centre + Vector2(-bw * 0.78, bw * 0.45))
			c.draw_colored_polygon(pts, w)
			c.draw_circle(centre + Vector2(0, bw * 0.86), bw * 0.2, w)
			c.draw_circle(centre + Vector2(0, -bw * 0.98), bw * 0.13, w)
		"zz":
			Hud.text(c, Vector2(centre.x - radius, centre.y + radius * 0.22), "Zz", radius * 0.62, w, 800, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0)


## Initials in a coloured circle (a contact, a caller).
static func avatar(c: CanvasItem, centre: Vector2, radius: float, name: String, col := Color(0.35, 0.45, 0.7)) -> void:
	c.draw_circle(centre, radius, col)
	var ini := ""
	for w in name.replace("(", " ").split(" ", false):
		if ini.length() < 2 and w.length() > 0 and w.unicode_at(0) > 64:
			if w.unicode_at(0) > 0x0B80:                     # (Tamil: the first letter alone)
				ini = w.left(1) if ini == "" else ini
				break
			ini += w.left(1).to_upper()
	if ini == "":
		ini = "?"
	Hud.text(c, Vector2(centre.x - radius, centre.y + radius * 0.3), ini, radius * 0.8, Color.WHITE, 700, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0)


## Someone not in his contacts: the grey head-and-shoulders.
static func silhouette(c: CanvasItem, centre: Vector2, radius: float) -> void:
	c.draw_circle(centre, radius, Color(0.42, 0.45, 0.52))
	var w := Color(0.85, 0.87, 0.9)
	c.draw_circle(centre + Vector2(0, -radius * 0.18), radius * 0.3, w)
	var pts := PackedVector2Array()
	for k in 13:
		var a := PI + PI * k / 12.0
		pts.append(centre + Vector2(cos(a) * radius * 0.56, radius * 0.62 + sin(a) * radius * 0.42))
	c.draw_colored_polygon(pts, w)


## A colour for a name, always the same one.
static func name_col(name: String) -> Color:
	var h := 0
	for i in name.length():
		h = (h * 31 + name.unicode_at(i)) % 360
	return Color.from_hsv(h / 360.0, 0.45, 0.72)


## An app's coloured header, from the top of the glass down to y (its top corners round with the glass).
static func header(c: CanvasItem, glass: Rect2, y: float, col: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.corner_radius_top_left = int(RADIUS - 6.0)
	sb.corner_radius_top_right = int(RADIUS - 6.0)
	sb.corner_detail = 10
	sb.anti_aliasing = true
	c.draw_style_box(sb, Rect2(glass.position, Vector2(glass.size.x, y - glass.position.y)))
