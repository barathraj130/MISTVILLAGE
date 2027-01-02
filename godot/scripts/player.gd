extends CharacterBody3D
## You on foot: one of our own Blender-made people (tools/people.py) with idle / walk / run
## animations, seen from a third-person camera on a spring arm (it pulls in rather than going
## through walls). V switches to first person. The mouse turns the view; the body turns to face
## the way you walk, as a person does: it gets going and slows down over a few steps, turns at a
## person's pace (slowing to turn sharply, leaning a little into a curve), stands facing where it
## stopped while you look about, and rises onto a step rather than jumping up it.
## His body (OPEN_WORLD_PLAN phase 5): his feet find the step each is over (foot_ik.gd: the hips come down, the
## higher knee bends); knocked by someone running into him, or landing from a height, he stumbles a few steps to
## catch himself, or, knocked harder, goes over: a pendulum from his feet (the push starts it, gravity finishes
## it), down on the ground a moment, then up again. knock(push) is how anything pushes him (people, the gang).
##   --falltest  testing: a light push, a hard one and a drop, pictures of each (user://fall_*.jpg)
##   --gaittest  testing: every pace, a stop, turns of 90° and 180°, a circle, a step back, getting his breath;
##               how far his planted foot slides (m/s, should be near 0) and a picture of each (user://gait_*.jpg)
##   --standtest=TAG testing: standing, seen from the front, back, left, right and the play camera, close on the
##               legs and whole (user://stand_<TAG>_*.jpg: a before and an after)
##   --stairtest testing: in a room with a stair (the story's climb: --storyfrom=138), up it from Mark_cut to
##               Mark_landing, his feet's IK printed, pictures from the side (user://stair_*.jpg)
const Prof := preload("res://scripts/drive/prof.gd")
const Settings := preload("res://scripts/settings.gd")

const STEP_HEIGHT := 0.6           # stone steps 15–25 cm; a footpath stands up to 0.57 over the road: a big step, but a step

@export var walk_speed := 1.4       # a person's pace: the Walk clip covers 1.18–1.5 m a cycle, so feet don't slide
@export var run_speed := 4.2        # a run: the Run clip covers 3.9–5.5 m
@export var jump_velocity := 4.2
@export var mouse_sensitivity := 0.0025

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var active := false
var head: Node3D
var camera: Camera3D
var spawn_point := Vector3.ZERO
var spawn_yaw := 0.0
var _pitch := 0.0
var third_person := true
var arm: SpringArm3D
var model: Node3D
var anim: AnimationPlayer
var _model_yaw := PI                # the body's facing in the world (radians, as rotation.y)
var _lean := 0.0
var _step_drop := 0.0               # a step just climbed: the body still catching up, metres
var _last_pos := Vector3.INF       # (a jump of metres in a frame is a teleport: the body faces as it was set)
const ACCEL := 3.5                  # m/s² getting going (walking pace in about half a second)
const DECEL := 5.0                  # m/s² coming to a stop
const TURN_RATE := 7.0              # how quickly the body swings round to the way you go, walking…
const TURN_RATE_RUN := 3.5          # …and running (momentum: no about-turn on the spot at a run)
var auto_input := Vector2.INF       # (testing: a move held as if from the keys, tests/movement_lab.gd)
var auto_run := false
var auto_pace := ""                 # (testing: slow, walk, fast, jog, sprint as if from the keys: gait.gd)
var debug_label: Label              # (development: --movedebug shows how he moves)
const AVATAR := "res://assets/people/person_man_shirt.glb"
## (opt-in, --customanims) the editable man in a shirt: the inherited scene of AVATAR with its "custom" library
## (scripts/people/person_custom_build.gd): Custom_Idle, Custom_Walk, Custom_Run played for Idle, Walk, Run. Off by
## default: nothing else changes until it's approved as the default.
const CUSTOM_AVATAR := "res://assets/people/person_man_shirt_custom.tscn"
static var custom_clips := "--customanims" in OS.get_cmdline_user_args()
static var avatar := ""            # who you are on foot, when not the default (the story: Karthik himself)
var avatar_run_stride := false     # a story cast model: its Run covers ~3.9 m/s at speed 1
var scripted := false              # a scene moves him (brush3d.gd): his clips and facing are its, not the walk's
var combat = null                   # in a fight (combat/player_combat.gd): his moves, facing and clips are its
const FootIK := preload("res://scripts/foot_ik.gd")
const Gait := preload("res://scripts/gait.gd")
const WaterPhysics := preload("res://scripts/physics/water_physics.gd")
const Splash := preload("res://scripts/physics/splash.gd")
const Profiles := preload("res://scripts/world/physics_profiles.gd")
var _lean_t := 0.0                     # how long he has been leaning into a movable (its push grows: physics_profiles.gd)
const Reach := preload("res://scripts/reach.gd")
const Ragdoll := preload("res://scripts/ragdoll.gd")
var ragdoll: Node                    # ragdoll.gd: a hard knock lets him fall limp (stage A5)
var hand_reach: Node                # reach.gd: his hand to a door, a drawer, a switch
var feet: Node                      # foot_ik.gd, on the model's skeleton
var gait: Node                      # gait.gd: his speeds, the AnimationTree, breath, ground, head, camera (Karthik)
var _want_yaw := INF                # where the keys say to go (the body's yaw), INF with none
var _turn_rate := 0.0               # how fast the body is turning (rad/s), for the clips and the head
var _sp_was := 0.0
var _accel := 0.0                   # along the way he faces, m/s² (smoothed): he leans into a start, back into a stop
var _back_t := 0.0                  # how long S alone has been held (a short one: a step or two backwards)
var _flinch := 0.0                  # walked into something: a moment's lean back
const TURN_IN_PLACE := 3.6          # rad/s stepping round on the spot (a half turn in under a second)
var _down := 0.0                    # 0 on his feet; 1 going over; 2 on the ground; 3 getting up
var _theta := 0.0                   # how far over he is (radians from upright)
var _omega := 0.0
var _axis := Vector3.RIGHT          # what he goes over about (level, across the push)
var _down_t := 0.0
var _stumble := 0.0                 # seconds still catching himself
var _stumble_dir := Vector3.ZERO
var _fall_vy := 0.0                 # how fast he was falling, the frame before he landed
var _air_t := 0.0                   # falling this long with nothing under him: through the ground (city rescue_fallen)
var last_floor := Vector3.INF       # where he last stood, every half second
const COM := 0.95                   # his centre of mass over his feet, metres (the pendulum's length)
signal fell                         # (on the ground: someone may come and help)


var _shape: CollisionShape3D
var _capsule: CapsuleShape3D


func _init() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	_shape = shape
	_capsule = capsule
	capsule.radius = 0.25                                # (a person's shoulders; 0.3 jammed on a stair's 30 cm tread)
	capsule.height = 1.75
	shape.shape = capsule
	shape.position.y = 0.875
	add_child(shape)
	head = Node3D.new()
	head.position.y = 1.62
	add_child(head)
	arm = SpringArm3D.new()
	arm.spring_length = 3.0
	arm.margin = 0.2
	arm.position = Vector3(0.35, 0.05, 0)              # over the right shoulder
	var probe := SphereShape3D.new()
	probe.radius = 0.2
	arm.shape = probe
	arm.add_excluded_object(get_rid())
	arm.collision_mask = 0                             # (the arm only holds the wanted length and the shoulder
	head.add_child(arm)                                #  offset now: _place_camera keeps it out of walls)
	camera = Camera3D.new()
	camera.near = 0.05
	camera.far = 40000.0
	camera.fov = 70.0
	head.add_child(camera)
	var who := avatar if avatar != "" else (CUSTOM_AVATAR if custom_clips and ResourceLoader.exists(CUSTOM_AVATAR) else AVATAR)
	avatar_run_stride = who.contains("/story_")          # the story cast's own Run (tools/humans/story_cast.py)
	if ResourceLoader.exists(who):
		model = (load(who) as PackedScene).instantiate() as Node3D
		model.set_meta("anim_lod", true)                 # (never the crowd's: anim_lod.gd took his player onto its own
														 #  clock and pinned his feet (npc_feet.gd) once he'd sat on a chair,
														 #  and he slid about the house after dinner, the user 2026-12-26)
		add_child(model)
		anim = model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		var cap := model.get_node_or_null("CustomAnimationPlayer") as AnimationPlayer
		if cap and cap.has_animation_library("custom") and not anim.has_animation_library("custom"):
			anim.add_animation_library("custom", cap.get_animation_library("custom"))   # (one player drives the
			cap.active = false                                                           #  skeleton: no two at once)
		for a in ["Idle", "Walk", "Run"]:
			if anim.has_animation(a):
				anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		feet = FootIK.attach(self, model)
		gait = Gait.attach(self, model, anim)
		var sks := model.find_children("*", "Skeleton3D", true, false)
		if not sks.is_empty():
			hand_reach = Reach.attach(self, sks[0])
			ragdoll = Ragdoll.attach(self, sks[0])
	_set_view(true)
	if "--movedebug" in OS.get_cmdline_user_args():
		var layer := CanvasLayer.new()
		layer.layer = 30
		add_child(layer)
		debug_label = Label.new()
		debug_label.position = Vector2(16, 120)
		debug_label.add_theme_font_size_override("font_size", 16)
		debug_label.add_theme_color_override("font_outline_color", Color.BLACK)
		debug_label.add_theme_constant_override("outline_size", 4)
		layer.add_child(debug_label)
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = STEP_HEIGHT + 0.05


func spawn_at(pos: Vector3, look_at_point: Vector3) -> void:
	spawn_point = pos + Vector3.UP * 0.3
	var d := look_at_point - pos
	spawn_yaw = atan2(-d.x, -d.z)
	_respawn()


func _respawn() -> void:
	global_position = spawn_point
	rotation.y = spawn_yaw
	velocity = Vector3.ZERO
	_model_yaw = spawn_yaw + PI                         # (the model faces +Z, the body -Z)


func _set_view(third: bool) -> void:
	third_person = third
	arm.spring_length = 3.0 if third else 0.0
	arm.position = Vector3(0.35, 0.05, 0) if third else Vector3.ZERO
	if model:
		model.visible = third


func activate() -> void:
	if not active and "--stairtest" in OS.get_cmdline_user_args() and not has_meta("stairtest"):
		set_meta("stairtest", true)
		_stair_test.call_deferred()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--standtest=") and not active and not has_meta("standtest"):
			set_meta("standtest", true)
			_stand_test.call_deferred(a.get_slice("=", 1))
	if not active and "--sittest" in OS.get_cmdline_user_args() and not has_meta("sittest"):
		set_meta("sittest", true)
		_sit_test.call_deferred()
	if not active and "--gaittest" in OS.get_cmdline_user_args() and not has_meta("gaittest"):
		set_meta("gaittest", true)
		_gait_test.call_deferred()
	if not active and "--falltest" in OS.get_cmdline_user_args() and not has_meta("falltest"):
		set_meta("falltest", true)
		_fall_test.call_deferred()
	active = true
	camera.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func deactivate() -> void:
	active = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotation.y -= event.relative.x * mouse_sensitivity * Settings.look()
		_pitch = clampf(_pitch - event.relative.y * mouse_sensitivity * Settings.look(), _pitch_lo(), 1.45)
		head.rotation.x = _pitch
		_look_idle = 0.0
	elif InputMap.has_action("camera_view") and event.is_action_pressed("camera_view"):
		_set_view(not third_person)
	elif event.is_action_pressed("release_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## How far down the camera may look: from behind him, not from over his head (the user, 2026-12-19: looking down
## steeply the camera went up through the ceiling and showed the roof). First person: right down, as before.
func _pitch_lo() -> float:
	return -0.7 if third_person else -1.45


## The camera out of walls, smooth (the user 2026-12-23: "fix the camera no shake no this angle"). Before, the spring
## arm cast from over his shoulder (inside the wall when he stood by one: the camera went through, and the room sits
## 200 m under the city, so it showed the city overhead) and a ceiling clamp moved the camera each frame against it
## (the shake). Now a ball cast from the middle of his head out to where the camera wants to be (the arm's offset and
## length, the gait's too); it comes in at once when something's in the way, goes back out slowly. Every frame.
const CAM_BALL := 0.18
var _cam_frac := 1.0
var _cam_ball: SphereShape3D
var _cam_close := false
var _cam_len_k := 1.0
const SELF_LAYER := 1 << 19                # (render layer 20: his body, when the camera is up at his head)


func _process(dt: float) -> void:
	if camera == null:
		return
	if not third_person:
		camera.position = Vector3.ZERO
		return
	var from := head.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * 3.5)
	q.exclude = [get_rid()]
	_indoors = not get_world_3d().direct_space_state.intersect_ray(q).is_empty()   # (a roof over him: a room)
	arm.position.x = lerpf(arm.position.x, 0.12 if _indoors else 0.35, 1.0 - exp(-dt * 3.0))
	_place_camera(dt)


