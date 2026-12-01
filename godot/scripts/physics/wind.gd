extends Node3D
## Wind (the world-physics brief, stage 6): one wind for the city, from the weather, felt by what it would move.
##   the wind     its speed (m/s) by the weather (clear 2, cloudy 4, mist 1, rain 7) in gusts (a slow swell and a
##                quicker flutter on it, ±40 %), its direction turning slowly through the day; Wind.now() for anyone.
##   water        the tanks' small waves follow it (water_physics.gd wave_height, wind_dir): calm on a still morning,
##                a chop in the monsoon wind; floating things bob with them (buoyancy.gd)
##   light things a movable thing out in the street (physics_profiles.gd's, lighter than 4 kg) feels the air's drag:
##                F = ½·ρ·Cd·A·|w − v|·(w − v), its area from its size; a bottle rolls, a bucket slides on, a carton
##                tips in a gust; a crate doesn't. Not indoors (city.indoors).
##   leaves       in a breeze over 3 m/s, dry leaves drift down round him, carried along with it (a few dozen,
##                cheap CPU particles round the camera), more the stronger it blows; none in the rain (they're stuck down).
## The trees' own sway is their shaders' (veg_*.glb) as before.
## Approximations: the wind is the same everywhere in the city (no shelter behind buildings, no funnelling down a
## street); a thing's area is its box's side; leaves fall everywhere, not only under trees.

const WaterPhysics := preload("res://scripts/physics/water_physics.gd")
const AIR := 1.2                       # kg/m³
const BY_WEATHER := {"clear": 2.0, "cloudy": 4.0, "mist": 1.0, "rain": 7.0}

static var speed := 2.0                # m/s now (gusts in it)
static var dir := Vector2(1, 0.3).normalized()

var city
var _t := 0.0
var _base := 2.0
var _leaves: CPUParticles3D
var _scan_t := 0.0
var _light: Array = []                 # the light movables near him (rigid bodies)
var override := -1.0                   # (testing: a fixed wind, m/s)


static func now() -> Vector3:
	return Vector3(dir.x, 0, dir.y) * speed


func _ready() -> void:
	_leaves = CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.06, 0.04)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.42, 0.18)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	q.material = m
	_leaves.mesh = q
	_leaves.amount = 60
	_leaves.lifetime = 6.0
	_leaves.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_leaves.emission_box_extents = Vector3(18, 2, 18)
	_leaves.gravity = Vector3(0, -0.8, 0)              # (a leaf flutters down slowly)
	_leaves.angular_velocity_min = -180.0
	_leaves.angular_velocity_max = 180.0
	_leaves.local_coords = false
	_leaves.emitting = false
	add_child(_leaves)


func _process(dt: float) -> void:
	if city == null or city.fines == null:
		return
	var sim = city.fines.sim
	_t += dt
	var want := float(BY_WEATHER.get(str(sim.weather), 2.0))
	_base = move_toward(_base, want, dt * 0.2)           # (the weather's wind comes and goes over a few seconds)
	var gust := 1.0 + 0.3 * sin(_t * 0.35) + 0.12 * sin(_t * 1.7 + 1.3)
	speed = override if override >= 0.0 else _base * gust
	var a := float(sim.minute) / 1440.0 * TAU * 0.25 + 0.4   # (turning slowly through the day)
	dir = Vector2(cos(a), sin(a))
	WaterPhysics.wind_dir = dir
	WaterPhysics.wave_height = clampf(0.008 * speed, 0.005, 0.12)
	# leaves round the camera
	var cam := get_viewport().get_camera_3d()
	var leafy: bool = speed > 3.0 and float(sim.wx.get("rain", 0.0)) < 0.3 and not city.indoors and cam != null
	_leaves.emitting = leafy
	if leafy:
		_leaves.global_position = cam.global_position + Vector3.UP * 6.0
		var want_n := int(load("res://scripts/graphics.gd").value("leaves"))   # (stage 7: by the preset)
		if _leaves.amount != want_n:
			_leaves.amount = want_n
		var w := now()
		_leaves.direction = w.normalized() if w.length() > 0.01 else Vector3.DOWN
		_leaves.spread = 25.0
		_leaves.initial_velocity_min = speed * 0.5
		_leaves.initial_velocity_max = speed * 0.9


func _physics_process(dt: float) -> void:
	if city == null or city.indoors:
		return
	_scan_t -= dt
	if _scan_t <= 0.0:
		_scan_t = 2.0
		_light.clear()
		var me: Node3D = city.walker if city.walker else city.car
		if me:
			for n in get_tree().get_nodes_in_group("light_movable"):
				if n is RigidBody3D and is_instance_valid(n) and (n as Node3D).global_position.distance_to(me.global_position) < 60.0:
					_light.append(n)
	var w := now()
	for rb in _light:
		var b := rb as RigidBody3D
		if not is_instance_valid(b):
			continue
		var rel := w - Vector3(b.linear_velocity.x, 0, b.linear_velocity.z)
		if not b.has_meta("area"):                            # (its face to the wind: its box's largest side)
			var ar := 0.05
			for c in b.get_children():
				if c is CollisionShape3D and (c as CollisionShape3D).shape:
					var sz: Vector3 = (c as CollisionShape3D).shape.get_debug_mesh().get_aabb().size
					ar = maxf(sz.x * sz.y, maxf(sz.z * sz.y, sz.x * sz.z))
					break
			b.set_meta("area", ar)
		var area := float(b.get_meta("area", 0.05))
		var f := rel * rel.length() * 0.5 * AIR * 1.1 * area
		if f.length() > b.mass * 9.81 * 0.05:                # (a breeze that can't overcome it leaves it asleep)
			b.sleeping = false
			b.apply_central_force(f)
