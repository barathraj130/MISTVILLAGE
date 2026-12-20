extends Node3D
## Getting dressed in his room at home, in 3D (the user, 2026-12-06: "change this ui", the flat shirts on a card).
## Karthik at the wardrobe (the home room's Mark_wardrobe), the camera over his shoulder on a peg rail on it: his
## three shirts on hangers (blue, white, a red check) and his cap on the last peg. Nothing to read: a shirt you point
## at lifts a little off its peg; click it (or ←/→ and Enter) and he takes it down, and that's the shirt he wears
## today (his top's colour, story.gd day_top). The cap: Divya's word about it, and it goes back on its peg.
## tasks.gd hands the "dress" chore over to it (can, begin) and goes on when it says `finished`, with `shirt` and
## `reached_cap` set on tasks as its own picture did. --storyskip picks the blue one by itself (pictures into
## --storyshots).

signal finished

const Style := preload("res://scripts/ui/hud_style.gd")
const SHIRTS := {"blue": Color(0.29, 0.47, 0.72), "white": Color(0.93, 0.93, 0.9), "check": Color(0.66, 0.27, 0.23)}
const ORDER := ["check", "white", "blue", "cap"]
const RAIL_W := 1.75
const PEGS := [-0.8, -0.3, 0.2, 0.75]                # (along the rail, room z 0.75 + x: the check, white, blue, the cap)
const RAIL_Y := 1.78                                   # (the pegs a little over his head, as on a door)

var city: Node
var story: Node
var tasks: Node                                        # (tasks.gd: its shirt and reached_cap set here)
var lang := "en"
var skip := false
var shots := ""
var room: Node3D
var walker: Node3D
var model: Node3D
var anim: AnimationPlayer
var cam: Camera3D
var _from_cam: Camera3D
var _rail: Node3D
var _things := {}                                      # name → Node3D hanging on its peg
var _home := {}                                        # name → its place on the peg (local to the rail)
var _hover := ""
var _focus := -1
var _lift := {}                                        # name → 0–1, how far it's lifted off its peg
var _taken := ""
var _take_t := -1.0
var _cap_t := -1.0
var _say := ""
var _say_t := 0.0
var _ui: Control
var _layer: CanvasLayer
var _t := 0.0
var _auto_t := 0.0
var _done := false


func can(chore: String) -> bool:
	return chore == "dress" and story != null and story.room != null and str(story.cur.get("room", "")) == "home" \
		and story._mark("wardrobe") != null and city != null and city.walker != null and city.walker.model != null


func L(en: String, ta: String) -> String:
	return ta if lang == "ta" else en


func begin(_chore: String) -> void:
	room = story.room
	walker = city.walker
	model = walker.model
	anim = walker.anim
	_done = false
	_taken = ""
	_take_t = -1.0
	_cap_t = -1.0
	_lift = {}
	_hover = ""
	_focus = -1
	_t = 0.0
	_auto_t = 0.0
	# his room's shirts wall (tools/story_rooms.py: the wall at x = W/2 = 3.8 in the home room's frame, his three
	# shirts on it at z 0.9, 0.45, 0, the cap at 1.5): the rail goes there, the room's flat shirts and cap hidden
	_hide_room_clothes()
	var rt: Transform3D = room.global_transform
	var nrm: Vector3 = (rt.basis * Vector3(-1, 0, 0)).normalized()           # (out of the wall, into the room)
	_build_rail(rt * Vector3(3.79, RAIL_Y, 0.75), nrm)
	var stand: Vector3 = rt * Vector3(3.1, 0.0, 1.45)   # (at the cap's end of the rail, turned to it)
	walker.deactivate()
	walker.set("scripted", true)
	walker.global_position = stand
	var to := -nrm
	model.global_rotation = Vector3(0.0, atan2(to.x, to.z), 0.0)
	if anim and anim.has_animation("Idle"):
		anim.play("Idle", 0.3)
	_from_cam = get_viewport().get_camera_3d()
	cam = Camera3D.new()
	cam.fov = 50.0
	cam.near = 0.05
	add_child(cam)
	var eye: Vector3 = rt * Vector3(2.0, 1.62, -0.5)    # (from the room, by the table: the rail and him side-on)
	var look: Vector3 = rt * Vector3(3.75, 1.32, 0.55)
	if _from_cam:
		cam.global_transform = _from_cam.global_transform
	cam.make_current()
	var tw := create_tween()
	var start := cam.global_transform
	var end := Transform3D(Basis.looking_at(look - eye, Vector3.UP), eye)
	tw.tween_method(func(k: float): cam.global_transform = start.interpolate_with(end, k), 0.0, 1.0, 0.7) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_build_ui()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	print("DRESS3D begin: the rail on his room's wall")


