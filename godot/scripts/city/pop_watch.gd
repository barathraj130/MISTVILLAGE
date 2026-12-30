extends Node
## (testing) --popwatch[=drive|still]: the population brief's acceptance test. Every frame, every person the city
## puts on its streets (city_walkers.gd's walkers, city_activity.gd's people at spots, citizens.gd's near bodies) is
## watched from the camera, and three things are counted when they happen where Karthik could see them (in the
## camera's view, within 120 m, nothing solid between):
##   appear   someone shows up who wasn't there the frame before
##   vanish   someone in view is gone the next frame (hidden or freed)
##   jump     someone moves more than 4 m in one frame (set down elsewhere)
## drive: the car on autopilot through the streets for 120 s. still: the car stopped, turned round every 15 s (the
## camera looking behind and back), 120 s. walk: Karthik on foot along the footpaths (the walkers' own), through
## whoever is there. door: on foot, into the nearest building every 25 s, 8 s inside, out again (the frames inside,
## and the first second out, aren't counted: the view itself changed). return: driven away for 50 s, then set back
## where he started (as after a cut) and driven again: the street he left, filled again (the first 2 s after the
## cut not counted). One line every 10 s ("POPS ..."), a summary at the end, then quit.

const SEE := 120.0
const SECS := 120.0

var city
var mode := "drive"
var _last := {}                # instance id → {"vis": bool, "pos": Vector3, "seen": bool}
var counts := {"appear": 0, "vanish": 0, "jump": 0, "frames": 0, "people_seen": 0}
var _t := 0.0
var _log := 0.0
var _turn := 0.0
var _go := false
var _grace := 0.0                # (seconds not counted: after a cut, a door)
var _start_xf: Transform3D
var _strip := -1
var _s := 0.0
var _dir := 1.0
var _door_t := 0.0
var _inside_t := -1.0
var _back := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--popwatch="):
			mode = a.get_slice("=", 1)
	_start.call_deferred()


func _start() -> void:
	await get_tree().create_timer(14.0).timeout
	_start_xf = city.car.global_transform
	if mode in ["drive", "return"]:
		city.car.autopilot = true
	if mode in ["walk", "door"]:
		city.car.linear_velocity = Vector3.ZERO
		await get_tree().create_timer(1.0).timeout
		city.toggle_on_foot()
		await get_tree().create_timer(2.0).timeout
	_go = true


func _physics_process(dt: float) -> void:
	if not _go:
		return
	_t += dt
	_log += dt
	if mode == "still":
		city.car.linear_velocity = Vector3.ZERO
		_turn += dt
		if _turn > 15.0:
			_turn = 0.0
			city.car.rotate_y(PI)
	if mode == "walk" or mode == "door":
		_walk(dt)
	if mode == "door":
		_doors(dt)
	if mode == "return" and not _back and _t > 50.0:
		_back = true
		city.car.global_transform = _start_xf
		city.car.linear_velocity = Vector3.ZERO
		_grace = 2.0
		_last = {}
	_grace -= dt
	if city.indoors or _grace > 0.0:
		_last = {}
	else:
		_watch()
	if _log >= 10.0:
		_log = 0.0
		print("POPS t=%.0f %s" % [_t, str(counts)])
	if _t >= SECS:
		print("POPS done (%s): %s" % [mode, str(counts)])
		get_tree().quit()


## On foot along a footpath (the walkers' strips): faced at a point 5 m on along it, walking; at its end, back.
func _walk(_dt: float) -> void:
	var w = city.get_node_or_null("Walkers")
	var me: Node3D = city.walker
	if w == null or me == null or city.indoors or w._strips.is_empty():
		return
	if _strip < 0 or _strip >= w._strips.size():
		var bd := INF
		for j in w._strips.size():                         # (the nearest footpath to him)
			var st: Dictionary = w._strips[j]
			var c: PackedFloat32Array = st["c"]
			var k := 0.0
			while k < c[c.size() - 1]:
				var d: float = (w._at(st, k) as Vector3).distance_to(me.global_position)
				if d < bd:
					bd = d
					_strip = j
					_s = k
				k += 4.0
	var st: Dictionary = w._strips[_strip]
	var total: float = st["c"][st["c"].size() - 1]
	var here: Vector3 = w._at(st, _s)
	if here.distance_to(me.global_position) < 2.5:
		_s += 2.0 * _dir
		if _s > total or _s < 0.0:
			_dir = -_dir
			_s = clampf(_s, 0.0, total)
	var to: Vector3 = w._at(st, _s + 3.0 * _dir) - me.global_position
	me.rotation.y = atan2(-to.x, -to.z)
	me.auto_input = Vector2(0, -1)


