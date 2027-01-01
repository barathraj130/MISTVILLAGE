extends Control
## The driving HUD (hud_style.gd's look; the cockpit has its own dials). Everything on it is read from the game:
##   speed cluster  bottom right, a round gauge: the speed on its scale (eased a tenth of a second, so it never lies for
##                  long) and in figures, km/h, the gear as the car has it (R, or the gear with AUTO / MANUAL), the revs
##                  as a thin inner ring with its redline
##   status         over the cluster, only what is so right now: handbrake, headlights, indicators or hazards (as
##                  they blink), body damage. (No fuel gauge in the city: it doesn't count fuel there.)
##   where & when   top left: the story's day, the time, the weather, the road you're on (the map's own names)
##   objective      under it: what the story wants now (its goal, as the phone has it), a deadline if it has one,
##                  the distance to its pin; after 12 s unchanged it folds to one line (the objective and distance)
##   notifications  top centre: a warning (a red light jumped, a challan) slides in and fades
##   subtitles      bottom centre: who speaks, and what
## F1 still brings back Karthik's meters (life.gd show_meters), top right.

const UI := preload("res://scripts/ui/hud_style.gd")
const Prof := preload("res://scripts/drive/prof.gd")
const FOLD_SECS := 12.0

const Settings := preload("res://scripts/settings.gd")
const Jeep := preload("res://scripts/drive/jeep.gd")
var car
var fines                          # wallet and challans (fines.gd), when playing
var life                           # Karthik's stress (life.gd)
var message := ""                  # a short warning shown for a few seconds (e.g. a red light jumped)
var message_time := 0.0
var said_who := ""                 # a spoken line (a policeman, Karthik to himself): who and what, subtitled
var said := ""
var said_time := 0.0

var _kmh := 0.0                    # the speed shown, eased
var _gear_seen := ""
var _gear_pulse := 0.0             # a gear change: the gear brightens and settles
var _objective := ""
var _objective_age := 0.0
var _fold := 0.0                   # 0 open .. 1 folded
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


var _u_down := false


## U: to the nearest bunk while low on fuel (city_map.gd route_bunk), U again back; filled, the old route comes back.
func _fuel_keys() -> void:
	var c = _city()
	var m = c.get("map") if c else null
	if m == null or car == null:
		return
	var frac := float(car.get("fuel_frac")) if car.get("fuel_frac") != null else 1.0
	m.low_fuel = frac < 0.25 and not (c.walker != null or c.indoors)
	var u := Input.is_key_pressed(KEY_U)
	if u and not _u_down and (m.low_fuel or m.bunk_routed):
		m.route_bunk(not m.bunk_routed)
	_u_down = u
	if m.bunk_routed and frac > 0.9:
		m.route_bunk(false)


func _process(dt: float) -> void:
	_fuel_keys()
	_t += dt
	message_time = maxf(0.0, message_time - dt)
	said_time = maxf(0.0, said_time - dt)
	if car:
		_kmh = lerpf(_kmh, absf(car.speed) * 3.6, 1.0 - exp(-dt * 10.0))
		var g := _gear()
		if g != _gear_seen:
			_gear_pulse = 1.0 if _gear_seen != "" else 0.0
			_gear_seen = g
	_gear_pulse = maxf(0.0, _gear_pulse - dt * 2.5)
	var st = _story()
	var obj: String = str(st._goal_first) if st and st.playing() else ""
	if obj != _objective:
		_objective = obj
		_objective_age = 0.0
	_objective_age += dt
	_fold = move_toward(_fold, 1.0 if _objective_age > FOLD_SECS else 0.0, dt * 4.0)
	if st and st.clock:
		st.clock.visible = false                 # (the HUD has the day and the time now)
	queue_redraw()


## Someone says something: shown as a subtitle with their name, as the story's people speak.
func say(who: String, text: String, secs := 3.5) -> void:
	said_who = who
	said = text
	said_time = secs


func warn(text: String, secs := 3.5) -> void:
	message = text
	message_time = secs


func _city():
	return life.city if life and "city" in life else null


func _story():
	var c = _city()
	return c.story if c and "story" in c else null


