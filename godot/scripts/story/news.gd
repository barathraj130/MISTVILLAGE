extends Control
## The news of Raghavan's death, as the city hears it (a "news" step: medium "radio", "tv" or "paper"):
##   radio: the police station's transistor on the duty desk, Akashvani's regional bulletin, the night he's held;
##   tv:    a Tamil news channel on Amma's TV the morning of the funeral, an anchor live in the studio, the dead man's
##          photo garlanded in the box beside him, a red BREAKING band, a ticker running;
##   paper: the morning paper on the table, Karthik's own face on the front page in halftone.
## The words are the step's own (en/ta); the people are the story's own models, posed live in small viewports. E,
## Space, Enter or a click: the next line (the bulletin also runs on by itself); after the last, back to the game.
## Esc: back at once. The channel and the papers are made up (the naming policy: private names invented; Akashvani,
## the state broadcaster, keeps its own).

signal closed

const Actor := preload("res://scripts/story/actor.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
const Hud := preload("res://scripts/ui/hud_style.gd")

const PAPER_SHADER := """
shader_type canvas_item;
uniform vec2 size = vec2(820.0, 1180.0);
varying vec2 p;
void vertex() { p = VERTEX; }
float h(vec2 q) { return fract(sin(dot(q, vec2(12.9898, 78.233))) * 43758.5453); }
float n(vec2 q) {
	vec2 i = floor(q); vec2 f = fract(q); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	vec4 c = COLOR * texture(TEXTURE, UV);
	float g = n(p * 0.8) * 0.45 + n(p * 0.11) * 0.55;                  // newsprint: fibres and blotches
	float fold = smoothstep(14.0, 0.0, abs(p.y - size.y * 0.52));         // folded in half for the delivery boy
	float shade = smoothstep(0.0, 1.0, abs(p.y - size.y * 0.52) / (size.y * 0.5));
	float stain = smoothstep(120.0, 40.0, length((p - vec2(size.x * 0.8, size.y * 0.71)) * vec2(1.0, 1.3)));
	vec3 m = vec3(1.0 - 0.07 * g - 0.09 * fold - 0.04 * shade);
	m *= mix(vec3(1.0), vec3(0.9, 0.82, 0.62), stain * 0.6);             // a tea glass was put down on it
	c.rgb *= m;
	c.rgb = mix(c.rgb, vec3(0.2, 0.19, 0.18), (1.0 - c.r) * 0.08);       // ink a little grey, soaked in
	COLOR = c;
}
"""

const HALFTONE := """
shader_type canvas_item;
uniform float cells = 70.0;
uniform float aspect = 1.33;
void fragment() {
	vec3 t = texture(TEXTURE, UV).rgb;
	float l = clamp((dot(t, vec3(0.299, 0.587, 0.114)) - 0.06) * 1.45, 0.0, 1.0);
	vec2 q = UV * vec2(cells * aspect, cells);
	q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * q;             // the screen at 45°, as presses do
	vec2 c = fract(q) - 0.5;
	float r = sqrt(1.0 - l) * 0.62;
	float d = smoothstep(r + 0.09, r - 0.09, length(c));
	COLOR = vec4(mix(vec3(0.93, 0.91, 0.86), vec3(0.1, 0.1, 0.11), d), 1.0);
}
"""

const JUST := TextServer.JUSTIFICATION_WORD_BOUND | TextServer.JUSTIFICATION_SKIP_LAST_LINE | TextServer.JUSTIFICATION_TRIM_EDGE_SPACES
var lang := "en"
var data := {}
var medium := ""
var line_i := 0
var t := 0.0                               # since it opened
var t_line := 0.0                          # since this line began
var _vps := {}                             # name: SubViewport
var _page: Control
var _photo: TextureRect
var _pips: AudioStreamPlayer


func L(d) -> String:
	if d is Dictionary:
		return str(d.get(lang, d.get("en", "")))
	return str(d)


func open(step: Dictionary, language: String) -> void:
	data = step
	lang = language
	medium = str(step.get("medium", "tv"))
	if medium == "paper":                                # (the paper opened: a page turned)
		Sfx.play(self, "page_turn", null, -10.0)
	line_i = 0
	t = 0.0
	t_line = 0.0
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	match medium:
		"tv":
			_vps["anchor"] = _person("crowd_m2", "anchor", Color(0.06, 0.05, 0.045), Vector2i(560, 540), "chest", true)
			for k in _insets():
				var pp: Dictionary = data.get("people", {}).get(k, {})
				_vps[k] = _person(str(pp.get("model", "story_" + k)), k, Color(str(pp.get("hair", "#111111"))),
					Vector2i(360, 440), "head", false, Color(0.62, 0.6, 0.57))
		"paper":
			var who := str(data.get("photo", "karthik"))
			var pp: Dictionary = data.get("people", {}).get(who, {})
			_vps["photo"] = _person(str(pp.get("model", "story_" + who)), who, Color(str(pp.get("hair", "#111111"))),
				Vector2i(520, 400), "photo", false, Color(0.36, 0.38, 0.36))
			_build_page()
		"radio":
			_play_pips()
	visible = true
	queue_redraw()


func close() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in _vps:
		(_vps[k] as SubViewport).queue_free()
	_vps.clear()
	if _page:
		_page.queue_free()
		_page = null
	if _pips:
		_pips.stop()


func _finish() -> void:
	close()
	closed.emit()


func _lines() -> Array:
	return data.get("lines", [])


func _insets() -> Array:
	var out := []
	for ln in _lines():
		var k := str((ln as Dictionary).get("inset", ""))
		if k != "" and not k in out:
			out.append(k)
	return out


func _line_secs() -> float:
	var ls := _lines()
	if ls.is_empty() or line_i >= ls.size():
		return 4.0
	return 3.2 + L((ls[line_i] as Dictionary).get("say", ls[line_i])).length() * 0.05


func _advance() -> void:
	if medium == "paper":
		if t > 0.8:
			_finish()
		return
	if line_i + 1 >= _lines().size():
		_finish()
		return
	line_i += 1
	t_line = 0.0


func _process(dt: float) -> void:
	if not visible:
		return
	t += dt
	t_line += dt
	if medium != "paper" and t > (2.2 if medium == "radio" else 0.6) and t_line > _line_secs() and line_i + 1 < _lines().size():
		line_i += 1                                       # (a bulletin doesn't wait: it reads on)
		t_line = 0.0
	queue_redraw()
	if _page:
		_page.queue_redraw()


func _unhandled_key_input(e: InputEvent) -> void:
	if not visible or not (e is InputEventKey) or not e.pressed or e.echo:
		return
	match e.keycode:
		KEY_E, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
			_advance()
			get_viewport().set_input_as_handled()
		KEY_ESCAPE:
			_finish()
			get_viewport().set_input_as_handled()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		_advance()


# ---- the people, posed live ----
## One of the story's people in a little world of their own, lit like a studio (or a passport photo), the camera on
## their face ("head") or their chest and shoulders ("chest"). The people models face +Z.
func _person(model: String, key: String, hair: Color, size: Vector2i, frame: String, transparent: bool,
		bg := Color(0, 0, 0)) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = size
	vp.own_world_3d = true
	vp.transparent_bg = transparent
	vp.msaa_3d = Viewport.MSAA_2X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR if transparent else Environment.BG_COLOR
	env.background_color = bg
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.72, 0.7)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var key_l := DirectionalLight3D.new()               # the key, high and to one side; a softer fill the other way
	key_l.rotation_degrees = Vector3(-28, 32, 0)
	key_l.light_energy = 1.0
	vp.add_child(key_l)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-10, -40, 0)
	fill.light_energy = 0.45
	vp.add_child(fill)
	var a := Actor.new()
	vp.add_child(a)
	a.setup(model, key, Callable(), hair)
	if key == "anchor":                                  # (a newsreader's dark shirt: white burnt out under the lights)
		a.tint_cloth("top", Color(0.12, 0.16, 0.3))
	var head := Vector3(0, 1.6, 0)
	if a.model:
		var sk := a.model.find_children("*", "Skeleton3D", true, false)
		if not sk.is_empty():
			var s := sk[0] as Skeleton3D
			var i := s.find_bone("head")
			if i >= 0:
				var xf := s.get_bone_global_rest(i)          # (up through its parents to the viewport: it may not
				var nd: Node = s                              #  be in the tree yet, so no global_transform)
				while nd != null and nd != vp:
					if nd is Node3D:
						xf = (nd as Node3D).transform * xf
					nd = nd.get_parent()
				head = xf.origin
	var cam := Camera3D.new()
	vp.add_child(cam)
	if frame == "photo":                                 # a press photo: head and shoulders filling the frame
		cam.fov = 17.0
		var at := head + Vector3(0, -0.06, 0)
		cam.look_at_from_position(at + Vector3(0.35, 0.05, 1.6), at, Vector3.UP)
	elif frame == "head":                                  # a passport photo: the face and the top of the shoulders
		cam.fov = 22.0
		var at := head + Vector3(0, 0.05, 0)
		cam.look_at_from_position(at + Vector3(0.05, 0.02, 1.35), at - Vector3(0, 0.04, 0), Vector3.UP)
	else:                                                # an anchor: head and chest, a little room above
		cam.fov = 26.0
		var at := head + Vector3(0, -0.22, 0)
		cam.look_at_from_position(at + Vector3(-0.12, 0.06, 1.9), at, Vector3.UP)
	cam.current = true
	return vp


