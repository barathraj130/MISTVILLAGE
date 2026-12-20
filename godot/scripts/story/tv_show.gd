extends Node2D
## What's on the TV at home (the user, 2026-12-20: "show some show"): drawn here, our own, nothing downloaded. A
## small picture (SubViewport, 320×180) put on the screen (home_life.gd). Programmes one after another, each a while:
##   cricket   a day match: the green, the pitch, the bowler running in and bowling, the batsman's swing, the ball
##             away into the field; the score along the bottom, ticking up
##   news      Tamil news: the studio, the anchor reading, the channel's bar and a ticker of Coimbatore's news
##   serial    a family serial: two in a house talking by turns, the camera cutting between them, a close-up held,
##             the title card in Tamil
##   advert    a tea advert: a steaming glass, the packet, the price, the made-up brand ("Malai Thendral Tea")
## make(parent) → the SubViewport (its get_texture() for the screen's material). The channel's name is made up.

const HudStyle := preload("res://scripts/ui/hud_style.gd")
const W := 320.0
const H := 180.0
const SHOWS := ["cricket", "news", "serial", "advert", "cricket", "serial"]

var show := 0
var t := 0.0                 # in this programme
var dur := 20.0
var _rng := RandomNumberGenerator.new()
var _runs := 186
var _wk := 4
var _balls := 187
var _font: Font
var _tamil: Font


static func make(parent: Node) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = Vector2i(int(W), int(H))
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.disable_3d = true
	vp.transparent_bg = false
	var me := new()
	vp.add_child(me)
	parent.add_child(vp)
	return vp


func _ready() -> void:
	_rng.seed = 20261220
	_font = HudStyle.font(700)
	_tamil = HudStyle.font(600)
	show = _rng.randi() % SHOWS.size()
	dur = _rng.randf_range(18.0, 30.0)


func _process(dt: float) -> void:
	t += dt
	if t > dur:
		t = 0.0
		show = (show + 1) % SHOWS.size()
		dur = _rng.randf_range(18.0, 30.0) if SHOWS[show] != "advert" else 10.0
	queue_redraw()


## The picture's average colour now (for the light it throws on the room).
func glow() -> Color:
	match SHOWS[show]:
		"cricket":
			return Color(0.45, 0.7, 0.4)
		"news":
			return Color(0.35, 0.45, 0.75)
		"serial":
			return Color(0.75, 0.55, 0.4) if int(t / 3.0) % 2 == 0 else Color(0.6, 0.45, 0.5)
		_:
			return Color(0.85, 0.6, 0.3)


func _draw() -> void:
	match SHOWS[show]:
		"cricket":
			_cricket()
		"news":
			_news()
		"serial":
			_serial()
		_:
			_advert()
	draw_rect(Rect2(0, 0, W, H), Color(1, 1, 1, 0.03 + 0.02 * sin(t * 50.0)))   # (a screen's faint shimmer)


