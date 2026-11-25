extends RefCounted
## Splashes and rings on water (the world-physics brief, stage 1): one place for what anything meeting water shows.
##   Splash.burst(parent, at, strength)   a burst of droplets thrown up and falling back (stepping in, a tyre at
##                                        speed, something dropped in): strength 0..1 sets how many and how high
##   Splash.ring(parent, at, size)        a ring spreading out on the surface and fading (wading, a floating thing
##                                        knocked): size the ring's final radius, m
## Both free themselves; a handful at once at most (each caller spaces them). Cheap: CPU particles, one mesh.

static var _drop_mat: StandardMaterial3D
static var _ring_mesh: TorusMesh


static func burst(parent: Node, at: Vector3, strength := 0.5) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	if _drop_mat == null:
		_drop_mat = StandardMaterial3D.new()
		_drop_mat.albedo_color = Color(0.85, 0.9, 0.95, 0.7)
		_drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_drop_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.03, 0.03)
	q.material = _drop_mat
	p.mesh = q
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = int(lerpf(12.0, 60.0, clampf(strength, 0.0, 1.0)))
	p.lifetime = 0.9
	p.direction = Vector3.UP
	p.spread = 35.0
	p.initial_velocity_min = 1.2 * (0.6 + strength)
	p.initial_velocity_max = 2.6 * (0.6 + strength)
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	p.get_tree().create_timer(1.4).timeout.connect(p.queue_free)


static func ring(parent: Node, at: Vector3, size := 0.6) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	if _ring_mesh == null:
		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.92
		_ring_mesh.outer_radius = 1.0
		_ring_mesh.rings = 24
		_ring_mesh.ring_segments = 4
	var mi := MeshInstance3D.new()
	mi.mesh = _ring_mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.9, 0.95, 1.0, 0.45)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = at + Vector3.UP * 0.01
	mi.scale = Vector3(0.15, 0.02, 0.15)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(size, 0.02, size), 1.1).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, 1.1)
	tw.chain().tween_callback(mi.queue_free)