func _gear() -> String:
	if car == null:
		return ""
	return "R" if car.gear == 0 else car.gear_name()


func _draw() -> void:
	var _p0 := Time.get_ticks_usec()
	_draw_all()
	Prof.add("hud_draw", _p0)


func _draw_all() -> void:
	var k := UI.s(self)
	var vs := get_viewport_rect().size
	_draw_where(k, vs)
	if said_time > 0.0:
		_draw_said(k, vs)
	if message_time > 0.0:
		_draw_message(k, vs)
	if fines and (life == null or life.show_meters):        # (F1: otherwise the phone has the wallet, his body the rest)
		_draw_meters(k, vs)
	elif life:
		_draw_vitals(k, vs)
	var c = _city()
	if car == null or car.freeze or (c and c.walker != null) or (c and c.indoors):   # (on foot, or inside: no speed
		return                                                                       #  gauge; from the driver's seat too)
	_draw_cluster(k, vs)


# ---- speed cluster: a round gauge, as the big driving games have it ----
## The dial: a dark glass disc; the speed scale round three quarters of it (major ticks every 20 km/h, numbered),
## the speed as a lit arc from zero with a needle at its end, the revs as a thin ring inside it (its redline red);
## the speed in big figures in the middle, km/h under it, the gear in a small box at the foot (AUTO / MANUAL).
const A0 := PI * 0.75                       # (the scale starts at the lower left …
const SWEEP := PI * 1.5                     #  … and runs clockwise round to the lower right)


