extends RefCounted
## Water, as physics (the world-physics brief, stage 1): where the water is, how high its surface stands, how deep it
## is. One source for everything that meets water: floating things (buoyancy.gd), Karthik wading (player.gd), vehicles
## (jeep.gd). The water bodies are the city's own (city_water.gd reads assets/city/water.bin: each tank, pond and lake
## with its outline and its water level); a test scene may add its own. Nothing here draws anything.
##
##   WaterPhysics.register(bodies, ground)   the bodies [{poly: PackedVector2Array (x, z), level: float, box: Rect2}]
##                                           and a ground-height function (x, z) → y (the lake bed: city_streamer)
##   WaterPhysics.surface_at(p) → float      the water surface's height over p (world), NAN when p isn't over water
##   WaterPhysics.depth_at(p) → float        surface − the bed there (0 when not in water)
##   WaterPhysics.submerged(p) → float       how far p is below the surface (≤ 0: out of it)
##
## The surface's small waves: a few travelling sines whose height follows the wind (wave_height: 0 calm .. ~0.12 m a
## stormy tank); the drawn surface (city_water.gd's shader) is its own, so this is an approximation of what's seen,
## close enough for things bobbing on it, not the same wave.

const WATER_DENSITY := 1000.0          # kg/m³ (fresh water)
const G := 9.81

static var _bodies: Array = []
static var _ground: Callable = Callable()
static var wave_height := 0.03         # (m: a light breeze on a tank; the weather sets it)
static var wind_dir := Vector2(1, 0.3)
static var _t0 := Time.get_ticks_msec()


static func register(bodies: Array, ground: Callable = Callable()) -> void:
	_bodies = bodies.duplicate()                 # (our own list: floods.gd adds to it, city_water.gd's own stays its own)
	_ground = ground


static func add(poly: PackedVector2Array, level: float) -> void:
	var lo := Vector2(INF, INF)
	var hi := -lo
	for p in poly:
		lo = lo.min(p)
		hi = hi.max(p)
	_bodies.append({"poly": poly, "level": level, "box": Rect2(lo, hi - lo)})


static func clear() -> void:
	_bodies = []
	_ground = Callable()


static func body_at(x: float, z: float) -> Dictionary:
	var q := Vector2(x, z)
	for b in _bodies:
		var box: Rect2 = b["box"]
		if box.has_point(q) and Geometry2D.is_point_in_polygon(q, b["poly"]):
			return b
	return {}


## The waves' height at (x, z) now: three travelling sines along and across the wind, their sum within ±wave_height.
static func wave(x: float, z: float) -> float:
	if wave_height <= 0.0001:
		return 0.0
	var t := float(Time.get_ticks_msec() - _t0) / 1000.0
	var d := wind_dir.normalized()
	var s := x * d.x + z * d.y
	var c := -x * d.y + z * d.x
	return wave_height * (0.55 * sin(s * 0.9 - t * 1.7) + 0.3 * sin(s * 2.1 + c * 0.7 - t * 2.9) + 0.15 * sin(c * 3.3 - t * 3.7))


static func surface_at(p: Vector3) -> float:
	var b := body_at(p.x, p.z)
	if b.is_empty():
		return NAN
	return float(b["level"]) + wave(p.x, p.z)


static func depth_at(p: Vector3) -> float:
	var b := body_at(p.x, p.z)
	if b.is_empty():
		return 0.0
	var bed := float(b["level"]) - 50.0
	if _ground.is_valid():
		var g = _ground.call(p.x, p.z)
		if g is float and not is_nan(g):
			bed = g
	return maxf(float(b["level"]) - bed, 0.0)


static func submerged(p: Vector3) -> float:
	var s := surface_at(p)
	return -INF if is_nan(s) else s - p.y
