extends CanvasLayer
const Prof := preload("res://scripts/drive/prof.gd")
const UI := preload("res://scripts/ui/hud_style.gd")
const Settings := preload("res://scripts/settings.gd")
## The city map (data: tools/citygen/mapdata.py → assets/city/map.bin).
##   minimap   bottom-left, heading-up (N: north-up), ~600 m across, roads by class on a dark ground, water, your
##             arrow, a north mark, the destination (green) and its distance, and the road you're on (the map's
##             own road names: the nearest within 60 m)
##   full map  Tab opens / closes (Esc closes), as in the main game: the whole city, north-up; mouse wheel zooms at the pointer, drag pans,
##             right-click sets a destination pin (right-click it again to clear), road names when zoomed in
##             The whole city with its landmarks and neighbourhoods named on it; a search box (type a place, a
##             neighbourhood, a road: the matches under it, Enter or a click sets the route there, the blue line on both
##             maps). The game waits while it's open. Opened from the phone's Map app too (open_search).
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
var life                                   # Karthik's body (life.gd): health, food, rest, stress beside the disc
var classes: Array = []
var bounds := Rect2()
var cells := {}                            # Vector2i → {class: PackedVector2Array of segment pairs}
var all_segs := {}                         # class → PackedVector2Array (full map)
var bridge_segs := PackedVector2Array()
var water: Array = []                      # PackedVector2Array polygons
var labels: Array = []                     # [Vector2 pos, angle, class, text]
var pin = null                             # Vector2 destination, or null
var low_fuel := false                      # (drive_hud.gd: under a quarter of a tank, the nearest bunk shown at the rim)
var _pin_before = null                     # the destination before U routed him to a bunk (U again: back to it)
var bunk_routed := false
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
var places: Array = []                     # what the search finds: {en, ta, kind, at} (landmarks, areas, roads)
var _search: LineEdit
var _hits: Array = []                      # the places matching what's typed (at most 8)
var _hit_rects: Array = []                 # their rows on the screen (for the click)
var _was_mouse := Input.MOUSE_MODE_CAPTURED
var _was_paused := false
var north_up := false                      # N: the minimap north-up instead of turning with you
var bus_stops: Array = []                  # (bus_ride.gd, on foot: the loaded city's bus shelters, Vector2)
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
	process_mode = Node.PROCESS_MODE_ALWAYS            # (the full map open: the game waits, the map still works)
	_search = LineEdit.new()
	_search.placeholder_text = "Search a place, an area, a road"
	_search.add_theme_font_override("font", _font)
	_search.add_theme_font_size_override("font_size", 17)
	for st in ["normal", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.13, 0.14, 0.16, 0.96)
		sb.border_color = Color(0.42, 0.82, 0.55, 0.9) if st == "focus" else Color(1, 1, 1, 0.18)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(10)
		sb.content_margin_left = 14.0
		sb.content_margin_right = 14.0
		_search.add_theme_stylebox_override(st, sb)
	_search.text_changed.connect(func(_t): _find())
	_search.text_submitted.connect(func(_t): _go(0))
	_search.gui_input.connect(_search_keys)
	full.add_child(_search)
	_build_places()
	WorkerThreadPool.add_task(_build_graph)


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


var _test_t := 0.0
func _process(_dt: float) -> void:
	if OS.is_debug_build() and target and _test_t >= 0.0:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--mapsearch="):
				_test_t += _dt
				if _test_t > 10.0:
					_test_t = -1.0
					_search_test(a.substr(12))
	var _p0 := Time.get_ticks_usec()
	_process_timed(_dt)
	Prof.add("map", _p0)


func _process_timed(_dt: float) -> void:
	_route_t -= _dt
	if pin == null:
		route = PackedVector2Array()
		_route_pin = null
	elif target and _g_ready and not _g_busy and (_route_t <= 0.0 or _pin_moved()):
		_route_t = 3.0                               # (again every few seconds: from where he is now)
		_route_pin = pin
		_g_busy = true
		if OS.is_debug_build() and "--maproute" in OS.get_cmdline_user_args():
			print("MAPROUTE started")
		var from := Vector2(target.global_position.x, target.global_position.z)
		var to: Vector2 = pin
		WorkerThreadPool.add_task(func(): _route_job(from, to))
		if full_open:
			full.queue_redraw()                      # (the way there drawn as soon as it's found)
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


## The destination is somewhere else than the route was made for (not just someone walking about: that waits its turn).
func _pin_moved() -> bool:
	return _route_pin == null or (_route_pin as Vector2).distance_to(pin) > 60.0


## The way to the destination along the map's own roads, every one (the traffic's graph has only the streets
## near him: anywhere further came out as a straight line across the city). The roads become a graph once, on a
## worker thread (~128k points); each route is an A* over it there too, the bigger roads a little cheaper (as a
## map app picks them), no footpaths; the route drawn when it's found.
const ROAD_COST := {"trunk": 1.0, "primary": 1.0, "secondary": 1.05, "tertiary": 1.1, "unclassified": 1.25,
	"residential": 1.25, "living_street": 1.5, "service": 1.5, "track": 2.0}
var _g_pos := PackedVector2Array()
var _g_adj: Array = []                     # node → PackedInt32Array of neighbours
var _g_w: Array = []                       # node → PackedFloat32Array of their costs
var _g_ready := false
var _g_busy := false