func _text(s: String, at: Vector2, size: int, col: Color, f: Font = null) -> void:
	draw_string(f if f else _font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _person(at: Vector2, h: float, shirt: Color, skin := Color(0.55, 0.38, 0.27), hair := Color(0.06, 0.05, 0.05),
		long_hair := false, talk := false) -> void:
	var head := h * 0.16
	if long_hair:
		draw_rect(Rect2(at.x - head * 0.95, at.y - h + head * 0.6, head * 1.9, head * 2.6), hair)
	draw_rect(Rect2(at.x - h * 0.2, at.y - h + head * 2.0, h * 0.4, h * 0.55), shirt)        # the body
	draw_circle(at + Vector2(0, -h + head), head, skin)                                      # the head
	draw_rect(Rect2(at.x - head, at.y - h, head * 2.0, head * 0.7), hair)                     # the hair
	draw_circle(at + Vector2(-head * 0.35, -h + head * 0.95), head * 0.1, Color(0.05, 0.03, 0.02))
	draw_circle(at + Vector2(head * 0.35, -h + head * 0.95), head * 0.1, Color(0.05, 0.03, 0.02))
	var m := head * (0.12 + (0.18 * absf(sin(t * 11.0)) if talk else 0.0))
	draw_rect(Rect2(at.x - head * 0.3, at.y - h + head * 1.45, head * 0.6, m), Color(0.3, 0.08, 0.08))


func _cricket() -> void:
	var ball_t := fmod(t, 6.0)                            # a ball every 6 s
	draw_rect(Rect2(0, 0, W, H), Color(0.22, 0.52, 0.24))
	for k in 8:                                           # the mowing stripes
		draw_rect(Rect2(k * 40.0, 0, 20.0, H), Color(0.25, 0.56, 0.27))
	draw_rect(Rect2(0, 0, W, 34), Color(0.55, 0.7, 0.85))                                    # the stands, the sky
	for k in 40:
		draw_rect(Rect2(k * 8.0, 20 + (k % 3) * 2.0, 6, 12), Color.from_hsv(fmod(k * 0.37, 1.0), 0.5, 0.75))
	draw_colored_polygon(PackedVector2Array([Vector2(145, 40), Vector2(175, 40), Vector2(200, 150), Vector2(120, 150)]),
		Color(0.72, 0.62, 0.42))                                                             # the pitch, going away
	draw_rect(Rect2(156, 42, 8, 8), Color(0.9, 0.9, 0.85))                                  # the far stumps
	draw_rect(Rect2(151, 128, 18, 20), Color(0.95, 0.95, 0.9))                              # the near stumps
	var run := clampf(ball_t / 2.0, 0.0, 1.0)            # the bowler runs in, from far
	var bowler := Vector2(160, 40).lerp(Vector2(160, 62), run)
	_person(bowler + Vector2(10, 0), 16 + 10 * run, Color(0.15, 0.3, 0.75), Color(0.5, 0.35, 0.25))
	var bat := Vector2(150, 140)
	_person(bat, 46, Color(0.15, 0.3, 0.75), Color(0.5, 0.35, 0.25))
	var swing := clampf((ball_t - 2.6) / 0.3, 0.0, 1.0)
	var tip := bat + Vector2(10, -20) + Vector2(-25, 18).rotated(-swing * 2.2)
	draw_line(bat + Vector2(10, -20), tip, Color(0.85, 0.75, 0.5), 4.0)
	var ball := Vector2(-100, -100)
	if ball_t > 2.0 and ball_t < 2.75:                   # down the pitch
		ball = Vector2(160, 62).lerp(bat + Vector2(8, -12), (ball_t - 2.0) / 0.75)
	elif ball_t >= 2.75 and ball_t < 4.0:                # away through the covers
		ball = (bat + Vector2(8, -12)).lerp(Vector2(310, 60), (ball_t - 2.75) / 1.25)
	draw_circle(ball, 2.5, Color(0.95, 0.95, 0.95))
	if absf(ball_t - 4.0) < 0.02 and get_meta("scored", -1.0) != floorf(t / 6.0):
		set_meta("scored", floorf(t / 6.0))
		_runs += [0, 1, 1, 2, 4, 4, 6][_rng.randi() % 7]
		_balls += 1
		if _rng.randf() < 0.04:
			_wk = mini(_wk + 1, 9)
	draw_rect(Rect2(0, H - 22, W, 22), Color(0.05, 0.08, 0.25))                              # the score bar
	draw_rect(Rect2(0, H - 22, 46, 22), Color(0.85, 0.15, 0.15))
	_text("LIVE", Vector2(8, H - 6), 12, Color.WHITE)
	_text("TN  %d/%d   (%d.%d ov)" % [_runs, _wk, _balls / 6, _balls % 6], Vector2(54, H - 6), 12, Color.WHITE)
	_text("Run rate %.2f" % (_runs * 6.0 / maxf(_balls, 1.0)), Vector2(222, H - 6), 10, Color(0.8, 0.85, 1.0))
	if ball_t > 3.0 and ball_t < 5.0 and int(t / 6.0) % 3 == 0:
		draw_rect(Rect2(110, 70, 100, 30), Color(0.9, 0.7, 0.1))
		_text("FOUR!", Vector2(132, 93), 20, Color(0.1, 0.1, 0.2))


func _news() -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0.08, 0.14, 0.32))
	for k in 6:                                           # the studio's screens behind
		draw_rect(Rect2(170 + k * 24.0, 18 + (k % 2) * 6.0, 20, 14), Color(0.2, 0.35, 0.6).lightened(0.2 * sin(t + k)))
	draw_rect(Rect2(186, 50, 120, 70), Color(0.15, 0.25, 0.45))                             # the story's picture
	draw_rect(Rect2(190, 54, 112, 62), Color(0.55, 0.6, 0.62))
	draw_rect(Rect2(190, 90, 112, 26), Color(0.3, 0.3, 0.32))                               # a road in the rain
	for k in 12:
		var x := fmod(k * 37.0 + t * 30.0, 112.0)
		draw_line(Vector2(190 + x, 54 + fmod(k * 13.0 + t * 80.0, 60.0)), Vector2(188 + x, 60 + fmod(k * 13.0 + t * 80.0, 60.0)),
			Color(0.85, 0.9, 1.0, 0.6), 1.0)
	draw_rect(Rect2(30, 118, 130, 24), Color(0.3, 0.2, 0.12))                               # the desk
	_person(Vector2(92, 128), 92, Color(0.6, 0.12, 0.2), Color(0.58, 0.4, 0.3), Color(0.05, 0.04, 0.04), true,
		int(t * 1.3) % 4 != 3)
	draw_rect(Rect2(0, H - 38, W, 20), Color(0.8, 0.1, 0.1))
	_text("செய்திகள்", Vector2(8, H - 23), 13, Color.WHITE, _tamil)
	_text("கோவையில் கனமழை", Vector2(96, H - 23), 12, Color(1, 0.95, 0.7), _tamil)
	draw_rect(Rect2(0, H - 18, W, 18), Color(0.95, 0.95, 0.95))
	var tick := "Coimbatore: heavy rain this evening  •  Avinashi Road traffic slow  •  Gold rate up Rs 40  •  Siruvani dam level rises  •  "
	var x0 := fmod(-t * 40.0, 900.0)
	_text(tick + tick, Vector2(x0, H - 5), 11, Color(0.1, 0.1, 0.15))
	draw_rect(Rect2(W - 58, 6, 52, 16), Color(0.85, 0.15, 0.15))
	_text("KOVAI 24", Vector2(W - 54, 18), 10, Color.WHITE)


