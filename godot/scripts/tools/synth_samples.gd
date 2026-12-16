extends SceneTree
## (testing) Every sound synth.gd makes, written as a WAV to listen to:
##   godot --headless --audio-driver Dummy --path godot --script res://scripts/tools/synth_samples.gd -- --out=/abs/dir

const Synth := preload("res://scripts/audio/synth.gd")


func _initialize() -> void:
	var out := "/tmp/synth"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(out)
	for n in ["ui_tap", "ui_back", "ui_confirm", "key_beep", "key_wrong", "lock_open", "dial_click", "pay_ok", "pay_fail",
			"shutter", "clue", "chapter", "call_end", "thunder", "tick", "tock", "wiper", "tv_babble"]:
		var w := Synth.make(n)
		var ok := w != null and w.save_to_wav(out + "/" + n + ".wav") == OK
		print("SYNTH %s %s %.2f s" % [n, "ok" if ok else "FAIL", w.get_length() if w else 0.0])
	quit()
