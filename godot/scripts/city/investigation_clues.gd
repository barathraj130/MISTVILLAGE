extends Node
## The story's evidence, as ordinary things at its own places (story/investigation_clues.json): a doorbell camera on
## Ashwin's wall, a CCTV camera on the shop at Kathir's, a bench with tea tumblers at Sekar's stall, a stool with the
## moneylender's ledger at Pudhur Vayal, a table with the report's pages at the hospital, a ticket stub on a bench at
## the bus stand. Nothing glows, nothing is prompted, nothing is collected from them: they're part of the place while
## the story is on the part where that evidence is found, and the evidence is still found the story's own way there
## (the talk, the recording, the monitor, the hand-over), so the evidence wall, a bought word's one leg and the doubts
## all stand. They go when the story has moved past that part.
## First made by Codex (2026-12-04) as glowing clues collected with E; rebuilt 2026-12-06 (those were under the
## ground and away from the story's places, handed evidence over out of order, and broke the game's scene).
##   Which story steps: worked out once from the story's own data (slice.json), by the steps' fields, not numbers.
##   Where: the story place's x, z is a point on the road; the thing goes against the nearest building's wall there
##          (on it at "height", or on the ground in front of it), never on the road; the ground's height under it.
##   Saved: nothing of its own; it follows the story's step, which the story's save keeps.
##   --cluetest  (testing) each one's window and place printed, and a picture when one is put out (user://clue_*.jpg)
##   --cluetour  (testing) without the story: the car to each place in turn, its thing put out, a picture of it in
##               daylight, where it went (wall or not, how far from the place, its height against the ground)

const CLUES_PATH := "res://story/investigation_clues.json"
const WALL_SEARCH := 14.0                          # m round the place's point to find a building's wall
const CHAPTER := "res://story/slice.json"         # (the markers are this chapter's: not the prologue's)
const CHECK_EVERY := 0.5

var city: Node = null
var clues: Array = []                              # each: the json entry plus "lo", "hi" (step window), "pos"
var _ready_for := ""                               # (the chapter the windows were worked out for)
var _shown := {}                                   # tag → its marker (Node3D)
var _t := 0.0
var _shot := {}                                    # (testing: the tags pictured)
var _touring := false


func _ready() -> void:
	var f := FileAccess.open(CLUES_PATH, FileAccess.READ)
	if f == null:
		push_warning("investigation_clues: no %s" % CLUES_PATH)
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary and (parsed as Dictionary).has("clues"):
		clues = (parsed as Dictionary)["clues"]


func _process(dt: float) -> void:
	if _touring:
		return
	_t -= dt
	if _t > 0.0:
		return
	_t = CHECK_EVERY
	var story = city.get("story") if city else null
	if story == null or story.data.is_empty() or str(story.chapter_path) != CHAPTER:
		_hide_all()
		return
	if _ready_for != str(story.chapter_path):
		_work_out(story)
	var step: int = int(story.step)
	for c in clues:
		var tag := str(c["tag"])
		var want: bool = c.has("lo") and step >= int(c["lo"]) and step <= int(c["hi"])
		if _shown.has(tag) and not is_instance_valid(_shown[tag]):
			_shown.erase(tag)                            # (its tile went with it: put out again when the tile's back)
		if want and not _shown.has(tag) and not c.get("no_wall", false):
			_show(c)
		elif not want and _shown.has(tag):
			_hide(tag)
	if "--cluetest" in OS.get_cmdline_user_args():
		_test_pictures()


