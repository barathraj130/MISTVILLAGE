extends SceneTree
## (testing) Water physics, stage 1 (the world-physics brief): things dropped into a pool float or sink by their own
## density (scripts/physics/buoyancy.gd on each, scripts/physics/water_physics.gd for the water), measured against what
## Archimedes says: a body floats with the share of it under water that its density over water's gives (wood 600 →
## 60 % under), and sinks when that share would be over 1. Then a crate lifted out and dropped back (leaving and
## entering the water), and the waves turned up (bobbing). Pictures from the side; one "PHYSWATER" line per check.
##   godot --path . --audio-driver Dummy --script tests/physics_water_test.gd -- --out=DIR

const WaterPhysics := preload("res://scripts/physics/water_physics.gd")
const Buoyancy := preload("res://scripts/physics/buoyancy.gd")

var out := ""
var world: Node3D
var cam: Camera3D
var things: Array = []                   # [name, body, density, expected share under, height]


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(out)
	world = Node3D.new()
	root.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.6, 0.66, 0.72)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.85, 0.9)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(30), 0)
	sun.shadow_enabled = true
	world.add_child(sun)
	# the pool: a 10 x 10 m basin, its floor 2 m under the water, the water's surface at y = 0
	_static_box(Vector3(14, 0.4, 14), Vector3(0, -2.2, 0), Color(0.45, 0.42, 0.38))
	for s in [[Vector3(14, 3, 2), Vector3(0, -0.5, -6)], [Vector3(14, 3, 2), Vector3(0, -0.5, 6)], [Vector3(2, 3, 10), Vector3(-6, -0.5, 0)], [Vector3(2, 3, 10), Vector3(6, -0.5, 0)]]:
		_static_box(s[0], s[1], Color(0.6, 0.58, 0.55))
	WaterPhysics.clear()
	WaterPhysics.add(PackedVector2Array([Vector2(-5, -5), Vector2(5, -5), Vector2(5, 5), Vector2(-5, 5)]), 0.0)
	WaterPhysics.register(WaterPhysics._bodies, func(_x, _z): return -2.0)
	WaterPhysics.wave_height = 0.0
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.2, 0.45, 0.6, 0.45)
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var wp := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(10, 10)
	wp.mesh = pm
	wp.material_override = wm
	world.add_child(wp)
	# the things: their real densities (kg/m³), boxes or a cylinder (the bottle: sealed, mostly air)
	_thing("wood crate", Vector3(0.5, 0.3, 0.5), 600.0, Vector3(-3, 1.5, 0), Color(0.6, 0.42, 0.22))
	_thing("ice-like block", Vector3(0.4, 0.4, 0.4), 900.0, Vector3(-1, 1.5, 0), Color(0.85, 0.92, 0.95))
	_thing("plastic bottle", Vector3(0.08, 0.25, 0.08), 0.0, Vector3(1, 1.5, 0), Color(0.3, 0.7, 0.9), true)
	_thing("steel bar", Vector3(0.4, 0.05, 0.05), 7850.0, Vector3(3, 1.5, 0), Color(0.55, 0.57, 0.6))
	cam = Camera3D.new()
	world.add_child(cam)
	cam.position = Vector3(0, 1.1, 4.3)
	root.size = Vector2i(1280, 720)
	_run.call_deferred()


func _static_box(size: Vector3, at: Vector3, col: Color) -> void:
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


func _thing(nm: String, size: Vector3, density: float, at: Vector3, col: Color, bottle := false) -> void:
	var rb := RigidBody3D.new()
	var cs := CollisionShape3D.new()
	var mi := MeshInstance3D.new()
	var vol := size.x * size.y * size.z
	if bottle:                                         # (a 1-litre-ish bottle, sealed: 30 g of plastic round air)
		var cy := CylinderShape3D.new()
		cy.radius = size.x * 0.5
		cy.height = size.y
		cs.shape = cy
		var cm := CylinderMesh.new()
		cm.top_radius = cy.radius
		cm.bottom_radius = cy.radius
		cm.height = cy.height
		mi.mesh = cm
		vol = PI * cy.radius * cy.radius * cy.height
		rb.mass = 0.03 + 0.0                          # (the air inside weighs almost nothing)
		density = rb.mass / vol
	else:
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		rb.mass = density * vol
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	mi.material_override = m
	rb.add_child(cs)
	rb.add_child(mi)
	rb.can_sleep = false
	world.add_child(rb)
	rb.position = at                                   # (the world sits at the origin: not in the tree yet)
	rb.rotation = Vector3(0.15, 0.3, 0.1)              # (dropped a little crooked: it should right itself)
	var bu := Buoyancy.new()
	rb.add_child(bu)
	bu.set_volume(vol)
	things.append([nm, rb, density, minf(density / WaterPhysics.WATER_DENSITY, 1.0), size.y, bu, size])


