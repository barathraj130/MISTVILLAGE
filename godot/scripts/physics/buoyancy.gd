extends Node
## Buoyancy for one RigidBody3D (the world-physics brief, stage 1): put it under the body. Whether the thing floats,
## how low it rides and how it settles come from its own mass against the water it pushes aside: never set by hand.
##
## The body's volume is split among `points` (its own frame; by default eight: four over its lower half, four over
## its upper half), each standing for an equal slice half the body's height. Every physics
## tick each point under the surface (water_physics.gd) pushes up with the weight of the water its share displaces,
## at its own place, so a tilted plank rights itself and a bottle lies on its side:
##     F = ρ_water · g · (V / n) · f        f = how much of that point's column is under: clamp(depth / height, 0, 1)
## and the water holds it back: drag ∝ the point's speed through the water (more across than along, a hull's way),
## and the body's turning damped while it's in. A body heavier than the water it can displace sinks; lighter, it floats
## with the share under water its density sets (wood ~0.6 under, a sealed bottle ~0.1); in between, partly.
##
## Approximations (said plainly): the body is its points, not its true shape; the surface's waves are water_physics.gd's
## sines, not the drawn shader's; no flow, no currents, no water filling a hull.

const WaterPhysics := preload("res://scripts/physics/water_physics.gd")
const Splash := preload("res://scripts/physics/splash.gd")

@export var volume := 0.0               # m³; 0: from the body's collision box
@export var points: PackedVector3Array = PackedVector3Array()
# the water holding it back, as rates (per second, × the body's mass: stable for a 30 g bottle and a 2 t boat alike,
# where a force per m/s would overshoot on the light ones): along its long axis, across it, and up and down (heave:
# water damps a floating thing's bobbing strongly, a few swings and it's still)
@export var drag := 0.6
@export var drag_side := 1.2
@export var drag_heave := 2.2
@export var angular_drag := 1.5         # angular damping added while in the water
var body: RigidBody3D
var under := 0.0                        # (0..1: the share of the volume under water, last tick)
var in_water := false
var entered_at := -1.0                  # (seconds, when it first touched the water: for a splash)
var _height := 0.2
var _size := Vector3.ONE                # (the collision box's size: its vertical extent follows the body's tilt)
var _base_ang_damp := 0.0
var last_lift := 0.0                    # (testing: the buoyant force last tick, N)
var _layers := 2                        # (graphics.gd buoy_points: 8 points in two layers, or 4 in one on Low)


func _ready() -> void:
	add_to_group("buoyant")                      # (phys_debug.gd draws its points)
	body = get_parent() as RigidBody3D
	if body == null:
		push_warning("buoyancy.gd: not under a RigidBody3D")
		return
	_base_ang_damp = body.angular_damp
	var box := _box()
	_size = box.size
	if volume <= 0.0:
		volume = box.size.x * box.size.y * box.size.z
	if points.is_empty() and int(load("res://scripts/graphics.gd").value("buoy_points")) <= 4:
		_layers = 1                              # (Low, stage 7: one layer of four, each standing for the full height)
	_height = maxf(box.size.y / float(_layers), 0.01)   # (each point stands for a slice: half the height, or all of it)
	if points.is_empty():                        # (two layers of four: the lower half and the upper half, each
		var c := box.get_center()                #  point in the middle of its quarter of its layer)
		for sy in ([-1.0, 1.0] if _layers == 2 else [0.0]):
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					points.append(c + Vector3(box.size.x * 0.25 * sx, box.size.y * 0.25 * sy, box.size.z * 0.25 * sz))


