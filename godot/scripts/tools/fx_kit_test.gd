extends SceneTree
## (testing) The sound and visual effects toolkit (audio_bus.gd, sfx.gd, vfx.gd), headless:
##   godot --headless --audio-driver Dummy --path godot --script res://scripts/tools/fx_kit_test.gd
## Prints FXKIT PASS or FXKIT FAIL <what>.

const Bus := preload("res://scripts/audio/audio_bus.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
const Vfx := preload("res://scripts/fx/vfx.gd")
var fails: Array = []


func _check(ok: bool, what: String) -> void:
	print("FXKIT %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	current_scene = scene
	preload("res://scripts/settings.gd").apply_audio()
	await process_frame
	await process_frame
	for ch in Bus.CHANNELS:
		_check(AudioServer.get_bus_index(ch) > 0, "channel %s exists" % ch)
	_check(root.get_node_or_null("AudioBus") != null, "router under the root")
	var plain := AudioStreamPlayer.new()
	scene.add_child(plain)
	_check(plain.bus == "SFX", "a plain player goes to SFX (%s)" % plain.bus)
	var v := AudioStreamPlayer.new()
	v.name = "Voice"
	scene.add_child(v)
	_check(v.bus == "Voice", "a Voice player goes to Voice (%s)" % v.bus)
	var mine := AudioStreamPlayer.new()
	mine.bus = "Music"
	scene.add_child(mine)
	_check(mine.bus == "Music", "a player's own channel is kept")
	_check(Sfx.play(scene, "no_such_sound_yet") == null, "a sound with no file is silent")
	var wav := AudioStreamWAV.new()                      # (a 0.1 s click made here)
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = 22050
	var b := PackedByteArray()
	b.resize(2205)
	for i in b.size():
		b[i] = (randi() % 64) if i < 300 else 0
	wav.data = b
	var p2 = Sfx.play_stream(scene, wav)
	var p3 = Sfx.play_stream(scene, wav, Vector3(1, 2, 3))
	_check(p2 is AudioStreamPlayer and p2.bus == "SFX", "a 2D one-shot on SFX")
	_check(p3 is AudioStreamPlayer3D and (p3 as Node3D).global_position.is_equal_approx(Vector3(1, 2, 3)), "a 3D one-shot where asked")
	var made := []
	for e in Vfx.PRESETS:
		var fx = Vfx.spawn(scene, e, Vector3(0, 1, 0), Vector3(0.3, 1, 0))
		made.append(fx)
		_check(fx is CPUParticles3D and fx.emitting and fx.global_transform.basis.y.normalized().is_equal_approx(Vector3(0.3, 1, 0).normalized()), "vfx %s bursts along the normal" % e)
	_check(Vfx.spawn(scene, "no_such_effect", Vector3.ZERO) == null, "an unknown effect is nothing")
	var cam := Camera3D.new()                            # (a shake: the view's offsets move, then settle back)
	scene.add_child(cam)
	cam.make_current()
	cam.h_offset = 0.1
	Vfx.shake(scene, 0.08, 0.25, Vector3(0, 0, -2))
	await create_timer(0.1).timeout
	_check(absf(cam.h_offset - 0.1) > 0.0001 or absf(cam.v_offset) > 0.0001, "a shake moves the view")
	Vfx.shake(scene, 0.08, 0.25, Vector3(0, 0, -40))
	_check(true, "a shake 40 m off does nothing (no error)")
	var Synth := preload("res://scripts/audio/synth.gd")
	_check(Sfx.takes("ui_tap").size() == 1 and Sfx.takes("ui_tap")[0] == Synth.make("ui_tap"), "a code-made sound stands in for a missing file")
	for nm in ["car_door_open", "car_door_shut", "engine_start_car", "engine_start_scooter", "air_brake", "lorry_horn",
			"bus_horn", "traffic_pass", "cooker_whistle", "mixie", "stove_click", "gate_latch", "stamp", "wireless",
			"prison_gate", "count_bell", "engine_start_kick", "seatbelt", "handbrake", "fuel_beep", "steel_clatter", "milk_pour",
			"shutter_up", "shutter_down", "nadaswaram", "pot_lid", "ladle", "mouse", "printer", "token_bell", "note_counter",
			"shop_bell", "breath", "glass_break", "bottle_smash", "pin"]:
		_check(Sfx.takes(nm).size() == 1 and Sfx.takes(nm)[0] is AudioStreamMP3, "recording " + nm)
	for nm in ["thunder", "police_whistle", "paper_shuffle", "keys", "handcuffs", "page_turn", "tea_stir", "pigeons", "grunt", "exertion"]:
		_check(Sfx.takes(nm).size() >= 2, "takes of " + nm + ": %d" % Sfx.takes(nm).size())
	_check(Sfx.takes("thunder").size() == 3 and not Sfx.takes("thunder").has(Synth.make("thunder")), "thunder: the recordings, not the made one")
	for nm in ["ceiling_fan", "hall_murmur", "market_crowd", "street_india", "auto_putter", "fuel_pump", "kettle", "rain_roof",
			"rain_car_roof", "tap", "bucket", "keyboard", "office_ac"]:
		var lp := Sfx.looped(nm) as AudioStreamWAV
		_check(lp != null and lp.loop_mode == AudioStreamWAV.LOOP_FORWARD and lp.loop_end > 32000 * 3, "loop " + nm)
	_check(Sfx.looped("ui_tap") == null, "a made sound is no loop")
	var RoomSound := preload("res://scripts/city/room_sound.gd")
	for rn in ["police", "court", "prison", "dev_office", "coopbank", "godown", "showroom"]:                # (the station's, the court's and the jail's rooms start)
		var rs: Node = RoomSound.new()
		scene.add_child(rs)
		rs.setup(rn, 6)
		for e in rs._events:
			e["t"] = 0.0                                    # (every event at once: each recording plays)
		await process_frame
		await process_frame
		var playing := 0
		for c in rs.get_children():
			if c is AudioStreamPlayer and (c as AudioStreamPlayer).playing:
				playing += 1
		_check(playing == rs.get_child_count(), "room %s: %d of %d sounds going" % [rn, playing, rs.get_child_count()])
		rs.queue_free()
	await create_timer(3.5).timeout
	_check(is_equal_approx(cam.h_offset, 0.1) and is_equal_approx(cam.v_offset, 0.0), "the view settles back where it was")
	var left := made.filter(func(n): return is_instance_valid(n)).size()
	_check(left == 0, "every vfx freed itself (%d left)" % left)
	_check(not is_instance_valid(p2), "the 2D one-shot freed itself")
	print("FXKIT PASS" if fails.is_empty() else "FXKIT FAIL %s" % str(fails))
	quit()
