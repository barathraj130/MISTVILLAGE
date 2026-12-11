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
##   Where: in the scene itself, by what the story sets out there ("at_scene"): beside Lakshmi's door (on the wall
##          behind her), on the wall behind Kathir's counter in his shop, by Sekar's tea stall, beside the mortuary
##          attendant at the hospital's side gate, by the Salem counter where Pandi queues, beside Joseph in the
##          godown. Put out once that person, stall or room is there; gone with it, or when the story moves on.
##   Saved: nothing of its own; it follows the story's step, which the story's save keeps.
##   --cluetest  (testing) each one's window printed, and where each went and a picture of it when it's put out
##               (user://clue_*.jpg): run the story over a window, e.g. --story --storyskip --storyfrom=193
##               --storystop=205 --cluetest

const CLUES_PATH := "res://story/investigation_clues.json"
const CHAPTER := "res://story/slice.json"         # (the markers are this chapter's: not the prologue's)
const CHECK_EVERY := 0.5

var city: Node = null
var clues: Array = []                              # each: the json entry plus "lo", "hi" (step window), "pos"
var _ready_for := ""                               # (the chapter the windows were worked out for)
var _shown := {}                                   # tag → its marker (Node3D)
var _t := 0.0
var _shot := {}                                    # (testing: the tags pictured)
var _testing := "--cluetest" in OS.get_cmdline_user_args()


func _ready() -> void:
	var f := FileAccess.open(CLUES_PATH, FileAccess.READ)
	if f == null:
		push_warning("investigation_clues: no %s" % CLUES_PATH)
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary and (parsed as Dictionary).has("clues"):
		clues = (parsed as Dictionary)["clues"]


## Looking closely (the user's "evidence on the spot"): on foot, within 1.4 m of one of the things put out,
## "E: look closer" (small, low on the screen); E: the camera close on it, his thought out loud (story subtitles),
## a note on his wall (kind "noticed": an observation, not the evidence) and the flag "noticed_<tag>"; E again or
## after a few seconds, back. Not while a story person stands near (E is theirs then).
var _near := ""                                    # the tag he could look at now
var _look_cam: Camera3D
var _look_was: Camera3D
var _look_t := 0.0
var _e_was := false
var _hint: Label
var _hint_layer: CanvasLayer


func _look_step(dt: float) -> void:
	var story = city.get("story") if city else null
	var w = city.get("walker") if city else null
	var e := Input.is_key_pressed(KEY_E)
	var pressed := e and not _e_was
	_e_was = e
	if _look_cam != null:                              # (looking: E again, or the time's up)
		_look_t += dt
		if pressed or _look_t > 5.0:
			_look_end(story)
		return
	_near = ""
	if w != null and story != null and w.get("active") != false and not story.box.visible:   # (not across a talk or a choice)
		var wp: Vector3 = w.global_position
		var best := 1.4                                 # (close enough to reach out: any way he's turned)
		for tag in _shown:
			var th = _shown[tag]
			if not is_instance_valid(th):
				continue
			var d: Vector3 = (th as Node3D).global_position - wp
			d.y = 0.0
			if d.length() < best:
				best = d.length()
				_near = str(tag)
		for k in story.cast:                            # (a story person close by: E is for them)
			var a = story.cast[k]
			if is_instance_valid(a) and (a as Node3D).visible and (a as Node3D).global_position.distance_to(wp) < 2.5:
				_near = ""
	_in_room = false
	if _near == "" and story != null and story.room != null and is_instance_valid(story.room):
		# (a room scene: he isn't walking, the scene has him; the clue set out in this room, the lobby camera in Kathir's
		#  shop, the ledger in the godown, could never be looked at, its observation never reached the wall. E, free in a
		#  room scene (its lines go on with Enter), looks at it now)
		for tag in _shown:
			var th = _shown[tag]
			if not is_instance_valid(th) or story.flags.get("noticed_" + str(tag), false):
				continue
			var c: Dictionary = (th as Node).get_meta("clue")
			if str((c.get("at_scene", {}) as Dictionary).get("by", "")) == "room" and (story.room as Node).is_ancestor_of(c.get("_anchor")):
				_near = str(tag)
				_in_room = true
	_show_hint(_near != "", story)
	if _near != "" and pressed:
		_look_start(_near, story)


