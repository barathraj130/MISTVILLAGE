extends SkeletonModifier3D
## No snapping when whoever animates him changes (docs/HUMANS_AUDIT_2026-11-27.md, stage A2). His clips have two
## owners: his own AnimationTree (gait.gd: walking, running, crouching, the air) and the AnimationPlayer, which
## sitting, eating, the hospital, the story's scenes and fights play clips on directly. When one hands him to the
## other (or a clip is swapped for another with no blend), the pose jumped in one frame: measured in the movement
## lab, 39-63° on a bone sitting down and getting up, against 7° in a frame at a walk. Godot's own capture
## (AnimationMixer.capture) only blends value tracks, not a skeleton's bones, so it can't help here.
## So this modifier, first under his skeleton (before the foot IK, which then works on the blended pose): each
## frame it keeps the pose it showed; when the owner changes (the tree on or off, the player's clip changed) and the
## new pose is more than a few degrees from it, it fades from the pose that was showing to the new one over
## `fade_time` (eased). fade(t) starts one by hand.

@export var fade_time := 0.3
var ap: AnimationPlayer
var tree: AnimationTree
var _shown_p := PackedVector3Array()
var _shown_r: Array[Quaternion] = []
var _snap_p := PackedVector3Array()
var _snap_r: Array[Quaternion] = []
var _t := -1.0                       # seconds into a fade (or -1: none)
var _dur := 0.3
var _sig := ""
var fades := 0                       # (testing: how many fades so far)


static func attach(sk: Skeleton3D, anim: AnimationPlayer, at: AnimationTree) -> Node:
	var me: SkeletonModifier3D = load("res://scripts/pose_fade.gd").new()
	me.name = "PoseFade"
	me.ap = anim
	me.tree = at
	sk.add_child(me)
	var first := -1                                      # (before every other modifier)
	for c in sk.get_children():
		if c is SkeletonModifier3D and c != me:
			first = c.get_index()
			break
	if first >= 0:
		sk.move_child(me, first)
	return me


func fade(secs := -1.0) -> void:
	if _shown_r.is_empty():
		return
	_snap_p = _shown_p.duplicate()
	_snap_r = _shown_r.duplicate()
	_dur = fade_time if secs < 0.0 else secs
	_t = 0.0
	fades += 1


## Fade from a pose given bone by bone (local transforms): the pose a ragdoll came to rest in (ragdoll.gd), which the
## simulator set after this modifier had run, so it never was this one's "shown".
func fade_from(local: Array[Transform3D], secs := -1.0) -> void:
	_snap_p.resize(local.size())
	_snap_r.resize(local.size())
	for i in local.size():
		_snap_p[i] = local[i].origin
		_snap_r[i] = local[i].basis.get_rotation_quaternion()
	_dur = fade_time if secs < 0.0 else secs
	_t = 0.0
	fades += 1
	_sig = _owner()                                      # (and not a second fade from the hand-over itself)


func _owner() -> String:
	var a := ""
	if ap and ap.is_playing():
		a = str(ap.current_animation)
	return "%s|%s" % [str(tree.active) if tree else "-", a]


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	var n := sk.get_bone_count()
	var sig := _owner()
	if sig != _sig and _sig != "" and _shown_r.size() == n:
		var worst := 0.0                                 # (only if it would show: a few degrees on some bone)
		for i in n:
			worst = maxf(worst, _shown_r[i].angle_to(sk.get_bone_pose_rotation(i)))
			if worst > 0.1:
				break
		if worst > 0.1:
			fade()
	_sig = sig
	if _t >= 0.0 and _snap_r.size() == n:
		_t += delta
		var k := clampf(_t / maxf(_dur, 0.01), 0.0, 1.0)
		k = k * k * (3.0 - 2.0 * k)
		for i in n:
			sk.set_bone_pose_rotation(i, _snap_r[i].slerp(sk.get_bone_pose_rotation(i), k))
			sk.set_bone_pose_position(i, _snap_p[i].lerp(sk.get_bone_pose_position(i), k))
		if k >= 1.0:
			_t = -1.0
	if _shown_r.size() != n:
		_shown_r.resize(n)
		_shown_p.resize(n)
	for i in n:
		_shown_r[i] = sk.get_bone_pose_rotation(i)
		_shown_p[i] = sk.get_bone_pose_position(i)
