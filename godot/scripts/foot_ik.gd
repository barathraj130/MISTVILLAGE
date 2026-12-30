extends SkeletonModifier3D
## His feet on the ground they're over: on a stair, a kerb or a slope, each foot finds the step under it and the
## hips come down so the lower foot reaches its step, the knee of the higher one bending (TwoBoneIK3D, one setting a
## leg). On flat ground it changes nothing: each foot's target is where the clip already put it.
## Runs as a modifier before the leg IK, under the skeleton: it reads the clip's pose (the animation is applied
## before modifiers), rays down under each foot, lowers the pelvis and sets the IK's targets and knee poles.
##   setup(player)   made by player.gd for its model (the cast's bones: pelvis, thigh/calf/foot_l/r)
## Off in the air, running (a runner's feet barely touch) and when a scene moves him.
## Foot locking (walking): a foot that comes down stays where it landed while it carries him (the clip's foot,
## which drifts a little as the leg swings round the hip, held to that spot; the knee bends to suit), let go as
## its heel lifts, or if holding it would stretch the leg. No sliding, starting, stopping, turning.
const SIDES := ["l", "r"]
const MAX_DROP := 0.32               # the hips come down at most this much (a tall step, half a stair more)
const REACH := 0.55                  # rays look this far above and below his feet
const STEP_FAR := 0.14               # turning or standing: a held foot this far from where the body wants it steps there
const STEP_LIFT := 0.07              # how high it lifts for that step (m)
const STEP_TWIST := 0.6              # …or when the body has turned this far (rad, ~35°) past the way it lies

var player: CharacterBody3D
var ik: TwoBoneIK3D
var _targets := {}
var _poles := {}
var _drop := 0.0                     # the hips lowered, metres (smoothed)
var _w := 0.0                        # how much the IK has his legs (smoothed 0..1)
var _ground := {"l": 0.0, "r": 0.0}  # each foot's ground relative to his feet, metres (smoothed)
var _pelvis := -1
var _bones := {}
var debug := ""
var state := {"l": "", "r": ""}     # (testing: each foot held / on its toes / free, P: the pivot branch, for --gaittest)
var _ball_lock := {"l": Vector3.INF, "r": Vector3.INF}   # (walking, pushing off: where the ball of the foot stands)
var lock_on := true                  # (testing: --nofootlock, to compare)
var _lock := {"l": Vector3.INF, "r": Vector3.INF}   # where each foot landed (world), or INF: not held
var _lock_w := {"l": 0.0, "r": 0.0}
var _lock_b := {"l": Basis(), "r": Basis()}          # (turning or standing: the way a held foot lay when it landed, world)
var _let_go := {"l": Vector3.INF, "r": Vector3.INF}   # where a foot was held as it was let go
var _stretched := {"l": false, "r": false}
var _prev_t := {"l": Vector3.INF, "r": Vector3.INF}
const SETTLE_V := 0.5
var _old_settle := "--oldsettle" in OS.get_cmdline_user_args()           # let go for stretching: not held again till it has lifted
var _ik_w := 0.0                     # the leg IK's influence, eased
var align: Node                      # foot_align.gd, after the leg IK
var _floor_w := 0.0                  # on the ground (any pace): his feet kept out of it
var _ball_rest := 1.0                # the ball of the foot's height standing (m; learned; 1: not yet)
var _ankle_low := 0.12               # the lowest his ankles come over the ground in the clips (m), learned


## Under the model's skeleton: this modifier, then the leg IK. False if the model hasn't the legs' bones.
static func attach(p: CharacterBody3D, model: Node3D) -> Node:
	var sks := model.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return null
	var sk := sks[0] as Skeleton3D
	for b in ["pelvis", "thigh_l", "calf_l", "foot_l", "thigh_r", "calf_r", "foot_r"]:
		if sk.find_bone(b) < 0:
			return null
	var me: SkeletonModifier3D = load("res://scripts/foot_ik.gd").new()
	me.name = "FootPlant"
	me.player = p
	sk.add_child(me)
	me._setup(sk)
	return me


