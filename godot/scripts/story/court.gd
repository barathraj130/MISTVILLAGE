extends Control
## The trial (STORY_BIBLE.md Act 6): the Sessions Court puts the night to Karthik, point by point, and he answers with
## what he found. Each of the prosecution's points ("claims") is shown with the evidence he has (story.gd's
## `evidence`: tag → title, body, paid); 1–9 or a click puts one before the court. The right one answers the point;
## one he paid for is objected to ("bought: it walks on one leg") and needs a second, honest one beside it; a wrong
## one costs the court's patience. Then Sundaram's journey reconstruction: the city map, the clock running from
## 9:45 to 11:10 PM, Karthik's way (the hotel, Ashwin's door, home) and the SUV's (Raghavan's gate, the Lawley Road
## camera, Pudhur Vayal) side by side, each moment with its evidence. Enter at the end: the verdict is the court's.

signal finished(result: Dictionary)

var lang := "en"
var font: Font
var claims: Array = []
var wall_broken := {}                      # "claim_<i>" → the evidence tag he tied to it on his wall (story.gd): a hint
var evidence := {}                         # tag → {title, body, paid}
var places := {}                           # the chapter's places (x, z)
var map_segs := {}                         # city_map.gd's all_segs: class → segment pairs
var skip := false

var _i := 0                                # the claim before the court
var _given: Array = []                     # tags put before it, this claim
var _say := ""                             # the last thing said (judge, prosecutor, Sundaram)
var _say_who := ""
var _patience := 3
var _won := 0
var _phase := "claims"                     # claims → replay → done
var _t := 0.0
var _keys := {}
var _tags: Array = []
# (the screen: what's under the mouse, looked at, flying to the bench; the last thing said, typed out; stamps)
const Style := preload("res://scripts/ui/hud_style.gd")
const Doc := preload("res://scripts/ui/doc_kit.gd")
## The papers behind the evidence (a tag → the story item he carries): held up before the court, the paper itself
## lies beside the card, as it looks in his pocket and on his wall (doc_kit.gd).
const PAPERS := {"E09": "e09_note", "E11": "e11_jobcard", "E12": "e12_chats", "E13": "pandi_msgs", "E15": "e15_ledger_book",
	"E16": "e16_patta", "E17": "pm_fake"}
static var _papers := {}                   # item id → the item, read once from the story
var _hover := -1
var _inspect := -1                         # a card held up to read in full (right-click), or -1
var _fly := {}                             # {"tag", "from": Rect2, "t"}: a card on its way to the bench
var _shake := {}                           # tag → time: a card the judge waved away
var _stamp := {}                           # {"text", "col", "t"} across the point
var _results: Array = []                   # each point: true answered, false it stood
var _last_say := ""
var _say_t := 0.0                          # (when the last line began: typed out from there)
var _clock := 0.0                          # (seconds on this screen, for the animations)
var _paused := false
var _replay_min := 0.0                     # the replay's clock, minutes
var _tray_hint := true                     # (the first point: how to put a card forward, once)

const T0 := 21.0 * 60 + 45.0               # the replay's clock: 9:45 PM …
const T1 := 23.0 * 60 + 10.0               # … 11:10 PM
# [minute, place, what proves it]
const KARTHIK := [[1305.0, "home", "E04"], [1310.0, "hotel", "E04"], [1340.0, "ashwin", "E05"], [1385.0, "home", "E05"]]
const SUV := [[1320.0, "raghavan_house", "E02"], [1332.0, "lawley_junction", "E02"], [1355.0, "pudhur_vayal", "E08"],
	[1365.0, "pudhur_vayal", "E17"], [1390.0, "pudhur_vayal", "E13"]]


func L(d) -> String:
	if d is Dictionary:
		return str(d.get(lang, d.get("en", "")))
	return str(d)


func start(spec: Dictionary, ev: Dictionary, language: String, testing: bool) -> void:
	lang = language
	font = ThemeDB.fallback_font
	claims = spec.get("claims", [])
	evidence = ev
	skip = testing
	_tags = evidence.keys().filter(func(t): return str(t).begins_with("E"))   # (the evidence, not the leads)
	_tags.sort_custom(func(a, b): return int(str(a).substr(1)) < int(str(b).substr(1)))
	_i = 0
	_results.clear()
	_inspect = -1
	_fly = {}
	_stamp = {}
	_paused = false
	_tray_hint = true
	_replay_min = T0
	_given.clear()
	_patience = 3
	_won = 0
	_phase = "claims"
	_t = 0.0
	_say_who = L({"en": "Public Prosecutor", "ta": "அரசு வழக்கறிஞர்"})
	_say = L(claims[0]["claim"]) if not claims.is_empty() else ""
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	visible = true


