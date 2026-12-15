extends Node
## The fight in the godown (Day 18; docs/OPEN_WORLD_PLAN_2026-11-14.md: the ten men at the end): Suresh's men come in
## by waves (the room's Mark_gang_0..9: the shutter and the back door), and Karthik gets out with the ledger or
## doesn't. The fighting is the hand-to-hand system (scripts/combat/): Karthik's keys (player_combat.gd), every
## man a body of his own with his own way of fighting (enemy_ai.gd), the blows landing only when a fist meets a body
## (fighter.gd). This is the encounter: who comes in when, whose turn it is to come at him (one at a time: the rest
## hold their places on a ring round him), and how it ends. Played, not read: no bars.
##   waves        spec "waves" (3, 3, 4): the next comes in as the last of one is down to one man
##   the men      brawler, boxer, cautious in turn; dark shirts (the money-lender's men); put down: they stay down
##   his hurt     life.gd's: down for good at 90 (fighter.gd): they take the ledger
## finished(won) when it's over. Never a game over: losing costs the ledger, the story goes on with what's left.
##   --fight1v1   testing: one man (the first, polished encounter: the brief's "one-on-one first")
##   --fighttest  testing: Karthik fights by himself (player_combat.gd _bot)
##   --fightshots=DIR  testing: a picture a second into DIR: the gameplay view, then round him (front, side, back,
##                side), turn about, so every move is seen from every side in the running game
##   --fightmoves=DIR  testing (with --fighttest): he throws each strike in turn, a picture from the side at its hit
##   --fightshow  (with --fighttest) the same, no pictures: every strike in turn for a trailer recording
##   --fightcam   recording: a camera from the side of him and his man, following, lit (the godown's light is behind)
signal finished(won: bool)

const Crowd := preload("res://scripts/city/crowd.gd")
const CrowdClips := preload("res://scripts/city/crowd_clips.gd")
const Fighter := preload("res://scripts/combat/fighter.gd")
const EnemyAI := preload("res://scripts/combat/enemy_ai.gd")
const PlayerCombat := preload("res://scripts/combat/player_combat.gd")
const MEN := ["m1", "m2", "m3", "m4", "m5", "m6"]
const STYLES := ["brawler", "boxer", "cautious"]

var city
var story
var room: Node3D
var waves: Array = [3, 3, 4]
var men: Array = []                   # enemy_ai.gd, each with .f (fighter.gd)
const AT_ONCE := 2                    # how many come at him together (the user: the one behind fights too, not just follows)
var turns: Array = []                 # those whose turn it is to come at him (enemy_ai.gd)
const JOIN_MS := 1600                 # a second man joins only this long after the first came at him (time to answer one)
var _turn_ms := 0
var _dbg_t := 0.0
var pc                                # player_combat.gd
var _wave := 0
var _spawned := 0
var _done := false
var _rng := RandomNumberGenerator.new()
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func start(spec: Dictionary) -> void:
	_rng.seed = 1818
	waves = spec.get("waves", waves)
	if "--fight1v1" in OS.get_cmdline_user_args():
		waves = [1]
	if room == null:                                    # (no godown to fight in: nothing to fight; on, as won)
		push_warning("fight: no room")
		finished.emit.call_deferred(true)
		return
	var w = city.walker
	if w == null:
		push_warning("fight: no Karthik on foot")
		finished.emit.call_deferred(true)
		return
	CrowdClips.add(w.model, "m", true)                   # (his rig is the crowd's: all the fight's clips)
	pc = PlayerCombat.new()
	pc.name = "PlayerCombat"
	add_child(pc)
	pc.setup(w, city.life, w.get("gait"), func(): return men.map(func(m): return m.f))
	pc.engage()
	pc.f.defeated.connect(_end.bind(false))
	_next_wave()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fightshots="):
			_shots(a.get_slice("=", 1))
		if a.begins_with("--fightmoves="):
			_move_shots(a.get_slice("=", 1))
		if a == "--fightshow":
			_move_shots("", false)
		if a == "--fightcam":
			_fight_cam()
	if city.hud:
		city.hud.warn("F: punch (again: a combination) · Q: front kick · R: round kick · right mouse: guard · Space: slip", 7.0)


func _next_wave() -> void:
	if _wave >= waves.size():
		return
	var n: int = waves[_wave]
	_wave += 1
	for i in n:
		var mk := room.find_child("Mark_gang_%d" % (_spawned % 10), true, false) as Node3D
		var style: String = STYLES[_spawned % STYLES.size()]
		_spawned += 1
		men.append(_man(mk.global_position if mk else room.global_position, style, i))
	_slots()
	print("FIGHT wave %d: %d men (%s)" % [_wave, n, ", ".join(men.slice(men.size() - n).map(func(m): return m.style))])