## Each clue's step window and place, from the story's own steps.
func _work_out(story) -> void:
	_ready_for = str(story.chapter_path)
	var steps: Array = story.data["steps"]
	for c in clues:
		c.erase("lo")
		c.erase("hi")
		var lo := -1
		var hi := -1
		if c.has("anchor"):
			hi = _find(steps, c["anchor"], 0, 1)
			if hi >= 0 and c.has("from_back"):
				lo = _find(steps, c["from_back"], hi, -1)
		elif c.has("from"):
			lo = _find(steps, c["from"], 0, 1)
			if lo >= 0 and c.has("until"):
				hi = _find(steps, c["until"], lo + 1, 1)
		var place := str(c.get("place", ""))
		if lo < 0 or hi < lo or not (story.data["places"] as Dictionary).has(place):
			push_warning("investigation_clues: %s: no window in the story (%d..%d) or no place '%s'" % [c["tag"], lo, hi, place])
			continue
		c["lo"] = lo
		c["hi"] = hi
		c["pos"] = story.place_pos(place)
		if "--cluetest" in OS.get_cmdline_user_args():
			print("CLUETEST %s at %s (%s): steps %d to %d" % [c["tag"], place, str((c["pos"] as Vector3).snapped(Vector3.ONE * 0.1)), lo, hi])


## The first step from `start` going `dir` (1 forward, -1 back) whose fields match `m`.
static func _find(steps: Array, m: Dictionary, start: int, dir: int) -> int:
	var i := start
	while i >= 0 and i < steps.size():
		if _matches(steps[i], m):
			return i
		i += dir
	return -1


static func _matches(st: Dictionary, m: Dictionary) -> bool:
	for k in m:
		if k == "item":                                 # (a give step's item id)
			var it: Variant = st.get("item", {})
			if not (it is Dictionary and str((it as Dictionary).get("id", "")) == str(m[k])):
				return false
		elif k == "text":                               # (words in one of its lines)
			if not JSON.stringify(st.get("lines", [])).contains(str(m[k])):
				return false
		elif str(st.get(k, "")) != str(m[k]):
			return false
	return true


func _show(c: Dictionary) -> bool:
	var streamer = city.get("streamer")
	if streamer == null:
		return false
	var p: Vector3 = c["pos"]
	var k := Vector2i(floori(p.x / float(streamer.tile)), floori(p.z / float(streamer.tile)))
	if not streamer.loaded.has(k):                      # (its tile not in yet: tried again at the next check)
		return false
	var g: float = streamer.height_at(p.x, p.z)
	if is_nan(g):
		return false
	var on_wall := str(c.get("mount", "ground")) == "wall"
	var wall := _wall_near(Vector3(p.x, g, p.z))
	if wall.is_empty() and not on_wall:                  # (out of town, no wall by the road: the open ground beside it)
		wall = _open_ground_near(Vector3(p.x, g, p.z))
	if wall.is_empty():
		push_warning("investigation_clues: %s: no wall or open ground within %d m of %s" % [c["tag"], int(WALL_SEARCH), c["place"]])
		c["no_wall"] = true
		return false
	var n: Vector3 = wall["normal"]
	var thing := _build(str(c.get("prop", "")))
	if thing == null:
		return false
	thing.name = "Clue_%s" % c["tag"]
	(streamer.loaded[k] as Node3D).add_child(thing)    # (goes with its tile)
	var hit: Vector3 = wall["at"]
	var at: Vector3
	if wall.get("open", false):                          # (on the open ground itself, its front to the road)
		at = Vector3(hit.x, hit.y, hit.z)
	elif on_wall:
		var gw: float = streamer.height_at(hit.x + n.x * 0.6, hit.z + n.z * 0.6)
		at = Vector3(hit.x, (g if is_nan(gw) else gw) + float(c.get("height", 1.5)), hit.z) + n * 0.03
	else:
		var fp := hit + n * 0.75                         # (on the ground in front of the wall: the footpath)
		var gf: float = streamer.height_at(fp.x, fp.z)
		at = Vector3(fp.x, g if is_nan(gf) else gf, fp.z)
	thing.global_transform = Transform3D(Basis.looking_at(-n, Vector3.UP), at)   # (its front, +Z, out from the wall)
	thing.set_meta("clue", c)
	_shown[str(c["tag"])] = thing
	c["placed"] = {"wall": not wall.get("open", false), "at": at, "from_place": Vector2(at.x - p.x, at.z - p.z).length(), "ground": g}
	return true