func _process(dt: float) -> void:
	if not visible:
		return
	_t += dt
	_clock += dt
	if _say != _last_say:
		_last_say = _say
		_say_t = _clock
	if not _fly.is_empty() and _clock - float(_fly["t"]) > 0.6:
		_fly = {}
	queue_redraw()
	if _phase == "claims":
		for i in mini(_tags.size(), 9):
			var down := Input.is_key_pressed(KEY_1 + i)
			if down and not _keys.get(i, false):
				_present(str(_tags[i]))
			_keys[i] = down
		if skip and "--courtlook" in OS.get_cmdline_user_args() and _i == 0 and _clock < 6.0:   # (testing: the tray
			_hover = 0 if _clock < 3.0 else -1                                                 #  hovered, then a card
			_inspect = 0 if _clock >= 3.0 and _clock < 5.5 else -1                             #  held up: pictured)
			for pair in [[2.6, "court_hover"], [4.6, "court_inspect"]]:
				if _clock >= pair[0] and _clock - dt < pair[0]:
					_picture.call_deferred(str(pair[1]))
			return
		if skip and _t > 1.2:                          # (testing: the right one, or what there is)
			_t = 0.0
			var want: Array = claims[_i]["answers"]
			var pick := ""
			for tg in want:
				if evidence.has(tg) and not tg in _given:
					pick = tg
					break
			_present(pick if pick != "" else str(_tags[0]))
	elif _phase == "replay":
		var rate := 12.0 if skip else (9.0 if Input.is_key_pressed(KEY_RIGHT) else 3.0)   # (→ held: faster)
		if not _paused:
			_replay_min += dt * rate
		if _replay_min >= T1 + 3.0:
			_replay_min = T1
			_phase = "done"
			_t = 0.0
	elif _phase == "done":
		if Input.is_key_pressed(KEY_ENTER) or (skip and _t > 1.5):
			_rise()


