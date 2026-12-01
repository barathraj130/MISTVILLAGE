extends SceneTree
## (testing) The 150 faces, shown and measured (the 150+ unique faces brief: "do not claim there are 150 unique faces
## simply because 150 IDs have been generated: demonstrate that the faces look visibly different").
##   1. Faces.generate(): the 150 profiles (80 men, 70 women; young, middle-aged, old), written to story/faces.json
##   2. every pair of faces in each group measured (the RMS movement of the face's vertices between them, mm): the
##      closest pair, the median pair; and, for scale, what one feature moved all the way does (a nose made fully
##      humped, a chin fully wider)
##   3. every face rendered front, three-quarter and side on one bust per group (the same light, the same camera),
##      its id written under it: contact sheets docs/shots/faces/sheet_front.jpg, sheet_three_quarter.jpg, sheet_side.jpg
##   4. each group's closest pair side by side (front and three-quarter): closest_pairs.jpg, to judge the worst case
## FACES lines. godot --path . --audio-driver Dummy --script tests/faces_gallery.gd -- [--out=DIR]

const Faces := preload("res://scripts/people/faces.gd")
const CELL := Vector2i(200, 250)

var out := "res://../docs/shots/faces"
var world: Node3D
var cam: Camera3D
var label: Label
var busts := {}
var heads := {}


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.get_slice("=", 1)
	if out.begins_with("res://"):
		out = ProjectSettings.globalize_path(out)
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(CELL.x * 2, CELL.y * 2)
	world = Node3D.new()
	root.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.42, 0.44, 0.47)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.8, 0.82)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var key := DirectionalLight3D.new()                  # (a studio's key light, high and to the side, and a fill)
	key.rotation = Vector3(deg_to_rad(-30), deg_to_rad(35), 0)
	key.light_energy = 1.6
	key.shadow_enabled = true
	world.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(deg_to_rad(-10), deg_to_rad(-60), 0)
	fill.light_energy = 0.5
	world.add_child(fill)
	cam = Camera3D.new()
	cam.fov = 24.0
	world.add_child(cam)
	cam.make_current()
	var layer := CanvasLayer.new()
	world.add_child(layer)
	label = Label.new()
	label.add_theme_font_size_override("font_size", 26)
	label.add_theme_color_override("font_color", Color(1, 1, 1))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	label.add_theme_constant_override("outline_size", 6)
	label.position = Vector2(12, root.size.y - 44)
	layer.add_child(label)
	for g in Faces.PLAN:
		var path: String = Faces.BUSTS % [String(g).left(1), String(g).substr(2)]
		var b := (load(path) as PackedScene).instantiate() as Node3D
		b.visible = false
		world.add_child(b)
		busts[g] = b
		for m in b.find_children("*", "MeshInstance3D", true, false):
			if String(m.name).begins_with("Head"):
				heads[g] = m
	_run.call_deferred()


func _frame_head(b: Node3D, view: String) -> void:
	var head: MeshInstance3D = null
	for m in b.find_children("*", "MeshInstance3D", true, false):
		if String(m.name).begins_with("Head"):
			head = m
	var bb: AABB = head.global_transform * head.get_aabb()
	var c := Vector3(0.0, bb.end.y - 0.13, bb.get_center().z)
	var d := 0.95
	match view:
		"front":
			cam.global_position = c + Vector3(0, 0.02, d)
		"three_quarter":
			cam.global_position = c + Vector3(d * 0.68, 0.04, d * 0.73)
		"side":
			cam.global_position = c + Vector3(d, 0.02, 0)
	cam.look_at(c, Vector3.UP)


func _grab() -> Image:
	for i in 3:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.resize(CELL.x, CELL.y, Image.INTERPOLATE_LANCZOS)
	return img