func _draw_cluster(k: float, vs: Vector2) -> void:
	var rad := 124.0 * k
	var c := Vector2(vs.x - rad - 34.0 * k, vs.y - rad - 30.0 * k)
	var top_kmh: float = maxf(60.0, ceilf(float(car.top_speed) * 3.6 / 20.0) * 20.0) if "top_speed" in car else 160.0
	draw_circle(c + Vector2(0, 5.0 * k), rad + 6.0 * k, Color(0, 0, 0, 0.28))           # (its shadow)
	draw_circle(c, rad, Color(0.06, 0.065, 0.075, 0.86))
	draw_arc(c, rad, 0.0, TAU, 96, Color(1, 1, 1, 0.14), 2.0 * k, true)
	draw_arc(c, rad - 5.0 * k, 0.0, TAU, 96, Color(1, 1, 1, 0.05), 1.0 * k, true)
	# the scale
	var ring := rad - 16.0 * k
	draw_arc(c, ring, A0, A0 + SWEEP, 72, UI.FAINT, 6.0 * k, true)
	var n := int(top_kmh / 10.0)
	for i in n + 1:
		var a := A0 + SWEEP * i / n
		var d := Vector2.from_angle(a)
		var major := i % 2 == 0
		draw_line(c + d * (ring - (9.0 if major else 5.0) * k), c + d * (ring - 2.0 * k), Color(1, 1, 1, 0.75 if major else 0.35), (2.0 if major else 1.2) * k, true)
		if major and (n <= 16 or i % 4 == 0):
			var lp := c + d * (ring - 22.0 * k)
			UI.text(self, lp + Vector2(-16.0 * k, 4.5 * k), str(i * 10), 11.0 * k, UI.DIM, 600, HORIZONTAL_ALIGNMENT_CENTER, 32.0 * k)
	# the speed, lit along the scale (white, warming to amber, red near the top), the needle at its end
	var f := clampf(_kmh / top_kmh, 0.0, 1.0)
	if f > 0.002:
		var segs := maxi(4, int(f * 60.0))
		for s in segs:
			var a0 := A0 + SWEEP * f * s / segs
			var a1 := A0 + SWEEP * f * (s + 1) / segs
			var ff := float(s + 1) / segs * f
			var col := Color(0.95, 0.96, 1.0).lerp(UI.AMBER, clampf((ff - 0.55) / 0.25, 0.0, 1.0)).lerp(UI.RED, clampf((ff - 0.82) / 0.12, 0.0, 1.0))
			draw_arc(c, ring, a0, a1 + 0.004, 3, col, 6.0 * k, true)
	var na := A0 + SWEEP * f
	var nd := Vector2.from_angle(na)
	draw_line(c + nd * (ring - 30.0 * k), c + nd * (ring + 4.0 * k), UI.RED, 3.0 * k, true)
	draw_circle(c + nd * (ring + 4.0 * k), 2.2 * k, UI.RED)
	# the revs: a thin inner ring, its last part the redline
	var rr := ring - 38.0 * k
	var rf := clampf(car.rpm / car.redline, 0.0, 1.0)
	draw_arc(c, rr, A0, A0 + SWEEP, 60, Color(1, 1, 1, 0.08), 3.0 * k, true)
	draw_arc(c, rr, A0 + SWEEP * 0.86, A0 + SWEEP, 12, UI.fade(UI.RED, 0.45), 3.0 * k, true)
	if rf > 0.01:
		draw_arc(c, rr, A0, A0 + SWEEP * rf, maxi(3, int(rf * 40.0)), UI.RED if rf > 0.86 else Color(0.55, 0.8, 1.0, 0.9), 3.0 * k, true)
	# the figures
	UI.text(self, Vector2(c.x - rad, c.y + 14.0 * k), "%d" % roundi(_kmh), 52.0 * k, UI.INK, 700, HORIZONTAL_ALIGNMENT_CENTER, rad * 2.0)
	UI.text(self, Vector2(c.x - rad, c.y + 32.0 * k), "km/h", 12.0 * k, UI.DIM, 600, HORIZONTAL_ALIGNMENT_CENTER, rad * 2.0)
	# the gear, in its box at the foot of the dial
	var g := _gear()
	var gb := Rect2(c.x - 22.0 * k, c.y + 46.0 * k, 44.0 * k, 34.0 * k)
	var gcol := UI.AMBER.lerp(Color.WHITE, _gear_pulse * 0.6)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.35)
	sb.border_color = Color(gcol, 0.55)
	sb.set_border_width_all(maxi(1, int(1.5 * k)))
	sb.set_corner_radius_all(int(7.0 * k))
	sb.anti_aliasing = true
	draw_style_box(sb, gb)
	UI.text(self, Vector2(gb.position.x, gb.position.y + 26.0 * k), g, (24.0 + 4.0 * _gear_pulse) * k, gcol, 700, HORIZONTAL_ALIGNMENT_CENTER, gb.size.x)
	var mode := "REV" if g == "R" else ("MANUAL" if car.manual else "AUTO")
	UI.text(self, Vector2(c.x - rad, gb.end.y + 13.0 * k), mode, 9.0 * k, UI.DIM, 700, HORIZONTAL_ALIGNMENT_CENTER, rad * 2.0)
	_draw_status(k, Vector2(c.x + rad - 58.0 * k, c.y - rad - 12.0 * k))   # (clear of the phone's icon: DAMAGE was under it)
	_draw_fuel(k, Vector2(c.x - rad - 14.0 * k, c.y + rad))