func _place_camera(dt: float) -> void:
	var hb := head.global_basis.orthonormalized()
	var from := head.global_position
	# indoors nearer (the user 2026-12-23: "camera also not good"): 3 m is longer than the rooms, so it sat in the
	# next room looking through the doorway, the walls round the picture; 1.7 m kept it in his room, but cut him off at the
	# thighs: a back sliding along, no walk seen (the user 2026-12-26: "moves like camera"); 2.35 m and a little down shows it
	_cam_len_k = lerpf(_cam_len_k, 0.78 if _indoors else 1.0, 1.0 - exp(-dt * 2.0))
	var want := from + hb * (arm.position + Vector3(0.0, 0.0, arm.spring_length * _cam_len_k))
	var f := 1.0
	if want.distance_to(from) > 0.01:
		if _cam_ball == null:
			_cam_ball = SphereShape3D.new()
			_cam_ball.radius = CAM_BALL
		var sq := PhysicsShapeQueryParameters3D.new()
		sq.shape = _cam_ball
		sq.transform = Transform3D(Basis(), from)
		sq.motion = want - from
		sq.exclude = [get_rid()]
		var r := get_world_3d().direct_space_state.cast_motion(sq)
		f = float(r[0]) if r.size() > 0 else 1.0
	# in quickly but not in one frame (a doorway going by jumped it 0.5-1.6 m): eased at 18/s, the ball's radius
	# the room it has before it would touch; out slowly
	var len := maxf(want.distance_to(from), 0.01)
	var slack := CAM_BALL * 0.6 / len
	if f < _cam_frac:
		_cam_frac = maxf(lerpf(_cam_frac, f, 1.0 - exp(-dt * 18.0)), f - slack)
	else:
		_cam_frac = lerpf(_cam_frac, f, 1.0 - exp(-dt * 3.0))
	_cam_frac = minf(_cam_frac, f + slack)
	camera.global_transform = Transform3D(hb, from.lerp(want, _cam_frac))
	# backed against a wall the camera comes up to his head: then this camera doesn't draw him (his meshes on their
	# own render layer, seen by every other camera as before), not the inside of his head filling the screen
	var close := from.distance_to(camera.global_position) < 0.7 and arm.spring_length > 0.5
	if close != _cam_close:
		_cam_close = close
		if close and model:
			for mi in model.find_children("*", "GeometryInstance3D", true, false):
				(mi as GeometryInstance3D).layers = SELF_LAYER
		camera.cull_mask = (camera.cull_mask & ~SELF_LAYER) if close else (camera.cull_mask | SELF_LAYER)


## The camera comes back behind his head (the user, 2026-12-19: "every time camera should be at back of his head"):
## a moment after the mouse lets it be, it swings round behind him and levels to just over his shoulder; walking
## sideways it waits (turning it then would walk him in a circle).
var _look_idle := 0.0
var _indoors := false                 # a ceiling over him (_process): the camera nearer level, nearly behind his head
const BEHIND_AFTER := 0.8
func _behind_him(delta: float, input: Vector2) -> void:
	_look_idle += delta
	if not third_person or _look_idle < BEHIND_AFTER or model == null:
		return
	var k := 1.0 - exp(-delta * 3.0)
	if not (absf(input.x) > 0.3 and absf(input.x) > absf(input.y)):
		rotation.y = lerp_angle(rotation.y, _model_yaw - PI, k)
	_pitch = lerpf(_pitch, -0.2 if _indoors else -0.18, k)   # (indoors: about his eye height, not up under the
	head.rotation.x = _pitch                                  #  ceiling looking down; the user 2026-12-20 "the camera angle")


var _probe_t := 0.0
var _cp_t := 0.0
var _cp := {"n": 0, "blocked": 0, "jerk": 0.0, "jerk_max": 0.0, "near": 0}
var _cp_prev := []


## (testing) --camprobe: at 6 s he walks into the room's walls and corners, turning, for 18 s; each frame: is the
## camera behind a wall from his head (a ray head -> camera hits), how much it jerks (its second difference, less
## his own), pictures (user://camprobe_<n>.jpg); CAMPROBE printed at the end.
func _cam_probe(delta: float) -> void:
	_cp_t += delta
	if _cp_t < 6.0:
		return
	if _cp_t > 24.0:
		if auto_input != Vector2.INF:
			auto_input = Vector2.INF
			print("CAMPROBE frames %d  camera behind a wall %d  jerk avg %.4f m max %.4f m  camera at his head %d" % [
				_cp["n"], _cp["blocked"], float(_cp["jerk"]) / maxf(int(_cp["n"]), 1), _cp["jerk_max"], _cp["near"]])
		return
	var u := _cp_t - 6.0
	var pattern := [Vector2(0, -1), Vector2(1, -0.3), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1), Vector2(1, 0)]
	auto_input = pattern[int(u / 3.0) % pattern.size()]
	if camera == null or not camera.current:
		return
	var cpos := camera.global_position
	var hpos := head.global_position
	var q := PhysicsRayQueryParameters3D.create(hpos, cpos)
	q.exclude = [get_rid()]
	_cp["n"] += 1
	if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		_cp["blocked"] += 1
	if hpos.distance_to(cpos) < 0.4:
		_cp["near"] += 1
	var rel := cpos - hpos
	_cp_prev.append(rel)
	if _cp_prev.size() > 3:
		_cp_prev.pop_front()
	if _cp_prev.size() == 3:
		var j: float = ((_cp_prev[2] - _cp_prev[1]) - (_cp_prev[1] - _cp_prev[0])).length()
		_cp["jerk"] += j
		_cp["jerk_max"] = maxf(_cp["jerk_max"], j)
	if int(u * 2.0) != int((u - delta) * 2.0) and int(u * 2.0) % 3 == 0:
		get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://camprobe_%02d.jpg" % int(u * 2.0)), 0.8)


## (testing) --leanprobe: wherever he is (a room too), at 8 s he walks ahead for 3 s and turns: his lean (hips to head)
## printed every quarter second, with the foot IK's state, and a picture (user://leanprobe_<n>.jpg).
func _lean_probe(delta: float) -> void:
	_probe_t += delta
	if _probe_t < 8.0 or _probe_t > 12.0 or gait == null or gait._sk == null:
		if _probe_t > 12.0 and auto_input != Vector2.INF:
			auto_input = Vector2.INF
		return
	auto_input = Vector2(0.0 if _probe_t < 10.0 else 0.7, -1.0)
	var was := [_lean_sum, _lean_n]
	_measure_lean(gait._sk)
	if fmod(_probe_t, 0.25) < delta:
		var lean := (_lean_sum - float(was[0]))
		var sk: Skeleton3D = gait._sk
		var h0: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("pelvis")).origin
		var h1: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("head")).origin
		var rt := Vector3(cos(_model_yaw), 0.0, -sin(_model_yaw))
		print("LEANSIDE t=%.2f side %.1f deg (+ his left)" % [_probe_t, rad_to_deg(atan2((h1 - h0).dot(rt), (h1 - h0).y))])
		print("LEANPROBE t=%.2f speed %.2f lean %.1f deg  feet: %s  accel %.2f  %s" % [_probe_t, Vector2(velocity.x, velocity.z).length(), lean,
			feet.debug if feet else "-", _accel, str(gait.debug_data())])
	if fmod(_probe_t, 1.0) < delta:
		get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://leanprobe_%d.jpg" % int(_probe_t)), 0.8)


func _physics_process(delta: float) -> void:
	if active and "--leanprobe" in OS.get_cmdline_user_args():
		_lean_probe(delta)
	if active and "--camprobe" in OS.get_cmdline_user_args():
		_cam_probe(delta)
	var _p0 := Time.get_ticks_usec()
	_physics_process_timed(delta)
	Prof.add("walker_phys", _p0)