func _build_graph() -> void:
	var ids := {}
	var pos := PackedVector2Array()
	var adj: Array = []
	var w: Array = []
	for cls in all_segs:
		if not ROAD_COST.has(cls):
			continue
		var k: float = ROAD_COST[cls]
		var segs: PackedVector2Array = all_segs[cls]
		for i in range(0, segs.size() - 1, 2):
			var e := [-1, -1]
			for j in 2:
				var p: Vector2 = segs[i + j]
				var key := Vector2i(roundi(p.x * 2.0), roundi(p.y * 2.0))
				var id: int = ids.get(key, -1)
				if id < 0:
					id = pos.size()
					ids[key] = id
					pos.append(p)
					adj.append(PackedInt32Array())
					w.append(PackedFloat32Array())
				e[j] = id
			if e[0] == e[1]:
				continue
			var c: float = segs[i].distance_to(segs[i + 1]) * k
			adj[e[0]].append(e[1])
			w[e[0]].append(c)
			adj[e[1]].append(e[0])
			w[e[1]].append(c)
	# (the map's roads are simplified: a main road keeps few points, so a side road meeting it partway along ends beside
	#  it, or on it, without a point of its own there; the route then went round by the next shared corner, 1.3 km
	#  for a lane 270 m from the office. Each dead end within 12 m of a road, and any other point within 2 m of one,
	#  is joined to it where it meets it: that piece of road is cut there. The user, 2026-12-27: "show the route
	#  correctly to the places")
	var grid := {}                                   # 40 m cell → [indices into segs_all]
	var segs_all: Array = []                         # [id_a, id_b]
	for i in pos.size():
		for j in (adj[i] as PackedInt32Array):
			if j > i:
				segs_all.append([i, j])
				var si := segs_all.size() - 1
				var x0 := minf(pos[i].x, pos[j].x) - 12.0
				var x1 := maxf(pos[i].x, pos[j].x) + 12.0
				var y0 := minf(pos[i].y, pos[j].y) - 12.0
				var y1 := maxf(pos[i].y, pos[j].y) + 12.0
				for cx in range(floori(x0 / 40.0), floori(x1 / 40.0) + 1):
					for cy in range(floori(y0 / 40.0), floori(y1 / 40.0) + 1):
						var c := Vector2i(cx, cy)
						if not grid.has(c):
							grid[c] = []
						grid[c].append(si)
	var cuts := {}                                   # segment → [[t along it, the node meeting it, the point]]
	var links: Array = []                            # [node, node]
	var n0 := pos.size()
	for i in n0:
		var nb: PackedInt32Array = adj[i]
		if nb.is_empty():
			continue
		var reach := 12.0 if nb.size() == 1 else 2.0
		var p: Vector2 = pos[i]
		var best := -1
		var bq := Vector2.ZERO
		var bd := reach
		for si in grid.get(Vector2i(floori(p.x / 40.0), floori(p.y / 40.0)), []):
			var sg: Array = segs_all[si]
			if sg[0] == i or sg[1] == i or nb.has(sg[0]) or nb.has(sg[1]):
				continue
			var q := Geometry2D.get_closest_point_to_segment(p, pos[sg[0]], pos[sg[1]])
			var d := q.distance_to(p)
			if d < bd:
				bd = d
				best = si
				bq = q
		if best < 0:
			continue
		var sa: int = segs_all[best][0]
		var sb: int = segs_all[best][1]
		var t := pos[sa].distance_to(bq) / maxf(pos[sa].distance_to(pos[sb]), 0.001)
		if t < 0.001 or t > 0.999:                   # (at one of its ends: to that point)
			links.append([i, sa if t < 0.5 else sb])
			continue
		if not cuts.has(best):
			cuts[best] = []
		cuts[best].append([t, i, bq])
	for si in cuts:
		var sa: int = segs_all[si][0]
		var sb: int = segs_all[si][1]
		var ka: int = (adj[sa] as PackedInt32Array).find(sb)
		var per: float = float(w[sa][ka]) / maxf(pos[sa].distance_to(pos[sb]), 0.001)
		_g_unlink(adj, w, sa, sb)
		var lst: Array = cuts[si]
		lst.sort_custom(func(x, y): return x[0] < y[0])
		var chain := [sa]
		for ct in lst:
			var nn := pos.size()
			pos.append(ct[2])
			adj.append(PackedInt32Array())
			w.append(PackedFloat32Array())
			chain.append(nn)
			links.append([ct[1], nn])
		chain.append(sb)
		for k in chain.size() - 1:
			_g_link(adj, w, chain[k], chain[k + 1], pos[chain[k]].distance_to(pos[chain[k + 1]]) * per)
	var joined := 0
	for l in links:
		if not (adj[l[0]] as PackedInt32Array).has(l[1]):
			_g_link(adj, w, l[0], l[1], pos[l[0]].distance_to(pos[l[1]]) * 1.25)
			joined += 1
	_g_pos = pos
	_g_adj = adj
	_g_w = w
	if OS.is_debug_build() and "--maproute" in OS.get_cmdline_user_args():
		print("MAPROUTE graph %d points, %d joins" % [pos.size(), joined])
	set_deferred("_g_ready", true)


static func _g_link(adj: Array, w: Array, a: int, b: int, c: float) -> void:
	if a == b:
		return
	var aa: PackedInt32Array = adj[a]
	aa.append(b)
	adj[a] = aa
	var wa: PackedFloat32Array = w[a]
	wa.append(c)
	w[a] = wa
	var bb: PackedInt32Array = adj[b]
	bb.append(a)
	adj[b] = bb
	var wb: PackedFloat32Array = w[b]
	wb.append(c)
	w[b] = wb


