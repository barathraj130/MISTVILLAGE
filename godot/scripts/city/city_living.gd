extends Node
## The street's standing people brought to life near Karthik on foot. city_streamer.gd's street life puts people on
## the footpaths as still figures (MultiMesh instances tagged "people"), cheap for the distance but statues close
## to. Within ~40 m of him each standing figure is swapped for one of the crowd people (crowd_m1–6, crowd_w1–6:
## a man for a man, a woman for a woman), on the same spot, facing the same way, alive:
##   idle    breathing and shifting their weight (their Idle, each at its own pace and point), now and then a slow
##           look to one side and back
##   phone   a quarter of them on the phone, the phone to the ear or looked at in the hand (crowd_clips.gd)
##   talk    two standing within a couple of metres of each other turn to each other and talk by turns
## Figures caught mid-stride (the walking ones) are only hidden near him (city_walkers.gd walks people there); the
## traffic police and the riders on parked bikes stay as they are. Past ~55 m the figure is put back. Swaps are made
## out of his view where possible (or far enough not to notice). On foot or in a vehicle alike (the user, 2026-12-20:
## "every one should have their own work and they should move without karthik"): round him, or round what he drives,
## everyone near is alive, each at a job of their own, the same at that spot each visit: waiting, hands behind, a hand
## on the hip, arms folded, on the phone, talking in twos and threes; a few sweeping the front (a step on now and
## then); about a third strolling a few metres along the footpath and back. Those in a moving vehicle's way stay
## figures (city_bystanders.gd jumps them clear, and skips the ones a living person stands in for). Indoors, everyone
## is put back.
## How many at once follows the graphics preset (graphics.gd "living": Low 12, Medium 20, High 28).

const Prof := preload("res://scripts/drive/prof.gd")
const Graphics := preload("res://scripts/graphics.gd")
const CrowdClips := preload("res://scripts/city/crowd_clips.gd")
const HeadLook := preload("res://scripts/story/head_look.gd")
const Living := preload("res://scripts/city/sf_living.gd")
# a conversation's mood: what the talker does by turns with Talk, and how the other takes it (crowd_clips.gd)
const MOODS := {"friendly": [["crowd/Laugh", "Talk"], ["crowd/Wobble", "crowd/Laugh", "Idle"]],
	"serious": [["Talk", "crowd/Point"], ["crowd/Nod", "Idle"]],
	"arguing": [["crowd/Argue", "Talk"], ["crowd/Shake", "crowd/Argue", "Idle"]]}
## What the standing people do of their own (crowd.gd's standing ways and what's held for them)
const STAND_DO := ["Idle", "crowd/StandWait", "crowd/StandWait", "crowd/HandsBehind", "crowd/HipHand", "crowd/PhoneLook",
	"crowd/Fold", "crowd/HandsFront", "crowd/Phone"]
const HOLDS := {"crowd/Sweep": "broom", "crowd/Phone": "phone", "crowd/PhoneLook": "phone"}
const STROLL := 3.0                                    # m either way of their spot a stroller goes (the figure's swap
                                                       #  back, further off, isn't seen to jump)
const NEAR := 40.0
const FAR := 55.0
const SEEN_OK := 30.0                                  # beyond this a swap in view isn't noticed
const MEN := ["crowd_m1", "crowd_m2", "crowd_m3", "crowd_m4", "crowd_m5", "crowd_m6"]
const WOMEN := ["crowd_w1", "crowd_w2", "crowd_w3", "crowd_w4", "crowd_w5", "crowd_w6"]

var city
var live := {}                                         # "mmid:i" → {node, anim, mms, i, xf, kind, mode, t, look, mate}
var hidden := {}                                       # "mmid:i" → {mms, i, xf}: walking figures hidden near him
var _pool := {"m": [], "w": []}                        # spare animated people
var _scan_t := 0.0
var _scenes := {}
var _foot_t := 0.0                                     # how long he's been on foot
var _nearest := INF                                    # (testing: the nearest figure at the last look)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():                 # (testing: --livingat=x,z: the car starts there)
		if a.begins_with("--livingat=") and city:
			var v := a.get_slice("=", 1).split(",")
			city.spawn = Vector3(float(v[0]), 0.0, float(v[1]))