func _run() -> void:
	await process_frame
	var t0 := Time.get_ticks_msec()
	var res: Array = Faces.generate(heads)
	var profiles: Array = res[0]
	var info: Dictionary = res[1]
	print("FACES generated %d profiles in %.1f s" % [profiles.size(), (Time.get_ticks_msec() - t0) / 1000.0])
	# story/faces.json: the profiles, persistent (the same ids, the same faces)
	var f := FileAccess.open("res://story/faces.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"note": "The city's faces (scripts/people/faces.gd, tools/humans/face_basis.py): each a set of feature weights on a shared bust. Made by tests/faces_gallery.gd; the same every run.", "faces": profiles}, " "))
	f = null
	# 2. every pair in each group
	var closest: Array = []
	var all_d: Array = []
	for g in info:
		var shapes: Array = info[g]["shapes"]
		var ids: Array = profiles.filter(func(p): return "%s_%s" % [p["sex"], p["band"]] == g).map(func(p): return p["id"])
		var mn := INF
		var pair := []
		var ds: Array = []
		for i in shapes.size():
			for j in range(i + 1, shapes.size()):
				var dd := Faces.distance(shapes[i], shapes[j])
				ds.append(dd)
				if dd < mn:
					mn = dd
					pair = [ids[i], ids[j]]
		ds.sort()
		all_d.append_array(ds)
		closest.append([g, pair, mn])
		# for scale: one feature moved all the way, alone
		var kv: Dictionary = info[g]["kv"]
		var pairs: Dictionary = info[g]["pairs"]
		var zero := PackedFloat32Array()
		zero.resize(int(info[g]["n3"]))
		var single := []
		for feat in ["nose-hump", "chin-width", "head-scale-horiz", "mouth-scale-horiz"]:
			if pairs.has(feat):
				single.append("%s %.1f" % [feat, Faces.distance(Faces.shape_vec({feat: 1.0}, kv, pairs, int(info[g]["n3"])), zero)])
		print("FACES %s: %d faces, %d pairs: closest %.2f mm (%s and %s), median %.2f mm, widest %.2f mm; one feature alone, all the way: %s mm" % [g, shapes.size(),
			ds.size(), mn, pair[0], pair[1], ds[ds.size() / 2], ds[-1], ", ".join(single)])
	all_d.sort()
	print("FACES all %d same-bust pairs: closest %.2f mm, 5th percentile %.2f mm, median %.2f mm" % [all_d.size(), all_d[0], all_d[int(all_d.size() * 0.05)], all_d[all_d.size() / 2]])
	# 3. the sheets
	var shots := {}
	for view in ["front", "three_quarter", "side"]:
		var cols := 15
		var rows := int(ceil(profiles.size() / float(cols)))
		var sheet := Image.create(cols * CELL.x, rows * CELL.y, false, Image.FORMAT_RGB8)
		for n in profiles.size():
			var p: Dictionary = profiles[n]
			var g := "%s_%s" % [p["sex"], p["band"]]
			for k in busts:
				(busts[k] as Node3D).visible = k == g
			Faces.apply(busts[g], p)
			_frame_head(busts[g], view)
			label.text = str(p["id"])
			var img: Image = await _grab()
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, CELL), Vector2i((n % cols) * CELL.x, (n / cols) * CELL.y))
			if view != "side":
				shots["%s|%s" % [p["id"], view]] = img
		sheet.save_jpg("%s/sheet_%s.jpg" % [out, view], 0.86)
		print("FACES sheet %s: %d faces" % [view, profiles.size()])
	# 4. the closest pair of each group, side by side
	var cp := Image.create(4 * CELL.x, closest.size() * CELL.y, false, Image.FORMAT_RGB8)
	for r in closest.size():
		var pair: Array = closest[r][1]
		var col := 0
		for id in pair:
			for view in ["front", "three_quarter"]:
				cp.blit_rect(shots["%s|%s" % [id, view]], Rect2i(Vector2i.ZERO, CELL), Vector2i(col * CELL.x, r * CELL.y))
				col += 1
	cp.save_jpg("%s/closest_pairs.jpg" % out, 0.88)
	print("FACES closest pairs sheet: %s" % ", ".join(closest.map(func(c): return "%s %s~%s %.2f mm" % [c[0], c[1][0], c[1][1], c[2]])))
	print("FACES done")
	quit()