static func _g_unlink(adj: Array, w: Array, a: int, b: int) -> void:
	for e in [[a, b], [b, a]]:
		var nb: PackedInt32Array = adj[e[0]]
		var k := nb.find(e[1])
		if k < 0:
			continue
		nb.remove_at(k)
		adj[e[0]] = nb
		var ww: PackedFloat32Array = w[e[0]]
		ww.remove_at(k)
		w[e[0]] = ww


## The piece of road nearest a point: [its two ends' nodes, the point on it, how dear it is per metre], or [].
func _g_nearest(p: Vector2) -> Array:
	var bi := -1
	var bj := -1
	var bd := INF
	for i in _g_pos.size():
		var a := _g_pos[i]
		for j in (_g_adj[i] as PackedInt32Array):
			if j < i:
				continue
			var b := _g_pos[j]
			var reach := sqrt(bd) if bd < INF else INF       # (too far off whichever way it runs: not measured)
			if minf(a.x, b.x) - p.x > reach or p.x - maxf(a.x, b.x) > reach \
					or minf(a.y, b.y) - p.y > reach or p.y - maxf(a.y, b.y) > reach:
				continue
			var d := Geometry2D.get_closest_point_to_segment(p, a, b).distance_squared_to(p)
			if d < bd:
				bd = d
				bi = i
				bj = j
	if bi < 0:
		return []
	var w: float = _g_w[bi][(_g_adj[bi] as PackedInt32Array).find(bj)]
	return [bi, bj, Geometry2D.get_closest_point_to_segment(p, _g_pos[bi], _g_pos[bj]),
		w / maxf(_g_pos[bi].distance_to(_g_pos[bj]), 0.01)]


## The route starts where he is on his piece of road, either way along it, and ends so at the destination. (It went
## from the nearest corner of the roads, as often behind him as ahead: the line flipped about every few seconds as he
## drove. The user, 2026-12-23: "sometimes map is glitching".)
func _route_job(from: Vector2, to: Vector2) -> void:
	var t0 := Time.get_ticks_msec()
	var a := _g_nearest(from)
	var b := _g_nearest(to)
	var out := PackedVector2Array()
	if not a.is_empty() and not b.is_empty():
		var n := _g_pos.size()                           # (n itself: the destination, on its piece of road)
		var goal: Vector2 = b[2]
		var g := PackedFloat32Array()
		g.resize(n + 1)
		g.fill(INF)
		var came := PackedInt32Array()
		came.resize(n + 1)
		came.fill(-1)
		var done := PackedByteArray()
		done.resize(n + 1)
		var heap: Array = []
		for e in 2:
			var s: int = a[e]
			g[s] = _g_pos[s].distance_to(a[2]) * float(a[3])
			_heap_push(heap, [g[s] + _g_pos[s].distance_to(goal), s])
		if (a[0] == b[0] and a[1] == b[1]) or (a[0] == b[1] and a[1] == b[0]):   # (both on the one piece)
			g[n] = (a[2] as Vector2).distance_to(goal) * float(a[3])
			_heap_push(heap, [g[n], n])
		var found := false
		while not heap.is_empty():
			var k: int = _heap_pop(heap)[1]
			if done[k]:
				continue
			done[k] = 1
			if k == n:
				found = true
				break
			if k == b[0] or k == b[1]:
				var last := g[k] + _g_pos[k].distance_to(goal) * float(b[3])
				if last < g[n]:
					g[n] = last
					came[n] = k
					_heap_push(heap, [last, n])
			var nb: PackedInt32Array = _g_adj[k]
			var cw: PackedFloat32Array = _g_w[k]
			for j in nb.size():
				var m := nb[j]
				if done[m]:
					continue
				var ng := g[k] + cw[j]
				if ng < g[m]:
					g[m] = ng
					came[m] = k
					_heap_push(heap, [ng + _g_pos[m].distance_to(goal), m])
		if found:
			out.append(goal)
			var k := came[n]
			while k >= 0:
				out.append(_g_pos[k])
				k = came[k]
			out.append(a[2])
			out.reverse()
			out.append(to)
	if OS.is_debug_build() and "--maproute" in OS.get_cmdline_user_args():
		print("MAPROUTE %d points in %d ms" % [out.size(), Time.get_ticks_msec() - t0])
	_route_done.call_deferred(out, to)


func _route_done(r: PackedVector2Array, to: Vector2) -> void:
	_g_busy = false
	if pin == null or (pin as Vector2).distance_to(to) > 60.0:   # (a pin on someone walking: still the way there)
		return
	route = r
	if full_open:
		full.queue_redraw()


## What's left of the route: from him on, without the part he has driven since it was worked out.
func _route_ahead(me: Vector2) -> PackedVector2Array:
	var best := -1
	var at := Vector2.ZERO
	var bd := 40.0
	var along := 0.0
	for i in route.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(me, route[i], route[i + 1])
		var d := q.distance_to(me)
		if d < bd - 0.5:
			bd = d
			best = i
			at = q
		along += route[i].distance_to(route[i + 1])
		if along > 400.0:                                # (only the start of it: not where it passes by again later)
			break
	if best < 0:
		return route
	var out := PackedVector2Array([at])
	out.append_array(route.slice(best + 1))
	return out


## Where he is drawn this frame (between two physics steps, as the world shows him): not a step ahead of it, in jerks.
func _me() -> Vector2:
	var o := _shown().origin
	return Vector2(o.x, o.z)


func _shown() -> Transform3D:
	return target.get_global_transform_interpolated() if target.is_inside_tree() else target.global_transform