func _tex(k: String) -> Texture2D:
	return (_vps[k] as SubViewport).get_texture() if _vps.has(k) else null


# ---- drawing ----
func _k() -> float:
	return Hud.s(self)


func _draw() -> void:
	match medium:
		"tv":
			_draw_tv()
		"radio":
			_draw_radio()
		"paper":
			_draw_table()


func _hint(k: float, col := Color(1, 1, 1, 0.55)) -> void:
	var vs := get_viewport_rect().size
	var last := medium == "paper" or line_i + 1 >= _lines().size()
	var s := L({"en": "E  continue", "ta": "E  தொடர"}) if last else L({"en": "E  next", "ta": "E  அடுத்து"})
	var hw := 260.0 * k                                  # (right-aligned needs a width to align in)
	Hud.text(self, Vector2(vs.x - 40.0 * k - hw, vs.y - 32.0 * k), s, 15.0 * k, col, 600, HORIZONTAL_ALIGNMENT_RIGHT, hw)


func _say_box(y: float, who: String, words: String, k: float, width: float) -> void:
	var vs := get_viewport_rect().size
	var f := Hud.font(500)
	var x := (vs.x - width) * 0.5
	if who != "":
		Hud.text(self, Vector2(x, y), who, 15.0 * k, Color(0.95, 0.72, 0.32), 700)
	draw_multiline_string(f, Vector2(x, y + 30.0 * k), words, HORIZONTAL_ALIGNMENT_LEFT, width, int(22.0 * k), -1,
		Color(0.97, 0.97, 0.95))


