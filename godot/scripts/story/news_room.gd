extends Node
## The morning's news at home, in the house itself, not over it (the user, 2027-01-01: "cut scene of news should be
## more elegant: first radio and he moves to the hall, sees TV news"). A "news" step with "in_room": true:
##   radio  Amma's radio in the kitchen reads the bulletin; he's on his feet, the words under the picture as the
##          newsreader says them, on by themselves (E: the next); he can walk about the house while it plays.
##   tv     Divya has put the TV on in the hall: the ring at the TV; there, the camera comes round behind him onto
##          the screen, and the channel (news.gd, drawn into a picture) is on the TV itself, the anchor's words
##          under it. E: the next line; after the last, back on his feet.
## The words are the step's own (en/ta). Opened by story.gd _news_open; done, story._news_closed (the next step).

var story                        # story.gd
var step := {}
var medium := ""
var line_i := -1
var t_line := 0.0
var _at_tv := false
var _vp: SubViewport
var _pic: MeshInstance3D
var _tv_at := Vector3.ZERO       # where he stands to watch (in front of the screen)
var _tv_face := Vector3.ZERO     # the screen's middle
var _tv_out := Vector3.FORWARD   # the way the screen faces
var _e_down := true
var _cam_t := 0.0
var _cam_from := Transform3D()


func open(s, st: Dictionary) -> void:
	story = s
	if has_meta("shot"):
		remove_meta("shot")
	step = st
	medium = str(st.get("medium", "radio"))
	line_i = -1
	t_line = 0.0
	_at_tv = false
	_e_down = true
	if story.city.walker:
		story.city.walker.active = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	story.goal.visible = true
	if medium == "radio":
		story.news._play_pips()                          # (the time signal, then the newsreader)
		story.goal.text = story.tr_(st.get("speaker", {}))
		_line(0)
	else:
		if not _find_tv():                               # (no TV in this room: the old way, over the picture)
			story.news.open(st, story.lang)
			return
		story._ring.visible = true
		story.goal.text = story.tr_(st.get("speaker", {})) + ("\n(to the TV, in the hall)" if story.lang == "en" else "\n(ஹால்ல டிவி கிட்ட)")
	set_process(true)


func _lines() -> Array:
	return step.get("lines", [])


func _secs(i: int) -> float:
	var ls := _lines()
	if i < 0 or i >= ls.size():
		return 4.0
	return 3.4 + str(story.tr_((ls[i] as Dictionary).get("say", ls[i]))).length() * 0.055


func _line(i: int) -> void:
	line_i = i
	t_line = 0.0
	var ls := _lines()
	if i >= ls.size():
		_done()
		return
	var ln: Dictionary = ls[i]
	story.who.text = story.tr_(step.get("channel", {})).get_slice("  ·  ", 0)
	story.who.add_theme_color_override("font_color", Color(0.95, 0.78, 0.45))
	story.said.text = story.tr_(ln.get("say", ln))
	story.hint.text = ""
	story.box.visible = true
	if medium == "tv" and story.news.visible:            # (the picture on the TV at the same line)
		story.news.line_i = mini(i, ls.size() - 1)
		story.news.t_line = 0.0


func _process(dt: float) -> void:
	if story == null:
		return
	var e := Input.is_key_pressed(KEY_E) or Input.is_key_pressed(KEY_ENTER)
	var pressed := e and not _e_down
	_e_down = e
	if story._skip:
		pressed = t_line > 1.2
		if line_i == 1 and t_line > 1.0 and not has_meta("shot"):   # (testing: a picture of it)
			set_meta("shot", true)
			story._shot()
	if medium == "tv" and not _at_tv:
		var w: Node3D = story.city.walker
		if w == null:
			return
		story._ring.global_position = _tv_at + Vector3.UP * 0.03
		if Vector2(w.global_position.x - _tv_at.x, w.global_position.z - _tv_at.z).length() < 1.3 or story._skip:
			_watch()
		return
	if line_i < 0:
		return
	t_line += dt
	if medium == "tv" and _cam_t < 1.0:                  # (the camera coming round onto the screen)
		_cam_t = minf(1.0, _cam_t + dt / 1.6)
		var k := smoothstep(0.0, 1.0, _cam_t)
		story.scene_cam.global_transform = _cam_from.interpolate_with(_tv_shot(), k)
	if pressed or t_line > _secs(line_i):
		_line(line_i + 1)


## The screen: the room's "tv_black" panel (home_life.gd lights it the same way).
func _find_tv() -> bool:
	if story.room == null:
		return false
	for mi in story.room.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		for i in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(i)
			if mat == null or mat.resource_name != "tv_black":
				continue
			var vs: PackedVector3Array = m.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			var lo := Vector3.INF
			var hi := -Vector3.INF
			for v in vs:
				lo = lo.min(v)
				hi = hi.max(v)
			var box := AABB(lo, hi - lo)
			_tv_face = m.global_transform * Vector3(box.get_center().x, box.get_center().y, box.end.z + 0.006)
			_tv_out = (m.global_basis * Vector3(0, 0, 1)).normalized()
			_tv_out.y = 0.0
			_tv_out = _tv_out.normalized()
			_tv_at = _tv_face + _tv_out * 1.7
			_tv_at.y = story.room.global_position.y
			_pic = MeshInstance3D.new()                  # the channel's picture, on the screen's face
			var q := QuadMesh.new()
			q.size = Vector2(box.size.x * 0.93, box.size.y * 0.9)
			_pic.mesh = q
			_pic.position = Vector3(box.get_center().x, box.get_center().y, box.end.z + 0.006)
			_pic.visible = false
			m.add_child(_pic)
			return true
	return false


func _tv_shot() -> Transform3D:
	var side := _tv_out.cross(Vector3.UP).normalized()
	var eye := _tv_face + _tv_out * 3.1 + side * 0.8    # (over his shoulder, a step behind him: him and the screen)
	eye.y = story.room.global_position.y + 1.75
	return Transform3D(Basis.looking_at(_tv_face - eye, Vector3.UP), eye)


## He's at the TV: sat down to it, the camera behind him onto the screen, the channel on.
func _watch() -> void:
	_at_tv = true
	story._ring.visible = false
	story.goal.text = ""
	var w: Node3D = story.city.walker
	w.active = false
	w.velocity = Vector3.ZERO
	if w.has_method("spawn_at"):
		w.spawn_at(_tv_at, _tv_face)
	_vp = SubViewport.new()                             # news.gd drawing into a picture the size of a broadcast
	_vp.size = Vector2i(1280, 720)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	var n: Control = story.news
	n.get_parent().remove_child(n)
	_vp.add_child(n)
	n.open(step, story.lang)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.set_process_unhandled_key_input(false)            # (E is ours: a line on, the picture with it)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = _vp.get_texture()
	_pic.material_override = m
	_pic.visible = true
	var cur: Camera3D = story.get_viewport().get_camera_3d()
	_cam_from = cur.global_transform if cur else _tv_shot()
	_cam_t = 0.0
	story._cams_on()
	story.scene_cam.global_transform = _cam_from
	_line(0)


func _done() -> void:
	set_process(false)
	story.box.visible = false
	if _vp:
		var n: Control = story.news
		n.close()
		_vp.remove_child(n)
		story.ui.add_child(n)
		n.set_process_unhandled_key_input(true)
		_vp.queue_free()
		_vp = null
		if _pic:
			_pic.visible = false
		story._cams_back()
	if story.city.walker:
		story.city.walker.active = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	story.news.closed.emit()