static func _heap_push(h: Array, item: Array) -> void:
	h.append(item)
	var i := h.size() - 1
	while i > 0:
		var p := (i - 1) / 2
		if h[p][0] <= h[i][0]:
			break
		var t = h[p]
		h[p] = h[i]
		h[i] = t
		i = p


static func _heap_pop(h: Array) -> Array:
	var top: Array = h[0]
	var last: Array = h.pop_back()
	if not h.is_empty():
		h[0] = last
		var i := 0
		while true:
			var l := i * 2 + 1
			var r := l + 1
			var m := i
			if l < h.size() and h[l][0] < h[m][0]:
				m = l
			if r < h.size() and h[r][0] < h[m][0]:
				m = r
			if m == i:
				break
			var t = h[m]
			h[m] = h[i]
			h[i] = t
			i = m
	return top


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
		_was_mouse = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_was_paused = get_tree().paused
		layer = 60                                   # (over the phone, which can't slide away while the game waits;
		get_tree().paused = true                     # (as a map screen does: the world waits while you look)
		_search.text = ""
		_search.placeholder_text = "தேட: இடம், பகுதி, சாலை" if Settings.lang() == "ta" else "Search a place, an area, a road"
		_find()
		_search.grab_focus()
		full.queue_redraw()
	else:
		_search.release_focus()
		layer = 5                                    #  under the pause menu all the same)
		get_tree().paused = _was_paused
		Input.mouse_mode = _was_mouse


## From the phone's Map app: the full map, ready to type in.
func open_search() -> void:
	if not full_open:
		toggle()
	var box := Rect2()                               # (the whole city first, its places all in view: the map's own
	for p in places:                                 #  edges run far out along the highways)
		if p["kind"] != "road":
			box = Rect2(p["at"], Vector2.ZERO) if box.size == Vector2.ZERO and box.position == Vector2.ZERO else box.expand(p["at"])
	if box.size.x > 0.0:
		box = box.grow(600.0)
		_centre = box.get_center()
		_zoom = minf(full.size.x / box.size.x, full.size.y / box.size.y)
		full.queue_redraw()