## -- the TV: the living room in the dark of the morning, the set on its stand, the channel on it --
func _draw_tv() -> void:
	var vs := get_viewport_rect().size
	var k := _k()
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.07, 0.06, 0.055))                 # the room behind it
	var w := minf(vs.x * 0.74, (vs.y * 0.7) * 16.0 / 9.0)
	var h := w * 9.0 / 16.0
	var scr := Rect2((vs.x - w) * 0.5, vs.y * 0.08, w, h)
	var bez := scr.grow(10.0 * k)
	_draw_channel(scr, k)
	var room := Color(0.07, 0.06, 0.055)                 # (the picture stays on the screen: the room drawn back over
	draw_rect(Rect2(0, 0, vs.x, bez.position.y), room)  #  whatever ran past its edges, the ticker, the anchor's head)
	draw_rect(Rect2(0, bez.end.y, vs.x, vs.y - bez.end.y), room)
	draw_rect(Rect2(0, 0, bez.position.x, vs.y), room)
	draw_rect(Rect2(bez.end.x, 0, vs.x - bez.end.x, vs.y), room)
	var bc := Color(0.02, 0.02, 0.022)                   # the bezel, a frame round the picture
	draw_rect(Rect2(bez.position, Vector2(bez.size.x, scr.position.y - bez.position.y)), bc)
	draw_rect(Rect2(bez.position.x, scr.end.y, bez.size.x, bez.end.y - scr.end.y), bc)
	draw_rect(Rect2(bez.position, Vector2(scr.position.x - bez.position.x, bez.size.y)), bc)
	draw_rect(Rect2(scr.end.x, bez.position.y, bez.end.x - scr.end.x, bez.size.y), bc)
	draw_rect(Rect2(bez.position.x + bez.size.x * 0.5 - 30.0 * k, bez.end.y - 7.0 * k, 60.0 * k, 3.0 * k), Color(0.2, 0.2, 0.22))
	draw_circle(Vector2(bez.end.x - 18.0 * k, bez.end.y - 5.0 * k), 2.0 * k, Color(0.9, 0.15, 0.1, 0.8))
	draw_rect(Rect2(scr.position.x + w * 0.42, bez.end.y + 10.0 * k, w * 0.16, 10.0 * k), Color(0.03, 0.03, 0.03))   # the stand
	draw_rect(Rect2(scr.position.x + w * 0.49, bez.end.y, w * 0.02, 12.0 * k), Color(0.04, 0.04, 0.04))
	# the glass: a faint sheen from the window
	var sheen := PackedVector2Array([scr.position, scr.position + Vector2(w * 0.35, 0), scr.position + Vector2(w * 0.12, h), scr.position + Vector2(0, h)])
	draw_colored_polygon(sheen, Color(1, 1, 1, 0.025))
	# the room's light from the screen: a glow on the wall around it
	var ls := _lines()
	if line_i < ls.size():
		var ln: Dictionary = ls[line_i]
		_say_box(scr.end.y + 70.0 * k, L(data.get("speaker", {"en": "The newsreader", "ta": "செய்தி வாசிப்பாளர்"})),
			"“" + L(ln.get("say", "")) + "”", k, w)
	_hint(k)