var _in_room := false                      # the clue E would look at is a room scene's (no walking there)
var _was_active := true                    # his walking before a look, given back after
var _was_line: Array = []                  # [box shown, who, said]: the line up before a look
var _was_model_vis := true                 # his model shown before a look


func _show_hint(on: bool, story) -> void:
	if _hint == null:
		_hint_layer = CanvasLayer.new()
		_hint_layer.layer = 4
		add_child(_hint_layer)
		_hint = Label.new()
		_hint.add_theme_font_size_override("font_size", 18)
		_hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
		_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
		_hint.add_theme_constant_override("outline_size", 6)
		_hint_layer.add_child(_hint)
	_hint.visible = on
	if on:
		var ta: bool = story != null and str(story.lang) == "ta"
		_hint.text = "E: கிட்ட பாருங்க" if ta else "E: look closer"
		var vs := get_viewport().get_visible_rect().size
		if _in_room:                                     # (above the scene's lines, not under them)
			var th = _shown.get(_near)
			var lb: Dictionary = (th as Node).get_meta("clue").get("label", {}) if th != null else {}
			_hint.text += ": " + str(lb.get("ta" if ta else "en", "")) if not lb.is_empty() else ""
			_hint.position = Vector2(vs.x * 0.5 - _hint.get_minimum_size().x * 0.5, vs.y * 0.12)
		else:
			_hint.position = Vector2(vs.x * 0.5 - 70.0, vs.y * 0.74)


func _look_start(tag: String, story) -> void:
	var th: Node3D = _shown[tag]
	var c: Dictionary = th.get_meta("clue")
	_look_was = get_viewport().get_camera_3d()
	_look_cam = Camera3D.new()
	_look_cam.fov = 45.0
	_look_cam.near = 0.03
	add_child(_look_cam)
	var front: Vector3 = th.global_basis.z
	var small: bool = str(c.get("mount", "ground")) == "wall" or (c.get("at_scene", {}) as Dictionary).has("wall")   # (set on
	# a wall by the scene: framed close and level, as a wall thing; framed as one on the floor, 0.85 m above the lobby camera
	# high on Kathir's wall, the look was from over the ceiling, at the roof slab)
	var side: Vector3 = front.cross(Vector3.UP).normalized()
	var wk = city.get("walker")
	if wk != null and side.dot(wk.global_position - th.global_position) > 0.0:
		side = -side                                       # (from the side he isn't standing on)
	_look_cam.global_position = th.global_position + front * (0.7 if small else 1.2) + side * (0.25 if small else 0.7) \
		+ Vector3.UP * (0.05 if small else 0.85)
	_was_model_vis = wk != null and wk.get("model") != null and (wk.model as Node3D).visible
	if wk != null and wk.get("model") != null:            # (his own head out of the way while he looks)
		(wk.model as Node3D).visible = false
	_look_cam.look_at(th.global_position + Vector3.UP * (0.0 if small else 0.4), Vector3.UP)
	_look_cam.make_current()
	_look_t = 0.0
	_was_active = city.walker.active if city.walker else false
	_was_line = [story.box.visible, story.who.text, story.said.text]   # (a room scene's line, given back after)
	if city.walker:
		city.walker.active = false
	_hint.visible = false
	story._say({"who": "karthik", "en": c["look"]["en"], "ta": c["look"]["ta"]}, false)
	var note: Dictionary = c.get("note", {})
	if story.wall and not note.is_empty():
		story.wall.add({"id": "noticed_" + tag, "kind": "noticed", "title": note["title"], "body": note["body"]})
	story.flags["noticed_" + tag] = true
	print("CLUELOOK %s: looked at closely, a note on the wall" % tag)


func _look_end(story) -> void:
	if is_instance_valid(_look_was):
		_look_was.make_current()
	_look_cam.queue_free()
	_look_cam = null
	var wk = city.get("walker")
	if wk != null and wk.get("model") != null:
		(wk.model as Node3D).visible = _was_model_vis
	if story:
		story.box.visible = bool(_was_line[0]) if _was_line.size() == 3 else false
		if _was_line.size() == 3 and bool(_was_line[0]):
			story.who.text = str(_was_line[1])
			story.said.text = str(_was_line[2])
	if city.walker:
		city.walker.active = _was_active                  # (as it was: in a room scene he wasn't walking)
	_was_line = []