## A man: his own body (a capsule: walls, sacks and other people stop him), the crowd model in it, his fighter and
## his way of fighting.
func _man(at: Vector3, style: String, i: int):
	var body := CharacterBody3D.new()
	body.name = "Man%d" % _spawned
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.72
	cs.shape = cap
	cs.position.y = 0.86
	body.add_child(cs)
	room.add_child(body)
	body.global_position = at + Vector3.UP * 0.05
	var key: String = MEN[_rng.randi() % MEN.size()]
	var p := (load(Crowd.CROWD % key) as PackedScene).instantiate() as Node3D
	body.add_child(p)
	p.scale = Vector3.ONE * _rng.randf_range(0.98, 1.06)
	if story and story.has_method("_tint"):              # dark shirts, the money-lender's men
		story._tint(p, "top", [Color(0.12, 0.12, 0.13), Color(0.2, 0.16, 0.14), Color(0.1, 0.14, 0.2)][i % 3])
	CrowdClips.add(p, "m")
	var ap := p.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var f := Fighter.new()
	f.name = "Fighter"
	f.label = "%s %d" % [style, _spawned]
	f.regen = 9.0 if style == "brawler" else 12.0
	body.add_child(f)
	f.setup(body, p, ap)
	f.opponents = [pc.f]
	var to: Vector3 = city.walker.global_position - at
	body.rotation.y = atan2(to.x, to.z)
	var ai := EnemyAI.new()
	ai.name = "AI"
	body.add_child(ai)
	ai.setup(f, pc.f, self, style, 100 + _spawned)
	f.defeated.connect(_one_down.bind(ai))
	return ai


## Their places on the ring round him: spread evenly, from where each stands now (no one walks through him).
func _slots() -> void:
	var up := men.filter(func(m): return m.f.alive())
	var me: Vector3 = city.walker.global_position
	up.sort_custom(func(a, b):
		var pa: Vector3 = a.f.body.global_position - me
		var pb: Vector3 = b.f.body.global_position - me
		return atan2(pa.x, pa.z) < atan2(pb.x, pb.z))
	var start := 0.0
	if not up.is_empty():
		var p0: Vector3 = up[0].f.body.global_position - me
		start = atan2(p0.x, p0.z)
	for i in up.size():
		up[i].slot = start + TAU * float(i) / float(up.size())


func _shots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var cam := Camera3D.new()
	cam.fov = 50.0
	add_child(cam)
	var n := 0
	var prev: Camera3D = null
	while not _done or n % 2 == 1:
		await get_tree().create_timer(0.5 if n % 2 == 0 else 0.5).timeout
		var view := "game"
		if n % 2 == 1:                                  # (round him: the man he's on and him, from a side)
			var him: Vector3 = city.walker.global_position
			var other: Vector3 = pc.target.body.global_position if pc.target else him + Vector3(0, 0, 1)
			var mid := (him + other) * 0.5
			var base_ang := float((n / 2) % 4) * PI * 0.5 + atan2(other.x - him.x, other.z - him.z) + PI * 0.5
			var space: PhysicsDirectSpaceState3D = city.walker.get_world_3d().direct_space_state
			var ex: Array[RID] = [city.walker.get_rid()]
			if pc.target:
				ex.append(pc.target.body.get_rid())
			var placed := false
			for tries in 8:                             # (round him till a side with room for the camera)
				var ang := base_ang + float(tries) * PI * 0.25
				var want := mid + Vector3(sin(ang), 0.0, cos(ang)) * 3.0 + Vector3.UP * 1.5
				var rq := PhysicsRayQueryParameters3D.create(mid + Vector3.UP * 1.2, want)
				rq.exclude = ex
				if space.intersect_ray(rq).is_empty():
					cam.global_position = want
					placed = true
					break
			if not placed:
				cam.global_position = mid + Vector3.UP * 3.2   # (no side free: from above)
			cam.look_at(mid + Vector3.UP * 0.9, Vector3.UP)
			prev = get_viewport().get_camera_3d()
			cam.make_current()
			view = ["side", "back", "side2", "front"][(n / 2) % 4]
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.resize(img.get_width() / 2, img.get_height() / 2)
		img.save_jpg("%s/fight_%03d_%s_%s.jpg" % [dir, n, view, pc.f.move if pc.f.move != "" else str(pc.f.state)], 0.8)
		if n % 2 == 1:
			cam.clear_current()
			if is_instance_valid(prev) and prev != cam:     # (back to his view: clear_current alone left none)
				prev.make_current()
		n += 1
		if n > 400:
			break
	cam.queue_free()