func _draw_channel(r: Rect2, k: float) -> void:
	var u := r.size.y / 540.0                                                     # the channel's own pixels
	# the studio: a deep blue set, a city at night behind glass, light strips
	var top := Color(0.04, 0.09, 0.22)
	var bot := Color(0.12, 0.02, 0.06)
	var n := 24
	for i in n:
		draw_rect(Rect2(r.position.x, r.position.y + r.size.y * i / n, r.size.x, r.size.y / n + 1.0), top.lerp(bot, float(i) / (n - 1)))
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var x := r.position.x
	while x < r.end.x:                                                            # the skyline, out of focus
		var bw := rng.randf_range(24, 70) * u
		var bh := rng.randf_range(80, 260) * u
		draw_rect(Rect2(x, r.position.y + 330.0 * u - bh, bw, bh), Color(0.06, 0.12, 0.28, 0.55))
		for j in 8:
			var wy := r.position.y + 330.0 * u - bh + rng.randf_range(6, bh - 6)
			draw_rect(Rect2(x + rng.randf_range(4, bw - 6), wy, 3.0 * u, 3.0 * u), Color(1.0, 0.8, 0.45, rng.randf_range(0.15, 0.5)))
		x += bw + rng.randf_range(2, 16) * u
	for i in 5:                                                                   # the set's light strips
		var sx := r.position.x + r.size.x * (0.08 + i * 0.21)
		draw_rect(Rect2(sx, r.position.y, 3.0 * u, r.size.y * 0.62), Color(0.4, 0.65, 1.0, 0.18))
	draw_rect(Rect2(r.position.x, r.position.y + 330.0 * u, r.size.x, r.size.y), Color(0.02, 0.03, 0.07, 0.55))   # the desk's shadow
	# the anchor, at the left
	var at := _tex("anchor")
	if at:
		var ah := r.size.y * 0.78                         # (his head a fifth down the screen, the desk at his chest)
		var aw := ah * 560.0 / 540.0
		draw_texture_rect(at, Rect2(r.position.x + r.size.x * 0.1, r.end.y - 150.0 * u - ah * 0.88, aw, ah), false)
	draw_rect(Rect2(r.position.x, r.end.y - 150.0 * u, r.size.x * 0.52, 60.0 * u), Color(0.08, 0.1, 0.18))   # the desk's front
	draw_rect(Rect2(r.position.x, r.end.y - 150.0 * u, r.size.x * 0.52, 3.0 * u), Color(0.85, 0.65, 0.2))
	# the box: the photo, a garland round it
	var ln: Dictionary = _lines()[line_i] if line_i < _lines().size() else {}
	var ik := str(ln.get("inset", ""))
	var it := _tex(ik)
	if it:
		var box := Rect2(r.position.x + r.size.x * 0.6, r.position.y + 70.0 * u, 300.0 * u, 300.0 * u * 440.0 / 360.0 * 0.82)
		draw_rect(box.grow(6.0 * u), Color(0.95, 0.95, 0.95))
		draw_texture_rect(it, box, false)
		if ik == str(data.get("garland", "")):
			_garland(box, u)
			var cap := L(data.get("garland_caption", {"en": "R. Raghavan (61)", "ta": "ஆர். ராகவன் (61)"}))
			draw_rect(Rect2(box.position.x, box.end.y + 30.0 * u, box.size.x, 30.0 * u), Color(0, 0, 0, 0.65))
			Hud.text(self, Vector2(box.position.x + 10.0 * u, box.end.y + 52.0 * u), cap, 17.0 * u, Color(1, 1, 1), 600)
		else:
			var ic := L(ln.get("inset_caption", ""))
			var cs := 17.0 * u
			while Hud.width_of(ic, cs, 600) > box.size.x - 20.0 * u and cs > 11.0 * u:
				cs -= 1.0 * u
			draw_rect(Rect2(box.position.x, box.end.y + 8.0 * u, box.size.x, 30.0 * u), Color(0, 0, 0, 0.65))
			Hud.text(self, Vector2(box.position.x + 10.0 * u, box.end.y + 29.0 * u), ic, cs, Color(1, 1, 1), 600)
	# the bug: the channel's name top left, LIVE and the clock top right
	var logo := L(data.get("channel", {"en": "NEWS", "ta": "செய்தி"}))
	var lw := Hud.width_of(logo, 22.0 * u, 800) + 28.0 * u
	draw_rect(Rect2(r.position.x + 24.0 * u, r.position.y + 22.0 * u, lw, 40.0 * u), Color(0.78, 0.08, 0.1))
	draw_rect(Rect2(r.position.x + 24.0 * u, r.position.y + 58.0 * u, lw, 4.0 * u), Color(0.98, 0.78, 0.18))
	Hud.text(self, Vector2(r.position.x + 38.0 * u, r.position.y + 50.0 * u), logo, 22.0 * u, Color(1, 1, 1), 800)
	var blink := 0.55 + 0.45 * sin(t * 4.0)
	var live := L({"en": "LIVE", "ta": "நேரலை"})          # (the box as wide as its word: Tamil's is longer)
	var lvw := Hud.width_of(live, 14.0 * u, 800) + 30.0 * u
	var lx := r.end.x - 108.0 * u - lvw
	draw_rect(Rect2(lx, r.position.y + 26.0 * u, lvw, 26.0 * u), Color(0.85, 0.05, 0.05))
	draw_circle(Vector2(lx + 12.0 * u, r.position.y + 39.0 * u), 4.0 * u, Color(1, 1, 1, blink))
	Hud.text(self, Vector2(lx + 21.0 * u, r.position.y + 45.0 * u), live, 14.0 * u, Color(1, 1, 1), 800)
	Hud.text(self, Vector2(r.end.x - 96.0 * u, r.position.y + 45.0 * u), str(data.get("clock", "08:30")), 16.0 * u, Color(1, 1, 1), 700)
	# the lower third: BREAKING, the headline, the ticker
	var y0 := r.end.y - 86.0 * u
	var br := L({"en": "BREAKING NEWS", "ta": "பிரேக்கிங் நியூஸ்"})
	var bw2 := Hud.width_of(br, 17.0 * u, 800) + 26.0 * u
	draw_rect(Rect2(r.position.x, y0 - 30.0 * u, bw2, 30.0 * u), Color(0.85, 0.05, 0.07) if fmod(t, 1.2) < 0.9 else Color(0.7, 0.03, 0.05))
	Hud.text(self, Vector2(r.position.x + 13.0 * u, y0 - 9.0 * u), br, 17.0 * u, Color(1, 1, 1), 800)
	draw_rect(Rect2(r.position.x, y0, r.size.x, 50.0 * u), Color(0.97, 0.97, 0.96))
	draw_rect(Rect2(r.position.x, y0, 10.0 * u, 50.0 * u), Color(0.85, 0.05, 0.07))
	var head := L(ln.get("head", ""))
	var hs := 27.0 * u
	while Hud.width_of(head, hs, 800) > r.size.x - 40.0 * u and hs > 14.0 * u:
		hs -= 1.0 * u
	Hud.text(self, Vector2(r.position.x + 24.0 * u, y0 + 35.0 * u), head, hs, Color(0.08, 0.08, 0.1), 800)
	var ty := y0 + 50.0 * u
	draw_rect(Rect2(r.position.x, ty, r.size.x, 36.0 * u), Color(0.98, 0.8, 0.16))
	var tick := ""
	for s in data.get("ticker", []):
		tick += L(s) + "     ◆     "
	if tick != "":
		var tw := Hud.width_of(tick, 18.0 * u, 600)
		var off := fmod(t * 110.0 * u, tw)
		var tx := r.position.x + 130.0 * u - off
		while tx < r.end.x:
			Hud.text(self, Vector2(tx, ty + 25.0 * u), tick, 18.0 * u, Color(0.1, 0.08, 0.05), 600)
			tx += tw
	draw_rect(Rect2(r.position.x, ty, 118.0 * u, 36.0 * u), Color(0.08, 0.1, 0.2))
	Hud.text(self, Vector2(r.position.x + 12.0 * u, ty + 25.0 * u), L({"en": "KOVAI", "ta": "கோவை"}), 17.0 * u, Color(1, 1, 1), 800)


