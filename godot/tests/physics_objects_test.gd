extends SceneTree
## (testing) World physics, stage 4: things as things (scripts/world/physics_profiles.gd, scripts/physics/impacts.gd).
##   stacking   three crates stacked: after 4 s, still a stack (no sliding off, no creeping, at rest)
##   falling    (it lands at about 4.8 m/s: √(2 g 1.2), as it should, not slowed by damping) a crate, a steel pot, a bucket, a bottle, a brick and a carton dropped from 1.2 m onto a tiled floor:
##              each lands, is heard (impacts.gd: a hit, its strength), comes to rest, stays on the floor
##   pushed     a chair shoved at 3 m/s into a wall: it stops at the wall, heard
##   walker     (light and heavy as they are) eight things, 0.5 kg to 50 kg, each pushed by a man walking at 1.3 m/s for
##              2 s (physics_profiles.gd push: momentum, his strength growing as he leans in): a light thing goes with
##              him, never faster than a kick (1.25 x his pace); a crate, a drum, a gas cylinder slide; a 50 kg rice sack
##              doesn't move
##   bounce     dropped from 1 m: plastic comes back up off the tiles, steel hops, stone and card barely
## One PHYSOBJ line per check, PASS or FAIL. Pictures with --out=DIR.
##   godot --path . --audio-driver Dummy --script tests/physics_objects_test.gd -- [--out=DIR]

const Profiles := preload("res://scripts/world/physics_profiles.gd")

var out := ""
var world: Node3D
var fails := 0


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.get_slice("=", 1)
			DirAccess.make_dir_recursive_absolute(out)
	world = Node3D.new()
	root.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.6, 0.64, 0.7)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.85, 0.9)
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-55), deg_to_rad(30), 0)
	sun.shadow_enabled = true
	world.add_child(sun)
	_static(Vector3(14, 0.2, 10), Vector3(0, -0.1, 0), Color(0.75, 0.72, 0.66))       # the floor (tiles)
	_static(Vector3(0.3, 2.0, 10), Vector3(6.0, 1.0, 0), Color(0.85, 0.82, 0.76))     # a wall
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.position = Vector3(0.5, 2.6, 7.5)
	cam.look_at(Vector3(0.5, 0.6, 0))
	cam.make_current()
	root.size = Vector2i(1280, 720)
	_run.call_deferred()


func _static(size: Vector3, at: Vector3, col: Color) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	mi.material_override = m
	sb.add_child(mi)
	world.add_child(sb)
	sb.position = at


func _thing(kind: String, size: Vector3, at: Vector3, col: Color, cyl := false) -> RigidBody3D:
	var rb := RigidBody3D.new()
	var cs := CollisionShape3D.new()
	var mi := MeshInstance3D.new()
	if cyl:
		var c := CylinderShape3D.new()
		c.radius = size.x * 0.5
		c.height = size.y
		cs.shape = c
		var cm := CylinderMesh.new()
		cm.top_radius = c.radius
		cm.bottom_radius = c.radius
		cm.height = c.height
		mi.mesh = cm
	else:
		var b := BoxShape3D.new()
		b.size = size
		cs.shape = b
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	mi.material_override = m
	rb.add_child(cs)
	rb.add_child(mi)
	Profiles.apply(rb, kind)
	world.add_child(rb)
	rb.position = at
	rb.set_meta("kind", kind)
	return rb


func _ok(what: String, ok: bool, detail: String) -> void:
	if not ok:
		fails += 1
	print("PHYSOBJ %s %s: %s" % ["PASS" if ok else "FAIL", what, detail])


func _wait(s: float) -> void:
	var t := 0.0
	while t < s:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second


func _shot(name: String) -> void:
	if out == "":
		return
	for i in 3:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [out, name], 0.88)


