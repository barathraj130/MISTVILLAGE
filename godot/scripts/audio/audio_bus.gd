extends Node
## The sound's channels (the user, 2026-12-15: the toolkit for sound and visual effects first), each with its own
## level in the settings: Master ← Music, Voice, SFX, Ambience. Made here at start (no bus layout file to keep in
## step with the project), and every sound player that joins the tree on Master is put on its channel by who made it:
##   scripts/audio/music.gd                                   → Music
##   a player named "Voice*" (story.gd's spoken lines)         → Voice
##   street_sound.gd, room_sound.gd, city_weather.gd           → Ambience (the street, the rooms, the rain)
##   everything else (cars, fights, doors, the phone, sfx.gd)  → SFX
## Every button that joins the tree taps softly when pressed (synth.gd "ui_tap", the SFX channel).
## Settings.apply_audio() calls ensure(); the router is one node under the root.

const CHANNELS := ["Music", "Voice", "SFX", "Ambience"]
const AMBIENCE := ["street_sound.gd", "room_sound.gd", "city_weather.gd"]


## The channels exist (made once), and the router is listening.
static func ensure() -> void:
	for ch in CHANNELS:
		if AudioServer.get_bus_index(ch) < 0:
			var i := AudioServer.bus_count
			AudioServer.add_bus(i)
			AudioServer.set_bus_name(i, ch)
			AudioServer.set_bus_send(i, "Master")
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root and tree.root.get_node_or_null("AudioBus") == null:
		var n = (load("res://scripts/audio/audio_bus.gd") as GDScript).new()
		n.name = "AudioBus"
		tree.root.add_child.call_deferred(n)


## A channel's level, 0..1.
static func set_level(ch: String, v: float) -> void:
	var i := AudioServer.get_bus_index(ch)
	if i >= 0:
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
		AudioServer.set_bus_mute(i, v <= 0.001)


## Which channel a player belongs on, by its name and the scripts above it.
static func channel_of(p: Node) -> String:
	if str(p.name).begins_with("Voice"):
		return "Voice"
	var n := p
	for i in 6:
		if n == null:
			break
		var s = n.get_script()
		if s is Script:
			var f := (s as Script).resource_path.get_file()
			if f == "music.gd":
				return "Music"
			if f in AMBIENCE:
				return "Ambience"
		n = n.get_parent()
	return "SFX"


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_on_added)


func _on_added(n: Node) -> void:
	if n is BaseButton and not (n as BaseButton).pressed.is_connected(_tap):   # every menu button: a soft tap
		(n as BaseButton).pressed.connect(_tap)
		return
	if n is AudioStreamPlayer or n is AudioStreamPlayer3D or n is AudioStreamPlayer2D:
		if str(n.get("bus")) == "Master":
			n.set("bus", channel_of(n))


func _tap() -> void:
	preload("res://scripts/audio/sfx.gd").play(self, "ui_tap", null, -6.0, 0.03)
