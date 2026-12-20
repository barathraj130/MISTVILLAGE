extends CanvasLayer
const Prof := preload("res://scripts/drive/prof.gd")
const UI := preload("res://scripts/ui/hud_style.gd")
## The city map (data: tools/citygen/mapdata.py → assets/city/map.bin).
##   minimap   bottom-left, heading-up (N: north-up), ~600 m across, roads by class on a dark ground, water, your
##             arrow, a north mark, the destination (green) and its distance, and the road you're on (the map's
##             own road names: the nearest within 60 m)
##   full map  Tab opens / closes (Esc closes), as in the main game: the whole city, north-up; mouse wheel zooms at the pointer, drag pans,
##             right-click sets a destination pin (right-click it again to clear), road names when zoomed in
## Drawn as vectors, in buckets of 1 km so the minimap only draws what is near you.

const PATH := "res://assets/city/map.bin"
const CELL := 1000.0
const STYLE := {          # class → [colour, width in metres, min width in pixels] (hud_style.gd: muted, on dark)
	"motorway": [Color(0.86, 0.64, 0.32), 16.0, 3.0], "trunk": [Color(0.86, 0.64, 0.32), 14.0, 3.0],
	"primary": [Color(0.8, 0.68, 0.45), 11.0, 2.4], "secondary": [Color(0.72, 0.68, 0.58), 9.5, 2.0],
	"tertiary": [Color(0.6, 0.61, 0.62), 8.0, 1.6], "unclassified": [Color(0.46, 0.47, 0.49), 7.0, 1.2],
	"residential": [Color(0.42, 0.43, 0.45), 6.5, 1.0], "living_street": [Color(0.4, 0.41, 0.43), 5.5, 1.0],
	"service": [Color(0.33, 0.34, 0.36), 5.0, 0.8], "track": [Color(0.36, 0.33, 0.29), 3.5, 0.8],
	"footway": [Color(0.3, 0.3, 0.31), 2.2, 0.6]}
const ORDER := ["footway", "track", "service", "living_street", "residential", "unclassified", "tertiary", "secondary",
	"primary", "trunk", "motorway"]
const BG := Color(0.105, 0.11, 0.12)
const WATER := Color(0.14, 0.22, 0.3)
const DEST := Color(0.42, 0.82, 0.55)                  # the destination: green, the way to go (hud_style.gd)

var target: Node3D                         # whose position and heading the map follows
var classes: Array = []
var bounds := Rect2()
var cells := {}                            # Vector2i → {class: PackedVector2Array of segment pairs}
var all_segs := {}                         # class → PackedVector2Array (full map)
var bridge_segs := PackedVector2Array()
var water: Array = []                      # PackedVector2Array polygons
var labels: Array = []                     # [Vector2 pos, angle, class, text]
var pin = null                             # Vector2 destination, or null
var traffic: Node                          # city_traffic.gd: its road graph finds the way to the pin (gps_path)
var route := PackedVector2Array()          # the way to the pin, drawn on both maps (worked out every 2 s)
var _route_t := 0.0
var _route_pin = null
const ROUTE := Color(0.25, 0.65, 1.0)
var full_open := false

var mini: Control                          # (drawn into _vp)
var mini_show: Control                     # the disc on the screen
var _vp: SubViewport
var _dist := ""
var full: Control
var _zoom := 0.04                          # full map: pixels per metre
var _centre := Vector2.ZERO                # full map: world point at the centre of the screen
var _dragging := false
var _font: Font
var _ui := 1.0                             # text and marker scale (follows the minimap size)
var north_up := false                      # N: the minimap north-up instead of turning with you
var road_here := ""                        # the road you're on (its name on the map), for the HUD too
var _road_t := 0.0