func _physics_process_timed(delta: float) -> void:
	if _climbing:                                        # (over a wall: the climb has him, not the keys or gravity)
		velocity = Vector3.ZERO
		return
	if ragdoll and _down > 0.0 and (ragdoll.active or _ragdoll_rising):   # (limp, or rising from it: the ragdoll and
		velocity = Vector3.ZERO                         #  the get-up clip have him; the body waits, its capsule off)
		_downed(delta)
		return
	if not is_on_floor():
		velocity.y -= gravity * delta
		_fall_vy = velocity.y
	if gait and active and _down == 0.0 and InputMap.has_action("crouch") and Input.is_action_just_pressed("crouch"):
		set_crouch(not gait.crouched)
	if _down > 0.0:
		_downed(delta)
	elif active and combat != null and combat.engaged:  # (a fight: the keys are its; the body still slides on walls)
		var cin := Input.get_vector("move_left", "move_right", "move_forward", "move_back") if auto_input == Vector2.INF else auto_input
		var cdir := (transform.basis * Vector3(cin.x, 0.0, cin.y))
		cdir.y = 0.0
		var cv: Vector3 = combat.steer(cdir.normalized() * minf(cin.length(), 1.0), delta)
		velocity.x = cv.x
		velocity.z = cv.z
	elif active:
		if Input.is_action_just_pressed("jump") and is_on_floor():
			var cs := climb_spot() if CLIMB_ON else {}   # a wall before him he can get over: up, over, down
			if not cs.is_empty():
				_climb(cs)
				return
			velocity.y = jump_velocity
		var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back") if auto_input == Vector2.INF else auto_input
		if auto_input == Vector2.INF:                    # a controller's right stick looks about, as the mouse does
			var look := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
			if look.length() > 0.15:
				rotation.y -= look.x * 2.6 * delta * Settings.look()
				_pitch = clampf(_pitch - look.y * 1.8 * delta * Settings.look(), _pitch_lo(), 1.45)
				head.rotation.x = _pitch
				_look_idle = 0.0
			_behind_him(delta, input)
		var dir := (transform.basis * Vector3(input.x, 0.0, input.y)).normalized()
		var running := Input.is_action_pressed("run") if auto_input == Vector2.INF else auto_run
		var speed := (run_speed if running else walk_speed) * minf(input.length(), 1.0)   # (a stick half pushed: slower)
		if gait:
			speed = gait.want(input, running)
			var back_only := input.y > 0.5 and absf(input.x) < 0.35 and not running
			_back_t = _back_t + delta if back_only else 0.0
			gait.backing = back_only and _back_t < 1.1 and Vector2(velocity.x, velocity.z).length() < 1.2
			if gait.backing:                             # (a step or two back, facing on; held, he turns round)
				speed = minf(speed, 0.8)
		_want_yaw = atan2(dir.x, dir.z) if dir != Vector3.ZERO else INF
		if gait and gait.backing:
			_want_yaw = INF
		if dir != Vector3.ZERO and model and not (gait and gait.backing):   # a sharp turn: he slows to make it
			var off := absf(angle_difference(_model_yaw, atan2(dir.x, dir.z)))
			speed *= clampf(1.0 - (off - 0.6) / 2.0, 0.35, 1.0)
			if gait:
				var have_sp := Vector2(velocity.x, velocity.z).length()
				if have_sp < 0.35 and off > 1.0:            # standing: he turns on the spot first, then sets off
					speed = 0.0
				elif off > 0.7:                          # moving: on the way he faces, slowing, as the body comes
					var fwd := Vector3(sin(_model_yaw), 0.0, cos(_model_yaw))   #  round (no sideways slide)
					dir = (fwd * cos(minf(off, 1.5)) + dir * 0.35).normalized()
					speed *= clampf(cos(off * 0.8), 0.2, 1.0)
		if dir != Vector3.ZERO and is_on_floor():       # a slope: slower up it, careful down a steep one
			var grade := -dir.dot(get_floor_normal())    # (sin of the slope, + uphill)
			if grade > 0.0:
				speed *= 1.0 - clampf(grade * 0.5, 0.0, 0.3)
			else:
				speed *= 1.0 - clampf((-grade - 0.2) * 0.8, 0.0, 0.2)
		speed = _wade(dir, speed, delta)
		if _stumble > 0.0:                               # catching himself: carried the push's way, your keys half his
			_stumble -= delta
			dir = (dir * 0.4 + _stumble_dir * clampf(_stumble, 0.0, 0.6) * 1.6).normalized()
			speed = maxf(speed, walk_speed * 1.3)
		var want := Vector2(dir.x, dir.z) * speed
		var have := Vector2(velocity.x, velocity.z)
		var rate := (ACCEL if want.length() > have.length() else DECEL) * (1.0 if is_on_floor() else 0.3)
		if gait:
			rate = (gait.accel(want.length()) if want.length() > have.length() else gait.decel(have.length())) \
				* (1.0 if is_on_floor() else 0.3)
		have = have.move_toward(want, rate * delta)
		velocity.x = have.x
		velocity.z = have.y
	else:
		velocity.x = 0.0
		velocity.z = 0.0
	if active:                                          # up a step: the body catches up with the capsule
		_step_drop = minf(_step_drop + _try_step_up(delta), 0.4)
	var was_air := not is_on_floor()
	var pre := Vector3(velocity.x, 0.0, velocity.z)
	move_and_slide()
	var pushing := false
	for i in get_slide_collision_count():               # (a chair in his way: he pushes it, as a man walking does)
		var col := get_slide_collision(i)
		var rb := col.get_collider() as RigidBody3D
		if rb is VehicleBody3D:                          # (a car is on its brake or in gear: a man leaning on it doesn't
			continue                                     #  roll 1.2 tonnes; he just stops against it)
		if rb and (pre.length() > 0.02 or _want_yaw != INF):   # (leaning into it: his walk, not what's left of his speed)
			var nrm := col.get_normal()
			# by momentum and a man's strength, the longer he leans in the harder (physics_profiles.gd push): a bottle
			# is nudged along at his walk, a crate slides, a full rice sack stays put
			Profiles.push(rb, -nrm, pre.length(), _lean_t, get_physics_process_delta_time(), col.get_position())
			pushing = true
	_lean_t = _lean_t + get_physics_process_delta_time() if pushing else 0.0
	_struck_check(get_physics_process_delta_time())
	if gait and _down == 0.0 and pre.length() > 1.0:     # into a wall or a post: a flinch; at a run, a stumble back
		for i in get_slide_collision_count():
			var c := get_slide_collision(i)
			var nrm := c.get_normal()
			if absf(nrm.y) < 0.35 and pre.normalized().dot(Vector3(nrm.x, 0.0, nrm.z).normalized()) < -0.8:
				if pre.length() > 3.0:
					knock(Vector3(nrm.x, 0.0, nrm.z).normalized() * 1.4)
				_flinch = 0.35
				break
	if was_air and is_on_floor() and _down == 0.0:   # landed: from a height, it shows
		var v := -_fall_vy
		var fwd := Vector3(velocity.x, 0.0, velocity.z)
		if fwd.length() < 0.3:
			fwd = Vector3(sin(_model_yaw), 0.0, cos(_model_yaw))
		if v > 8.5:                                      # (2.5 m or more: he goes down, and it hurts: 5 m about a
			knock(fwd.normalized() * (v * 0.35), true)   #  quarter of his health, 10 m two thirds, 15 m nearly all)
			_harm(12.0 + (v - 8.5) * 9.0, "fall")
		elif v > 6.0:                                    # (a metre and a half: he stumbles)
			knock(fwd.normalized() * 1.6)
			_harm(3.0, "fall")
		_fall_vy = 0.0
	# (the user, 2026-12-30, "he's floating": he'd gone through the ground and was under it, the far forest's backdrop
	#  overhead; only 400 m below sea level put him back, and that at the game's start.) Under the lowest ground of
	#  where he is, by 3 m, he's not on the city at all: back on it. A real fall, from a roof, a bridge, lands on it and
	#  is left alone (and hurts).
	_air_t = 0.0 if is_on_floor() else _air_t + delta
	var sc := get_tree().current_scene
	if Engine.get_physics_frames() % 15 == 0 and sc.has_method("under_ground"):
		if sc.under_ground(global_position):
			_fall_vy = 0.0
			sc.rescue_fallen(self)
		elif is_on_floor() and Engine.get_physics_frames() % 30 == 0:
			last_floor = global_position
	if global_position.y < -400.0:         # fell off the world
		_respawn()
	_animate(delta)


## In water (the world-physics brief, stage 1; scripts/physics/water_physics.gd: the city's tanks and lakes): the
## deeper it is round his legs, the slower he goes (to about a third at his waist); water ahead deeper than his chest
## he won't walk into (he doesn't swim: the game has no swimming), he stops at its edge; stepping in at a walk, a
## splash; moving in it, rings spreading round him. `water_depth`: how deep it is where he stands (m, 0 dry).
var water_depth := 0.0
var _ring_t := 0.0
const WADE_DEEP := 1.15                 # (m: chest deep on him)


func _wade(dir: Vector3, speed: float, delta: float) -> float:
	var d := WaterPhysics.submerged(global_position)
	var was := water_depth
	water_depth = maxf(d, 0.0) if d != -INF else 0.0
	if water_depth <= 0.0 and was <= 0.0:
		return speed
	var moving := Vector2(velocity.x, velocity.z).length()
	if was < 0.06 and water_depth >= 0.06 and moving > 0.8:       # stepping in
		Splash.burst(get_parent(), global_position + Vector3.UP * (water_depth - d + d), clampf(moving / 4.0, 0.25, 1.0))
	if water_depth > 0.05 and moving > 0.3:                       # wading: rings round him
		_ring_t -= delta
		if _ring_t <= 0.0:
			_ring_t = 0.45
			var top := WaterPhysics.surface_at(global_position)
			if not is_nan(top):
				Splash.ring(get_parent(), Vector3(global_position.x, top, global_position.z), 0.7 + moving * 0.2)
	speed *= lerpf(1.0, 0.35, clampf((water_depth - 0.08) / 0.9, 0.0, 1.0))
	if dir != Vector3.ZERO:                                       # deeper than his chest ahead: no further
		var ahead := global_position + dir * 0.6
		var da := WaterPhysics.submerged(Vector3(ahead.x, global_position.y, ahead.z)) \
			+ (global_position.y - _ground_y(ahead, global_position.y))
		if da > WADE_DEEP and da > water_depth:
			speed = 0.0
	return speed


## The ground's height at p (a ray down from a little over him): what the water's depth ahead is measured from.
func _ground_y(p: Vector3, fallback: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, fallback + 1.5, p.z), Vector3(p.x, fallback - 4.0, p.z))
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return float(hit["position"].y) if not hit.is_empty() else fallback


func _animate(delta: float) -> void:
	if model == null or scripted:
		return
	if combat != null and combat.engaged:                # (a fight: the clips are its; he faces the way it says)
		if gait and gait.tree and gait.tree.active:     # (the walk's tree off: it would play over every fight clip;
			gait.tree.active = false                     #  gait.update, which would, isn't run in a fight)
		model.global_rotation = Vector3(0.0, _model_yaw, 0.0)
		model.position.y = 0.0
		_last_pos = global_position
		return
	if _last_pos.distance_to(global_position) > 3.0:
		_model_yaw = rotation.y + PI
		_step_drop = 0.0
	_last_pos = global_position
	var flat := Vector3(velocity.x, 0, velocity.z)
	var sp := flat.length()
	var turned := 0.0
	if gait and gait.backing:                            # (stepping back: he faces the way the view does)
		var was_b := _model_yaw
		_model_yaw = lerp_angle(_model_yaw, rotation.y + PI, 1.0 - exp(-delta * 6.0))
		turned = angle_difference(was_b, _model_yaw) / maxf(delta, 0.001)
	elif gait and sp <= 0.35 and _want_yaw != INF and _down == 0.0:   # on the spot: stepping round at a person's rate
		var was_t := _model_yaw
		var d := angle_difference(_model_yaw, _want_yaw)
		_model_yaw += clampf(d, -TURN_IN_PLACE * delta, TURN_IN_PLACE * delta)
		turned = angle_difference(was_t, _model_yaw) / maxf(delta, 0.001)
	elif sp > 0.2:
		# face the way you're walking (the model faces +Z), turning at a person's pace; standing, he stays put
		var was := _model_yaw
		var rate := lerpf(TURN_RATE, TURN_RATE_RUN, clampf((sp - walk_speed) / maxf(run_speed - walk_speed, 0.1), 0.0, 1.0))
		_model_yaw = lerp_angle(_model_yaw, atan2(flat.x, flat.z), 1.0 - exp(-delta * rate))
		turned = angle_difference(was, _model_yaw) / maxf(delta, 0.001)
	_lean = lerpf(_lean, clampf(-turned * sp * 0.007, -0.07, 0.07), 1.0 - exp(-delta * 6.0))   # into the curve (a walk
	#  hardly banks; a run some: the user 2026-12-20 saw him tipped at the wall, "leaning more")
	_turn_rate = lerpf(_turn_rate, turned, 1.0 - exp(-delta * 10.0))
	var a_long := (sp - _sp_was) / maxf(delta, 0.001)    # speeding up (+) or slowing (−), m/s²
	_sp_was = sp
	_accel = lerpf(_accel, a_long, 1.0 - exp(-delta * 6.0))
	_flinch = maxf(_flinch - delta, 0.0)
	model.global_rotation = Vector3(0.0, _model_yaw, 0.0)
	model.rotate_object_local(Vector3.FORWARD, _lean)
	if gait:                                            # his weight: forward into a start, back into a stop, back from a wall
		var pitch := clampf(_accel * 0.01, -0.025, 0.025) - _flinch * 0.35   # (a start or a stop: ~1.4 deg; 4.6 back at a
		#  wall read as leaning back, the user: "make him straight")
		model.rotate_object_local(Vector3.RIGHT, pitch)
	if _stumble > 0.0:                                  # (pitched the push's way, arms of the walk catching up)
		var k := clampf(_stumble / 0.7, 0.0, 1.0)
		model.global_basis = Basis(Vector3.UP.cross(_stumble_dir).normalized(), 0.22 * k) * model.global_basis
	if _down > 0.0:                                     # over, about his feet
		model.global_basis = Basis(_axis, _theta) * model.global_basis
	_step_drop = move_toward(_step_drop, 0.0, delta * 1.6)       # up onto the step over a fifth of a second
	model.position.y = -_step_drop + (0.13 * sin(_theta) if _down > 0.0 else 0.0)   # (lying, he's on his back's thickness)
	var a := "Idle"
	var has_run := anim.has_animation("Run")
	if _down > 0.0:
		sp = 0.0
	if gait:                                            # (gait.gd: the clips blended on his speed)
		gait.update(delta, sp, _turn_rate, _down > 0.0)
		if debug_label:
			debug_label.text = "%.2f m/s  %s  accel %+.1f  turn %+.1f  %s  vy %.2f" % [sp, str(gait.debug_data()),
				_accel, _turn_rate, "ground" if is_on_floor() else "air", velocity.y]
		return
	if sp > (2.6 if has_run else 99.0):
		a = "Run"
	elif sp > 0.3:
		a = "Walk"
	var clip := a
	if custom_clips and anim.has_animation("custom/Custom_" + a):   # (the custom set, when it's switched on)
		clip = "custom/Custom_" + a
	if anim.current_animation != clip:
		anim.play(clip, 0.35 if a == "Idle" or anim.current_animation.ends_with("Idle") else 0.25)
		if custom_clips and clip.begins_with("custom/") and not has_meta("said_" + clip.get_file()):
			set_meta("said_" + clip.get_file(), true)
			print("CUSTOMANIMS playing %s (model %s)" % [clip, model.scene_file_path])
	# each cycle covers a stride: the cast's Walk 1.18 m/s, its Run 3.9 m/s at speed 1 (measured on the clips:
	# story_cast.py --walkstrip); the resort figure's walk 1.5, run 5.5
	var stride := (1.18 if avatar_run_stride else 1.5) if a == "Walk" else (3.9 if avatar_run_stride else 5.5)
	anim.speed_scale = clampf(sp / stride, 0.45, 1.8) if a != "Idle" else 1.0
	if debug_label:                                  # how he moves, for tuning: the foot-slide ratio is the ground the
		var slide := (sp / maxf(stride * anim.speed_scale, 0.01)) if a != "Idle" else 0.0   #  body covers per the clip's
		var slope := rad_to_deg(get_floor_normal().angle_to(Vector3.UP)) if is_on_floor() else 0.0
		debug_label.text = "%.2f m/s  %s ×%.2f  slide %.2f  %s  vy %.2f  slope %.0f°" % [sp, a, anim.speed_scale, slide,
			"ground" if is_on_floor() else "air", velocity.y, slope]


