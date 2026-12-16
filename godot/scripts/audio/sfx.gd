extends RefCounted
## One way for every script to play a sound effect (the user, 2026-12-15: the toolkit first), on the SFX channel
## (audio_bus.gd), so recordings can be added later without touching the scripts that play them.
##   Sfx.play(self, "door_open")                     a one-shot heard everywhere (the phone, the UI)
##   Sfx.play(self, "door_open", global_position)    a one-shot in the world, fading with distance
##   Sfx.play_stream(self, stream, at)               the same for a stream made in code (a synthesized click)
## A name is a file or a folder of takes under res://assets/sfx/: "door_open.ogg", or "door_open/1.ogg, 2.ogg…",
## one of which is picked each time, a little higher or lower (no two doors alike). A name with no file yet is
## played as made in code if synth.gd has it, else silent: the game never waits on a sound. Players free themselves when done; at most MAX at once.
## --sfxlog: each sound printed, found or missing (testing).

const Synth := preload("res://scripts/audio/synth.gd")
const DIR := "res://assets/sfx/"
const EXT := ["ogg", "wav", "mp3"]
const MAX := 24                              # (sounds at once: past this the oldest is cut)
static var _takes := {}                      # name → [AudioStream]
static var _live: Array = []


## The takes for a name ([] if none), loaded once.
static func takes(sound: String) -> Array:
	if _takes.has(sound):
		return _takes[sound]
	var out: Array = []
	for e in EXT:
		if ResourceLoader.exists(DIR + sound + "." + e):
			out.append(load(DIR + sound + "." + e))
	var d := DirAccess.open(DIR + sound)
	if d:
		for f in d.get_files():
			var f2 := f.trim_suffix(".import").trim_suffix(".remap")     # (an exported game lists the imports)
			if f2.get_extension() in EXT and ResourceLoader.exists(DIR + sound + "/" + f2):
				var s = load(DIR + sound + "/" + f2)
				if s and not out.has(s):
					out.append(s)
	if out.is_empty() and Synth.has(sound):              # (no recording yet: the one made in code, synth.gd)
		out.append(Synth.make(sound))
	_takes[sound] = out
	return out


## A recorded loop (a room's fan, a street's bed): the first take of `sound`, set to repeat; null if there's no file.
static func looped(sound: String) -> AudioStream:
	var t := takes(sound)
	if t.is_empty() or not (t[0] is AudioStream) or Synth.has(sound) and t[0] == Synth.make(sound):
		return null
	var s: AudioStream = t[0]
	if s is AudioStreamWAV:
		var w := s as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(round(w.get_length() * w.mix_rate))      # (in frames; the import may compress it, QOA)
	elif "loop" in s:
		s.set("loop", true)
	return s


static func play(from: Node, sound: String, at = null, db := 0.0, pitch_var := 0.06) -> Node:
	var t := takes(sound)
	if "--sfxlog" in OS.get_cmdline_user_args():
		print("SFX %s %s" % [sound, "found (%d)" % t.size() if t.size() > 0 else "missing"])
	if t.is_empty():
		return null
	return play_stream(from, t[randi() % t.size()], at, db, pitch_var)


static func play_stream(from: Node, stream: AudioStream, at = null, db := 0.0, pitch_var := 0.0) -> Node:
	if from == null or not from.is_inside_tree() or stream == null:
		return null
	_live = _live.filter(func(p): return is_instance_valid(p))
	if _live.size() >= MAX:
		(_live.pop_front() as Node).queue_free()
	var p: Node
	if at is Vector3:
		var p3 := AudioStreamPlayer3D.new()
		p3.unit_size = 6.0
		p3.max_distance = 80.0
		p3.attenuation_filter_cutoff_hz = 6000.0         # (far off: duller)
		p = p3
	else:
		p = AudioStreamPlayer.new()
	p.name = "Sfx"
	p.set("stream", stream)
	p.set("bus", "SFX")
	p.set("volume_db", db)
	p.set("pitch_scale", 1.0 + randf_range(-pitch_var, pitch_var))
	from.get_tree().root.add_child(p)
	if at is Vector3:
		(p as Node3D).global_position = at
	p.call("play")
	p.connect("finished", p.queue_free)
	_live.append(p)
	return p