func _ready() -> void:
	layer = 5
	_font = UI.font(500)
	classes = (JSON.parse_string(FileAccess.get_file_as_string("res://assets/city/index.json")) as Dictionary)["classes"]
	_load()
	_vp = SubViewport.new()                       # (the map is drawn here, then shown as a disc: round, as the big games have it)
	_vp.disable_3d = true
	_vp.transparent_bg = true
	_vp.size = Vector2i(280, 280)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	mini = Control.new()
	mini.name = "Minimap"
	mini.position = Vector2.ZERO
	mini.size = Vector2(280, 280)
	mini.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mini.draw.connect(_draw_mini)
	_vp.add_child(mini)
	mini_show = Control.new()
	mini_show.name = "MinimapDisc"
	mini_show.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mini_show.draw.connect(_draw_disc)
	add_child(mini_show)
	full = Control.new()
	full.name = "FullMap"
	full.set_anchors_preset(Control.PRESET_FULL_RECT)
	full.visible = false
	full.clip_contents = true
	full.draw.connect(_draw_full)
	full.gui_input.connect(_full_input)
	add_child(full)


func _load() -> void:
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null or f.get_buffer(4).get_string_from_ascii() != "CMAP":
		push_warning("city map missing: run tools/citygen/mapdata.py")
		return
	var b := f.get_buffer(16).to_float32_array()
	bounds = Rect2(b[0], b[1], b[2] - b[0], b[3] - b[1])
	for _r in f.get_32():
		var cid := f.get_8()
		var fl := f.get_8()
		var n := f.get_16()
		var p := f.get_buffer(n * 8).to_float32_array()
		var cls: String = classes[cid] if cid < classes.size() else "residential"
		if not all_segs.has(cls):
			all_segs[cls] = PackedVector2Array()
		for i in n - 1:
			var a := Vector2(p[i * 2], p[i * 2 + 1])
			var c := Vector2(p[i * 2 + 2], p[i * 2 + 3])
			all_segs[cls].append_array([a, c])
			if fl & 1:
				bridge_segs.append_array([a, c])
			var k := Vector2i(floori((a.x + c.x) * 0.5 / CELL), floori((a.y + c.y) * 0.5 / CELL))
			if not cells.has(k):
				cells[k] = {}
			if not cells[k].has(cls):
				cells[k][cls] = PackedVector2Array()
			cells[k][cls].append_array([a, c])
	for _w in f.get_32():
		var n := f.get_16()
		var p := f.get_buffer(n * 8).to_float32_array()
		var poly := PackedVector2Array()
		for i in n:
			poly.append(Vector2(p[i * 2], p[i * 2 + 1]))
		if Geometry2D.triangulate_polygon(poly).size() > 0:
			water.append(poly)
	for _l in f.get_32():
		var v := f.get_buffer(12).to_float32_array()
		var cid := f.get_8()
		var ln := f.get_16()
		labels.append([Vector2(v[0], v[1]), v[2], cid, f.get_buffer(ln).get_string_from_utf8()])
	_centre = bounds.get_center()


func _process(_dt: float) -> void:
	var _p0 := Time.get_ticks_usec()
	_process_timed(_dt)
	Prof.add("map", _p0)


func _process_timed(_dt: float) -> void:
	_route_t -= _dt
	if pin == null:
		route = PackedVector2Array()
		_route_pin = null
	elif traffic and target and (_route_t <= 0.0 or _route_pin != pin):
		_route_t = 2.0
		_route_pin = pin
		route = traffic.gps_path(target.global_position, pin)
	# a quarter of the screen height, whatever the window and display scale
	var h := get_viewport().get_visible_rect().size.y
	var side := clampf(h * 0.27, 200.0, 600.0)
	mini.size = Vector2(side, side)
	if _vp.size != Vector2i(int(side), int(side)):
		_vp.size = Vector2i(int(side), int(side))
	mini_show.size = Vector2(side, side + 40.0 * side / 280.0)
	mini_show.position = Vector2(h * 0.03, h - mini_show.size.y - h * 0.025)
	mini_show.visible = mini.visible and not full_open
	_ui = side / 280.0
	_road_t -= _dt
	if target and _road_t <= 0.0:
		_road_t = 0.5
		var _p1 := Time.get_ticks_usec()
		road_here = _road_name(Vector2(target.global_position.x, target.global_position.z))
		Prof.add("road_name", _p1)
	if target and not full_open:
		mini.queue_redraw()
		mini_show.queue_redraw()