## CharacterBody3D cannot climb steps on its own: if something low blocks us
## and the same move is free one step higher, lift the body and let floor snap settle it.
## How: something just ahead blocks him; from a step's height up, the way ahead is free; looking down from there
## finds a walkable top within that height. Then he rises exactly to it (not a fixed lift and a fall back: that
## floated over the first step and jammed at the next riser of a flight).
func _try_step_up(delta: float) -> float:
	var h := Vector3(velocity.x, 0.0, velocity.z) * delta
	if h.length() < 0.0005 or not is_on_floor():
		return 0.0
	var ahead := h.normalized() * maxf(h.length(), 0.1)
	if not test_move(global_transform, ahead):
		return 0.0
	var up := Vector3.UP * STEP_HEIGHT
	if test_move(global_transform, up):                  # (a low ceiling: no room to rise)
		return 0.0
	var high := global_transform.translated(up)
	if test_move(high, ahead):                           # (still blocked up there: a wall, not a step)
		return 0.0
	var hit := KinematicCollision3D.new()
	if not test_move(high.translated(ahead), Vector3.DOWN * (STEP_HEIGHT + 0.02), hit):
		return 0.0
	if hit.get_normal().angle_to(Vector3.UP) > floor_max_angle:
		return 0.0
	var rise := STEP_HEIGHT - hit.get_travel().length()
	if rise <= 0.02:
		return 0.0
	global_position.y += rise + 0.005
	return rise + 0.005


## Pushed: by someone running into him, a shove, landing hard. push is horizontal, m/s of shove. Light (under 2.4,
## not hard): he stumbles a few steps to catch himself; harder: he goes over.
## Struck by something moving (a crate a car sent flying, a drum rolling, a car or an auto edging into him): the
## physics engine never lets a body shove a character, so this does it by momentum. Whatever closes on him (a loose
## thing's own velocity; a vehicle's, or a traffic car's from how it moved since the last tick) shares its momentum
## with his ~70 kg: his kick (1 + e)·m·v / (m + 70), e ≈ 0.2. Under 0.5 m/s he doesn't notice (a bottle at 10 m/s:
## 0.08); up to 2.4 m/s he stumbles (knock); beyond it he goes over (a 50 kg sack at 6 m/s: 3; a car at 3 m/s: ~3.6).
## Each body once in 0.6 s. Approximations: the contact is his capsule a hand wider; a traffic car weighs 1.2 t.
const STRUCK_MASS := 70.0
var _struck_last := {}                  # body id → [its last position, the time it last struck him (ms), the tick seen]
var _struck_tick := 0
var _struck_q: PhysicsShapeQueryParameters3D


func _struck_check(dt: float) -> void:
	if _down > 0.0 or scripted or not active or dt <= 0.0:
		return
	if _struck_q == null:
		var cap := CapsuleShape3D.new()
		cap.radius = _capsule.radius + 0.12
		cap.height = _capsule.height
		_struck_q = PhysicsShapeQueryParameters3D.new()
		_struck_q.shape = cap
		_struck_q.collide_with_areas = false
	_struck_q.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * _capsule.height * 0.5)
	_struck_q.exclude = [get_rid()]
	var now := Time.get_ticks_msec()
	_struck_tick += 1
	var me := Vector3(velocity.x, 0.0, velocity.z)
	for hit in get_world_3d().direct_space_state.intersect_shape(_struck_q, 8):
		var c = hit.get("collider")
		if not (c is RigidBody3D or c is AnimatableBody3D) or (c as Node).is_ancestor_of(self) or is_ancestor_of(c):
			continue
		var b := c as Node3D
		var id := b.get_instance_id()
		var last: Array = _struck_last.get(id, [b.global_position, -9999, -9])
		var fresh := int(last[2]) == _struck_tick - 1        # (a moved body's speed only from the tick just before: a
		_struck_last[id] = [b.global_position, last[1], _struck_tick]   #  stale position would read as a leap)
		if not (c is RigidBody3D) and not fresh:
			continue
		var v: Vector3 = (c as RigidBody3D).linear_velocity if c is RigidBody3D else (b.global_position - (last[0] as Vector3)) / dt
		var m: float = (c as RigidBody3D).mass if c is RigidBody3D else 1200.0
		var n := global_position - b.global_position
		n.y = 0.0
		if n.length() < 1e-3:
			continue
		n = n.normalized()
		var closing := (Vector3(v.x, 0.0, v.z) - me).dot(n)
		if closing < 0.4 or now - int(last[1]) < 600:
			continue
		var kick := 1.2 * m / (m + STRUCK_MASS) * closing
		if kick < 0.5:
			continue
		_struck_last[id] = [b.global_position, now, _struck_tick]
		print("STRUCK by %s (%.1f kg) closing at %.1f m/s: his kick %.2f m/s (%s)" % [b.name, m, closing, kick, "down" if kick >= 2.4 else "stumbles"])
		knock(n * kick, kick >= 2.4)
		# (it hurts: a vehicle by how fast it came at him, about 18 km/h a third of his health, 40 km/h all of it; a
		#  crate or a cart a little)
		_harm(maxf(closing - 1.5, 0.0) * 10.0 if m >= 250.0 else kick * 4.0, "hit")
		return
	if _struck_last.size() > 64:                         # (bodies long gone)
		_struck_last.clear()


## Hurt (a fall, a vehicle): to his health (life.gd add_hurt), when he's the one being played.
func _harm(v: float, why: String) -> void:
	if scripted or not active or v <= 0.0:
		return
	var sc := get_tree().current_scene if is_inside_tree() else null
	var lf = sc.get("life") if sc else null
	if lf and lf.has_method("add_hurt"):
		lf.add_hurt(v, why)


func knock(push: Vector3, hard := false) -> void:
	push.y = 0.0
	var s := push.length()
	if _down > 0.0 or scripted or s < 0.05:
		return
	if s < 2.4 and not hard:
		_stumble = 0.7
		_stumble_dir = push / s
		velocity += push * 0.8
		return
	_down = 1.0
	_theta = 0.0
	if ragdoll and not ("--noragdoll" in OS.get_cmdline_user_args()):   # (limp under physics: ragdoll.gd)
		_stumble = 0.0
		ragdoll.go(push)
		return
	_omega = clampf(s * 0.55, 1.0, 4.0)                 # (the shove tips him; gravity does the rest)
	_axis = Vector3.UP.cross(push / s).normalized()     # (Basis(axis, +θ) turns up towards the push)
	velocity.x = push.x * 0.5
	velocity.z = push.z * 0.5
	_stumble = 0.0


func _rise() -> void:
	CrowdClips.add(model, "m")                           # (GetUp, GetUpF: the crowd's clips, on his rig)
	await ragdoll.up(gait.fader if gait else null, anim, gait)
	_ragdoll_rising = false
	_down = 0.0
	_last_pos = global_position


func is_down() -> bool:
	return _down > 0.0


## Going over, on the ground, getting up.
var _ragdoll_rising := false


func _downed(delta: float) -> void:
	if ragdoll and (ragdoll.active or _ragdoll_rising):
		match int(_down):
			1:                                           # falling, limp, till he lies still
				if ragdoll.settled():
					_down = 2.0
					_down_t = 1.2
					fell.emit()
			2:                                           # a moment on the ground
				_down_t -= delta
				if _down_t <= 0.0:
					_down = 3.0
					_ragdoll_rising = true
					_rise.call_deferred()
		return
	var f := 1.0 - exp(-delta * (2.0 if _down == 1.0 else 8.0))   # (his feet drag; lying, he stops)
	velocity.x = lerpf(velocity.x, 0.0, f)
	velocity.z = lerpf(velocity.z, 0.0, f)
	match int(_down):
		1:                                               # a pendulum from his feet: θ'' = g/L sin θ
			_omega += gravity / COM * sin(maxf(_theta, 0.05)) * delta
			_theta += _omega * delta
			if _theta >= 1.5:                            # the ground: a small bounce, then still
				_theta = 1.5
				_omega = -_omega * 0.12
				if absf(_omega) < 0.6:
					_omega = 0.0
					_down = 2.0
					_down_t = 1.8
					fell.emit()
		2:
			_down_t -= delta
			if _down_t <= 0.0:
				_down = 3.0
				_down_t = 0.0
		3:                                               # up again: onto a knee and up, in a second and a half
			_down_t += delta / 1.5
			var k := clampf(_down_t, 0.0, 1.0)
			_theta = 1.5 * (1.0 - (k * k * (3.0 - 2.0 * k)))
			if k >= 1.0:
				_theta = 0.0
				_down = 0.0


# ---- testing ----
func _fall_test() -> void:
	var tree := get_tree()
	await tree.create_timer(2.0).timeout
	var fwd := Vector3(sin(_model_yaw), 0.0, cos(_model_yaw))
	print("FALLTEST light push")
	knock(fwd.cross(Vector3.UP) * 1.8)
	await tree.create_timer(0.3).timeout
	await _fall_snap("fall_1_stumble")
	await tree.create_timer(2.0).timeout
	print("FALLTEST hard push")
	knock(fwd.cross(Vector3.UP) * -4.5)
	await tree.create_timer(0.35).timeout
	await _fall_snap("fall_2_going")
	await tree.create_timer(0.8).timeout
	print("FALLTEST down=%d theta=%.2f" % [int(_down), _theta])
	await _fall_snap("fall_3_down")
	await tree.create_timer(2.2).timeout
	await _fall_snap("fall_4_getting_up")
	await tree.create_timer(1.6).timeout
	print("FALLTEST up again: down=%d theta=%.2f" % [int(_down), _theta])
	global_position += Vector3.UP * 4.0
	velocity = Vector3(fwd.x, 0.0, fwd.z) * 1.2
	await tree.create_timer(1.3).timeout
	print("FALLTEST after the drop: down=%d theta=%.2f" % [int(_down), _theta])
	await _fall_snap("fall_5_drop")
	await tree.create_timer(5.0).timeout
	print("FALLTEST done: down=%d" % int(_down))
	tree.quit()


func _fall_snap(n: String) -> void:
	print("FALLTEST %s at %s floor %s cam %s vel %s" % [n, str(global_position), is_on_floor(), str(get_viewport().get_camera_3d().global_position), str(velocity)])
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.resize(img.get_width() / 2, img.get_height() / 2)
	img.save_jpg(ProjectSettings.globalize_path("user://%s.jpg" % n), 0.85)


func _stair_test() -> void:
	var tree := get_tree()
	await tree.create_timer(2.0).timeout
	var a := tree.root.find_child("Mark_cut", true, false) as Node3D
	var b := tree.root.find_child("Mark_landing", true, false) as Node3D
	if a == null or b == null:
		print("STAIRTEST no stair here")
		tree.quit()
		return
	var up := Vector3(b.global_position.x - a.global_position.x, 0.0, b.global_position.z - a.global_position.z).normalized()
	spawn_at(a.global_position + up * 0.6 + Vector3.UP * 0.6, b.global_position)
	await tree.create_timer(1.0).timeout
	var side := Camera3D.new()                           # a camera from the stair's open side, level with his legs
	side.fov = 45.0
	get_parent().add_child(side)
	var lamp := OmniLight3D.new()                        # (the power is cut on this stair: a lamp for the pictures)
	lamp.omni_range = 5.0
	lamp.light_energy = 2.0
	side.add_child(lamp)
	var right := up.cross(Vector3.UP)
	for k in 6:
		auto_input = Vector2(0, -1) if k > 0 else Vector2.INF
		await tree.create_timer(0.55 if k > 0 else 0.3).timeout
		auto_input = Vector2.ZERO if k > 0 else Vector2.INF
		await tree.create_timer(0.6).timeout
		var at := global_position + Vector3.UP * 0.5
		side.global_position = at + right * 2.0 + Vector3.UP * 0.1 - up * 0.2
		side.look_at(at, Vector3.UP)
		side.make_current()
		print("STAIRTEST %d at y %.2f: %s" % [k, global_position.y, feet.debug if feet else "no foot IK"])
		await _fall_snap("stair_%d" % k)
		camera.make_current()
	auto_input = Vector2.INF
	tree.quit()