## The tank beside the dial, while he drives (the user, 2026-12-28: "show the petrol and diesel level"): PETROL or
## DIESEL as the engine takes, a bar from empty to full (amber under a quarter, red and blinking under a tenth), and
## the litres left where it's one of his own (garage.gd keeps those), else how full.
func _draw_fuel(k: float, br: Vector2) -> void:
	var frac := clampf(float(car.get("fuel_frac")) if car.get("fuel_frac") != null else 1.0, 0.0, 1.0)
	var eng := str((Jeep.DRIVE_OF.get(str(car.vehicle), ["petrol_car"]) as Array)[0])
	var kind := "DIESEL" if eng.contains("diesel") else "PETROL"
	var litres := ""
	var c = _city()
	if c and c.get("garage") != null and str(c.garage.current) != "":
		var v: Dictionary = c.garage.vehicle(str(c.garage.current))
		if not v.is_empty():
			litres = "%.1f L" % float(v["fuel_l"])
	if litres == "":
		litres = "%d%%" % roundi(frac * 100.0)
	var w := 132.0 * k
	var h := 58.0 * k
	var r := Rect2(br.x - w, br.y - h, w, h)
	var m = c.get("map") if c else null
	if m != null and frac < 0.25:                         # (low: where the nearest bunk is, and U to go there)
		var nb: Dictionary = m.nearest_bunk()
		if not nb.is_empty():
			var me := Vector2(car.global_position.x, car.global_position.z)
			var km: float = ((nb["at"] as Vector2) - me).length() / 1000.0
			var ta: bool = Settings.lang() == "ta"
			var line: String
			if m.bunk_routed:
				line = ("பங்க் %.1f கி.மீ · U: திரும்ப" if ta else "Bunk %.1f km · U: back to the goal") % km
			else:
				line = ("பக்கத்து பங்க் %.1f கி.மீ · U: வழி" if ta else "Nearest bunk %.1f km · U: route") % km
			var lw := maxf(w, UI.width_of(line, 12.0 * k, 700) + 24.0 * k)
			var lr := Rect2(br.x - lw, r.position.y - 34.0 * k, lw, 28.0 * k)
			UI.panel(self, lr, k * 0.6)
			UI.text(self, Vector2(lr.position.x, lr.position.y + 19.0 * k), line, 12.0 * k, UI.AMBER, 700, HORIZONTAL_ALIGNMENT_CENTER, lw)
	UI.panel(self, r, k * 0.6)
	var col: Color = UI.GREEN
	if frac < 0.1:
		col = UI.RED if fmod(_t, 0.8) < 0.5 else UI.fade(UI.RED, 0.35)
	elif frac < 0.25:
		col = UI.AMBER
	UI.text(self, Vector2(r.position.x + 12.0 * k, r.position.y + 19.0 * k), kind, 11.0 * k, UI.DIM, 700)
	UI.text(self, Vector2(r.position.x, r.position.y + 19.0 * k), litres, 13.0 * k, col if frac < 0.25 else UI.INK, 700,
		HORIZONTAL_ALIGNMENT_RIGHT, w - 12.0 * k)
	var bar := Rect2(r.position.x + 12.0 * k, r.position.y + 29.0 * k, w - 24.0 * k, 8.0 * k)
	draw_rect(bar, Color(1, 1, 1, 0.1))
	if frac > 0.0:
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * frac, bar.size.y)), col)
	for q in [0.25, 0.5, 0.75]:
		var x: float = bar.position.x + bar.size.x * float(q)
		draw_line(Vector2(x, bar.position.y), Vector2(x, bar.end.y), Color(0, 0, 0, 0.45), 1.0 * k)
	UI.text(self, Vector2(bar.position.x, bar.end.y + 13.0 * k), "E", 10.0 * k, UI.DIM, 700)
	UI.text(self, Vector2(bar.position.x, bar.end.y + 13.0 * k), "F", 10.0 * k, UI.DIM, 700, HORIZONTAL_ALIGNMENT_RIGHT, bar.size.x)


## The status chips over the cluster, right-aligned: only what is so right now.
func _draw_status(k: float, at: Vector2) -> void:
	var chips: Array = []                       # [label, colour, kind]
	if car.in_handbrake:
		chips.append(["P", UI.AMBER, "text"])
	if car.lights_on:
		chips.append(["1 LIGHT OUT", UI.AMBER, "text"] if car.one_lamp() else ["LIGHTS", UI.GREEN, "text"])
	var blink := fmod(_t, 0.8) < 0.45
	if car.indicator == 2:
		chips.append(["HAZARDS", UI.AMBER if blink else UI.FAINT, "text"])
	elif car.indicator == 1:
		chips.append(["", UI.GREEN if blink else UI.FAINT, "left"])
	elif car.indicator == -1:
		chips.append(["", UI.GREEN if blink else UI.FAINT, "right"])
	var dmg := 0.0
	for z in car.damage:
		dmg = maxf(dmg, float(car.damage[z]))
	if dmg > 0.02:
		chips.append(["DAMAGE %d%%" % roundi(dmg * 100.0), UI.RED if dmg > 0.6 else UI.AMBER, "text"])
	var x := at.x
	var h := 26.0 * k
	for c in chips:
		var cw: float = (UI.width_of(c[0], 12.0 * k, 700) + 20.0 * k) if c[2] == "text" else 30.0 * k
		x -= cw
		var rr := Rect2(x, at.y - h, cw, h)
		UI.panel(self, rr, k * 0.6)
		var col: Color = c[1]
		if c[2] == "text":
			UI.text(self, Vector2(rr.position.x, rr.position.y + 17.5 * k), c[0], 12.0 * k, col, 700, HORIZONTAL_ALIGNMENT_CENTER, cw)
		else:                                            # an indicator: a small arrow that blinks
			var m := rr.get_center()
			var d := -1.0 if c[2] == "left" else 1.0
			draw_colored_polygon(PackedVector2Array([m + Vector2(7.0 * d, 0) * k, m + Vector2(-4.0 * d, -6.0) * k,
				m + Vector2(-4.0 * d, 6.0) * k]), col)
		x -= 8.0 * k