## The name of the nearest named road within 60 m (the map's own labels, from OpenStreetMap), or "".
func _road_name(at: Vector2) -> String:
	var best := ""
	var bd := 60.0
	for l in labels:
		var d: float = (l[0] as Vector2).distance_to(at)
		if d < bd:
			bd = d
			best = l[3]
	return best


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_TAB or (e.keycode == KEY_ESCAPE and full_open):
			toggle()
			get_viewport().set_input_as_handled()
		elif e.keycode == KEY_N and not full_open:
			north_up = not north_up


func toggle() -> void:
	full_open = not full_open
	full.visible = full_open
	mini.visible = not full_open
	if full_open:
		if target:
			_centre = Vector2(target.global_position.x, target.global_position.z)
		_zoom = 0.12
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		full.queue_redraw()


func _heading() -> float:
	"""the direction the target faces, as an angle on the map (x east, y = world z south)"""
	var f: Vector3 = target.call("forward") if target.has_method("forward") else -target.global_transform.basis.z
	return atan2(f.z, f.x)


func _draw_roads(c: Control, segs_by_class: Dictionary, ppm: float) -> void:
	for cls in ORDER:
		if not segs_by_class.has(cls):
			continue
		var st: Array = STYLE.get(cls, STYLE["residential"])
		var w := maxf(float(st[1]), float(st[2]) / ppm)
		c.draw_multiline(segs_by_class[cls], BG.darkened(0.45), w + 1.6 / ppm)
	for cls in ORDER:
		if not segs_by_class.has(cls):
			continue
		var st: Array = STYLE.get(cls, STYLE["residential"])
		c.draw_multiline(segs_by_class[cls], st[0], maxf(float(st[1]), float(st[2]) / ppm))


func _arrow(c: Control, at: Vector2, ang: float, size: float) -> void:
	var d := Vector2.from_angle(ang)
	var s := d.orthogonal()
	var pts := PackedVector2Array([at + d * size, at - d * size * 0.6 + s * size * 0.65, at - d * size * 0.3,
		at - d * size * 0.6 - s * size * 0.65])
	c.draw_colored_polygon(pts, UI.INK)
	pts.append(pts[0])
	c.draw_polyline(pts, Color(0.05, 0.05, 0.06), maxf(2.0, size * 0.16), true)


func _draw_mini() -> void:
	var _p0 := Time.get_ticks_usec()
	_draw_mini_timed()
	Prof.add("minimap_draw", _p0)


func _draw_mini_timed() -> void:
	var sz := mini.size
	var mid := sz * 0.5
	var k := _ui * 280.0 / 300.0                          # (≈ the 1080p scale, from the minimap's size)
	mini.draw_rect(Rect2(Vector2.ZERO, sz), BG)
	if target == null:
		return
	var me := Vector2(target.global_position.x, target.global_position.z)
	var face := _heading()
	var head := -PI * 0.5 if north_up else face
	var ppm := sz.x / 600.0
	# heading-up: rotate the world so the direction we face points up the screen
	var off := -me
	var near := {}
	var kc := Vector2i(floori(me.x / CELL), floori(me.y / CELL))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var kk := kc + Vector2i(dx, dz)
			if not cells.has(kk):
				continue
			for cls in cells[kk]:
				if not near.has(cls):
					near[cls] = PackedVector2Array()
				near[cls].append_array(cells[kk][cls])
	mini.draw_set_transform_matrix(Transform2D(-head - PI * 0.5, Vector2(ppm, ppm), 0.0, mid) * Transform2D(0.0, off))
	for poly in water:
		if (poly[0] - me).length() < 3000.0:
			mini.draw_colored_polygon(poly, WATER)
	_draw_roads(mini, near, ppm)
	if route.size() > 1:
		mini.draw_polyline(route, Color(ROUTE, 0.9), 6.0 * k / ppm, true)
	if pin != null:
		mini.draw_circle(pin, 10.0 / ppm, Color(DEST, 0.35))
		mini.draw_circle(pin, 5.5 / ppm, DEST)
	mini.draw_set_transform_matrix(Transform2D())
	_arrow(mini, mid, face - head - PI * 0.5, 14.0 * _ui)
	var dist := ""
	if pin != null:
		var d: float = (pin - me).length()
		var dir: Vector2 = (pin - me).normalized().rotated(-head - PI * 0.5)
		if d * ppm > sz.x * 0.5 - 14.0 * _ui:                # off the map: a chevron on the rim, pointing at it
			var e := mid + dir * (sz.x * 0.5 - 14.0 * _ui)
			var o := dir.orthogonal()
			mini.draw_colored_polygon(PackedVector2Array([e + dir * 8.0 * _ui, e - dir * 5.0 * _ui + o * 7.0 * _ui,
				e - dir * 5.0 * _ui - o * 7.0 * _ui]), DEST)
		dist = "%.1f km" % (d / 1000.0) if d > 950.0 else "%d m" % (int(d / 10.0) * 10)
	_dist = dist