## (development) how he's moving, for the debug display and the tests.
func get_movement_debug_data() -> Dictionary:
	var d := {"speed": snappedf(Vector2(velocity.x, velocity.z).length(), 0.01), "grounded": is_on_floor(),
		"vertical_velocity": snappedf(velocity.y, 0.01), "facing": snappedf(_model_yaw, 0.01), "down": _down}
	if gait:
		d.merge(gait.debug_data())
	return d


var _slide_sum := 0.0
var _slide_n := 0
var _ball_sum := 0.0
var _ball_n := 0
var _slide_state := {}               # (testing: the slide summed by the foot's state in foot_ik.gd)
var _slide_prev := {}


## The planted foot's slide (m/s), and along his way (+: it creeps forward, the clip's steps too short for his speed;
## −: too long). A foot is on the ground where its heel (the ankle) or its ball is as low as it is when he stands
## (within 2.5 cm: learned standing, `_rest_y`); the point that's down is the one that should be still, so its
## motion over the ground is the slide (a heel rolling up onto the ball: the ball's). Both down: the stiller.
## Not counted in a run's flight (no foot down).
var _slide_fwd := 0.0
var _rest_y := {}                    # bone → its height over his feet standing (m)
var _pose_now := {}                  # bone → world position, read as the skeleton is drawn (after the foot IK)


const TOE_LEN := 0.077                # the toe bone's length (the MPFB rig's ball_l/r): its tail is the toe tip


func _read_feet() -> void:
	var sk: Skeleton3D = gait._sk
	for b in ["foot_l", "foot_r", "ball_l", "ball_r"]:
		var i := sk.find_bone(b)
		if i >= 0:
			var g := sk.get_global_transform_interpolated() * sk.get_bone_global_pose(i)   # (as drawn: what you see)
			_pose_now[b] = g.origin
			if b.begins_with("ball"):                    # (the toe tip: a run rolls over it, the ball rising off the ground)
				_pose_now["tip" + b.substr(4)] = g * Vector3(0.0, TOE_LEN, 0.0)


func learn_rest_feet() -> void:
	if gait == null or gait._sk == null:
		return
	var sk: Skeleton3D = gait._sk
	if not sk.skeleton_updated.is_connected(_read_feet):
		sk.skeleton_updated.connect(_read_feet)
	_read_feet()
	for b in _pose_now:
		_rest_y[b] = (_pose_now[b] as Vector3).y - global_position.y


var _lean_sum := 0.0
var _lean_max := 0.0
var _lean_n := 0


## (testing) how far forward his trunk leans, degrees: the pelvis to the neck against straight up, along his way.
func _measure_lean(sk: Skeleton3D) -> void:
	var pi := sk.find_bone("pelvis")
	var ni := sk.find_bone("head")
	if pi < 0 or ni < 0:
		return
	var a := sk.global_transform * sk.get_bone_global_pose(pi).origin
	var b := sk.global_transform * sk.get_bone_global_pose(ni).origin
	var fwd := Vector3(sin(_model_yaw), 0.0, cos(_model_yaw))
	var d := b - a
	var lean := rad_to_deg(atan2(d.dot(fwd), d.y))
	_lean_sum += lean
	_lean_max = maxf(_lean_max, lean)
	_lean_n += 1


var _slide_list: Array = []           # (--spinturn: every frame's planted-foot speed)
var _slide_list_on := false


func _measure_slide(delta: float) -> void:
	if gait == null or gait._sk == null:
		return
	var sk: Skeleton3D = gait._sk
	if _rest_y.is_empty():
		learn_rest_feet()
	var now := _pose_now.duplicate()
	var fwd := Vector3(sin(_model_yaw), 0.0, cos(_model_yaw))
	var best := INF
	var best_f := 0.0
	var best_b := ""
	if not _slide_prev.is_empty() and delta > 0.0:
		for b in now:
			var w: Vector3 = now[b]
			if not _slide_prev.has(b) or w.y - global_position.y > float(_rest_y[b]) + 0.025:
				continue
			var d: Vector3 = w - (_slide_prev[b] as Vector3)
			var v := Vector2(d.x, d.z).length() / delta
			if v < best:
				best = v
				best_b = b
				best_f = d.dot(fwd) / delta
	if best != INF and _slide_list_on:
		_slide_list.append(best)
	if not _slide_prev.is_empty() and delta > 0.0:      # (stricter: each ball of the foot while it's on the floor)
		for b in ["ball_l", "ball_r"]:
			if now.has(b) and _slide_prev.has(b) and _rest_y.has(b):
				var h0: float = (now[b] as Vector3).y - global_position.y - float(_rest_y[b])
				var h1: float = (_slide_prev[b] as Vector3).y - global_position.y - float(_rest_y[b])
				if h0 < 0.012 and h1 < 0.012:
					var d2: Vector3 = (now[b] as Vector3) - (_slide_prev[b] as Vector3)
					_ball_sum += Vector2(d2.x, d2.z).length() / delta
					_ball_n += 1
	if best != INF and feet and "state" in feet:
		var st: String = feet.state[best_b.right(1)]
		var w_: float = float(feet._lock_w[best_b.right(1)])
		if w_ > 0.0 and w_ < 0.99:
			st += "+ease"
		var acc: Array = _slide_state.get(st, [0.0, 0])
		_slide_state[st] = [float(acc[0]) + best, int(acc[1]) + 1]
	if best != INF:
		_slide_sum += best
		_slide_fwd += best_f
		_slide_n += 1
	_slide_prev = now


func _gait_phase(name: String, input: Vector2, pace: String, secs: float, side: Camera3D, turn_input := 0.0) -> void:
	var tree := get_tree()
	auto_input = input
	auto_pace = pace
	_slide_sum = 0.0
	_slide_fwd = 0.0
	_slide_n = 0
	_slide_state = {}
	_ball_sum = 0.0
	_ball_n = 0
	_slide_prev = {}
	var t := 0.0
	var top := 0.0
	var snapped := false
	while t < secs:
		await tree.process_frame                         # (each drawn frame: the pose and the body both where they are
		var dt := get_process_delta_time()               #  then; per physics step the pose lags, the feet seem to skate)
		t += dt
		if name == "walk" and "--interpprobe" in OS.get_cmdline_user_args() and t > 1.5 and t < 1.8:
			var ip := model.get_global_transform_interpolated().origin
			print("INTERP t %.3f dt %.4f body %.3f drawn %.3f skel %.3f cam %.3f" % [t, dt, global_position.z, ip.z,
				gait._sk.get_global_transform_interpolated().origin.z, get_viewport().get_camera_3d().global_position.z])
		if turn_input != 0.0:                            # (a circle: the keys' way turning steadily)
			auto_input = Vector2(sin(t * turn_input), -cos(t * turn_input))
		if gait and gait._sk:
			_measure_lean(gait._sk)                        # (all of it: the start too)
		if t > secs * 0.4:
			_measure_slide(dt)
		top = maxf(top, Vector2(velocity.x, velocity.z).length())
		if not snapped and t > secs * 0.55 and name in ["walk", "jog", "sprint", "slow"] and "--gaitstrip" in OS.get_cmdline_user_args():
			snapped = true                               # (a filmstrip: 8 frames over a stride, from the side and the front)
			for view in ["side", "front", "rear"]:
				for k in 8:
					var at2 := global_position + Vector3.UP * 0.9
					var fwd2 := Vector3(sin(_model_yaw), 0.0, cos(_model_yaw))
					if view == "side":
						side.global_position = at2 + fwd2.cross(Vector3.UP) * 3.4 + Vector3.UP * 0.1
					elif view == "front":
						side.global_position = at2 + fwd2 * 4.2 + Vector3.UP * 0.25
					else:
						side.global_position = at2 - fwd2 * 4.2 + Vector3.UP * 0.25
					side.look_at(at2, Vector3.UP)
					side.make_current()
					await RenderingServer.frame_post_draw
					var img := get_viewport().get_texture().get_image()
					img.resize(img.get_width() / 2, img.get_height() / 2)
					img.save_jpg(ProjectSettings.globalize_path("user://strip_%s_%s_%d.jpg" % [name, view, k]), 0.85)
					var wait := 0.0
					while wait < 0.125 / maxf(gait.debug_data().get("cadence", 1.0) if gait else 1.0, 0.3):
						await tree.process_frame
						wait += get_process_delta_time()
						t += get_process_delta_time()
			camera.make_current()
		if not snapped and t > secs * 0.7:
			snapped = true
			var at := global_position + Vector3.UP * 0.9
			var fwd := Vector3(sin(_model_yaw), 0.0, cos(_model_yaw))
			side.global_position = at + fwd.cross(Vector3.UP) * 3.2 + fwd * 0.6 + Vector3.UP * 0.2
			side.look_at(at, Vector3.UP)
			side.make_current()
			await _fall_snap("gait_" + name)
			camera.make_current()
	var d := get_movement_debug_data()
	print("GAITTEST %-9s speed %.2f (top %.2f)  planted foot slides %.2f m/s (along his way %+.2f) over %d samples  trunk lean %.1f deg (most %.1f)  %s" % [name,
		d["speed"], top, _slide_sum / maxf(_slide_n, 1), _slide_fwd / maxf(_slide_n, 1), _slide_n, _lean_sum / maxf(_lean_n, 1), _lean_max, str(gait.debug_data()) if gait else "no gait"])
	var parts := []
	for k in _slide_state:
		parts.append("%s n%d avg %.2f share %.0f%%" % [k, _slide_state[k][1], float(_slide_state[k][0]) / int(_slide_state[k][1]),
			100.0 * float(_slide_state[k][0]) / maxf(_slide_sum, 0.001)])
	print("SLIDESTATE %-9s %s" % [name, " | ".join(parts)])
	print("BALLSLIDE %-9s %.2f m/s over %d samples" % [name, _ball_sum / maxf(_ball_n, 1), _ball_n])
	_lean_sum = 0.0
	_lean_max = -90.0
	_lean_n = 0