## A marigold garland along the photo's sides and bottom, as the dead are shown: orange and yellow, a rose every so often.
func _garland(box: Rect2, u: float) -> void:
	var pts := []
	var steps := 46
	for i in steps + 1:
		var a := float(i) / steps
		var p: Vector2
		if a < 0.3:
			p = Vector2(box.position.x, box.position.y + box.size.y * (0.12 + a / 0.3 * 0.88))
		elif a < 0.7:
			var b := (a - 0.3) / 0.4
			p = Vector2(box.position.x + box.size.x * b, box.end.y + sin(b * PI) * 22.0 * u)
		else:
			p = Vector2(box.end.x, box.end.y - box.size.y * (a - 0.7) / 0.3 * 0.88)
		pts.append(p)
	for i in pts.size():
		var c := Color(0.98, 0.55, 0.08) if i % 2 == 0 else Color(1.0, 0.78, 0.12)
		if i % 9 == 4:
			c = Color(0.75, 0.05, 0.12)
		draw_circle(pts[i], 9.0 * u, c.darkened(0.25))
		draw_circle(pts[i] + Vector2(-1.5, -1.5) * u, 7.0 * u, c)


## -- the radio: the duty desk at night, the transistor in its brown leather case, the bulletin coming out of it --
func _draw_radio() -> void:
	var vs := get_viewport_rect().size
	var k := _k()
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.045, 0.05, 0.045))
	draw_rect(Rect2(0, vs.y * 0.58, vs.x, vs.y), Color(0.16, 0.11, 0.07))          # the desk
	draw_rect(Rect2(0, vs.y * 0.58, vs.x, 4.0 * k), Color(0.26, 0.19, 0.12))
	draw_circle(Vector2(vs.x * 0.5, vs.y * 0.2), vs.y * 0.5, Color(1.0, 0.85, 0.6, 0.03))   # the tube light's glow
	var w := 520.0 * k
	var h := 300.0 * k
	var body := Rect2(vs.x * 0.5 - w * 0.5, vs.y * 0.58 - h + 18.0 * k, w, h)
	var sb := StyleBoxFlat.new()                                                   # the leather case
	sb.bg_color = Color(0.3, 0.14, 0.08)
	sb.set_corner_radius_all(int(26.0 * k))
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = int(18.0 * k)
	sb.shadow_offset = Vector2(0, 8.0 * k)
	draw_style_box(sb, body)
	var strap := PackedVector2Array([body.position + Vector2(40.0 * k, 8.0 * k), body.position + Vector2(w * 0.5, -70.0 * k),
		body.position + Vector2(w - 40.0 * k, 8.0 * k)])
	draw_polyline(strap, Color(0.24, 0.11, 0.06), 12.0 * k, true)
	var face := body.grow(-22.0 * k)
	var sf := StyleBoxFlat.new()
	sf.bg_color = Color(0.68, 0.67, 0.63)
	sf.set_corner_radius_all(int(12.0 * k))
	draw_style_box(sf, face)
	var grill := Rect2(face.position + Vector2(18.0 * k, 18.0 * k), Vector2(face.size.x * 0.52, face.size.y - 36.0 * k))
	var gx := grill.position.x + 8.0 * k
	while gx < grill.end.x:                                                       # the speaker grille
		var gy := grill.position.y + 8.0 * k
		while gy < grill.end.y:
			draw_circle(Vector2(gx, gy), 3.2 * k, Color(0.2, 0.19, 0.18))
			gy += 12.0 * k
		gx += 12.0 * k
	var dial := Rect2(grill.end.x + 20.0 * k, face.position.y + 22.0 * k, face.end.x - grill.end.x - 40.0 * k, 84.0 * k)
	draw_rect(dial, Color(0.93, 0.86, 0.62))
	draw_rect(dial, Color(0.3, 0.25, 0.2), false, 2.0 * k)
	var fx := func(f: float) -> float:                   # (the scale to scale: kHz along the window)
		return dial.position.x + 14.0 * k + (dial.size.x - 28.0 * k) * (f - 530.0) / (1610.0 - 530.0)
	Hud.text(self, Vector2(dial.position.x + 8.0 * k, dial.position.y + 18.0 * k), "MW  kHz", 10.0 * k, Color(0.25, 0.2, 0.15), 700)
	for f in [600, 800, 1000, 1200, 1400, 1600]:
		var mx: float = fx.call(float(f))
		draw_line(Vector2(mx, dial.position.y + 46.0 * k), Vector2(mx, dial.position.y + 60.0 * k), Color(0.25, 0.2, 0.15), 1.5 * k)
		Hud.text(self, Vector2(mx - 20.0 * k, dial.position.y + 40.0 * k), str(f / 100), 11.0 * k, Color(0.25, 0.2, 0.15), 600,
			HORIZONTAL_ALIGNMENT_CENTER, 40.0 * k)
	for f in range(550, 1610, 50):
		var mx: float = fx.call(float(f))
		draw_line(Vector2(mx, dial.position.y + 54.0 * k), Vector2(mx, dial.position.y + 60.0 * k), Color(0.25, 0.2, 0.15, 0.6), 1.0 * k)
	var needle: float = fx.call(999.0)
	draw_line(Vector2(needle, dial.position.y + 6.0 * k), Vector2(needle, dial.end.y - 6.0 * k), Color(0.8, 0.1, 0.05), 2.5 * k)
	for i in 2:                                                                    # the knobs
		var kc := Vector2(dial.position.x + dial.size.x * (0.25 + 0.5 * i), face.end.y - 70.0 * k)
		draw_circle(kc, 30.0 * k, Color(0.15, 0.14, 0.13))
		draw_circle(kc, 24.0 * k, Color(0.25, 0.24, 0.22))
		draw_line(kc, kc + Vector2(0, -22.0 * k).rotated(0.8 + i * 1.7), Color(0.85, 0.85, 0.8), 3.0 * k)
	draw_circle(Vector2(dial.end.x - 8.0 * k, face.position.y + 120.0 * k), 4.0 * k, Color(1.0, 0.3, 0.1, 0.6 + 0.4 * sin(t * 9.0)))
	var vol := 0.5 + 0.5 * absf(sin(t * 7.0) * sin(t * 2.3))                       # the voice, coming and going
	for i in 12:
		var bh := (6.0 + 26.0 * vol * absf(sin(t * 11.0 + i * 0.9))) * k
		draw_rect(Rect2(vs.x * 0.5 - 90.0 * k + i * 15.0 * k, body.position.y - 110.0 * k - bh * 0.5, 7.0 * k, bh), Color(1, 1, 1, 0.12))
	Hud.text(self, Vector2(0, body.position.y - 150.0 * k), L(data.get("channel", {})), 17.0 * k, Color(0.95, 0.72, 0.32),
		700, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	var ls := _lines()
	if t > 2.0 and line_i < ls.size():
		_say_box(vs.y * 0.7, L(data.get("speaker", {"en": "The radio", "ta": "ரேடியோ"})), "“" + L((ls[line_i] as Dictionary).get("say", "")) + "”",
			k, minf(vs.x * 0.7, 1100.0 * k))
	_hint(k)


## The time signal before the news: three short pips and a long one, made here.
func _play_pips() -> void:
	var rate := 22050
	var data_b := PackedByteArray()
	var segs := [[0.1, true], [0.9, false], [0.1, true], [0.9, false], [0.1, true], [0.9, false], [0.45, true]]
	for sg in segs:
		var n := int(rate * float(sg[0]))
		for i in n:
			var v := 0.0
			if sg[1]:
				v = sin(TAU * 1000.0 * i / rate) * 0.25 * minf(1.0, minf(i, n - i) / 60.0)
			var s := int(clampf(v, -1.0, 1.0) * 32767.0)
			data_b.append(s & 0xff)
			data_b.append((s >> 8) & 0xff)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data_b
	if _pips == null:
		_pips = AudioStreamPlayer.new()
		add_child(_pips)
	_pips.stream = wav
	_pips.volume_db = -16.0
	_pips.play()


## -- the paper: on the table, folded, a little turned --
func _draw_table() -> void:
	var vs := get_viewport_rect().size
	var n := 18
	for i in n:                                                                    # the table top, dark wood
		var c := Color(0.22, 0.14, 0.08).lerp(Color(0.13, 0.08, 0.05), float(i) / n)
		draw_rect(Rect2(0, vs.y * i / n, vs.x, vs.y / n + 1.0), c)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 40:
		var y := rng.randf_range(0, vs.y)
		draw_line(Vector2(0, y), Vector2(vs.x, y + rng.randf_range(-20, 20)), Color(0, 0, 0, 0.06), rng.randf_range(1, 3))
	if _page:
		var k := vs.y / 1180.0 * 1.08
		_page.scale = Vector2(k, k)
		_page.position = Vector2(vs.x * 0.5 - 410.0 * k, vs.y * 0.035)
	_hint(_k(), Color(1, 1, 1, 0.6))


func _build_page() -> void:
	_page = Control.new()
	_page.size = Vector2(820, 1180)
	_page.pivot_offset = Vector2(410, 300)
	_page.rotation = deg_to_rad(-2.2)
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = Shader.new()
	sm.shader.code = PAPER_SHADER
	_page.material = sm
	_page.draw.connect(_draw_page)
	add_child(_page)
	_photo = TextureRect.new()
	_photo.texture = _tex("photo")
	_photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_photo.stretch_mode = TextureRect.STRETCH_SCALE
	var hm := ShaderMaterial.new()
	hm.shader = Shader.new()
	hm.shader.code = HALFTONE
	hm.set_shader_parameter("aspect", 1.3)
	_photo.material = hm
	_photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.add_child(_photo)


func _wrap_h(f: Font, s: String, w: float, size: int) -> float:
	return f.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, w, size).y