## The body's collision box in its own frame (the first CollisionShape3D's AABB), for its volume and default points.
func _box() -> AABB:
	for c in body.get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape:
			var s: Shape3D = (c as CollisionShape3D).shape
			var bb: AABB
			if s is BoxShape3D:
				bb = AABB(-(s as BoxShape3D).size * 0.5, (s as BoxShape3D).size)
			elif s is CylinderShape3D:
				var cy := s as CylinderShape3D
				bb = AABB(Vector3(-cy.radius, -cy.height * 0.5, -cy.radius), Vector3(cy.radius * 2, cy.height, cy.radius * 2))
			elif s is SphereShape3D:
				var r := (s as SphereShape3D).radius
				bb = AABB(Vector3(-r, -r, -r), Vector3(r, r, r) * 2.0)
			elif s is CapsuleShape3D:
				var cp := s as CapsuleShape3D
				bb = AABB(Vector3(-cp.radius, -cp.height * 0.5, -cp.radius), Vector3(cp.radius * 2, cp.height, cp.radius * 2))
			else:
				bb = s.get_debug_mesh().get_aabb()
			return (c as CollisionShape3D).transform * bb
	return AABB(Vector3(-0.25, -0.25, -0.25), Vector3(0.5, 0.5, 0.5))


## The volume a cylinder (or sphere) really has, not its box: set by whoever makes the body when it matters.
func set_volume(v: float) -> void:
	volume = v


func _physics_process(_dt: float) -> void:
	if body == null or body.freeze:
		return
	var n := points.size()
	var share := volume / float(n)
	var xf := body.global_transform
	# (each slice's height along the true vertical, from how the body lies now: a bottle on its side is as thick as
	#  it is wide, not half as long)
	var bn := xf.basis.orthonormalized()
	var ext := absf(bn.x.y) * _size.x + absf(bn.y.y) * _size.y + absf(bn.z.y) * _size.z
	_height = maxf(ext / float(_layers), 0.01)
	var total := 0.0
	var any := false
	var lift := 0.0
	# each point is a spring against the water: stiffness k = ρ·g·(its share)/(its slice's height). A very light thing
	# (a sealed bottle) floating a few millimetres deep is so stiff a physics tick overshoots and throws it clear: k is
	# kept so the point can't swing faster than half the tick rate allows (ω ≤ ticks/2), and its bobbing is damped
	# near critically for that k. So a 30 g bottle floats a little deeper than Archimedes' 2 % (an approximation);
	# anything over a few hundred grams is untouched by the cap.
	var m_pt := body.mass / float(n)
	var w_max := float(Engine.physics_ticks_per_second) * 0.5
	var k_full := WaterPhysics.WATER_DENSITY * WaterPhysics.G * share / _height
	var k := minf(k_full, m_pt * w_max * w_max)
	var w := sqrt(k / maxf(m_pt, 0.0001))
	var heave := maxf(drag_heave, 0.9 * w)
	for lp in points:
		var p := xf * lp
		var d := WaterPhysics.submerged(p - Vector3.UP * _height * 0.5)   # (from the slice's bottom: how much is in)
		if d == -INF or d <= 0.0:
			continue
		var f := clampf(d / _height, 0.0, 1.0)
		any = true
		total += f
		var up := minf(k * d, WaterPhysics.WATER_DENSITY * WaterPhysics.G * share)
		var off := p - xf.origin
		body.apply_force(Vector3.UP * up, off)
		# the water holding it back at that point: along the body's long axis less, across it more
		var v := body.linear_velocity + body.angular_velocity.cross(off)
		var vy := Vector3.UP * v.y
		var vh := v - vy
		var ax := xf.basis.x.normalized()
		var along := ax * vh.dot(ax)
		var across := vh - along
		var m := body.mass / float(n)
		body.apply_force(-(along * drag + across * drag_side + vy * heave) * m * maxf(f, 0.25), off)
		lift += up
	under = total / float(n)
	last_lift = lift
	body.angular_damp = _base_ang_damp + angular_drag * under
	if any and not in_water:
		entered_at = float(Time.get_ticks_msec()) / 1000.0
		var vin := -body.linear_velocity.y                # (stage 4: falling in throws water up, more the faster and heavier)
		if vin > 0.8 and body.is_inside_tree():
			var top := WaterPhysics.surface_at(xf.origin)
			if not is_nan(top):
				Splash.burst(body.get_parent(), Vector3(xf.origin.x, top, xf.origin.z), clampf(vin / 6.0 * sqrt(body.mass / 5.0), 0.15, 1.0))
				Splash.ring(body.get_parent(), Vector3(xf.origin.x, top, xf.origin.z), clampf(0.4 + body.mass * 0.03, 0.4, 1.6))
	in_water = any
