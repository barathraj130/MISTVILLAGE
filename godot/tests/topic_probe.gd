extends Node
## (testing, --topicprobe) What could be asked of people now, and whether the phone has "The night" app: printed
## once the story has started ("TOPICS ..."), then quit. Before Raghavan's death nothing of the case; after it, the
## night, the people, the office; after the arrest, what people say of him.
var city: Node
var _t := 0.0


func _process(dt: float) -> void:
	_t += dt
	if _t < 25.0 or city.story == null:
		return
	set_process(false)
	var cz = city.get("citizens")
	var shown: Array = []
	if cz:
		for tp in cz.know.get("topics", []):
			if not tp.has("needs") or cz._flag(str(tp["needs"])):
				shown.append(str(tp["key"]))
	await get_tree().create_timer(1.0).timeout
	print("TOPICS step %d flags %s: can ask %s; anything %s; phone apps %s" % [city.story.step,
		str(city.story.flags.keys()), str(shown), str(cz._has_questions()) if cz else "?",
		str(city.phone.APPS) if city.phone else "?"])
	get_tree().quit()
