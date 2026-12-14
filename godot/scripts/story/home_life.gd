extends Node
## Amma and Divya busy at home (the user, 2026-12-14: "make divya and amma do things at home"; they had stood
## still, staring): while the house is his to walk (the story's "home" steps) and the scene gave them nothing to do,
## each goes from one everyday thing to the next, with what it needs in her hand: Amma at the stove stirs with a
## ladle, wipes the counter, puts things in their place; elsewhere she folds clothes or sweeps; Divya looks at her
## phone, sweeps, folds. The clips are the crowd's (crowd_clips.gd, on their own rig). Talk and cutscenes leave them
## alone: the scene's own pose wins (story.gd removes this when a scene gives an "anim").

const CrowdClips := preload("res://scripts/city/crowd_clips.gd")

## who, where → [clip, what's in her hand, seconds at it (min, max)]
const PLAN := {
	"amma_kitchen": [["Stir", "ladle", 14.0, 24.0], ["Wipe", "cloth", 8.0, 14.0], ["Arrange", "", 8.0, 12.0], ["Stir", "ladle", 10.0, 18.0]],
	"amma": [["Fold", "", 10.0, 18.0], ["Sweep", "broom", 10.0, 16.0], ["PhoneLook", "phone", 6.0, 10.0]],
	"divya": [["PhoneLook", "phone", 12.0, 22.0], ["Sweep", "broom", 8.0, 14.0], ["Fold", "", 8.0, 14.0], ["PhoneLook", "phone", 10.0, 16.0]],
}

var actor: Node3D
var story: Node
var plan: Array = []
var _i := -1
var _t := 0.0
var _rng := RandomNumberGenerator.new()


## For this person at this mark; false if there's nothing for them to do there.
func setup(a: Node3D, st: Node, who: String, mark: String) -> bool:
	actor = a
	story = st
	plan = PLAN.get(mark, PLAN.get(who, []))
	if plan.is_empty() or a.get("model") == null:
		return false
	if not CrowdClips.add(a.model, "w", true):
		return false
	_rng.seed = hash(who + mark)
	_i = _rng.randi() % plan.size() - 1
	_t = 0.0
	return true


func _process(dt: float) -> void:
	if actor == null or not is_instance_valid(actor) or not actor.visible:
		return
	if story == null or str(story.cur.get("do", "")) != "home":      # (a talk, a cutscene: theirs to pose)
		return
	_t -= dt
	if _t > 0.0:
		return
	_i = (_i + 1) % plan.size()
	var p: Array = plan[_i]
	var clip := "crowd/" + str(p[0])
	var ap: AnimationPlayer = actor.get("anim")
	if ap and ap.has_animation(clip):                  # (a chore goes on as long as she's at it: some clips play once)
		ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	actor.play(clip)
	CrowdClips.hold(actor.model, str(p[1]))
	_t = _rng.randf_range(float(p[2]), float(p[3]))


## Done: nothing in her hands any more (the scene takes her over).
func stop() -> void:
	if actor and is_instance_valid(actor) and actor.get("model"):
		CrowdClips.hold(actor.model, "")
	if get_parent():
		get_parent().remove_child(self)                  # (its name free at once for the next)
	queue_free()