func _serial() -> void:
	var shot := int(t / 3.5) % 4                          # the camera cutting: her, him, both, her close
	var room := Color(0.7, 0.52, 0.38)
	draw_rect(Rect2(0, 0, W, H), room)
	draw_rect(Rect2(0, H * 0.62, W, H * 0.38), Color(0.45, 0.3, 0.22))
	draw_rect(Rect2(230, 30, 50, 60), Color(0.95, 0.85, 0.5))                              # a window, the lamp
	draw_rect(Rect2(20, 40, 40, 30), Color(0.5, 0.25, 0.2))
	match shot:
		0:
			_person(Vector2(130, 190), 170, Color(0.75, 0.15, 0.35), Color(0.6, 0.42, 0.32), Color(0.05, 0.04, 0.04), true, true)
		1:
			_person(Vector2(190, 190), 170, Color(0.85, 0.85, 0.8), Color(0.5, 0.35, 0.25), Color(0.06, 0.05, 0.05), false, true)
		2:
			_person(Vector2(110, 175), 120, Color(0.75, 0.15, 0.35), Color(0.6, 0.42, 0.32), Color(0.05, 0.04, 0.04), true, false)
			_person(Vector2(215, 175), 125, Color(0.85, 0.85, 0.8), Color(0.5, 0.35, 0.25), Color(0.06, 0.05, 0.05), false, true)
		_:                                                # the close-up, held: the music swelling
			_person(Vector2(160, 300), 330, Color(0.75, 0.15, 0.35), Color(0.6, 0.42, 0.32), Color(0.05, 0.04, 0.04), true, false)
			draw_rect(Rect2(0, 0, W, H), Color(0.3, 0.0, 0.1, 0.15 + 0.1 * sin(t * 2.0)))
	draw_rect(Rect2(W - 92, 6, 86, 18), Color(0, 0, 0, 0.45))
	_text("அன்பு இல்லம்", Vector2(W - 86, 20), 11, Color(1, 0.9, 0.6), _tamil)


func _advert() -> void:
	var k := t / 10.0
	draw_rect(Rect2(0, 0, W, H), Color(0.95, 0.75, 0.3).lerp(Color(0.9, 0.45, 0.15), k))
	draw_circle(Vector2(90, 100), 70, Color(1, 0.9, 0.6, 0.4))
	draw_rect(Rect2(66, 80, 48, 64), Color(0.9, 0.92, 0.95, 0.6))                           # a glass of tea
	draw_rect(Rect2(68, 96, 44, 46), Color(0.7, 0.42, 0.18))
	for s in 3:                                           # its steam
		var y := fmod(t * 25.0 + s * 12.0, 40.0)
		draw_circle(Vector2(80 + s * 10 + sin(t * 3.0 + s) * 4.0, 76 - y), 4.0 + y * 0.12, Color(1, 1, 1, 0.5 - y / 80.0))
	draw_rect(Rect2(170, 50, 90, 110), Color(0.1, 0.4, 0.2))                               # the packet
	draw_rect(Rect2(176, 58, 78, 40), Color(0.95, 0.85, 0.3))
	_text("MALAI", Vector2(190, 76), 14, Color(0.1, 0.35, 0.15))
	_text("THENDRAL", Vector2(181, 92), 12, Color(0.1, 0.35, 0.15))
	_text("TEA", Vector2(198, 130), 18, Color(0.95, 0.85, 0.3))
	if k > 0.5:
		draw_rect(Rect2(10, 14, 128, 28), Color(0.8, 0.1, 0.1))
		_text("₹ 45 only!", Vector2(18, 34), 16, Color.WHITE)
	_text("ஒரு கப் புத்துணர்ச்சி", Vector2(150, 175), 12, Color(0.25, 0.1, 0.02), _tamil)