func _run() -> void:
	# stacking: three crates
	var stack: Array = []
	for i in 3:
		stack.append(_thing("crate", Vector3(0.5, 0.4, 0.5), Vector3(-4.0, 0.2 + i * 0.41, 0.0), Color(0.6, 0.42, 0.22)))
	# falling: six things from 1.2 m
	var drops := [["crate", Vector3(0.5, 0.4, 0.5), false, Color(0.6, 0.42, 0.22)], ["pot", Vector3(0.24, 0.16, 0.24), true, Color(0.8, 0.8, 0.82)],
		["bucket", Vector3(0.3, 0.3, 0.3), true, Color(0.2, 0.45, 0.8)], ["bottle", Vector3(0.08, 0.25, 0.08), true, Color(0.4, 0.75, 0.9)],
		["brick", Vector3(0.23, 0.075, 0.11), false, Color(0.7, 0.3, 0.2)], ["box", Vector3(0.4, 0.3, 0.3), false, Color(0.75, 0.6, 0.4)]]
	var fallen: Array = []
	for i in drops.size():
		var d: Array = drops[i]
		var rb := _thing(str(d[0]), d[1], Vector3(-2.2 + i * 0.9, 1.2 + (d[1] as Vector3).y * 0.5, 0.0), d[3], d[2])
		rb.rotation = Vector3(0.2, 0.4 * i, 0.15)
		fallen.append(rb)
	# pushed: a chair at the wall
	var chair := _thing("chair", Vector3(0.45, 0.85, 0.45), Vector3(3.5, 0.43, 1.5), Color(0.75, 0.1, 0.08))
	await _wait(0.3)
	await _shot("1_falling")
	await _wait(0.4)
	chair.linear_velocity = Vector3(4.0, 0, 0)
	await _wait(4.0)
	await _shot("2_settled")
	# stacking held?
	var still := true
	var slid := 0.0
	for i in 3:
		var rb: RigidBody3D = stack[i]
		slid = maxf(slid, Vector2(rb.position.x + 4.0, rb.position.z).length())
		if rb.linear_velocity.length() > 0.02 or absf(rb.position.y - (0.2 + i * 0.41)) > 0.05:
			still = false
	_ok("three crates stacked", still and slid < 0.05, "the most any slid %.3f m; top crate at %.2f m (built at %.2f), its speed %.3f m/s" % [slid, (stack[2] as RigidBody3D).position.y, 0.2 + 2 * 0.41, (stack[2] as RigidBody3D).linear_velocity.length()])
	for rb in fallen:
		var im: Node = rb.get_node("Impacts")
		var on_floor: bool = rb.position.y > 0.0 and rb.position.y < 0.4
		var resting: bool = rb.linear_velocity.length() < 0.05
		_ok("%s dropped from 1.2 m" % rb.get_meta("kind"), on_floor and resting and int(im.count) >= 1 and float(im.strongest) > 3.5,
			"%d hits heard, the hardest %.1f m/s (%s), on the floor at y %.2f, %s" % [int(im.count), float(im.strongest), str(im.material), rb.position.y, "at rest" if resting else "still moving %.2f m/s" % rb.linear_velocity.length()])
	var cim: Node = chair.get_node("Impacts")
	_ok("chair shoved at 4 m/s at the wall", chair.position.x < 5.85 and chair.position.x > 4.5 and int(cim.count) >= 1,
		"stopped at x %.2f (the wall's face at 5.85), %d hits heard, the hardest %.1f m/s" % [chair.position.x, int(cim.count), float(cim.strongest)])
	for rb in stack + fallen + [chair]:
		(rb as Node).queue_free()
	await _wait(0.1)
	await _walker()
	await _bounce()
	print("PHYSOBJ done: %d failed" % fails)
	quit()