# ---- where and when, and the objective ----
func _draw_where(k: float, vs: Vector2) -> void:
	if fines == null:
		return
	var sim = fines.sim
	var st = _story()
	var m: float = sim.minute
	var hh := int(m / 60.0) % 24
	var clock := "%d:%02d %s" % [(hh + 11) % 12 + 1, int(m) % 60, "AM" if hh < 12 else "PM"]
	var wx: String = str(sim.WEATHER.get(sim.weather, {}).get("label", "")) if "WEATHER" in sim else ""
	var head := clock                                # (the clock only: no day number, the user's choice)
	var c = _city()
	var road: String = c.map.road_here if c and "map" in c and c.map and "road_here" in c.map else ""
	var x := 30.0 * k
	var y := 30.0 * k
	var w := 420.0 * k
	var lines_h := 58.0 * k
	var has_obj := _objective != ""
	var oh := 0.0
	if has_obj:
		var two := _fold_two(k, 420.0 * k)
		oh = lerpf(96.0, 56.0 if two else 34.0, _fold) * k
	var r := Rect2(x, y, w, lines_h + oh)
	UI.panel(self, r, k, 1.0, UI.AMBER if has_obj else Color(0, 0, 0, 0))
	UI.text(self, Vector2(x + 20.0 * k, y + 26.0 * k), head, 16.0 * k, UI.INK, 600)
	if wx != "":
		UI.text(self, Vector2(x, y + 26.0 * k), wx, 15.0 * k, UI.DIM, 500, HORIZONTAL_ALIGNMENT_RIGHT, w - 20.0 * k)
	UI.text(self, Vector2(x + 20.0 * k, y + 47.0 * k), road if road != "" else "Coimbatore", 14.0 * k, UI.DIM, 500,
		HORIZONTAL_ALIGNMENT_LEFT, w - 40.0 * k)
	if not has_obj:
		return
	var dist_s := ""
	if c and "map" in c and c.map and c.map.pin != null and car:
		var dd: float = (c.map.pin - Vector2(car.global_position.x, car.global_position.z)).length()
		dist_s = "%.1f km" % (dd / 1000.0) if dd > 950.0 else "%d m" % (int(dd / 10.0) * 10)
	if _fold >= 0.99:                                    # folded: the objective's first line and the distance, small
		draw_line(Vector2(x + 20.0 * k, y + lines_h), Vector2(r.end.x - 20.0 * k, y + lines_h), UI.FAINT, maxf(1.0, k))
		# (on two lines when it's long: cut at one, its end was lost, the key with it — the user, 2026-12-19: "( / )"
		#  for the hazards never showed)
		draw_multiline_string(UI.font(500), Vector2(x + 20.0 * k, y + lines_h + 23.0 * k), _objective.get_slice("\n", 0),
			HORIZONTAL_ALIGNMENT_LEFT, w - 120.0 * k, int(14.0 * k), 2, UI.INK)
		if dist_s != "":
			UI.text(self, Vector2(x, y + lines_h + 23.0 * k), dist_s, 13.0 * k, UI.GREEN, 700, HORIZONTAL_ALIGNMENT_RIGHT, w - 20.0 * k)
		return
	var a := 1.0 - _fold
	draw_line(Vector2(x + 20.0 * k, y + lines_h), Vector2(r.end.x - 20.0 * k, y + lines_h), UI.fade(UI.FAINT, a), maxf(1.0, k))
	var tag := "OBJECTIVE"
	var cur: Dictionary = st.cur if st else {}
	if cur.has("by"):                                    # a deadline: when it's due
		var hm: PackedStringArray = str(cur["by"]).split(":")
		var bh := int(hm[0])
		tag += "   ·   BY %d:%s %s" % [(bh + 11) % 12 + 1, hm[1], "AM" if bh < 12 else "PM"]
	UI.text(self, Vector2(x + 20.0 * k, y + lines_h + 24.0 * k), tag, 11.0 * k, UI.fade(UI.AMBER, a), 700)
	var obj_font := UI.font(500)
	draw_multiline_string(obj_font, Vector2(x + 20.0 * k, y + lines_h + 48.0 * k), _objective, HORIZONTAL_ALIGNMENT_LEFT,
		w - 40.0 * k, int(17.0 * k), 2, UI.fade(UI.INK, a))
	if dist_s != "":
		UI.text(self, Vector2(x, y + lines_h + 24.0 * k), dist_s, 13.0 * k, UI.fade(UI.GREEN, a), 700, HORIZONTAL_ALIGNMENT_RIGHT, w - 20.0 * k)