func _move_shots(dir: String, shoot := true) -> void:
	if shoot:
		DirAccess.make_dir_recursive_absolute(dir)
	pc.bot_attacks = false
	var cam := Camera3D.new()
	cam.fov = 45.0
	add_child(cam)
	var fill := OmniLight3D.new()                       # (the godown's light is behind them: from the side they're
	fill.light_energy = 2.2                             #  black shapes without a light by the camera)
	fill.omni_range = 7.0
	fill.visible = false
	add_child(fill)
	var mv: Dictionary = (load("res://scripts/combat/moves.gd") as GDScript).MOVES
	var list := ["Jab", "Cross", "Hook", "HookR", "JabR", "Uppercut", "FrontKick", "SideKick", "BodyKick", "LowKick"]
	var i := 0
	var waited := 0.0
	while not _done and (i < list.size() * 2 or not shoot):
		await get_tree().process_frame
		var kind: String = list[i % list.size()]
		waited += get_process_delta_time()
		if pc.target == null or not pc.f.ready_() or pc.f.stamina() < 35.0:
			continue
		var d: float = pc.target.body.global_position.distance_to(city.walker.global_position)
		if d > float(mv[kind]["reach"]) + 0.45 and waited < 6.0:
			continue
		if not pc.f.attack(kind):
			continue
		waited = 0.0
		var h := float(mv[kind]["hit"])
		while pc.f.move == kind and pc.f.t < h - 0.02:
			await get_tree().process_frame
		if not shoot:
			i += 1
			continue
		await RenderingServer.frame_post_draw          # (his own view first: what the player sees)
		var gimg := get_viewport().get_texture().get_image()
		gimg.resize(gimg.get_width() / 2, gimg.get_height() / 2)
		gimg.save_jpg("%s/game_%02d_%s.jpg" % [dir, i, kind], 0.85)
		var him: Vector3 = city.walker.global_position
		var other: Vector3 = pc.target.body.global_position
		var fwd := other - him
		fwd.y = 0.0
		fwd = fwd.normalized()
		var mid := (him + other) * 0.5
		var space: PhysicsDirectSpaceState3D = city.walker.get_world_3d().direct_space_state
		var ex: Array[RID] = [city.walker.get_rid(), pc.target.body.get_rid()]
		var at := mid + Vector3.UP * 3.0
		for sd: float in [1.0, -1.0, 0.7, -0.7]:            # (from his side; the other side if a wall's there)
			var dirv: Vector3 = fwd.cross(Vector3.UP) * sd + (-fwd * (1.0 - absf(sd)))
			var want: Vector3 = mid + dirv.normalized() * 2.6 + Vector3.UP * 1.35
			var rq := PhysicsRayQueryParameters3D.create(mid + Vector3.UP * 1.2, want)
			rq.exclude = ex
			if space.intersect_ray(rq).is_empty():
				at = want
				break
		cam.global_position = at
		cam.look_at(mid + Vector3.UP * 1.0, Vector3.UP)
		fill.global_position = at + Vector3.UP * 0.8
		fill.visible = true
		var prev := get_viewport().get_camera_3d()
		cam.make_current()
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.resize(img.get_width() / 2, img.get_height() / 2)
		img.save_jpg("%s/move_%02d_%s.jpg" % [dir, i, kind], 0.85)
		fill.visible = false
		print("FIGHTMOVE %s at t=%.3f hit=%.3f" % [kind, pc.f.t, h])
		cam.clear_current()
		if is_instance_valid(prev) and prev != cam:
			prev.make_current()
		i += 1
	pc.bot_attacks = true
	cam.queue_free()


func _fight_cam() -> void:
	var cam := Camera3D.new()
	cam.fov = 50.0
	add_child(cam)
	var fill := OmniLight3D.new()
	fill.light_energy = 2.0
	fill.omni_range = 7.0
	add_child(fill)
	var side := 1.0
	var pos := Vector3.ZERO
	var first := true
	while not _done:
		await get_tree().process_frame
		if city.walker == null:
			continue
		var him: Vector3 = city.walker.global_position
		var other: Vector3 = pc.target.body.global_position if pc.target else him + Vector3(0, 0, 1)
		var fwd := other - him
		fwd.y = 0.0
		if fwd.length() < 0.05:
			continue
		fwd = fwd.normalized()
		var mid := (him + other) * 0.5
		var space: PhysicsDirectSpaceState3D = city.walker.get_world_3d().direct_space_state
		var ex: Array[RID] = [city.walker.get_rid()]
		for m in men:
			ex.append(m.f.body.get_rid())
		var want := Vector3.ZERO
		for sd: float in [side, -side]:                 # (keep to one side; the other only if a wall's there)
			var w: Vector3 = mid + (fwd.cross(Vector3.UP) * sd * 0.94 - fwd * 0.34).normalized() * 3.0 + Vector3.UP * 1.45
			var rq := PhysicsRayQueryParameters3D.create(mid + Vector3.UP * 1.2, w)
			rq.exclude = ex
			if space.intersect_ray(rq).is_empty():
				want = w
				side = sd
				break
		if want == Vector3.ZERO:
			want = mid + Vector3.UP * 3.0 - fwd * 1.5
		pos = want if first else pos.lerp(want, 1.0 - exp(-get_process_delta_time() * 3.0))
		first = false
		cam.global_position = pos
		cam.look_at(mid + Vector3.UP * 1.0, Vector3.UP)
		fill.global_position = pos + Vector3.UP * 0.8
		if not cam.current:
			cam.make_current()
	cam.queue_free()
	fill.queue_free()