## In at the nearest building every 25 s, out again after 8 s.
func _doors(dt: float) -> void:
	if city.doors == null or city.walker == null:
		return
	if _inside_t >= 0.0:
		_inside_t += dt
		if _inside_t > 8.0:
			_inside_t = -1.0
			city.doors.leave(city.walker)
			_grace = 1.0
			counts["doors"] = int(counts.get("doors", 0)) + 1
		return
	_door_t += dt
	if _door_t > 25.0:
		_door_t = 0.0
		var d: Dictionary = city.doors._a_door(city.walker.global_position, {})
		if not d.is_empty():
			city.walker.auto_input = Vector2.ZERO
			city.doors.enter(d, city.walker)
			_inside_t = 0.0
			_grace = 1.0


func _people() -> Array:
	var out: Array = []
	var w = city.get_node_or_null("Walkers")
	if w:
		for q in w.people:
			out.append([q["node"], "walker"])
	var a = city.get_node_or_null("Activity")
	if a:
		for p in a.pool:
			out.append([p["node"], "activity"])
	if city.get("citizens") and city.citizens:
		for c in city.citizens.people:
			if c["node"] != null and is_instance_valid(c["node"]):
				out.append([c["node"], "citizen"])
	return out


func _seen(cam: Camera3D, pos: Vector3) -> bool:
	var chest := pos + Vector3.UP * 1.2
	if cam.global_position.distance_to(chest) > SEE or not cam.is_position_in_frustum(chest):
		return false
	var rq := PhysicsRayQueryParameters3D.create(cam.global_position, chest)
	rq.exclude = [city.car.get_rid()]
	var hit := get_viewport().get_world_3d().direct_space_state.intersect_ray(rq)
	return hit.is_empty() or (hit["position"] as Vector3).distance_to(chest) < 1.0


func _watch() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	counts["frames"] += 1
	var now := {}
	for e in _people():
		var n = e[0]
		if not is_instance_valid(n):
			continue
		var node := n as Node3D
		var id := node.get_instance_id()
		var vis := node.is_visible_in_tree()
		var pos := node.global_position
		var seen := vis and _seen(cam, pos)
		now[id] = {"vis": vis, "pos": pos, "seen": seen}
		if seen:
			counts["people_seen"] += 1
		var was: Dictionary = _last.get(id, {})
		if was.is_empty():
			if seen and counts["frames"] > 1:
				counts["appear"] += 1
			continue
		if vis and not bool(was["vis"]) and seen:
			counts["appear"] += 1
			print("POPS appear %s %.0f m" % [e[1], cam.global_position.distance_to(pos)])
		elif bool(was["seen"]) and not vis:
			counts["vanish"] += 1
			print("POPS vanish %s %.0f m" % [e[1], cam.global_position.distance_to(pos)])
		elif vis and bool(was["vis"]) and (pos - (was["pos"] as Vector3)).length() > 4.0 and (seen or bool(was["seen"])):
			counts["jump"] += 1
			counts["jump_" + str(e[1])] = int(counts.get("jump_" + str(e[1]), 0)) + 1
			print("POPS jump %s %.0f m → %.0f m from the camera" % [e[1], cam.global_position.distance_to(was["pos"]), cam.global_position.distance_to(pos)])
	for id in _last:                                     # (freed while in view)
		if not now.has(id) and bool(_last[id]["seen"]):
			counts["vanish"] += 1
	_last = now
