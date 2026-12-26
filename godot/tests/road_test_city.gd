extends "res://scripts/city/city_streamer.gd"
## The city's tiles built by the game's own code (city_streamer.gd) but only what a wheel meets on or beside a road:
## the ground, the roads, the junctions, the footpaths and the medians. For road_test.gd.


func _ready() -> void:
	index = JSON.parse_string(FileAccess.get_file_as_string(DIR + "index.json"))
	divided = JSON.parse_string(FileAccess.get_file_as_string(DIR + "divided.json"))
	if not "--oldoverlaps" in OS.get_cmdline_user_args():
		overlaps = JSON.parse_string(FileAccess.get_file_as_string(DIR + "overlaps.json"))
	if not "--oldstubs" in OS.get_cmdline_user_args():
		stubs = JSON.parse_string(FileAccess.get_file_as_string(DIR + "stubs.json"))
	surfaces = JSON.parse_string(FileAccess.get_file_as_string(DIR + "surfaces.json"))
	var nf := FileAccess.open(DIR + "nearroads.bin", FileAccess.READ)
	if nf and nf.get_buffer(4).get_string_from_ascii() == "CNRD":
		for _i in nf.get_32():
			var nb := nf.get_buffer(12)
			near_roads[Vector2i(nb.decode_s32(0), nb.decode_s32(4))] = nf.get_buffer(nb.decode_s32(8) * 20).to_float32_array()
	landmarks = JSON.parse_string(FileAccess.get_file_as_string(LANDMARKS))
	tile = float(index["tile"])
	classes = index.get("classes", [])
	lm_prep = false


func _process(_dt: float) -> void:
	pass


func _exit_tree() -> void:
	pass


func _fill_mask(_k: Vector2i, _roads_: Array, _blds: Array, _walks_: Array, _juncs: Array, _props_: Array, _yards_: Array,
		_life_: Array) -> PackedByteArray:
	return PackedByteArray()


func _forest_floor(_x0: float, _z0: float, _n: int, _step: float, _fill := PackedByteArray()) -> PackedColorArray:
	return PackedColorArray()


func _buildings(_blds: Array, _out: Dictionary) -> void:
	pass


func _props(_p: Array, _out: Dictionary) -> void:
	pass


func _yards(yards: Array, out: Dictionary, g: Array = [], r: Array = []) -> void:   # (the paving, not the walls and trees)
	super(yards.filter(func(y): return int(y[0]) in [1, 2, 6] or int(y[0]) > 100), out, g, r)


func _forest(_k: Vector2i, _n: int, _h: PackedFloat32Array, _out: Dictionary, _fill := PackedByteArray()) -> void:
	pass


func _life(_l: Array, _out: Dictionary, _r: Array = []) -> void:
	pass


func _potholes(_r: Array, _out: Dictionary) -> void:
	pass


func _wires(_w: Array, _out: Dictionary) -> void:
	pass


func _walks(walks: Array, out: Dictionary, g: Array) -> void:      # (the separators between carriageways stand in the road
	super(walks.filter(func(w): return int(w[0]) & 8 == 0), out, g)   #  on purpose: not a fault to count)


func tile_of(k: Vector2i) -> Dictionary:
	_build(k)
	return ready_q.pop_back()[1]


## Roughly how high the road is nearest there (from the tiles loaded, road_test.gd's `live`).
func height_guess(at: Vector3, live: Dictionary) -> float:
	var bd := INF
	var y := 0.0
	for k in live:
		for r in live[k][1]:
			if r.get("fly", false):
				continue
			var p: PackedFloat32Array = r["p"]
			for i in p.size() / 3:
				var d := Vector2(p[i * 3] - at.x, p[i * 3 + 2] - at.z).length_squared()
				if d < bd:
					bd = d
					y = p[i * 3 + 1]
	return y


func _junctions(juncs: Array, out: Dictionary) -> void:
	super(juncs, out)
	out["juncs_raw"] = juncs