func _fold_two(k: float, w: float) -> bool:
	return UI.width_of(_objective.get_slice("\n", 0), 14.0 * k, 500) > w - 120.0 * k


# ---- notifications and subtitles ----
func _draw_message(k: float, vs: Vector2) -> void:
	var a := clampf(message_time * 2.0, 0.0, 1.0)
	var slide := (1.0 - clampf((3.5 - message_time) * 6.0, 0.0, 1.0)) * -14.0 * k   # (in from above, once)
	var w := minf(UI.width_of(message, 18.0 * k, 600) + 60.0 * k, vs.x - 80.0 * k)
	var r := Rect2(vs.x * 0.5 - w * 0.5, 34.0 * k + slide, w, 50.0 * k)
	UI.panel(self, r, k, a, UI.RED)
	UI.text(self, Vector2(r.position.x + 8.0 * k, r.position.y + 32.0 * k), message, 18.0 * k, UI.fade(UI.INK, a), 600,
		HORIZONTAL_ALIGNMENT_CENTER, w - 16.0 * k)


func _draw_said(k: float, vs: Vector2) -> void:
	var a := clampf(said_time * 2.0, 0.0, 1.0)
	var w := minf(880.0 * k, vs.x - 80.0 * k)
	var r := Rect2(vs.x * 0.5 - w * 0.5, vs.y - 200.0 * k, w, 112.0 * k)
	UI.panel(self, r, k, a)
	UI.text(self, r.position + Vector2(24, 34) * k, said_who, 17.0 * k, UI.fade(UI.AMBER, a), 600)
	draw_multiline_string(UI.font(400), r.position + Vector2(24, 66) * k, said, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 48.0 * k,
		int(21.0 * k), 2, UI.fade(UI.INK, a))


