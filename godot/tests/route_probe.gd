extends Node
## (testing, --routeprobe) Every drive of the story, the way the map shows it: from the place before to the one it
## goes to, the route's length against the straight line, how far the end of the route is from where the pin is,
## and the longest straight step (a field crossed). "ROUTE ..." lines; "BAD" where it's off. The user, 2026-12-26:
## "show the route correctly to the places".
var city: Node
var _done := false


func _process(_dt: float) -> void:
	if _done or city.map == null or not city.map._g_ready:
		return
	_done = true
	_run()


func _run() -> void:
	var map = city.map
	for arg in OS.get_cmdline_user_args():               # (--routedump=from>to: that one route's points, every 50 m)
		if arg.begins_with("--routedump="):
			var P: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://story/slice.json"))["places"]
			var ft := arg.get_slice("=", 1).split(">")
			map._g_busy = true
			map.route = PackedVector2Array()
			map.pin = _stop(P[ft[1]])
			map._route_job(_stop(P[ft[0]]), _stop(P[ft[1]]))
			for w in 600:                                # (worked out on a worker: till it's there)
				await get_tree().process_frame
				map._g_busy = true
				if map.route.size() > 1:
					break
			var rr: PackedVector2Array = map.route
			var acc := 0.0
			var next := 0.0
			for k in rr.size():
				if k > 0:
					acc += rr[k].distance_to(rr[k - 1])
				if acc >= next:
					print("ROUTEDUMP %.0f m  %.1f,%.1f" % [acc, rr[k].x, rr[k].y])
					next += 50.0
			print("ROUTEDUMP total %.0f m" % acc)
			get_tree().quit()
			return
	for f in ["prologue", "fluxora", "slice"]:
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://story/%s.json" % f))
		var P: Dictionary = d["places"]
		var prev := "home"
		var seen := {}
		for st in d["steps"]:
			var tos: Array = []
			if str(st.get("do", "")) == "drive" and st.get("to") is String:
				tos = [st["to"]]
			elif str(st.get("do", "")) == "eat_out":         # (lunch: each eatery, and back to the office after)
				for e in st.get("eateries", []):
					await _one(map, P, f, "office", str(e), seen)
					await _one(map, P, f, str(e), "office", seen)
			if tos.is_empty():
				continue
			var to: String = tos[0]
			if not P.has(to) or not P.has(prev) or seen.has(prev + ">" + to):
				prev = to
				continue
			seen[prev + ">" + to] = true
			var a := _stop(P[prev])
			var b := _stop(P[to])
			var na: Array = map._g_nearest(a)
			var nb: Array = map._g_nearest(b)
			map.pin = b
			map._g_busy = true                           # (the map's own refresh, from where he stands, kept out)
			map._route_job(a, b)
			await get_tree().process_frame
			map._g_busy = true
			await get_tree().process_frame
			var r: PackedVector2Array = map.route
			var ln := 0.0
			var gap := 0.0
			for i in range(1, r.size()):
				ln += r[i].distance_to(r[i - 1])
				gap = maxf(gap, r[i].distance_to(r[i - 1]))
			var straight := a.distance_to(b)
			var snap_a: float = (na[2] as Vector2).distance_to(a) if not na.is_empty() else INF
			var snap_b: float = (nb[2] as Vector2).distance_to(b) if not nb.is_empty() else INF
			var ratio := ln / maxf(straight, 1.0)
			var bad := r.size() < 2 or ratio > 2.2 or snap_b > 25.0 or snap_a > 25.0 or gap > 700.0
			print("ROUTE %s %s %s → %s: %.0f m by road, %.0f straight (x%.2f), ends %.0f m off the pin, starts %.0f m off, longest step %.0f m, %d points" % [
				"BAD" if bad else "ok", f, prev, to, ln, straight, ratio, snap_b, snap_a, gap, r.size()])
			prev = to
	print("ROUTE done")
	get_tree().quit()


func _one(map, P: Dictionary, f: String, from: String, to: String, seen: Dictionary) -> void:
	if not P.has(from) or not P.has(to) or seen.has(from + ">" + to):
		return
	seen[from + ">" + to] = true
	var a := _stop(P[from])
	var b := _stop(P[to])
	map.pin = b
	map._g_busy = true
	map._route_job(a, b)
	await get_tree().process_frame
	map._g_busy = true
	await get_tree().process_frame
	var r: PackedVector2Array = map.route
	var ln := 0.0
	for i in range(1, r.size()):
		ln += r[i].distance_to(r[i - 1])
	var ratio := ln / maxf(a.distance_to(b), 1.0)
	print("ROUTE %s %s %s → %s: %.0f m by road, %.0f straight (x%.2f), %d points" % ["BAD" if ratio > 2.0 or r.size() < 2 else "ok", f, from, to, ln, a.distance_to(b), ratio, r.size()])


func _stop(p: Dictionary) -> Vector2:
	if p.has("park"):
		return Vector2(float(p["park"][0]), float(p["park"][1]))
	return Vector2(float(p["x"]), float(p["z"]))