func _shot(name: String) -> void:
	for f in 3:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [out, name], 0.88)


func _wait(s: float) -> void:
	var t := 0.0
	while t < s:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second


func _run() -> void:
	cam.look_at(Vector3(0, -0.15, 0), Vector3.UP)
	cam.make_current()
	await _wait(0.6)
	await _shot("1_entering")
	var bt: RigidBody3D = things[2][1]
	for k in 14:                                       # (the bottle's way, every half second)
		await _wait(0.5)
		print("PHYSWATER bottle at %.1f s: y %.3f, speed %.2f, in the water %s, under %.2f" % [1.1 + k * 0.5, bt.global_position.y, bt.linear_velocity.length(), things[2][5].in_water, things[2][5].under])
	await _shot("2_settled")
	for th in things:
		var rb: RigidBody3D = th[1]
		var h: float = th[4]
		var exp: float = th[3]
		var up := rb.global_basis.y.normalized()
		var tilt := rad_to_deg(acos(clampf(absf(up.dot(Vector3.UP)), 0.0, 1.0)))
		var bn := rb.global_basis.orthonormalized()          # (its vertical thickness as it lies: on its side, a
		var sz: Vector3 = th[6]                              #  bottle's is its width)
		var vh := absf(bn.x.y) * sz.x + absf(bn.y.y) * sz.y + absf(bn.z.y) * sz.z
		var share := clampf((0.0 - (rb.global_position.y - vh * 0.5)) / vh, 0.0, 1.0)   # (the share below y 0)
		var on_floor := rb.global_position.y < -1.9 + h
		var verdict := ""
		if exp >= 1.0:
			verdict = "sank to the bottom" if on_floor else "SHOULD HAVE SUNK (y %.2f)" % rb.global_position.y
		else:
			verdict = "floats, %.0f %% under (Archimedes: %.0f %%), %s" % [share * 100.0, exp * 100.0, "within 5 points" if absf(share - exp) < 0.05 else "OFF BY %.0f points" % (absf(share - exp) * 100.0)]
		print("PHYSWATER %-15s density %5.0f kg/m3: %s; tilt %.0f deg, still moving %.2f m/s; lift %.1f N against its weight %.1f N" % [th[0], th[2], verdict, tilt, rb.linear_velocity.length(), float(th[5].last_lift), rb.mass * 9.81])
	# leaving and entering: the crate lifted clear out and let fall back in
	var crate: RigidBody3D = things[0][1]
	var bu: Node = things[0][5]
	crate.global_position = Vector3(-3, 1.2, 0)
	crate.linear_velocity = Vector3.ZERO
	await _wait(0.1)
	var out_now: bool = not bu.in_water
	await _wait(0.6)
	await _shot("3_reentering")
	await _wait(0.4)
	var back_in: bool = bu.in_water
	print("PHYSWATER crate lifted out (in the water: %s), dropped back (in the water: %s)" % [not out_now, back_in])
	# the waves up: things bob, their height over the surface following it (after the crate has settled again)
	await _wait(5.0)
	WaterPhysics.wave_height = 0.1
	await _wait(1.0)
	var ys: Array = []
	for f in 180:
		await physics_frame
		ys.append(crate.global_position.y)
	ys.sort()
	print("PHYSWATER waves 0.1 m: the crate bobs %.0f mm top to bottom" % ((float(ys[-1]) - float(ys[0])) * 1000.0))
	await _shot("4_waves")
	print("PHYSWATER done")
	WaterPhysics.clear()          # (its ground is a lambda bound to this SceneTree: left in a static it outlived the
	quit()                        #  engine's servers and the run aborted on quit, "recursive_mutex lock failed")
