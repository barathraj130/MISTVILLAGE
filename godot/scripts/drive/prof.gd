extends RefCounted
## Tiny per-system CPU profiler for --bench runs: Prof.add("name", start_usec) after each block. frame_end() once a
## frame keeps each block's worst single frame (worst), for finding hitches.

static var totals := {}
static var frames := 0
static var worst := {}
static var _last := {}


static func add(name: String, start_usec: int) -> void:
	totals[name] = totals.get(name, 0) + (Time.get_ticks_usec() - start_usec)


static func frame_end() -> void:
	for k in totals:
		var d: int = totals[k] - _last.get(k, 0)
		if d > worst.get(k, 0):
			worst[k] = d
	_last = totals.duplicate()


static func report(frame_count: int) -> String:
	var parts := []
	for k in totals:
		parts.append("%s %.2fms" % [k, totals[k] / 1000.0 / maxi(frame_count, 1)])
	_last.clear()
	return "  ".join(parts)


## Each block's worst single frame since the last call, the worst first (ms), then forgotten.
static func worst_report() -> String:
	var ks := worst.keys()
	ks.sort_custom(func(a, b): return worst[a] > worst[b])
	var parts := []
	for k in ks.slice(0, 12):
		parts.append("%s %.1f" % [k, worst[k] / 1000.0])
	worst.clear()
	return "  ".join(parts)