## The minimap on the screen: the map as a disc, a dark rim with the compass round it (N, and E S W small), your
## arrow at the centre (drawn with the map), the road you're on and the distance to the pin in a pill under it.
func _draw_disc() -> void:
	var side := mini.size.x
	var k := _ui
	var c := Vector2(side * 0.5, side * 0.5)
	var rad := side * 0.5 - 4.0 * k
	var c2 := mini_show
	c2.draw_circle(c + Vector2(0, 5.0 * k), rad + 6.0 * k, Color(0, 0, 0, 0.3))
	c2.draw_circle(c, rad + 4.0 * k, Color(0.05, 0.05, 0.06, 0.92))
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 64:
		var d := Vector2.from_angle(TAU * i / 64.0)
		pts.append(c + d * rad)
		uvs.append(Vector2(0.5, 0.5) + d * rad / side)
	c2.draw_colored_polygon(pts, Color.WHITE, uvs, _vp.get_texture())
	c2.draw_arc(c, rad, 0.0, TAU, 96, Color(1, 1, 1, 0.2), 2.0 * k, true)
	c2.draw_arc(c, rad + 4.0 * k, 0.0, TAU, 96, Color(0, 0, 0, 0.6), 1.5 * k, true)
	if target:
		var head := -PI * 0.5 if north_up else _heading()
		for q in 4:                                        # the compass round the rim
			var dir := Vector2(0, -1).rotated(-head - PI * 0.5 + q * PI * 0.5)
			var p := c + dir * (rad - 1.0 * k)
			var lab: String = ["N", "E", "S", "W"][q]
			if q == 0:
				c2.draw_circle(p, 11.0 * k, Color(0.07, 0.07, 0.08))
				c2.draw_arc(p, 11.0 * k, 0.0, TAU, 24, UI.RED, 1.5 * k, true)
				UI.text(c2, p + Vector2(-11.0 * k, 5.0 * k), lab, 13.0 * k, UI.INK, 800, HORIZONTAL_ALIGNMENT_CENTER, 22.0 * k)
			else:
				c2.draw_circle(p, 7.0 * k, Color(0.07, 0.07, 0.08, 0.85))
				UI.text(c2, p + Vector2(-8.0 * k, 3.5 * k), lab, 9.0 * k, UI.DIM, 700, HORIZONTAL_ALIGNMENT_CENTER, 16.0 * k)
	# the pill under it: the road, and how far the pin is
	var road := road_here if road_here != "" else ("North up" if north_up else "")
	if road == "" and _dist == "":
		return
	var fs := 13.0 * k
	var tw := UI.width_of(road, fs, 600) + (UI.width_of(_dist, fs, 700) + 24.0 * k if _dist != "" else 0.0) + 28.0 * k
	tw = minf(tw, side * 1.1)
	var pr := Rect2(c.x - tw * 0.5, side + 6.0 * k, tw, 26.0 * k)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.05, 0.06, 0.85)
	sb.set_corner_radius_all(int(13.0 * k))
	sb.border_color = Color(1, 1, 1, 0.12)
	sb.set_border_width_all(1)
	sb.anti_aliasing = true
	c2.draw_style_box(sb, pr)
	var x := pr.position.x + 14.0 * k
	if road != "":
		UI.text(c2, Vector2(x, pr.position.y + 17.5 * k), road, fs, UI.INK, 600, HORIZONTAL_ALIGNMENT_LEFT, tw - 28.0 * k - (UI.width_of(_dist, fs, 700) + 24.0 * k if _dist != "" else 0.0))
	if _dist != "":
		var dx := pr.end.x - 14.0 * k - UI.width_of(_dist, fs, 700)
		c2.draw_circle(Vector2(dx - 10.0 * k, pr.get_center().y), 3.5 * k, DEST)
		UI.text(c2, Vector2(dx, pr.position.y + 17.5 * k), _dist, fs, DEST, 700)