func _draw_page() -> void:
	var c := _page
	var W := 820.0
	var M := 34.0
	var ink := Color(0.1, 0.1, 0.11)
	var grey := Color(0.32, 0.31, 0.3)
	var red := Color(0.68, 0.08, 0.1)
	c.draw_rect(Rect2(0, 0, W, 1180), Color(0.93, 0.915, 0.87))
	c.draw_rect(Rect2(6, 6, W, 1180), Color(0, 0, 0, 0.0))
	var reg := Hud.font(400)
	var med := Hud.font(500)
	var bold := Hud.font(800)
	# the ears either side of the masthead
	c.draw_rect(Rect2(M, 30, 150, 58), Color(0, 0, 0), false, 1.2)
	c.draw_string(med, Vector2(M + 8, 50), L({"en": "COIMBATORE", "ta": "கோயம்புத்தூர்"}), HORIZONTAL_ALIGNMENT_LEFT, 134, 12, ink)
	c.draw_string(bold, Vector2(M + 8, 78), str(data.get("weather", "31° / 21°")), HORIZONTAL_ALIGNMENT_LEFT, 134, 20, ink)
	c.draw_rect(Rect2(W - M - 150, 30, 150, 58), Color(0, 0, 0), false, 1.2)
	c.draw_string(med, Vector2(W - M - 142, 50), L(data.get("ear", {"en": "12 PAGES", "ta": "12 பக்கங்கள்"})), HORIZONTAL_ALIGNMENT_LEFT, 134, 12, ink)
	c.draw_string(bold, Vector2(W - M - 142, 78), str(data.get("price", "₹ 6.00")), HORIZONTAL_ALIGNMENT_LEFT, 134, 20, ink)
	var mast := L(data.get("masthead", {"en": "The Kovai Daily", "ta": "கோவை நாளிதழ்"}))
	var ms := 62
	while bold.get_string_size(mast, HORIZONTAL_ALIGNMENT_LEFT, -1, ms).x > W - 2 * M - 340 and ms > 30:
		ms -= 2
	c.draw_string(bold, Vector2(M + 170, 84), mast, HORIZONTAL_ALIGNMENT_CENTER, W - 2 * M - 340, ms, ink)
	c.draw_line(Vector2(M, 104), Vector2(W - M, 104), ink, 3.0)
	c.draw_line(Vector2(M, 110), Vector2(W - M, 110), ink, 1.0)
	c.draw_string(med, Vector2(M, 128), L(data.get("edition", {})), HORIZONTAL_ALIGNMENT_LEFT, W - 2 * M, 12, grey)
	c.draw_string(med, Vector2(M, 128), L(data.get("dateline", {})), HORIZONTAL_ALIGNMENT_RIGHT, W - 2 * M, 12, grey)
	c.draw_line(Vector2(M, 138), Vector2(W - M, 138), ink, 1.0)
	# the lead: a kicker, the headline, the deck
	var y := 166.0
	var kick := L(data.get("kicker", {}))
	if kick != "":
		var kw := med.get_string_size(kick, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 16
		c.draw_rect(Rect2(M, y - 15, kw, 21), red)
		c.draw_string(bold, Vector2(M + 8, y + 1), kick, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1))
		y += 18.0
	var hl := L(data.get("headline", {}))
	var hsz := 40
	c.draw_multiline_string(bold, Vector2(M, y + 34), hl, HORIZONTAL_ALIGNMENT_LEFT, W - 2 * M, hsz, -1, ink)
	y += _wrap_h(bold, hl, W - 2 * M, hsz) + 8.0
	var deck := L(data.get("sub", {}))
	c.draw_multiline_string(med, Vector2(M, y + 20), deck, HORIZONTAL_ALIGNMENT_LEFT, W - 2 * M, 19, -1, grey)
	y += _wrap_h(med, deck, W - 2 * M, 19) + 14.0
	c.draw_line(Vector2(M, y), Vector2(W - M, y), Color(0, 0, 0, 0.5), 1.0)
	y += 14.0
	# the lead story: its photo, its caption, its body in two columns; the side column to the right
	var lw := (W - 2 * M) * 0.66
	var sx := M + lw + 22.0
	var sw := W - M - sx
	var ph := Rect2(M, y, lw, lw / 1.3)
	_photo.position = ph.position
	_photo.size = ph.size
	c.draw_rect(ph.grow(1), Color(0, 0, 0, 0.6), false, 1.0)
	var cap := L(data.get("caption", {}))
	var cy := ph.end.y + 18.0
	c.draw_multiline_string(Hud.font(600), Vector2(M, cy), cap, HORIZONTAL_ALIGNMENT_LEFT, lw, 12, -1, grey)
	cy += _wrap_h(Hud.font(600), cap, lw, 12) + 8.0
	var paras: Array = []
	for p in data.get("body", []):
		paras.append(L(p))
	var colw := (lw - 18.0) * 0.5
	var half := int(ceil(paras.size() / 2.0))
	for col in 2:
		var by := cy + 14.0
		var bx := M + col * (colw + 18.0)
		for i in range(col * half, mini(paras.size(), (col + 1) * half)):
			var s: String = paras[i]
			if i == 0 and col == 0:
				var by_line := L(data.get("byline", {}))
				if by_line != "":
					c.draw_string(bold, Vector2(bx, by), by_line, HORIZONTAL_ALIGNMENT_LEFT, colw, 11, ink)
					by += 17.0
			c.draw_multiline_string(reg, Vector2(bx, by), s, HORIZONTAL_ALIGNMENT_FILL, colw, 14, -1, ink, 3, JUST)
			by += _wrap_h(reg, s, colw, 14) + 7.0
	c.draw_line(Vector2(M + colw + 9.0, cy + 2), Vector2(M + colw + 9.0, 1180), Color(0, 0, 0, 0.3), 1.0)
	c.draw_line(Vector2(sx - 11.0, y), Vector2(sx - 11.0, 1180), Color(0, 0, 0, 0.45), 1.0)
	# the side column: small stories, then an advertisement
	var yy := y + 4.0
	for st in data.get("side", []):
		var sd: Dictionary = st
		var hh := L(sd.get("head", ""))
		c.draw_multiline_string(bold, Vector2(sx, yy + 20), hh, HORIZONTAL_ALIGNMENT_LEFT, sw, 19, -1, ink)
		yy += _wrap_h(bold, hh, sw, 19) + 8.0
		var bb := L(sd.get("body", ""))
		c.draw_multiline_string(reg, Vector2(sx, yy + 14), bb, HORIZONTAL_ALIGNMENT_FILL, sw, 13, -1, ink, 3, JUST)
		yy += _wrap_h(reg, bb, sw, 13) + 16.0
		c.draw_line(Vector2(sx, yy), Vector2(W - M, yy), Color(0, 0, 0, 0.35), 1.0)
		yy += 14.0
	var ad: Dictionary = data.get("ad", {})
	if not ad.is_empty():
		var ar := Rect2(sx, yy + 4, sw, 220)
		c.draw_rect(ar, Color(0.12, 0.1, 0.1))
		c.draw_rect(ar.grow(-6), Color(0.85, 0.7, 0.3), false, 2.0)
		c.draw_multiline_string(bold, Vector2(ar.position.x + 14, ar.position.y + 46), L(ad.get("head", "")), HORIZONTAL_ALIGNMENT_CENTER,
			ar.size.x - 28, 24, -1, Color(0.95, 0.8, 0.35))
		c.draw_multiline_string(med, Vector2(ar.position.x + 14, ar.position.y + 120), L(ad.get("body", "")), HORIZONTAL_ALIGNMENT_CENTER,
			ar.size.x - 28, 14, -1, Color(0.95, 0.93, 0.88))