## May he come at Karthik now (his turn asked for): not while Karthik's down, not more than AT_ONCE together.
func may_attack(_ai) -> bool:
	if turns.size() >= AT_ONCE or not pc.f.alive() or pc.f.down():
		return false
	return turns.is_empty() or (Time.get_ticks_msec() - _turn_ms > JOIN_MS and pc.f.stamina() > 40.0)
	#  (the second joins a moment after, and only while he has his breath: winded, it's one at a time)


func has_turn(ai) -> bool:
	return ai in turns


func take_turn(ai) -> void:
	if not ai in turns:
		turns.append(ai)
		_turn_ms = Time.get_ticks_msec()
		ai.set_meta("turn_ms", _turn_ms)


func drop_turn(ai) -> void:
	turns.erase(ai)


## The second man held off only by Karthik's wind: he crowds in close instead (no rest in the ring for him).
func pressing() -> bool:
	return turns.size() == 1 and pc.f.stamina() <= 40.0


## Room for another to come at him (fewer than AT_ONCE on him now).
func turn_free() -> bool:
	return turns.size() < AT_ONCE


func _physics_process(dt: float) -> void:
	if _done or pc == null:
		return
	if pc.test:                                         # (testing: who's doing what, every 3 s, to find a stall)
		_dbg_t += dt
		if _dbg_t > 3.0:
			_dbg_t = 0.0
			var me: Vector3 = city.walker.global_position
			var parts := []
			for ai in men:
				if ai.f.alive():
					parts.append("%s:%s%s d=%.1f" % [ai.style, EnemyAI.E.keys()[ai.state], "*" if has_turn(ai) else "",
						ai.f.body.global_position.distance_to(me)])
			print("FIGHTDBG him %s state=%s down=%s tgt_d=%.1f turns=%d | %s" % [str(me.snapped(Vector3(0.1, 0.1, 0.1))),
				str(pc.f.state), str(pc.f.down()), pc.target.body.global_position.distance_to(me) if pc.target else -1.0,
				turns.size(), ", ".join(parts)])
	for ai in men:
		if has_turn(ai) and (not ai.f.alive() or Time.get_ticks_msec() - ai.get_meta("turn_ms", 0) > 6000):
			drop_turn(ai)                               # (down, or a turn held 6 s without a blow: given up)
			if ai.f.alive():
				ai._release(0.5)
		ai.tick(dt)
		ai.f.tick(dt)
		var b: CharacterBody3D = ai.f.body
		var v: Vector3 = ai.f.velocity()
		b.velocity.x = v.x
		b.velocity.z = v.z
		b.velocity.y = 0.0 if b.is_on_floor() else b.velocity.y - _gravity * dt
		b.move_and_slide()
		ai.f.after_move()


func _one_down(ai) -> void:
	drop_turn(ai)
	if city.life:                                       # (one fewer: he gets his breath a little)
		city.life.hurt = maxf(city.life.hurt - 6.0, 0.0)
	if pc:
		pc.f.spend(-20.0)
	var up := men.filter(func(m): return m.f.alive()).size()
	print("FIGHT one down (%d still up)" % up)
	if up <= 1 and _wave < waves.size():
		_next_wave()
	elif up == 0:
		_end(true)
	else:
		_slots()


func _end(won: bool) -> void:
	if _done:
		return
	_done = true
	turns.clear()
	for ai in men:                                      # (those still up stand off)
		ai.f.desired = Vector3.ZERO
	if pc and won and pc.f.alive():                     # (standing, the last of them down: his breath first)
		pc.f.relief()
		await get_tree().create_timer(2.5).timeout
	if pc:
		pc.disengage()
	print("FIGHT over: %s (hurt %.0f)" % ["he got out with it" if won else "they took the ledger", city.life.hurt if city.life else 0.0])
	finished.emit(won)
