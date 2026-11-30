extends Node
## Animation by distance (docs/HUMANS_AUDIT_2026-11-27.md, stage A8): the people around the city animated as often as
## they can be seen to need it, not all every frame. Each registered person's AnimationPlayer is advanced here by hand
## (its callback mode MANUAL), by how far they are from the camera and whether it sees them:
##   under 20 m     every frame
##   20-45 m        30 times a second
##   45-90 m        10 times a second
##   beyond         5 times a second
##   out of view    4 times a second (their walk kept in step: the time is all advanced, only less often)
##   hidden         not at all (the time still kept, given when they're shown again)
## The people advanced on one frame are spread over the frames (by their place in the list), so the cost is even.
## The player and the story's actors aren't registered: they're always full.
##   AnimLod.track(person)    register (from npc_loco.gd and crowd_clips.gd); freed people drop out by themselves
##   --noanimlod              off (every player as it was), to compare
## Close up (under 20 m, seen) a person's feet are put on the ground under each (npc_feet.gd), when the city has given
## the ground (ground_fn); off again beyond.
## Static: one runner made under the tree's root when the first person is registered.

const TIERS := [[20.0, 0.0], [45.0, 1.0 / 30.0], [90.0, 0.1], [INF, 0.2]]   # [up to m, at least s between updates]
const OUT_OF_VIEW := 0.25

static var _runner: Node = null
static var off := false
static var ground_fn: Callable                          # (x, y, z) -> the ground's height there or NAN (the city's
                                                        #  ground_near, through vehicles): npc_feet.gd near the camera
const NpcFeet := preload("res://scripts/people/npc_feet.gd")
const FEET_NEAR := 20.0

var _people: Array = []                                 # [AnimationPlayer, Node3D, seconds owed, seconds since]
var _frame := 0
var updated := 0                                        # (testing: players advanced on the last frame)
var tracked := 0


static func track(person: Node) -> void:
	if off or "--noanimlod" in OS.get_cmdline_user_args():
		off = true
		return
	if not person is Node3D or not person.is_inside_tree():
		if person is Node3D:
			person.tree_entered.connect(track.bind(person), CONNECT_ONE_SHOT)
		return
	if person.has_meta("anim_lod"):
		return
	var aps := person.find_children("*", "AnimationPlayer", true, false)
	if aps.is_empty():
		return
	if _runner == null or not is_instance_valid(_runner):
		_runner = load("res://scripts/people/anim_lod.gd").new()
		_runner.name = "AnimLod"
		person.get_tree().root.add_child.call_deferred(_runner)
	person.set_meta("anim_lod", true)
	var ap := aps[0] as AnimationPlayer
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_runner._people.append([ap, person, 0.0, 0.0, null, false])   # [.., their feet (npc_feet.gd), tried to make them]


static func runner() -> Node:
	return _runner


func _process(dt: float) -> void:
	_frame += 1
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam else Vector3.ZERO
	updated = 0
	var keep: Array = []
	for i in _people.size():
		var e: Array = _people[i]
		var ap = e[0]
		var who = e[1]
		if not is_instance_valid(ap) or not is_instance_valid(who):
			continue
		keep.append(e)
		e[2] = float(e[2]) + dt
		e[3] = float(e[3]) + dt
		var n := who as Node3D
		if not n.is_visible_in_tree():
			continue
		var at := n.global_position + Vector3.UP
		var every := OUT_OF_VIEW
		var near := false
		if cam == null or cam.is_position_in_frustum(at):
			var d := eye.distance_to(at)
			near = d < FEET_NEAR
			for t in TIERS:
				if d <= float(t[0]):
					every = float(t[1])
					break
		if near and e[4] == null and not bool(e[5]) and ground_fn.is_valid():   # (feet on the ground, close up)
			e[5] = true
			e[4] = NpcFeet.attach(n, ground_fn)
		if e[4] != null and is_instance_valid(e[4]) and bool(e[4].on) != near:
			e[4].set_on(near)
		# (an update when it's due, spread: those due this often take turns by their place in the list)
		if float(e[3]) + 0.0001 < every or (every > 0.0 and (_frame + i) % 2 == 1 and float(e[3]) < every * 1.5):
			continue
		(ap as AnimationPlayer).advance(float(e[2]))
		e[2] = 0.0
		e[3] = 0.0
		updated += 1
	_people = keep
	tracked = _people.size()
