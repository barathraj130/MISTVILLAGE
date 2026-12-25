extends "res://tests/road_test.gd"
## (for looking into road_test.gd's faults) the ground's profile from 0.5 m inside the road to 3 m out, at faults of a kind:
##   ... --script res://tests/road_profile.gd -- --from=road_test.csv --kind=edge --n=20 [--least=0.12]


func _run() -> void:
	city = City.new()
	root.add_child(city)
	space = root.world_3d.space
	st = root.world_3d.direct_space_state
	q.hit_back_faces = true
	var rows: Array = []
	for l in FileAccess.get_file_as_string(_arg("from", "")).split("\n"):
		var c := l.split(",")
		if c.size() == 7 and c[0] == _arg("kind", "edge") and float(c[3]) >= float(_arg("least", "0")):
			rows.append(c)
	var n := int(_arg("n", "20"))
	for i in mini(n, rows.size()):
		var c: PackedStringArray = rows[rows.size() * i / n]
		var at := Vector3(float(c[1]), 0, float(c[2]))
		var o := -Vector3(float(c[5]), 0, float(c[6]))
		var k := Vector2i(floori(at.x / float(city.tile)), floori(at.z / float(city.tile)))
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				_need(k + Vector2i(dx, dz))
		for h in live.keys():
			if maxi(absi(h.x - k.x), absi(h.y - k.y)) > 1:
				_drop(h)
		await physics_frame
		var y: float = city.height_guess(at, live)
		var row := ""
		for g in range(-3, 21):
			var w := at + o * (g * 0.15)
			_top(w.x, w.z, y)
			row += "%.2f%s " % [_y - y, {0: "-", 1: "g", 2: "r", 4: "j", 8: "w", 16: "m", 32: "f", 64: "y"}.get(_l, "?")]
		print("PROFILE %s %s %s %s: %s" % [c[3], c[1], c[2], c[4], row])
	for h in live.keys():
		_drop(h)
	city.free()
	await process_frame
	quit()