## The nearest building wall round `p` (rays out at 1 m up, every 15°): {"at", "normal"} or {}.
func _wall_near(p: Vector3) -> Dictionary:
	var space := get_viewport().get_world_3d().direct_space_state
	var body = city.streamer.get("body")
	var best := {}
	var bd := WALL_SEARCH
	for i in 24:
		var dir := Vector3(sin(i * TAU / 24.0), 0.0, cos(i * TAU / 24.0))
		var from := p + Vector3.UP * 1.0
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * WALL_SEARCH)
		var hit := space.intersect_ray(q)
		if hit.is_empty() or hit["collider"] != body:
			continue
		var nn: Vector3 = hit["normal"]
		if absf(nn.y) > 0.3:                            # (a wall, not a kerb's top or a slope)
			continue
		var d := from.distance_to(hit["position"])
		if d < bd:
			bd = d
			best = {"at": hit["position"] - Vector3.UP * 1.0, "normal": Vector3(nn.x, 0.0, nn.z).normalized()}
	return best


## The nearest open ground off the road round `p` (the terrain itself, nothing built and no road surface within 1.8 m
## of it), 4–14 m out: {"at", "normal" (towards the road), "open"} or {}.
func _open_ground_near(p: Vector3) -> Dictionary:
	for r: float in [4.0, 6.0, 8.0, 10.0, 12.0, 14.0]:
		for i in 24:
			var dir := Vector3(sin(i * TAU / 24.0), 0.0, cos(i * TAU / 24.0))
			var q := p + dir * r
			var ok := _surface_under(q) == "ground"
			for j in 8:
				if not ok:
					break
				var o := Vector3(sin(j * TAU / 8.0), 0.0, cos(j * TAU / 8.0)) * 1.8
				ok = _surface_under(q + o) == "ground"
			if ok:
				var gy: float = city.streamer.height_at(q.x, q.z)
				if is_nan(gy):
					continue
				return {"at": Vector3(q.x, gy, q.z), "normal": -dir, "open": true}
	return {}


## What the city is made of straight under (x, z): "ground", "asphalt", "earth", ... or "" (nothing, or not the city).
func _surface_under(q: Vector3) -> String:
	var space := get_viewport().get_world_3d().direct_space_state
	var body = city.streamer.get("body")
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(q.x, 900.0, q.z), Vector3(q.x, 0.0, q.z)))
	if hit.is_empty() or hit["collider"] != body:
		return ""
	var co := body as CollisionObject3D
	var oid := co.shape_find_owner(int(hit["shape"]))
	var sn = co.shape_owner_get_owner(oid) if oid >= 0 else null
	return str((sn as Node).get_meta("surface", "")) if sn is Node else ""


# ---- the things themselves: plain, small, as found in Coimbatore (front +Z, standing on y = 0) ----
static func _mat(c: Color, rough := 0.7, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


static func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)
	return mi