func _gait_test() -> void:
	var tree := get_tree()
	await tree.create_timer(2.0).timeout
	if gait == null:
		print("GAITTEST no gait (this model has no Loco clips)")
		tree.quit()
		return
	var side := Camera3D.new()
	side.fov = 45.0
	get_parent().add_child(side)
	if "--spinturn" in OS.get_cmdline_user_args():       # (testing: turning round on the spot 8 times, the planted foot
		await _gait_phase("settle", Vector2.ZERO, "", 2.0, side)   #  measured all through: foot_ik.gd holds it)
		_slide_sum = 0.0
		_slide_n = 0
		_slide_prev = {}
		var moved := 0.0
		var p0 := global_position
		_slide_list_on = true
		for k in 8:
			rotation.y += PI * (0.5 if k % 2 == 0 else -1.0)   # (a quarter, then a half back: the keys' way)
			auto_input = Vector2(0, -1)
			auto_pace = "slow"
			var t := 0.0
			while t < 1.2:
				await tree.process_frame
				var dt := get_process_delta_time()
				t += dt
				if Vector2(velocity.x, velocity.z).length() > 0.35:
					auto_input = Vector2.ZERO          # (turned: not walking off)
				_measure_slide(dt)
			auto_input = Vector2.ZERO
			for j in 20:
				await tree.process_frame
				_measure_slide(get_process_delta_time())
		moved = global_position.distance_to(p0)
		_slide_list.sort()
		var med: float = _slide_list[_slide_list.size() / 2] if not _slide_list.is_empty() else 0.0
		var over := _slide_list.filter(func(x): return x > 0.1).size()
		print("SPINTURN planted foot slides %.3f m/s on average, median %.3f, frames sliding over 0.1 m/s %d%% (%d samples); he moved %.2f m" % [
			_slide_sum / maxf(_slide_n, 1), med, 100 * over / maxi(_slide_list.size(), 1), _slide_n, moved])
		tree.quit()
		return
	if "--turnlong" in OS.get_cmdline_user_args():     # (walking turns, long enough to measure: ~30 s of them)
		await _gait_phase("idle", Vector2.ZERO, "", 3.0, side)   # (standing first: foot_ik learns his feet at rest)
		await _gait_phase("walk", Vector2(0, -1), "walk", 12.0, side)
		var dirs := [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]
		for i in 3:
			for d in dirs:
				await _gait_phase("turnzig", d, "walk", 1.6, side)
		await _gait_phase("circle", Vector2(0, -1), "walk", 16.0, side, 1.0)
		tree.quit()
		return
	await _gait_phase("idle", Vector2.ZERO, "", 4.0, side)
	await _gait_phase("slow", Vector2(0, -1), "slow", 4.0, side)
	await _gait_phase("walk", Vector2(0, -1), "walk", 4.0, side)
	await _gait_phase("fast", Vector2(0, -1), "fast", 4.0, side)
	await _gait_phase("jog", Vector2(0, -1), "jog", 4.0, side)
	await _gait_phase("sprint", Vector2(0, -1), "sprint", 5.0, side)
	await _gait_phase("stop", Vector2.ZERO, "", 1.2, side)
	await _gait_phase("turn90", Vector2(1, 0), "walk", 2.5, side)
	await _gait_phase("turn180", Vector2(-1, 0), "walk", 3.0, side)
	await _gait_phase("circle", Vector2(0, -1), "walk", 6.0, side, 1.0)
	await _gait_phase("standturn", Vector2.ZERO, "", 1.0, side)
	rotation.y += PI * 0.5                                # (the view turned: the keys now ask him to turn on the spot)
	await _gait_phase("spotturn", Vector2(0, -1), "slow", 0.6, side)
	await _gait_phase("back", Vector2(0, 1), "walk", 0.9, side)
	await _gait_phase("breath", Vector2.ZERO, "", 4.0, side)
	set_crouch(true)
	await _gait_phase("crouch", Vector2.ZERO, "", 2.0, side)
	await _gait_phase("crouchwalk", Vector2(0, -1), "", 4.0, side)
	print("GAITTEST up again: %s" % (not set_crouch(false)))
	await _gait_phase("stood", Vector2.ZERO, "", 1.0, side)
	auto_input = Vector2.INF
	auto_pace = ""
	tree.quit()


func _stand_test(tag: String) -> void:
	var tree := get_tree()
	await tree.create_timer(3.0).timeout
	var cam := Camera3D.new()
	cam.fov = 40.0
	get_parent().add_child(cam)
	for n in get_parent().find_children("*", "VehicleBody3D", true, false) + get_parent().find_children("*", "RigidBody3D", true, false):
		var b := n as Node3D                             # (what's near him, and how high over the ground under it)
		if b.global_position.distance_to(global_position) > 15.0:
			continue
		var q := PhysicsRayQueryParameters3D.create(b.global_position + Vector3.UP * 0.5, b.global_position + Vector3.DOWN * 8.0)
		q.exclude = [(b as CollisionObject3D).get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		print("STANDTEST near: %s (%s) at %s, %.2f m over %s; frozen %s" % [b.name, b.get_class(), str(b.global_position.snapped(Vector3.ONE * 0.01)),
			(b.global_position.y - float(hit["position"].y)) if not hit.is_empty() else -1.0, str(hit["collider"].name) if not hit.is_empty() else "-",
			str(b.get("freeze"))])
	var fwd := Vector3(sin(_model_yaw), 0.0, cos(_model_yaw))
	var right := fwd.cross(Vector3.UP)
	var base := global_position
	for v in [["front", fwd], ["back", -fwd], ["left", -right], ["right", right]]:
		var d: Vector3 = v[1]
		for k in [["whole", 3.4, 0.95], ["legs", 1.9, 0.5]]:
			cam.global_position = base + d * float(k[1]) + Vector3.UP * float(k[2])
			cam.look_at(base + Vector3.UP * float(k[2]), Vector3.UP)
			cam.make_current()
			await tree.create_timer(0.4).timeout
			await _fall_snap("stand_%s_%s_%s" % [tag, v[0], k[0]])
	camera.make_current()
	await tree.create_timer(0.4).timeout
	await _fall_snap("stand_%s_play" % tag)
	if gait:                                             # the hands in his pockets: stood still a while
		gait._still = 0.0
		gait._pocket = true
		gait._pocket_at = 9999.0
		await tree.create_timer(1.5).timeout
		for v in [["front", fwd], ["right", right], ["back", -fwd], ["close", fwd * 0.45 + right * 0.35]]:
			cam.global_position = base + (v[1] as Vector3) * (3.4 if v[0] != "close" else 2.0) + Vector3.UP * (0.95 if v[0] != "close" else 1.0)
			cam.look_at(base + Vector3.UP * 0.95, Vector3.UP)
			cam.make_current()
			await tree.create_timer(0.3).timeout
			await _fall_snap("stand_%s_pocket_%s" % [tag, v[0]])
		gait._pocket = false
		gait._still = 0.0
		gait._pocket_at = 8.0
		camera.make_current()
	if gait:                                             # his hands: close, from the front, in each pose
		for pose in ["", "open", "point", "phone", "papers", "fist", "grip"]:
			gait.hand_test = pose
			await tree.create_timer(0.6).timeout
			var hp: Vector3 = global_position + Vector3.UP * 0.85     # (both hands, from the front, a little to his right)
			cam.global_position = hp + fwd * 1.15 + right * 0.3 + Vector3.UP * 0.05
			cam.look_at(hp, Vector3.UP)
			cam.make_current()
			await tree.create_timer(0.2).timeout
			await _fall_snap("stand_%s_hand_%s" % [tag, pose if pose != "" else "relaxed"])
			var sk: Skeleton3D = gait._sk
			var msg := ""
			for sd in ["l", "r"]:
				var palm: Vector3 = (sk.get_bone_global_pose(sk.find_bone("middle_01_" + sd)).origin + sk.get_bone_global_pose(sk.find_bone("hand_" + sd)).origin) * 0.5
				for f in ["thumb_03", "index_03", "pinky_03", "thumb_01"]:
					msg += " %s_%s %.3f" % [f, sd, sk.get_bone_global_pose(sk.find_bone(f + "_" + sd)).origin.distance_to(palm)]
			print("STANDTEST hand %s distances to the palm:%s" % [pose, msg])
			if pose in ["", "fist"]:                     # (the right hand close: from his front and from his right)
				var hr: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("middle_01_r")).origin
				for vv in [["front", fwd], ["side", right]]:
					cam.global_position = hr + (vv[1] as Vector3) * 0.4 + Vector3.UP * 0.05
					cam.look_at(hr, Vector3.UP)
					await tree.create_timer(0.15).timeout
					await _fall_snap("stand_%s_rhand_%s_%s" % [tag, pose if pose != "" else "relaxed", vv[0]])
			print("STANDTEST hand %s: weights l %.2f r %.2f, index_02 bend l %.0f° r %.0f°" % [pose, float(gait.tree.get("parameters/hand_l/blend_amount")),
				float(gait.tree.get("parameters/hand_r/blend_amount")), rad_to_deg(sk.get_bone_pose_rotation(sk.find_bone("index_02_l")).get_angle()),
				rad_to_deg(sk.get_bone_pose_rotation(sk.find_bone("index_02_r")).get_angle())])
		gait.hand_test = ""
	tree.quit()


## His hand to a point (a door, a drawer's pull, a switch): turned to it, the arm reaches, the hand in `pose`;
## returns when it's there (await it), lets go `hold` seconds later. Nothing happens for a model without arms' IK.
func reach(point: Vector3, pose := "open", hold := 0.35) -> void:
	if hand_reach == null or _down > 0.0 or scripted:
		return
	var to := Vector3(point.x - global_position.x, 0.0, point.z - global_position.z)
	if to.length() > 0.1:                                # (facing it first, at a person's turn)
		var want := atan2(to.x, to.z)
		var tw := create_tween()
		tw.tween_method(func(v: float): _model_yaw = lerp_angle(_model_yaw, want, v), 0.0, 1.0, 0.18)
		await tw.finished
	var low := point.y - global_position.y               # (low down: crouched for it; at the ground, the pick-up)
	if gait and low < 0.35 and pose in ["grip", "take", "open"]:
		await pick_up(point)
		return
	if gait and low < 0.75 and not gait.crouched:
		set_crouch(true)
		await get_tree().create_timer(0.35).timeout
		await hand_reach.go(point, pose, hold)           # (back as the hand gets there, as a reach is: the drawer
		_stand_after.call_deferred(hold + 0.35)          #  opens then; up again once it has let go)
		return
	await hand_reach.go(point, pose, hold)


func _stand_after(secs: float) -> void:
	await get_tree().create_timer(secs).timeout
	if gait and gait.crouched and _down == 0.0:
		set_crouch(false)


## Picking something up off the ground (stage A6): facing it, then his PickUp clip (story_karthik_loco.glb: feet
## planted, a deep squat, folding at the hips, the right hand down to the ground, the left on the knee) with the hand
## laid onto the thing itself at the low point (reach.gd: resting on what's under it, not through it), a grip, up
## again. Awaitable; false if he couldn't (down, in a scene, or it's more than ~0.75 m off: a step nearer first).
func pick_up(point: Vector3) -> bool:
	if hand_reach == null or gait == null or anim == null or _down > 0.0 or scripted:
		return false
	var flat := Vector2(point.x - global_position.x, point.z - global_position.z)
	if flat.length() > 0.75:
		return false
	if not anim.has_animation("PickUp"):
		var was_low: bool = gait.crouched              # (no clip: as low as a crouch goes, the arm the rest)
		set_crouch(true)
		await get_tree().create_timer(0.35).timeout
		await hand_reach.go(point, "grip", 0.35)            # (not reach(): it would come back here)
		if not was_low:
			set_crouch(false)
		return true
	var want := atan2(flat.x, flat.y) + 0.25             # (turned a little left of it: the right hand comes down on it)
	var tw := create_tween()
	tw.tween_method(func(v: float): _model_yaw = lerp_angle(_model_yaw, want, v), 0.0, 1.0, 0.18)
	await tw.finished
	var a := anim.get_animation("PickUp")
	a.loop_mode = Animation.LOOP_NONE
	gait.release("PickUp")
	gait.acting = true
	await get_tree().create_timer(a.length * 0.3).timeout   # (on the way down: the hand to it from here)
	hand_reach.go(point, "grip", a.length * 0.25)
	await get_tree().create_timer(a.length * 0.7 - 0.05).timeout
	if gait.acting and anim.current_animation == "PickUp":
		gait.acting = false
		gait.resume()
	return true


## A gesture or a reaction (stage A6), from the crowd's clips on his rig, handed over and back as a seat is (no
## snap: pose_fade.gd): wave, point, handshake, namaste, nod, wobble (the head's "yes"), shake (the head's "no"),
## shrug, nervous (fear), hit (pain, a blow), stagger_f/b/l/r, relief, laugh, comfort, give. Awaitable.
const ACTS := {"wave": "Wave", "point": "Point", "handshake": "Handshake", "namaste": "Namaste", "nod": "Nod",
	"wobble": "Wobble", "shake": "Shake", "shrug": "Shrug", "nervous": "Nervous", "hit": "HitReact", "stagger_f": "StaggerF",
	"stagger_b": "StaggerB", "stagger_l": "StaggerL", "stagger_r": "StaggerR", "relief": "Relief", "laugh": "Laugh",
	"comfort": "Comfort", "give": "Give", "surprise": "Surprise"}


const ONCE := ["handshake", "hit", "stagger_f", "stagger_b", "stagger_l", "stagger_r", "relief", "give", "surprise", "namaste", "shrug"]