func _picture(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://%s_%s.jpg" % [name, lang]), 0.85)
	print("COURTSHOT %s" % name)


## The court rises: the verdict is the court's (story.gd).
func _rise() -> void:
	if not visible:
		return
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	finished.emit({"won": _won, "of": claims.size()})


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		_hover = -1
		if _phase == "claims" and _inspect < 0:
			for i in _tags.size():
				if _card(i).has_point(e.position):
					_hover = i
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _hover >= 0 or _phase != "claims" else Control.CURSOR_ARROW
	elif e is InputEventMouseButton and e.pressed:
		var mb := e as InputEventMouseButton
		if _phase == "claims":
			if _inspect >= 0:                              # (a card held up: Present, or put it back)
				if mb.button_index == MOUSE_BUTTON_LEFT and _present_button().has_point(mb.position):
					_send(_inspect)
					_inspect = -1
				else:
					_inspect = -1
			else:
				for i in _tags.size():
					if _card(i).has_point(mb.position):
						if mb.button_index == MOUSE_BUTTON_RIGHT:
							_inspect = i
						elif mb.button_index == MOUSE_BUTTON_LEFT:
							_send(i)
		elif _phase == "replay" or _phase == "done":
			if _phase == "done" and _rise_button().has_point(mb.position):
				_rise()
			elif _timeline().grow(12.0).has_point(mb.position):   # (click the timeline: that moment of the night)
				var tl := _timeline()
				_replay_min = lerpf(T0, T1, clampf((mb.position.x - tl.position.x) / tl.size.x, 0.0, 1.0))
				if _phase == "done":
					_phase = "replay"
			else:
				_paused = not _paused
	elif e is InputEventKey and e.pressed and not e.echo:
		var ke := e as InputEventKey
		if ke.keycode == KEY_SPACE and _phase == "replay":
			_paused = not _paused
		elif ke.keycode == KEY_ESCAPE and _inspect >= 0:
			_inspect = -1
	accept_event()


## A card to the bench: it flies up from the tray, then the court answers.
func _send(i: int) -> void:
	_tray_hint = false
	_fly = {"tag": str(_tags[i]), "from": _card(i), "t": _clock}
	_present(str(_tags[i]))


## A card put before the court.
func _present(tag: String) -> void:
	if tag == "" or _phase != "claims":
		return
	var c: Dictionary = claims[_i]
	var want: Array = c["answers"]
	if not tag in want:
		_patience -= 1
		_shake[tag] = _clock
		_stamp = {"text": L({"en": "NOT RELEVANT", "ta": "பொருந்தாது"}), "col": Style.AMBER, "t": _clock}
		_say_who = L({"en": "The judge", "ta": "நீதிபதி"})
		_say = L({"en": "Counsel, how is that relevant to this point?", "ta": "வழக்கறிஞரே, இந்த விஷயத்துக்கு இது எப்படி பொருந்தும்?"})
		print("COURT %d: %s doesn't answer it (patience %d)" % [_i, tag, _patience])
		if _patience <= 0:
			_say = L({"en": "Move on. The court will note the point stands.", "ta": "அடுத்தது. இந்த விஷயம் நிக்குதுன்னு கோர்ட் குறிச்சுக்கும்."})
			_next_claim(false)
		return
	if tag in _given:
		return
	_given.append(tag)
	var honest := 0
	var bought := 0
	var doubt := {}
	for tg in _given:
		var ev: Dictionary = evidence.get(tg, {})
		var backed := false                             # (a doubtful card stands if what backs it is in evidence)
		for u in ev.get("doubt_unless", []):
			backed = backed or evidence.has(u)
		if bool(ev.get("paid", false)):
			bought += 1
		elif not (ev.get("doubt", {}) as Dictionary).is_empty() and not backed:
			bought += 1
			doubt = ev["doubt"]
		else:
			honest += 1
	if honest == 0 and not doubt.is_empty():            # only a card they can pick at: their objection
		_say_who = L({"en": "Public Prosecutor", "ta": "அரசு வழக்கறிஞர்"})
		_say = L(doubt)
		_stamp = {"text": L({"en": "OBJECTION!", "ta": "ஆட்சேபனை!"}), "col": Style.RED, "t": _clock}
		print("COURT %d: %s objected (doubt)" % [_i, tag])
		return
	if honest == 0:                                     # only bought: the defence of the other side
		_say_who = L({"en": "Public Prosecutor", "ta": "அரசு வழக்கறிஞர்"})
		_say = L({"en": "Objection! The accused paid for this. A fact bought at a gate walks on one leg.", "ta": "ஆட்சேபனை! இதுக்கு குற்றம் சாட்டப்பட்டவர் காசு குடுத்திருக்கார். கேட்ல வாங்கின உண்மை ஒரு கால்ல தான் நடக்கும்."})
		_stamp = {"text": L({"en": "OBJECTION!", "ta": "ஆட்சேபனை!"}), "col": Style.RED, "t": _clock}
		print("COURT %d: %s objected (bought)" % [_i, tag])
		return
	print("COURT %d: answered with %s" % [_i, tag])
	_say_who = L({"en": "Advocate Sundaram", "ta": "வக்கீல் சுந்தரம்"})
	_say = L(c["answer"])
	_stamp = {"text": L({"en": "ANSWERED", "ta": "பதில் சொல்லியாச்சு"}), "col": Style.GREEN, "t": _clock}
	_next_claim(true)


func _next_claim(won: bool) -> void:
	if won:
		_won += 1
	_results.append(won)
	_i += 1
	_given.clear()
	_patience = 3
	if _i >= claims.size():
		_phase = "replay"
		_t = 0.0
		_replay_min = T0
		return


# ---- drawing ----
## (all sizes in "k": 1.0 at 1080 lines, hud_style.gd)
func _k() -> float:
	return Style.s(self)


## The evidence tray along the bottom: cards in rows, centred.
func _card(i: int) -> Rect2:
	var vs := get_viewport_rect().size
	var k := _k()
	var w := 280.0 * k
	var h := 150.0 * k
	var gap := 14.0 * k
	var cols := maxi(1, mini(_tags.size(), int((vs.x - 80.0 * k) / (w + gap))))
	var rows := ceili(_tags.size() / float(cols))
	var row := floori(i / float(cols))
	var in_row := mini(cols, _tags.size() - row * cols)
	var x0 := (vs.x - (in_row * (w + gap) - gap)) * 0.5
	var y0 := vs.y - 40.0 * k - rows * (h + gap) + gap
	var r := Rect2(x0 + (i % cols) * (w + gap), y0 + row * (h + gap), w, h)
	if i == _hover:
		r.position.y -= 14.0 * k                         # (lifted under the mouse)
	if _shake.has(str(_tags[i])):
		var a := _clock - float(_shake[str(_tags[i])])
		if a < 0.4:
			r.position.x += sin(a * 60.0) * (1.0 - a / 0.4) * 10.0 * k
	return r


func _present_button() -> Rect2:
	var vs := get_viewport_rect().size
	var k := _k()
	return Rect2(vs.x * 0.5 - 130.0 * k + _paper_dx(), vs.y * 0.5 + 150.0 * k, 260.0 * k, 54.0 * k)


## The card held up: its paper, if it has one (the item, from the story's files).
func _paper_of(tag: String) -> Dictionary:
	if not PAPERS.has(tag):
		return {}
	if _papers.is_empty():
		var walk := func(o, me):
			if o is Dictionary:
				var it = o.get("item")
				if it is Dictionary and str(it.get("id", "")) in PAPERS.values():
					_papers[str(it["id"])] = it
				for v in o.values():
					me.call(v, me)
			elif o is Array:
				for v in o:
					me.call(v, me)
		walk.call(JSON.parse_string(FileAccess.get_file_as_string("res://story/slice.json")), walk)
		_papers["_read"] = {}
	return _papers.get(str(PAPERS[tag]), {})


## How far right the held-up card moves to make room for its paper on the left.
func _paper_dx() -> float:
	if _inspect < 0 or _inspect >= _tags.size() or _paper_of(str(_tags[_inspect])).is_empty():
		return 0.0
	return get_viewport_rect().size.x * 0.2


func _rise_button() -> Rect2:
	var vs := get_viewport_rect().size
	var k := _k()
	return Rect2(vs.x - 340.0 * k, vs.y - 92.0 * k, 300.0 * k, 56.0 * k)


func _timeline() -> Rect2:
	var vs := get_viewport_rect().size
	var k := _k()
	return Rect2(60.0 * k, vs.y - 150.0 * k, vs.x - 120.0 * k, 10.0 * k)


## Text placed by its right edge or its middle (draw_string aligns only within a width).
func _at(pos: Vector2, t: String, size: float, col: Color, weight: int, align: int) -> void:
	var w := Style.width_of(t, size, weight)
	var x := pos.x - (w if align == HORIZONTAL_ALIGNMENT_RIGHT else w * 0.5)
	Style.text(self, Vector2(x, pos.y), t, size, col, weight)


func _who_col() -> Color:
	if _say_who == L({"en": "Public Prosecutor", "ta": "அரசு வழக்கறிஞர்"}):
		return Style.RED
	if _say_who == L({"en": "The judge", "ta": "நீதிபதி"}):
		return Style.AMBER
	return Color(0.45, 0.68, 1.0)                         # (Sundaram, his side)


func _draw() -> void:
	var vs := get_viewport_rect().size
	var k := _k()
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.07, 0.05, 0.035, 0.95))   # the court behind, all but hidden
	for i in 8:                                          # (a vignette: darker towards the edges)
		var g := 1.0 - i / 8.0
		draw_rect(Rect2(Vector2.ZERO, Vector2(vs.x, vs.y * 0.04 * g)), Color(0, 0, 0, 0.06))
		draw_rect(Rect2(Vector2(0, vs.y * (1.0 - 0.06 * g)), Vector2(vs.x, vs.y * 0.06 * g)), Color(0, 0, 0, 0.06))
	if _phase == "claims":
		_draw_claims(vs, k)
	else:
		_draw_replay(vs, k)
	draw_rect(Rect2(0, 0, vs.x, 64.0 * k), Color(0.05, 0.035, 0.025, 0.95))
	draw_rect(Rect2(0, 64.0 * k, vs.x, maxf(1.0, k)), Color(0.95, 0.72, 0.32, 0.35))
	Style.text(self, Vector2(32.0 * k, 41.0 * k), L({"en": "Principal Sessions Court, Coimbatore  ·  S.C. No. 412  ·  State vs. Karthik M.", "ta": "முதன்மை அமர்வு நீதிமன்றம், கோவை  ·  வழக்கு எண் 412  ·  அரசு எதிர் கார்த்திக் ம."}),
		19.0 * k, Color(0.95, 0.88, 0.7), 600)
	if _phase == "claims":                               # the judge's patience: three gavels
		var lbl := L({"en": "The judge's patience", "ta": "நீதிபதியின் பொறுமை"})
		var x := vs.x - 32.0 * k - 3 * 30.0 * k
		Style.text(self, Vector2(x - Style.width_of(lbl, 15.0 * k) - 14.0 * k, 39.0 * k), lbl, 15.0 * k, Style.DIM)
		for g in 3:
			_gavel(Vector2(x + g * 30.0 * k + 12.0 * k, 32.0 * k), k, g < _patience)


