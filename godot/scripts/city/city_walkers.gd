extends Node3D
## People walking Coimbatore's footpaths (the street's standing people are city_streamer.gd's street life: still
## figures, cheap, for the distance; these move). A pool of the crowd people (crowd.gd's: tools/humans/crowd_cast.py,
## Idle, Talk, Walk, Run, Sit…) set down on the footpaths of the loaded tiles round Karthik, 35–85 m away and out of
## his sight where it can be, and walking them, each at their own pace (the Walk clip played to it: a cycle covers
## 1.25 m), a little to one side of the path; at a path's end, on along the next one that starts there, or turning
## back; turning smoothly, never in a snap. What they do:
##   walk       on along the footpath (one in eight with a phone to the ear, one in eight with a shopping bag:
##              crowd_clips.gd)
##   pause      stop a few seconds, look about (a slow turn), and go on
##   talk       two who meet stop and talk a while (one talks, the other listens, then the other way round)
##   aside      Karthik walking straight at one: a step to the other side of the path, and on
##   clear      a vehicle coming along the footpath at them: they run off it for a moment
##   cross      at a footpath's end with another across the road (6–22 m): now and then they cross. At the kerb,
##              facing over, a look one way and the other; when nothing is coming within 28 m (the traffic, his
##              car), straight over a little quicker than they walk, and on along the far footpath. Nothing comes
##              for 20 s: they give up and turn back
## How many are out follows the city's own clock (fines.sim): most in the morning and the evening, fewest at night.
## Far ones (over 50 m) are updated four times less often; past 85 m they're hidden and set down again near him.
## Not in a room (a story scene under the street), not while the story has the city in a cutscene of its own.
## graphics.gd "walkers": the pool's size (Low 16, Medium 24, High 36, Ultra 48).

const CROWD := "res://assets/people/crowd_%s.glb"
const KINDS := ["m1", "m2", "m3", "m4", "m5", "m6", "w1", "w2", "w3", "w4", "w5", "w6"]
const STRIDE := 1.25
const CrowdClips := preload("res://scripts/city/crowd_clips.gd")
const Living := preload("res://scripts/city/sf_living.gd")
const NpcLoco := preload("res://scripts/people/npc_loco.gd")
const AnimLod := preload("res://scripts/people/anim_lod.gd")
const SHORT_STEPS := ["w1", "w2", "w3", "w6"]           # (a churidar: short steps; crowd.gd's STRIDE. m3 in trousers now)
const PedSteer := preload("res://scripts/city/ped_steer.gd")
const Prof := preload("res://scripts/drive/prof.gd")
const SPAWN_MIN := 35.0
const SPAWN_MAX := 85.0
const NEAR := 50.0
# Continuity (the population brief): nobody appears or vanishes where Karthik can see it. A walker is only set down,
# hidden or moved where the camera can't see the spot (outside its view, or behind a building); past HARD_FAR they
# may go whatever the view (too small to notice at that range on any preset).
const HARD_FAR := 170.0
const VIEW_FAR := 170.0

var city
var count := 24
const CrowdClipsW := preload("res://scripts/city/crowd_clips.gd")
var people: Array = []
var _rng := RandomNumberGenerator.new()
var _strips: Array = []                        # [{"p": PackedVector3Array, "c": PackedFloat32Array (cumulative m), "hw": half width}]
var _strips_t := 0.0
var _frame := 0
var pops := {"spawn": 0, "spawn_seen": 0, "hide": 0, "hide_seen": 0, "move": 0, "move_seen": 0, "held": 0}   # (testing)
var crossed := 0                               # (testing: crossings made, start to the far kerb)
var gave_up := 0
var sig_waits := 0                             # (testing: crossings at a signal, waited for; made on its red)
var sig_cross := 0
var _avoid := not "--noavoid" in OS.get_cmdline_user_args()   # (testing: the old way, to compare what it costs)



## Our lambda off AnimLod's static as we go (a static holding a lambda past its owner crashed every quit on macOS:
## see city_water.gd _exit_tree).
func _exit_tree() -> void:
	AnimLod.ground_fn = Callable()

