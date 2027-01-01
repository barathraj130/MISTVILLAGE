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
		story.goal.text = ""                             # (a cutscene: no keys, nothing to do)
		story.prompt.visible = false
		_walk_start()                                    # (a cutscene: he gets up and goes to the hall himself)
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
		_walk(dt)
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


## -- the walk to the TV (the user, 2027-01-01: "after wake up he walks to the hall as a cut scene and watches
## TV"): on waking (the step's "wake": at his cot first), the way to the TV found through the house's doorways (a
## grid over the floor, a step open where nothing's in the way at knee and chest height), and he walks it, the
## camera a little behind and above him, the keys not his; there, the TV.
var _path := PackedVector3Array()
var _pi := 0
var _walk_t := 0.0


func _walk_start() -> void:
	var w = story.city.walker
	story._cams_on()
	if w == null:
		_watch()
		return
	if step.get("wake", false):
		var bed: Node3D = story.room.find_child("Mark_karthik_room", true, false)
		if bed:
			var at: Vector3 = bed.global_position + bed.global_basis.z * 0.9
			w.spawn_at(at, at + bed.global_basis.z)
	_path = _route(w.global_position, _tv_at)
	_pi = 0
	_walk_t = 0.0
	w.active = true
	var back := Vector3(sin(w.rotation.y), 0.0, cos(w.rotation.y))
	story.scene_cam.fov = 55.0
	story.scene_cam.global_position = w.global_position + back * 2.4 + Vector3.UP * 2.0
	story.scene_cam.look_at(w.global_position + Vector3.UP * 1.3, Vector3.UP)


func _walk(dt: float) -> void:
	var w = story.city.walker
	if w == null:
		_watch()
		return
	_walk_t += dt
	if story._skip and story._shots != "" and int(_walk_t / 2.0) != int((_walk_t - dt) / 2.0):   # (testing: the walk)
		story._shot()
	while _pi < _path.size() and Vector2(_path[_pi].x - w.global_position.x, _path[_pi].z - w.global_position.z).length() < 0.35:
		_pi += 1
	if _pi >= _path.size() or _walk_t > 25.0 or (story._skip and _walk_t > 14.0):
		w.auto_input = Vector2.INF
		_watch()
		return
	var to: Vector3 = _path[_pi] - w.global_position
	w.rotation.y = lerp_angle(w.rotation.y, atan2(-to.x, -to.z), minf(1.0, dt * 6.0))
	w.auto_input = Vector2(0.0, -0.75)                  # (a walk, not hurried)
	w.auto_run = false
	var fwd := Vector3(-sin(w.rotation.y), 0.0, -cos(w.rotation.y))
	var eye: Vector3 = w.global_position - fwd * 2.1 + Vector3.UP * 1.9
	var cam: Camera3D = story.scene_cam
	cam.global_position = cam.global_position.lerp(eye, minf(1.0, dt * 2.5))
	var look: Vector3 = w.global_position + Vector3.UP * 1.25 + fwd * 0.8
	cam.global_transform = cam.global_transform.interpolate_with(cam.global_transform.looking_at(look, Vector3.UP), minf(1.0, dt * 5.0))


func _route(from: Vector3, to: Vector3) -> PackedVector3Array:
	var space: PhysicsDirectSpaceState3D = story.city.get_world_3d().direct_space_state
	var ex: Array[RID] = []
	var w = story.city.walker
	if w:
		ex.append(w.get_rid())
	var y0: float = story.room.global_position.y
	var C := 0.25
	var lo := Vector2(minf(from.x, to.x) - 6.0, minf(from.z, to.z) - 6.0)
	var nx := int((absf(from.x - to.x) + 12.0) / C)
	var nz := int((absf(from.z - to.z) + 12.0) / C)
	var cell := func(i: int, j: int) -> Vector3: return Vector3(lo.x + i * C, y0, lo.y + j * C)
	var clear := func(a: Vector3, b: Vector3) -> bool:
		for h in [0.35, 1.1]:
			var side := Vector3(b.z - a.z, 0.0, a.x - b.x).normalized() * 0.22
			for o in [Vector3.ZERO, side, -side]:
				var q := PhysicsRayQueryParameters3D.create(a + o + Vector3.UP * h, b + o + Vector3.UP * h)
				q.exclude = ex
				if not space.intersect_ray(q).is_empty():
					return false
		return true
	var s := Vector2i(roundi((from.x - lo.x) / C), roundi((from.z - lo.y) / C))
	var g := Vector2i(roundi((to.x - lo.x) / C), roundi((to.z - lo.y) / C))
	var came := {s: s}
	var q: Array[Vector2i] = [s]
	var qi := 0
	var found := false
	var best := s
	while qi < q.size() and qi < 20000:
		var c: Vector2i = q[qi]
		qi += 1
		if (c - g).length_squared() < (best - g).length_squared():
			best = c
		if (c - g).length_squared() <= 2:
			g = c
			found = true
			break
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if n.x < 0 or n.y < 0 or n.x > nx or n.y > nz or came.has(n):
				continue
			if clear.call(cell.call(c.x, c.y), cell.call(n.x, n.y)):
				came[n] = c
				q.append(n)
	var pts: Array[Vector3] = []
	if not found and (best - g).length() * C < 1.6:     # (the spot itself taken, a chair or the rug's edge: as near as the floor goes)
		g = best
		found = true
	if found:
		var c := g
		while c != s:
			pts.push_front(cell.call(c.x, c.y))
			c = came[c]
	if pts.is_empty() or pts[pts.size() - 1].distance_to(Vector3(to.x, y0, to.z)) < 0.3:
		pts.append(Vector3(to.x, y0, to.z))
	var out := PackedVector3Array()                      # (the corners only: straight where the way is clear)
	var at := Vector3(from.x, y0, from.z)
	var k := 0
	while k < pts.size():
		var far := k
		for m in range(k, mini(k + 40, pts.size())):
			if clear.call(at, pts[m]):
				far = m
		out.append(pts[far])
		at = pts[far]
		k = far + 1
	print("NEWSROOM route to the TV: %d corners (%s), %d cells seen, from %s to %s" % [out.size(), "found" if found else "none", came.size(), from, to])
	return out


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