func _gavel(at: Vector2, k: float, on: bool) -> void:
	var col := Color(0.95, 0.72, 0.32) if on else Color(1, 1, 1, 0.15)
	draw_set_transform(at, -0.6, Vector2.ONE)
	draw_rect(Rect2(Vector2(-9, -5) * k, Vector2(18, 10) * k), col)            # the head
	draw_rect(Rect2(Vector2(-1.5, 5) * k, Vector2(3, 13) * k), col)            # the handle
	draw_set_transform(Vector2.ZERO)


func _draw_claims(vs: Vector2, k: float) -> void:
	var c: Dictionary = claims[mini(_i, claims.size() - 1)]
	var colw := minf(vs.x - 120.0 * k, 1280.0 * k)
	var x0 := (vs.x - colw) * 0.5
	# the points, as pips: answered green, stood red, this one gold
	var py := 96.0 * k
	var pw := 44.0 * k
	var px := x0
	Style.text(self, Vector2(px, py + 6.0 * k), L({"en": "The prosecution's case", "ta": "அரசு தரப்பு வழக்கு"}), 15.0 * k, Style.DIM, 500)
	px += Style.width_of(L({"en": "The prosecution's case", "ta": "அரசு தரப்பு வழக்கு"}), 15.0 * k, 500) + 18.0 * k
	for j in claims.size():
		var col := Color(1, 1, 1, 0.14)
		if j < _results.size():
			col = Style.GREEN if _results[j] else Style.RED
		elif j == _i:
			col = Style.AMBER.lerp(Color.WHITE, 0.25 * (0.5 + 0.5 * sin(_clock * 4.0)))
		draw_rect(Rect2(px + j * (pw + 6.0 * k), py - 4.0 * k, pw, 8.0 * k), col)
	Style.text(self, Vector2(px + claims.size() * (pw + 6.0 * k) + 10.0 * k, py + 6.0 * k),
		L({"en": "point %d of %d", "ta": "%d / %d"}) % [mini(_i + 1, claims.size()), claims.size()], 15.0 * k, Style.DIM)
	# the point itself
	var th := Style.font(600).get_multiline_string_size(L(c["claim"]), HORIZONTAL_ALIGNMENT_LEFT, colw - 52.0 * k, int(32.0 * k), 4).y
	var cr := Rect2(x0, 128.0 * k, colw, maxf(150.0 * k, th + 74.0 * k))   # (as tall as the point: Tamil runs longer)
	Style.panel(self, cr, k, 1.0, Style.RED)
	Style.text(self, cr.position + Vector2(26.0 * k, 36.0 * k), L({"en": "The prosecution says", "ta": "அரசு தரப்பு சொல்லுது"}).to_upper(), 13.0 * k, Color(Style.RED, 0.9), 600)
	draw_multiline_string(Style.font(600), cr.position + Vector2(26.0 * k, 76.0 * k), L(c["claim"]), HORIZONTAL_ALIGNMENT_LEFT,
		colw - 52.0 * k, int(32.0 * k), 4, Style.INK)
	# who spoke last, typed out
	var sr := Rect2(x0, cr.end.y + 18.0 * k, colw, 128.0 * k)
	var said: String = _say if _say != L(c["claim"]) else ""
	if said != "":
		Style.panel(self, sr, k, 0.9)
		var wc := _who_col()
		draw_circle(sr.position + Vector2(48.0 * k, 52.0 * k), 24.0 * k, Color(wc, 0.25))
		draw_arc(sr.position + Vector2(48.0 * k, 52.0 * k), 24.0 * k, 0.0, TAU, 32, wc, 2.0 * k, true)
		_at(sr.position + Vector2(48.0 * k, 61.0 * k), _say_who.split(" ")[-1].substr(0, 1).to_upper(), 24.0 * k, wc, 700, HORIZONTAL_ALIGNMENT_CENTER)
		Style.text(self, sr.position + Vector2(92.0 * k, 36.0 * k), _say_who, 17.0 * k, wc, 600)
		var n := int((_clock - _say_t) * 55.0)
		draw_multiline_string(Style.font(), sr.position + Vector2(92.0 * k, 66.0 * k), said.substr(0, n), HORIZONTAL_ALIGNMENT_LEFT,
			colw - 120.0 * k, int(20.0 * k), 3, Color(1, 1, 1, 0.92))
	# the stamp across the point: answered, objection, not relevant
	if not _stamp.is_empty():
		var a := _clock - float(_stamp["t"])
		if a < 1.6:
			var sc := 1.0 + maxf(0.0, 0.35 - a) * 1.6
			var al := clampf(1.6 - a, 0.0, 1.0)
			var txt := str(_stamp["text"])
			var sz := 54.0 * k
			var w := Style.width_of(txt, sz, 700)
			draw_set_transform(cr.get_center() + Vector2(colw * 0.22, 0), -0.12, Vector2(sc, sc))
			var col: Color = _stamp["col"]
			draw_rect(Rect2(Vector2(-w * 0.5 - 18.0 * k, -sz * 0.75), Vector2(w + 36.0 * k, sz * 1.15)), Color(col, al), false, 4.0 * k)
			Style.text(self, Vector2(-w * 0.5, sz * 0.25), txt, sz, Color(col, al), 700)
			draw_set_transform(Vector2.ZERO)
	# the tray: his evidence
	var top := _card(0).position.y if not _tags.is_empty() else vs.y
	Style.text(self, Vector2(x0, top - 22.0 * k), L({"en": "Your evidence", "ta": "உங்க சாட்சியம்"}).to_upper(), 15.0 * k, Style.DIM, 600)
	if _tray_hint:
		var hint := L({"en": "click a card to put it before the court  ·  right-click to read it", "ta": "கார்டை கிளிக் பண்ணி கோர்ட் முன்னாடி வைங்க  ·  ரைட்-கிளிக்: படிக்க"})
		_at(Vector2(x0 + colw, top - 22.0 * k), hint, 16.0 * k, Color(1, 1, 1, 0.65 + 0.2 * sin(_clock * 2.5)), 400, HORIZONTAL_ALIGNMENT_RIGHT)
	var wb := str(wall_broken.get("claim_%d" % _i, ""))      # (worked out on his wall: a pin on that card, no more)
	for i in _tags.size():
		if not _fly.is_empty() and str(_fly["tag"]) == str(_tags[i]):
			continue
		_draw_card(_card(i), i, k, str(_tags[i]) == wb)
	if _hover >= 0 and _hover < _tags.size():                 # (under the mouse: the whole of it, above the tray)
		var ev: Dictionary = evidence[_tags[_hover]]
		var body := L(ev.get("body", ""))
		if body != "":
			var hr := Rect2(x0, top - 116.0 * k, colw, 70.0 * k)
			Style.panel(self, hr, k, 0.95, Style.AMBER)
			Style.text(self, hr.position + Vector2(20.0 * k, 28.0 * k), L(ev.get("title", _tags[_hover])), 16.0 * k, Style.AMBER, 600)
			Style.text(self, hr.position + Vector2(20.0 * k, 54.0 * k), body, 16.0 * k, Style.INK, 400, HORIZONTAL_ALIGNMENT_LEFT, colw - 40.0 * k)
	if not _fly.is_empty():                                   # (on its way to the bench)
		var a := clampf((_clock - float(_fly["t"])) / 0.45, 0.0, 1.0)
		var from: Rect2 = _fly["from"]
		var to := Rect2(cr.get_center() - from.size * 0.3, from.size * 0.6)
		var e := 1.0 - pow(1.0 - a, 3.0)
		var r := Rect2(from.position.lerp(to.position, e), from.size.lerp(to.size, e))
		var idx := _tags.find(_fly["tag"])
		if idx >= 0:
			_draw_card(r, idx, k * lerpf(1.0, 0.6, e), false, 1.0 - maxf(0.0, a - 0.8) * 5.0)
	if _inspect >= 0:
		_draw_inspect(vs, k)