## The room's own flat shirts and cap (its baked boxes, by their materials) out of sight: the rail's are there now.
func _hide_room_clothes() -> void:
	var gone := StandardMaterial3D.new()
	gone.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gone.albedo_color = Color(0, 0, 0, 0)
	gone.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var n := 0
	for mi in room.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		if m3.mesh == null:
			continue
		for i in m3.mesh.get_surface_count():
			var mat := m3.mesh.surface_get_material(i)
			if mat and mat.resource_name in ["shirt_blue", "shirt_white", "shirt_check", "cap_black"]:
				m3.set_surface_override_material(i, gone)
				n += 1
	print("DRESS3D the room's own shirts and cap hidden: %d surfaces" % n)


# ---- the rail, the shirts, the cap: plain things, the stylised look (flat colour, soft light) ----

func _mat(c: Color, rough := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _check_mat() -> StandardMaterial3D:              # (a red check: cream lines across a red cotton)
	var img := Image.create(32, 32, false, Image.FORMAT_RGB8)
	var base := SHIRTS["check"] as Color
	for y in 32:
		for x in 32:
			var line := (x % 8 < 2) or (y % 8 < 2)
			var both := (x % 8 < 2) and (y % 8 < 2)
			img.set_pixel(x, y, base.darkened(0.1).lerp(Color(0.12, 0.1, 0.12), 0.45 if both else (0.25 if line else 0.0)))
	var m := _mat(Color.WHITE)
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.uv1_scale = Vector3(2.2, 2.2, 1.0)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return m


func _build_rail(at: Vector3, nrm: Vector3) -> void:
	_rail = Node3D.new()
	room.add_child(_rail)                              # (part of the room now: there till he leaves it)
	_rail.global_transform = Transform3D(Basis.looking_at(-nrm, Vector3.UP), at)   # (its +Z out of the surface)
	var wood := _mat(Color(0.47, 0.31, 0.19), 0.7)
	var board := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(RAIL_W, 0.09, 0.02)
	board.mesh = bm
	board.material_override = wood
	board.position = Vector3(0, 0, 0.01)
	_rail.add_child(board)
	for i in 4:
		var x: float = PEGS[i]
		var peg := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.011
		cm.bottom_radius = 0.014
		cm.height = 0.09
		peg.mesh = cm
		peg.material_override = wood
		peg.rotation = Vector3(PI / 2.0, 0, 0)
		peg.position = Vector3(x, 0.0, 0.06)
		_rail.add_child(peg)
		var nm: String = ORDER[i]
		var thing := _cap() if nm == "cap" else _shirt(nm)
		_rail.add_child(thing)
		_home[nm] = Vector3(x, 0.0, 0.09)
		thing.position = _home[nm]
		_things[nm] = thing
		_lift[nm] = 0.0


## A shirt on its wire hanger, hanging from the peg (its top at y = 0): a soft, flat body, sleeves hanging, a collar.
func _shirt(nm: String) -> Node3D:
	var n := Node3D.new()
	var mat: StandardMaterial3D = _check_mat() if nm == "check" else _mat(SHIRTS[nm])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# the outline, front view (metres; y down from the hanger's shoulders at -0.06)
	var o := PackedVector2Array([Vector2(-0.05, -0.05), Vector2(-0.2, -0.085), Vector2(-0.27, -0.12), Vector2(-0.31, -0.33),
		Vector2(-0.24, -0.35), Vector2(-0.205, -0.2), Vector2(-0.2, -0.74), Vector2(0.2, -0.74), Vector2(0.205, -0.2),
		Vector2(0.24, -0.35), Vector2(0.31, -0.33), Vector2(0.27, -0.12), Vector2(0.2, -0.085), Vector2(0.05, -0.05),
		Vector2(0.0, -0.11)])
	var tris := Geometry2D.triangulate_polygon(o)
	for side in [1.0, -1.0]:                           # (front and back, a little apart, bowed out at the chest)
		st.set_normal(Vector3(0, 0, side))
		var order := [0, 1, 2] if side > 0 else [0, 2, 1]
		for t in range(0, tris.size(), 3):
			for j in order:
				var p := o[tris[t + j]]
				var bow := 0.035 * (1.0 - absf(p.x) / 0.32) * clampf(-p.y / 0.3, 0.0, 1.0) * clampf((0.74 + p.y) / 0.3 + 0.4, 0.0, 1.0)
				st.set_uv(Vector2(p.x + 0.5, -p.y))
				st.add_vertex(Vector3(p.x, p.y, side * (0.012 + bow)))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	n.add_child(mi)
	for side in [-1.0, 1.0]:                           # (the collar's two points, turned down over the yoke)
		var cp := MeshInstance3D.new()
		var cpm := PrismMesh.new()
		cpm.size = Vector3(0.07, 0.06, 0.006)
		cp.mesh = cpm
		cp.material_override = mat
		cp.position = Vector3(side * 0.04, -0.1, 0.05)
		cp.rotation = Vector3(0, 0, PI + side * 0.5)
		n.add_child(cp)
	var placket := MeshInstance3D.new()               # (the buttons' line down the front)
	var pm := BoxMesh.new()
	pm.size = Vector3(0.028, 0.6, 0.004)
	placket.mesh = pm
	placket.material_override = _mat((SHIRTS["check"] if nm == "check" else SHIRTS[nm]).darkened(0.12))
	placket.position = Vector3(0, -0.42, 0.05)
	n.add_child(placket)
	var wood := _mat(Color(0.58, 0.42, 0.26), 0.6)      # (a wooden hanger: its hook up to the peg, its bar in the shoulders)
	var hook := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.003
	hm.bottom_radius = 0.003
	hm.height = 0.05
	hook.mesh = hm
	hook.material_override = _mat(Color(0.6, 0.6, 0.62), 0.35)
	hook.position = Vector3(0, -0.02, 0.0)
	n.add_child(hook)
	for side in [-1.0, 1.0]:
		var bar := MeshInstance3D.new()
		var bbm := BoxMesh.new()
		bbm.size = Vector3(0.21, 0.018, 0.012)
		bar.mesh = bbm
		bar.material_override = wood
		bar.position = Vector3(side * 0.1, -0.072, 0.026)
		bar.rotation = Vector3(0, 0, -side * 0.24)
		n.add_child(bar)
	for c in n.get_children():
		(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return n


func _cap() -> Node3D:                                 # (a dark cotton cap on the last peg, its peak out)
	var n := Node3D.new()
	var dark := _mat(Color(0.14, 0.15, 0.17))
	var crown := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.095
	sm.height = 0.12
	sm.is_hemisphere = true
	crown.mesh = sm
	crown.material_override = dark
	crown.position = Vector3(0, -0.11, 0.02)
	crown.rotation = Vector3(-PI / 2.0 + 0.35, 0, 0)
	n.add_child(crown)
	var peak := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.07
	pm.bottom_radius = 0.07
	pm.height = 0.008
	peak.mesh = pm
	peak.material_override = dark
	peak.position = Vector3(0, -0.2, 0.07)
	peak.rotation = Vector3(0.5, 0, 0)
	peak.scale = Vector3(1.0, 1.0, 0.7)
	n.add_child(peak)
	return n


# ---- your hand ----

func _pick_at(pos: Vector2) -> String:
	var best := ""
	var bd := INF
	for nm in ORDER:
		if nm == _taken:
			continue
		var c: Vector3 = _rail.global_transform * (_home[nm] + Vector3(0, -0.12 if nm == "cap" else -0.38, 0))
		var sp := cam.unproject_position(c)
		var half := Vector2(110, 90) if nm == "cap" else Vector2(130, 230)
		half *= get_viewport().get_visible_rect().size.y / 1080.0
		if absf(sp.x - pos.x) < half.x and absf(sp.y - pos.y) < half.y and sp.distance_to(pos) < bd:
			bd = sp.distance_to(pos)
			best = nm
	return best


func _unhandled_input(e: InputEvent) -> void:
	if cam == null or _done or _taken != "":
		return
	if e is InputEventMouseMotion:
		_hover = _pick_at(e.position)
		_focus = -1
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var nm := _pick_at(e.position)
		if nm != "":
			_choose(nm)
			get_viewport().set_input_as_handled()
	elif e is InputEventKey and e.pressed and not e.echo:
		if e.keycode in [KEY_LEFT, KEY_RIGHT, KEY_TAB]:
			_focus = (maxi(_focus, 0) + (-1 if e.keycode == KEY_LEFT else 1) + ORDER.size()) % ORDER.size() if _focus >= 0 else 0
			_hover = ORDER[_focus]
			get_viewport().set_input_as_handled()
		elif e.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_E] and _hover != "":
			_choose(_hover)
			get_viewport().set_input_as_handled()


func _choose(nm: String) -> void:
	if nm == "cap":
		if _cap_t < 0.0:
			_cap_t = 0.0
			if tasks:
				tasks.reached_cap = true
			_line(L("Divya: \"Anna, a cap? It ruins your hair. Put it back.\"", "திவ்யா: \"அண்ணா, தொப்பியா? முடி கெட்டுப்போகும். வச்சுடு.\""))
		return
	_taken = nm
	_take_t = 0.0
	_hover = ""
	if tasks:
		tasks.shirt = nm
	_line(L("A good shirt for a big day.", "பெரிய நாளுக்கு நல்ல சட்டை."))
	print("DRESS3D picked %s%s" % [nm, " (reached for the cap first)" if _cap_t >= 0.0 else ""])


func _line(s: String) -> void:
	_say = s
	_say_t = 3.0


func _process(dt: float) -> void:
	if cam == null or _rail == null:
		return
	_t += dt
	_say_t = maxf(_say_t - dt, 0.0)
	for nm in _things:                                 # (pointed at: up off its peg a little, swaying)
		var want := 1.0 if nm == _hover else 0.0
		_lift[nm] = move_toward(float(_lift[nm]), want, dt * 5.0)
		var th: Node3D = _things[nm]
		if nm == _taken:
			continue
		var k: float = _lift[nm]
		th.position = _home[nm] + Vector3(0, 0.025 * k, 0.03 * k)
		th.rotation = Vector3(-0.08 * k, 0, sin(_t * 2.2 + float(ORDER.find(nm))) * (0.012 + 0.03 * k))
	if _cap_t >= 0.0:                                  # (the cap: lifted, held, back on its peg)
		_cap_t += dt
		var c: Node3D = _things["cap"]
		var up := clampf(_cap_t / 0.35, 0.0, 1.0) * clampf((1.8 - _cap_t) / 0.4, 0.0, 1.0)
		c.position = _home["cap"] + Vector3(0, 0.06 * up, 0.18 * up)
		if _cap_t > 2.2:
			_cap_t = -2.0                              # (back; reached once is remembered on tasks)
	if _taken != "" and _take_t >= 0.0:               # (taken down: off the peg towards him, then he has it on)
		_take_t += dt
		var th: Node3D = _things[_taken]
		var k := clampf(_take_t / 0.6, 0.0, 1.0)
		th.position = _home[_taken] + Vector3(0, 0.06 * sin(k * PI) - 0.25 * k * k, 0.5 * k)
		th.rotation = Vector3(0.0, k * 0.6, 0.0)
		if _take_t > 0.55 and th.visible:
			th.visible = false
			_wear(_taken)
		if _take_t > 1.6 and not _done:
			_end()
	if skip and not _done:                            # (testing: the blue one, after a look at the rail)
		_auto_t += dt
		if _auto_t > 0.75 and _auto_t - dt <= 0.75:
			_test_shot("dress_rail_still")
		var pick := "blue"                               # (testing: --storyshirt=white / check, another one)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--storyshirt=") and SHIRTS.has(a.get_slice("=", 1)):
				pick = a.get_slice("=", 1)
		if _auto_t > 0.9 and _hover == "" and _taken == "":
			_hover = pick
		if _auto_t > 1.6 and _taken == "":
			_test_shot("dress_rail")
			_choose(pick)
	if _ui:
		_ui.queue_redraw()


func _wear(nm: String) -> void:
	var col: Color = SHIRTS[nm]
	story.set("day_top", "#" + col.to_html(false))
	if model and story.has_method("_tint"):
		story._tint(model, "top", col)
		model.set_meta("dressed", true)


func _test_shot(nm: String) -> void:
	if shots == "":
		return
	await RenderingServer.frame_post_draw
	var path := shots.path_join("%s.jpg" % nm)
	get_viewport().get_texture().get_image().save_jpg(path, 0.88)
	print("DRESS3D picture %s" % path)


func _end() -> void:
	_done = true
	var tw := create_tween()                            # (the camera back to the walk)
	var from := cam.global_transform
	tw.tween_method(func(k: float):
		if is_instance_valid(_from_cam):
			cam.global_transform = from.interpolate_with(_from_cam.global_transform, k), 0.0, 1.0, 0.6) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
	if is_instance_valid(_from_cam):
		_from_cam.make_current()
	for n in [cam, _layer]:
		if is_instance_valid(n):
			n.queue_free()
	_things.clear()
	_rail = null
	cam = null
	walker.set("scripted", false)
	walker.activate()
	finished.emit()


# ---- on screen: only what's said, as the game's other lines are (no card, no labels) ----

func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 5
	add_child(_layer)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.draw.connect(_draw_ui)
	_layer.add_child(_ui)


func _draw_ui() -> void:
	if _say_t <= 0.0 or _say == "":
		return
	var k := Style.s(_ui)
	var vs := _ui.get_viewport_rect().size
	var a := clampf(_say_t / 0.4, 0.0, 1.0)
	var font := ThemeDB.fallback_font
	var fs := int(26 * k)
	var w := font.get_string_size(_say, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var r := Rect2(Vector2((vs.x - w) * 0.5 - 22 * k, vs.y * 0.84 - fs - 12 * k), Vector2(w + 44 * k, fs + 28 * k))
	_ui.draw_rect(r, Color(0.08, 0.08, 0.09, 0.62 * a))
	_ui.draw_string(font, Vector2(r.position.x + 22 * k, r.end.y - 16 * k), _say, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, a))
