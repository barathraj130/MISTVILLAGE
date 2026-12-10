extends RefCounted
## Everyone's walk (docs/HUMANS_AUDIT_2026-11-27.md, stage A7): the foot-path Walk, WalkShort and Run made on one crowd
## man and one crowd woman (tools/humans/karthik_loco.py --npc: npc_loco_m.glb, npc_loco_w.glb), put on any person
## of the same 53-bone rig as the library "npc". Their own Walk clips were made by joint angles (the planted foot slid
## against the ground), held a frame each cycle, and were played on guessed strides (1.25, 1.18, 0.85 m).
##   add(person, sex, short)   the clips, once per model (shared by every person made from it); false if the rig isn't
##                             the crowd's (the Sketchfab people keep their own)
##   clip(person, name)        "Walk" → "npc/Walk" (or "npc/WalkShort" for a saree or a veshti), "Run" → "npc/Run",
##                             crowd/WalkPhone, crowd/WalkCarry and StepTurn → their npc/ versions; anything else as it is
##   stop_ok(person, ap)       on a walk clip, whether now is a moment to stop on: the swinging foot passing the standing
##                             one (it comes down beside it), not mid-stride (the feet slid together in the blend)
##   stride(person, name)      metres one cycle of that clip covers on this person (the source's, scaled to their legs)
## A clip goes on as its bones' turns only, plus the hips' place scaled by the leg-length ratio (a shorter person's
## hips lower by as much, so the feet stay on the ground). crowd_clips.gd's way of carrying clips, with the height.

const AnimLod := preload("res://scripts/people/anim_lod.gd")
const SRC := {"m": "res://assets/people/npc_loco_m.glb", "w": "res://assets/people/npc_loco_w.glb"}
const S := {"Walk": 1.45, "WalkShort": 1.044, "Run": 2.62, "WalkPhone": 1.45, "WalkCarry": 1.45}   # m a cycle on the
# source body (karthik_loco.py NPC: WalkPhone and WalkCarry are the walk with crowd_clips.py's phone and bag arms)

## Who walks with short steps (the women in a churidar), and who is a woman, by model (crowd_cast.py CROWD, story_cast.py
## CAST). (No veshti now, 2026-12-10: crowd_m3, Raghavan and Muniyandi wear trousers and walk as other men.)
const SHORT := ["crowd_w1", "crowd_w2", "crowd_w3", "crowd_w6", "story_amma"]
const WOMEN := ["story_amma", "story_divya", "story_selvi"]

static var _src := {}                                   # sex → {"anims": {name: Animation}, "leg": m, "pelvis": Vector3}
static var _libs := {}                                  # model path + sex → [AnimationLibrary, ratio]


static func _leg(sk: Skeleton3D) -> float:
	var t := sk.find_bone("thigh_l")
	var c := sk.find_bone("calf_l")
	var f := sk.find_bone("foot_l")
	if t < 0 or c < 0 or f < 0:
		return 0.0
	var a := sk.get_bone_global_rest(t).origin
	var b := sk.get_bone_global_rest(c).origin
	return a.distance_to(b) + b.distance_to(sk.get_bone_global_rest(f).origin)


static func _source(sex: String) -> Dictionary:
	if _src.has(sex):
		return _src[sex]
	var out := {}
	if ResourceLoader.exists(SRC[sex]):
		var n := (load(SRC[sex]) as PackedScene).instantiate()
		var ap := n.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		var sk := n.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var anims := {}
		for nm in ap.get_animation_list():
			anims[str(nm)] = ap.get_animation(nm)
		out = {"anims": anims, "leg": _leg(sk), "pelvis": sk.get_bone_rest(sk.find_bone("pelvis")).origin}
		n.free()
	_src[sex] = out
	return out