# ---- F1: the wallet and Karthik's meters ----
## Karthik's body, always on screen, top right (the user, 2026-12-30: health shown, and where are stress and
## the rest): four bars in a small panel in the top right corner (2026-12-30: moved there from beside the minimap). Health (life.gd 100 - hurt),
## Food (energy), Rest (100 - tiredness): full is well. Stress: full is bad. Each bar green when he's fine, amber,
## then red; Health beats when it's low and flashes when he's just been hurt. (F1's wallet panel, which has them too, takes the corner when it's on.)
func _draw_vitals(k: float, vs: Vector2) -> void:
	var c2 := self
	if life == null or not "hurt" in life:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var since := now - float(life.get("hit_ms") if life.get("hit_ms") != null else -100000) / 1000.0
	var rows := [["Health", 1.0 - float(life.hurt) / 100.0, true], ["Hunger", 1.0 - float(life.energy) / 100.0, false],
		["Rest", 1.0 - float(life.tiredness) / 100.0, true], ["Stress", float(life.stress) / 100.0, false]]
	if not life.rest_stress_on():                                  # (rest and stress gone: the user, 2027-01-01)
		rows.resize(2)
	var w := 236.0 * k
	var rh := 28.0 * k
	var h := rows.size() * rh + 16.0 * k
	var r := Rect2(vs.x - w - 30.0 * k, 30.0 * k, w, h)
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
		UI.text(c2, Vector2(r.position.x + 14.0 * k, y + 15.0 * k), row[0], 15.0 * k, UI.INK if health else UI.DIM, 600 if health else 500)
		var bx := r.position.x + 86.0 * k
		var bw := w - 102.0 * k
		var bh := (9.0 if health else 6.0) * k
		var by := y + 10.0 * k - bh * 0.5
		c2.draw_rect(Rect2(bx, by, bw, bh), Color(1, 1, 1, 0.1))
		if v > 0.0:
			c2.draw_rect(Rect2(bx, by, bw * v, bh), col)
		y += rh


func _draw_meters(k: float, vs: Vector2) -> void:
	var w := 260.0 * k
	var x := vs.x - w - 30.0 * k
	var y := 30.0 * k
	var rows: Array = []
	if life:
		rows = [["Energy", 1.0 - life.energy / 100.0, life.energy / 100.0], ["Tired", life.tiredness / 100.0, life.tiredness / 100.0],
			["Stress", life.stress / 100.0, life.stress / 100.0], ["Hurt", life.hurt / 100.0, life.hurt / 100.0]]
		if not life.rest_stress_on():
			rows = [rows[0], rows[3]]
	var bail = life.city.bail if life and life.city and "bail" in life.city else null
	var h := 44.0 * k + (20.0 * k if fines.challans.size() > 0 else 0.0) + rows.size() * 24.0 * k + (26.0 * k if bail and bail.active else 0.0)
	UI.panel(self, Rect2(x, y, w, h), k)
	var cy := y + 28.0 * k
	UI.text(self, Vector2(x + 18.0 * k, cy), "Wallet", 14.0 * k, UI.DIM, 500)
	UI.text(self, Vector2(x, cy), fines.rupees(fines.sim.money), 16.0 * k, UI.INK, 600, HORIZONTAL_ALIGNMENT_RIGHT, w - 18.0 * k)
	if fines.challans.size() > 0:
		cy += 20.0 * k
		UI.text(self, Vector2(x + 18.0 * k, cy), "Challans due", 13.0 * k, UI.fade(UI.RED, 0.9), 500)
		UI.text(self, Vector2(x, cy), fines.rupees(fines.owed()), 14.0 * k, UI.RED, 600, HORIZONTAL_ALIGNMENT_RIGHT, w - 18.0 * k)
	cy += 10.0 * k
	for row in rows:                                     # green good .. red bad
		cy += 24.0 * k
		var bad: float = row[1]
		UI.text(self, Vector2(x + 18.0 * k, cy), row[0], 13.0 * k, UI.DIM, 500)
		var bx := x + 90.0 * k
		var bw := w - 108.0 * k
		draw_rect(Rect2(bx, cy - 8.0 * k, bw, 6.0 * k), UI.FAINT)
		var col := UI.GREEN.lerp(UI.AMBER, clampf(bad * 2.0, 0.0, 1.0))
		if bad > 0.5:
			col = UI.AMBER.lerp(UI.RED, (bad - 0.5) * 2.0)
		draw_rect(Rect2(bx, cy - 8.0 * k, bw * clampf(float(row[2]), 0.0, 1.0), 6.0 * k), col)
	if bail and bail.active:                             # (F1: the bail's count too)
		cy += 26.0 * k
		UI.text(self, Vector2(x + 18.0 * k, cy), "Bail  ·  strikes %d  ·  lates %d  ·  suspicion %d" % [bail.strikes.size(), bail.lates,
			roundi(bail.suspicion)], 12.0 * k, UI.fade(UI.AMBER, 0.9), 500)
