extends SceneTree
## The news (news.gd) on its own, without the city: one step from the story, opened, a picture or two, then quit.
##   godot --path godot --audio-driver Dummy --resolution 1600x900 --script res://tests/news_shot.gd -- --medium=tv --out=DIR [--lang=ta]

const News := preload("res://scripts/story/news.gd")


func _init() -> void:
	var medium := "tv"
	var out := "/tmp"
	var lang := "en"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--medium="):
			medium = a.get_slice("=", 1)
		elif a.begins_with("--out="):
			out = a.get_slice("=", 1)
		elif a.begins_with("--lang="):
			lang = a.get_slice("=", 1)
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://story/slice.json"))
	var step := {}
	for s in d["steps"]:
		if s.get("do", "") == "news" and s.get("medium", "") == medium:
			step = s
			break
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var n: Control = News.new()
	layer.add_child(n)
	n.open(step, lang)
	var lines: int = step.get("lines", [1]).size()
	for i in (lines if medium == "tv" else 1):
		n.line_i = i
		n.t_line = 0.0
		await create_timer(2.5).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s/news_%s_%s_%d.jpg" % [out, medium, lang, i], 0.88)
		print("NEWSSHOT ", i)
	quit()