func _process(dt: float) -> void:
	_look_step(dt)
	_t -= dt
	if _t > 0.0:
		return
	_t = CHECK_EVERY if not _testing else 0.1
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
		if _shown.has(tag) and (not is_instance_valid(_shown[tag]) or not _anchor_still(story, c)):
			_hide(tag)                                   # (its tile, its room or what it was beside went)
		if want and not _shown.has(tag) and not c.get("no_room", false):
			_show(story, c)
		elif not want and _shown.has(tag):
			_hide(tag)
	if _testing:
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


## What the thing goes beside, if the story has set it out yet: the cast person (there and seen), the prop, the room.
func _anchor(story, c: Dictionary) -> Node3D:
	var sc: Dictionary = c.get("at_scene", {})
	match str(sc.get("by", "")):
		"cast":
			var a = story.cast.get(str(sc["who"]))
			return a if a != null and is_instance_valid(a) and (a as Node3D).visible else null
		"prop":
			for pr in story._props:
				if is_instance_valid(pr) and pr.scene_file_path.get_file().get_basename() == str(sc["prop"]):
					return pr
		"room":
			var r = story.room
			if r != null and is_instance_valid(r) and str(r.get_meta("room", "")) == str(sc["room"]):
				return story._mark(str(sc["mark"]))
	return null


## Still beside it? (a person who's only stepped out of sight still counts; a prop taken away or a room left doesn't)
func _anchor_still(story, c: Dictionary) -> bool:
	var an = c.get("_anchor")
	if an == null or not is_instance_valid(an):
		return false
	var sc: Dictionary = c.get("at_scene", {})
	if str(sc.get("by", "")) == "room":
		return story.room != null and is_instance_valid(story.room) and (story.room as Node).is_ancestor_of(an)
	return true


