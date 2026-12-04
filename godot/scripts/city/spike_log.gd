extends Node
## (testing) --spikelog: where a long frame went. Every frame, how long it was (wall clock) and how much each part of
## the game's own timers (Prof: the PROF line's systems, and the streamer's tile set-up by stretch, "tile_...") added
## since the frame before. A frame over SPIKE_MS prints its biggest parts and what no timer accounts for (the engine's
## own work: rendering, physics, culling; and code with no timer):
##   SPIKE 182.3 ms (process 171.0, physics 6.2) · tile_kits 61.0 · walkers 40.2 · ... · unaccounted 70.1 · queued 3
## Every 10 s, the frames' times as percentiles ("FRAMES p50 .. p95 .. p99 .. max .., n frames, spikes"), and the
## longest stretch of tile set-up seen ("TILESEG ...").

const Prof := preload("res://scripts/drive/prof.gd")
const SPIKE_MS := 40.0

var city
var _last_us := 0
var _prev := {}
var _times: Array = []
var _spikes := 0
var _t := 0.0


func _ready() -> void:
	process_priority = 100000                              # (last in the frame: the rest has had its go)
	_last_us = Time.get_ticks_usec()


func _process(dt: float) -> void:
	var now := Time.get_ticks_usec()
	var frame_ms := (now - _last_us) / 1000.0
	_last_us = now
	var parts: Array = []
	var summed := 0.0
	for k in Prof.totals:
		var d := (int(Prof.totals[k]) - int(_prev.get(k, 0))) / 1000.0
		if d > 0.05:
			parts.append([k, d])
			summed += d
	_prev = Prof.totals.duplicate()
	_times.append(frame_ms)
	if frame_ms > SPIKE_MS and Engine.get_frames_drawn() > 30:
		_spikes += 1
		parts.sort_custom(func(a, b): return a[1] > b[1])
		var txt := PackedStringArray()
		for p in parts.slice(0, 7):
			txt.append("%s %.1f" % [p[0], p[1]])
		var st = city.streamer if city and city.get("streamer") else null
		print("SPIKE %.1f ms (process %.1f, physics %.1f) · %s · unaccounted %.1f · queued %d pending %d" % [frame_ms,
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			" · ".join(txt), frame_ms - summed, st.queued.size() if st else -1, st.pending.size() if st else -1])
	_t += dt
	if _t >= 10.0:
		_t = 0.0
		_summary()


func _summary() -> void:
	if _times.is_empty():
		return
	var s := _times.duplicate()
	s.sort()
	var n := s.size()
	print("FRAMES p50 %.1f ms · p95 %.1f · p99 %.1f · max %.1f · %d frames · %d over %d ms" % [s[n / 2], s[int(n * 0.95)],
		s[mini(int(n * 0.99), n - 1)], s[n - 1], n, _spikes, int(SPIKE_MS)])
	var st = city.streamer if city and city.get("streamer") else null
	if st and st.stats.has("seg_max"):
		var mx: Dictionary = st.stats["seg_max"]
		var txt := PackedStringArray()
		for k in mx:
			txt.append("%s %.1f" % [k, int(mx[k]) / 1000.0])
		print("TILESEG longest stretch (ms): %s · tiles built %d, mean %.1f ms of main thread each · CityCollision holds %d shapes" % [", ".join(txt),
			int(st.stats.get("built", 0)), float(st.stats.get("inst_ms", 0.0)) / maxf(float(st.stats.get("inst_n", 1)), 1.0),
			st.body.get_child_count() if st.get("body") else -1])
	_times.clear()
	_spikes = 0
