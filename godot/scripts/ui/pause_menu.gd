extends CanvasLayer
## The pause menu (the road-to-8 plan: a game needs one): Esc or a controller's Start in the city. The world stops
## (the tree paused; this runs on), and: Resume (Esc again), Settings (the start menu's own screen,
## settings_screen.gd), Quit to the menu, Quit the game. The story saves each morning (story.gd), so leaving now
## goes back to this morning's save: said once, under the buttons. English and Tamil by the story's language.

signal resumed

const SettingsScreen := preload("res://scripts/ui/settings_screen.gd")
const Style := preload("res://scripts/ui/hud_style.gd")

var lang := "en"
var _root: Control
var _box: VBoxContainer
var _buttons: Array = []
var _was_mouse := Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


func is_open() -> bool:
	return visible


func L(en: String, ta: String) -> String:
	return ta if lang == "ta" else en


func open() -> void:
	if visible:
		return
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	_build()
	visible = true
	if not _buttons.is_empty():
		(_buttons[0] as Button).grab_focus()


func close() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = false
	Input.mouse_mode = _was_mouse
	if _root:
		_root.queue_free()
		_root = null
	resumed.emit()


func _build() -> void:
	if _root:
		_root.queue_free()
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var k := Style.s(_root)
	_root.theme = SettingsScreen.make_theme(k)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.035, 0.04, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", int(12 * k))
	_box.position = Vector2(get_viewport().get_visible_rect().size.x * 0.06, get_viewport().get_visible_rect().size.y * 0.36)
	_root.add_child(_box)
	var title := Label.new()
	title.text = L("Paused", "இடைநிறுத்தம்")
	title.add_theme_font_size_override("font_size", int(40 * k))
	_box.add_child(title)
	_buttons.clear()
	_button(L("Resume", "தொடருங்க"), close)
	_button(L("Settings", "அமைப்புகள்"), _settings)
	_button(L("Quit to the menu", "மெனுவுக்கு"), _to_menu)
	_button(L("Quit the game", "விளையாட்ட மூடுங்க"), _quit)
	var note := Label.new()
	note.text = L("The story saves every morning: leaving now goes back to this morning.",
		"கதை ஒவ்வொரு காலையும் சேமிக்கப்படுது: இப்போ போனா, இன்னைக்கு காலைக்கு திரும்பும்.")
	note.add_theme_font_size_override("font_size", int(15 * k))
	note.modulate = Color(1, 1, 1, 0.6)
	_box.add_child(note)


func _button(text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(cb)
	_box.add_child(b)
	_buttons.append(b)


func _settings() -> void:
	_box.visible = false
	var st := SettingsScreen.new()
	st.process_mode = Node.PROCESS_MODE_ALWAYS
	st.closed.connect(func():
		if is_instance_valid(_box):
			_box.visible = true
			(_buttons[1] as Button).grab_focus())
	_root.add_child(st)


func _to_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/start_menu.tscn")


func _quit() -> void:
	get_tree().paused = false
	get_tree().quit()


func _unhandled_input(e: InputEvent) -> void:
	if not visible:
		return
	var back: bool = (e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE) \
		or (e is InputEventJoypadButton and e.pressed and e.button_index in [JOY_BUTTON_START, JOY_BUTTON_B])
	if back and is_instance_valid(_box) and _box.visible:       # (Esc again: back to the game; in Settings, its own)
		close()
		get_viewport().set_input_as_handled()


## (testing) --pausetest: Esc in the city, a picture of the menu (user://pause_menu.jpg), Settings and its picture
## (user://pause_settings.jpg), back, Esc again; PAUSETEST lines say whether the world stopped and started again.
static func test(city) -> void:
	var tree: SceneTree = city.get_tree()
	await tree.create_timer(10.0).timeout
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	Input.parse_input_event(esc)
	await tree.process_frame
	await tree.process_frame
	var pm = city.pause
	print("PAUSETEST open %s, paused %s" % [pm.is_open(), tree.paused])
	await tree.create_timer(0.5, true).timeout
	await RenderingServer.frame_post_draw
	city.get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://pause_menu.jpg"), 0.85)
	pm._settings()
	await tree.create_timer(0.5, true).timeout
	await RenderingServer.frame_post_draw
	city.get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://pause_settings.jpg"), 0.85)
	for c in pm._root.get_children():                     # (Settings closed, as its Back does)
		if c is SettingsScreen:
			c.closed.emit()
			c.queue_free()
	await tree.process_frame
	var up := InputEventKey.new()
	up.keycode = KEY_ESCAPE
	up.pressed = false
	Input.parse_input_event(up)
	await tree.process_frame
	Input.parse_input_event(esc)
	await tree.process_frame
	await tree.process_frame
	print("PAUSETEST after Esc again: open %s, paused %s" % [pm.is_open(), tree.paused])
	tree.quit()