func _draw_card(r: Rect2, i: int, k: float, pinned: bool, alpha := 1.0) -> void:
	var tag := str(_tags[i])
	var ev: Dictionary = evidence[tag]
	var used: bool = tag in _given
	var paid := bool(ev.get("paid", false))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.95, 0.92, 0.84, alpha) if not used else Color(0.8, 0.9, 0.78, alpha)
	sb.set_corner_radius_all(int(8.0 * k))
	sb.shadow_color = Color(0, 0, 0, 0.35 * alpha)
	sb.shadow_size = int((14.0 if i == _hover else 6.0) * k)
	sb.shadow_offset = Vector2(0, 4.0 * k)
	sb.border_color = Color(Style.AMBER, alpha) if i == _hover else Color(0, 0, 0, 0.1 * alpha)
	sb.set_border_width_all(int((3.0 if i == _hover else 1.0) * k))
	draw_style_box(sb, r)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 6.0 * k)), Color(Style.RED if paid else Color(0.35, 0.28, 0.2), alpha))
	var ink := Color(0.12, 0.1, 0.08, alpha)
	if i < 9:
		Style.text(self, r.position + Vector2(r.size.x - 22.0 * k, 28.0 * k), str(i + 1), 13.0 * k, Color(0.4, 0.35, 0.3, alpha), 600)
	draw_multiline_string(Style.font(600), r.position + Vector2(14.0 * k, 32.0 * k), L(ev.get("title", tag)), HORIZONTAL_ALIGNMENT_LEFT,
		r.size.x - 44.0 * k, int(18.0 * k), 2, ink)
	draw_multiline_string(Style.font(), r.position + Vector2(14.0 * k, 76.0 * k), L(ev.get("body", "")), HORIZONTAL_ALIGNMENT_LEFT,
		r.size.x - 28.0 * k, int(15.0 * k), 3, Color(0.3, 0.27, 0.22, alpha))
	if paid:
		Style.text(self, r.position + Vector2(14.0 * k, r.size.y - 10.0 * k), L({"en": "BOUGHT", "ta": "வாங்கியது"}), 11.0 * k, Color(Style.RED, alpha), 700)
	if used:
		_at(r.position + Vector2(r.size.x - 14.0 * k, r.size.y - 10.0 * k), "✓", 18.0 * k, Color(0.2, 0.5, 0.25, alpha), 700, HORIZONTAL_ALIGNMENT_RIGHT)
	if pinned:                                               # (from his wall: a red pin in its corner)
		draw_circle(r.position + Vector2(r.size.x - 10.0 * k, 8.0 * k), 6.0 * k, Color(0.85, 0.15, 0.12, alpha))
		draw_circle(r.position + Vector2(r.size.x - 12.0 * k, 6.0 * k), 2.0 * k, Color(1, 1, 1, 0.6 * alpha))