func _ready() -> void:
	if "--strucktest" in OS.get_cmdline_user_args():
		_struck_test.call_deferred()
	_rng.randomize()
	var scenes := {}
	for kk in KINDS:
		var path := CROWD % kk
		if ResourceLoader.exists(path):
			scenes[kk] = load(path)
	if scenes.is_empty():
		return
	var keys := scenes.keys()
	for i in count:
		var kk: String = keys[i % keys.size()]
		var node: Node3D = null
		if kk in Living.SAREE_CROWD:                       # (a saree: one of the real women, in a colour)
			node = Living.saree_woman(i * 7 + 3)
		if node == null:
			node = (scenes[kk] as PackedScene).instantiate() as Node3D
		node.visible = false
		add_child(node)
		var aps := node.find_children("*", "AnimationPlayer", true, false)
		if aps.is_empty():
			node.queue_free()
			continue
		var ap := aps[0] as AnimationPlayer
		for a in ["Walk", "Idle", "Talk", "Run"]:
			if ap.has_animation(a):
				ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		var habit := ""                                  # one in eight on the phone as they go, one in eight with a bag
		if CrowdClips.add(node, kk.left(1)):
			habit = ["phone", "bag", "", "", "", "", "", ""][i % 8]
			CrowdClips.hold(node, habit)
		NpcLoco.add(node, kk.left(1), kk in SHORT_STEPS)
		if not AnimLod.ground_fn.is_valid() and city and city.streamer:   # (close up, their feet on the street as
			AnimLod.ground_fn = func(x: float, y: float, z: float) -> float:   #  built: npc_feet.gd)
				return city.streamer.ground_near(x, y, z, 0.6, 1.0)
		node.set_meta("habit", habit)
		for m in node.find_children("*", "MeshInstance3D", true, false):
			(m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.scale = Vector3.ONE * _rng.randf_range(0.95, 1.04)
		people.append({"node": node, "ap": ap, "strip": -1, "s": 0.0, "dir": 1.0, "side": 0.0,
			"speed": _rng.randf_range(1.05, 1.5), "state": "off", "timer": 0.0, "yaw": 0.0, "want": 0.0, "acc": 0.0,
			"next_pause": _rng.randf_range(15.0, 50.0), "with": -1, "anim": ""})


## (testing) --walkertest: every 5 s, how many are out and doing what, any stuck (walking but not moving), any off
## the footpath's height; at 30 s the camera behind the nearest one walking, a picture (--shots=DIR), and quit.
var _log_t := 0.0
var _test_t := 0.0
var _last_pos := {}


func _test(dt: float, me: Node3D) -> void:
	_test_t += dt
	_log_t += dt
	if _log_t >= 5.0:
		_log_t = 0.0
		if city.get("traffic") and city.traffic:
			var sd := 1e9
			for sg in city.traffic.signals:
				sd = minf(sd, (sg[0] as Vector3).distance_to(me.global_position))
			var near_sg: Vector3 = Vector3.INF
			for sg in city.traffic.signals:
				if (sg[0] as Vector3).distance_to(me.global_position) <= sd + 0.1:
					near_sg = sg[0]
			print("WALKERS signals %d, nearest %.0f m at %s" % [city.traffic.signals.size(), sd, str(near_sg)])
		var states := {}
		var stuck := 0
		var off_ground := 0
		var near := 0
		for i in people.size():
			var q: Dictionary = people[i]
			states[q["state"]] = int(states.get(q["state"], 0)) + 1
			if q["state"] == "off":
				continue
			var node: Node3D = q["node"]
			if node.global_position.distance_to(me.global_position) < 40.0:
				near += 1
			if q["state"] == "walk" and _last_pos.has(i) and (node.global_position - _last_pos[i]).length() < 0.5:
				stuck += 1
			_last_pos[i] = node.global_position
			if q["strip"] >= 0 and q["strip"] < _strips.size():
				var np := node.global_position                # (the street under their feet, as built: not the map's line)
				var want_y: float = city.streamer.ground_near(np.x, np.y, np.z, 1.0, 1.2)
				if not is_nan(want_y) and absf(np.y - want_y) > 0.25 and q["state"] != "cross":
					off_ground += 1
		print("WALKERS t=%.0f out of %d: %s, within 40 m %d, stuck %d, off the ground %d, footpaths %d, busy %.2f, crossed %d (at signals %d of %d), gave up %d" % [_test_t,
			people.size(), str(states), near, stuck, off_ground, _strips.size(), _busy(), crossed, sig_cross, sig_waits, gave_up])
		print("WALKERS pops %s" % str(pops))
	var crossing := people.any(func(q): return q["state"] in ["kerb", "cross"])
	if (_test_t > (90.0 if "--crosstest" in OS.get_cmdline_user_args() else 30.0) or (crossing and "--crosstest" in OS.get_cmdline_user_args() and _test_t > 60.0)) and not has_meta("shot"):
		var best: Dictionary = {}
		var bd := INF
		for q in people:
			if "--habittest" in OS.get_cmdline_user_args() and (q["state"] != "walk" or (q["node"] as Node).get_meta("habit", "") == ""):
				continue                                 # (testing: one on the phone or with a bag)
			if q["state"] == ("cross" if crossing and people.any(func(o): return o["state"] == "cross") else ("kerb" if crossing else "walk")):
				var dd: float = (q["node"] as Node3D).global_position.distance_to(me.global_position)
				if dd < bd:
					bd = dd
					best = q
		if best.is_empty():
			return
		set_meta("shot", true)
		var n: Node3D = best["node"]
		var fwd := Vector3(sin(float(best["yaw"])), 0, cos(float(best["yaw"])))
		var cam := Camera3D.new()                       # (its own: the city moves its camera every frame)
		add_child(cam)
		if crossing:                                     # (from the side: the road, and them going over it)
			cam.global_position = n.global_position + Vector3(fwd.z, 0, -fwd.x) * 9.0 - fwd * 2.0 + Vector3.UP * 2.4
			cam.look_at(n.global_position + fwd * 2.0 + Vector3.UP * 0.9)
		else:
			cam.global_position = n.global_position - fwd * 5.5 + Vector3.UP * 2.2 + Vector3(fwd.z, 0, -fwd.x) * 1.5
			cam.look_at(n.global_position + fwd * 6.0 + Vector3.UP * 0.8)
			if "--habittest" in OS.get_cmdline_user_args():   # (from the front and side: the hand and what's in it)
				cam.global_position = n.global_position + fwd * 3.2 + Vector3(fwd.z, 0, -fwd.x) * -1.6 + Vector3.UP * 1.6
				cam.look_at(n.global_position + Vector3.UP * 1.1)
		cam.make_current()
		var dir := ""
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--shots="):
				dir = a.get_slice("=", 1)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		if dir != "":
			get_viewport().get_texture().get_image().save_jpg(dir + "/walkers.jpg", 0.88)
		if crossing:
			print("WALKERS picture of one %s" % best["state"])
		print("WALKERS picture behind one %.0f m from Karthik" % bd)
		get_tree().quit()


func _process(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	_process_timed(dt)
	Prof.add("walkers", t0)


func _process_timed(dt: float) -> void:
	if city == null or people.is_empty():
		return
	var me: Node3D = city.walker if city.walker else city.car
	if me == null or city.streamer == null:
		return
	if city.indoors or (city.story and city.story.room != null):
		for q in people:
			q["node"].visible = false
		return
	_frame += 1
	if "--walkertest" in OS.get_cmdline_user_args():
		_test(dt, me)
	_strips_t -= dt
	if _strips_t <= 0.0:
		_strips_t = 2.0
		_gather(me.global_position)
	var want := int(round(count * _busy()))
	var vel := Vector3.ZERO
	var on_foot := city.walker != null
	if not on_foot and city.car:
		vel = city.car.linear_velocity
		_hurry_check(dt, vel)
	for i in people.size():
		var q: Dictionary = people[i]
		if i >= want:                                          # (fewer out at this hour: they go when unseen)
			if q["state"] != "off" and not q["node"].visible:
				q["state"] = "off"
			if q["state"] != "off":
				var gp: Vector3 = (q["node"] as Node3D).global_position
				var gd := gp.distance_to(me.global_position)
				if gd > SPAWN_MIN and (gd > HARD_FAR or not _seen(gp)):
					q["state"] = "off"
					q["node"].visible = false
					pops["hide"] += 1
			if q["state"] == "off":
				continue
		if q["state"] == "off":
			_spawn(q, me.global_position)
			continue
		var node: Node3D = q["node"]
		var d := node.global_position.distance_to(me.global_position)
		if d > SPAWN_MAX + 10.0 and (d > HARD_FAR or not _seen(node.global_position)):
			if _spawn(q, me.global_position):
				pops["move"] += 1
				continue
			if d > HARD_FAR:                                   # (nowhere unseen to go: out of the way till there is)
				q["state"] = "off"
				node.visible = false
				continue
		q["acc"] = float(q["acc"]) + dt
		if d > NEAR and (_frame + i) % 4 != 0:                 # (far: a quarter as often)
			continue
		var step: float = q["acc"]
		q["acc"] = 0.0
		if not on_foot and city.car and d < 6.0 and _struck(q, node):   # (stage 5: met by his vehicle)
			continue
		if str(q["state"]) in ["down", "getup"]:
			_down_step(q, step)
			continue
		_think(q, i, step, me, on_foot, vel, d)
		_move(q, step)


## How many of the pool are out at this hour of the city's clock (0.25 at night … 1.0 at the busy hours).
func _busy() -> float:
	var m: float = city.fines.sim.minute if city.fines else 600.0
	var h := m / 60.0
	if h < 5.0 or h >= 23.0:
		return 0.2
	if h < 6.5:
		return lerpf(0.2, 0.7, (h - 5.0) / 1.5)
	if h < 10.0:
		return 1.0                                     # the morning: to work, to school, the tea stalls
	if h < 16.0:
		return 0.75
	if h < 21.0:
		return 1.0                                     # the evening: home, the shops at their busiest
	return lerpf(1.0, 0.2, (h - 21.0) / 2.0)


## The footpaths of the loaded tiles within reach.
func _gather(at: Vector3) -> void:
	_strips.clear()
	for k in city.streamer.loaded:
		var node: Node3D = city.streamer.loaded[k]
		var c := Vector2((k.x + 0.5) * city.streamer.tile, (k.y + 0.5) * city.streamer.tile)
		if c.distance_to(Vector2(at.x, at.z)) > SPAWN_MAX + city.streamer.tile:
			continue
		for wk in node.get_meta("walks", []):
			var p: PackedFloat32Array = wk[2]
			var n := p.size() / 3
			if n < 2 or float(wk[1]) < 1.2:
				continue
			var pts := PackedVector3Array()
			var cum := PackedFloat32Array()
			var run := 0.0
			for j in n:
				var v := Vector3(p[j * 3], p[j * 3 + 1], p[j * 3 + 2])
				if j > 0:
					run += v.distance_to(pts[j - 1])
				pts.append(v)
				cum.append(run)
			if run < 8.0:
				continue
			_strips.append({"p": pts, "c": cum, "hw": float(wk[1]) * 0.5, "road_right": (int(wk[0]) & 4) != 0})
	for q in people:                                   # (the strip numbers have changed: each keeps its own place)
		if q["state"] != "off" and q["state"] != "cross" and q.has("pts"):
			var best := -1
			for j in _strips.size():
				if _strips[j]["p"] == q["pts"]:
					best = j
					break
			if best < 0:
				q["state"] = "off"
				q["node"].visible = false
			else:
				q["strip"] = best


## Set one down on a footpath 35–85 m away, out of Karthik's sight where it can be.
## Can the camera see this spot (a person's chest there)? In its view, within VIEW_FAR, and nothing solid between.
func _seen(pos: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	var chest := pos + Vector3.UP * 1.2
	if cam.global_position.distance_to(chest) > VIEW_FAR or not cam.is_position_in_frustum(chest):
		return false
	var rq := PhysicsRayQueryParameters3D.create(cam.global_position, chest)
	if city.car:
		rq.exclude = [city.car.get_rid()]
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(rq)
	return hit.is_empty() or (hit["position"] as Vector3).distance_to(chest) < 1.0


## Set down on a footpath 35–85 m from him where the camera can't see it. Returns false if no such spot was found
## this time (tried again on a later tick: never put down in view as a fallback).
func _spawn(q: Dictionary, at: Vector3) -> bool:
	if _strips.is_empty():
		return false
	for attempt in 12:
		var j := _rng.randi() % _strips.size()
		var st: Dictionary = _strips[j]
		var total: float = st["c"][st["c"].size() - 1]
		var s := _rng.randf_range(0.0, total)
		var pos := _at(st, s)
		var d := pos.distance_to(at)
		if d < SPAWN_MIN or d > SPAWN_MAX:
			continue
		if _seen(pos):
			continue
		var side0 := _road_side(st)
		if city.streamer.solid_at(pos + _left(st, s, 1.0) * side0):
			continue                                     # (not set down inside a parked car, a tree, a stall)
		q["strip"] = j
		q["pts"] = st["p"]
		q["s"] = s
		q["dir"] = 1.0 if _rng.randf() < 0.5 else -1.0
		q["side"] = side0                                # (on the paving by the road, not the verge behind it)
		q["state"] = "walk"
		q["v"] = float(q["speed"])                       # (set down out of sight already walking)
		q["timer"] = 0.0
		q["with"] = -1
		var node: Node3D = q["node"]
		node.visible = true
		node.global_position = _at(st, s) + _left(st, s, 1.0) * float(q["side"])
		q["yaw"] = _heading(st, s, float(q["dir"]))
		node.rotation.y = q["yaw"]
		_anim(q, "Walk", float(q["speed"]) / STRIDE)
		pops["spawn"] += 1
		return true
	pops["held"] += 1
	return false


var _dbg_clear := "--walkclearlog" in OS.get_cmdline_user_args()
var _old_clear := "--oldwalkclear" in OS.get_cmdline_user_args()


func _think(q: Dictionary, i: int, dt: float, me: Node3D, on_foot: bool, vel: Vector3, d: float) -> void:
	var node: Node3D = q["node"]
	q["timer"] = float(q["timer"]) - dt
	if q.get("test_hold", false):                         # (testing, --strucktest: stood still, no dodging, so the
		return                                            #  car meets them; a hit still knocks them down as ever)
	# a vehicle coming along the footpath at them: off it, quickly. Only when its own line would reach them (within
	# about a body and a vehicle's half width of it) and soon: not one going by on the road beside the path (the user,
	# 2027-01-02: "I have this much gap but they start to run")
	if not on_foot and d < 9.0 and vel.length() > 3.0:
		var to_me := me.global_position - node.global_position
		var fwd := Vector3(vel.x, 0.0, vel.z).normalized()
		var ahead := -to_me.dot(fwd)                      # (how far along its way they stand)
		var off_line := absf(Vector3(to_me.x, 0.0, to_me.z).cross(fwd).y)   # (how far to its side)
		var hits := ahead > 0.0 and off_line < 1.6 and ahead / vel.length() < 2.0
		if _old_clear:                                    # (--oldwalkclear: any vehicle in a 30° cone, 9 m, as before)
			hits = vel.dot(-to_me) > 0.0 and absf(to_me.normalized().cross(vel.normalized()).y) < 0.5
		if hits and q["state"] != "clear":
			q["state"] = "clear"
			if _dbg_clear:
				print("WALKCLEAR off %.1f ahead %.1f v %.1f" % [off_line, ahead, vel.length()])
			q["timer"] = 1.6
			q["side"] = _road_side(_strips[q["strip"]]) * -1.0       # (off the paving, onto the verge behind)
			_anim(q, "Run", 1.2)
			return
	match str(q["state"]):
		"clear":
			if float(q["timer"]) <= 0.0:
				q["state"] = "walk"
				_anim(q, "Walk", float(q["speed"]) / STRIDE)
		"walk":
			q["next_pause"] = float(q["next_pause"]) - dt
			if q.has("side_home"):                      # (back from where they fell to their side of the path, walking)
				q["side"] = move_toward(float(q["side"]), float(q["side_home"]), dt * 0.5)
				if absf(float(q["side"]) - float(q["side_home"])) < 0.01:
					q.erase("side_home")
			if _avoid and (d >= NEAR or (_frame + i) % 3 == 0) and _make_way(q, i, node):   # (far ones: each time they're moved)
				return
			if on_foot and d < 3.0:                     # Karthik in the way: a step to the other side
				var fwd := Vector3(sin(float(q["yaw"])), 0, cos(float(q["yaw"])))
				var to_me := me.global_position - node.global_position
				if to_me.dot(fwd) > 0.0 and absf(to_me.dot(Vector3(fwd.z, 0, -fwd.x))) < 0.8:
					var rs := _road_side(_strips[q["strip"]])
					q["side"] = rs + (0.5 if rs < 0.0 else -0.5)    # (a step away from the road, letting him by)
			if float(q["next_pause"]) <= 0.0:
				q["state"] = "pause"
				q["timer"] = _rng.randf_range(2.0, 6.0)
				q["want"] = float(q["yaw"]) + _rng.randf_range(-1.4, 1.4)   # (a look about)
				if on_foot and d < 6.0:
					q["want"] = atan2(me.global_position.x - node.global_position.x, me.global_position.z - node.global_position.z)
				_anim(q, "Idle", _rng.randf_range(0.85, 1.1))
				return
			for j in people.size():                    # two who meet: now and then they stop and talk
				if j == i:
					continue
				var o: Dictionary = people[j]
				if o["state"] != "walk" or o["strip"] != q["strip"]:
					continue
				var on: Node3D = o["node"]
				if on.global_position.distance_to(node.global_position) < 1.6 and _rng.randf() < 0.02:
					var secs := _rng.randf_range(6.0, 14.0)
					for pair in [[q, on.global_position, j], [o, node.global_position, i]]:
						var pq: Dictionary = pair[0]
						var other: Vector3 = pair[1]
						var pn: Node3D = pq["node"]
						pq["state"] = "talk"
						pq["timer"] = secs
						pq["with"] = pair[2]
						pq["want"] = atan2(other.x - pn.global_position.x, other.z - pn.global_position.z)
					_anim(q, "Talk", 1.0)
					_anim(o, "Idle", 0.9)
					return
		"kerb":                                          # at the kerb: a look each way, go when it's clear
			var cr: Dictionary = q["cross"]
			cr["looks"] = float(cr["looks"]) + dt
			var over: Vector3 = cr["to"] - cr["from"]
			var face := atan2(over.x, over.z)
			q["want"] = face + sin(float(cr["looks"]) * 1.6) * 0.9   # (left, right, left)
			if not cr.has("sig"):                         # a signal at this junction: the green man (their road red)
				cr["sig"] = _signal_for(cr["from"], cr["to"])
				if not (cr["sig"] as Array).is_empty():
					q["timer"] = maxf(float(q["timer"]), 95.0)   # (a whole cycle, if need be: people wait for it)
					sig_waits += 1
			var go_ok := false
			if (cr["sig"] as Array).is_empty():
				go_ok = _clear_to_cross(cr["from"], cr["to"], me, on_foot)
			else:
				var red: bool = city.streamer.signal_state(float(cr["sig"][2])) == 2
				go_ok = red and _clear_to_cross((cr["from"] + cr["to"]) * 0.5, (cr["from"] + cr["to"]) * 0.5, me, on_foot, 9.0)
				if not red:
					q["want"] = face + sin(float(cr["looks"]) * 0.5) * 0.35   # (watching the signal, the road)
			if float(cr["looks"]) > 1.8 and go_ok:
				if not (cr["sig"] as Array).is_empty():
					sig_cross += 1
				q["state"] = "cross"
				q["want"] = face
				_anim(q, "Walk", float(q["speed"]) * 1.15 / STRIDE)
			elif float(q["timer"]) <= 0.0:                # nothing but traffic: back the way they came
				gave_up += 1
				q["state"] = "pause"
				q["timer"] = 1.0
				q["dir"] = -float(q["dir"])
				q["want"] = float(q["yaw"]) + PI
		"cross":
			var cr2: Dictionary = q["cross"]
			var to: Vector3 = cr2["to"]
			var dd := Vector2(to.x - node.global_position.x, to.z - node.global_position.z)
			if dd.length() < 0.4:                         # over: on along the far footpath (found again by its points:
				var j := -1                               #  the strips are gathered afresh every 2 s)
				for k in _strips.size():
					if _strips[k]["p"] == cr2["pts"]:
						j = k
						break
				if j < 0:
					q["state"] = "off"
					node.visible = false
					return
				crossed += 1
				q.erase("hurry")
				q.erase("hurry_k")
				q["strip"] = j
				q["pts"] = cr2["pts"]
				q["s"] = cr2["s"]
				q["dir"] = cr2["dir"]
				q["side"] = _road_side(_strips[j])
				q["state"] = "walk"
				_anim(q, "Walk", float(q["speed"]) / STRIDE)
		"pause":
			if float(q["timer"]) <= 0.0:
				q["state"] = "walk"
				q["next_pause"] = _rng.randf_range(15.0, 50.0)
				_anim(q, "Walk", float(q["speed"]) / STRIDE)
		"talk":
			if int(q["timer"] * 0.5) != int((q["timer"] + dt) * 0.5) and q["with"] >= 0:   # (by turns)
				_anim(q, "Talk" if q["anim"] != "Talk" else "Idle", 1.0)
			if float(q["timer"]) <= 0.0:
				q["state"] = "walk"
				q["with"] = -1
				q["next_pause"] = _rng.randf_range(20.0, 60.0)
				_anim(q, "Walk", float(q["speed"]) / STRIDE)


## How fast they're going now (m/s), eased toward what they mean to do: picking up to their pace over a second or
## so, slowing to a stop over a step or two (a sudden run off the footpath quicker); the walk's clip played at
## the pace they're actually going, so a step covers the ground it should, starting and stopping too.
## His horn (or him stopped behind them for a few seconds): anyone crossing in front of his car hurries over, a run,
## and round nothing on the way (they don't stand in the road waiting for a gap by a parked car).
var _honk_seen := -1
var _car_held := 0.0


func _hurry_check(dt: float, vel: Vector3) -> void:
	var car: Node3D = city.car
	_car_held = _car_held + dt if vel.length() < 1.0 else 0.0
	var hk := int(car.get("last_honk_ms")) if car.get("last_honk_ms") != null else -1
	var honked := hk > 0 and hk != _honk_seen
	_honk_seen = hk
	if not honked and _car_held < 3.0:
		return
	var f: Vector3 = car.call("forward") if car.has_method("forward") else -car.global_basis.z
	for q in people:
		if q["state"] != "cross" or q.get("hurry", false) or q.has("hurry_in"):
			continue
		var rel: Vector3 = (q["node"] as Node3D).global_position - car.global_position
		if rel.dot(f) > -2.0 and rel.length() < 30.0:
			# not all at once and not all the same (the user 2026-12-21: make the people's moving real): a moment to
			# hear it, then a jog, or for some just a brisk walk (_move picks it up)
			q["hurry_in"] = _rng.randf_range(0.3, 0.9)
			q["hurry_k"] = _rng.randf_range(1.7, 2.6)


func _pace(q: Dictionary, dt: float, want: float) -> float:
	var v := float(q.get("v", 0.0))
	var rate := (2.4 if q.get("hurry", false) else 1.3) if want > v else 2.0   # (m/s²: away gently, a stop over ~0.6
	                                                     #  s; hurried by a horn, a quicker push off)
	if q["state"] == "clear":
		rate = 5.0
	v = move_toward(v, want, rate * dt)
	q["v"] = v
	var g := str(q.get("gait", ""))
	if g == "Walk":
		(q["ap"] as AnimationPlayer).speed_scale = maxf(v, 0.2) / STRIDE
	elif g == "Run":
		(q["ap"] as AnimationPlayer).speed_scale = 1.2 * maxf(v, 0.5) / maxf(float(q["speed"]) * 2.6, 0.5)
	var sd := NpcLoco.stride(q["node"], str(q.get("anim", "")))   # (the foot-path clips: a cycle covers exactly
	if sd > 0.0 and g != "":                                     #  this much of the ground on their legs)
		(q["ap"] as AnimationPlayer).speed_scale = maxf(v, 0.2) / sd
	if q.has("pending") and v <= 0.25 and not NpcLoco.stop_ok(q["node"], q["ap"]) and float(q.get("stop_wait", 0.0)) < 0.6:
		q["stop_wait"] = float(q.get("stop_wait", 0.0)) + dt   # (a step more, to stop with the feet together)
	elif q.has("pending") and v <= 0.25:                 # (stopped: now the standing clip)
		q.erase("stop_wait")
		var pd: Array = q["pending"]
		q.erase("pending")
		q["gait"] = ""
		_play(q, str(pd[0]), float(pd[1]))
	return v


func _move(q: Dictionary, dt: float) -> void:
	var node: Node3D = q["node"]
	if q["strip"] < 0 or q["strip"] >= _strips.size():
		return
	if q["state"] == "cross" and q.has("hurry_in"):      # (heard the horn: on as they were a moment, then quicker)
		q["hurry_in"] = float(q["hurry_in"]) - dt
		if float(q["hurry_in"]) <= 0.0:
			q.erase("hurry_in")
			q["hurry"] = true
			var jog := float(q.get("hurry_k", 2.6)) >= 2.1
			_anim(q, "Run" if jog else "Walk", 1.2 if jog else float(q["speed"]) / STRIDE)
	if q["state"] == "cross":                            # straight over the road
		var cr: Dictionary = q["cross"]
		var to: Vector3 = cr["to"]
		var way := Vector3(to.x - node.global_position.x, 0.0, to.z - node.global_position.z)
		if way.length() > 0.5:                           # (round a vehicle parked at the kerb, never through it)
			var go := PedSteer.steer(get_world_3d().direct_space_state, node.global_position, way.normalized(),
				city.streamer.parked_body, minf(PedSteer.LOOK, way.length()))
			if go == Vector3.ZERO and q.get("hurry", false):
				go = way.normalized()                    # (hurried: straight on over)
			if go == Vector3.ZERO:
				_pace(q, dt, 0.0)
				return                                   # (in the way, for now: wait)
			var v := _pace(q, dt, float(q["speed"]) * (float(q.get("hurry_k", 2.6)) if q.get("hurry", false) else 1.15))
			node.global_position += go * minf(v * dt, way.length())
			q["want"] = atan2(go.x, go.z)
		else:
			node.global_position = node.global_position.move_toward(to, _pace(q, dt, float(q["speed"]) * 1.15) * dt)
		var y: float = city.streamer.ground_near(node.global_position.x, node.global_position.y, node.global_position.z, 1.0, 1.2)
		if not is_nan(y):
			node.global_position.y = y
		_turn(q, dt, true)
		return
	var st: Dictionary = _strips[q["strip"]]
	var total: float = st["c"][st["c"].size() - 1]
	var going: bool = q["state"] == "walk" or q["state"] == "clear"
	var spd: float = _pace(q, dt, float(q["speed"]) * (2.6 if q["state"] == "clear" else 1.0) if going else 0.0)
	var moving: bool = spd > 0.01
	if moving:
		q["s"] = float(q["s"]) + spd * dt * float(q["dir"])
		if not going:                                   # (slowing to a stop: at the path's end, they stop there)
			q["s"] = clampf(float(q["s"]), 0.0, total)
		elif float(q["s"]) < 0.0 or float(q["s"]) > total:
			_on_end(q, st, total)
			st = _strips[q["strip"]]
		if going:
			q["want"] = _heading(st, float(q["s"]), float(q["dir"]))
	var target: Vector3 = _at(st, clampf(float(q["s"]), 0.0, st["c"][st["c"].size() - 1])) \
		+ _left(st, float(q["s"]), 1.0) * float(q["side"])
	var g: float = city.streamer.ground_near(target.x, target.y, target.z, 1.0, 1.2) if _avoid else NAN
	if not is_nan(g):                                    # (on the street as the game built it: the map's footpath
		target.y = g                                     #  line can lie a little under it or over it)
	if moving:
		var cur := node.global_position
		var nxt := cur.move_toward(target, maxf(float(q["speed"]) * 3.0, 3.0) * dt)   # (the side step eased)
		var step := Vector3(nxt.x - cur.x, 0.0, nxt.z - cur.z)
		if _avoid and step.length() > 0.001 and PedSteer.blocked(get_world_3d().direct_space_state, cur, step.normalized(),
				step.length() + 0.25, city.streamer.parked_body) != Vector3.INF:
			# (the step itself would go into something: a parked car, a wall's corner, a bench. The look ahead only
			#  sees along their way; easing to their side of the path, stepping back from the traffic or back after
			#  going round crossed into things unseen: the pedestrian check found people walking through them.
			#  The side they were last clear at again, and stand this step; _make_way finds the way round or back.)
			q["side"] = float(q.get("side_ok", q["side"]))
			nxt = cur
			q["s"] = float(q["s"]) - spd * dt * float(q["dir"])
		else:
			q["side_ok"] = q["side"]
		node.global_position = nxt
	elif absf(node.global_position.y - target.y) > 0.02:
		node.global_position.y = target.y
	_turn(q, dt, moving)


## Turning to face where they mean to: walking, as they go (3.2 rad/s, never a snap); standing, a big turn (more than
## ~30°) is stepped round (StepTurn: the feet step to the new way instead of the body spinning over still feet), and the
## clip they had comes back when they face it.
func _turn(q: Dictionary, dt: float, moving: bool) -> void:
	var node: Node3D = q["node"]
	var ap: AnimationPlayer = q["ap"]
	var off := absf(angle_difference(float(q["yaw"]), float(q["want"])))
	var step := NpcLoco.clip(node, "StepTurn")
	if not moving and off > 0.5 and step.begins_with("npc/") and ap.has_animation(step):
		if str(q["anim"]) != step:
			q["turn_from"] = q["anim"]
			ap.play(step, 0.2)
			q["anim"] = step
		ap.speed_scale = 1.1
		q["yaw"] = rotate_toward(float(q["yaw"]), float(q["want"]), dt * 2.4)
	else:
		if str(q["anim"]) == step and q.has("turn_from"):  # (round: what they were doing, again)
			var back := str(q["turn_from"])
			q.erase("turn_from")
			if back != "" and ap.has_animation(back):
				ap.play(back, 0.25)
				ap.speed_scale = 1.0
			q["anim"] = back
		q["yaw"] = rotate_toward(float(q["yaw"]), float(q["want"]), dt * 3.2)   # (turning, never a snap)
	node.rotation.y = q["yaw"]


## (world physics stage 5) A person his vehicle runs into. Slower than a walk: pushed out of its way, and cross with
## him (crowd/Argue). Faster: knocked down along its way (thrown and sliding to a stop: v² / (2·0.8·g) + 0.3 m, up
## to 9 m), on the ground a few seconds (longer the harder), then up (crowd/GetUp) and on, limping no worse;
## nobody is killed in this game. The vehicle gives up the momentum it gave them (a person ~70 kg), jolts, and a
## hard hit dents its front. People round come to look (citizens.gd gather); it's rash driving (fines.gd RASH, a
## collision reported), and it shakes him (stress). Someone already down is moved clear of the wheels, not hit again.
## Approximation: the vehicle's footprint is a box by its kind; the person a point at their feet.
const STRUCK_MASS := 70.0


func _struck(q: Dictionary, node: Node3D) -> bool:
	var car = city.car
	if car == null or not car.has_method("forward"):
		return false
	var f: Vector3 = car.forward()
	f = Vector3(f.x, 0, f.z).normalized()
	var r := f.cross(Vector3.UP)
	var rel: Vector3 = node.global_position - car.global_position
	var along: float = rel.dot(f)
	var side: float = rel.dot(r)
	var hw: float = 0.42 if car.two_wheeler else (1.3 if car.mass > 4000.0 else 0.95)
	var hl: float = 1.05 if car.two_wheeler else (5.2 if car.mass > 4000.0 else 2.25)
	if absf(along) > hl + 0.3 or absf(side) > hw + 0.3 or absf(rel.y) > 2.0:
		return false
	var away: Vector3 = r * (1.0 if side >= 0.0 else -1.0)
	if str(q["state"]) in ["down", "getup"]:              # (lying there: drawn clear of the wheels)
		node.global_position += away * (hw + 0.35 - absf(side))
		return true
	var hv: Vector3 = Vector3(car.linear_velocity.x, 0, car.linear_velocity.z)
	var v: float = hv.length()
	q["side_home"] = q.get("side_home", q["side"])
	if v < 1.6:                                           # (a nudge: out of the way, cross)
		node.global_position += away * (hw + 0.35 - absf(side))
		q["state"] = "pause"
		q["timer"] = 2.5
		q["v"] = 0.0
		q["yaw"] = atan2(-away.x, -away.z)
		node.rotation.y = q["yaw"]
		q["want"] = q["yaw"]
		_play(q, "crowd/Argue", 1.0)
		print("WALKER nudged aside at %.0f km/h: moved %.1f m, cross with him" % [v * 3.6, hw + 0.35 - absf(side)])
		return true
	var dir := hv / v
	var fly := clampf(v * v / (2.0 * 9.81 * 0.8) + 0.3, 0.6, 9.0)   # (thrown, then sliding to a stop on the road,
	                                                                   #  μ ≈ 0.8: ~4.7 m at 30 km/h, as a pedestrian
	                                                                   #  throw goes. It was v x 0.25: 2 m at 30)
	var to: Vector3 = node.global_position + dir * fly + away * maxf(hw + 0.4 - absf(side), 0.0)
	var y: float = city.streamer.ground_near(to.x, node.global_position.y, to.z, 1.0, 1.5)
	node.global_position = Vector3(to.x, y if not is_nan(y) else node.global_position.y, to.z)
	q["yaw"] = atan2(-dir.x, -dir.z)                       # (facing back at it: they go over backwards)
	node.rotation.y = q["yaw"]
	q["want"] = q["yaw"]
	q["state"] = "down"
	q["timer"] = clampf(3.5 + v * 0.35, 4.0, 10.0)
	q["v"] = 0.0
	q["gait"] = ""
	_once(q, "crowd/KnockDown" if absf(side) < hw * 0.6 else "crowd/FallSide")
	car.linear_velocity -= dir * v * STRUCK_MASS / (float(car.mass) + STRUCK_MASS)
	car.jolt = maxf(float(car.jolt), 25.0 + v * 3.0)
	if v > 8.0 and car.get("damage") is Dictionary:
		car.damage["front"] = minf(1.0, float(car.damage["front"]) + 0.04)
		if car.has_method("_apply_damage"):
			car._apply_damage()
	if city.get("citizens") and city.citizens.has_method("gather"):
		city.citizens.gather(node.global_position)
	if city.fines:
		city.fines.challan("Rash driving: a pedestrian knocked down", city.fines.RASH)
	if city.life:
		city.life.add_stress(18.0)
	if city.get("hud"):
		city.hud.warn("You hit someone! They're getting up. People are shouting.", 4.0)
	print("WALKER struck at %.0f km/h: knocked %.1f m, down %.0f s; the vehicle %.0f → %.0f km/h" % [v * 3.6, fly, float(q["timer"]), v * 3.6, Vector3(car.linear_velocity.x, 0, car.linear_velocity.z).length() * 3.6])
	return true


## Down, then up again (the fall's clip, the floor, the getting up), then on their way.
func _down_step(q: Dictionary, dt: float) -> void:
	q["timer"] = float(q["timer"]) - dt
	if float(q["timer"]) > 0.0:
		if str(q["state"]) == "down" and not (q["ap"] as AnimationPlayer).is_playing():
			_once(q, "crowd/DownIdle")
		return
	if str(q["state"]) == "down":
		q["state"] = "getup"
		var ap: AnimationPlayer = q["ap"]
		_once(q, "crowd/GetUp")
		q["timer"] = ap.get_animation("crowd/GetUp").length if ap.has_animation("crowd/GetUp") else 1.5
		return
	q["state"] = "pause"                                  # (up: a moment, then on)
	q["timer"] = 2.0
	_play(q, "Idle", 1.0)
	print("WALKER up again")


func _once(q: Dictionary, name: String) -> void:
	var ap: AnimationPlayer = q["ap"]
	if not ap.has_animation(name):
		CrowdClipsW.add(q["node"], str((q["node"] as Node).get_meta("sex", "m")))
	if not ap.has_animation(name):
		return
	var a := ap.get_animation(name)
	a.loop_mode = Animation.LOOP_LINEAR if name == "crowd/DownIdle" else Animation.LOOP_NONE
	ap.speed_scale = 1.0
	ap.play(name, 0.15)
	ap.seek(0.0, true)
	q["anim"] = name


## A crash in the street (city_traffic.gd): those near stop and look (a bad one, those nearest step back from it).
func look_at_crash(at: Vector3, sev: float) -> void:
	for q in people:
		if q["state"] == "off" or not (q["node"] as Node3D).visible:
			continue
		var node: Node3D = q["node"]
		var d := node.global_position.distance_to(at)
		if d > 10.0 + 20.0 * sev:
			continue
		if q["state"] == "cross":                          # (crossing: on over, quicker)
			continue
		q["state"] = "pause"
		q["timer"] = _rng.randf_range(3.0, 6.0) + sev * 6.0
		q["want"] = atan2(at.x - node.global_position.x, at.z - node.global_position.z)
		if d < 6.0 and sev > 0.4:                          # (too near: a step back, off toward the buildings)
			q["side"] = -signf(_road_side(_strips[q["strip"]])) * 0.6
		_anim(q, "Idle", 1.0)


## What's in the way along the footpath (ped_steer.gd): a parked vehicle (or a car up on the footpath) ahead, a
## step round it on its clear side, back on the paving after; no room round it, they turn back. Someone coming
## the other way close ahead: passed on the left (they keep left here); someone stood in the way, a moment's wait.
## True if they stopped.
func _make_way(q: Dictionary, i: int, node: Node3D) -> bool:
	var st: Dictionary = _strips[q["strip"]]
	var hw: float = st["hw"]
	var fwd := Vector3(sin(float(q["yaw"])), 0.0, cos(float(q["yaw"])))
	var space := get_world_3d().direct_space_state
	var pb = city.streamer.parked_body
	var at := node.global_position
	var lft := _left(st, float(q["s"]), 1.0)              # (the strip's left: what "side" is measured along)
	q["in_t"] = float(q.get("in_t", randf() * 0.5)) - 0.1
	if q["in_t"] <= 0.0 and city.streamer.solid_at(at):   # (in one: a car parked onto them) out to the side that's clear
		for side in [float(q["side"]) + 1.3, float(q["side"]) - 1.3, float(q["side"]) + 2.4, float(q["side"]) - 2.4]:
			if absf(side) <= hw + 1.0 and not city.streamer.solid_at(at + lft * (side - float(q["side"]))):
				q["side"] = side
				q["round_t"] = 4.0
				return false
	if q["in_t"] <= 0.0:
		q["in_t"] = 0.5
	var hit := PedSteer.blocked(space, at, fwd, PedSteer.LOOK, pb)
	if hit != Vector3.INF:
		var lat := (hit - at).dot(lft)
		var away := -signf(lat) if absf(lat) > 0.05 else float(q["dir"])   # (dead ahead: to their left)
		for side in [float(q["side"]) + away * 1.2, float(q["side"]) - away * 1.2]:
			if absf(side) > hw + 0.7:
				continue
			var p2: Vector3 = at + lft * (float(side) - float(q["side"]))
			if PedSteer.blocked(space, p2, fwd, PedSteer.LOOK, pb) == Vector3.INF \
					and PedSteer.blocked(space, at, (p2 - at).normalized(), (p2 - at).length() + 0.3, pb, true) == Vector3.INF:
				q["side"] = side
				q["round_t"] = 4.0                     # (back on the paving once they're by it)
				return false
		q["dir"] = -float(q["dir"])                     # (no way round: back the way they came)
		q["want"] = _heading(st, float(q["s"]), float(q["dir"]))
		return false
	if city.traffic and q.get("round_t", 0.0) <= 0.0:      # the traffic close by the kerb, coming: a step back off it
		for v in city.traffic.vehicles:
			var vp: Vector3 = v["pos"]
			var tv := Vector3(at.x - vp.x, 0.0, at.z - vp.z)
			if tv.length() > 7.0 or float(v["speed"]) < 2.0:
				continue
			var vf: Vector3 = v["fwd"]                    # (the way it's going: _place's flat heading)
			if tv.dot(vf) > 0.0 and absf(tv.dot(Vector3(vf.z, 0.0, -vf.x))) < 2.6:
				var rs := _road_side(st)
				q["side"] = clampf(-signf(rs) * 0.4, -hw, hw)   # (to the building side of the footpath)
				q["round_t"] = 2.5
				break
	if q.get("round_t", 0.0) > 0.0:
		q["round_t"] = float(q["round_t"]) - 0.1
		if float(q["round_t"]) <= 0.0:
			q["side"] = _road_side(st)
	for j in people.size():                                # people: round them, on the left; stood in the way, wait
		if j == i:
			continue
		var o: Dictionary = people[j]
		if o["state"] == "off" or not (o["node"] as Node3D).visible:
			continue
		var to: Vector3 = (o["node"] as Node3D).global_position - at
		to.y = 0.0
		var dd := to.length()
		if dd > 2.2 or dd < 0.01 or to.dot(fwd) <= 0.0:
			continue
		var lat2 := to.dot(Vector3(fwd.z, 0.0, -fwd.x))
		if absf(lat2) > 0.55:
			continue
		if o["state"] == "walk" and o["dir"] != q["dir"] and o["strip"] == q["strip"]:
			q["side"] = clampf(float(q["side"]) + float(q["dir"]) * 0.55, -hw - 0.3, hw + 0.3)   # (keep left)
			q["round_t"] = 3.0
		elif dd < 1.0:
			q["state"] = "pause"                            # (stood in the way: a moment, then on)
			q["timer"] = _rng.randf_range(0.8, 1.8)
			_anim(q, "Idle", 1.0)
			return true
	return false


## At a footpath's end: on along one that starts (or ends) within 3 m of here, or back the way they came.
func _on_end(q: Dictionary, st: Dictionary, total: float) -> void:
	var at_end: bool = float(q["s"]) > total
	var here: Vector3 = st["p"][st["p"].size() - 1] if at_end else st["p"][0]
	var opts: Array = []
	var across: Array = []                               # footpaths across the road from here
	for j in _strips.size():
		if j == q["strip"]:
			continue
		var o: Dictionary = _strips[j]
		for e in [[0, 0.0, 1.0], [o["p"].size() - 1, float(o["c"][o["c"].size() - 1]), -1.0]]:
			var dd := (o["p"][e[0]] as Vector3).distance_to(here)
			if dd > 6.0 and dd < 22.0 and absf((o["p"][e[0]] as Vector3).y - here.y) < 1.0:
				across.append([j, e[1], e[2], o["p"][e[0]]])
		if (o["p"][0] as Vector3).distance_to(here) < 3.0:
			opts.append([j, 0.0, 1.0])
		elif (o["p"][o["p"].size() - 1] as Vector3).distance_to(here) < 3.0:
			opts.append([j, float(o["c"][o["c"].size() - 1]), -1.0])
	var p_cross := 1.0 if "--crosstest" in OS.get_cmdline_user_args() else (0.55 if opts.is_empty() else 0.3)
	if not across.is_empty() and _rng.randf() < p_cross:
		var c: Array = across[_rng.randi() % across.size()]
		q["s"] = clampf(float(q["s"]), 0.0, total)
		q["state"] = "kerb"
		q["timer"] = 20.0
		q["cross"] = {"from": _at(st, float(q["s"])), "to": c[3], "pts": _strips[c[0]]["p"], "s": c[1], "dir": c[2], "looks": 0.0}
		var d: Vector3 = c[3] - _at(st, float(q["s"]))
		q["want"] = atan2(d.x, d.z)
		_anim(q, "Idle", 1.0)
		return
	if opts.is_empty():
		q["dir"] = -float(q["dir"])
		q["s"] = clampf(float(q["s"]), 0.0, total)
		q["state"] = "pause"
		q["timer"] = _rng.randf_range(0.8, 2.0)
		q["want"] = float(q["yaw"]) + PI
		_anim(q, "Idle", 1.0)
		return
	var pick: Array = opts[_rng.randi() % opts.size()]
	q["strip"] = pick[0]
	q["pts"] = _strips[pick[0]]["p"]
	q["s"] = pick[1]
	q["dir"] = pick[2]
	q["side"] = _road_side(_strips[pick[0]])


## Nothing coming: no vehicle within 28 m of the crossing that's moving (city_traffic.gd's, and his car when he
## drives it); a car standing still lets them by.
func _clear_to_cross(a: Vector3, b: Vector3, me: Node3D, on_foot: bool, r := 28.0) -> bool:
	var mid := (a + b) * 0.5
	if city.get("traffic") and city.traffic:
		for v in city.traffic.vehicles:
			var p: Vector3 = v["pos"]
			if p.distance_to(mid) < r and float(v.get("speed", 0.0)) > 1.0:
				return false
	if not on_foot and city.car and city.car.global_position.distance_to(mid) < r and absf(city.car.speed) > 1.0:
		return false
	return true


## The signal that holds the traffic on the road they're crossing (a head within 30 m of the crossing, facing along
## that road: across their way), or [] (no signal here: they go by the gaps in the traffic). [position, yaw, phase]
func _signal_for(a: Vector3, b: Vector3) -> Array:
	if not (city.get("traffic") and city.traffic):
		return []
	var mid := (a + b) * 0.5
	var over := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	var best: Array = []
	var bd := 30.0
	for sg in city.traffic.signals:
		var sp: Vector3 = sg[0]
		var dd := Vector2(sp.x - mid.x, sp.z - mid.z).length()
		if dd >= bd:
			continue
		var f := Vector3(sin(float(sg[1])), 0.0, cos(float(sg[1])))
		if absf(f.dot(over)) < 0.5:                      # (facing along the road they cross)
			bd = dd
			best = sg
	return best


func _anim(q: Dictionary, name: String, speed: float) -> void:
	if name == "Walk" or name == "Run":
		q["gait"] = name
		q.erase("pending")
	elif float(q.get("v", 0.0)) > 0.25:                  # (still slowing: the walk on until they've stopped, then this)
		q["pending"] = [name, speed]
		return
	else:
		q["gait"] = ""
	_play(q, name, speed)


func _play(q: Dictionary, name: String, speed: float) -> void:
	var ap: AnimationPlayer = q["ap"]
	var habit: String = (q["node"] as Node).get_meta("habit", "")   # (on the phone, or with a bag: their own clips)
	if habit == "phone" and name in ["Walk", "Idle"]:
		name = "crowd/WalkPhone" if name == "Walk" else "crowd/Phone"
	elif habit == "bag" and name == "Walk":
		name = "crowd/WalkCarry"
	name = NpcLoco.clip(q["node"], name)                # (the foot-path walk on their own legs, phone and bag too:
	                                                    #  npc_loco.gd)
	if not ap.has_animation(name):
		name = "Idle" if ap.has_animation("Idle") else ap.get_animation_list()[0]
	if q["anim"] != name:
		ap.play(name, 0.35)                                # (a blend: no snap from one to the next)
		ap.seek(_rng.randf_range(0.0, ap.get_animation(name).length), false)
		q["anim"] = name
	ap.speed_scale = speed


## Where along the footpath's width to walk (left of its line positive): the half nearer the road, with a little
## of one's own.
func _road_side(st: Dictionary) -> float:
	var hw: float = st["hw"]
	var toward := -1.0 if bool(st.get("road_right", false)) else 1.0
	return toward * clampf(hw * 0.5, 0.3, 1.2) + _rng.randf_range(-0.15, 0.15) * hw


func _at(st: Dictionary, s: float) -> Vector3:
	var c: PackedFloat32Array = st["c"]
	var p: PackedVector3Array = st["p"]
	s = clampf(s, 0.0, c[c.size() - 1])
	var lo := 0
	var hi := c.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if c[mid] <= s:
			lo = mid
		else:
			hi = mid
	var seg := maxf(c[hi] - c[lo], 0.001)
	return p[lo].lerp(p[hi], (s - c[lo]) / seg)


func _dir_at(st: Dictionary, s: float) -> Vector3:
	var a := _at(st, s - 0.6)
	var b := _at(st, s + 0.6)
	var d := Vector3(b.x - a.x, 0, b.z - a.z)
	return d.normalized() if d.length() > 0.001 else Vector3.FORWARD


func _heading(st: Dictionary, s: float, dir: float) -> float:
	var d := _dir_at(st, s) * dir
	return atan2(d.x, d.z)                                 # (the model faces +Z)


func _left(st: Dictionary, s: float, dir: float) -> Vector3:
	var d := _dir_at(st, s) * dir
	return Vector3(d.z, 0, -d.x)


## (testing) --strucktest: his car driven at someone walking (25 km/h: knocked down, up again), then crept into
## another (4 km/h: pushed aside). WALKER lines; pictures in user://struck/.
func _struck_test() -> void:
	var tree := get_tree()
	await tree.create_timer(14.0).timeout
	if city.walker != null:                              # (he must be driving: people only check for his vehicle
		var wp: Vector3 = city.walker.global_position    #  then, `not on_foot`; on foot the car met nobody, ever)
		city.car.linear_velocity = Vector3.ZERO
		city.car.global_position = wp + Vector3(1.6, 0.8, 0.0)
		for i in 30:
			await tree.physics_frame
		city.toggle_on_foot()
		await tree.create_timer(1.0).timeout
		print("WALKER test: he's in the car (on foot: %s)" % str(city.walker != null))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://struck"))
	var cam := Camera3D.new()
	add_child(cam)
	for run in [[7.0, "fast"], [1.1, "slow"]]:
		var pick := {}
		var best := INF
		for q in people:
			if str(q["state"]) == "walk" and (q["node"] as Node3D).visible:
				var dd := (q["node"] as Node3D).global_position.distance_to(city.car.global_position)
				if dd < best:
					best = dd
					pick = q
		if pick.is_empty():
			print("WALKER test: nobody walking")
			break
		var node: Node3D = pick["node"]
		var car = city.car
		# (the person stood on the road in the car's own lane, ahead of it: driven at from across their footpath, the
		#  car was stopped by the kerb or a parked or passing vehicle first and never met them)
		var cf: Vector3 = car.forward()
		cf = Vector3(cf.x, 0, cf.z).normalized()
		var from: Vector3 = car.global_position
		var p: Vector3 = from + cf * (9.0 if run[1] == "fast" else 3.0)
		var gy: float = city.streamer.ground_near(p.x, from.y, p.z, 1.0, 2.0)
		p.y = gy if not is_nan(gy) else from.y - 0.5
		node.global_position = p
		pick["yaw"] = atan2(cf.z, -cf.x)                   # (side on to the car, as if crossing)
		node.rotation.y = pick["yaw"]
		var hd := Vector3(sin(float(pick["yaw"])), 0, cos(float(pick["yaw"])))
		var to_p := cf
		pick["state"] = "pause"                            # (held where they are for the test, not hopping clear)
		pick["test_hold"] = true
		pick["timer"] = 6.0
		car.linear_velocity = to_p * float(run[0])
		car.autopilot = true
		car.in_throttle = 0.25 if run[1] == "fast" else 0.05
		car.in_brake = 0.0
		car.in_steer = 0.0
		cam.global_position = p + hd * 7.0 + Vector3.UP * 2.5
		cam.look_at(p + Vector3.UP * 0.8)
		cam.make_current()
		print("WALKER test %s: the car %.0f m off at %.0f km/h" % [run[1], from.distance_to(p), float(run[0]) * 3.6])
		var tt := 0.0                                      # (kept on the car's actual line until it's about on them:
		while tt < 4.0 and str(pick["state"]) == "pause":  #  the car drifts on the road's camber or a kerb, and passed
			await tree.physics_frame                       #  a metre or three wide of where it was pointed)
			tt += 1.0 / Engine.physics_ticks_per_second
			var cv: Vector3 = Vector3(car.linear_velocity.x, 0, car.linear_velocity.z)
			if cv.length() < 0.5:
				continue
			var vd := cv.normalized()
			var rel: Vector3 = node.global_position - car.global_position
			var ahead: float = rel.dot(vd)
			if ahead < 3.5:
				break
			var at: Vector3 = car.global_position + vd * ahead
			var gy2: float = city.streamer.ground_near(at.x, node.global_position.y, at.z, 1.0, 2.0)
			node.global_position = Vector3(at.x, gy2 if not is_nan(gy2) else node.global_position.y, at.z)
		for k in 24:
			await tree.create_timer(0.5).timeout
			if k == 3 or k == 8 or k == 20:
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://struck/%s_%02d.jpg" % [run[1], k]), 0.85)
			if k == 6:
				car.in_throttle = 0.0
				car.in_brake = 1.0
		print("WALKER test %s: their state now %s, %.1f m from where they were (the car now %.0f km/h)" % [run[1], str(pick["state"]), node.global_position.distance_to(p), Vector3(car.linear_velocity.x, 0, car.linear_velocity.z).length() * 3.6])
		car.autopilot = false
		pick.erase("test_hold")
	print("WALKER test done")
	tree.quit()