func act(kind: String, secs := -1.0) -> bool:
	if gait == null or anim == null or _down > 0.0 or scripted or not ACTS.has(kind):
		return false
	CrowdClips.add(model, "m")
	var clip := str(ACTS[kind]) if anim.has_animation(str(ACTS[kind])) else "crowd/" + str(ACTS[kind])   # (his own first)
	if not anim.has_animation(clip):
		return false
	var a := anim.get_animation(clip)
	var once := kind in ONCE                             # (a reaction happens once: ended after one pass; the crowd's
	gait.release(clip)                                   #  copies loop, and their library may be every NPC's: untouched)
	gait.acting = true
	var t := secs if secs > 0.0 else (a.length - 0.05 if once else 2.5)
	await get_tree().create_timer(t).timeout
	if gait.acting and anim.current_animation == clip:    # (unless he walked off, or something else took over)
		gait.acting = false
		gait.resume()
	return true


## Low or up: the capsule shortened to a crouching man's height (1.15 m) or back; standing only where there's room
## over his head (a ray up the capsule's extra height). Returns whether he's now crouched.
## Climbing (the user, 2027-01-02: "make him climb the wall"): Space facing a wall from a knee to 2.4 m high, a
## step from it: he reaches up, pulls himself onto its top, swings over and drops down the far side (a compound
## wall); if it's deep (a raised platform, a low roof) he stays up on it. Not into a drop of more than 3.5 m.
## {"up": the top at his side, "over": on the top, "land": where he comes down, "h": its height}. Empty if none.
var _climbing := false


var climb_why := ""                   # (testing: why the last wall before him wasn't one to climb)


## Climbing walls with Space is off (the user, 2027-01-02: "not good or avoid climbing"): without real motion capture
## it didn't look right. Space is a plain jump again. --climb turns it back on (and --climbtest uses it).
static var CLIMB_ON := "--climb" in OS.get_cmdline_user_args() or " ".join(OS.get_cmdline_user_args()).contains("--climbtest=")


func climb_spot() -> Dictionary:
	var space := get_world_3d().direct_space_state
	var fwd := Vector3(sin(_model_yaw), 0.0, cos(_model_yaw))
	var base := global_position
	var ex: Array[RID] = [get_rid()]
	var ray := func(a: Vector3, b: Vector3) -> Dictionary:
		var q := PhysicsRayQueryParameters3D.create(a, b)
		q.exclude = ex
		return space.intersect_ray(q)
	var hit: Dictionary = {}
	for kh in [0.55, 1.0]:                               # (a knee's height, or a waist's: over a plinth or a step)
		hit = ray.call(base + Vector3.UP * kh, base + Vector3.UP * kh + fwd * 1.3)
		if not hit.is_empty():
			break
	if hit.is_empty():
		climb_why = "nothing before him"
		return {}
	var nrm: Vector3 = hit["normal"]
	var into := Vector3(-nrm.x, 0.0, -nrm.z)
	if absf(nrm.y) > 0.35 or into.length() < 0.5 or into.normalized().dot(fwd) < 0.5:
		climb_why = "not a wall facing him"
		return {}
	into = into.normalized()
	if hit.get("collider") is RigidBody3D or hit.get("collider") is CharacterBody3D or hit.get("collider") is VehicleBody3D:
		climb_why = "a vehicle, a person or a thing that moves"
		return {}
	var hp: Vector3 = hit["position"]
	var F := Vector3(hp.x, base.y, hp.z)                # the face, at his feet's level
	var side := into.cross(Vector3.UP)
	# the ground's height along the way, from above: every 5 cm from the face on (the obstacle's top, how far it goes,
	# then the far side), down the middle and where each hand goes
	var profile := func(off: float) -> Array:
		var out := []
		var d := 0.03
		while d <= 2.2:
			var p: Vector3 = F + into * d + side * off
			var g: Dictionary = ray.call(Vector3(p.x, base.y + 2.9, p.z), Vector3(p.x, base.y - 3.6, p.z))
			out.append([d, NAN if g.is_empty() else (g["position"] as Vector3).y, 0.0 if g.is_empty() else (g["normal"] as Vector3).y])
			d += 0.05
		return out
	var mid: Array = profile.call(0.0)
	var top_y := -INF
	var thick := 0.0
	var i := 0
	while i < mid.size() and not is_nan(float(mid[i][1])) and float(mid[i][1]) > base.y + 0.4:
		top_y = maxf(top_y, float(mid[i][1]))          # (a gate leaf before a wall: one thing, its higher top)
		thick = float(mid[i][0]) + 0.025
		i += 1
	if i == 0:
		climb_why = "no top found over the face"
		return {}
	var h := top_y - base.y
	if h < 0.5 or h > 2.45:
		climb_why = "%.2f m high: not 0.5-2.45" % h
		return {}
	var lo := INF
	for k in i:
		lo = minf(lo, float(mid[k][1]))
	if top_y - lo > 0.3:
		climb_why = "its top isn't level (%.2f m up and down)" % (top_y - lo)
		return {}
	for off in [-0.25, 0.25]:                           # (where the hands go: the same top, not a bar, a post, a pot)
		var sp: Array = profile.call(off)
		if is_nan(float(sp[1][1])) or absf(float(sp[1][1]) - float(mid[1][1])) > 0.06:
			climb_why = "narrow: not the same top where his hands go"
			return {}
	for hg in [0.3, 0.8, 1.3]:                          # (room over it: no railing's bars, no roof)
		if not ray.call(F - into * 0.35 + Vector3.UP * (h + hg), F + into * (thick + 0.5) + Vector3.UP * (h + hg)).is_empty():
			climb_why = "something over its top (bars, a roof) at %.1f m" % hg
			return {}
	var deep := thick >= 1.2 or i >= mid.size()
	var land := Vector3.INF
	if deep:                                            # a platform, a low roof: up onto it, standing
		var on := F + into * 0.3                        # (ClimbUp ends with his feet 0.26 m past the edge)
		on.y = top_y
		if not ray.call(on + Vector3.UP * 0.2, on + Vector3.UP * 1.8).is_empty():
			climb_why = "no room to stand on it"
			return {}
		land = on
		thick = -1.0
	else:
		for k in range(i, mid.size()):                  # the far side: the ground a step on from the top, below it
			var d := float(mid[k][0])
			if d < thick + 0.4:
				continue
			var y := float(mid[k][1])
			if is_nan(y) or float(mid[k][2]) < 0.7 or y > top_y - 0.45:
				continue
			if y < top_y - 3.2:
				climb_why = "the far side drops %.1f m" % (top_y - y)
				return {}
			var q := F + into * d
			q.y = y
			if not ray.call(q + Vector3.UP * 0.3, q + Vector3.UP * 1.75).is_empty():
				continue
			land = q
			break
		if land == Vector3.INF:
			climb_why = "nowhere to come down"
			return {}
	climb_why = ""
	return {"h": h, "face": F, "into": into, "thick": thick, "top_y": top_y, "land": land + Vector3.UP * 0.02,
		"land_d": (land - F).dot(into)}


## The clips (tools/humans/climb_clips.py: crowd_climb_m.glb, into his "crowd" set): the wall each was made on (its
## height, where its face stood from his ankles, its thickness), where he ends (on from the start, and up), and the
## stretches of it: hands on the top (jump → let go), over the top (crossing it), the drop to the ground.
const CLIMBS := {
	"ClimbHigh": {"h": 1.8, "face": 0.60, "thick": 0.25, "end": 1.40, "grab": [0.10, 0.20], "cross": [0.58, 0.78], "drop": [0.78, 0.93]},
	"Vault": {"h": 1.0, "face": 0.55, "thick": 0.25, "end": 1.30, "grab": [0.05, 0.16], "cross": [0.16, 0.52], "drop": [0.34, 0.74]},
	"ClimbUp": {"h": 1.8, "face": 0.60, "thick": 0.25, "end": 0.86, "grab": [0.10, 0.20], "cross": [0.58, 0.78], "drop": [2.0, 2.0]}}


static func _ramp(u: float, r: Array) -> float:
	if u <= float(r[0]):
		return 0.0
	if u >= float(r[1]):
		return 1.0
	var x := (u - float(r[0])) / maxf(float(r[1]) - float(r[0]), 0.001)
	return x * x * (3.0 - 2.0 * x)


func _climb(c: Dictionary) -> void:
	var name := "Vault" if float(c["h"]) < 1.35 else ("ClimbUp" if float(c["thick"]) < 0.0 else "ClimbHigh")
	CrowdClips.add(model, "m")
	var clip := "crowd/" + name
	if anim == null or model == null or not anim.has_animation(clip):
		return                                            # (no clip: not over it at all, rather than sliding)
	var K: Dictionary = CLIMBS[name]
	_climbing = true
	velocity = Vector3.ZERO
	var into: Vector3 = c["into"]
	var start: Vector3 = c["face"] - into * float(K["face"])   # (where the clip had him stand: that far from the face)
	start.y = global_position.y
	var my := atan2(into.x, into.z)                       # (the model faces +Z)
	if gait:
		gait.release()
	if _shape:
		_shape.set_deferred("disabled", true)
	model.global_rotation = Vector3(0.0, my, 0.0)
	_model_yaw = my
	_want_yaw = my
	var tw := create_tween()                              # (a half step to the spot, facing the wall)
	tw.tween_property(self, "global_position", start, clampf(start.distance_to(global_position) / 1.2, 0.05, 0.4))
	await tw.finished
	var a := anim.get_animation(clip)
	a.loop_mode = Animation.LOOP_NONE
	anim.play(clip, 0.15)
	var hh := float(c["h"]) - float(K["h"])               # the wall higher (+) than the clip's: everything up by it
	var thick := maxf(float(c["thick"]), 0.0) - float(K["thick"]) if float(c["thick"]) >= 0.0 else 0.0
	var land_dy: float = float((c["land"] as Vector3).y) - start.y if name != "ClimbUp" else float(c["h"])
	var more := float(c["land_d"]) - (float(K["end"]) - float(K["face"])) - thick   # (and the far ground further on)
	var end_at: Vector3 = c["land"]                       # (where the check found the ground: not the clip's own end)
	var t := 0.0
	var dur := a.length
	while t < dur:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		var u := clampf(t / dur, 0.0, 1.0)
		var up := hh * _ramp(u, K["grab"])               # (hands onto its top: as high as the wall, from the jump)
		if name != "ClimbUp":                             # (down the far side: to the ground there, not the clip's)
			up = lerpf(up, land_dy, _ramp(u, K["drop"]))
		var fwd := thick * _ramp(u, K["cross"]) + more * _ramp(u, K["drop"])   # (a thicker top: on by it as he crosses)
		var glide := _ramp(u, [0.15, 0.95])               # his body (and the camera) on with him, the model held back
		var body := start.lerp(end_at, glide)             #  by as much: the clip's own hips carry him
		global_position = body
		var off := start + into * fwd + Vector3.UP * up - body
		model.position = global_basis.inverse() * off
	global_position = end_at + Vector3.UP * 0.02
	model.position = Vector3.ZERO
	reset_physics_interpolation()
	if _shape:
		_shape.set_deferred("disabled", false)
	if gait:
		gait.resume()
	velocity = Vector3.ZERO
	_climbing = false