## A card held up to read: big, all of it, and Present under it.
func _draw_inspect(vs: Vector2, k: float) -> void:
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0, 0, 0, 0.6))
	var tag := str(_tags[_inspect])
	var ev: Dictionary = evidence[tag]
	var dx := _paper_dx()
	var r := Rect2(vs.x * 0.5 - 360.0 * k + dx, vs.y * 0.5 - 220.0 * k, minf(720.0 * k, vs.x * 0.5 - 40.0 * k), 350.0 * k)
	var paper := _paper_of(tag)
	if not paper.is_empty():                           # the paper itself, on the left
		var bs := Doc.base_size(paper)
		var room := Rect2(30.0 * k, 84.0 * k, r.position.x - 60.0 * k, vs.y - 120.0 * k)   # (under the court's bar)
		var fit := minf(room.size.x / bs.x, room.size.y / bs.y)
		Doc.draw(self, Rect2(room.get_center() - bs * fit * 0.5, bs * fit), paper, lang)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.95, 0.92, 0.84)
	sb.set_corner_radius_all(int(12.0 * k))
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = int(24.0 * k)
	draw_style_box(sb, r)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 10.0 * k)), Style.RED if bool(ev.get("paid", false)) else Color(0.35, 0.28, 0.2))
	draw_multiline_string(Style.font(700), r.position + Vector2(36.0 * k, 64.0 * k), L(ev.get("title", tag)), HORIZONTAL_ALIGNMENT_LEFT,
		r.size.x - 72.0 * k, int(28.0 * k), 2, Color(0.12, 0.1, 0.08))
	draw_multiline_string(Style.font(), r.position + Vector2(36.0 * k, 130.0 * k), L(ev.get("body", "")), HORIZONTAL_ALIGNMENT_LEFT,
		r.size.x - 72.0 * k, int(20.0 * k), 8, Color(0.25, 0.22, 0.18))
	if bool(ev.get("paid", false)):
		Style.text(self, r.position + Vector2(36.0 * k, r.size.y - 30.0 * k), L({"en": "Bought: the other side will object unless something honest stands beside it.", "ta": "காசு குடுத்து வாங்கியது: நேர்மையான வேற ஒண்ணு கூட இல்லேன்னா எதிர் தரப்பு ஆட்சேபிக்கும்."}),
			15.0 * k, Style.RED, 500, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 72.0 * k)
	var b := _present_button()
	Style.panel(self, b, k, 1.0)
	draw_rect(b, Color(Style.AMBER, 0.9))
	_at(b.position + Vector2(b.size.x * 0.5, 35.0 * k), L({"en": "Put it before the court", "ta": "கோர்ட் முன்னாடி வை"}), 19.0 * k, Color(0.1, 0.07, 0.04), 700, HORIZONTAL_ALIGNMENT_CENTER)
	_at(Vector2(b.get_center().x, b.end.y + 30.0 * k), L({"en": "click anywhere else to put it back", "ta": "வேற எங்கயாவது கிளிக்: திரும்ப வை"}), 14.0 * k, Style.DIM, 400, HORIZONTAL_ALIGNMENT_CENTER)