func _setup(sk: Skeleton3D) -> void:
	_pelvis = sk.find_bone("pelvis")
	ik = TwoBoneIK3D.new()
	ik.name = "LegIK"
	ik.setting_count = 2
	sk.add_child(ik)
	for i in 2:
		var s: String = SIDES[i]
		_bones[s] = [sk.find_bone("thigh_" + s), sk.find_bone("calf_" + s), sk.find_bone("foot_" + s), sk.find_bone("ball_" + s)]
		ik.set_root_bone_name(i, "thigh_" + s)
		ik.set_middle_bone_name(i, "calf_" + s)
		ik.set_end_bone_name(i, "foot_" + s)
		var t := Node3D.new()
		t.name = "Foot_" + s
		player.add_child(t)
		t.top_level = true
		_targets[s] = t
		var pl := Node3D.new()
		pl.name = "Knee_" + s
		player.add_child(pl)
		pl.top_level = true
		_poles[s] = pl
		ik.set_target_node(i, ik.get_path_to(t))
		ik.set_pole_node(i, ik.get_path_to(pl))
	ik.influence = 0.0
	align = load("res://scripts/foot_align.gd").new()
	align.name = "FootAlign"
	sk.add_child(align)                                  # (after the leg IK: the feet laid as the clip lays them)


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or player == null:
		return
	var sp := Vector2(player.velocity.x, player.velocity.z).length()
	var on: bool = player.is_on_floor() and sp < 2.6 and not player.get("scripted") and player.get("_down") == 0.0
	var g8 = player.get("gait")                          # (not while a seat, a scene or a fight has his clips: the
	var own: bool = g8 == null or (not g8.held and g8.tree != null and g8.tree.active)   #  sitting knee flipped 95°)
	var grounded: bool = player.is_on_floor() and not player.get("scripted") and player.get("_down") == 0.0 and own
	_floor_w = move_toward(_floor_w, 1.0 if grounded else 0.0, delta * 6.0)
	if lock_on and "--nofootlock" in OS.get_cmdline_user_args():
		lock_on = false
	_w = move_toward(_w, 1.0 if on else 0.0, delta * 4.0)
	# (where the skeleton is DRAWN, not where its body is: the body moves in physics steps and is drawn smoothly
	#  between them; the leg IK places the feet against the drawn skeleton, so targets worked out from the stepped
	#  body put the feet a step's worth off it, back and forth each frame: his feet seemed to slide, ~0.4 m/s at
	#  45 frames a second, none at 60. The user, 2026-12-27: "feet sliding front")
	var xf := sk.get_global_transform_interpolated() if sk.is_inside_tree() else sk.global_transform
	var base := player.global_position.y + (player.get("model") as Node3D).position.y
	var space := player.get_world_3d().direct_space_state
	var feet := {}
	for s in SIDES:
		var f: Vector3 = xf * sk.get_bone_global_pose(_bones[s][2]).origin
		feet[s] = f
		var g := 0.0
		if _w > 0.0:
			var q := PhysicsRayQueryParameters3D.create(Vector3(f.x, base + REACH, f.z), Vector3(f.x, base - REACH, f.z))
			q.exclude = [player.get_rid()]
			var hit := space.intersect_ray(q)
			if not hit.is_empty() and (hit["normal"] as Vector3).y > 0.6:
				g = clampf(float(hit["position"].y) - base, -REACH, REACH)
		_ground[s] = lerpf(_ground[s], g, 1.0 - exp(-delta * 18.0))
	var want := clampf(-minf(_ground["l"], _ground["r"]), 0.0, MAX_DROP) * _w
	_drop = lerpf(_drop, want, 1.0 - exp(-delta * 10.0))
	if _drop > 0.001:                                    # the hips down: in the pelvis's parent's space
		var par := sk.get_bone_parent(_pelvis)
		var pb := (xf.basis * (sk.get_bone_global_pose(par).basis if par >= 0 else Basis())).inverse()
		var pose := sk.get_bone_pose_position(_pelvis)
		sk.set_bone_pose_position(_pelvis, pose + pb * Vector3(0, -_drop, 0))
	var fwd := (player.get("model") as Node3D).global_basis.z.normalized()
	var locking := false
	# Turning on the spot (the user 2026-12-21: "fix the feet slipping when turning"): his speed is ~0 there, so the
	# feet weren't held and swung round with him, ~0.6 m/s along the floor. Now held turning and standing too; a foot
	# left too far from where the turned body wants it lifts and steps there (STEP_FAR, the ease below).
	var turning: bool = absf(float(player.get("_turn_rate") if player.get("_turn_rate") != null else 0.0)) > 0.4 and sp < 0.35
	for s in SIDES:                                      # (the clip's lie of each foot, before the IK moves the leg)
		align.want[_bones[s][2]] = sk.get_bone_global_pose(_bones[s][2]).basis
	for s in SIDES:
		var f: Vector3 = feet[s]
		var t := f + Vector3(0, _ground[s], 0)          # the clip's lift kept, over this foot's own ground
		var lift: float = f.y - base                    # (the clip's ankle over his feet' level)
		if sp < 0.05 and _w > 0.9:
			_ankle_low = lerpf(_ankle_low, minf(_ankle_low, lift), 0.5)   # (standing: the ankle at rest)
			if _bones[s][3] >= 0:                        # (and the ball of the foot)
				var by := (xf * sk.get_bone_global_pose(_bones[s][3]).origin).y - base
				_ball_rest = clampf(by if _ball_rest > 0.5 else lerpf(_ball_rest, by, 0.05), 0.0, 0.03)   # (smoothed, not the
				# lowest: just stopped, the blend still has a foot low, and the lowest learned 2 cm under the floor)
		var standing_hold: bool = sp <= 0.1 and _lock[s] != Vector3.INF   # (held where he stopped or turned: no glide)
		var down := lock_on and _w > 0.5 and (sp > 0.1 or turning or standing_hold) and lift < _ankle_low + 0.025
		if not down:
			_stretched[s] = false
		var clip_b: Basis = (xf.basis * sk.get_bone_global_pose(_bones[s][2]).basis).orthonormalized()
		var fv := 0.0                                    # (how fast the clip's foot goes over the ground, m/s)
		if _prev_t[s] != Vector3.INF and delta > 0.0:
			fv = Vector2(t.x - _prev_t[s].x, t.z - _prev_t[s].z).length() / delta
		_prev_t[s] = t
		var g9 = player.get("gait")
		var walking: bool = sp > 0.35 and sp < 2.5 and absf(float(player.get("_turn_rate"))) < 1.0 and (g9 == null or (not g9.crouched and str(g9.state) in ["slow", "walk", "fast"]))
		var settled := not walking or fv < SETTLE_V or _old_settle   # (walking forward: held once it's at rest on the
		if down and _lock[s] == Vector3.INF and not _stretched[s] and settled:   #  floor, not while still coming in
			_lock[s] = t                                 # (it lands: here)              #  low to land: held there early,
																						 #  the clip took it 30 cm on and
																						 #  it was let go to slide, the user
																						 #  2026-12-30: "feet look wrong")
			_lock_b[s] = clip_b
		if not down:
			_lock[s] = Vector3.INF
		var held: Vector3 = _lock[s]
		var far := 0.3 if sp > 0.35 else STEP_FAR             # (walking: let go only if it would stretch the leg)
		var twist := 0.0                                     # (turning: how far the body has turned past the held foot)
		if held != Vector3.INF and sp <= 0.35:
			twist = Quaternion(clip_b).angle_to(Quaternion(_lock_b[s]))
		var o: String = "r" if s == "l" else "l"            # (one foot at a time: it steps only while the other is down
		var other_down: bool = _lock[o] != Vector3.INF and float(_lock_w[o]) >= 0.99   #  and held, a step, not a hop)
		var gap := Vector2(held.x - t.x, held.z - t.z).length() if held != Vector3.INF else 0.0
		if held != Vector3.INF and (gap > 0.3 or (sp <= 0.35 and other_down and (gap > far or twist > STEP_TWIST)) \
				or (sp > 0.35 and gap > far)):
			_lock[s] = Vector3.INF                        # (holding it would stretch the leg: let go, and not held again
			held = Vector3.INF                            #  till it has lifted: re-held at once a frame later, it jumped)
			_stretched[s] = true
		# pushing off (the user 2026-12-21: "fix the turns"): the recorded walk lifts the heel before each step, the
		# foot rolling onto its ball; let go at heel-off it slid on its toes, 1-2 m/s in a turn. Now held by the
		# ball while that's on the floor: the ankle goes where the clip has it from the ball (its heel rise and
		# angle kept), the ball stays. Let go as the ball lifts or the leg would stretch.
		var toe := false
		if _bones[s][3] >= 0:
			var bw: Vector3 = xf * sk.get_bone_global_pose(_bones[s][3]).origin
			var ball_h: float = bw.y + float(_ground[s]) - base - _ball_rest
			var off := Vector3(bw.x - f.x, 0.0, bw.z - f.z)
			if lock_on and sp > 0.35 and not down and ball_h < 0.015 and _ball_lock[s] == Vector3.INF \
					and float(_lock_w[s]) >= 0.99 and _let_go[s] != Vector3.INF:
				_ball_lock[s] = _let_go[s] + off             # (from where the ankle was held: no jump)
			if _ball_lock[s] != Vector3.INF:
				var at := Vector3(_ball_lock[s].x - off.x, t.y, _ball_lock[s].z - off.z)
				if down:                                  # (back down on its heel: held there again)
					_lock[s] = at
					held = at
					_ball_lock[s] = Vector3.INF
				elif sp <= 0.35 or ball_h > 0.015 or Vector2(at.x - t.x, at.z - t.z).length() > 0.3:
					_ball_lock[s] = Vector3.INF
				else:
					held = at
					toe = true
		state[s] = ("P" if sp <= 0.35 else "W") + ("toe" if toe else ("held" if held != Vector3.INF else ("free_down" if down else "free_up")))
		var slow_step: bool = sp <= 0.35 and _stretched[s]    # (turning or standing: let go means a step, not a glide)
		_lock_w[s] = move_toward(float(_lock_w[s]), 1.0 if held != Vector3.INF else 0.0, delta * (30.0 if held != Vector3.INF else (4.5 if slow_step else 8.0)))
		if sp <= 0.35 and float(_lock_w[s]) > 0.0:          # (the foot kept the way it lay, not swivelling with him;
			var q_clip := Quaternion(sk.get_bone_global_pose(_bones[s][2]).basis.orthonormalized())   #  turned back
			var q_held := Quaternion((xf.basis.inverse() * _lock_b[s]).orthonormalized())          #  as it steps)
			align.want[_bones[s][2]] = Basis(q_clip.slerp(q_held, float(_lock_w[s])))
		if slow_step and held == Vector3.INF and float(_lock_w[s]) <= 0.0:
			_stretched[s] = false                         # (the step's done: it's held again where it came down)
		if held != Vector3.INF:
			_let_go[s] = held
		var from: Vector3 = held if held != Vector3.INF else _let_go[s]
		if from != Vector3.INF and float(_lock_w[s]) > 0.0:  # (let go, it eases back to the clip's foot from where it
			t = Vector3(from.x, t.y, from.z).lerp(t, 1.0 - float(_lock_w[s]))   #  was held: it snapped there before,
			locking = true                               #  up to 30 cm in a frame, at every start and stop)
			if slow_step and held == Vector3.INF:       # (stepping round: the foot up off the floor on the way)
				t.y += STEP_LIFT * sin(PI * float(_lock_w[s]))
		elif held == Vector3.INF:
			_let_go[s] = Vector3.INF
		# never into the ground, at any pace (2026-11-27): the heel (ankle) and the ball no lower over this foot's
		# ground than standing. Two paces blending, or the crouch and standing, put a ball of the foot up to 8 cm under
		# the floor (and a run had no foot IK at all). Lifted by what it's under; foot_align.gd keeps the foot's lie.
		var gy := base + float(_ground[s])
		var ball_y := (xf * sk.get_bone_global_pose(_bones[s][3]).origin).y if _bones[s][3] >= 0 and _ball_rest < 0.5 else INF
		var need := maxf(_ankle_low - (t.y - gy), (_ball_rest - (ball_y - gy)) if ball_y != INF else 0.0)
		if need > 0.005 and _floor_w > 0.0:
			t.y += need * _floor_w
		(_targets[s] as Node3D).global_position = t
		var knee: Vector3 = xf * sk.get_bone_global_pose(_bones[s][1]).origin
		(_poles[s] as Node3D).global_position = knee + fwd * 0.6
	var want_ik := _w if (_drop > 0.005 or absf(_ground["l"]) > 0.01 or absf(_ground["r"]) > 0.01 or locking) else 0.0
	want_ik = maxf(want_ik, _floor_w)                    # (on the ground the legs stay the IK's, at any pace: switched
	_ik_w = move_toward(_ik_w, want_ik, delta * 6.0)     #  on only for a foot under the floor, it flickered each stride)    # (eased: switched straight on as the first foot locked, off
	ik.influence = _ik_w                                 #  at a stop, it popped the knee 29-39° in a frame)
	align.weight = _ik_w
	debug = "feet %+.2f %+.2f  hips -%.2f  ik %.2f" % [_ground["l"], _ground["r"], _drop, ik.influence]