## Tab and Esc close the map even while typing (the box would keep them).
func _search_keys(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_ESCAPE or e.keycode == KEY_TAB:
			toggle()
			_search.accept_event()
		elif e.keycode == KEY_DOWN or e.keycode == KEY_UP:
			_search.accept_event()


const AREA_TA := {"peelamedu": "பீளமேடு", "ganapathy": "கணபதி", "gandhipuram": "காந்திபுரம்", "race_course": "ரேஸ் கோர்ஸ்",
	"ramanathapuram": "ராமநாதபுரம்", "saibaba_colony": "சாய்பாபா காலனி", "thudiyalur": "துடியலூர்", "hope_college": "ஹோப் காலேஜ்",
	"singanallur": "சிங்காநல்லூர்", "saravanampatti": "சரவணம்பட்டி", "ukkadam": "உக்கடம்", "kuniyamuthur": "குனியமுத்தூர்",
	"sundarapuram": "சுந்தராபுரம்", "vadavalli": "வடவள்ளி", "rs_puram": "ஆர்.எஸ். புரம்", "town_hall": "டவுன் ஹால்",
	"kavundampalayam": "கவுண்டம்பாளையம்", "sitra": "சித்ரா"}
const AREA_EN := {"rs_puram": "R.S. Puram"}
## The landmarks by their names on the street (private ones: the game's own names, docs: naming policy).
const LANDMARK := {
	"hotel_grand": ["Siruvani Grand hotel", "சிறுவாணி கிராண்ட் ஹோட்டல்"],
	"station": ["Coimbatore Junction railway station", "கோயம்புத்தூர் சந்திப்பு ரயில் நிலையம்"],
	"bus_central": ["Gandhipuram Central Bus Stand", "காந்திபுரம் மத்திய பேருந்து நிலையம்"],
	"bus_town": ["Gandhipuram Town Bus Stand", "காந்திபுரம் நகரப் பேருந்து நிலையம்"],
	"mall_avinashi": ["The Noyyal Galleria mall", "நொய்யல் கேலரியா மால்"],
	"mall_sathy": ["Kongu Mall", "கொங்கு மால்"],
	"collectorate": ["Collectorate", "மாவட்ட ஆட்சியர் அலுவலகம்"],
	"clock_tower": ["Town Hall clock tower", "டவுன் ஹால் மணிக்கூண்டு"],
	"church": ["Christ the King Church", "கிறிஸ்து அரசர் ஆலயம்"],
	"hospital": ["Coimbatore Medical College Hospital", "கோவை அரசு மருத்துவக் கல்லூரி மருத்துவமனை"],
	"stadium": ["Nehru Stadium", "நேரு விளையாட்டரங்கம்"],
	"temple": ["Perur Pateeswarar Temple", "பேரூர் பட்டீஸ்வரர் கோயில்"],
	"codissia": ["Kovai Trade Fair Complex", "கோவை வர்த்தகக் கண்காட்சி வளாகம்"],
	"psg_tech": ["Velliangiri College of Technology", "வெள்ளியங்கிரி தொழில்நுட்பக் கல்லூரி"],
	"hospital_private": ["Kongu Multispeciality Hospital", "கொங்கு மல்டிஸ்பெஷாலிட்டி மருத்துவமனை"],
	"airport": ["Coimbatore International Airport", "கோயம்புத்தூர் சர்வதேச விமான நிலையம்"],
	"senthil_works": ["Senthil Two Wheeler Works", "செந்தில் டூ வீலர் வொர்க்ஸ்"],
	"raghavan_bungalow": ["Raghavan sir's house, Race Course", "ராகவன் சார் வீடு, ரேஸ் கோர்ஸ்"],
	"dev_office": ["Raghavan Developers, Gandhipuram", "ராகவன் டெவலப்பர்ஸ், காந்திபுரம்"]}


func _area_name(key: String) -> String:
	return str(AREA_EN.get(key, key.replace("_", " ").capitalize()))


## Everything the search can find: the landmarks (and the petrol bunks, by their area), the neighbourhoods (the
## bunks' and the story's drop-off areas: where they are), and every named road (at its middle label).
func _build_places() -> void:
	var areas := {}
	var lm = JSON.parse_string(FileAccess.get_file_as_string("res://assets/landmarks/landmarks.json"))
	for x in (lm if lm is Array else []):
		var nm := str(x["name"])
		var at := Vector2(float(x["x"]), float(x["z"]))
		if LANDMARK.has(nm):
			places.append({"en": LANDMARK[nm][0], "ta": LANDMARK[nm][1], "kind": "place", "at": at})
		elif nm.begins_with("bunk_"):
			var a := nm.substr(5)
			places.append({"en": "Petrol bunk, " + _area_name(a), "ta": "பெட்ரோல் பங்க், " + str(AREA_TA.get(a, _area_name(a))),
				"kind": "fuel", "at": at})
			areas[a] = at
	var story = JSON.parse_string(FileAccess.get_file_as_string("res://story/prologue.json"))
	if story is Dictionary and story.has("places"):
		for k in story["places"]:
			if str(k).begins_with("drop_") and not areas.has(str(k).substr(5)):
				var p: Dictionary = story["places"][k]
				areas[str(k).substr(5)] = Vector2(float(p["x"]), float(p["z"]))
	for a in areas:
		places.append({"en": _area_name(a), "ta": str(AREA_TA.get(a, _area_name(a))), "kind": "area", "at": areas[a]})
	var roads := {}                                     # name → its labels' points
	for l in labels:
		var t: String = str(l[3]).strip_edges()
		if t == "":
			continue
		if not roads.has(t):
			roads[t] = []
		roads[t].append(l[0])
	for t in roads:
		var pts: Array = roads[t]
		var mid := Vector2.ZERO
		for q in pts:
			mid += q
		mid /= pts.size()
		var best: Vector2 = pts[0]
		for q in pts:                                    # (the label nearest the middle: on the road, not off it)
			if (q - mid).length() < (best - mid).length():
				best = q
		places.append({"en": t, "ta": t, "kind": "road", "at": best})


const FUEL_WORDS := ["petrol", "diesel", "fuel", "bunk", "pump", "gas", "பெட்ரோல்", "டீசல்", "பங்க்"]


## A fuel pump's mark at p: an amber disc, a pump's body and nozzle on it (sc: its size; unturn: undoes the map's turn,
## so it stands upright on a heading-up minimap).
const PUMP := Color(0.95, 0.72, 0.32)

func _pump(cv: CanvasItem, p: Vector2, sc: float, unturn: Transform2D) -> void:
	cv.draw_circle(p, 11.0 * sc, Color(0.06, 0.06, 0.07, 0.9))
	cv.draw_circle(p, 9.0 * sc, PUMP)
	var u := func(v: Vector2) -> Vector2: return p + unturn.basis_xform(v * sc)
	var body := PackedVector2Array([u.call(Vector2(-4.5, -5.5)), u.call(Vector2(1.5, -5.5)), u.call(Vector2(1.5, 5.5)), u.call(Vector2(-4.5, 5.5))])
	cv.draw_colored_polygon(body, Color(0.08, 0.08, 0.09))
	cv.draw_colored_polygon(PackedVector2Array([u.call(Vector2(-3.2, -4.2)), u.call(Vector2(0.2, -4.2)), u.call(Vector2(0.2, -1.2)), u.call(Vector2(-3.2, -1.2))]), PUMP)
	cv.draw_polyline(PackedVector2Array([u.call(Vector2(1.5, -3.0)), u.call(Vector2(4.5, -1.0)), u.call(Vector2(4.5, 3.5))]), Color(0.08, 0.08, 0.09), 1.6 * sc)


## A bus stop's mark at p: a blue disc, a white bus side-on on it (its windows, two wheels), upright on the map.
const BUS_BLUE := Color(0.2, 0.5, 0.95)

func _bus_mark(cv: CanvasItem, p: Vector2, sc: float, unturn: Transform2D) -> void:
	cv.draw_circle(p, 11.0 * sc, Color(0.06, 0.06, 0.07, 0.9))
	cv.draw_circle(p, 9.0 * sc, BUS_BLUE)
	var u := func(v: Vector2) -> Vector2: return p + unturn.basis_xform(v * sc)
	cv.draw_colored_polygon(PackedVector2Array([u.call(Vector2(-5.5, -3.5)), u.call(Vector2(5.5, -3.5)), u.call(Vector2(5.5, 3.0)), u.call(Vector2(-5.5, 3.0))]), Color.WHITE)
	cv.draw_colored_polygon(PackedVector2Array([u.call(Vector2(-4.3, -2.4)), u.call(Vector2(4.3, -2.4)), u.call(Vector2(4.3, -0.4)), u.call(Vector2(-4.3, -0.4))]), BUS_BLUE)
	cv.draw_circle(u.call(Vector2(-3.0, 3.2)), 1.4 * sc, Color(0.08, 0.08, 0.09))
	cv.draw_circle(u.call(Vector2(3.0, 3.2)), 1.4 * sc, Color(0.08, 0.08, 0.09))


## The nearest bunk to him: {en, ta, kind, at} ({} if none).
func nearest_bunk() -> Dictionary:
	var me := _me() if target else _centre
	var best := {}
	var bd := INF
	for p in places:
		if p["kind"] == "fuel" and ((p["at"] as Vector2) - me).length() < bd:
			bd = ((p["at"] as Vector2) - me).length()
			best = p
	return best


## U while driving low on fuel: the route to the nearest bunk; U again (or once filled), back to where he was going.
func route_bunk(on: bool) -> void:
	if on == bunk_routed:
		return
	if on:
		var nb := nearest_bunk()
		if nb.is_empty():
			return
		_pin_before = pin
		pin = nb["at"]
	else:
		pin = _pin_before
		_pin_before = null
	bunk_routed = on
	_route_t = 0.0
	route = PackedVector2Array()


func _label(p: Dictionary) -> String:
	return str(p["ta"]) if Settings.lang() == "ta" else str(p["en"])


## The matches for what's typed: every word found in the name (English or Tamil); the name starting with it
## first, then places before areas before roads, then the nearest.
func _find() -> void:
	_hits.clear()
	var q := _search.text.strip_edges().to_lower()
	if q == "":
		full.queue_redraw()
		return
	var words := q.split(" ", false)
	var me := Vector2(target.global_position.x, target.global_position.z) if target else _centre
	var scored: Array = []
	for w in words:                                  # (fuel, petrol, diesel, bunk...: every bunk, the nearest first:
		if FUEL_WORDS.any(func(f): return f.begins_with(w) and w.length() >= 3):   #  the user, 2026-12-28 "how to find
			for p in places:                         #  near by bunk")
				if p["kind"] == "fuel":
					scored.append([((p["at"] as Vector2) - me).length(), p])
			scored.sort_custom(func(a, b): return a[0] < b[0])
			for i in mini(scored.size(), 8):
				_hits.append(scored[i][1])
			full.queue_redraw()
			return
	for p in places:
		var hay := (str(p["en"]) + " " + str(p["ta"])).to_lower()
		var ok := true
		for w in words:
			if not hay.contains(w):
				ok = false
				break
		if not ok:
			continue
		var en := str(p["en"]).to_lower()
		var score := 1.0                             # (a word of the name starting with it: as good as the name)
		if en == q or str(p["ta"]) == q:
			score = -1.0
		elif en.begins_with(q) or (" " + en).contains(" " + q) or str(p["ta"]).begins_with(q):
			score = 0.0
		score += {"place": 0.0, "area": 0.2, "fuel": 0.4, "road": 0.6}.get(p["kind"], 0.6)
		score += minf((p["at"] - me).length() / 20000.0, 0.15)
		scored.append([score, p])
	scored.sort_custom(func(a, b): return a[0] < b[0])
	for i in mini(scored.size(), 8):
		_hits.append(scored[i][1])
	full.queue_redraw()


## A match picked: the route there, the map over it.
func _go(i: int) -> void:
	if i < 0 or i >= _hits.size():
		return
	var p: Dictionary = _hits[i]
	pin = p["at"]
	_route_t = 0.0
	route = PackedVector2Array()
	_centre = p["at"]
	_zoom = maxf(_zoom, 0.35)
	_search.text = _label(p)
	_hits.clear()
	_search.release_focus()
	print("MAP route set to %s at %.0f, %.0f" % [p["en"], p["at"].x, p["at"].y])
	full.queue_redraw()


func _heading() -> float:
	"""the direction the target faces, as an angle on the map (x east, y = world z south)"""
	var f: Vector3 = target.call("forward") if target.has_method("forward") else -target.global_transform.basis.z
	f = _shown().basis * (target.global_basis.inverse() * f)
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
	var me := _me()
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
		mini.draw_polyline(_route_ahead(me), Color(ROUTE, 0.9), 6.0 * k / ppm, true)
	for fp in places:                                   # the bunks near: a fuel pump's mark, amber
		if fp["kind"] == "fuel" and ((fp["at"] as Vector2) - me).length() < 420.0:
			_pump(mini, fp["at"], 1.0 / ppm * k, Transform2D(-head - PI * 0.5, Vector2.ONE, 0.0, Vector2.ZERO).inverse())
	var unturn := Transform2D(-head - PI * 0.5, Vector2.ONE, 0.0, Vector2.ZERO).inverse()
	var stop_near := Vector2.INF
	for bs in bus_stops:                                # on foot: the bus stops, a blue bus mark
		var bd2: float = ((bs as Vector2) - me).length()
		if bd2 < 300.0:
			_bus_mark(mini, bs, 1.0 / ppm * k, unturn)
		if bd2 < (stop_near - me).length():
			stop_near = bs
	if pin != null:
		mini.draw_circle(pin, 10.0 / ppm, Color(DEST, 0.35))
		mini.draw_circle(pin, 5.5 / ppm, DEST)
	mini.draw_set_transform_matrix(Transform2D())
	if low_fuel and not bunk_routed:                    # (low on fuel: the nearest bunk off the map, a pump on the rim)
		var nb := nearest_bunk()
		if not nb.is_empty():
			var bd: float = ((nb["at"] as Vector2) - me).length()
			if bd * ppm > sz.x * 0.5 - 14.0 * _ui:
				var bdir: Vector2 = ((nb["at"] as Vector2) - me).normalized().rotated(-head - PI * 0.5)
				_pump(mini, mid + bdir * (sz.x * 0.5 - 22.0 * _ui), _ui * 1.7, Transform2D())
	if stop_near != Vector2.INF and (stop_near - me).length() * ppm > sz.x * 0.5 - 14.0 * _ui:   # (the nearest, off the
		var sdir: Vector2 = (stop_near - me).normalized().rotated(-head - PI * 0.5)        #  map: on the rim)
		_bus_mark(mini, mid + sdir * (sz.x * 0.5 - 22.0 * _ui), _ui * 1.5, Transform2D())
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
	_draw_health(c2, c, rad, k)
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


## Karthik's body, always on screen beside the minimap (the user, 2026-12-30: health shown, and where are stress and
## the rest): four bars in a small panel to the disc's right, bottom aligned with it. Health (life.gd 100 - hurt),
## Food (energy), Rest (100 - tiredness): full is well. Stress: full is bad. Each bar green when he's fine, amber,
## then red; Health beats when it's low and flashes when he's just been hurt. (F1 still has the wallet panel.)
func _draw_health(c2: Control, c: Vector2, rad: float, k: float) -> void:
	if life == null or not "hurt" in life:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var since := now - float(life.get("hit_ms") if life.get("hit_ms") != null else -100000) / 1000.0
	var rows := [["Health", 1.0 - float(life.hurt) / 100.0, true], ["Food", float(life.energy) / 100.0, true],
		["Rest", 1.0 - float(life.tiredness) / 100.0, true], ["Stress", float(life.stress) / 100.0, false]]
	var w := 196.0 * k
	var rh := 25.0 * k
	var h := rows.size() * rh + 16.0 * k
	var r := Rect2(c.x + rad + 18.0 * k, c.y + rad - h, w, h)
	UI.panel(c2, r, k, 0.92)
	var y := r.position.y + 10.0 * k
	for row in rows:
		var v := clampf(float(row[1]), 0.0, 1.0)
		var good: float = v if row[2] else 1.0 - v              # (how well he is on this one)
		var col := UI.GREEN if good > 0.6 else (UI.AMBER if good > 0.3 else UI.RED)
		var health: bool = row[0] == "Health"
		if good <= 0.3:                                            # (bad: it beats)
			col = Color(col, 0.6 + 0.4 * absf(sin(now * 4.0)))
		if health and since < 0.9:                                 # (hurt just now: a flash, fading)
			col = col.lerp(Color(1.0, 0.35, 0.3), (1.0 - since / 0.9) * (0.6 + 0.4 * absf(sin(since * 18.0))))
		UI.text(c2, Vector2(r.position.x + 14.0 * k, y + 15.0 * k), row[0], 13.0 * k, UI.INK if health else UI.DIM, 600 if health else 500)
		var bx := r.position.x + 74.0 * k
		var bw := w - 88.0 * k
		var bh := (9.0 if health else 6.0) * k
		var by := y + 10.0 * k - bh * 0.5
		c2.draw_rect(Rect2(bx, by, bw, bh), Color(1, 1, 1, 0.1))
		if v > 0.0:
			c2.draw_rect(Rect2(bx, by, bw * v, bh), col)
		y += rh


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
	_draw_places(sz)
	if route.size() > 1:
		var sr := PackedVector2Array()
		for q in (_route_ahead(_me()) if target else route):
			sr.append(_w2s(q))
		full.draw_polyline(sr, Color(ROUTE, 0.9), 5.0, true)
	if pin != null:
		var pp := _w2s(pin)
		full.draw_circle(pp, 10.0, Color(DEST, 0.35))
		full.draw_circle(pp, 5.5, DEST)
	if target:
		var me := Vector2(target.global_position.x, target.global_position.z)
		_arrow(full, _w2s(me), _heading(), 13.0)
	var help := "type to search   ·   wheel: zoom   drag: move   right-click: set / clear destination   Tab / Esc: close"
	if Settings.lang() == "ta":
		help = "தேட தட்டச்சு செய்யுங்க   ·   வீல்: பெரிதாக்க   இழுத்து நகர்த்த   வலது க்ளிக்: இலக்கு   Tab / Esc: மூட"
	var fs := int(15 * _ui)
	var tw := _font.get_string_size(help, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	UI.panel(full, Rect2(sz.x - tw - 42, 14, tw + 28, fs + 22), _ui)
	full.draw_string(_font, Vector2(sz.x - tw - 28, 14 + fs + 5), help, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.INK)
	_draw_search()
	# scale bar
	var metres := 1000.0 if _zoom < 0.3 else (200.0 if _zoom < 1.5 else 50.0)
	var px := metres * _zoom
	full.draw_line(Vector2(20, sz.y - 30), Vector2(20 + px, sz.y - 30), UI.DIM, 3.0)
	full.draw_string(_font, Vector2(20, sz.y - 38), "%d m" % int(metres) if metres < 1000.0 else "1 km",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UI.DIM)


## Neighbourhood names (large, faint: the city at a glance) and the landmarks (a dot and the name), on the full map.
func _draw_places(sz: Vector2) -> void:
	var ta := Settings.lang() == "ta"
	for p in places:
		if p["kind"] == "road" or (p["kind"] == "fuel" and _zoom < 0.3):
			continue
		var s := _w2s(p["at"])
		if s.x < -200 or s.y < -40 or s.x > sz.x + 200 or s.y > sz.y + 40:
			continue
		var txt := str(p["ta"]) if ta else str(p["en"])
		if p["kind"] == "area":
			if _zoom > 0.9:
				continue
			var fs := 22
			var w := _font.get_string_size(txt.to_upper() if not ta else txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			full.draw_string_outline(_font, s + Vector2(-w * 0.5, 0), txt.to_upper() if not ta else txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5,
				Color(0.05, 0.05, 0.06, 0.8))
			full.draw_string(_font, s + Vector2(-w * 0.5, 0), txt.to_upper() if not ta else txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
				Color(0.85, 0.82, 0.7, 0.75))
		else:
			full.draw_circle(s, 5.0, Color(0.05, 0.05, 0.06, 0.9))
			full.draw_circle(s, 3.5, Color(0.98, 0.75, 0.3) if p["kind"] == "place" else Color(0.7, 0.7, 0.75))
			if _zoom >= 0.09 or (p["kind"] == "place" and _zoom >= 0.045):
				full.draw_string_outline(_font, s + Vector2(9, 5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0.05, 0.05, 0.06, 0.9))
				full.draw_string(_font, s + Vector2(9, 5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 0.9, 0.7))


## The search box (top left) and its matches under it.
func _draw_search() -> void:
	var w := clampf(full.size.x * 0.3, 320.0, 520.0)
	_search.position = Vector2(14, 14)
	_search.size = Vector2(w, 44)
	_hit_rects.clear()
	var y := 64.0
	var ta := Settings.lang() == "ta"
	if _hits.is_empty() and _search.text.strip_edges() != "" and _search.has_focus():
		UI.panel(full, Rect2(14, y, w, 40), 1.0)
		full.draw_string(_font, Vector2(30, y + 26), "இடம் கிடைக்கல" if ta else "Nothing found by that name",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UI.DIM)
		return
	var me := Vector2(target.global_position.x, target.global_position.z) if target else _centre
	for i in _hits.size():
		var p: Dictionary = _hits[i]
		var r := Rect2(14, y, w, 48)
		_hit_rects.append(r)
		UI.panel(full, r, 1.0)
		var col: Color = {"place": Color(0.98, 0.75, 0.3), "area": Color(0.85, 0.82, 0.7), "fuel": Color(0.7, 0.7, 0.75),
			"road": Color(0.55, 0.7, 0.95)}.get(p["kind"], UI.INK)
		full.draw_circle(r.position + Vector2(20, 24), 6.0, col)
		full.draw_string(_font, r.position + Vector2(36, 22), _label(p), HORIZONTAL_ALIGNMENT_LEFT, w - 50, 16, UI.INK)
		var kind: String = {"place": ["Place", "இடம்"], "area": ["Area", "பகுதி"], "fuel": ["Petrol bunk", "பெட்ரோல் பங்க்"],
			"road": ["Road", "சாலை"]}[p["kind"]][1 if ta else 0]
		var km: float = ((p["at"] as Vector2) - me).length() / 1000.0
		full.draw_string(_font, r.position + Vector2(36, 40), "%s · %.1f km" % [kind, km], HORIZONTAL_ALIGNMENT_LEFT, w - 50, 12, UI.DIM)
		y += 52.0


func _full_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		for i in _hit_rects.size():
			if (_hit_rects[i] as Rect2).has_point(e.position):
				_go(i)
				return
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


## (testing) --mapsearch=WORDS [--mapshots=DIR]: the phone's Map button, the words typed, the matches pictured, the
## first picked (the route), pictured, the map closed: is the game going again, is there a route.
func _search_test(q: String) -> void:
	var dir := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mapshots="):
			dir = a.substr(11)
	var ph = get_parent().get("phone")
	if ph:
		ph.hold(true)
		ph.app = "map"
		await get_tree().create_timer(0.6, true).timeout
		if dir != "":
			get_viewport().get_texture().get_image().save_jpg(dir + "/map_0_phone.jpg", 0.85)
		ph.hold(false)
	open_search()
	print("MAPTEST open %s paused %s places %d" % [full_open, get_tree().paused, places.size()])
	_search.text = q
	_find()
	await get_tree().create_timer(0.4, true).timeout
	print("MAPTEST hits for '%s': %s" % [q, ", ".join(_hits.map(func(p): return str(p["en"])))])
	if dir != "":
		get_viewport().get_texture().get_image().save_jpg(dir + "/map_1_results.jpg", 0.85)
	var t0 := Time.get_ticks_msec()
	_go(0)
	while route.size() < 2 and Time.get_ticks_msec() - t0 < 15000:
		await get_tree().create_timer(0.1, true).timeout
	print("MAPTEST route found in %d ms" % (Time.get_ticks_msec() - t0))
	await get_tree().create_timer(0.5, true).timeout
	var gap := 0.0                                   # (the longest straight step of the route: a field crossed?)
	for i in range(1, route.size()):
		gap = maxf(gap, route[i].distance_to(route[i - 1]))
	print("MAPTEST pin %s route points %d, longest straight step %.0f m" % [str(pin), route.size(), gap])
	for i in range(1, route.size()):
		if route[i].distance_to(route[i - 1]) > 150.0:
			print("MAPTEST step %d/%d: %s -> %s (%.0f m)" % [i, route.size(), str(route[i - 1]), str(route[i]), route[i].distance_to(route[i - 1])])
	print("MAPTEST graph %d points" % _g_pos.size())
	if dir != "":
		get_viewport().get_texture().get_image().save_jpg(dir + "/map_2_route.jpg", 0.85)
	_zoom = 0.05
	full.queue_redraw()
	await get_tree().create_timer(0.4, true).timeout
	if dir != "":
		get_viewport().get_texture().get_image().save_jpg(dir + "/map_3_city.jpg", 0.85)
	toggle()
	await get_tree().create_timer(1.0, true).timeout
	print("MAPTEST closed: open %s paused %s" % [full_open, get_tree().paused])
	get_tree().quit()