## The night on the map: the clock runs (Space pauses, → speeds, a click on the timeline jumps); his dot and the
## SUV's move between their moments.
func _draw_replay(vs: Vector2, k: float) -> void:
	var mins: float = minf(_replay_min, T1)
	var keys := ["home", "hotel", "ashwin", "raghavan_house", "lawley_junction", "pudhur_vayal"]
	var box := Rect2()
	for kk in keys:
		if places.has(kk):
			var p := Vector2(float(places[kk]["x"]), float(places[kk]["z"]))
			box = Rect2(p, Vector2.ZERO) if box.size == Vector2.ZERO and box.position == Vector2.ZERO else box.expand(p)
	box = box.grow(1500.0)
	var area := Rect2(60.0 * k, 88.0 * k, vs.x - 120.0 * k, vs.y - 330.0 * k)
	var sc := minf(area.size.x / box.size.x, area.size.y / box.size.y)
	var off := area.get_center() - box.get_center() * sc
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.93, 0.91, 0.86)
	sb.set_corner_radius_all(int(10.0 * k))
	draw_style_box(sb, area)
	draw_set_transform(off, 0.0, Vector2(sc, sc))
	for cls in ["tertiary", "secondary", "primary", "trunk", "motorway"]:
		if map_segs.has(cls):
			draw_multiline(map_segs[cls], Color(0.75, 0.72, 0.65) if cls == "tertiary" else Color(0.9, 0.7, 0.35), 2.0 / sc)
	draw_set_transform(Vector2.ZERO)
	var bg := Color(0.07, 0.05, 0.035)                   # (the map's frame: what spills over is the court again)
	draw_rect(Rect2(0, 64.0 * k, vs.x, area.position.y - 64.0 * k), bg)
	draw_rect(Rect2(0, area.end.y, vs.x, vs.y - area.end.y), bg)
	draw_rect(Rect2(0, area.position.y, area.position.x, area.size.y), bg)
	draw_rect(Rect2(area.end.x, area.position.y, vs.x - area.end.x, area.size.y), bg)
	var w2s := func(kk: String) -> Vector2:
		return off + Vector2(float(places[kk]["x"]), float(places[kk]["z"])) * sc
	for kk in keys:
		if places.has(kk):
			var at: Vector2 = w2s.call(kk)
			draw_circle(at, 6.0 * k, Color(0.2, 0.2, 0.2))
			Style.text(self, at + Vector2(10.0 * k, -8.0 * k), L(places[kk]), 15.0 * k, Color(0.15, 0.15, 0.15), 600)
	_track(KARTHIK, mins, w2s, Color(0.15, 0.45, 0.9), L({"en": "Karthik", "ta": "கார்த்திக்"}), k)
	_track(SUV, mins, w2s, Color(0.85, 0.2, 0.15), L({"en": "The white SUV", "ta": "வெள்ள எஸ்யூவி"}), k)
	var m := int(mins)
	var clk := Rect2(area.position + Vector2(16.0, 16.0) * k, Vector2(190.0, 56.0) * k)
	Style.panel(self, clk, k, 1.0)
	Style.text(self, clk.position + Vector2(18.0 * k, 39.0 * k), "%d:%02d PM" % [(m / 60) - 12, m % 60], 28.0 * k, Style.INK, 700)
	if _paused:
		Style.text(self, clk.position + Vector2(clk.size.x + 14.0 * k, 37.0 * k), L({"en": "paused", "ta": "நிறுத்தம்"}), 16.0 * k, Style.AMBER, 600)
	# the timeline: the night, each moment a tick in its colour; the clock on it
	var tl := _timeline()
	draw_rect(tl, Color(1, 1, 1, 0.12))
	draw_rect(Rect2(tl.position, Vector2(tl.size.x * clampf((mins - T0) / (T1 - T0), 0.0, 1.0), tl.size.y)), Color(Style.AMBER, 0.8))
	for pair in [[KARTHIK, Color(0.35, 0.6, 1.0)], [SUV, Color(0.95, 0.35, 0.3)]]:
		for mo in pair[0]:
			var x := tl.position.x + tl.size.x * (float(mo[0]) - T0) / (T1 - T0)
			draw_rect(Rect2(x - 2.0 * k, tl.position.y - 8.0 * k, 4.0 * k, tl.size.y + 16.0 * k), pair[1])
	var hx := tl.position.x + tl.size.x * clampf((mins - T0) / (T1 - T0), 0.0, 1.0)
	draw_circle(Vector2(hx, tl.get_center().y), 10.0 * k, Style.INK)
	Style.text(self, tl.position + Vector2(0, -16.0 * k), "9:45 PM", 13.0 * k, Style.DIM)
	_at(Vector2(tl.end.x, tl.position.y - 16.0 * k), "11:10 PM", 13.0 * k, Style.DIM, 400, HORIZONTAL_ALIGNMENT_RIGHT)
	_at(Vector2(vs.x * 0.5, tl.position.y - 16.0 * k), L({"en": "Space: pause  ·  →: faster  ·  click the line: that moment", "ta": "Space: நிறுத்து  ·  →: வேகமா  ·  கோட்டுல கிளிக்: அந்த நேரம்"}), 13.0 * k, Style.DIM, 400, HORIZONTAL_ALIGNMENT_CENTER)
	var said := L({"en": "At 10:12 the SUV is on Lawley Road. At 10:20 my client is at a door in Saravanampatti, on camera. Twelve kilometres apart. He could not be both.",
		"ta": "10:12-க்கு எஸ்யூவி லாலி ரோட்டுல. 10:20-க்கு என் கட்சிக்காரர் சரவணம்பட்டியில ஒரு வாசல்ல, கேமராவுல. பன்னிரண்டு கிலோமீட்டர் இடைவெளி. ரெண்டு இடத்துலயும் இருக்க முடியாது."})
	var sr := Rect2(60.0 * k, vs.y - 118.0 * k, vs.x - (420.0 if _phase == "done" else 120.0) * k, 92.0 * k)
	Style.panel(self, sr, k, 0.9, Color(0.45, 0.68, 1.0))
	Style.text(self, sr.position + Vector2(22.0 * k, 30.0 * k), L({"en": "Advocate Sundaram", "ta": "வக்கீல் சுந்தரம்"}), 16.0 * k, Color(0.45, 0.68, 1.0), 600)
	draw_multiline_string(Style.font(), sr.position + Vector2(22.0 * k, 58.0 * k), said, HORIZONTAL_ALIGNMENT_LEFT, sr.size.x - 44.0 * k, int(17.0 * k), 2, Style.INK)
	if _phase == "done":
		var b := _rise_button()
		draw_rect(b, Color(Style.AMBER, 0.85 + 0.15 * sin(_clock * 3.0)))
		_at(b.position + Vector2(b.size.x * 0.5, 36.0 * k), L({"en": "The court rises  (Enter)", "ta": "நீதிமன்றம் எழுகிறது  (Enter)"}), 18.0 * k, Color(0.1, 0.07, 0.04), 700, HORIZONTAL_ALIGNMENT_CENTER)