func _show(story, c: Dictionary) -> bool:
	var an := _anchor(story, c)
	if an == null:                                       # (not there yet: tried again at the next check)
		return false
	var sc: Dictionary = c["at_scene"]
	var room: Node3D = story.room if str(sc.get("by", "")) == "room" else null
	var base := an.global_position
	var at := Vector3.INF
	var face := Vector3.ZERO                             # (the way its front, +Z, looks)
	if sc.has("wall"):                                   # on a wall: behind the person, or away from another mark
		var dir := Vector3.ZERO
		if str(sc["wall"]) == "behind":
			dir = base - story._o
		else:
			var other: Node3D = story._mark(str(sc.get("away_from", "")))
			dir = base - other.global_position if other else -an.global_basis.z
		dir.y = 0.0
		dir = dir.normalized()
		var h := float(sc.get("height", 1.5))
		var floor_y := _floor_y(base, room)
		var w := _wall_from(Vector3(base.x, floor_y + h, base.z), dir, float(sc.get("within", 4.0)), room)
		if w.is_empty():
			if _testing:
				print("CLUETEST %s: no wall %s %s" % [c["tag"], sc["wall"], an.name])
			return false
		var n: Vector3 = w["normal"]
		var along := n.cross(Vector3.UP).normalized() * float(sc.get("along", 0.0))
		var hit: Vector3 = w["at"] + along
		at = Vector3(hit.x, (floor_y if room != null else _floor_y(hit + n * 0.5, room)) + h, hit.z) + n * 0.03
		face = n
	else:                                                # on the ground: where the scene says, or beside the person
		var cands: Array = []
		if sc.has("frame"):
			cands.append([story._w2(sc["frame"]), story._w2(sc["face_frame"])])
		elif sc.has("worlds"):                           # (the first of these that's open ground on their level)
			for wv in sc["worlds"]:
				cands.append([Vector3(float(wv[0]), 0, float(wv[1])), Vector3(float(wv[2]), 0, float(wv[3]))])
		elif sc.has("room_at"):
			var rt: Transform3D = room.global_transform
			cands.append([rt * Vector3(float(sc["room_at"][0]), 0, float(sc["room_at"][1])), rt * Vector3(float(sc["face_room"][0]), 0, float(sc["face_room"][1]))])
		elif sc.has("side"):                             # (either side of them, facing the way they face)
			for sd: float in [1.0, -1.0]:
				var q := base + an.global_basis.x * float(sc["side"]) * sd
				cands.append([q, q - an.global_basis.z])
		var best := []
		for cd in cands:
			var q: Vector3 = cd[0]
			if room == null and _surface_under(q) in ["asphalt", "earth", "gravel", ""]:
				continue                                 # (never on the road)
			var f: Vector3 = cd[1] - q
			f.y = 0.0
			var pick := [q, f.normalized(), INF]
			if room == null and (_roofed(q) or absf(_floor_y(q, null) - _floor_y(base, null)) > 0.7):
				continue                                 # (inside a building, or up on a roof or a wall's top)
			if sc.has("within"):                         # (against a wall if one's that near, and still in the open)
				var w := _wall_from(Vector3(q.x, _floor_y(q, room) + 0.6, q.z), Vector3.ZERO, float(sc["within"]), room)
				if not w.is_empty():
					var n: Vector3 = w["normal"]
					var wq: Vector3 = w["at"] + n * 0.45
					if room != null or not (_roofed(wq) or _surface_under(wq) in ["asphalt", "earth", "gravel", ""]
							or absf(_floor_y(wq, null) - _floor_y(base, null)) > 0.7):
						pick = [wq, n, (w["at"] - q).length()]
			if best.is_empty() or float(pick[2]) < float(best[2]):
				best = pick
			if sc.has("worlds"):
				break
		if best.is_empty():
			if _testing:
				print("CLUETEST %s: no ground off the road beside %s" % [c["tag"], an.name])
				if sc.has("worlds") and not c.has("_mapped"):  # (round them: rows +z, columns +x, 2 m apart; level vs theirs)
					c["_mapped"] = true
					for dz in range(6, -6, -1):
						var row := "z%6.1f " % (base.z + dz * 2.0)
						for dx in range(-9, 8):
							var q := base + Vector3(dx * 2.0, 0, dz * 2.0)
							var lv := _floor_y(q, null) - base.y
							row += "%s%s " % [_surface_under(q).substr(0, 2), "^" if lv > 0.7 else ("v" if lv < -0.7 else ("R" if _roofed(q) else "."))]
						print("CLUEMAP %s (x %.0f..%.0f)" % [row, base.x - 18, base.x + 14])
				if sc.has("frame") and not c.has("_mapped"):   # (what's round the scene: rows forward, columns right)
					c["_mapped"] = true
					for fz in range(10, -3, -1):
						var row := "f%3d " % fz
						for rx in range(-9, 3):
							row += "%-4s" % _surface_under(story._w2([float(rx), float(fz)])).substr(0, 3)
						print("CLUEMAP %s (r -9..2)" % row)
			return false
		at = best[0]
		at.y = _floor_y(at, room)
		face = best[1]
	if face.length() < 0.01 or is_nan(at.y):
		return false
	var parent: Node3D = room
	if parent == null:
		var st = city.streamer
		var k := Vector2i(floori(at.x / float(st.tile)), floori(at.z / float(st.tile)))
		if not st.loaded.has(k):
			return false
		parent = st.loaded[k]                            # (goes with its tile)
	var thing := _build(str(c.get("prop", "")))
	if thing == null:
		return false
	thing.name = "Clue_%s" % c["tag"]
	parent.add_child(thing)
	thing.global_transform = Transform3D(Basis.looking_at(-face, Vector3.UP), at)
	thing.set_meta("clue", c)
	c["_anchor"] = an
	c["placed"] = {"wall": sc.has("wall"), "at": at, "beside": str(an.name), "from_anchor": Vector2(at.x - base.x, at.z - base.z).length()}
	_shown[str(c["tag"])] = thing
	return true


## A roof (or anything of the city's) over q, up to 40 m: under it is inside.
func _roofed(q: Vector3) -> bool:
	var g: float = city.streamer.height_at(q.x, q.z)
	var from := Vector3(q.x, (q.y if is_nan(g) else g) + 0.5, q.z)
	var hit := get_viewport().get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * 40.0))
	return not hit.is_empty() and hit["collider"] == city.streamer.get("body")


## The floor under q: the room's (a ray down inside it), or the city's ground.
func _floor_y(q: Vector3, room: Node3D) -> float:
	if room == null:
		return city.streamer.height_at(q.x, q.z)
	var space := get_viewport().get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(q.x, room.global_position.y + 1.2, q.z), Vector3(q.x, room.global_position.y - 1.0, q.z)))
	return float(hit["position"].y) if not hit.is_empty() and room.is_ancestor_of(hit["collider"]) else room.global_position.y