func _walker() -> void:
	var things := [["bottle", Vector3(0.08, 0.25, 0.08), true], ["bucket", Vector3(0.3, 0.3, 0.3), true],
		["box", Vector3(0.4, 0.3, 0.3), false], ["chair", Vector3(0.45, 0.85, 0.45), false], ["crate", Vector3(0.5, 0.4, 0.5), false],
		["drum", Vector3(0.55, 0.85, 0.55), true], ["gas_cylinder", Vector3(0.32, 0.9, 0.32), true], ["sack", Vector3(0.6, 0.35, 0.45), false]]
	var bodies: Array = []
	for i in things.size():
		var t: Array = things[i]
		var sz: Vector3 = t[1]
		bodies.append(_thing(str(t[0]), sz, Vector3(-6.2, sz.y * 0.5 + 0.005, -4.4 + i * 1.15), Color(0.5, 0.55, 0.6), t[2]))
	await _wait(0.6)                                       # (settled on the floor)
	var x0: Array = []
	var top: Array = []
	var t1: Array = []                                    # when it first reached 1 m/s
	for rb in bodies:
		x0.append((rb as RigidBody3D).global_position.x)
		top.append(0.0)
		t1.append(-1.0)
	var pace := 1.3
	var dt := 1.0 / Engine.physics_ticks_per_second
	var lean := 0.0
	while lean < 2.0:
		for k in bodies.size():
			var rb: RigidBody3D = bodies[k]
			var sz: Vector3 = (things[k] as Array)[1]
			Profiles.push(rb, Vector3(1, 0, 0), pace, lean, dt, rb.global_position + Vector3(-sz.x * 0.5, -sz.y * 0.2, 0.0))
			top[k] = maxf(float(top[k]), rb.linear_velocity.x)
			if float(t1[k]) < 0.0 and rb.linear_velocity.x >= 1.0:
				t1[k] = lean
		await physics_frame
		lean += dt
	await _wait(1.0)                                       # (then he stops: it slides to rest on the floor's friction)
	for k in bodies.size():
		var rb: RigidBody3D = bodies[k]
		var kind := str((things[k] as Array)[0])
		var moved := rb.global_position.x - float(x0[k])
		var fast := float(top[k])
		var ok := false
		if kind == "sack":
			ok = moved < 0.03
		elif rb.mass < 2.0:
			ok = moved > 2.0 and fast <= pace * 1.25 + 0.15 and fast >= pace * 0.9
		else:
			ok = moved > 0.6 and fast <= pace + 0.15
		_ok("%s (%.1f kg) pushed by a walker at %.1f m/s for 2 s" % [kind, rb.mass, pace], ok,
			"moved %.2f m, its fastest %.2f m/s%s" % [moved, fast, " (too heavy for one man: as it should be)" if kind == "sack" and ok else ""])
		rb.queue_free()
	var st := {}
	for k in bodies.size():
		st[str((things[k] as Array)[0])] = float(t1[k])
	_ok("heavier loads take longer to get going", st["bottle"] < st["box"] and st["box"] <= st["chair"] and st["chair"] < st["crate"] and st["crate"] < st["drum"],
		"seconds to 1 m/s: bottle %.2f, bucket %.2f, box %.2f, chair %.2f, crate %.2f, drum %.2f, gas cylinder %.2f; the sack never" % [st["bottle"], st["bucket"], st["box"], st["chair"], st["crate"], st["drum"], st["gas_cylinder"]])
	await _wait(0.1)


func _bounce() -> void:
	var drops := [["bottle", Vector3(0.08, 0.25, 0.08), true], ["pot", Vector3(0.24, 0.16, 0.24), true],
		["brick", Vector3(0.23, 0.075, 0.11), false], ["box", Vector3(0.4, 0.3, 0.3), false]]
	var bodies: Array = []
	for i in drops.size():
		var d: Array = drops[i]
		var sz: Vector3 = d[1]
		var rb := _thing(str(d[0]), sz, Vector3(-2.0 + i * 1.2, 1.0 + sz.y * 0.5, 2.5), Color(0.6, 0.6, 0.6), d[2])
		bodies.append(rb)
	var low: Array = []
	var back: Array = []
	var hit: Array = []
	for rb in bodies:
		low.append(99.0)
		back.append(0.0)
		hit.append(false)
	var t := 0.0
	while t < 1.4:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		for k in bodies.size():
			var rb: RigidBody3D = bodies[k]
			var y := rb.global_position.y
			if not hit[k] and rb.linear_velocity.y > 0.05 and y < 0.5:
				hit[k] = true                              # (the first contact: on its way back up)
			if hit[k]:
				low[k] = minf(float(low[k]), y)
				back[k] = maxf(float(back[k]), y - float(low[k]))
	var res := {}
	for k in bodies.size():
		res[str((drops[k] as Array)[0])] = float(back[k]) * 100.0
	_ok("bounce by material, dropped from 1 m", res["bottle"] > res["brick"] and res["bottle"] > res["box"] and res["pot"] > res["brick"],
		"plastic bottle %.1f cm, steel pot %.1f cm, brick %.1f cm, carton %.1f cm back up" % [res["bottle"], res["pot"], res["brick"], res["box"]])