func _w2s(p: Vector2) -> Vector2:
	return (p - _centre) * _zoom + full.size * 0.5


func _s2w(s: Vector2) -> Vector2:
	return (s - full.size * 0.5) / _zoom + _centre


func _draw_full() -> void:
	var sz := full.size
	full.draw_rect(Rect2(Vector2.ZERO, sz), BG)
	full.draw_set_transform_matrix(Transform2D(0.0, Vector2(_zoom, _zoom), 0.0, sz * 0.5) * Transform2D(0.0, -_centre))
	for poly in water:
		full.draw_colored_polygon(poly, WATER)
	_draw_roads(full, all_segs, _zoom)
	full.draw_set_transform_matrix(Transform2D())
	if _zoom > 0.25:
		for l in labels:
			var cls: String = classes[l[2]] if l[2] < classes.size() else ""
			if _zoom < 0.5 and not cls in ["trunk", "primary"]:
				continue
			var p := _w2s(l[0])
			if p.x < -100 or p.y < -40 or p.x > sz.x + 100 or p.y > sz.y + 40:
				continue
			var txt: String = l[3]
			var w := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			full.draw_set_transform(p, l[1], Vector2.ONE)
			full.draw_string_outline(_font, Vector2(-w * 0.5, 5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0.05, 0.05, 0.06, 0.9))
			full.draw_string(_font, Vector2(-w * 0.5, 5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.9, 0.9, 0.88))
			full.draw_set_transform_matrix(Transform2D())
	if route.size() > 1:
		var sr := PackedVector2Array()
		for q in route:
			sr.append(_w2s(q))
		full.draw_polyline(sr, Color(ROUTE, 0.9), 5.0, true)
	if pin != null:
		var pp := _w2s(pin)
		full.draw_circle(pp, 10.0, Color(DEST, 0.35))
		full.draw_circle(pp, 5.5, DEST)
	if target:
		var me := Vector2(target.global_position.x, target.global_position.z)
		_arrow(full, _w2s(me), _heading(), 13.0)
	var help := "Coimbatore   ·   wheel: zoom   drag: move   right-click: set / clear destination   Tab / Esc: close"
	var fs := int(15 * _ui)
	var tw := _font.get_string_size(help, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	UI.panel(full, Rect2(14, 14, tw + 28, fs + 22), _ui)
	full.draw_string(_font, Vector2(28, 14 + fs + 5), help, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.INK)
	# scale bar
	var metres := 1000.0 if _zoom < 0.3 else (200.0 if _zoom < 1.5 else 50.0)
	var px := metres * _zoom
	full.draw_line(Vector2(20, sz.y - 30), Vector2(20 + px, sz.y - 30), UI.DIM, 3.0)
	full.draw_string(_font, Vector2(20, sz.y - 38), "%d m" % int(metres) if metres < 1000.0 else "1 km",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UI.DIM)


func _full_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP or e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var before := _s2w(e.position)
			_zoom = clampf(_zoom * (1.2 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.2), 0.02, 4.0)
			_centre += before - _s2w(e.position)
			full.queue_redraw()
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			var w := _s2w(e.position)
			pin = null if (pin != null and (pin - w).length() * _zoom < 14.0) else w
			full.queue_redraw()
		elif e.button_index == MOUSE_BUTTON_LEFT:
			_dragging = true
	elif e is InputEventMouseButton and not e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		_dragging = false
	elif e is InputEventMouseMotion and _dragging:
		_centre -= e.relative / _zoom
		full.queue_redraw()