## The nearest wall from `from` (a room's, or the city's buildings): straight along `dir` first (and 60° either side),
## all round if `dir` is zero; {"at" (at the ray's height), "normal"} or {}.
func _wall_from(from: Vector3, dir: Vector3, within: float, room: Node3D) -> Dictionary:
	var space := get_viewport().get_world_3d().direct_space_state
	var body = city.streamer.get("body")
	var dirs: Array = []
	if dir == Vector3.ZERO:
		for i in 24:
			dirs.append(Vector3(sin(i * TAU / 24.0), 0.0, cos(i * TAU / 24.0)))
	else:
		for i in range(-4, 5):
			dirs.append(dir.rotated(Vector3.UP, i * PI / 12.0))
	var best := {}
	var bd := within
	for d in dirs:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + (d as Vector3) * within))
		if hit.is_empty():
			continue
		var ok: bool = room.is_ancestor_of(hit["collider"]) if room != null else hit["collider"] == body
		var nn: Vector3 = hit["normal"]
		if not ok or absf(nn.y) > 0.3:                   # (a wall, not a step's top, a slope or a passer-by)
			continue
		var dd := from.distance_to(hit["position"])
		if dd < bd:
			bd = dd
			best = {"at": hit["position"], "normal": Vector3(nn.x, 0.0, nn.z).normalized()}
	return best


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


## (testing) one that's just been put out: where it went, and a picture of it (raised: the city's people have no
## collision, so a lower camera can have one standing in front of it).
func _test_pictures() -> void:
	for tag in _shown.keys():
		var m = _shown[tag]
		if not is_instance_valid(m) or _shot.has(tag):
			continue
		_shot[tag] = true
		var c: Dictionary = (m as Node3D).get_meta("clue")
		var pd: Dictionary = c["placed"]
		var room: Node3D = city.story.room if str(c["at_scene"].get("by", "")) == "room" else null
		var at: Vector3 = (m as Node3D).global_position
		var fl := _floor_y((c["_anchor"] as Node3D).global_position, room)
		if room == null:
			var an: Node3D = c["_anchor"]
			print("CLUETEST %s: %s stands at %s, %s; height_at there %.2f, the thing %s" % [tag, an.name, str(an.global_position.snapped(Vector3.ONE * 0.1)),
				"under a roof" if _roofed(an.global_position) else "in the open", city.streamer.height_at(an.global_position.x, an.global_position.z),
				"under a roof" if _roofed(at) else "in the open"])
		print("CLUETEST %s %s put out at %s beside %s (%.1f m from them), %s, %.2f m over the floor, story step %d" % [tag, c["prop"],
			str(at.snapped(Vector3.ONE * 0.1)), pd["beside"], float(pd["from_anchor"]), "on a wall" if pd["wall"] else "on the ground",
			at.y - fl, int(city.story.step)])
		var cam := Camera3D.new()
		cam.fov = 55.0
		city.add_child(cam)
		var fwd: Vector3 = (m as Node3D).global_basis.z
		var side: Vector3 = (m as Node3D).global_basis.x
		if pd["wall"]:
			cam.global_position = at + fwd * 1.6 + side * 0.5 + Vector3.UP * (0.1 if room == null else -0.4)
		elif room != null:
			cam.global_position = at + fwd * 1.6 + side * 0.6 + Vector3.UP * 1.4
		else:
			cam.global_position = at + fwd * 2.4 + side * 1.0 + Vector3.UP * 2.3
		var look := at + Vector3.UP * (0.0 if pd["wall"] else 0.35)
		var hit := get_viewport().get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(look, cam.global_position))
		if not hit.is_empty():                           # (a wall between: in front of it instead, in a narrow lane)
			cam.global_position = look + (hit["position"] - look) * 0.85
		cam.look_at(look, Vector3.UP)
		var was = get_viewport().get_camera_3d()
		cam.make_current()
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://clue_%s.jpg" % tag), 0.88)
		if room == null:                                 # (and from straight above: what's round it)
			cam.global_position = at + Vector3.UP * 22.0
			cam.look_at(at, Vector3.FORWARD)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://clue_%s_top.jpg" % tag), 0.85)
			var an: Node3D = c["_anchor"]                # (and the scene as he comes to it: from in front of them)
			var fr := -an.global_basis.z
			fr.y = 0.0
			cam.global_position = an.global_position + fr.normalized() * 5.0 + Vector3.UP * 1.7
			cam.look_at((an.global_position + at) * 0.5 + Vector3.UP * 0.8, Vector3.UP)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://clue_%s_scene.jpg" % tag), 0.85)
		if was and is_instance_valid(was):
			was.make_current()
		cam.queue_free()
		return