static func add(person: Node, sex: String, short := false, lod := true) -> bool:
	var aps := person.find_children("*", "AnimationPlayer", true, false)
	var sks := person.find_children("*", "Skeleton3D", true, false)
	if aps.is_empty() or sks.is_empty():
		return false
	var ap := aps[0] as AnimationPlayer
	var sk := sks[0] as Skeleton3D
	if sk.get_bone_count() != 53 or sk.find_bone("ball_l") < 0:   # (only the crowd's rig: other bones, other axes)
		return false
	var src := _source("w" if sex.begins_with("w") or sex.begins_with("f") else "m")
	if src.is_empty() or float(src["leg"]) <= 0.0:
		return false
	var key: String = (person.scene_file_path if person.scene_file_path != "" else str(person.name)) + "|" + sex
	if not _libs.has(key):
		var ratio := _leg(sk) / float(src["leg"])
		var pel := sk.find_bone("pelvis")
		var my_pel := sk.get_bone_rest(pel).origin
		var skp := String(ap.get_node(ap.root_node).get_path_to(sk))
		var lib := AnimationLibrary.new()
		for nm in src["anims"]:
			var a := (src["anims"][nm] as Animation).duplicate(true) as Animation
			for t in range(a.get_track_count() - 1, -1, -1):
				var bone := String(a.track_get_path(t)).get_slice(":", 1)
				var ty := a.track_get_type(t)
				if ty == Animation.TYPE_SCALE_3D or (ty == Animation.TYPE_POSITION_3D and bone != "pelvis") or sk.find_bone(bone) < 0:
					a.remove_track(t)
					continue
				a.track_set_path(t, NodePath(skp + ":" + bone))
				if ty == Animation.TYPE_POSITION_3D:     # (the hips: as far off their rest as the source's, by the legs)
					for k in a.track_get_key_count(t):
						var v: Vector3 = a.track_get_key_value(t, k)
						a.track_set_key_value(t, k, my_pel + (v - (src["pelvis"] as Vector3)) * ratio)
			a.loop_mode = Animation.LOOP_LINEAR
			lib.add_animation(nm, a)
		_libs[key] = [lib, ratio]
	if not ap.has_animation_library("npc"):
		ap.add_animation_library("npc", _libs[key][0])
	person.set_meta("npc_loco", float(_libs[key][1]))
	person.set_meta("npc_has", (_libs[key][0] as AnimationLibrary).get_animation_list())
	person.set_meta("npc_short", short)
	if lod:
		AnimLod.track(person)                            # (animated by distance: anim_lod.gd)
	return true


## add() by the model's name ("crowd_w3", "story_amma"...), its sex and steps from the lists above.
static func add_for(person: Node, model: String, lod := true) -> bool:
	model = model.get_file().get_basename()
	var w := model.begins_with("crowd_w") or model in WOMEN
	return add(person, "w" if w else "m", model in SHORT, lod)


static func clip(person: Node, name: String) -> String:
	if not person.has_meta("npc_loco"):
		return name
	var want := ""
	if name == "Walk":
		want = "WalkShort" if bool(person.get_meta("npc_short", false)) else "Walk"
	elif name == "Run":
		want = "Run"
	elif name == "crowd/WalkPhone" or name == "crowd/WalkCarry":   # (on the phone, with a bag: the same feet)
		want = name.substr(6)
	elif name == "StepTurn":                            # (stepping round on the spot)
		want = name
	if want != "" and StringName(want) in person.get_meta("npc_has", []):
		return "npc/" + want
	return name


static func stop_ok(person: Node, ap: AnimationPlayer) -> bool:
	var c := str(ap.current_animation)
	if not c.begins_with("npc/Walk") or ap.current_animation_length <= 0.0:
		return true
	var ph := fposmod(ap.current_animation_position / ap.current_animation_length, 0.5)   # (left 0.06, right 0.56:
	return absf(ph - 0.06) < 0.07                                                          #  the two feet alike)


## Metres a cycle of `name` (as clip() gives it) covers on this person; 0 if it isn't one of these.
static func stride(person: Node, name: String) -> float:
	if not person.has_meta("npc_loco") or not name.begins_with("npc/"):
		return 0.0
	var size := (person as Node3D).scale.x if person is Node3D else 1.0   # (the walkers vary their people's size)
	return float(S.get(name.substr(4), 0.0)) * float(person.get_meta("npc_loco")) * size