## (testing) --climbtest=x,z: there, the nearest wall he can get over in any direction; up and over it, pictures.
func climb_test(at: Vector2) -> void:
	var tree := get_tree()
	await tree.create_timer(8.0).timeout
	var want_h := -1.0
	for a in OS.get_cmdline_user_args():                  # (--climbh=lo,hi: a wall of that height only)
		if a.begins_with("--climbh="):
			want_h = float(a.get_slice("=", 1).get_slice(",", 0))
	var hi := 99.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--climbh="):
			hi = float(a.get_slice("=", 1).get_slice(",", 1))
	var space := get_world_3d().direct_space_state
	var gy := global_position.y
	var g := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(at.x, gy + 60.0, at.y), Vector3(at.x, gy - 60.0, at.y)))
	var o := Vector3(at.x, (g["position"] as Vector3).y if not g.is_empty() else gy, at.y)
	for ring in [0.0, 6.0, 12.0, 18.0]:
		for k in 24:
			var d := Vector3(sin(k * TAU / 24.0), 0.0, cos(k * TAU / 24.0))
			var o2: Vector3 = o + Vector3(cos(k * 1.7), 0, sin(k * 1.7)) * float(ring)
			var q := PhysicsRayQueryParameters3D.create(o2 + Vector3.UP * 0.55, o2 + Vector3.UP * 0.55 + d * 10.0)
			q.exclude = [get_rid()]
			var h := space.intersect_ray(q)
			if h.is_empty():
				continue
			var stand: Vector3 = (h["position"] as Vector3) - d * 0.55
			global_position = Vector3(stand.x, o2.y + 0.05, stand.z)
			_model_yaw = atan2(d.x, d.z)
			await tree.physics_frame
			await tree.physics_frame
			var c := climb_spot()
			print("CLIMBSURVEY at %s facing %s: %s" % [str(Vector2(global_position.x, global_position.z).snapped(Vector2(0.1, 0.1))),
				str(Vector2(d.x, d.z).snapped(Vector2(0.01, 0.01))), climb_why if c.is_empty() else "CLIMB %.2f m high, %.2f thick, into %s" % [float(c["h"]), float(c["thick"]), str(Vector2(c["into"].x, c["into"].z).snapped(Vector2(0.01, 0.01)))]])
			if c.is_empty() or (want_h > 0.0 and (float(c["h"]) < want_h or float(c["h"]) > hi)) or "--climbsurvey" in OS.get_cmdline_user_args():
				continue
			print("CLIMBTEST wall %.2f m high, %.2f thick, at %s" % [float(c["h"]), float(c["thick"]), str(h["position"])])
			var into: Vector3 = c["into"]
			var side := Camera3D.new()                    # from the side, level with the top
			side.fov = 55.0
			get_parent().add_child(side)
			var mid: Vector3 = c["face"] + into * 0.4 + Vector3.UP * float(c["h"]) * 0.7
			side.global_position = mid - into * 3.6 + into.cross(Vector3.UP) * 2.6 + Vector3.UP * 0.6   # (behind him, to one side: nothing across the wall in the way)
			side.look_at(mid, Vector3.UP)
			side.make_current()
			await tree.create_timer(0.6).timeout
			Input.action_press("jump")                    # (the real way: Space, as the player presses it)
			await tree.physics_frame
			await tree.physics_frame
			Input.action_release("jump")
			if not _climbing:
				print("CLIMBTEST Space pressed but no climb")
				continue
			var t0 := Time.get_ticks_msec()
			var n := 0
			var sk := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
			while _climbing and n < 12:
				await tree.create_timer(0.22).timeout
				var hl := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hand_l"))
				var hr := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hand_r"))
				print("CLIMBTEST t %.2f body %s hands y over the top %.2f %.2f, past the face %.2f %.2f" % [(Time.get_ticks_msec() - t0) / 1000.0,
					str(global_position), hl.origin.y - float(c["top_y"]), hr.origin.y - float(c["top_y"]),
					(hl.origin - (c["face"] as Vector3)).dot(into), (hr.origin - (c["face"] as Vector3)).dot(into)])
				await _fall_snap("climb_%02d" % n)
				n += 1
			while _climbing:
				await tree.physics_frame
			await tree.create_timer(0.8).timeout
			await _fall_snap("climb_%02d" % n)
			camera.make_current()
			await tree.create_timer(0.6).timeout
			await _fall_snap("climb_end")
			var past := (global_position - (c["face"] as Vector3)).dot(c["into"])
			print("CLIMBTEST over: at %s, %.2f m past the face (the top %.2f thick): %s, on the floor %s, moving %.2f" % [str(global_position),
				past, float(c["thick"]), "ACROSS" if past > maxf(float(c["thick"]), 0.0) + 0.1 or float(c["thick"]) < 0.0 else "NOT ACROSS", is_on_floor(), velocity.length()])
			tree.quit()
			return
	print("CLIMBTEST no wall to climb near %s" % str(at))
	tree.quit()


func set_crouch(low: bool) -> bool:
	if gait == null or low == gait.crouched:
		return gait != null and gait.crouched
	if not low:
		var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.1, global_position + Vector3.UP * 1.8)
		q.exclude = [get_rid()]
		if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			return true                                  # (something over him: he stays down)
	gait.crouched = low
	_capsule.height = 1.15 if low else 1.75
	_shape.position.y = _capsule.height * 0.5
	return low


## Into a seat as a person sits: to just in front of it (his back to it), then down onto it (crowd_clips.py SitDown:
## the feet stay where they are, the knees and hips bend, the chest forward for balance), then seated (pose). seat: where
## his hips go, yaw: the way he faces seated (as rotation.y). Awaitable. Without the clip: straight into the pose.
const CrowdClips := preload("res://scripts/city/crowd_clips.gd")
const SIT_BACK := 0.42               # (SitDown's hips travel back this far onto the seat: its feet stand this far ahead)
const SitPerson := preload("res://scripts/people/sit_person.gd")


func sit_down_at(seat: Vector3, yaw: float, pose := "Sit") -> void:
	if anim == null or model == null:
		return
	_sat_from = global_position                           # (where he stood: back here if standing up leaves him in something)
	set_chair(seat)
	if _shape:                                             # (his body out of the way while he sits: stepping onto the
		_shape.set_deferred("disabled", true)              #  seat it shoved the movable chair off, he sat on air)
	CrowdClips.add(model, "m")
	if gait:                                               # (his own tree out of the way while he sits: handed over
		gait.release()                                     #  from the pose he's in, gait.gd)
	rotation.y = yaw
	var my := yaw + PI                                     # (the model faces +Z)
	var fwd := Vector3(sin(my), 0.0, cos(my))
	var feet := seat + fwd * SIT_BACK
	feet.y = global_position.y if absf(global_position.y - seat.y) < 1.2 else seat.y
	var d := Vector2(feet.x - global_position.x, feet.z - global_position.z).length()
	if d > 0.15 and anim.has_animation("Walk"):            # (a few steps to the seat's front)
		anim.play("Walk", 0.25)
		var walk_yaw := atan2(feet.x - global_position.x, feet.z - global_position.z)
		model.global_rotation = Vector3(0.0, walk_yaw, 0.0)
		var tw := create_tween()
		tw.tween_property(self, "global_position", Vector3(feet.x, global_position.y, feet.z), clampf(d / 1.2, 0.25, 2.5))
		await tw.finished
	model.global_rotation = Vector3(0.0, my, 0.0)          # (turned, his back to the seat)
	_model_yaw = my
	if anim.has_animation("crowd/SitDown"):
		var a := anim.get_animation("crowd/SitDown")
		a.loop_mode = Animation.LOOP_NONE
		anim.play("crowd/SitDown", 0.25)
		await get_tree().create_timer(a.length - 0.05).timeout
	if anim.has_animation(pose):                           # (into the seated pose, whose hips are its own place: he's
		anim.play(pose, SitPerson.HANDOFF)                 #  slid back onto the seat over the crossfade, not jumped, so
	await SitPerson._slide(self, Vector3(seat.x, seat.y, seat.z))   #  his hips stay still: sit_person.gd, the test)


## Up out of the seat he's in (the reverse: the feet first, the chest forward, up); then standing. Awaitable.
func stand_up_from_seat() -> void:
	if anim == null or model == null:
		return
	var my := model.global_rotation.y
	var fwd := Vector3(sin(my), 0.0, cos(my))
	if anim.has_animation("crowd/StandUp"):                # (StandUp starts with the hips SIT_BACK behind the feet: he's
		var a := anim.get_animation("crowd/StandUp")        #  slid forward to them over the crossfade, the hips still)
		a.loop_mode = Animation.LOOP_NONE
		anim.play("crowd/StandUp", SitPerson.HANDOFF)
		await SitPerson._slide(self, global_position + fwd * SIT_BACK)
		await get_tree().create_timer(a.length - SitPerson.HANDOFF - 0.05).timeout
	if gait:
		gait.resume()                                      # (the tree has him again, from the pose he stood up in)
	elif anim.has_animation("Idle"):
		anim.play("Idle", 0.3)
	if _shape:
		_shape.set_deferred("disabled", false)
	free_chair()
	if _in_furniture():                                    # (stood up into a desk, a counter: the room's walls and
		var stood := global_position                       #  furniture are one-sided, he'd walk out through them, the
		var d := 0.08                                      #  user 2026-12-16: a step back toward the seat till he's
		while d <= 0.6 and _in_furniture():                #  clear; else back where he was before he sat)
			global_position = stood - fwd * d
			d += 0.08
		if _in_furniture() and _sat_from != Vector3.INF:
			global_position = _sat_from
		print("PLAYER stood up inside furniture: moved %.2f m" % stood.distance_to(global_position))
	_sat_from = Vector3.INF


var _sat_from := Vector3.INF
var _chair: RigidBody3D = null


func free_chair() -> void:
	if is_instance_valid(_chair):                          # (the chair's its own again: it can be knocked about)
		_chair.freeze = false
		_chair.sleeping = true
	_chair = null


## The movable chair at a seat (story.gd _movables: Body_Move_*), set back on its feet where it was built and held
## there while he sits (the user, 2026-12-19: walked into, it lay on its side and he sat in the air over it).
func set_chair(seat: Vector3) -> void:
	_chair = null
	var best := 0.9
	for n in get_tree().root.find_children("Body_Move_*", "RigidBody3D", true, false):
		var rb := n as RigidBody3D
		var r := rb.get_parent() as Node3D
		if r == null or not rb.has_meta("home"):
			continue
		var home: Transform3D = r.global_transform * (rb.get_meta("home") as Transform3D)
		var d := Vector2(home.origin.x - seat.x, home.origin.z - seat.z).length()
		var d2 := Vector2(rb.global_position.x - seat.x, rb.global_position.z - seat.z).length()
		if minf(d, d2) < best:
			best = minf(d, d2)
			_chair = rb
	if _chair == null:
		return
	var r2 := _chair.get_parent() as Node3D
	_chair.linear_velocity = Vector3.ZERO
	_chair.angular_velocity = Vector3.ZERO
	_chair.freeze = true
	_chair.global_transform = r2.global_transform * (_chair.get_meta("home") as Transform3D)


## Is his body inside something fixed (a desk, a counter, a wall)? A slim column (his middle, from the knees up), so
## the floor, an edge he only brushes and the chair he has just left (a movable, a RigidBody) don't count.
func _in_furniture() -> bool:
	var cap := CapsuleShape3D.new()
	cap.radius = 0.1
	cap.height = 1.1
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * 0.95)
	q.exclude = [get_rid()]
	q.collide_with_areas = false
	for h in get_world_3d().direct_space_state.intersect_shape(q, 8):
		if h.collider is StaticBody3D:
			return true
	return false


func _sit_test() -> void:
	var tree := get_tree()
	await tree.create_timer(2.0).timeout
	set_physics_process(false)
	var my := _model_yaw
	var fwd := Vector3(sin(my), 0.0, cos(my))
	var seat := global_position - fwd * 1.0                # a chair a metre behind him, facing the way he does
	var chair := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.45, 0.46, 0.45)
	chair.mesh = b
	get_parent().add_child(chair)
	chair.global_position = seat + Vector3.UP * 0.23 - fwd * 0.05
	var cam := Camera3D.new()
	cam.fov = 45.0
	get_parent().add_child(cam)
	var right := fwd.cross(Vector3.UP)
	cam.global_position = seat + fwd * 2.6 + right * 1.3 + Vector3.UP * 1.3   # (from in front, a little to his side)
	cam.look_at(seat + fwd * 0.2 + Vector3.UP * 0.6, Vector3.UP)
	cam.make_current()
	sit_down_at.call_deferred(seat, my - PI, "Sit")       # (the sitting runs; the pictures are taken as it goes)
	if "--sitshots" in OS.get_cmdline_user_args():        # (--sitshots: a picture every quarter second through it,
		for k in 14:                                       #  sitshot_00.jpg ... in user://)
			await tree.create_timer(0.25).timeout
			await _fall_snap("sitshot_%02d" % k)
	await tree.create_timer(1.55).timeout
	await _fall_snap("sit_1_going_down")
	await tree.create_timer(1.6).timeout
	await _fall_snap("sit_2_seated")
	stand_up_from_seat.call_deferred()
	await tree.create_timer(0.6).timeout
	await _fall_snap("sit_3_getting_up")
	await tree.create_timer(1.4).timeout
	await _fall_snap("sit_4_up")
	print("SITTEST done")
	tree.quit()
