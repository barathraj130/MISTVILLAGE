extends Node3D
## The physics, made visible (the world-physics brief, stage 7): --physdebug, or F7 to toggle. Drawn each frame,
## on top of the scene, near him (within 80 m):
##   water       each water body's outline at its level (blue; a flooded dip cyan, its depth written)
##   floating    each buoyant thing's points (yellow: under the surface; grey: in the air)
##   wheels      his vehicle's wheels: where each touches (red), the way it's going, and its grip
##   wind        an arrow over him, its length the wind's speed
##   readout     the wind, the roads' wet, the ground under his feet and tyres, the water at his feet and wheels,
##               aquaplaning, the engine (running or drowned), the physics frame's cost
## Costs nothing when off (not processing).

const WaterPhysics := preload("res://scripts/physics/water_physics.gd")
const Wind := preload("res://scripts/physics/wind.gd")

var city
var on := false
var _mesh: ImmediateMesh
var _mi: MeshInstance3D
var _label: Label
var _f7 := false


func _ready() -> void:
	_mesh = ImmediateMesh.new()
	_mi = MeshInstance3D.new()
	_mi.mesh = _mesh
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.no_depth_test = true
	_mi.material_override = m
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mi)
	var layer := CanvasLayer.new()
	layer.layer = 40
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(16, 120)
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_color", Color(1, 1, 0.85))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_label.add_theme_constant_override("outline_size", 5)
	layer.add_child(_label)
	set_on("--physdebug" in OS.get_cmdline_user_args())


func set_on(v: bool) -> void:
	on = v
	_mi.visible = v
	_label.visible = v


func _process(_dt: float) -> void:
	var k := Input.is_key_pressed(KEY_F7)
	if k and not _f7:
		set_on(not on)
	_f7 = k
	if not on or city == null:
		return
	var me: Node3D = city.walker if city.walker else city.car
	if me == null:
		return
	var at := me.global_position
	_mesh.clear_surfaces()
	_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	# water
	for b in WaterPhysics._bodies:
		var box: Rect2 = b["box"]
		if box.get_center().distance_to(Vector2(at.x, at.z)) > 80.0 + box.size.length() * 0.5:
			continue
		var col := Color(0.2, 1.0, 1.0) if b.get("flood", false) else Color(0.25, 0.5, 1.0)
		var poly: PackedVector2Array = b["poly"]
		var y := float(b["level"]) + 0.02
		for i in poly.size():
			var p: Vector2 = poly[i]
			var q: Vector2 = poly[(i + 1) % poly.size()]
			_line(Vector3(p.x, y, p.y), Vector3(q.x, y, q.y), col)
	# floating things
	for bn in get_tree().get_nodes_in_group("buoyant"):
		var bu := bn as Node
		var body: RigidBody3D = bu.get("body")
		if body == null or not is_instance_valid(body) or body.global_position.distance_to(at) > 80.0:
			continue
		for lp in bu.get("points"):
			var p: Vector3 = body.global_transform * (lp as Vector3)
			var under := WaterPhysics.submerged(p) > 0.0
			_cross(p, 0.04, Color(1, 0.9, 0.1) if under else Color(0.6, 0.6, 0.6))
	# wheels
	var car = city.car
	if car and city.walker == null:
		for w in car._wheels:
			var vw := w as VehicleWheel3D
			var cp: Vector3 = vw.get_contact_point() if vw.is_in_contact() else vw.global_position - Vector3.UP * vw.wheel_radius
			_cross(cp, 0.12, Color(1, 0.2, 0.15) if vw.is_in_contact() else Color(0.5, 0.2, 0.2))
			_line(cp, cp + car.linear_velocity * 0.15, Color(1, 0.5, 0.4))
	# wind
	var w3 := Wind.now()
	var top := at + Vector3.UP * 2.6
	_line(top, top + w3 * 0.4, Color(1, 1, 1))
	_mesh.surface_end()
	# the readout
	var sim = city.fines.sim
	var lines: Array = ["PHYSICS (F7)", "wind %.1f m/s · roads wet %.0f %% · waves %.0f mm" % [Wind.speed, float(sim.wet) * 100.0, WaterPhysics.wave_height * 1000.0]]
	if city.walker:
		var gw = city.walker.get("gait")
		lines.append("on foot: ground %s · water at his feet %.2f m" % [str(gw.surface) if gw else "?", float(city.walker.get("water_depth"))])
	elif car:
		lines.append("%s: tyres on %s, grip ×%.2f · water %.2f m · aquaplaning %.2f · engine %s" % [str(car.vehicle), str(car.surface),
			float(car._surface_grip) * float(car._wet_grip()), float(car.water_depth), float(car.aqua), "DROWNED" if car.water_stalled else "running"])
	var fl = city.get_node_or_null("Floods")
	if fl:
		var wet_dips := 0
		for key in fl.dips:
			if float(fl.dips[key]["level"]) > 0.02:
				wet_dips += 1
		lines.append("road dips known %d, flooded %d" % [fl.dips.size(), wet_dips])
	lines.append("physics frame %.1f ms · %d fps" % [Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Engine.get_frames_per_second()])
	_label.text = "\n".join(lines)


func _line(a: Vector3, b: Vector3, c: Color) -> void:
	_mesh.surface_set_color(c)
	_mesh.surface_add_vertex(a)
	_mesh.surface_set_color(c)
	_mesh.surface_add_vertex(b)


func _cross(p: Vector3, s: float, c: Color) -> void:
	_line(p - Vector3(s, 0, 0), p + Vector3(s, 0, 0), c)
	_line(p - Vector3(0, s, 0), p + Vector3(0, s, 0), c)
	_line(p - Vector3(0, 0, s), p + Vector3(0, 0, s), c)