## (testing) --looktest: when a thing is put out and he's on foot, he's set 1 m in front of it facing it, E pressed,
## a picture (user://look_<tag>.jpg); then the wall: the claims, an evidence card tied to the first claim, broken()
## printed and a picture of the wall (user://look_wall.jpg). LOOKTEST lines.
func look_test() -> void:
	var tree := get_tree()
	while true:
		await tree.create_timer(0.5).timeout
		var w = city.get("walker")
		if w == null or _shown.is_empty():
			continue
		var tag: String = _shown.keys()[0]
		var th: Node3D = _shown[tag]
		var in_room: bool = str((th.get_meta("clue").get("at_scene", {}) as Dictionary).get("by", "")) == "room"
		var front: Vector3 = th.global_basis.z
		if not in_room:                               # (a room scene's: he isn't walking; E alone, from the scene)
			var at: Vector3 = th.global_position + front * 1.0
			var g: float = city.streamer.height_at(at.x, at.z)
			w.global_position = Vector3(at.x, (g if not is_nan(g) else at.y) + 0.05, at.z)
			if w.get("model") != null:
				(w.model as Node3D).global_rotation = Vector3(0, atan2(-front.x, -front.z), 0)
		var story = city.story
		for k in story.cast:                          # (the test only: nobody standing near, so E is the thing's)
			(story.cast[k] as Node3D).visible = false
		await tree.create_timer(1.0).timeout
		var d2: Vector3 = th.global_position - w.global_position
		var f2: Vector3 = (w.model as Node3D).global_basis.z if w.get("model") != null else Vector3.ZERO
		print("LOOKTEST near %s (wanted %s) · active %s · distance %.2f · facing %.2f · walker at %s, thing at %s" % [_near, tag,
			str(w.get("active")), Vector2(d2.x, d2.z).length(), f2.normalized().dot(Vector3(d2.x, 0, d2.z).normalized()),
			str(w.global_position.snapped(Vector3.ONE * 0.1)), str(th.global_position.snapped(Vector3.ONE * 0.1))])
		if not in_room:
			story.box.visible = false                 # (the test only: no line up, as before a talk)
		print("LOOKTEST %s: in a room scene %s, the hint %s" % [tag, str(in_room), str(_hint != null and _hint.visible)])
		var ev := InputEventKey.new()
		ev.keycode = KEY_E
		ev.pressed = true
		Input.parse_input_event(ev)
		await tree.create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://look_%s.jpg" % tag), 0.85)
		print("LOOKTEST looked %s, flag %s, wall has the note %s" % [_look_cam != null, story.flags.get("noticed_" + tag, false),
			story.wall.pool.any(func(p): return str(p["id"]) == "noticed_" + tag)])
		ev.pressed = false
		Input.parse_input_event(ev)
		await tree.create_timer(0.3).timeout
		var ev2 := InputEventKey.new()
		ev2.keycode = KEY_E
		ev2.pressed = true
		Input.parse_input_event(ev2)
		await tree.create_timer(0.5).timeout
		for cc in story._claim_cards():
			story.wall.add(cc)
		story.wall.add({"id": "E07", "tag": "E07", "kind": "card", "title": {"en": "Lobby camera", "ta": "லாபி கேமரா"}, "body": {"en": "test", "ta": "test"}})
		story.wall.state["pins"]["claim_0"] = Vector2(0.3, 0.4)
		story.wall.state["pins"]["E07"] = Vector2(0.6, 0.5)
		story.wall._toggle_thread("claim_0", "E07")
		print("LOOKTEST wall broken: %s" % str(story.wall.broken()))
		story.wall.open(str(story.lang))
		await tree.create_timer(0.8).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://look_wall.jpg"), 0.85)
		story.wall.set("_hover", "claim_1")             # (a claim still standing, under the mouse: its nudge)
		await tree.create_timer(0.4).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://look_wall_hover.jpg"), 0.85)
		tree.quit()
		return