func _process(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	_tick(dt)
	Prof.add("living", t0)


func _tick(dt: float) -> void:
	if city == null or city.streamer == null:
		return
	var view_test := "--livingview" in OS.get_cmdline_user_args()   # (testing: round the free camera, a fixed view)
	var off: bool = (city.walker == null and city.car == null and not view_test) or city.get("indoors") or "--livingbench" in OS.get_cmdline_user_args() or (city.story != null and city.story.room != null) \
		or "--noliving" in OS.get_cmdline_user_args()      # (in the car too, round the car: the user 2026-12-20, "most npc
			# standing still"; those in its path stay figures, city_bystanders.gd jumps them clear)
	if ("--livingtest" in OS.get_cmdline_user_args() or "--livingbench" in OS.get_cmdline_user_args()) and city.walker == null and Time.get_ticks_msec() > 8000 and not has_meta("out") \
			and city.car and city.car.global_position.y < 550.0 and absf(city.car.speed) < 0.5 \
			and absf(city.car.linear_velocity.y) < 0.2 and Time.get_ticks_msec() > 12000:   # (the car set down first: not
			# still dropping onto the road, or it's left in the air)
		set_meta("out", true)                             # (testing: out of the car, on the footpath)
		print("LIVING out of the car: %s, driving %s" % [city.toggle_on_foot(), city.driving])
	if "--livingbench" in OS.get_cmdline_user_args() and city.walker != null:
		_test(dt)
	if off:
		_foot_t = 0.0
		if not live.is_empty() or not hidden.is_empty():
			_put_all_back()
		return
	_foot_t += dt
	_scan_t -= dt
	if _scan_t <= 0.0:
		_scan_t = 0.5 if _foot_t > 2.0 else 0.1
		_nearest = INF
		_scan()
	for key in live:
		_behave(live[key], dt)
	if "--livingtest" in OS.get_cmdline_user_args() or "--livingcar" in OS.get_cmdline_user_args():   # (--livingcar: in the car)
		_test(dt)
	elif "--livingbench" in OS.get_cmdline_user_args():   # (testing: the same report with the people off)
		_test(dt)


## (testing) --livingtest: every 5 s how many are alive and hidden, the frame rate; at 26 s a picture (--shots=DIR).
var _tt := 0.0
var _acc_t := 0.0
var _acc_n := 0
var _tl := 0.0
func _test(dt: float) -> void:
	_tt += dt
	_tl += dt
	if _tt > 12.0:
		_acc_t += dt
		_acc_n += 1
	if _tl >= 5.0:
		_tl = 0.0
		var talking := 0
		for k in live:
			talking += 1 if live[k]["mate"] != "" else 0
		if _acc_n > 0:
			print("LIVING average since 12 s: %.1f fps (%.1f ms)" % [_acc_n / _acc_t, _acc_t * 1000.0 / _acc_n])
		var sf := []                                     # (the Sketchfab people alive among them, sf_living.gd)
		for k in live:
			if is_instance_valid(live[k]["node"]) and live[k]["node"].has_meta("living"):
				sf.append(live[k]["node"].get_meta("living"))
		var jobs := {}
		for k in live:
			var jb: String = live[k].get("job", "")
			var lbl: String = jb if jb != "" else str((live[k]["node"] as Node).get_meta("stand", "Idle")).get_file()
			jobs[lbl] = int(jobs.get(lbl, 0)) + 1
		print("LIVING t=%.0f live %d (talking %d, Sketchfab %s) hidden %d, budget %d, nearest figure left %.0f m, %.0f fps, in the car %s, doing %s" % [_tt,
			live.size(), talking, sf, hidden.size(), _budget(), _nearest, Engine.get_frames_per_second(), city.walker == null, jobs])
	if _tt > 22.0 and not has_meta("shot"):
		set_meta("shot", true)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--shots="):
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_jpg(a.get_slice("=", 1) + "/living.jpg", 0.85)


func _budget() -> int:
	return {"low": 12, "medium": 20, "high": 28, "ultra": 28}.get(Graphics.preset(), 16)


## Who's near: swap the near ones in (nearest first, within the budget), put the far ones back.
func _scan() -> void:
	var me: Vector3 = _me()
	var cam := get_viewport().get_camera_3d()
	var names: Array = city.streamer.life_names
	var seen := {}
	var cands := []
	var ts: float = city.streamer.tile
	var reach := maxf(NEAR, FAR) + 20.0
	for k in city.streamer.loaded:
		# (only the tiles within reach, each one's people found once (city_bystanders.gd _groups_of): every child
		#  of every tile loaded, up to ten times a second, was 20-30 ms in a frame, 2026-12-30)
		var kk: Vector2i = k
		var dx := maxf(maxf(kk.x * ts - me.x, me.x - (kk.x + 1) * ts), 0.0)
		var dz := maxf(maxf(kk.y * ts - me.z, me.z - (kk.y + 1) * ts), 0.0)
		if dx * dx + dz * dz > reach * reach:
			continue
		var tile := city.streamer.loaded[k] as Node3D
		if tile == null or not is_instance_valid(tile):
			continue
		var groups := _groups_of(tile)
		for g in groups:
			var first := groups[g][0] as MultiMeshInstance3D
			var mm := first.multimesh
			if not (first.global_transform * mm.get_aabb()).grow(NEAR).has_point(me):
				continue
			var kind := int(str(g).get_slice(",", 0))
			var nm: String = names[kind] if kind < names.size() else ""
			if nm.contains("police") or nm.contains("rider"):
				continue
			for i in mm.instance_count:
				var key := "%d:%d" % [first.get_instance_id(), i]
				seen[key] = true
				if live.has(key) or hidden.has(key):
					continue
				var xf := first.global_transform * mm.get_instance_transform(i)
				var d := xf.origin.distance_to(me)
				if d > NEAR or xf.basis.get_scale().length() < 0.01:
					continue
				var in_view := cam != null and cam.is_position_in_frustum(xf.origin + Vector3.UP)
				_nearest = minf(_nearest, d)
				if in_view and d < SEEN_OK and d > 8.0 and _foot_t > 2.0:   # (just out of the car: the view is new anyway)
					continue                                  # (he'd see it change: wait till he looks away)
				if _in_path(xf.origin):
					continue                                  # (in the car's way: a figure, for the bystanders to move)
				cands.append([d, key, groups[g], i, xf, nm])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	for c in cands:
		var nm: String = c[5]
		if nm.ends_with("_walk") or nm.contains("schoolboy"):
			hidden[c[1]] = {"mms": c[2], "i": c[3], "xf": c[4]}
			_set_xf(c[2], c[3], Transform3D(Basis().scaled(Vector3.ZERO), c[4].origin))
		elif live.size() < _budget() or (float(c[0]) < 25.0 and _make_room(me, float(c[0]), cam)):
			_bring(c[1], c[2], c[3], c[4], nm)
	for key in live.keys():                               # far now, or its tile gone: back to a figure
		var p: Dictionary = live[key]
		if not seen.has(key) or p["xf"].origin.distance_to(me) > FAR or _in_path(p["xf"].origin):
			_put_back(key)
	for key in hidden.keys():
		var h: Dictionary = hidden[key]
		if not seen.has(key) or h["xf"].origin.distance_to(me) > FAR:
			_set_xf(h["mms"], h["i"], h["xf"])
			hidden.erase(key)
	_pair_up()


var _groups := {}                # a tile's instance id → [its child count then, its people's MultiMeshes by group]
func _groups_of(tile: Node3D) -> Dictionary:
	var id := tile.get_instance_id()
	var n := tile.get_child_count()
	var c0 = _groups.get(id)
	if c0 != null and int(c0[0]) == n:
		return c0[1]
	var groups := {}
	for c in tile.get_children():
		if c is MultiMeshInstance3D and c.has_meta("people") and (c as MultiMeshInstance3D).multimesh:
			var g: String = c.get_meta("people")
			if not groups.has(g):
				groups[g] = []
			groups[g].append(c)
	if _groups.size() > 200:
		_groups.clear()
	_groups[id] = [n, groups]
	return groups


## All of them alive already, and a figure only d away left a statue (the user, 2026-12-30: "the npc standing still",
## a few metres from him while the ones alive were 30-55 m off): the farthest alive put back to make room, if it's
## at least 15 m further than the newcomer and out of view or far enough not to be seen going still.
func _make_room(me: Vector3, d: float, cam: Camera3D) -> bool:
	var far_key := ""
	var far_d := d + 15.0
	for key in live:
		var o: Vector3 = live[key]["xf"].origin
		var od := o.distance_to(me)
		if od > far_d and (od > SEEN_OK or cam == null or not cam.is_position_in_frustum(o + Vector3.UP)):
			far_d = od
			far_key = key
	if far_key == "":
		return false
	_put_back(far_key)
	return true


## Where he is: on foot, him; in a vehicle, the vehicle (testing --livingview: the camera).
func _me() -> Vector3:
	if city.walker:
		return city.walker.global_position
	if city.car and not "--livingview" in OS.get_cmdline_user_args():
		return city.car.global_position
	return get_viewport().get_camera_3d().global_position


## In a moving vehicle's way: up to ~15 m ahead (more the faster), within 3 m of its line.
func _in_path(p: Vector3) -> bool:
	if city.walker or city.car == null:
		return false
	var c: Node3D = city.car
	var f: Vector3 = c.forward() if c.has_method("forward") else -c.global_basis.z
	f.y = 0.0
	f = f.normalized()
	var rel := p - c.global_position
	rel.y = 0.0
	var along := rel.dot(f)
	var reach := 15.0 + absf(float(c.get("speed"))) * 1.5
	return along > -3.0 and along < reach and (rel - f * along).length() < 3.0


func _set_xf(mms: Array, i: int, xf: Transform3D) -> void:
	var done := {}
	for m in mms:
		if not is_instance_valid(m):                     # (its tile unloaded: a teleport across the city)
			continue
		var mi := m as MultiMeshInstance3D
		if done.has(mi.multimesh):
			continue
		done[mi.multimesh] = true
		mi.multimesh.set_instance_transform(i, mi.global_transform.affine_inverse() * xf)


func _person(sex: String, kind := "") -> Node3D:
	var lv := Living.living(kind)                        # a Sketchfab figure: the same person, alive (in her colour)
	if lv[0] != "":
		var pk := "%s@%d" % lv
		if not _pool.has(pk):
			_pool[pk] = []
		if not _pool[pk].is_empty():
			return _pool[pk].pop_back()
		var ln := Living.make(lv[0], lv[1])
		if ln:
			ln.set_meta("pool", pk)
			return ln
	if not _pool[sex].is_empty():
		return _pool[sex].pop_back()
	var list: Array = WOMEN if sex == "w" else MEN
	var nm: String = list[randi() % list.size()]
	if nm.trim_prefix("crowd_") in Living.SAREE_CROWD:   # (a saree: one of the real women, the full one this near)
		var sw := Living.saree_woman(randi(), false)
		if sw:
			return sw
	if not _scenes.has(nm):
		_scenes[nm] = load("res://assets/people/%s.glb" % nm)
	var n := (_scenes[nm] as PackedScene).instantiate() as Node3D
	for a in n.find_children("*", "AnimationPlayer", true, false):
		for clip in (a as AnimationPlayer).get_animation_list():
			(a as AnimationPlayer).get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	n.set_meta("sex", sex)
	n.set_meta("pool", sex)
	return n


func _bring(key: String, mms: Array, i: int, xf: Transform3D, nm: String) -> void:
	var sex := "w" if nm.contains("woman") or nm.contains("women") else "m"
	var n := _person(sex, nm)
	if n.find_children("*", "AnimationPlayer", true, false).is_empty():   # (a model without its clips: a crowd person)
		n.queue_free()
		n = _person(sex)
	if n.get_parent() == null:
		add_child(n)
	n.visible = true
	var b := xf.basis.orthonormalized()
	var yaw := atan2(b.z.x, b.z.z)
	n.global_transform = Transform3D(Basis(Vector3.UP, yaw), xf.origin)
	var a := n.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var stand := "Idle"
	var job := ""                                        # each their own, the same each visit (from where they stand)
	var hsh := posmod(floori(xf.origin.x * 7.31 + xf.origin.z * 13.17), 100)
	var along := _walk_dir(xf.origin)                    # (the footpath's way here: ZERO if not on one)
	var clips_ok := CrowdClips.add(n, sex)
	if clips_ok and hsh < 8 and along != Vector3.ZERO and a.has_animation("crowd/Sweep"):
		job = "sweep"                                    # sweeping the front, a step along now and then
		stand = "crowd/Sweep"
	elif hsh < 38 and along != Vector3.ZERO and a.has_animation("Walk"):
		job = "stroll"                                   # a few steps along the footpath and back: waiting for
		stand = STAND_DO[posmod(hsh, STAND_DO.size())] if clips_ok else "Idle"   # someone, looking at the shops
	elif clips_ok:
		stand = STAND_DO[posmod(hsh, STAND_DO.size())]  # waiting, hands behind, a hand on the hip, arms folded,
	if not a.has_animation(stand):                       #  on the phone...
		stand = "Idle"
	CrowdClips.hold(n, HOLDS.get(stand, ""))
	n.set_meta("stand", stand)
	a.play(stand)
	a.seek(randf() * a.current_animation_length, true)
	a.speed_scale = randf_range(0.85, 1.15)
	_set_xf(mms, i, Transform3D(Basis().scaled(Vector3.ZERO), xf.origin))
	live[key] = {"node": n, "anim": a, "mms": mms, "i": i, "xf": xf, "yaw0": yaw, "mode": "idle", "t": randf_range(3.0, 9.0),
		"look": 0.0, "look_to": 0.0, "mate": "", "job": job, "along": along, "off": 0.0, "go": 0.0}


func _put_back(key: String) -> void:
	var p: Dictionary = live[key]
	_set_xf(p["mms"], p["i"], p["xf"])
	var n: Node3D = p["node"]
	if is_instance_valid(n):
		n.visible = false
		_pool[n.get_meta("pool", n.get_meta("sex", "m"))].append(n)
	var mate: String = p.get("mate", "")
	if p.has("group"):                                   # out of the group; one left alone goes back to idling
		var g: Array = p["group"]
		g.erase(key)
		if g.size() < 2:
			for m in g:
				if live.has(m):
					live[m]["mate"] = ""
					live[m]["mode"] = "idle"
					live[m].erase("group")
		elif mate != "" and live.has(mate) and live[mate]["mode"] == "listen" and not g.any(func(m): return live.has(m) and live[m]["mode"] == "talk"):
			live[g[0]]["mode"] = "talk"
	elif mate != "" and live.has(mate):
		live[mate]["mate"] = ""
		live[mate]["mode"] = "idle"
	live.erase(key)


func _put_all_back() -> void:
	for key in live.keys():
		_put_back(key)
	for key in hidden.keys():
		_set_xf(hidden[key]["mms"], hidden[key]["i"], hidden[key]["xf"])
	hidden.clear()


## Karthik near them: they look at him as he comes up (head_look.gd), and some greet him (a nod, a wave, namaste);
## if he runs into them they step back and shake their head or throw up their hands.
func _notice(p: Dictionary, dt: float) -> void:
	var n: Node3D = p["node"]
	var w = city.walker
	if w == null:
		return
	if not p.has("hl"):
		var sks := n.find_children("*", "Skeleton3D", true, false)
		if sks.is_empty():
			p["hl"] = null
			return
		var hl0: HeadLook = sks[0].get_node_or_null("HeadLook")
		if hl0 == null:
			hl0 = HeadLook.new()
			hl0.name = "HeadLook"
			sks[0].add_child(hl0)
		p["hl"] = hl0
	var hl: HeadLook = p["hl"]
	if hl == null:
		return
	var d: float = n.global_position.distance_to(w.global_position)
	var near := d < 3.2
	hl.target = w.global_position + Vector3.UP * 1.6
	hl.weight = 0.8 if near else 0.0
	p["react_t"] = maxf(float(p.get("react_t", 0.0)) - dt, 0.0)
	var spd: float = Vector2(w.velocity.x, w.velocity.z).length() if w is CharacterBody3D else 0.0
	if d < 0.9 and spd > 3.0 and p["react_t"] <= 0.0:   # barged into
		p["react"] = "crowd/Argue" if randf() < 0.5 else "crowd/Shake"
		p["react_t"] = 2.2
		p["annoyed"] = true                             # (they remember: no greeting now, a look away)
		p["t"] = 0.0
		var away: Vector3 = n.global_position - w.global_position
		away.y = 0.0
		n.global_position += away.normalized() * 0.35   # (a step back)
		return
	if p.get("annoyed", false):                         # him again: a shake of the head, and they look elsewhere
		hl.away = 35.0
		if near and d < 2.0 and p["react_t"] <= 0.0 and not p.get("shook", false):
			p["shook"] = true
			p["react"] = "crowd/Shake"
			p["react_t"] = 1.8
			p["t"] = 0.0
		return
	if near and not p.get("greeted", false) and spd < 2.0:
		p["greeted"] = true
		if randf() < 0.45:
			p["react"] = ["crowd/Nod", "crowd/Wobble", "crowd/Wave", "crowd/Namaste"][randi() % 4]
			p["react_t"] = 2.0
			p["t"] = 0.0


## The way along the footpath where p stands (a unit vector, flat), ZERO if no footpath within 2.5 m.
func _walk_dir(p: Vector3) -> Vector3:
	var t: float = city.streamer.tile
	var node: Node3D = city.streamer.loaded.get(Vector2i(floori(p.x / t), floori(p.z / t)))
	if node == null or not is_instance_valid(node):
		return Vector3.ZERO
	var q := Vector2(p.x, p.z)
	var best := 2.5
	var dir := Vector3.ZERO
	for wk in node.get_meta("walks", []):
		var pts: PackedFloat32Array = wk[2]
		for j in pts.size() / 3 - 1:
			var a := Vector2(pts[j * 3], pts[j * 3 + 2])
			var e := Vector2(pts[j * 3 + 3], pts[j * 3 + 5]) - a
			if e.length_squared() < 0.01:
				continue
			var k := clampf((q - a).dot(e) / e.length_squared(), 0.0, 1.0)
			var d := q.distance_to(a + e * k)
			if d < best:
				best = d
				dir = Vector3(e.x, 0.0, e.y).normalized()
	return dir


## A job that moves them (their own, Karthik near or not): a stroller stands a while in their own way, then walks a
## few metres along the footpath (not past STROLL of their spot) and stands again; a sweeper sweeps, and every so
## often takes a slow step or two on along the front.
func _work(p: Dictionary, dt: float) -> void:
	var n: Node3D = p["node"]
	var a: AnimationPlayer = p["anim"]
	var along: Vector3 = p["along"]
	var home: Vector3 = (p["xf"] as Transform3D).origin
	var off: float = p["off"]
	var go: float = p["go"]
	var sweep: bool = p["job"] == "sweep"
	if absf(go - off) > 0.05:                            # on the way
		var spd := 0.35 if sweep else 1.1
		var step := signf(go - off) * minf(absf(go - off), spd * dt)
		off += step
		p["off"] = off
		var at := home + along * off
		var g: float = city.streamer.height_at(at.x, at.z)
		if not is_nan(g) and absf(g - home.y) < 0.6:     # (a step off a kerb or into a drain: no)
			at.y = g
		else:
			p["go"] = off                                # (stop here)
			at.y = n.global_position.y
		n.global_position = at
		var want_yaw := atan2(along.x * signf(step), along.z * signf(step))
		n.global_rotation.y = lerp_angle(n.global_rotation.y, want_yaw, 1.0 - exp(-dt * 6.0))
		var clip := "crowd/Sweep" if sweep else "Walk"
		if a.current_animation != clip:
			a.play(clip, 0.3)
		a.speed_scale = 1.0 if sweep else spd / 1.25     # (crowd.gd's stride: 1.25 m a cycle)
		return
	p["t"] -= dt
	var stand: String = str(n.get_meta("stand", "Idle"))
	if a.current_animation != stand:
		a.play(stand, 0.4)
		a.speed_scale = randf_range(0.85, 1.15)
	if p["t"] <= 0.0:                                     # time to move on
		var reach := 0.8 if sweep else STROLL
		var nxt := clampf(off + (randf_range(0.5, 0.9) if sweep else randf_range(1.5, 3.5)) * (1.0 if randf() < 0.5 else -1.0), -reach, reach)
		p["go"] = nxt
		p["t"] = randf_range(5.0, 12.0) if sweep else randf_range(4.0, 14.0)
	else:
		n.global_rotation.y = lerp_angle(n.global_rotation.y, p["yaw0"], 1.0 - exp(-dt * 1.5))


## Two standing close together and both free: they turn to each other and talk.
func _pair_up() -> void:
	var keys := live.keys()
	for a in keys.size():
		var pa: Dictionary = live[keys[a]]
		if pa["mate"] != "" or pa.get("job", "") != "":
			continue
		for b in range(a + 1, keys.size()):
			var pb: Dictionary = live[keys[b]]
			if pb["mate"] != "" or pb.get("job", "") != "":
				continue
			if pa["xf"].origin.distance_to(pb["xf"].origin) < 2.4:
				pa["mate"] = keys[b]
				pb["mate"] = keys[a]
				pa["mode"] = "talk"
				pb["mode"] = "listen"
				var r := randf()                         # (mostly friendly, some serious, now and then an argument)
				var mood := "friendly" if r < 0.5 else ("serious" if r < 0.85 else "arguing")
				pa["mood"] = mood
				pb["mood"] = mood
				var d: Vector3 = pb["xf"].origin - pa["xf"].origin
				pa["yaw0"] = atan2(d.x, d.z)
				pb["yaw0"] = atan2(-d.x, -d.z)
				var g: Array = [keys[a], keys[b]]          # (the group: two, or three when another joins)
				pa["group"] = g
				pb["group"] = g
				break
	for k in keys:                                       # a third standing close to a pair joins them
		var pc: Dictionary = live[k]
		if pc["mate"] != "" or pc.get("job", "") != "":
			continue
		for k2 in keys:
			var pg: Dictionary = live[k2]
			if not pg.has("group") or (pg["group"] as Array).size() >= 3 or k2 == k:
				continue
			if pc["xf"].origin.distance_to(pg["xf"].origin) < 2.4:
				var g2: Array = pg["group"]
				g2.append(k)
				pc["group"] = g2
				pc["mate"] = k2
				pc["mode"] = "listen"
				pc["mood"] = pg.get("mood", "friendly")
				var c := Vector3.ZERO
				for m in g2:
					c += live[m]["xf"].origin if live.has(m) else pc["xf"].origin
				c /= float(g2.size())
				for m in g2:                                # all three turn to the middle of the group
					if live.has(m):
						var dd: Vector3 = c - live[m]["xf"].origin
						live[m]["yaw0"] = atan2(dd.x, dd.z)
				break


func _behave(p: Dictionary, dt: float) -> void:
	var n: Node3D = p["node"]
	if p.get("job", "") != "" and p.get("react_t", 0.0) <= 0.0:
		_work(p, dt)
		_notice(p, dt)
		return
	p["t"] -= dt
	if p["t"] <= 0.0:
		match p["mode"]:
			"idle":                                      # a look to one side, then back
				p["look_to"] = randf_range(-0.7, 0.7) if absf(p["look_to"]) < 0.05 else 0.0
				p["t"] = randf_range(4.0, 10.0)
			"talk":                                      # the turn passes: someone else in the group speaks
				var g: Array = p.get("group", [p["mate"]])
				var others := []
				for m in g:
					if live.has(m) and live[m] != p:
						others.append(m)
				if not others.is_empty():
					p["mode"] = "listen"
					var nxt: Dictionary = live[others[randi() % others.size()]]
					nxt["mode"] = "talk"
					nxt["t"] = randf_range(3.0, 6.0)
				p["t"] = randf_range(1.5, 3.0)
			"listen":                                    # (a listener's own reactions come and go: below)
				p["t"] = randf_range(1.5, 3.0)
		var want := "Talk" if p["mode"] == "talk" else str((p["node"] as Node).get_meta("stand", "Idle"))
		if p["mode"] in ["talk", "listen"]:              # the mood's gestures, by turns
			var m: Array = MOODS.get(p.get("mood", "friendly"), MOODS["friendly"])
			var opts: Array = m[0] if p["mode"] == "talk" else m[1]
			want = opts[randi() % opts.size()]
			if p["mode"] == "listen" and want != "Idle":
				p["t"] = minf(p["t"], 2.0)             # (a nod or a laugh, then listening again)
		if p.get("react_t", 0.0) > 0.0:
			want = p["react"]
		var a: AnimationPlayer = p["anim"]
		if a.current_animation != want:
			a.play(want, 0.4)
	_notice(p, dt)
	p["look"] = lerpf(p["look"], p["look_to"], 1.0 - exp(-dt * 1.5))
	n.global_rotation.y = lerp_angle(n.global_rotation.y, p["yaw0"] + p["look"], 1.0 - exp(-dt * 3.0))
