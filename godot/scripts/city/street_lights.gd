extends Node3D
## The street lamps' real light (the user, 2026-12-26: "fix the street lights, is very dark"). Each lamp of the city is
## a drawn head with a painted pool under it; the road, the walls and the people beside it stayed black. The nearest
## few get a real downlight: a fixed set of spotlights, no shadows (cheap), moved from lamp to lamp as he goes, each
## fading in and out so none pops. How many: graphics.gd "lamps".
## Where the lamps are: the pools under them (city_streamer.gd, the group "lamp_pools").

const Graphics := preload("res://scripts/graphics.gd")
const UP := 7.6                      # the head over its pool
const FAR := 95.0                    # lamps further off keep their painted pool only
const ENERGY := 15.0

var city
var _lights: Array = []              # SpotLight3D
var _at: Array = []                  # the lamp each stands at (Vector3.INF: none)
var _want: Array = []                # the lamps to light now, nearest first
var _t := 0.0


func _ready() -> void:
	var many := int(Graphics.value("lamps"))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lamps="):                # (testing: what they cost)
			many = int(a.get_slice("=", 1))
	for i in many:
		var l := SpotLight3D.new()
		l.light_color = Color(1.0, 0.88, 0.7)
		l.light_energy = 0.0
		l.spot_range = 26.0
		l.spot_angle = 75.0
		l.spot_attenuation = 0.7
		l.spot_angle_attenuation = 0.45
		l.light_specular = 0.3
		l.shadow_enabled = false
		if not "--oldownlight" in OS.get_cmdline_user_args():
			l.light_cull_mask = 0xFFFFF & ~(1 << 18)   # (not into his car's cabin through its roof: jeep.gd CABIN_LAYER)
		l.rotation.x = -PI * 0.5
		l.visible = false
		l.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(l)
		_lights.append(l)
		_at.append(Vector3.INF)


func _process(dt: float) -> void:
	if city == null or city.fines == null or city.cam == null:
		return
	var night := clampf((0.55 - float(city.fines.sim.daylight())) / 0.45, 0.0, 1.0)
	if night <= 0.02 or bool(city.indoors):
		for l in _lights:
			l.visible = false
			l.light_energy = 0.0
		return
	_t -= dt
	if _t <= 0.0:
		_t = 0.3
		_pick()
	var free: Array = _want.filter(func(p): return not _at.has(p))
	for i in _lights.size():
		var l: SpotLight3D = _lights[i]
		var keep: bool = _at[i] != Vector3.INF and _want.has(_at[i])
		l.light_energy = move_toward(l.light_energy, ENERGY * night if keep else 0.0, dt * ENERGY * 2.5)
		if not keep and l.light_energy <= 0.0:
			_at[i] = free.pop_front() if not free.is_empty() else Vector3.INF
			if _at[i] != Vector3.INF:
				l.global_position = _at[i] + Vector3.UP * UP
		l.visible = l.light_energy > 0.0


## The lamps nearest a point a little ahead of the camera.
func _pick() -> void:
	var c: Camera3D = get_viewport().get_camera_3d()
	if c == null:
		return
	var f := -c.global_basis.z
	var at := c.global_position + Vector3(f.x, 0.0, f.z).normalized() * 28.0
	var near: Array = []
	for n in get_tree().get_nodes_in_group("lamp_pools"):
		for p in n.get_meta("at", PackedVector3Array()):
			var d: float = at.distance_squared_to(p)
			if d < FAR * FAR:
				near.append([d, p])
	near.sort_custom(func(a, b): return a[0] < b[0])
	_want = near.slice(0, _lights.size()).map(func(e): return e[1])
	if "--lamplog" in OS.get_cmdline_user_args():    # (testing)
		print("LAMPS %d near, %d lit, %.0f fps" % [near.size(), _lights.filter(func(l): return l.visible).size(), Engine.get_frames_per_second()])