func _track(path: Array, mins: float, w2s: Callable, col: Color, who: String, k: float) -> void:
	var pts := PackedVector2Array()
	var at := Vector2.INF
	for i in path.size():
		if not places.has(path[i][1]):
			continue
		var p: Vector2 = w2s.call(str(path[i][1]))
		if float(path[i][0]) <= mins:
			pts.append(p)
			at = p
			var tag := str(path[i][2])
			var ok := evidence.has(tag) or tag == "E02"
			Style.text(self, p + Vector2(10.0 * k, 18.0 * k), "%s %s" % [tag, "✓" if ok else "?"], 14.0 * k, col, 600)
		elif i > 0 and float(path[i - 1][0]) <= mins and places.has(path[i - 1][1]):
			var a: Vector2 = w2s.call(str(path[i - 1][1]))
			var t := (mins - float(path[i - 1][0])) / (float(path[i][0]) - float(path[i - 1][0]))
			at = a.lerp(p, t)
			pts.append(at)
	if pts.size() >= 2:
		draw_polyline(pts, col, 4.0 * k, true)
	if at != Vector2.INF:
		draw_circle(at, 14.0 * k, Color(col, 0.25))
		draw_circle(at, 9.0 * k, col)
		Style.text(self, at + Vector2(16.0 * k, -16.0 * k), who, 16.0 * k, col.darkened(0.3), 700)
