extends Node
## Work for a few rupees when he's run out (the user 2026-12-28: "allow him to do any small task to get amount in
## emergency but don't show that, that should be hidden"). Nothing on the map, the phone or the objective: only when
## his wallet is nearly empty (under NEED), and only in Kongu Mall's food court, the people there notice him.
##   crates   the biriyani house's owner (Mark_fc_owner): his boy didn't come. Three crates of soft drinks from
##            the stack by the staff door (Mark_fc_crates) to his stall (Mark_fc_stall), on the head. ₹250 cash.
##   tables   the food court's supervisor (Mark_fc_super): four tables left with plates on them
##            (Mark_fc_table1..4, the room's Food_fc_tableN), the plates to the tray return (Mark_fc_tray). ₹120.
## Each once a game day (the save's "odd_jobs": {job: day}). E at each spot (city_doors.gd asks offer()/go()).
## Testing: --oddjobs runs both in the mall (the car put by it, the wallet emptied), pictures in --shots.
const Actor := preload("res://scripts/story/actor.gd")
const Clips := preload("res://scripts/city/crowd_clips.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
const ROOM := "mall_sathy"
const NEED := 300                    # under this in his wallet: they see he needs it
const JOBS := {
	"crates": {"boss": "fc_owner", "pay": 250, "minutes": 35.0, "who": {"en": "Biriyani house owner", "ta": "பிரியாணி கடை ஓனர்"},
		"call": {"en": "Thambi! You look like you need some work. My boy didn't come today. Three crates from the back to my counter. ₹250, cash.",
			"ta": "தம்பி! வேலை வேணுமா? என் பையன் இன்னைக்கு வரல. பின்னாடி இருந்து மூணு கிரேட் என் கவுண்டருக்கு. ₹250, கையில."},
		"offer": {"en": "help him carry the crates", "ta": "கிரேட் தூக்க உதவுங்க"},
		"thanks": {"en": "Here, ₹250. You've got a back on you. Come again when you're short.", "ta": "இந்தா, ₹250. நல்லா தூக்குற. காசு இல்லன்னா மறுபடி வா."}},
	"tables": {"boss": "fc_super", "pay": 120, "minutes": 25.0, "who": {"en": "Food court supervisor", "ta": "ஃபுட் கோர்ட் சூப்பர்வைசர்"},
		"call": {"en": "Hey, you. Half my cleaners are on leave. Clear those four tables to the tray return, I'll give you ₹120.",
			"ta": "ஏய், நீங்க. என் க்ளீனர்ஸ் பாதி பேர் லீவு. அந்த நாலு டேபிள க்ளியர் பண்ணி ட்ரே ரிட்டர்ன்ல வைங்க, ₹120 தர்றேன்."},
		"offer": {"en": "clear the tables for him", "ta": "டேபிள் க்ளியர் பண்ணுங்க"},
		"thanks": {"en": "Good, quick. ₹120. Don't tell the manager I paid you from my pocket.", "ta": "சரி, சீக்கிரம் முடிச்சீங்க. ₹120. மேனேஜர் கிட்ட சொல்லாதீங்க."}},
}

var city
var busy := false
var _room: Node3D
var _people := {}                    # boss mark → Actor
var _called := {}                    # job → true: he's been called over, this visit
var _job := ""                       # the one under way
var _steps: Array = []               # [[kind, mark, food node], ...]
var _step := 0
var _wait := 0.0


func _lang() -> String:
	return city.story.lang if city and city.story else "en"


func _t(d) -> String:
	return str(d.get(_lang(), d.get("en", ""))) if d is Dictionary else str(d)


func _day() -> int:
	return int(city.fines.sim.day) if city and city.fines else 0


func _done_today(job: String) -> bool:
	var sd: Dictionary = city.fines._save_data
	return int(sd.get("odd_jobs", {}).get(job, -1)) == _day()


func _need() -> bool:
	return city.fines != null and int(city.fines.sim.money) < NEED


func _process(dt: float) -> void:
	var d = city.doors if city and "doors" in city else null
	var r: Node3D = d._room if d and str(d.inside.get("room", "")) == ROOM else null
	if r != _room:
		_room = r
		_people.clear()
		_called.clear()
		_job = ""
		busy = false
		if _room:
			_set_up()
	if _room == null or city.walker == null:
		return
	_wait -= dt
	var w: Node3D = city.walker
	for job in JOBS:                                     # (walking by, short of money: he's called over, once a visit)
		var a: Node3D = _people.get(JOBS[job]["boss"])
		if a == null or not is_instance_valid(a):
			continue
		var dd := a.global_position.distance_to(w.global_position)
		if dd < 3.0:
			a.face(w.global_position)
		if _job == "" and _need() and not _done_today(job) and not _called.has(job) and dd < 5.0:
			_called[job] = true
			_wait = 5.5                                  # (his say first, then the E: they'd sit on each other)
			a.play("crowd/Wave")
			_say(job, JOBS[job]["call"], 6.0)
			get_tree().create_timer(2.5).timeout.connect(func():
				if is_instance_valid(a):
					a.play("Idle"))


## The room as it is today: the crates still in their stack (or at his stall, done), the tables' plates; its people.
func _set_up() -> void:
	var crates_done := _done_today("crates")
	var tables_done := _done_today("tables")
	for i in range(1, 4):
		_show("crate%d" % i, not crates_done)
		_show("crate_done%d" % i, crates_done)
	for i in range(1, 5):
		_show("fc_table%d" % i, not tables_done)
	for job in JOBS:
		var m := _room.find_child("Mark_" + str(JOBS[job]["boss"]), true, false) as Node3D
		if m == null:
			continue
		var a := Actor.new()
		_room.add_child(a)
		a.setup("crowd_m%d" % (2 + (3 if job == "crates" else 1)), "odd_job_" + job, Callable(self, "_floor"), Color(0.06, 0.05, 0.04))
		if a.model == null:
			a.queue_free()
			continue
		Clips.add(a.model, "m")
		a.global_position = m.global_position
		a.rotation.y = m.global_rotation.y + PI          # (a mark faces +Y in Blender: the game's -Z; people face +Z)
		a.play("crowd/HandsBehind" if job == "tables" else "Idle")
		_people[JOBS[job]["boss"]] = a
	print("ODDJOBS set up: crates %s, tables %s, %d people" % ["done" if crates_done else "there", "done" if tables_done else "there", _people.size()])


func _floor(_x: float, _z: float) -> float:
	return _room.global_position.y if _room else 0.0


func _show(food: String, on: bool) -> void:
	var n := _room.find_child("Food_" + food, true, false) as Node3D if _room else null
	if n:
		n.visible = on


func _mark(name: String) -> Node3D:
	return _room.find_child("Mark_" + name, true, false) as Node3D if _room else null


func _near(name: String, p: Vector3, r := 1.7) -> bool:
	var m := _mark(name)
	if m == null:
		var a: Node3D = _people.get(name)
		if a == null or not is_instance_valid(a):
			return false
		return Vector2(a.global_position.x - p.x, a.global_position.z - p.z).length() < r
	return Vector2(m.global_position.x - p.x, m.global_position.z - p.z).length() < r


## What E does here, if anything: "" when there's nothing (and so nothing shown).
func offer(room_name: String, room: Node3D, p: Vector3) -> String:
	if room_name != ROOM or room == null or busy or _wait > 0.0:
		return ""
	var en := _lang() == "en"
	if _job == "":
		for job in JOBS:
			if _called.has(job) and not _done_today(job) and _need() and _near(str(JOBS[job]["boss"]), p, 2.3):
				return _t(JOBS[job]["offer"]) + " (₹%d)" % int(JOBS[job]["pay"])
		return ""
	var s: Array = _steps[_step]
	if not _near(str(s[1]), p, 2.0 if str(s[0]) == "clear" else 1.7):
		return ""
	match str(s[0]):
		"pick":
			return "lift the crate onto your head" if en else "கிரேட்ட தலையில தூக்குங்க"
		"drop":
			return "put the crate down by his counter" if en else "கவுண்டர் பக்கம் இறக்கி வைங்க"
		"clear":
			return "clear the table" if en else "டேபிள க்ளியர் பண்ணுங்க"
		"return":
			return "stack the plates at the tray return" if en else "தட்டுகள ட்ரே ரிட்டர்ன்ல வைங்க"
		"paid":
			return "tell him it's done" if en else "முடிஞ்சுதுன்னு சொல்லுங்க"
	return ""


func go() -> void:
	var w: Node3D = city.walker
	if w == null:
		return
	if _job == "":
		for job in JOBS:
			if _called.has(job) and _near(str(JOBS[job]["boss"]), w.global_position, 2.3):
				_start(job)
				return
		return
	var s: Array = _steps[_step]
	_wait = 0.9
	match str(s[0]):
		"pick":
			_reach(w, _mark(str(s[1])))
			get_tree().create_timer(0.5).timeout.connect(func():
				_show(str(s[2]), false)
				_hold("crate")
				Sfx.play(self, "steel_clatter", w.global_position + Vector3.UP, -14.0))
		"drop":
			_reach(w, _mark(str(s[1])), 0.6)
			get_tree().create_timer(0.5).timeout.connect(func():
				_show(str(s[2]), true)
				_hold("")
				Sfx.play(self, "steel_clatter", w.global_position + Vector3.UP * 0.5, -10.0))
		"clear":
			_reach(w, _mark(str(s[1])), 0.8)
			get_tree().create_timer(0.45).timeout.connect(func():
				_show(str(s[2]), false)
				_hold("plates")
				Sfx.play(self, "steel_clatter", w.global_position + Vector3.UP, -12.0))
		"return":
			_reach(w, _mark(str(s[1])))
			get_tree().create_timer(0.45).timeout.connect(func():
				_hold("")
				Sfx.play(self, "steel_clatter", w.global_position + Vector3.UP, -8.0))
		"paid":
			_finish()
			return
	_step += 1
	print("ODDJOBS %s step %d of %d" % [_job, _step, _steps.size()])


func _start(job: String) -> void:
	_job = job
	_step = 0
	var boss: String = JOBS[job]["boss"]
	if job == "crates":
		_steps = []
		for i in range(1, 4):
			_steps.append(["pick", "fc_crates", "crate%d" % i])
			_steps.append(["drop", "fc_stall", "crate_done%d" % i])
	else:
		_steps = []
		for i in range(1, 5):
			_steps.append(["clear", "fc_table%d" % i, "fc_table%d" % i])
			if i == 2 or i == 4:                          # (two tables' plates at a time, to the tray return)
				_steps.append(["return", "fc_tray", ""])
	_steps.append(["paid", boss, ""])
	_say(job, {"en": "Good. Go on, then.", "ta": "சரி. போங்க."}, 2.5)
	print("ODDJOBS %s started: %d steps" % [job, _steps.size()])


func _finish() -> void:
	var job := _job
	var f = city.fines
	busy = true
	var a: Node3D = _people.get(JOBS[job]["boss"])
	if a and is_instance_valid(a):
		a.play("crowd/Give")
	_say(job, JOBS[job]["thanks"], 5.0)
	await get_tree().create_timer(1.0).timeout
	f.sim.money += int(JOBS[job]["pay"])               # (cash, in his hand: not the app's, not the bank's)
	if city.walker:
		Sfx.play(self, "paper_shuffle", city.walker.global_position + Vector3.UP, -6.0)
	f.sim.minute += float(JOBS[job]["minutes"])        # (the half hour it took)
	var life = city.life if "life" in city else null
	if life:
		life.tiredness = clampf(life.tiredness + 4.0, 0.0, 100.0)
		life.add_stress(-3.0)
	var sd: Dictionary = f._save_data
	var od: Dictionary = sd.get("odd_jobs", {})
	od[job] = _day()
	sd["odd_jobs"] = od
	if life:
		life.save()
	print("ODDJOBS %s paid %d, wallet %d" % [job, int(JOBS[job]["pay"]), int(f.sim.money)])
	_job = ""
	busy = false
	if a and is_instance_valid(a):
		await get_tree().create_timer(1.5).timeout
		if is_instance_valid(a):
			a.play("Idle")


## His hand out to what's in front of the spot (a mark faces its -Z): the stack, the counter, the table, the trays.
func _reach(w: Node3D, m: Node3D, h := 0.9) -> void:
	if m and w.has_method("reach"):
		var fwd := -m.global_basis.z
		fwd.y = 0.0
		w.reach(m.global_position + fwd.normalized() * 0.8 + Vector3.UP * h, "grip", 0.3)


func _hold(what: String) -> void:
	if city.walker and city.walker.model:
		Clips.hold(city.walker.model, what)


func _say(job: String, text, secs: float) -> void:
	if city.hud:
		city.hud.say(_t(JOBS[job]["who"]), _t(text), secs)


func _ready() -> void:
	if "--oddjobs" in OS.get_cmdline_user_args():
		_test.call_deferred()


## (testing) --oddjobs: on foot at Kongu Mall's door with ₹80 in the wallet; in; past the biriyani house's owner
## (he calls him), both jobs done step by step from spot to spot, a picture at each; then out. The save untouched.
func _test() -> void:
	var tree := get_tree()
	var f = city.fines
	f.persist = false
	await tree.create_timer(12.0).timeout
	f.sim.money = 80
	if city.walker == null:
		city.toggle_on_foot()
	await tree.create_timer(2.0).timeout
	var shots: String = city.shots_dir if city.shots_dir != "" else "res://../build/test_logs/oddjobs"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(shots))
	var d = city.doors
	var w: Node3D = city.walker
	for lm in city.streamer.landmarks:
		if lm["name"] == ROOM:
			var c := cos(float(lm["yaw"]))
			var sn := sin(float(lm["yaw"]))
			var gz: float = -float(lm["door"][1])
			var p := Vector3(float(lm["x"]) + lm["door"][0] * c + gz * sn, float(lm["y"]) + 1.0, float(lm["z"]) - lm["door"][0] * sn + gz * c)
			w.global_position = p + Vector3(sn, 0, c) * 2.0
	await tree.create_timer(8.0).timeout
	var dn: Dictionary = d.door_near(w.global_position)
	if dn.is_empty():
		print("ODDJOBS test: no door at the mall")
		tree.quit()
		return
	d.enter(dn, w)
	await tree.create_timer(3.0).timeout
	var cam := Camera3D.new()
	cam.fov = 62.0
	add_child(cam)
	var n := [0]
	var snap := func(name: String, at: Vector3, look: Vector3) -> void:
		cam.global_position = at
		cam.look_at(look, Vector3.UP)
		cam.make_current()
		await tree.create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("%s/odd_%02d_%s.jpg" % [shots, n[0], name]), 0.85)
		n[0] += 1
	var r := _room
	if r == null:
		print("ODDJOBS test: not in the mall's room")
		tree.quit()
		return
	var up := Vector3.UP
	var court := r.find_child("Cam_court", true, false) as Node3D
	var court_l := r.find_child("Look_court", true, false) as Node3D
	var way := r.find_child("Cam_way_in", true, false) as Node3D
	var way_l := r.find_child("Look_way_in", true, false) as Node3D
	if way:
		await snap.call("way_in", way.global_position, way_l.global_position)
	if court:
		await snap.call("court", court.global_position, court_l.global_position)
	for job in ["crates", "tables"]:
		f.sim.money = 80                                 # (broke again: only then do they ask)
		var boss := _mark(str(JOBS[job]["boss"]))
		w.global_position = boss.global_position + boss.global_basis.z * -1.2 + up * 0.1
		await tree.create_timer(6.0).timeout
		await snap.call(job + "_called", w.global_position + Vector3(2.5, 1.8, 2.5), boss.global_position + up)
		print("ODDJOBS test %s: offer \"%s\"" % [job, offer(ROOM, r, w.global_position)])
		go()
		await tree.create_timer(1.0).timeout
		var guard := 0
		while _job != "" and guard < 20:
			guard += 1
			var s: Array = _steps[_step]
			var m := _mark(str(s[1]))
			var to: Vector3 = m.global_position if m else (_people[str(s[1])] as Node3D).global_position
			w.global_position = to + up * 0.1
			await tree.create_timer(0.8).timeout
			var o := offer(ROOM, r, w.global_position)
			print("ODDJOBS test %s step %d %s: offer \"%s\"" % [job, _step, str(s[0]), o])
			go()
			await tree.create_timer(1.2).timeout
			if str(s[0]) in ["pick", "clear"] and guard < 4:
				await snap.call("%s_%s" % [job, s[0]], w.global_position + Vector3(2.2, 1.7, 2.2), w.global_position + up * 1.2)
		await tree.create_timer(3.0).timeout
		await snap.call(job + "_after", (court.global_position if court else w.global_position + up * 2), court_l.global_position if court_l else w.global_position)
	print("ODDJOBS test done: wallet %d" % int(f.sim.money))
	tree.quit()
