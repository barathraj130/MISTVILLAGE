extends Node
## The score (docs/MUSIC_PROMPTS.md: ten pieces, Tamil cinematic, made with ACE-Step 1.5): one player under the
## tree's root, so a piece carries on across a change of scene (the court into the finale's drive), crossfading
## from one piece to the next. A piece not made yet (no file) is silence: the game never waits on the music.
##   Music.play(tree, "court")   that piece, faded in over the last (the same piece again: nothing)
##   Music.play(tree, "")        fade out to silence (the street's own sound under it: street_sound.gd)
## Files: res://assets/music/<piece>.ogg, .mp3 or .wav, looped. Loudness: the Music channel (settings' audio/music).

const Settings := preload("res://scripts/settings.gd")
const DIR := "res://assets/music/"
const PIECES := ["menu_theme", "home_morning", "city_drive", "investigation", "tension", "court", "verdict_won",
	"jail", "finale_hills", "chase"]
## each piece's level under the rest (dB): what plays while he drives sits under the engine and the street
## (the user, 2026-12-15: the music must not take the attention from the game: light, quiet, at its key moments only)
const LEVEL := {"menu_theme": -8.0, "home_morning": -15.0, "chase": -13.0, "court": -14.0, "city_drive": -16.0,
	"investigation": -14.0, "tension": -13.0}

var current := ""
var _a: AudioStreamPlayer
var _b: AudioStreamPlayer
var _fade := 2.0


static func _node(tree: SceneTree) -> Node:
	var n := tree.root.get_node_or_null("Music")
	if n == null:
		n = (load("res://scripts/audio/music.gd") as GDScript).new()
		n.name = "Music"
		tree.root.add_child.call_deferred(n)
	return n


static func play(tree: SceneTree, piece: String, fade := 2.0) -> void:
	var n = _node(tree)
	n._want.call_deferred(piece, fade)


## The file for a piece, or null: not made yet.
static func stream_of(piece: String) -> AudioStream:
	for ext in ["ogg", "mp3", "wav"]:
		var p: String = DIR + piece + "." + ext
		if ResourceLoader.exists(p):
			var s = load(p)
			if s is AudioStreamOggVorbis or s is AudioStreamMP3:
				s.loop = true
			elif s is AudioStreamWAV:
				(s as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
				(s as AudioStreamWAV).loop_end = int((s as AudioStreamWAV).get_length() * (s as AudioStreamWAV).mix_rate)
			return s
	return null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS              # (under the pause menu it plays on)
	preload("res://scripts/audio/audio_bus.gd").ensure()   # (its channel there before it plays)
	_a = AudioStreamPlayer.new()
	_b = AudioStreamPlayer.new()
	for p in [_a, _b]:
		p.bus = "Music"                                  # (its level in the settings is the channel's: audio_bus.gd)
		p.volume_db = -80.0
		add_child(p)


func _want(piece: String, fade: float) -> void:
	if piece == current:
		return
	current = piece
	_fade = maxf(fade, 0.05)
	var s := stream_of(piece) if piece != "" else null
	if "--musiclog" in OS.get_cmdline_user_args():          # (testing: each change of piece)
		print("MUSIC %s (%s)" % [piece if piece != "" else "silence", "playing" if s else ("no file yet" if piece != "" else "-")])
	var old := _a
	_a = _b                                              # (the new one in _a, the old one fading in _b)
	_b = old
	_a.stop()
	if s != null:
		_a.stream = s
		_a.volume_db = -60.0
		_a.play()


func _target_db() -> float:
	return float(LEVEL.get(current, -12.0))


func _process(dt: float) -> void:
	var step := 60.0 * dt / _fade
	if _a.playing:
		_a.volume_db = move_toward(_a.volume_db, _target_db(), step)
	if _b.playing:
		_b.volume_db = move_toward(_b.volume_db, -60.0, step)
		if _b.volume_db <= -59.0:
			_b.stop()