static func _cyl(parent: Node3D, r: float, h: float, at: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = 12
	mi.mesh = cm
	mi.material_override = mat
	mi.position = at
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func _build(kind: String) -> Node3D:
	var n := Node3D.new()
	var black := _mat(Color(0.06, 0.06, 0.07), 0.45)
	var white := _mat(Color(0.88, 0.88, 0.85), 0.55)
	var wood := _mat(Color(0.42, 0.28, 0.16), 0.8)
	var steel := _mat(Color(0.75, 0.76, 0.78), 0.3, 0.9)
	var paper := _mat(Color(0.93, 0.92, 0.86), 0.9)
	match kind:
		"doorbell_camera":                               # (a slim video doorbell by the door, its lens and button)
			_box(n, Vector3(0.06, 0.13, 0.025), Vector3(0, 0, 0.0125), black)
			_cyl(n, 0.012, 0.01, Vector3(0, 0.035, 0.028), _mat(Color(0.02, 0.02, 0.05), 0.1, 0.3), Vector3(PI / 2, 0, 0))
			_cyl(n, 0.013, 0.006, Vector3(0, -0.035, 0.027), _mat(Color(0.3, 0.55, 0.9), 0.4), Vector3(PI / 2, 0, 0))
		"cctv_camera":                                   # (a bullet camera on a bracket, looking down the street)
			_box(n, Vector3(0.1, 0.1, 0.02), Vector3(0, 0, 0.01), white)
			_cyl(n, 0.015, 0.12, Vector3(0, 0, 0.07), white, Vector3(PI / 2, 0, 0))
			var cam := Node3D.new()
			cam.position = Vector3(0, -0.02, 0.15)
			cam.rotation = Vector3(-0.35, 0, 0)
			n.add_child(cam)
			_cyl(cam, 0.045, 0.24, Vector3(0, 0, 0.08), white, Vector3(PI / 2, 0, 0))
			_cyl(cam, 0.03, 0.01, Vector3(0, 0, 0.2), black, Vector3(PI / 2, 0, 0))
		"tea_bench":                                     # (a plank bench by the stall, two steel tumblers on it)
			_box(n, Vector3(1.4, 0.05, 0.32), Vector3(0, 0.43, 0), wood)
			for x in [-0.6, 0.6]:
				_box(n, Vector3(0.05, 0.42, 0.28), Vector3(x, 0.21, 0), wood)
			for x in [-0.25, -0.1]:
				_cyl(n, 0.03, 0.09, Vector3(x, 0.5, 0.04), steel)
		"ledger_stool":                                  # (a plastic stool, a red cloth-bound ledger on it)
			_box(n, Vector3(0.36, 0.04, 0.36), Vector3(0, 0.45, 0), _mat(Color(0.12, 0.35, 0.65), 0.5))
			for x in [-0.15, 0.15]:
				for z in [-0.15, 0.15]:
					_cyl(n, 0.02, 0.44, Vector3(x, 0.22, z), _mat(Color(0.12, 0.35, 0.65), 0.5))
			_box(n, Vector3(0.26, 0.05, 0.2), Vector3(0, 0.495, 0), _mat(Color(0.55, 0.08, 0.07), 0.8))
			_box(n, Vector3(0.24, 0.035, 0.19), Vector3(0.008, 0.495, 0), paper)
		"report_table":                                  # (a small steel-legged table, two loose pages on it)
			_box(n, Vector3(0.9, 0.04, 0.5), Vector3(0, 0.74, 0), _mat(Color(0.36, 0.3, 0.24), 0.75))
			for x in [-0.4, 0.4]:
				for z in [-0.2, 0.2]:
					_cyl(n, 0.015, 0.72, Vector3(x, 0.36, z), steel)
			var pg := _box(n, Vector3(0.21, 0.003, 0.297), Vector3(-0.1, 0.762, 0.02), paper)
			pg.rotation.y = 0.12
			var pg2 := _box(n, Vector3(0.21, 0.003, 0.297), Vector3(0.08, 0.765, -0.03), paper)
			pg2.rotation.y = -0.2
		"ticket_bench":                                  # (a bus-stand bench, a pink ticket stub left on it)
			_box(n, Vector3(1.6, 0.04, 0.38), Vector3(0, 0.45, 0), steel)
			for x in [-0.7, 0.7]:
				_box(n, Vector3(0.05, 0.43, 0.34), Vector3(x, 0.215, 0), steel)
			var tk := _box(n, Vector3(0.06, 0.002, 0.03), Vector3(0.3, 0.472, 0.05), _mat(Color(0.95, 0.62, 0.72), 0.9))
			tk.rotation.y = 0.5
		_:
			n.free()
			return null
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return n


func _hide(tag: String) -> void:
	var m = _shown.get(tag)
	if m != null and is_instance_valid(m):
		(m as Node).queue_free()
	_shown.erase(tag)
	_shot.erase(tag)


func _hide_all() -> void:
	for tag in _shown.keys():
		_hide(tag)


## (testing) a marker that's out: a picture of it from 9 m off, 3 m up, and how it stands against the ground.
func _test_pictures() -> void:
	for tag in _shown:
		var m = _shown[tag]
		if not is_instance_valid(m):
			_shown.erase(tag)                           # (its tile went: shown again when it's back)
			return
		if _shot.has(tag):
			continue
		_shot[tag] = true
		var at: Vector3 = (m as Node3D).global_position
		var g: float = city.streamer.height_at(at.x, at.z)
		print("CLUETEST %s put out at %s, the ground there %.2f, %.1f m from the place's point, story step %d" % [tag, str(at.snapped(Vector3.ONE * 0.1)), g, float((m as Node3D).get_meta("clue")["placed"]["from_place"]), int(city.story.step)])
		var cam := Camera3D.new()
		cam.fov = 55.0
		city.add_child(cam)
		var fwd: Vector3 = (m as Node3D).global_basis.z
		cam.global_position = at + fwd * 2.6 + Vector3.UP * 1.1 + (m as Node3D).global_basis.x * 0.8
		cam.look_at(at + Vector3.UP * 0.3, Vector3.UP)
		var was = get_viewport().get_camera_3d()
		cam.make_current()
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://clue_%s.jpg" % tag), 0.85)
		if was and is_instance_valid(was):
			was.make_current()
		cam.queue_free()
		return


## (testing) --cluetour: the car to each place in turn, its thing put out by day, a picture of it (user://clue_*.jpg).
func tour() -> void:
	_touring = true
	var tree := get_tree()
	await tree.create_timer(6.0).timeout
	var story_data := {}
	var f := FileAccess.open(CHAPTER, FileAccess.READ)
	if f:
		story_data = JSON.parse_string(f.get_as_text())
	city.set("_free_clock", true)
	city.fines.sim.minute = 11.0 * 60.0
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cluetour="):
			only = a.substr(11)                           # (testing: just this one, --cluetour=E19)
	for c in clues:
		if only != "" and str(c["tag"]) != only:
			continue
		var pl: Dictionary = story_data["places"].get(str(c["place"]), {})
		if pl.is_empty():
			continue
		c["pos"] = Vector3(float(pl["x"]), 0.0, float(pl["z"]))
		var car = city.car
		car.freeze = true
		car.global_position = Vector3(float(pl["x"]), 500.0, float(pl["z"]))
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 30000:
			await tree.create_timer(0.5).timeout
			if city.streamer.loaded.size() >= 9 and city.streamer.pending.is_empty() and city.streamer.queued.is_empty():
				break
		var g: float = city.streamer.height_at(float(pl["x"]), float(pl["z"]))
		car.global_position = Vector3(float(pl["x"]), (g if not is_nan(g) else 450.0) + 30.0, float(pl["z"]))   # (out of the way)
		await tree.create_timer(1.0).timeout
		var ok := _show(c)
		if not ok:
			print("CLUETOUR %s at %s: not put out (%s)" % [c["tag"], c["place"], "no wall near" if c.get("no_wall", false) else "tile or ground not in"])
			continue
		var m: Node3D = _shown[str(c["tag"])]
		var pd: Dictionary = c["placed"]
		print("CLUETOUR %s %s at %s: %s, %.1f m from the place's point, %.2f m over the ground under it" % [c["tag"], c["prop"], c["place"], "against a wall" if pd["wall"] else "on open ground off the road",
			float(pd["from_place"]), m.global_position.y - float(city.streamer.height_at(m.global_position.x, m.global_position.z))])
		var cam := Camera3D.new()
		cam.fov = 50.0
		city.add_child(cam)
		var fwd := m.global_basis.z
		var close := str(c.get("mount", "")) == "wall"
		var look := m.global_position + Vector3.UP * (0.0 if close else 0.35)
		var space := get_viewport().get_world_3d().direct_space_state
		for side: float in [0.9, -0.9, 0.0, 1.8, -1.8]:          # (a view with nobody and nothing in front of it)
			cam.global_position = m.global_position + fwd * (1.2 if close else 2.2) + Vector3.UP * (0.15 if close else 2.3) + m.global_basis.x * (side * (0.4 if close else 1.0))
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, look)).is_empty():
				break
		cam.look_at(look, Vector3.UP)
		cam.make_current()
		await tree.create_timer(1.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://clue_%s.jpg" % c["tag"]), 0.88)
		cam.queue_free()
		_hide(str(c["tag"]))
	print("CLUETOUR done")
	tree.quit()
