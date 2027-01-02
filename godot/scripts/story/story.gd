extends Node
## The story runner for Part 1 (docs/STORY_BIBLE.md): plays a chapter file (story/slice.json) step by step in the
## Coimbatore city scene. Steps:
##   card      a title card on black (clock set if given); Enter or a few seconds
##   talk      dialogue, Enter for the next line; "backdrop" plays it over black (a scene we can't show yet)
##   drive     an objective: a beam and a map pin at a place; done when you stop inside its radius.
##             "comfort" rates the ride with a passenger (hard braking, swerving, bumps, fines);
##             "ride_talk" plays lines as subtitles while you drive
##             "realtime": the clock runs at real speed (1 game minute a real minute), for drives where the
##             story's timeline matters (GAME_RULES.md §1); "by": a deadline ("22:20"), checked on arrival
##   comfort_verdict  the passenger's word on the ride (5 / 3 / 1 stars)
##   jump      a card on black while the car is moved to another place (the story skips the drive between)
##   deliver_verdict  the customer's word on a delivery made by the deadline or late, and the pay for it
##   task      a hands-on picture task (tasks.gd: sign, count, hang, otp) with a tip from the owner; its result
##             is remembered (e.g. short_found) for later steps
##   scene     a cutscene in the world: the cast (story people, tools/people.py) placed around the car, shots with
##             a camera (positions in the car's frame: x right, y up, z forward, metres), characters walking,
##             talking, getting in; lines as subtitles; black bars. Enter: next shot
##   room      a scene in a room (tools/building_interiors.py: home, dev_office, bank...), loaded under the
##             street at the place ("at"): people stand on its marks ("mark": Mark_<name>), shots use its
##             planned cameras ("cam": "wide" → Cam_wide / Look_wide); "keep_room" keeps it (and the camera)
##             for the tasks and talk that follow, until a drive or a jump
##   lapse     time passing on screen: the camera holds on the street while the clock and the sky run to "to"
##   meet      someone standing at the place: get out (F), walk up and press E to talk
##   covert    on foot, he hears what he mustn't be seen hearing ("who" at the tractor "spot"): stand near, eyes off
##             them, phone recorder on (P); looking at them frays their nerves until they walk away (see _covert)
##   home      walk the house yourself (the room, "room"/"at"): "visits" in order, each a place in it ("to": its
##             mark) where E does that place's task (the bathroom: brush and bathe; the kitchen: a meal from the
##             month's groceries...); a marker shows where to go next
##   eat_out   find somewhere to eat: "eateries" (places) on the map; on foot at any door, E: inside (room_mess, or
##             "rooms": place → room, e.g. the five-star's restaurant), Karthik at a table, its menu, paid from
##             the wallet
##   gigs      a delivery shift on the rider app: orders one after another (a restaurant of "pickups", a neighbourhood
##             of "drops", pay by distance, a tip when on time); E takes the order, Q ends the shift (or "until")
##   choose    a choice: "prompt" and "options" (1, 2, 3 on the keyboard), each one may "set" a flag (later steps
##             follow it with "when" / "unless"), "pay" from the wallet and change Karthik's "stress"; one with
##             "max_stress" is out of reach for a Karthik more stressed than that (shown with its "shaken" line)
##   climb     on foot through a room ("room"/"at", from Mark_"start") up to Mark_landing, where the talk that
##             follows takes place; walking past Mark_cut the power fails (as it does in Coimbatore): the lights die
##             and the phone's torch comes on
##   free      free drive with a goal line, the end of the chapter
## Any step may have "when": flag / "unless": flag / "when_any" / "unless_any": [flags] (results of earlier tasks)
## and is skipped otherwise; any line
## may "pay" an amount into the wallet when it's shown (a tip from the owner, a customer).
## T switches English / Tamil at any time. The clock runs (GAME_RULES.md §1) while you drive, pauses on cards
## and in talk.
##   --storyskip     testing: each drive step jumps the car to its place after 3 s, and talk advances by itself
##   --storyshots=D  testing: a screenshot of every card, talk line and arrival into the folder D
##   --storyflags=a,b / --storymoney=N  testing: with --storyfrom, what had happened before, and his wallet
##   --eatat=P       testing: the lunch break is eaten at the place P (an eat_out "eateries" key)
##   --storyta       start in Tamil
##   --storychoose=N testing: at every choice, option N (1, 2...)
##   --storyfrom=N   testing: start the chapter at step N
##   --storyclock=HH:MM testing: the clock it starts at
const Prof := preload("res://scripts/drive/prof.gd")

const Sim := preload("res://scripts/drive/sim.gd")
const Tasks := preload("res://scripts/story/tasks.gd")
const Surfaces := preload("res://scripts/surfaces.gd")
const Table := preload("res://scripts/story/table.gd")
const Wall := preload("res://scripts/story/wall.gd")
const Interact := preload("res://scripts/story/interactable.gd")
const Fight := preload("res://scripts/story/fight.gd")
const CombatFx := preload("res://scripts/combat/combat_fx.gd")
const Hide := preload("res://scripts/story/hide.gd")
const Dvr := preload("res://scripts/story/dvr.gd")
const News := preload("res://scripts/story/news.gd")
const Doorbell := preload("res://scripts/story/doorbell.gd")
const Crowd := preload("res://scripts/city/crowd.gd")
const Hud := preload("res://scripts/ui/hud_style.gd")
const Keypad := preload("res://scripts/story/keypad.gd")
const Jigsaw := preload("res://scripts/story/jigsaw.gd")
const Pattern := preload("res://scripts/story/pattern.gd")
const HomeLife := preload("res://scripts/story/home_life.gd")
const Fluxora := preload("res://scripts/story/fluxora.gd")
const Shop := preload("res://scripts/story/shop.gd")
const Dealer := preload("res://scripts/story/dealer.gd")
const Standing := preload("res://scripts/story/standing.gd")
const Court := preload("res://scripts/story/court.gd")
const Actor := preload("res://scripts/story/actor.gd")
const Clips := preload("res://scripts/city/crowd_clips.gd")
const Walker := preload("res://scripts/player.gd")
const RoomSound := preload("res://scripts/city/room_sound.gd")
const CHAPTER := "res://story/slice.json"

var city                            # city_test.gd: car placement, `placed`
var car
var map
var hud
var fines
var lang: String = preload("res://scripts/settings.gd").lang()   # (the settings screen's choice, else the computer's)
var data := {}
var step := -1
var cur := {}
var line_i := 0
var t_step := 0.0
var stars := 5.0
var _pen := 0.0                     # comfort penalty, in stars
var _prev_v := Vector3.ZERO
var _challans0 := 0
var _ride_i := -1
var _ride_t := 0.0
var _enter_down := false
var _t_down := false
var _skip := false
var _shots := ""
var _jumped := false
var _house_park: Array = []                          # where his two-wheeler stands outside his house (_out_the_door)
var _cut_in := false                                # a "jump" just cut to the place: a "meet" there starts at once
var on_time := true                 # the last deadline ("by") was met
const FAST_EARLY := 8.0              # a gig delivered this many minutes before its time: the fast tip
var _arrive_min := -1.0             # when he got there, for the last deadline (a fast delivery's tip: deliver_verdict)
const DRIVE_CLOCK := 5.0            # game minutes a real minute at the wheel (30 on foot and waiting): GAME_RULES.md §1
var _skip_minutes := 0.0            # (testing) game minutes a skipped real-time drive would have taken
var _shot_n := 0
var _gig := {}                       # the delivery shift ("gigs"): the order on offer or under way
var _gig_done := 0                   # orders delivered this shift
var _gig_test_cancelled := false
var _gig_due := 0                    # cancellation fines the wallet couldn't cover: taken from the next payouts
const GIG_FINE := 50                 # an order cancelled on the way to the pickup
const GIG_FINE_FOOD := 150           # cancelled with the food in his bag: the fine and the restaurant's bill
var _gig_earned := 0                 # and what they paid
var _q_down := false
var _peek := -1                     # (testing) the house visit the walker was set down near
var _beam: MeshInstance3D
const SAVE := "user://story_save.json"      # the story's own save (menu: Continue): each morning, and at each checkpoint
const MORNING := "user://story_morning.json"  # (the last morning alone: a conviction goes back to it, not to the court's door)
const PHOTO_DIR := "user://story_photos"   # (the save's pictures: his phone's, the wall's, as PNGs)
var _slept := false                  # (a night's sleep just ended: the next step is a morning, saved)
var _just_loaded := false            # (the step a save was continued at: not saved again on entering it)
var standing := Standing.new()      # where he stands: suspicion, reputation, each witness's trust (standing.gd)
var evidence := {}                  # tag → {title, body, paid}: what he can put before the court (court.gd)
var flags := {}                     # what the player did in tasks (short_found, signed, ...)
var _paid := {}                     # lines that already paid (step:line)
var tasks: Control
var _walker_paused := false                     # (he was on his feet when a task step put a slip in front of him)
var table: Control                    # the questioning (table.gd)
var wall: Control                     # the wall in his room (wall.gd)
var dvr: Control                      # a camera recorder's footage on someone's monitor (dvr.gd)
var news: Control                     # the news of sir's death: the radio, the TV, the paper (news.gd)
var court: Control                    # the trial: the prosecution's points, his evidence, the night on the map (court.gd)
var shop: Control                     # a shop's counter: racks, prices, his wallet (shop.gd)
var dealer: Control                   # the dealership's cards and finance desk (dealer.gd)
var _display: Array = []              # dealer: [[the vehicle on its podium, its model]]
var picks := {}                       # dealer: "bike" / "scooter" → the model chosen (saved with the story)
var _looking := {}                    # dealer: the model whose card is open
const APPA_CAR := "kovira_heritage"     # appa's old car (the jeep.gd kind: tools/cars/build_car.py)
var _outfit := {}                      # what he bought and has on ({"top": colour}), until he's home again
var day_top := ""                      # the shirt he put on this morning (dress3d.gd), under anything bought
var keypad: Control                   # a thing with a PIN, worked up close: Bala's key programmer (keypad.gd)
var jigsaw: Control                   # a torn-up paper put back together (jigsaw.gd)
var pattern_ui: Control               # a phone's pattern lock, read from the smudges (pattern.gd)
var erp_ui: Control                   # Fluxora ERP on the office computer (fluxora.gd)
var _kp := {}                          # a "keypad" step as it goes: tries, opened, the skip's own steps
var _act := {}                         # an "act" step as it goes: which way he went, the skip's time
var _prov := {}                        # a "provoke" step as it goes: his line, its time, Karthik's anger, what he has seen
var _spot := {}                        # a "spot" step as it goes: the time left, who he has already pointed at
var _ask := {}                         # an "ask" step as it goes: how often each was asked, the skip's turn, the line's time
var doorbell: Control                 # Ashwin's doorbell camera: it records him that night, plays on a tablet later (doorbell.gd)
var _park := ""                       # a place the car is being set down at, out of sight (after a ride)
var cast := {}                      # story people in the world: key → Actor
var acting: Node                      # how they act while they talk (acting.gd: feelings, gestures, faces, heads)
var _felt := {}                       # the lines whose "feel" has been counted
var _o := Vector3.ZERO              # the scene frame: origin (the car), forward, right
var _f := Vector3.FORWARD
var _r := Vector3.RIGHT
var scene_cam: Camera3D
var bars: Array = []
var shot_i := -1
var shot_t := 0.0
var _dur := 3.0
var _lapse := Vector2.ZERO          # (from, to) minutes
var _e_down := false
var _cv := {}                            # a "covert" step as it goes: the line, its time, his nerves, what the phone caught
var _sub: Label                          # what is said low, under the play (a covert step: he talks, you play on)
var _status: Label                       # a covert step's own small line at the top: the recorder's light, his nerves
var _visit := 0                       # home: which visit of the house is next
var _in_task := false                 # home / eat_out: a task is open
var _ring: MeshInstance3D             # home: the marker on the floor where to go
var _climb := 0                       # climb: 0 walking up, 1 the power's gone, 3 at the top
var _f_down := false                  # (F held: Amma's money, once per press)
var _paid_test := false
var _props: Array[Node3D] = []         # things a meet sets out (a tea stall), until the next drive
var _snap_ready := false
var _tail: Node3D                      # a car following him ("tail" on a drive: Suresh's black sedan in the mirror)
var _crumbs: Array[Vector3] = []       # (the way he drove, for it to follow)
var _crumb_d: Array[float] = []        # (how far along that way each crumb is, metres)
var _chase := {}                       # a tail he can shake ("chase"): its own speed along his way, how long he's been clear
var _tail_gap := 24.0               # (a snapshot step: its picture is in his hands)
var _climbing := false                # (on foot in a climb's room, until the story leaves it)
var _torch: SpotLight3D
var _sfx: AudioStreamPlayer
var _num_down := {}
var _f2f: Node3D                      # face to face: the person Karthik is talking to, filling the view
var _goal_first := ""                 # the goal now on his phone (its first line)
var prompt: Label                     # the key for the thing in front of him
var _KEY_LINE := RegEx.create_from_string("^(E|F|Q|P|I|Enter|Shift|Space)\\b|^[A-Z]: ")
var _knock_t := 0.0
var _note := ""                       # home: a line under the goal for a few seconds (the car's HUD is off indoors)
var _note_t := 0.0
var room: Node3D                    # the room a scene is playing in, under the street
var interact: Node3D                # its things he can use on foot (interactable.gd), if it has any
var _fight: Node                     # the godown's fight while it's on (fight.gd)
var _hide: Node                      # the night in the fields (hide.gd)
var face_light: SpotLight3D         # a soft key light on whoever is speaking (close-ups)
const ROOMS := "res://assets/interiors/room_%s.glb"
const DoorView := preload("res://scripts/city/door_view.gd")
const NewsRoom := preload("res://scripts/story/news_room.gd")
var _news_room: Node

var ui: Control
var backdrop: ColorRect
var big: Label
var small: Label
var box: PanelContainer
var who: Label
var said: Label
var hint: Label
var goal: Label
var clock: Label


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--storyskip":
			_skip = true
		if a == "--storyta":
			lang = "ta"
		if a.begins_with("--storyshots="):
			_shots = a.get_slice("=", 1)
			DirAccess.make_dir_recursive_absolute(_shots)
	_build_ui()
	_beam = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.6
	cyl.bottom_radius = 1.6
	cyl.height = 70.0
	_beam.mesh = cyl
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.75, 0.2, 0.28)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beam.material_override = m
	_beam.visible = false
	_beam.visibility_changed.connect(func():               # (the place reached or left for another: its parking mark too)
		if not _beam.visible:
			_unmark())
	add_child(_beam)


func load_chapter(path := CHAPTER) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("story: no chapter at " + path)
		return false
	data = JSON.parse_string(f.get_as_text())
	if data is Dictionary:
		standing.setup(city, data)
		chapter_path = path
	return data is Dictionary


## Another chapter now, from its first step (bail cancelled: the jail, story/jail.json); its last step is free play.
var _chapters := 0
var _bd := {}                       # (the breakdown's state: metres ridden, phase, the engine as it was)
var _chained := false               # (the prologue went on into slice.json: its first step isn't a new game's)
var chapter_path := CHAPTER
## The day as the player sees it: one count from the prologue's first morning (the user, 2026-12-26: the main story
## said "Day 1" again after the prologue and the Fluxora day). The prologue's days -2..0 are Days 1-3, the Fluxora
## day Day 4, and after its three weeks the main story's own Day 1 is Day 25. (sim.day itself is unchanged: loans,
## EMIs and saves count by it.)
const SHOWN_DAY_SLICE := 24


func shown_day(d = null) -> int:
	var day: int = int(d) if d != null else (int(fines.sim.day) if fines else 1)
	match chapter_path.get_file():
		"prologue.json":
			return day + 3
		"fluxora.json":
			return 4
	return day + SHOWN_DAY_SLICE
## A detour (bail cancelled in the middle of Part 1): the jail chapter plays at the next safe moment (a drive, a wait,
## free play: nothing half done, no scene in a room) and, at its last step, the story goes back to the step it left.
var _detour_to := ""
var _back := {}                     # the way back: {"path", "step"}


func detour(path: String) -> void:
	_detour_to = path


func _take_detour() -> void:
	var back := step
	if str(cur.get("do", "")) == "wait" and step > 0 and str(data["steps"][step - 1].get("do", "")) == "drive":
		back = step - 1                                  # (waiting somewhere: after the jail, he has to get there again)
	_back = {"path": chapter_path, "step": back}
	print("STORY detour to %s from step %d" % [_detour_to, step])
	var to := _detour_to
	_detour_to = ""
	_in_task = false
	play_chapter(to)


func play_chapter(path: String) -> bool:
	if not load_chapter(path):
		return false
	_chapters += 1
	_clear_cast()
	step = -1
	cur = {}
	return true


func playing() -> bool:
	return step >= 0 and step < data["steps"].size() and str(cur.get("do", "")) != "free"


## Where the car starts (the first scene's place), for the city scene to load the world there; continuing from a
## checkpoint, where his vehicle was then.
func spawn_point() -> Vector3:
	if Engine.has_meta("story_continue") or "--storycontinue" in OS.get_cmdline_user_args():
		var path := _save_path()
		if FileAccess.file_exists(path):
			var d = JSON.parse_string(FileAccess.get_file_as_string(path))
			if d is Dictionary and d.get("car") is Dictionary and (d["car"] as Dictionary).has("at"):
				var at: Array = d["car"]["at"]
				return Vector3(float(at[0]), 0.0, float(at[1]))
	var p: Dictionary = data["places"][data["spawn"]]
	return Vector3(p["x"], 0.0, p["z"])


func place_pos(key: String) -> Vector3:
	var p: Dictionary = data["places"][key]
	return Vector3(p["x"], 0.0, p["z"])


## Where he's to ride for a place: its box by the road ("park", tools/park_spots.py), else the place itself. (The place
## is the building's middle or a yard behind it: the marker stood there, the user 2026-12-26.)
func stop_pos(key: String) -> Vector3:
	var pl: Dictionary = data["places"][key]
	var sp: Array = pl.get("park_car", []) if car and car.get("two_wheeler") != true else []
	if sp.is_empty():
		sp = pl.get("park", [])
	return Vector3(float(sp[0]), 0.0, float(sp[1])) if not sp.is_empty() else place_pos(key)


func tr_(d) -> String:
	if d is Dictionary:
		return str(d.get(lang, d.get("en", "")))
	return str(d)


# ---- the flow ----
func _process(dt: float) -> void:
	if city and car and room == null:
		_put_up_signs(dt)
	if room != null and city and city.walker and city.walker.global_position.y < room.global_position.y - 3.0:
		var back := _mark("door")                        # (fallen out of a room somehow: back inside, by its door)
		if back == null:
			back = _mark("karthik")
		if back:
			city.walker.global_position = back.global_position + Vector3.UP * 0.2
			print("STORY fell out of the room: put back by its door")
	_door_thought(dt)
	var _p0 := Time.get_ticks_usec()
	_process_timed(dt)
	Prof.add("story", _p0)


func _process_timed(dt: float) -> void:
	if data.is_empty() or city == null:
		return
	if step < 0:
		if city.placed:
			_next()
		return
	if _detour_to != "" and not _in_task and room == null and str(cur.get("do", "")) in ["drive", "wait", "free"] \
			and (city.doors == null or city.doors.inside.is_empty()):
		_take_detour()
		return
	t_step += dt
	_keys()
	if (not _outfit.is_empty() or day_top != "") and city.walker and city.walker.model and not city.walker.model.get_meta("dressed", false):
		city.walker.model.set_meta("dressed", true)                # (a new body each time he gets off: dress it)
		_tint(city.walker.model, "top", Color.html(str(_outfit.get("top", day_top))))
	var rider = car.get("_rider") if car else null                 # (on the scooter too: he chose white at home and
	if (not _outfit.is_empty() or day_top != "") and rider is Node3D and is_instance_valid(rider) \
			and rider.get_meta("dressed_as", "") != str(_outfit.get("top", day_top)):   #  rode out in blue, the user 2026-12-20)
		rider.set_meta("dressed_as", str(_outfit.get("top", day_top)))
		_tint(rider, "top", Color.html(str(_outfit.get("top", day_top))))
	if _park != "" and str(cur.get("do", "")) != "ride" and _place_at(place_pos(_park)):
		_park = ""
	match str(cur["do"]):
		"card":
			if t_step > (2.0 if _skip else (12.0 if cur.get("missed", false) else 5.0)):   # (a list to read: longer)
				_next()
		"talk":
			if _skip and t_step > 1.2:
				_advance_line()
		"drive":
			_drive(dt)
		"home":
			if not _door.is_empty():
				_door_step()
			else:
				_home()
		"eat_out":
			_eat_out()
		"comfort_verdict", "deliver_verdict":
			if _skip and t_step > 1.2:
				_advance_line()
		"jump":
			if city.walker and not _jumped:              # (on foot when it cuts: back on it, carried there with it)
				_walk_out()
				if "_switch_gen" in city:
					city._switch_gen += 1
					city._switching = false
				if car.get("two_wheeler") == true and car.has_method("mount"):
					car.mount()
			if _place_at(place_pos(cur["to"])) and t_step > (1.5 if _skip else 3.0):
				car.visible = true
				if cur.has("mins") and fines:                # (the time it took: the tow, the wait for him)
					fines.sim.minute = fmod(fines.sim.minute + float(cur["mins"]), 1440.0)
				_cut_in = true
				_next()
		"scene", "room":
			_scene(dt)
		"lapse":
			var secs := float(cur.get("secs", 5.0)) * (0.3 if _skip else 1.0)
			var k := clampf(t_step / secs, 0.0, 1.0)
			fines.sim.minute = fmod(lerpf(_lapse.x, _lapse.y, smoothstep(0.0, 1.0, k)), 1440.0)
			if k >= 1.0:
				_cams_back()
				_next()
		"meet":
			_meet()
		"covert":
			_covert(dt)
		"keypad":
			_keypad_step()
		"jigsaw":
			_jigsaw_step()
		"lasers":
			_lasers_step(dt)
		"ask":
			_ask_step(dt)
		"spot":
			_spot_step(dt)
		"provoke":
			_provoke_step(dt)
		"act":
			_act_step()
		"shop":
			if _skip and t_step > 1.0 and shop.visible:     # (testing: the cheapest that passes; --storyshop=2 the cheapest of all)
				_shop_skip()
		"choose":
			_choose()
		"learn":
			_learn(dt)
		"breakdown":
			_breakdown(dt)
		"find_map":
			_find_map()
		"dealer":
			if not _door.is_empty():
				_door_step()
			else:
				_dealer_step()
		"finance_desk":
			if _skip and t_step > 1.0 and dealer.visible:
				dealer.auto()
		"climb":
			_climb_step(dt)
		"gigs":
			_gigs(dt)
		"task":
			if _skip and t_step > 1.5 and str(cur["task"]) == "phone" and str(cur.get("mode", "offer")) == "offer" and not city.phone.rider.is_empty():
				city.phone._rider_take(true)
			elif _skip and t_step > 1.5 and str(cur["task"]) == "otp" and str(city.phone.rider.get("mode", "")) == "otp":
				for ch in str(cur.get("code", "")):
					city.phone._rider_key(ch)
		"snapshot":                                      # (then like a give: his to look at, then the pocket)
			if _snap_ready and _skip and t_step > 1.5:
				city.hands.put_back()
			if _snap_ready and t_step > 0.3 and city.hands.held.is_empty():
				_next()
		"give":                                          # read it, then put it in his pocket (E)
			if _skip and t_step > 1.5:
				city.hands.put_back()
			if t_step > 0.3 and city.hands.held.is_empty():
				_next()
		"ride":
			_ride(dt)
		"wait":
			_wait_step()
		"gate":
			_gate()
		"dvr":
			_dvr_step()
		"dial":                                          # he calls someone from his contacts
			if _skip and t_step > 1.5 and t_step < 9.0:
				t_step = 9.0
				_on_dial({"id": str(cur["who"])})
		"deal":
			_deal()
		"call":                                          # the phone rings until he answers
			if _skip and t_step > 1.5:
				city.phone.answer()
			if city.phone.ringing.is_empty():
				_next()
		"finale":                                        # (handed over once, from _next)
			pass
		"free":
			_tick_clock(dt)
			if _skip and t_step > 4.0 and (_chapters > 0 or not "--jailtest" in OS.get_cmdline_user_args()):
				print("STORY done: flags %s" % str(flags))
				print("STORY done: comfort %.1f stars, on time %s, wallet %d, clock %s day %d" % [stars, on_time,
					fines.sim.money if fines else 0, _clock12(), fines.sim.day if fines else 1])
				get_tree().quit()
	clock.text = _clock12()                          # (the clock only: no day number)
	_route_goal()


## What the story wants of him goes on his phone (a buzz, the Notes app), not on the screen; only the key for the
## thing in front of him ("E: talk") shows, small, under the middle of the view (GAME_DESIGN.md §8).
func _route_goal() -> void:
	var moved_on: bool = str(cur.get("do", "")) in ["talk", "choose"] and cur.has("goal")   # (not on screen, but the
	var lines: PackedStringArray = goal.text.split("\n") if goal.visible or moved_on else PackedStringArray()   #  corner and the phone have it)
	var keys: Array = []
	var rest: Array = []
	for l in lines:
		if l.strip_edges() == "":
			continue
		if _KEY_LINE.search(l):
			keys.append(l)
		else:
			rest.append(l)
	goal.modulate.a = 0.0
	prompt.text = "   ·   ".join(keys)
	prompt.visible = not keys.is_empty() and not city.hands.is_busy() and not city.phone.is_open
	var sc: Node = tasks.scene_chore if tasks else null  # (brushing, dressing in 3D: their own words on screen, not "E: ...")
	if sc and str(sc.get("stage")) not in ["", "done"]:
		prompt.visible = false
	if rest.is_empty() or city.phone == null:
		return
	if rest[0] != _goal_first:
		_goal_first = rest[0]
		city.phone.note("\n".join(rest))
	elif not city.phone.notes.is_empty():
		city.phone.notes[0]["text"] = "\n".join(rest)


## The score for this step (scripts/audio/music.gd, docs/MUSIC_PROMPTS.md). A step's own "music" sets it, and it
## stays till something else does; else by what the step is: driving, the city's piece; looking into it (evidence,
## the wall, recordings, a break-in), the investigation's; the police and the gang pressing him, the tension; the
## court and the prison their own; at home of a morning, the house's; at home later, the street alone. Talk and
## the rest leave what's playing.
const INVESTIGATE := ["evidence", "pin", "record", "dvr", "snapshot", "covert", "keypad", "spot", "table", "hide", "doorbell"]
const PRESSED := ["bail", "gate", "provoke", "fight", "retry"]
var _music_piece := "-"                             # (not "": the first step fades out the menu's theme, the user
#  2026-12-28: "remove music while playing road, give only scenario sounds")
## the score plays at these moments only, quietly (the user, 2026-12-15: it mustn't take the interest from the play);
## driving, looking into things and the pressure keep the street's and the room's own sound
## (the user, 2027-01-01: "while playing don't play music, only surrounding effects": none at all now; the menu
##  keeps its theme, faded out as the game starts)
const KEY_MOMENTS: Array[String] = []


func _score() -> void:
	var d := str(cur.get("do", ""))
	var piece := _music_piece
	if cur.has("music"):
		piece = str(cur["music"])
	elif d in ["drive", "ride"]:
		piece = "chase" if (cur.get("tail", {}) as Dictionary).has("chase") else "city_drive"   # (a tail he can shake)
	elif d in INVESTIGATE:
		piece = "investigation"
	elif d in PRESSED:
		piece = "tension"
	elif d == "court" or (d == "room" and str(cur.get("room", "")) == "court"):
		piece = "court"
	elif d == "room" and str(cur.get("room", "")) == "prison":
		piece = "jail"
	elif d == "finale":
		piece = "finale_hills"
	elif d == "home" and fines:
		piece = "home_morning" if fmod(fines.sim.minute / 60.0, 24.0) < 11.0 else ""
	if not piece in KEY_MOMENTS:                         # (the rest of the game: its own sound, no score over it)
		piece = ""
	if piece != _music_piece:
		_music_piece = piece
		Music.play(get_tree(), piece, 3.0)


func _keys() -> void:
	var enter := Input.is_key_pressed(KEY_ENTER) or Input.is_key_pressed(KEY_KP_ENTER)
	if str(cur.get("do", "")) == "talk" and Input.is_key_pressed(KEY_E):   # (E reads on too: it's the key he presses
		enter = true                                                       #  for everything else — the user, 2026-12-19)
	if enter and not _enter_down:
		match str(cur.get("do", "")):
			"card":
				_next()
			"talk", "comfort_verdict", "deliver_verdict":
				_advance_line()
			"scene", "room":
				if shot_t > 0.3:
					_next_shot()
	_enter_down = enter
	var tk := Input.is_key_pressed(KEY_T)
	if tk and not _t_down:
		lang = "en" if lang == "ta" else "ta"
		_sync_lang()
		_refresh()
	_t_down = tk


func _bike() -> bool:
	return "scooter" in str(car.vehicle) or "bike" in str(car.vehicle)


func _off_key() -> String:
	if _bike():
		return "F: get off" if lang == "en" else "F: இறங்குங்க"
	return "F: get out" if lang == "en" else "F: இறங்குங்க"


func _on_key() -> String:
	if _bike():
		return "F: back on the scooter" if lang == "en" else "F: ஸ்கூட்டர்ல ஏறுங்க"
	return "F: back in the car" if lang == "en" else "F: காருக்குள்ள ஏறுங்க"


func _sync_lang() -> void:
	if city and city.phone:
		city.phone.lang = lang
		city.hands.lang = lang


func _next() -> void:
	_sync_lang()
	_prev_do = str(cur.get("do", "")) if cur is Dictionary else ""
	if acting:                                           # (the talk is over: everyone back to what they were doing)
		acting.stop()
	if step < 0 and _chapters == 0 and not _chained:
		for a in OS.get_cmdline_user_args():          # (testing: --storyclock=HH:MM, the time it starts at)
			if a.begins_with("--storyclock=") and fines:
				var hm0: PackedStringArray = a.get_slice("=", 1).split(":")
				fines.sim.minute = float(hm0[0]) * 60.0 + float(hm0[1])
		for a in OS.get_cmdline_user_args():          # (testing: --storyflags=a,b as if those had happened;
			if a.begins_with("--storyflags="):        #  --storymoney=N in his wallet)
				for f in a.get_slice("=", 1).split(","):
					flags[f] = true
					if f == "frozen" and city.money:     # (the account, as the arrest leaves it)
						city.money.freeze(23400)
			elif a.begins_with("--storymoney=") and fines:
				fines.sim.money = int(a.get_slice("=", 1))
		if Engine.has_meta("story_continue") or "--storycontinue" in OS.get_cmdline_user_args():   # (the menu's Continue)
			Engine.remove_meta("story_continue")
			_story_load()
		for a in OS.get_cmdline_user_args():          # (testing: --storyfrom=N starts the chapter at step N)
			if a.begins_with("--storyfrom="):
				step = int(a.get_slice("=", 1)) - 1
		for i in range(0, mini(step + 1, data["steps"].size())):   # (begun past a step that tells the later ones
			if data["steps"][i].has("set_flag") and not data["steps"][i].has("when"):   #  something: a save from
				flags[str(data["steps"][i]["set_flag"])] = true                         #  before it had the flag)
	step += 1
	t_step = 0.0
	line_i = 0
	if step >= data["steps"].size():
		return
	for a in OS.get_cmdline_user_args():                # (testing: --storystop=N quits on reaching step N)
		if a.begins_with("--storystop="):                 # (N, or chapter:N: "slice.json:4", after the prologue)
			var sv := a.get_slice("=", 1)
			if (not sv.contains(":") and step >= int(sv)) or (sv.contains(":") and chapter_path.get_file() == sv.get_slice(":", 0) \
					and step >= int(sv.get_slice(":", 1))):
				get_tree().quit()
	_settle()
	cur = data["steps"][step]
	while (cur.has("when") and not flags.get(cur["when"], false)) or (cur.has("unless") and flags.get(cur["unless"], false)) \
			or (cur.has("unless_any") and (cur["unless_any"] as Array).any(func(f): return flags.get(f, false))) \
			or (cur.has("when_any") and not (cur["when_any"] as Array).any(func(f): return flags.get(f, false))) \
			or (cur.has("if_standing") and not standing.allows(cur["if_standing"])):
		step += 1
		if step >= data["steps"].size():
			return
		cur = data["steps"][step]
	for a in OS.get_cmdline_user_args():                 # (testing: --storyskipuntil=N skips to step N, then plays it as you
		if a.begins_with("--storyskipuntil=") and step >= int(a.get_slice("=", 1)) and _skip:   #  would)
			print("STORY step %d: played from here, not skipped" % step)
			_skip = false
	if _skip and fines:                                 # (testing: the run's trace, a line a step)
		print("STORY step %d %s day %d %02d:%02d %s" % [step, str(cur.get("do", "")), fines.sim.day, int(fines.sim.minute) / 60 % 24,
			int(fines.sim.minute) % 60, chapter_path.get_file()])
	if str(cur.get("do", "")) == "free" and not _back.is_empty():   # the detour's over: back where the story left off
		load_chapter(str(_back["path"]))
		step = int(_back["step"]) - 1
		print("STORY back from the detour at step %d (day %d)" % [step + 1, fines.sim.day])
		_back = {}
		_chapters -= 1
		_clear_cast()
		_next()
		return
	if _slept and _chapters == 0:
		_slept = false
		_story_save()
	elif _just_loaded:                                  # (continued here: the save already is this step)
		_just_loaded = false
	elif _chapters == 0 and _back.is_empty() and _checkpoint():   # a checkpoint mid-day: Continue resumes here
		_story_save(true)
	if cur.has("clock") and fines:
		var hm: PackedStringArray = str(cur["clock"]).split(":")
		var to := float(hm[0]) * 60.0 + float(hm[1])
		if not cur.get("clock_forward", false) or _since_dawn(to) > _since_dawn(fines.sim.minute):
			fines.sim.minute = to                        # ("clock_forward": only ever later, e.g. after a long shift)
	_score()
	if cur.has("day") and fines:                        # (the prologue's days, before the story's Day 1: never shown)
		fines.sim.day = int(cur["day"])
	var again := _door_again                             # (the step begun again at its door: its time already passed)
	_door_again = false
	if cur.has("add_days") and fines and not again:     # days that pass off screen (bail, a week in jail)
		fines.sim.day += int(cur["add_days"])
	var life = city.life if "life" in city else null
	if life and cur.has("life"):                        # where those days leave him (rested, fed, worn down)
		for k in cur["life"]:
			life.set(k, float(cur["life"][k]))
	if life and cur.has("life_add"):                    # what this moment does to him (the arrest: stress)
		for k in cur["life_add"]:
			life.set(k, clampf(float(life.get(k)) + float(cur["life_add"][k]), 0.0, 100.0))
	if life and (cur.has("clock") or cur.has("add_days")):   # a jump of the clock isn't hours awake
		life._clock = life._clock_now()
	if cur.has("weather") and city and city.weather:   # (the day's weather: clear unless a step says otherwise)
		city.weather.set_weather(str(cur["weather"]))
	if cur.has("set_flag"):                             # (a step that, when it plays, tells the later ones so)
		flags[str(cur["set_flag"])] = true
	if cur.has("add_minutes") and fines and not again:  # time that passes off screen (a ride on the scooter)
		fines.sim.minute += float(cur["add_minutes"])
	_jumped = false
	if str(cur.get("do", "")) != "meet":
		_cut_in = false
	if _sub:                                            # (a step's own lines go with it)
		_sub.visible = false
	if _status:
		_status.visible = false
	if _f2f and not str(cur["do"]) in ["talk", "choose", "give", "table"]:          # the talk is over: his own eyes again
		_f2f_off()
	if _climbing and not str(cur["do"]) in ["talk", "choose"]:     # out of the dark building, back to the street
		_end_climb()
	if room != null and not str(cur["do"]) in ["room", "task", "talk", "comfort_verdict", "deliver_verdict", "card", "home", "choose", "fight",
			"give", "take", "note", "message", "contact", "pin", "call", "table", "dvr", "deal", "money", "bail", "snapshot", "evidence", "record",
			"dealer", "finance_desk", "jigsaw", "keypad", "pattern", "lasers", "erp", "news"]:   # (the puzzles: in the room he's in)
		_unload_room()
		_cams_back()
	for k in cur.get("hide", []):                       # (someone gone in: sir into his car, through his gate)
		if cast.has(k):
			cast[k].visible = false
	var back := []                                      # (where his own was left, if he's going back to it here)
	if cur.has("vehicle"):                              # (the night delivery is on his scooter; taken: Bala's bike)
		var want := str(cur["vehicle"])
		if want == "karthik_scooter":                   # (his scooter: the new one if the old was traded in; Bala's
			want = my_scooter()                         #  bike once it's been taken)
			if city.money and city.money.seized:
				want = "bike"
		if car.vehicle != want:
			if not cur.has("start_at") and _parked_copy and is_instance_valid(_parked_copy):
				_parked_copy.queue_free()                # (his own again: the still copy goes)
				_parked_copy = null
				if Vector2(car.global_position.x - float(_copy_at[0]), car.global_position.z - float(_copy_at[1])).length() < 60.0:
					back = _copy_at
			if back.is_empty() and not cur.has("start_at") and car.vehicle == "luxury_suv":   # (a game loaded on the way:
				var rh: Dictionary = (data.get("places", {}) as Dictionary).get("raghavan_house", {})   # by the gate, not in
				if rh.has("suv") and rh.has("park"):                                                    # the SUV's place)
					if Vector2(car.global_position.x - float(rh["suv"][0]), car.global_position.z - float(rh["suv"][1])).length() < 40.0:
						back = rh["park"]
			if cur.has("start_at"):                      # (another vehicle waiting at a place of its own: sir's SUV in
				_park_copy()                             #  his porch; the scooter stays where he left it, the user
			var was_car: bool = car.get("two_wheeler") != true and city.walker == null
			var was_xf: Transform3D = car.global_transform
			car.configure(want, _owned_paint(want))      #  2026-12-20: "my scooter changed to car")
			_sir_suv()                                   # (the porch's still copy gone before the real one comes down)
			if cur.has("start_at"):
				_start_at(cur["start_at"])
			elif not back.is_empty():                    # (onto it where he left it, not where the SUV stands)
				_start_at(back)
			_let_down()
			_sir_suv()
			if was_car and not back.is_empty() and car.get("two_wheeler") == true and city.has_method("leave_on_foot") \
					and not "--oldwalkup" in OS.get_cmdline_user_args():   # (out of the car he parked, by its door, and
				var side := was_xf.basis.x.normalized()  #  walk over to the scooter, F on it: not straight onto it, the
				var foot := was_xf.origin + side * 1.5   #  user 2026-12-27 "after parking he came straight to the two
				var bk := Vector3(float(back[0]), foot.y, float(back[1]))   #  wheeler")
				if foot.distance_to(bk) > was_xf.origin.distance_to(bk):
					foot = was_xf.origin - side * 1.5
				if car.get("_rider") != null:
					car._rider.visible = false
				city.leave_on_foot(foot - Vector3.UP * 0.3, bk)
				print("STORY out of the car at %s, the %s waits at %s" % [str(foot.snapped(Vector3.ONE * 0.1)), want, str(bk.snapped(Vector3.ONE * 0.1))])
			if not cur.get("delivery", false) and str(cur["do"]) != "learn":   # (onto the scooter: a delivery shift, or not?)
				city.ask_shift()
	if not _house_park.is_empty() and str(cur["do"]) in ["drive", "gigs", "breakdown"]:
		if city.walker and car.get("two_wheeler") == true and not cur.has("start_at"):
			_park_vehicle(_forecourt(_house_park))
			if "--houseride" in OS.get_cmdline_user_args():
				_house_ride()
		_house_park = []
	for pk in ["park_in", "park_out"]:                  # (his two-wheeler wheeled into the workshop, off the road, while
		if cur.has(pk):                                  #  they talk; out to the kerb for him after: the user 2026-12-21)
			_park_vehicle(cur[pk])
	if cur.has("car_facing"):                            # (him in it, the car turned round where it stands: up out of the
		_park_vehicle(cur["car_facing"], false)          #  hotel's basement, its nose to the road, the user 2026-12-27)
		if "--basementcars" in OS.get_cmdline_user_args():
			for w in [1.0, 4.0, 8.0]:
				get_tree().create_timer(w).timeout.connect(func(): print("BASEMENT car at %s forward %s after %.0f s" % [str(car.global_position.snapped(Vector3.ONE * 0.1)), str(car.forward().snapped(Vector3.ONE * 0.01)), w]) if w < 8.0 else get_viewport().get_texture().get_image().save_jpg("res://../build/test_logs/basement_out.jpg", 0.85))
	if cur.get("delivery", false):                       # (an order on: the bag on his back)
		car.set_delivery_bag(true)
	if str(cur["do"]) == "home" and not _outfit.is_empty():   # (home: the rider jacket back on)
		_outfit = {}
		if city.walker and city.walker.model:
			city.walker.model.set_meta("dressed", false)
			_tint(city.walker.model, "top", Color(0, 0, 0, 0))
	if str(cur["do"]) in ["drive", "jump", "home", "ride"] and not _props.is_empty():
		for pr in _props:
			if is_instance_valid(pr):
				pr.queue_free()
		_props.clear()
	if cur.get("doorbell", false):                     # (at Ashwin's door: his doorbell camera is recording)
		_doorbell_capture()
	match str(cur["do"]):
		"fight":                                         # the godown: Suresh's men (fight.gd); won or lost, on
			_load_room(str(cur["room"]), str(cur.get("at", data["spawn"])))
			_walk_in(str(cur.get("start", "karthik")))
			for k in cast:                               # (whoever was with him is gone: Joseph out the back)
				(cast[k] as Node3D).visible = false
			_fight = Fight.new()
			_fight.name = "Fight"
			_fight.city = city
			_fight.story = self
			_fight.room = room
			add_child(_fight)
			_fight.finished.connect(_fight_done)
			_refresh()                                   # (the screen clear: no cover, no talk box)
			_fight.start(cur)
			return
		"hide":                                          # the night after: hidden in the fields till dawn (hide.gd)
			_hide = Hide.new()
			_hide.name = "Hide"
			_hide.city = city
			_hide.story = self
			add_child(_hide)
			_hide.finished.connect(_hide_done)
			_refresh()
			_hide.start(cur, place_pos(str(cur.get("at", data["spawn"]))))
			return
		"chapter":                                       # the prologue's end: on into the story's own first day
			var path := str(cur["path"])
			var into_day := int(cur.get("day", 1))
			_clear_cast()
			if load_chapter(path):
				_chained = true
				step = -1
				if fines:
					fines.sim.day = into_day
				print("STORY chapter %s (day %d)" % [path, into_day])
				_next()
			return
		"message":                                       # a text arrives (from, en/ta)
			city.phone.message(cur["from"], cur["text"], str(cur.get("time", "")))
			_next()
			return
		"contact":                                       # a number he's given
			city.phone.add_contact(cur["contact"])
			_next()
			return
		"pin":                                           # a place pinned on his phone's map
			city.phone.pin(str(cur["place"]), cur.get("label", data["places"].get(cur["place"], {})))
			_next()
			return
		"money":                                         # the account frozen ("freeze": bank, "wallet"), bills due ("bills")
			if cur.has("pay") and fines:                 # (paid on the spot: the mechanic; "receipt" on his phone)
				var due := int(cur["pay"])
				if str(cur.get("tab", "")) == "bala" and city.money:   # (what he hasn't got goes on Bala's tab)
					var now := clampi(fines.sim.money, 0, due)
					city.money.owes_bala += due - now
					print("STORY paid %d of %d, %d on Bala's tab (owed to him %d)" % [now, due, due - now, city.money.owes_bala])
					due = now
				fines.sim.money -= due
				if cur.has("receipt"):
					city.phone.message(cur.get("to", {"en": "Payment", "ta": "பணம்"}), cur["receipt"])
			if cur.has("earn") and city.money:           # (pay in: the month's salary)
				city.money.earn(int(cur["earn"]), cur.get("to", {"en": "Bank", "ta": "வங்கி"}))
				if cur.has("receipt"):
					city.phone.message(cur.get("to", {"en": "Bank", "ta": "வங்கி"}), cur["receipt"])
			if cur.has("vehicle_state") and city.get("garage") != null:   # (a repair: its condition, its engine)
				var vs: Dictionary = cur["vehicle_state"]
				var vv: Dictionary = city.garage.vehicle(str(vs["id"]))
				if vv.is_empty() and vs.has("kind"):       # (one the family had all along: appa's car, into the garage)
					vv = city.garage.add_vehicle(vs)
				if not vv.is_empty():
					for vk in vs:
						if vk != "id":
							vv[vk] = vs[vk]
					city.garage.save()
			if city.money:
				if cur.has("freeze"):
					city.money.freeze(int(cur["freeze"]), int(cur.get("wallet", -1)))
				for b in cur.get("bills", []):
					if str(b.get("id", "")) == "emi" and flags.get("trade_in", false):
						continue                        # (the old scooter's instalment: traded in, its loan's gone; the
					city.money.add_bill(b)                  #  new scooter's EMIs come from its own loan, garage.gd)
			_next()
			return
		"bail":                                          # bail begins: the evenings at the station (city/bail.gd)
			if city.bail and cur.get("end", false):      # (acquitted: no more evenings at the station, no border)
				city.bail.active = false
				city.bail._save()
				print("STORY bail ended")
			elif city.bail and cur.has("suspicion"):     # (something the inspector hears of: a bribe in a tout's book)
				city.bail.suspicion = clampf(city.bail.suspicion + float(cur["suspicion"]), 0.0, 100.0)
				city.bail._save()
				print("STORY suspicion now %.0f" % city.bail.suspicion)
			elif city.bail and cur.has("strike"):          # (a breach the inspector saw himself: a strike, its warning)
				city.bail._strike(cur["strike"])
			elif city.bail and cur.get("restore", false):  # (out of jail: bail granted again)
				city.bail.restore()
			elif city.bail:
				city.bail.start()
			_next()
			return
		"note":                                          # something to do, on his phone
			city.phone.note(cur["text"])
			_goal_first = ""
			_next()
			return
		"take":                                          # out of his pocket (handed over, taken from him)
			city.hands.take(str(cur["id"]))
			_next()
			return
		"give":                                          # into his hands, to read
			city.hands.give(cur["item"])
			if city.walker:
				city.walker.active = false
		"call":
			city.phone.call_from(cur["from"])
		"ride":
			_ride_start()
		"gate":
			_has_tea = false
			_in_task = false
			_cast(cur.get("cast", {}))
			if cast.has("seller") and not cast["seller"].has_node("Lamp"):   # the stall's bulb, warm in the dark
				var lamp := OmniLight3D.new()
				lamp.name = "Lamp"
				lamp.position = Vector3(0, 2.4, 0.4)
				lamp.light_color = Color(1.0, 0.72, 0.38)
				lamp.light_energy = 2.2
				lamp.omni_range = 7.0
				cast["seller"].add_child(lamp)
			if _ring:
				_ring.visible = false
		"dvr":
			_photo_hook()
			_dvr_open()
		"news":                                          # the radio, the TV, the paper (news.gd)
			_news_open()
		"doorbell":
			_photo_hook()
			_doorbell_open()
		"snapshot":
			_snap_ready = false
			_snapshot()
		"court":
			if city.walker:
				city.walker.active = false
			_in_task = true
			var ev: Dictionary = evidence.duplicate()
			ev["E04"] = {"title": {"en": "The rider app (E04)", "ta": "ரைடர் ஆப் (E04)"}, "body": {"en": "Pickup at the hotel 9:50 PM; Saravanampatti 10:20, with the OTP.", "ta": "ஹோட்டல்ல பிக்கப் இரவு 9:50; சரவணம்பட்டி 10:20, OTP-யோட."}, "paid": false}
			if flags.get("dvr_photo", false):           # (the lobby camera: bought from Kathir, or on Sundaram's letter)
				ev["E07"] = {"title": {"en": "The lobby camera (E07)", "ta": "லாபி கேமரா (E07)"}, "body": {"en": "9:39 the cap man in; card #07 at the office door 9:40; out 9:58.", "ta": "9:39 தொப்பி ஆள் உள்ள; ஆஃபீஸ் கதவுல கார்டு #07 9:40; 9:58 வெளியே."}, "paid": flags.get("kathir_paid", false) and not flags.get("kathir_walked", false)}
			if _skip and "--courtall" in OS.get_cmdline_user_args():   # (testing from here: everything he could have found)
				for c in cur["claims"]:
					for tg in c["answers"]:
						if not ev.has(tg):
							ev[tg] = {"title": {"en": tg}, "body": {"en": ""}, "paid": false}
			_court_had = ev.keys()                       # (what he brought: the conviction card names what he didn't)
			_court_claims = cur["claims"]
			court.places = data["places"]
			court.map_segs = map.all_segs
			court.wall_broken = wall.broken() if wall else {}   # (broken on his wall: a hint in court, no more)
			court.start(cur, ev, lang, _skip)
			court.set("_patience", 2 if standing.suspicion() >= 70.0 else 3)   # (a judge who has heard the police's view of him)
			if _skip:                                    # (testing: the court, mid-case and the night on the map)
				for t in [2.0, 9.5, 12.0]:
					get_tree().create_timer(t).timeout.connect(_shot)
		"dial":
			if not city.phone.dialled.is_connected(_on_dial):
				city.phone.dialled.connect(_on_dial)
		"deal":
			_photo_hook()
			_deal_start()
		"record":                                        # (testing only: the recorder a player would start himself)
			if _skip:
				city.phone.recording = not bool(cur.get("on", true))
				city.phone._toggle_rec()
			_next()
			return
		"evidence":                                      # what was recorded becomes evidence, if it was
			_evidence()
			_next()
			return
		"table":                                         # across the table from him: answer by what you do
			if city.walker:
				_face_to_face()
			box.anchor_top = 0.0                           # (his words above on the left, clear of his face;
			box.anchor_bottom = 0.0                        #  the table below)
			box.anchor_left = 0.0
			box.anchor_right = 0.0
			box.offset_top = 24.0
			box.offset_bottom = 150.0
			box.offset_left = 24.0
			box.offset_right = 520.0
			var pick := 0
			for a in OS.get_cmdline_user_args():
				if a.begins_with("--storychoose="):
					pick = int(a.get_slice("=", 1))
			table.lang = lang
			table.life = city.life
			table.start(cur, lang, _skip, pick)
		"retry":                                         # convicted: never a game over: back to the last morning saved
			print("STORY convicted: back to the morning saved (day %d)" % fines.sim.day)
			Engine.set_meta("story_continue", true)
			Engine.set_meta("story_retry", true)        # (the morning's save, not the last checkpoint: the court's door)
			get_tree().reload_current_scene.call_deferred()
			return
		"finale":                                        # Part 1 done: the ride up the ghat, in the mountain world
			flags["part1_done"] = true
			_story_save()
			print("STORY finale: to the ghat (%s)" % _clock12())
			var ride := "karthik_scooter"                     # (what he chose at dawn: the gifted SUV, appa's car, his scooter)
			if flags.get("ride_suv", false):
				ride = "luxury_suv"
			elif flags.get("ride_appa", false):
				ride = APPA_CAR
			Engine.set_meta("finale", {"lang": lang, "minute": 6.0 * 60.0 + 5.0, "vehicle": ride})   # (the climb is at dawn)
			get_tree().change_scene_to_file.call_deferred("res://scenes/drive.tscn")
		"breakdown":                                     # the old scooter dying in traffic (the prologue's first morning)
			var bp := place_pos(str(cur["toward"]))
			map.pin = Vector2(bp.x, bp.z)
			_bd = {"m": 0.0, "phase": 0, "t": 0.0, "torque": float(car.torque_mul)}
		"find_map":                                      # a place found on his phone's Map (a mechanic near)
			city.phone.pin(str(cur["place"]), cur.get("label", data["places"].get(cur["place"], {})))
			_bd["seen_t"] = 0.0
		"drive":
			_tail_end()
			if cur.has("limp"):                          # (the old scooter, patched or dying: what its engine gives)
				_engine(float(cur["limp"]))
			if cur.has("tail"):
				_tail_start(cur["tail"])
			var p := stop_pos(cur["to"])
			map.pin = Vector2(p.x, p.z)
			# (testing: a skipped drive takes its road time at 30 km/h, on the clock it would run at)
			_skip_minutes = Vector2(car.global_position.x - p.x, car.global_position.z - p.z).length() * 1.3 / 500.0 \
				* (1.0 if cur.get("realtime", false) else DRIVE_CLOCK)
			_beam.visible = true
			(_beam.material_override as StandardMaterial3D).albedo_color.a = 0.28
			if cur.get("comfort", false):
				_pen = 0.0
				_prev_v = car.linear_velocity
				_challans0 = fines.challans.size() if fines else 0
				_ride_i = -1
				_ride_t = 0.0
		"comfort_verdict":
			var k := "5" if stars >= 4.5 else ("3" if stars >= 2.5 else "1")
			cur = {"do": "comfort_verdict", "lines": [cur["lines"][k]]}
		"task":
			var tk := str(cur["task"])
			if tk == "phone" and str(cur.get("mode", "offer")) == "offer":   # the order, on his phone's rider app
				if not city.phone.rider_answer.is_connected(_offer_answer):
					city.phone.rider_answer.connect(_offer_answer)
				city.phone.rider_offer(cur.get("app", {}), cur.get("order", []))
			elif tk == "otp":                              # the customer's code, on the app's keypad
				if not city.phone.otp_done.is_connected(_otp_typed):
					city.phone.otp_done.connect(_otp_typed)
				city.phone.rider_otp(cur.get("app", {}), cur.get("order", []), str(cur.get("code", "")))
			else:
				if city.walker and city.walker.active:     # (a slip or a count on the desk: he stands still, the mouse is the pen's)
					city.walker.active = false
					_walker_paused = true
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				tasks.start(tk, cur, lang, _skip)
			_speak_tip.call_deferred(cur)
		"scene":
			_anchor()
			_set_props(cur.get("props", []))
			_cast(cur.get("cast", {}))
			if cur.has("walker_as") and city.walker and cast.has(str(cur["walker_as"])):   # (on foot: he's in the
				city.walker.visible = false              #  scene as a cast member, and back where that one ends up)
				city.walker.active = false
				_walker_in_scene = cast[str(cur["walker_as"])]
			if cur.get("hide_car", false):
				car.visible = false
			_cams_on()
			_refresh()
			shot_i = -1
			_next_shot()
			return
		"room":
			_load_room(str(cur["room"]), str(cur.get("at", data["spawn"])))
			_cast(cur.get("cast", {}))
			_cams_on()
			_refresh()
			shot_i = -1
			_next_shot()
			return
		"lapse":
			_anchor()
			_cams_on()
			_put_cam(_w3(cur.get("cam", [3.0, 2.2, -8.0])), _w3(cur.get("look", [-4.0, 4.0, 20.0])))
			var hm: PackedStringArray = str(cur["to"]).split(":")
			var to := float(hm[0]) * 60.0 + float(hm[1])
			_lapse = Vector2(fines.sim.minute, to if to > fines.sim.minute else to + 1440.0)
		"covert":
			_covert_start()
		"keypad":
			_kp = {"tries": 0, "open": false, "seen": {}}
		"jigsaw":
			_jg = {}
		"pattern":
			_pattern_start()
		"erp":
			_erp_start()
		"lasers":
			_lasers_start()
		"shop":
			if city.walker:
				city.walker.active = false
			shop.lang = lang
			shop.open(tr_(cur["shop"]), cur["rows"], fines.sim.money if fines else 0)
			_shot()
		"act":
			_anchor()
			_cast(cur.get("cast", {}))
			_act = {}
			var ways: Dictionary = cur["ways"]
			if ways.has("nilam"):                           # (his phone's land-records app, open for this)
				city.phone.enable_nilam(ways["nilam"]["want"])
				if not city.phone.nilam_done.is_connected(_act_nilam):
					city.phone.nilam_done.connect(_act_nilam)
			for wk in ways:                                  # ("call", "call_sundaram"...: each a contact he can ring)
				if str(wk).begins_with("call"):
					city.phone.add_contact(ways[wk]["contact"])
					if not city.phone.dialled.is_connected(_act_dial):
						city.phone.dialled.connect(_act_dial)
		"provoke":
			if _f2f:
				_f2f_off()
			_prov = {"i": 0, "t": 0.0, "anger": float(cur.get("anger0", 0.15)), "seen": false, "gap": 0.0, "taunt": 0}
		"spot":
			_anchor()
			_cast(cur.get("cast", {}))
			map.pin = null                                  # (no pin: he has to know him when he sees him)
			_spot = {"left": float(cur.get("secs", 150.0)), "tried": {}, "skip_i": 0, "t": 0.0}
		"ask":
			_anchor()
			_set_props(cur.get("props", []))                # (first: the people stand at their stalls in them)
			_cast(cur.get("cast", {}))
			map.pin = null                                  # (no pin: he finds them himself)
			_ask = {"n": {}, "t": 0.0, "skip_i": 0}
		"meet":
			_anchor()
			_cast(cur.get("cast", {}))
			_set_props(cur.get("props", []))
			var a: Node3D = cast.get(cur["who"])
			if a:
				map.pin = Vector2(a.global_position.x, a.global_position.z)
		"learn":                                         # the riding lesson: each thing done, not read (see _learn)
			if city.walker:                              # (out of the showroom: with the bike at the kerb, then off it
				_walk_out()                              #  beside it, so getting on is the first thing he does)
			_cams_back()
			car.speed = 0.0
			if city.has_method("toggle_on_foot"):
				city.toggle_on_foot()
			var pk: Array = data["places"].get(str(cur.get("park_at", "")), {}).get("park", [])
			if not pk.is_empty():                        # (the new one at the showroom's kerb, in its box on the street:
				_park_vehicle(pk)                        #  not wherever his old one was left, out on open ground, the
			_lesson = -1                                 #  user 2026-12-26)
			_learn_home = car.global_transform
			if cur.has("pillion"):                       # (the salesman by it, to ride behind him and show him round)
				_pillion_wait(str(cur["pillion"]))
			print("STORY learn: the %s at %s" % [str(car.vehicle), str(car.global_position.snapped(Vector3.ONE * 0.1))])
			_next_lesson()
		"dealer":                                        # the showroom: walk round the vehicles, look, choose
			if _door_start():                            # (come by road: off the vehicle, to its door, E: in)
				return
			_load_room(str(cur["room"]), str(cur.get("at", data["spawn"])))
			_cast(cur.get("cast", {}))
			_walk_in(str(cur.get("start", "door")))
			_place_display()
			if _ring:
				_ring.visible = false
		"finance_desk":                                  # the finance officer: down payments, tenure, the EMIs
			if city.walker:
				city.walker.active = false
			var items: Array = []
			for g in ["bike", "scooter"]:
				if picks.has(g):
					var it := {"model": picks[g], "trade_in": 0, "rider": "karthik"}
					if g == "scooter":
						if flags.get("trade_in", false):
							it["trade_in"] = int(cur.get("trade_in", 0))
						else:
							it["rider"] = "divya"
					items.append(it)
			dealer.lang = lang
			dealer.open_finance(items, cur["finance"], fines.sim.money if fines else 0)
			_shot()
		"home":
			if _door_start():                            # (come by road: off the vehicle, to its door, E: in)
				return
			_load_room(str(cur["room"]), str(cur.get("at", data["spawn"])))
			_cast(cur.get("cast", {}))
			if str(cur["room"]) == "home":               # (Amma or Divya left as a talk posed her, the step not
				for who in ["amma", "divya"]:            #  naming her: back to the house's chores, not stood still:
					var w: Node3D = cast.get(who)         #  the user, 2026-12-22, Divya idle through breakfast; one
					var ap: AnimationPlayer = w.get("anim") if w else null   #  sat down by the scene stays sat)
					if w and w.visible and not cur.get("cast", {}).has(who) and w.get_node_or_null("HomeLife") == null \
							and _mark(who) and not (ap and str(ap.current_animation).contains("Sit")):
						_cast({who: {"mark": who}})
			if str(cur["room"]) == "home" and cur.get("cast", {}).has("amma") and city.money:
				city.money.handover.call_deferred()     # (what the app paid into her account, into his hand)
			_visit = 0
			_in_task = false
			_knock_t = 0.0
			if cur.has("knock") and room:                 # (someone knocking: the door shut, them out on the step)
				var kdv = room.get_node_or_null("DoorView")
				if kdv:
					kdv.shut_now()
			if str(cur.get("start", "")) == "here" and city.walker:   # (on from where he stands: a talk in between)
				city.walker.activate()
				_ring.visible = true
			elif str(cur.get("start", "")) == "here":     # (nobody on foot yet: a test started here) in at the door
				_walk_in("door" if _mark("door") else str(cur["visits"][0]["to"]))
			else:
				_walk_in(str(cur.get("start", "karthik_room")))
		"talk":
			if cur.has("props"):                        # (on arrival: the place as it is, the shutter down)
				_anchor()
				_set_props(cur["props"])
			if cur.has("cast"):                         # (someone comes in: Sundaram at the door)
				_cast(cur["cast"])
			if city.walker and not cur.get("backdrop", false):
				_face_to_face()
		"climb":
			_load_room(str(cur["room"]), str(cur.get("at", data["spawn"])))
			_cast(cur.get("cast", {}))
			for k in cur.get("cast", {}):
				if cur["cast"][k].get("hidden", false):
					cast[k].visible = false                  # (there, in the dark, unseen)
			_climb = 0
			_climbing = true
			_walk_in(str(cur.get("start", "start")))
		"gigs":
			_gig = {}
			_gig_done = 0
			_gig_earned = 0
			_shift0 = _shift_now()                        # (for the shift's account at the end: km, fuel, time)
			_shift_fuel_in = 0.0
			if city.get("bunks") and not city.bunks.filled.is_connected(_shift_filled):
				city.bunks.filled.connect(_shift_filled)
			_gig_offer()
		"eat_out":
			_in_task = false
			var best := Vector3.INF
			for k in cur["eateries"]:
				var q := place_pos(str(k))
				if best == Vector3.INF or q.distance_to(car.global_position) < best.distance_to(car.global_position):
					best = q
			map.pin = Vector2(best.x, best.z)
			_beam.visible = true
			_beam.global_position = Vector3(best.x, car.global_position.y + 30.0, best.z)
		"deliver_verdict":
			var k := "ontime" if on_time else "late"
			var pay := int(cur["pay"][k])
			var tip := 0                                 # (there well before the deadline: the customer's tip, the user
			var fast = cur["pay"].get("fast", {})        #  2026-12-28 "give extra tips for fast delivery")
			if on_time and fast is Dictionary and _arrive_min >= 0.0 and _arrive_min <= _hhmm(str(fast.get("by", "00:00"))):
				tip = int(fast.get("tip", 0))
			pay += tip
			if fines:
				fines.sim.money += pay
			print("STORY delivered: paid %d (tip %d)" % [pay, tip])
			city.phone.message(cur.get("app", {"en": "QuickBite Rider", "ta": "குவிக்பைட் ரைடர்"}),
				{"en": "Order delivered%s. ₹%d credited to your wallet%s." % ["" if on_time else " (late)", pay, (", with a ₹%d tip for the fast delivery" % tip) if tip else ""],
				"ta": "ஆர்டர் டெலிவரி ஆச்சு%s. ₹%d வாலட்ல வந்துச்சு%s." % ["" if on_time else " (தாமதம்)", pay, (", சீக்கிரம் வந்ததுக்கு ₹%d டிப்போட" % tip) if tip else ""]})
			cur = {"do": "deliver_verdict", "lines": cur["lines"][k]}
	_refresh()
	_shot()


# ---- scenes ----
## The scene frame is the car where it stands: people and cameras are placed in metres to its right (x), up (y) and
## ahead (z). The car keeps left, so the footpath and the buildings are on its left (negative x).
func _anchor() -> void:
	_o = car.global_position
	_f = Vector3(car.forward().x, 0.0, car.forward().z).normalized()
	if cur.has("anchor"):                                # [x, z, fx, fz]: a fixed spot by the kerb, as if he'd pulled
		var an: Array = cur["anchor"]                    #  up there (the user, 2026-12-20: stopped mid-road, the
		var g: float = city.streamer.height_at(float(an[0]), float(an[1]))   #  mechanic's stall stood in the road)
		_o = Vector3(float(an[0]), g if not is_nan(g) else _o.y, float(an[1]))
		_f = Vector3(float(an[2]), 0.0, float(an[3])).normalized()
		if cur.has("floor_at"):                          # (under a roof: the ground's height taken where it's open,
			var fa: Array = cur["floor_at"]              #  the gate: the porch at sir's house, the user, 2027-01-01)
			var fg: float = city.streamer.height_at(float(fa[0]), float(fa[1]))
			if not is_nan(fg):
				_o.y = fg
	_r = _f.cross(Vector3.UP)


func _w2(v: Array) -> Vector3:
	return _o + _r * float(v[0]) + _f * float(v[1])


func _w3(v: Array) -> Vector3:
	var g: float = city.streamer.height_at(_o.x, _o.z)
	if cur.has("floor_at"):                              # (under a roof: the floor _anchor found, not the roof)
		g = _o.y
	var base := Vector3(_o.x, g if not is_nan(g) else _o.y, _o.z)
	return base + _r * float(v[0]) + Vector3.UP * float(v[1]) + _f * float(v[2])


## A world point [x, height above the ground, z].
func _wg(v: Array) -> Vector3:
	var g: float = city.streamer.height_at(float(v[0]), float(v[2]))
	return Vector3(float(v[0]), (g if not is_nan(g) else _o.y) + float(v[1]), float(v[2]))


func _cast(spec: Dictionary) -> void:
	for key in spec:
		var d: Dictionary = spec[key]
		if not cast.has(key):
			var a := Actor.new()
			add_child(a)
			var hair_hex: String = str(data["people"].get(key, {}).get("hair", ""))
			a.setup(str(d.get("model", data["people"].get(key, {}).get("model", "crowd_m2"))), key,
				Callable(city.streamer, "height_at"), Color.html(hair_hex) if hair_hex != "" else Color(0, 0, 0, 0))
			for part in ["top", "pants"]:                # (a uniform on a crowd model: the warder's khaki)
				var hex: String = str(data["people"].get(key, {}).get(part, ""))
				if hex != "":
					a.tint_cloth(part, Color.html(hex))
			cast[key] = a
			if d.get("cap", data["people"].get(key, {}).get("cap", false)):   # (Pandi's dark cotton cap, as in the lobby footage)
				dvr._cap(a)
		var act: Node3D = cast[key]
		act.visible = true
		for part in ["top", "pants"]:                    # (clothes for this scene: the jail's white shirt and pyjama;
			if d.has(part):                              #  his own clothes back the next time he's cast without them)
				act.tint_cloth(part, Color.html(str(d[part])))
				act.set_meta("worn_" + part, true)
			elif act.has_meta("worn_" + part):
				act.remove_meta("worn_" + part)
				var own: String = str(data["people"].get(key, {}).get(part, ""))
				act.untint_cloth(part)
				if own != "":
					act.tint_cloth(part, Color.html(own))
		if d.has("mark") and room != null and str(d["mark"]) == "door" and cur.has("knock") and _mark("door"):
			var dm := _mark("door")                      # knocking: outside the shut door, on the step, facing it
			var outw := room.global_basis.z
			var kdv = room.get_node_or_null("DoorView")
			var wz: float = float(kdv.wall_z) if kdv and kdv.leaf_pivot else 0.45
			var stand := dm.global_position + outw * (wz + 0.75)
			act.floor_y = dm.global_position.y
			act.place(stand, stand - outw)
			act.set_meta("knocking", dm.global_position)
		elif d.has("mark") and room != null:
			_to_mark(act, str(d["mark"]))
			if d.has("turn"):                            # (at the door, facing in: a visitor)
				act.rotation.y += float(d["turn"])
			if d.has("walk_to") and _mark(str(d["walk_to"])):   # (then on his feet to another mark, as Karthik goes:
				var wm := _mark(str(d["walk_to"]))       #  sir from the car to the lift in the hotel's basement)
				get_tree().create_timer(float(d.get("walk_after", 0.8))).timeout.connect(func():
					if is_instance_valid(act) and is_instance_valid(wm):
						act.walk_to(wm.global_position, 1.3))
		elif d.has("prop_at"):                           # (at a stall in a prop: [x, y] as Blender has it, facing "prop_look")
			var pa: Array = d["prop_at"]
			var pl: Array = d.get("prop_look", [pa[0], float(pa[1]) - 2.0])
			act.place(_prop_point(str(d["prop"]), [pa[0], pa[1], 0.0]), _prop_point(str(d["prop"]), [pl[0], pl[1], 0.0]))
		elif d.has("world"):                             # (at a place of its own: the hospital's gate, whatever road he stops on)
			act.place(Vector3(float(d["world"][0]), 0.0, float(d["world"][1])), Vector3(float(d["look_world"][0]), 0.0, float(d["look_world"][1])))
		elif d.has("pos"):
			if cur.has("floor_at"):                      # (on the floor under a roof, not on it: see _anchor)
				act.floor_y = _o.y
				act.set_meta("floored", true)
			elif act.has_meta("floored"):
				act.floor_y = NAN
				act.remove_meta("floored")
			act.place(_w2(d["pos"]), _w2(d.get("look", [0.0, 0.0])))
		var busy := act.get_node_or_null("HomeLife")
		if d.has("anim"):
			if busy:                                     # (the scene's own pose: her chores stop)
				busy.stop()
			act.play(str(d["anim"]))
			if d.has("mark") and room != null and act.has_method("pose_now"):
				act.pose_now()                           # (put on a mark at the cut: in the pose already, not blending into it)
		elif room != null and str(room.get_meta("room", "")) == "home" and key in ["amma", "divya"] and d.has("mark"):
			if busy:                                     # (at home with nothing set: busy with the house: home_life.gd)
				busy.stop()
			var hl := HomeLife.new()
			hl.name = "HomeLife"
			if hl.setup(act, self, str(key), str(d["mark"]), Time.get_ticks_msec() - int(room.get_meta("at", 0)) < 3000):
				act.add_child(hl)
			else:
				hl.free()


func _clear_cast() -> void:
	for a in cast.values():
		a.queue_free()
	cast.clear()


func _cams_on() -> void:
	if scene_cam == null:
		scene_cam = Camera3D.new()
		scene_cam.fov = 50.0
		scene_cam.far = 4000.0
		add_child(scene_cam)
	scene_cam.make_current()
	for b in bars:
		b.visible = true
	goal.visible = false
	backdrop.visible = false
	big.visible = false
	small.visible = false
	map.visible = false                                  # a cutscene: no minimap or speedometer
	hud.visible = false


func _cams_back() -> void:
	if face_light:
		face_light.visible = false
	for b in bars:
		b.visible = false
	box.visible = false
	map.visible = true
	hud.visible = true
	if city.walker:
		city.walker.camera.make_current()
	else:
		city.cam.make_current()


func _next_shot() -> void:
	shot_i += 1
	shot_t = 0.0
	var shots: Array = cur.get("shots", [])
	if shot_i >= shots.size():
		if cur.get("keep_room", false) and room != null:
			for b in bars:                               # stay in the room: the tasks and talk play on here
				b.visible = false
			box.visible = false
		else:
			_unload_room()
			_cams_back()
		if _walker_in_scene != null:
			if is_instance_valid(_walker_in_scene) and city.walker:
				var wa: Node3D = _walker_in_scene
				city.walker.global_position = wa.global_position + Vector3.UP * 0.1
				city.walker.rotation.y = wa.rotation.y       # (both face +Z)
				wa.visible = false
			if city.walker:
				city.walker.visible = true
				city.walker.active = true
			_walker_in_scene = null
		if not cur.get("keep_cast", false) and not cur.get("keep_room", false):
			_clear_cast()
		if not cur.get("car_stays_hidden", false):
			car.visible = true
		_next()
		return
	var sh: Dictionary = shots[shot_i]
	if sh.has("clock_note") and fines:                   # time moves on within the scene
		var hm: PackedStringArray = str(sh["clock_note"]).split(":")
		fines.sim.minute = float(hm[0]) * 60.0 + float(hm[1])
	for key in sh.get("do", {}):
		var a: Node3D = cast.get(key)
		if a == null:
			continue
		var act: Dictionary = sh["do"][key]
		if act.has("after"):                             # (a moment into the shot: the slap lands, then he reels)
			var later := act.duplicate()
			later.erase("after")
			get_tree().create_timer(float(act["after"])).timeout.connect(_shot_act.bind(a, later))
			continue
		_shot_act(a, act)
	if sh.has("line") and not sh.get("fixed_cam", false) and _auto_frame(str(sh["line"]["who"]), str(sh.get("face_to", sh["line"].get("to", "")))):
		pass                                             # dialogue: framed on whoever is speaking (rooms too)
	elif sh.get("cam") is String and room != null:
		_room_cam(str(sh["cam"]))                        # a planned shot of the room (wide, the photos...)
		if sh.has("line") and not _sees(str(sh["line"]["who"])):   # (but whoever speaks must be in it: the jail's wide shot
			_auto_frame(str(sh["line"]["who"]), str(sh["line"].get("to", "")))   #  looked at a wall while he lay in the
			#  barrack behind it; the visit's shot was straight behind him, his back filling it)
	elif sh.has("cam_world"):                            # (a place's own shot, wherever he parked: the fair from its gate)
		_put_cam(_wg(sh["cam_world"]), _wg(sh["look_world"]))
	elif sh.has("cam"):
		_put_cam(_w3(sh["cam"]), _w3(sh.get("look", [0.0, 1.5, 0.0])))
	_shot_rest(sh)


var _walker_in_scene: Node3D = null


## One cast member's part in a shot: walk, a pose, a turn, a sound ("sfx": a fight's sound at their head).
func _shot_act(a: Node3D, act: Dictionary) -> void:
	if not is_instance_valid(a):
		return
	if act.has("sfx"):
		var p := AudioStreamPlayer3D.new()
		p.stream = CombatFx.sound(str(act["sfx"]))
		p.unit_size = 6.0
		add_child(p)
		p.global_position = a.global_position + Vector3.UP * 1.5
		p.play()
		p.finished.connect(p.queue_free)
	if act.has("walk"):
		a.walk_to(_w2(act["walk"]), float(act.get("speed", 1.4)), str(act.get("then", "Idle")))
	if act.has("walk_mark") and room != null:
		var m := _mark(str(act["walk_mark"]))
		if m:
			a.walk_to(m.global_position, float(act.get("speed", 1.2)), str(act.get("then", "Idle")))
	if act.has("mark") and room != null:
		_to_mark(a, str(act["mark"]))
	if act.has("anim"):
		a.play(str(act["anim"]))
		if _skip and a.get("anim"):                      # (testing: which clip it is, the crowd's gestures included)
			print("STORY shot: %s plays %s" % [a.name, str(a.anim.current_animation)])
	if act.has("look"):
		a.face(_w2(act["look"]))
	if act.has("pos"):
		a.place(_w2(act["pos"]), _w2(act.get("look", [0.0, 0.0])))
	if act.get("hide", false):
		a.visible = false
	if act.get("show", false):
		a.visible = true


func _shot_rest(sh: Dictionary) -> void:
	if sh.get("look_tail", false) and _tail:              # (his mirror: from his shoulder, on the car behind him)
		var tp: Vector3 = _tail.global_position
		var from: Vector3 = car.global_position + Vector3.UP * 1.5 + (Vector3(tp.x, car.global_position.y, tp.z) - car.global_position).normalized() * 0.6
		_put_cam(from, tp + Vector3.UP * 0.9)
	if sh.has("line"):
		line_i = shot_i
		_say(sh["line"])
		_dur = clampf(str(tr_(sh["line"])).length() / 13.0, 3.0, 9.0)
	else:
		box.visible = false
		_dur = 3.0
	_dur = float(sh.get("dur", _dur))
	_shot()


# ---- rooms ----
## The room's doorway is only a gap in its front wall, and the room hangs 200 m under the street: walked through,
## he fell under the city (the user, 2026-12-14). An invisible wall just outside the front closes it (a room is
## left by its Mark_door visit, never by walking out); the safety net in _process puts him back if he ever drops.
## At the door before the house is done with him: his thought says what's still to do (the user couldn't go out
## and didn't know why). Not when leaving is the thing to do (a visit "to": "door").
var _door_t := 0.0
var _door_came := -1
var _door_away := false


func _door_thought(dt: float) -> void:
	_door_t = maxf(0.0, _door_t - dt)
	if room == null or city == null or city.walker == null or _door_t > 0.0 or str(cur.get("do", "")) != "home" \
			or _in_task or _goal_first == "" or not city.walker.visible:   # (eating, a chore: not at the door)
		return
	if float(cur.get("knock", 0.0)) > 0.0:              # (someone at the door: opening it IS the thing to do)
		return
	for v in cur.get("visits", []):
		if str(v.get("to", "")) == "door":
			return
	var d := _mark("door")
	if d == null:
		return
	var dd := Vector2(city.walker.global_position.x - d.global_position.x, city.walker.global_position.z - d.global_position.z).length()
	if _door_came != step:                              # (just come in by the door: not "not yet" as he walks in, only when
		_door_came = step                               #  he goes back to it, the user 2026-12-27)
		_door_away = false
	if dd > 1.8:
		_door_away = true
	if dd > 1.0 or not _door_away:
		return
	var what := _goal_first
	_ensure_lines()
	_sub.text = ("(Not yet. First: %s.)" % what.to_lower()) if lang == "en" else ("(இன்னும் இல்ல. முதல்ல: %s.)" % what)
	_sub.visible = true
	_door_t = 4.0
	get_tree().create_timer(3.5).timeout.connect(func():
		if _sub and _door_t <= 0.6:
			_sub.visible = false)


func _door_wall(body: StaticBody3D) -> void:
	var box := AABB()
	var first := true
	for mi in room.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null or str(m.name).begins_with("Move_"):
			continue
		var bb := (room.global_transform.affine_inverse() * m.global_transform) * m.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	var door := _mark("door")
	if first or door == null:
		return
	var r := room
	await get_tree().physics_frame                       # (the room's walls in the physics world first)
	if room != r or not is_instance_valid(body):
		return
	# the front wall: straight out from the door mark (the room's +Z), above the doorway's top (2.2 m)
	var inv := room.global_transform.affine_inverse()
	var from := door.global_position + Vector3.UP * 2.6
	var to := room.global_transform * ((inv * from) + Vector3(0, 0, 3.0))
	var q := PhysicsRayQueryParameters3D.create(from, to)
	var hit := get_viewport().get_world_3d().direct_space_state.intersect_ray(q)
	var z := (inv * door.global_position).z + 0.45
	if not hit.is_empty():
		z = (inv * Vector3(hit["position"])).z
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(box.size.x + 2.0, box.size.y + 2.0, 0.3)
	cs.shape = bs
	cs.position = Vector3(box.get_center().x, box.get_center().y, z + 0.1)
	cs.name = "DoorWall"
	body.add_child(cs)


func _load_room(name: String, at_key: String) -> void:
	if room != null and room.get_meta("room", "") == name:
		return
	_unload_room()
	var path := ROOMS % name
	if not ResourceLoader.exists(path):
		push_warning("story: no room " + path)
		return
	room = (load(path) as PackedScene).instantiate() as Node3D
	room.set_meta("room", name)
	room.set_meta("at", Time.get_ticks_msec())
	add_child(room)
	var p: Vector3 = place_pos(at_key) if data["places"].has(at_key) else car.global_position
	var g: float = city.streamer.height_at(p.x, p.z)
	room.global_position = Vector3(p.x, (g if not is_nan(g) else car.global_position.y) - 200.0, p.z)
	var body := StaticBody3D.new()                       # walls and furniture are solid (cameras keep out of them)
	room.add_child(body)
	for mi in room.find_children("*", "MeshInstance3D", true, false):
		if str(mi.name).begins_with("Move_"):           # (a chair: a body of its own, below)
			continue
		var cs := CollisionShape3D.new()
		cs.shape = (mi as MeshInstance3D).mesh.create_trimesh_shape()
		cs.transform = room.global_transform.affine_inverse() * (mi as MeshInstance3D).global_transform
		body.add_child(cs)
	_movables(room)
	_door_wall(body)
	var lights := room.find_children("Light_*", "", true, false)
	for e in lights:                                     # the room's own lights (tools/story_rooms.py Light_ empties)
		var l := OmniLight3D.new()
		var kind := str(e.name).split("_")[1]
		l.omni_range = {"tube": 6.5, "window": 5.0, "lamp": 2.2}.get(kind, 6.0)
		l.light_energy = {"tube": 1.3, "window": 1.4, "lamp": 0.9}.get(kind, 1.2)
		l.light_color = {"tube": Color(0.96, 0.98, 1.0), "window": Color(1.0, 0.94, 0.82),
				"lamp": Color(1.0, 0.62, 0.28)}.get(kind, Color(1, 1, 1))
		if kind == "tube" and (str(e.name).ends_with("_0") or str(e.name).ends_with("_1")):
			l.shadow_enabled = true                      # soft shadows under the furniture and people
			l.light_size = 0.25
			l.shadow_blur = 1.5
		(e as Node3D).add_child(l)
	for e in room.find_children("Mark_car_*", "", true, false):   # cars parked in it (the hotel's basement: the city's
		var nm := str(e.name).trim_prefix("Mark_car_")             #  own models at Mark_car_<model>_<n>, solid)
		var glb := "res://assets/vehicles/%s.glb" % nm.substr(0, nm.rfind("_"))
		if not ResourceLoader.exists(glb):
			continue
		var cm := (load(glb) as PackedScene).instantiate() as Node3D
		(e as Node3D).add_child(cm)
		var ab := AABB()                                 # (each model as it was built: some lie along x; turned lengthwise
		for mi in cm.find_children("*", "MeshInstance3D", true, false):   #  into the bay, centred, its wheels on
			var b2: AABB = (cm.global_transform.affine_inverse() * (mi as MeshInstance3D).global_transform) * (mi as MeshInstance3D).get_aabb()
			ab = b2 if ab.size == Vector3.ZERO else ab.merge(b2)      #  the floor: the user, 2026-12-27)
		if ab.size.x > ab.size.z:
			cm.rotation.y = PI / 2.0
		var cc := cm.transform.basis * ab.get_center()
		cm.position = Vector3(-cc.x, -ab.position.y, -cc.z)
		if "--basementcars" in OS.get_cmdline_user_args():
			print("BASEMENT car %s size %s turned %s" % [nm, str(ab.size.snapped(Vector3.ONE * 0.01)), str(ab.size.x > ab.size.z)])
		var cb := StaticBody3D.new()
		var cbs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.9, 1.5, 4.7)
		cbs.shape = bs
		cbs.position = Vector3(0, 0.75, 0)
		cb.add_child(cbs)
		(e as Node3D).add_child(cb)
	var box := AABB()                                    # a reflection probe the size of the room (polished floors, glass, steel)
	for mi in room.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).get_aabb()
		box = b if box.size == Vector3.ZERO else box.merge(b)
	var probe := ReflectionProbe.new()
	probe.size = box.size + Vector3.ONE                  # (its edge on the floor itself: half the tiles in, half out, in blocks)
	probe.position = box.get_center()
	probe.box_projection = true
	probe.interior = true
	probe.enable_shadows = false
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	room.add_child(probe)                                # (Godot leaves its reflection atlas behind at quit:
	                                                     #  "7 RIDs of type Texture were leaked", harmless)
	if lights.is_empty():
		for lp in [Vector3(-2.2, 2.85, 0.6), Vector3(2.2, 2.85, -0.6), Vector3(0.0, 2.85, -2.6)]:   # the tube lights' glow
			var l := OmniLight3D.new()
			l.omni_range = 9.0
			l.light_energy = 1.6
			l.light_color = Color(1.0, 0.97, 0.92)
			l.position = lp
			room.add_child(l)
	interact = Interact.attach(room, name, city, self)
	var dm := _mark("door")                              # the street through the doorway (door_view.gd), where the room
	if dm and not DoorView._glare(room, dm.global_position).is_empty():   #  has a doorway onto it (its daylight glare)
		var pp: Vector3 = place_pos(at_key) if data["places"].has(at_key) else room.global_position
		var look := room.global_basis.z
		var from := pp
		var bd: Dictionary = city.doors._a_door(pp, {}) if city.doors else {}   # (the building's own front door)
		if not bd.is_empty() and Vector2(bd["pos"].x - pp.x, bd["pos"].z - pp.z).length() < 45.0:
			from = bd["pos"]
			look = bd["out"]
		else:
			var kerb: Dictionary = city.hospital._kerb_near(pp) if city.hospital else {}
			if not kerb.is_empty():                      # (none: from the building's front, facing its road)
				look = Vector3(kerb["at"].x - pp.x, 0.0, kerb["at"].z - pp.z)
				if look.length() > 0.5:
					look = look.normalized()
					from = Vector3(kerb["at"].x, 0.0, kerb["at"].z) - look * 2.5
		DoorView.attach(city, room, dm.global_position, room.global_basis.z, from, look)
	city.indoors = true


## The fight is over: "win" or "lose" set (lost: they have the ledger), and on.
func _fight_done(won: bool) -> void:
	flags[str(cur.get("win", "fight_won"))] = won
	Sfx.play(self, "breath", null, -14.0)                      # (after it: his breath, heavy)
	flags[str(cur.get("lose", "fight_lost"))] = not won
	if not won:
		_taken(cur.get("takes", []))
	if _fight:
		_fight.queue_free()
	_fight = null
	_next()


## The night is over: "caught" set if they found him (and took the ledger if he had it).
func _hide_done(caught: bool) -> void:
	flags[str(cur.get("caught", "hide_caught"))] = caught
	if caught:
		_taken(cur.get("takes", []))
	if _hide:
		_hide.queue_free()
	_hide = null
	_next()


## The room's movable things (tools/story_rooms.py Move_<kind>_<n>: chairs): each a RigidBody3D with its own mass,
## a convex shape from its mesh, friction and damping, so walking into one pushes it (player.gd) and it settles
## where it stops; the room's floor and walls stop it. Sleeping until touched (no cost standing still).
const Profiles := preload("res://scripts/world/physics_profiles.gd")
var moved := {}                      # room → {body name: its place in the room (12 floats)}: moved things stay moved


func _movables(r: Node3D) -> void:
	var saved: Dictionary = moved.get(str(r.get_meta("room", "")), {})
	for mi in r.find_children("Move_*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var xf := m.global_transform
		var rb := RigidBody3D.new()
		rb.name = "Body_" + str(m.name)
		Profiles.apply(rb, str(m.name).get_slice("_", 1))   # (scripts/world/physics_profiles.gd: its kind's mass, friction, damping)
		var cs := CollisionShape3D.new()
		cs.shape = m.mesh.create_convex_shape(true, true)
		rb.add_child(cs)
		r.add_child(rb)
		rb.global_transform = xf
		m.get_parent().remove_child(m)
		rb.add_child(m)
		m.transform = Transform3D.IDENTITY
		rb.set_meta("home", r.global_transform.affine_inverse() * xf)
		if saved.has(str(rb.name)):                     # (where he left it, last time)
			var a: Array = saved[str(rb.name)]
			rb.global_transform = r.global_transform * Transform3D(Basis(Vector3(a[0], a[1], a[2]), Vector3(a[3], a[4], a[5]),
				Vector3(a[6], a[7], a[8])), Vector3(a[9], a[10], a[11]))
		rb.sleeping = true


## The room's movable things that aren't where they were built: their places kept (for the next visit, and the save).
func _remember_moved(r: Node3D) -> void:
	var key := str(r.get_meta("room", ""))
	var here := {}
	for rb in r.find_children("Body_Move_*", "RigidBody3D", true, false):
		var rel: Transform3D = r.global_transform.affine_inverse() * (rb as Node3D).global_transform
		var home: Transform3D = rb.get_meta("home", rel)
		if rel.origin.distance_to(home.origin) > 0.05 or rel.basis.y.angle_to(home.basis.y) > 0.08 or rel.basis.z.angle_to(home.basis.z) > 0.08:
			var b := rel.basis
			here[str(rb.name)] = [b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z, rel.origin.x, rel.origin.y, rel.origin.z]
	if here.is_empty():
		moved.erase(key)
	else:
		moved[key] = here


## Taken off him (the fight lost, found in the night): "takes" = [{"tag": evidence, "item": in his pocket,
## "memory": the wall's card}]: gone from his pocket, the wall and what he can put before the court.
func _taken(list: Array) -> void:
	for t in list:
		var tag := str(t.get("tag", ""))
		if tag != "" and evidence.has(tag):
			evidence.erase(tag)
			flags["ev_" + tag] = "lost"
			print("STORY evidence %s taken from him" % tag)
		if t.has("item"):
			city.hands.take(str(t["item"]))
		if t.has("memory") and wall.has_method("remove"):
			wall.remove(str(t["memory"]))


func _unload_room() -> void:
	if room == null:
		return
	_remember_moved(room)
	room.queue_free()
	room = null
	city.indoors = false
	_door_in = {}                                        # (out of it some other way: not by that door later)


func _mark(name: String) -> Node3D:
	return room.find_child("Mark_" + name, true, false) as Node3D if room else null


## Stand a person on a room mark, facing the way the mark faces (the empties' Blender +Y, Godot -Z).
func _to_mark(a: Node3D, name: String) -> void:
	var m := _mark(name)
	if m == null:
		push_warning("story: no mark " + name)
		return
	a.floor_y = m.global_position.y
	a.place(m.global_position, m.global_position - m.global_basis.z)


func _room_cam(name: String) -> void:
	var c := room.find_child("Cam_" + name, true, false) as Node3D
	var l := room.find_child("Look_" + name, true, false) as Node3D
	if c == null or l == null:
		push_warning("story: no room shot " + name)
		return
	scene_cam.global_position = c.global_position
	scene_cam.look_at(l.global_position, Vector3.UP)
	scene_cam.fov = 50.0                                 # (the room's lens: a close-up before had narrowed it, and the
	#                                                       "wide" shot came out as a wall filling the picture)


## Place the scene camera at `at` looking at `look`, but never behind a wall: if something solid stands between
## them (a compound wall, a building), the camera moves in front of it, like the on-foot camera's spring arm.
func _put_cam(at: Vector3, look: Vector3) -> void:
	var space: PhysicsDirectSpaceState3D = car.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(look, at)
	var ex: Array[RID] = []                              # (the car counts as solid: no shots through its roof)
	if city.walker:
		ex.append(city.walker.get_rid())
	q.exclude = ex
	var hit: Dictionary = space.intersect_ray(q)
	for k in 8:                                          # (people don't block a shot, only walls: the cast and the
		if hit.is_empty() or not _is_person(hit["collider"]):   #  mourners at sir's house stood between)
			break
		ex.append((hit["collider"] as CollisionObject3D).get_rid())
		q.exclude = ex
		hit = space.intersect_ray(q)
	if not hit.is_empty():
		at = hit["position"] + (look - at).normalized() * 0.35
	scene_cam.global_position = at
	if at.distance_to(look) > 0.05:
		scene_cam.look_at(look, Vector3.UP)


func _is_person(o: Object) -> bool:
	var n := o as Node
	while n != null:
		if n is Actor:
			return true
		n = n.get_parent()
	return false


## Dialogue framing: over the listener's shoulder onto the speaker's face, from the road side; if the speaker isn't
## standing in the scene (Karthik talking from the car), onto the person he's talking to. False if nobody's there.
func _auto_frame(who: String, to := "") -> bool:
	var sp: Node3D = cast.get(who)
	if sp != null and not sp.visible:
		sp = null
	var others: Array = []
	for k in cast:
		if k != who and cast[k].visible:
			others.append(cast[k])
	if sp == null:
		if others.is_empty():
			return false
		sp = others[0]                                   # the speaker is off screen: show who listens
		others = []
	var li: Node3D = null
	for o in others:
		if li == null or o.global_position.distance_to(sp.global_position) < li.global_position.distance_to(sp.global_position):
			li = o
	if to != "" and cast.has(to) and (cast[to] as Node3D).visible:   # a line said to someone in particular
		li = cast[to]
	var head := _head_of(sp)                             # (his head bone: seated, standing, tall or short)
	if li != null:
		sp.face(li.global_position, true)                # people talk to each other, not to the camera (at the cut)
		if not li.get("seated") and li != city.walker:
			li.face(sp.global_position)                  # and the one listening turns to whoever speaks, as you watch
	# candidate shots, best first; the first with a clear view of the speaker's face wins
	var cands: Array = []
	if li != null and li.global_position.distance_to(sp.global_position) < 6.0:
		var d := Vector3(sp.global_position.x - li.global_position.x, 0.0, sp.global_position.z - li.global_position.z).normalized()
		var side := d.cross(Vector3.UP)
		if side.dot(_r) < 0.0:                           # on the road side, where it's open
			side = -side
		cands.append(li.global_position - d * 0.9 + side * 0.55 + Vector3.UP * 1.62)      # over the listener's shoulder
		var mid := (sp.global_position + li.global_position) * 0.5
		cands.append(mid + side * 3.4 + Vector3.UP * 1.55)                              # a two-shot from the side
	var toward := _r
	if li != null:
		toward = Vector3(li.global_position.x - sp.global_position.x, 0.0, li.global_position.z - sp.global_position.z).normalized().lerp(_r, 0.5).normalized()
	cands.append(sp.global_position + toward * 2.6 + Vector3.UP * 1.55)                  # the speaker alone
	cands.append(sp.global_position + _r * 3.0 + _f * 0.8 + Vector3.UP * 1.6)
	var at: Vector3 = cands[-1]
	var pick := -1
	for i in cands.size():
		if _clear(cands[i], head) and not _blocked_by_cast(cands[i], head, sp):   # (and no one else's back in the way)
			at = cands[i]
			pick = i
			break
	if pick < 0:                                         # nothing clear (a small room): pull the best shot in, in front of the wall
		for i in cands.size():
			var c := _pull_in(head, cands[i])
			if c != Vector3.INF:
				at = c
				pick = 10 + i
				break
	if _skip:
		var fw: Vector3 = sp.global_basis.z                 # the model's front (+Z)
		print("FRAME %s: speaker %s at %s facing %s, listener %s, camera #%d of %d at %s, faces camera: %.2f" % [who,
			sp.who, str(sp.global_position.snapped(Vector3.ONE * 0.1)), str(fw.snapped(Vector3.ONE * 0.01)),
			li.who if li else "-", pick, cands.size(), str(at.snapped(Vector3.ONE * 0.1)),
			fw.dot((at - sp.global_position).normalized())])
	scene_cam.global_position = at
	_aim_at(head)
	_key_light(sp, at)
	var shot_now := [step, shot_i]
	get_tree().create_timer(0.45).timeout.connect(func() -> void:   # (once the clip has blended in: sat down, stood up)
		if is_instance_valid(sp) and [step, shot_i] == shot_now and scene_cam.global_position.is_equal_approx(at):
			_aim_at(_head_of(sp)))
	return true


func _aim_at(head: Vector3) -> void:
	var at := scene_cam.global_position
	scene_cam.look_at(head - Vector3.UP * 0.12, Vector3.UP)
	scene_cam.fov = clampf(rad_to_deg(2.0 * atan(0.42 / maxf(at.distance_to(head), 0.5))), 12.0, 50.0)   # head and shoulders fill it


## A soft key light from beside the camera onto the speaker's face (the way films light close-ups).
func _key_light(sp: Node3D, cam_at: Vector3) -> void:
	if face_light == null:
		face_light = SpotLight3D.new()
		face_light.spot_range = 6.0
		face_light.spot_angle = 22.0
		face_light.light_energy = 2.2
		face_light.light_color = Color(1.0, 0.94, 0.86)
		face_light.shadow_enabled = false
		add_child(face_light)
	var head := sp.global_position + Vector3.UP * 1.5
	var side := (head - cam_at).cross(Vector3.UP).normalized()
	face_light.global_position = cam_at + side * 0.8 + Vector3.UP * 0.4
	face_light.look_at(head, Vector3.UP)
	face_light.visible = true


## The camera spot on the line from the head out to `cand`, just in front of whatever stands in the way; INF if
## that leaves it closer than a metre (no room for a shot that way).
func _pull_in(head: Vector3, cand: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(head, cand)
	var hit: Dictionary = car.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return cand
	var d := (cand - head).normalized()
	var at: Vector3 = (hit["position"] as Vector3) - d * 0.3
	return at if at.distance_to(head) >= 1.0 else Vector3.INF


## Another person of the scene standing in the way between the camera and the speaker's face (people aren't solid to
## _clear's ray): their chest or head within ~0.24 m of the line, and nearer the camera than the speaker.
func _blocked_by_cast(from: Vector3, head: Vector3, sp: Node3D) -> bool:
	var dir := head - from
	var dist := dir.length()
	if dist < 0.1:
		return false
	dir /= dist
	for k in cast:
		var o: Node3D = cast[k]
		if o == sp or not is_instance_valid(o) or not o.visible:
			continue
		for hgt in [1.25, 1.55]:                          # (the chest and the head)
			var p: Vector3 = o.global_position + Vector3.UP * float(hgt)
			var t: float = (p - from).dot(dir)
			if t > 0.15 and t < dist - 0.3 and (p - (from + dir * t)).length() < 0.24:   # (an over-the-shoulder shot keeps the
				#  listener ~0.3 m off the line, a shoulder in the frame; straight behind them is 0)
				return true
	return false


## Does the scene camera, as it stands, show this person's face: in the picture (above the lines' box), not behind a
## wall, nobody in the way? (Someone not in the scene, or a voice: yes, nothing to show.)
func _sees(who: String) -> bool:
	var sp: Node3D = cast.get(who)
	if sp == null or not is_instance_valid(sp) or not sp.visible:
		return true
	var head := _head_of(sp)
	if not scene_cam.is_position_in_frustum(head):
		return false
	var vs := get_viewport().get_visible_rect().size
	var sc := scene_cam.unproject_position(head)
	if sc.x < vs.x * 0.06 or sc.x > vs.x * 0.94 or sc.y < vs.y * 0.06 or sc.y > vs.y * 0.74:
		return false
	var to_cam := scene_cam.global_position - head
	var fw: Vector3 = sp.global_basis.z                  # (the model's front)
	if to_cam.length() < 6.0 and Vector2(fw.x, fw.z).normalized().dot(Vector2(to_cam.x, to_cam.z).normalized()) < -0.3:
		return false                                     # (near, and his back to us: the visit's shot was over his head)
	var near := scene_cam.global_position.distance_to(head) < 4.5   # (far off, a wide shot of a full room: someone
	return _clear(scene_cam.global_position, head) and not (near and _blocked_by_cast(scene_cam.global_position, head, sp))
	#  half across another in the gallery is still there, as a wide shot shows a crowd)


func _clear(from: Vector3, to: Vector3) -> bool:
	var space: PhysicsDirectSpaceState3D = car.get_world_3d().direct_space_state
	var a := from
	for i in 4:                                          # (through up to three thin things: a mesh, bars, a grille)
		var hh := space.intersect_ray(PhysicsRayQueryParameters3D.create(a, to))
		if hh.is_empty():
			return true
		var hp: Vector3 = hh["position"]
		var back := space.intersect_ray(PhysicsRayQueryParameters3D.create(to, hp - (to - a).normalized() * 0.01))
		var far_side: Vector3 = back["position"] if not back.is_empty() else to
		if far_side.distance_to(hp) > 0.06:              # (a wall, a bench's back, a rail: solid; the visitors' wire mesh
			return false                                 #  and the bars, a few mm to 3 cm, seen aslant: seen through, as at the window)
		a = far_side + (to - a).normalized() * 0.02
	return false


## Where a person's face is: their head bone (the cast differ in height, sit on a chair or a mat), else a guess. At the
## cut a new clip is only starting to blend in, so _auto_frame aims again once it has.
func _head_of(sp: Node3D) -> Vector3:
	var base := sp.global_position + Vector3.UP * (1.05 if sp.get("seated") else 1.45)
	var sks := sp.find_children("*", "Skeleton3D", true, false)
	if not sks.is_empty():
		var sk := sks[0] as Skeleton3D
		var hb := sk.find_bone("head")
		if hb >= 0:
			var hp: Vector3 = sk.global_transform * sk.get_bone_global_pose(hb).origin + Vector3.UP * 0.07
			var up := hp.y - sp.global_position.y
			if up > 0.45 and up < 1.9:                   # (a head, sitting or standing, not a bone gone astray)
				return Vector3(sp.global_position.x, hp.y, sp.global_position.z).lerp(hp, 0.5)
	return base


func _scene(dt: float) -> void:
	shot_t += dt
	var sh: Dictionary = cur["shots"][shot_i] if shot_i < cur["shots"].size() else {}
	if sh.has("cam2"):                                   # a slow dolly from cam to cam2
		var k := smoothstep(0.0, 1.0, clampf(shot_t / _dur, 0.0, 1.0))
		_put_cam(_w3(sh["cam"]).lerp(_w3(sh["cam2"]), k),
			_w3(sh.get("look", [0.0, 1.5, 0.0])).lerp(_w3(sh.get("look2", sh.get("look", [0.0, 1.5, 0.0]))), k))
	if sh.has("follow"):                                 # keep a walking person in frame
		var a: Node3D = cast.get(sh["follow"])
		if a:
			scene_cam.look_at(a.global_position + Vector3.UP * 1.4, Vector3.UP)
	if shot_t > _dur * (0.25 if _skip else 1.0):
		_next_shot()


func _meet() -> void:
	var a: Node3D = cast.get(cur["who"])
	if a == null:
		_next()
		return
	if _cut_in or (_skip and t_step > 1.0):              # (testing: out of the car and up to them, as a player would;
		_cut_in = false                                  #  after a cut there (the phone call, the tow) the scene
		map.pin = null                                   #  starts with him off it and with them: the user, 2026-12-22)
		if city.walker == null and city.has_method("toggle_on_foot"):
			car.speed = 0.0
			city.toggle_on_foot()
			if city.walker == null:                      # (off it next frame: up to them then)
				_cut_in = true
				return
		if city.walker:
			city.walker.global_position = a.global_position + Vector3(a.global_basis.z.x, 0.0, a.global_basis.z.z).normalized() * 1.4 + Vector3.UP * 0.1
		_next()
		return
	var near: bool = city.walker != null and city.walker.global_position.distance_to(a.global_position) < 2.4
	if near:
		a.face(city.walker.global_position)
	var e := Input.is_key_pressed(KEY_E)
	if near and e and not _e_down:
		map.pin = null
		_e_down = e
		_next()
		return                                           # (the next step is cur now: its goal isn't ours to show)
	_e_down = e
	var hint := ""
	if city.walker == null:
		hint = _off_key()
	elif near:
		hint = "E: talk" if lang == "en" else "E: பேசுங்க"
	goal.text = tr_(cur["goal"]) + ("\n" + hint if hint != "" else "")


## "covert": someone tells him something he mustn't be seen hearing (Joseph at the tractor). It plays on foot, in his
## own view: the lines come low, under the play, only while he stands within "hear" metres of them with his eyes
## off them (on the tractor, "spot"); every line that ends while his phone's recorder runs is on the recording.
## Looking at them for long frays their nerves (a meter in the goal): a word first ("warn"), then they walk away
## ("spooked", the "fail" flag). At the end "flag" is set if the recording has every line marked "key".
## Testing: --storystare looks at him the whole time (and so fails).
func _covert_start() -> void:
	_cv = {"i": 0, "t": 0.0, "sus": 0.0, "warned": false, "got": [], "gone": -1.0, "nudge": 0}
	_ensure_lines()
	_sub.text = ""
	_sub.visible = true
	_status.visible = true
	var a: Node3D = cast.get(cur["who"])
	if a:
		a.face(_cv_spot())
	if _skip and city.walker:                            # (testing: at the tractor, the recorder on, eyes on it)
		var sp := _cv_spot()
		var aw: Vector3 = a.global_position if a else sp
		var stand := sp + (Vector3(aw.x - sp.x, 0.0, aw.z - sp.z).normalized() * 1.2) if a else sp
		city.walker.global_position = stand + Vector3.UP * 0.1
		if not city.phone.recording:
			city.phone._toggle_rec()


## The two small lines of play: low, what is said or thought (_sub); at the top, the state of things (_status).
func _ensure_lines() -> void:
	if _sub == null:
		_sub = _label(22, Color(0.95, 0.95, 0.95))
		_sub.anchor_left = 0.5
		_sub.anchor_right = 0.5
		_sub.anchor_top = 1.0
		_sub.anchor_bottom = 1.0
		_sub.offset_left = -520
		_sub.offset_right = 520
		_sub.offset_top = -150
		_sub.offset_bottom = -60
		_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_sub.visible = false
		ui.add_child(_sub)
	if _status == null:
		_status = _label(18, Color(1, 1, 1, 0.92))
		_status.anchor_left = 0.5
		_status.anchor_right = 0.5
		_status.offset_left = -300
		_status.offset_right = 300
		_status.offset_top = 132                          # (under the walking keys' banner)
		_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_status.visible = false
		ui.add_child(_status)


func _cv_spot() -> Vector3:
	var g: float = city.streamer.height_at(float(cur["spot"][0]), float(cur["spot"][1]))
	return Vector3(float(cur["spot"][0]), (g if not is_nan(g) else _o.y) + 1.0, float(cur["spot"][1]))


func _covert(dt: float) -> void:
	var a: Node3D = cast.get(cur["who"])
	var w: Node3D = city.walker
	if a == null:
		_covert_end()
		return
	var lines: Array = cur["lines"]
	var name := tr_(data["people"].get(str(cur["who"]), {}))
	if _cv["gone"] >= 0.0:                               # walking off: a few seconds, then it's over
		_cv["gone"] += dt
		if _cv["gone"] > (1.5 if _skip else 4.0):
			_covert_end()
		return
	if w == null:
		goal.text = tr_(cur["goal"]) + "\n" + _off_key()
		return
	var eye: Vector3 = w.camera.global_position
	var fwd: Vector3 = -w.camera.global_basis.z
	var to_him := a.global_position + Vector3.UP * 1.4 - eye
	var d := Vector2(w.global_position.x - a.global_position.x, w.global_position.z - a.global_position.z).length()
	var looking := d < 9.0 and Vector2(fwd.x, fwd.z).normalized().dot(Vector2(to_him.x, to_him.z).normalized()) > 0.93
	if _skip:
		looking = "--storystare" in OS.get_cmdline_user_args()
	var near := d <= float(cur.get("hear", 3.2))
	if looking:
		_cv["sus"] = minf(1.0, _cv["sus"] + dt / (1.2 if _skip else 2.6))
	else:
		_cv["sus"] = maxf(0.0, _cv["sus"] - dt * 0.1)
	if _cv["sus"] >= 1.0:                                 # too many eyes: he goes
		_cv_say(name, tr_(cur["spooked"]))
		a.play("Walk")
		var away: Vector3 = a.global_position + (a.global_position - w.global_position).normalized() * 12.0
		a.walk_to(Vector3(away.x, a.global_position.y, away.z), 1.3)
		flags[str(cur.get("fail", "covert_failed"))] = true
		_cv["gone"] = 0.0
		_shot()
		return
	var rec_txt: String
	if city.phone.recording:
		rec_txt = "● REC" if lang == "en" else "● பதிவு"
	else:
		rec_txt = "Recorder off: P, then Recorder" if lang == "en" else "ரெக்கார்டர் ஆஃப்: P, அப்புறம் ரெக்கார்டர்"
	var nb := int(round(_cv["sus"] * 8.0))
	var nerves := ("His nerves " if lang == "en" else "அவர் பதட்டம் ") + "●".repeat(nb) + "○".repeat(8 - nb)
	var hint := ""
	if not near:
		hint = "(Closer, by the tractor. He won't raise his voice.)" if lang == "en" else "(டிராக்டர் பக்கத்துல போ. அவர் சத்தமா பேச மாட்டார்.)"
	elif looking:
		hint = "(Don't look at him. Look at the tractor.)" if lang == "en" else "(அவர பாக்காத. டிராக்டர பாரு.)"
	goal.text = tr_(cur["goal"])                       # (on his phone's Notes; the light and his nerves on the screen)
	_status.text = rec_txt + "      " + nerves
	_status.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4) if city.phone.recording else Color(1, 1, 1, 0.92))
	if hint != "" and int(_cv.get("shown", -1)) < 0:
		_sub.text = hint
	if looking and _cv["sus"] > 0.35 and not _cv["warned"]:   # a word first
		_cv["warned"] = true
		_cv_say(name, tr_(cur["warn"]))
		_cv["shown"] = -1
		a.play("Idle")
		_shot()
		return
	if not near or looking:                              # he waits: not a word while he's watched, or too far
		a.play("Idle")
		_cv["shown"] = -1                                # (the line again, when he goes on)
		return
	if _cv["i"] >= lines.size():
		_covert_end()
		return
	var ln: Dictionary = lines[_cv["i"]]
	if _cv.get("shown", -1) != _cv["i"]:
		_cv["shown"] = _cv["i"]
		_cv_say(name, tr_(ln))
		a.face(_cv_spot())
		a.play("Talk")
		_shot()
	_cv["t"] += dt
	if _cv["t"] >= clampf(str(tr_(ln)).length() / 13.0, 3.0, 9.0) * (0.25 if _skip else 1.0):
		if city.phone.recording:                          # the whole line, said while the recorder ran
			city.phone.heard(name, tr_(ln))
			_cv["got"].append(_cv["i"])
		_cv["i"] += 1
		_cv["t"] = 0.0


func _cv_say(name: String, text: String) -> void:
	_sub.text = name + ":  " + text
	_sub.visible = true


func _covert_end() -> void:
	var lines: Array = cur["lines"]
	var ok: bool = float(_cv.get("gone", -1.0)) < 0.0
	for k in lines.size():
		if lines[k].get("key", false) and not _cv.get("got", []).has(k):
			ok = false
	if ok:
		flags[str(cur["flag"])] = true
	print("STORY covert %s: %d of %d lines on the recording%s" % [str(cur["who"]), _cv.get("got", []).size(), lines.size(), " (taped)" if ok else ""])
	if city.phone.recording:                             # (the recording kept: what he caught)
		city.phone._toggle_rec()
	if _sub:
		_sub.visible = false
	if _status:
		_status.visible = false
	var a: Node3D = cast.get(cur["who"])
	if a and _cv.get("gone", -1.0) < 0.0:
		a.play("Idle")
	_cv = {}
	_next()


## "keypad": a thing locked with a PIN at the place (a prop's "device", [x, y, z] in that prop as Blender has it), and
## "clues" about it there (each "at", a "title" and what he sees, "text"). On foot he walks up to each, E looks; E at
## the device opens its pad (keypad.gd): the "code" opens its "log" and sets "flag". After two wrong tries his
## "nudge" thought shows; Q leaves it locked. Testing: looks at each clue, then types the code.
func _prop_point(scene: String, v: Array) -> Vector3:
	for pr in _props:
		if is_instance_valid(pr) and pr.scene_file_path.get_file().get_basename() == scene:
			return pr.global_transform * Vector3(float(v[0]), float(v[2]), -float(v[1]))
	return Vector3.INF


## Where a thing is: on a prop ("prop", [x, y, z] in it as Blender has it) or by a room's mark ("mark", [right, up,
## ahead] of it in metres).
func _spot_at(d: Dictionary, v: Array) -> Vector3:
	if d.has("mark"):
		var m := _mark(str(d["mark"]))
		if m == null:
			return Vector3.INF
		return m.global_transform * Vector3(float(v[0]), float(v[1]), -float(v[2]))
	return _prop_point(str(d.get("prop", "")), v)


## "jigsaw": a torn-up paper at the place ("mark"/"prop" and "at"): E there lays its pieces out (jigsaw.gd), he puts
## them back together, and "flag" is set; the step goes on when he steps back with it whole. "title", "letter" (its
## lines, each {en, ta}), "nudge" (his thought when stuck), "cols"/"rows". Testing: opens it and sets every piece.
var _jg := {}


func _jigsaw_step() -> void:
	if jigsaw.visible:
		return
	var w: Node3D = city.walker
	var at := _spot_at(cur, cur.get("at", [0, 0, 0]))
	if _skip and t_step > 1.0 and not _jg.get("opened", false):
		_jg["opened"] = true
		_jigsaw_open()
		get_tree().create_timer(0.8).timeout.connect(_shot)
		get_tree().create_timer(1.2).timeout.connect(jigsaw.solve_all)
		get_tree().create_timer(2.0).timeout.connect(_shot)
		get_tree().create_timer(2.6).timeout.connect(jigsaw.close)
		return
	if w == null or at == Vector3.INF:
		goal.text = tr_(cur["goal"])
		return
	var near := Vector2(w.global_position.x - at.x, w.global_position.z - at.z).length() < 1.6
	goal.text = tr_(cur["goal"]) + ("\nE: " + tr_(cur["prompt"]) if near else "")
	goal.visible = true
	var e := Input.is_key_pressed(KEY_E)
	if e and not _e_down and near:
		_jigsaw_open()
	_e_down = e


func _jigsaw_open() -> void:
	if city.walker:
		city.walker.active = false
	jigsaw.lang = lang
	var lines: Array = []
	for ln in cur.get("letter", []):
		lines.append(tr_(ln))
	jigsaw.open(tr_(cur["title"]), lines, tr_(cur.get("nudge", {"en": ""})), int(cur.get("cols", 3)), int(cur.get("rows", 3)), step)


## "pattern": a locked phone put in his hands ("owner"): he draws its pattern lock from the smudges (pattern.gd);
## right, it opens on its "messages" ([who ("me" or another), {en, ta}]) and sets "flag"; given back, the story goes
## on either way (the lines after can ask the flag). "pattern": the dots in order, 0..8 row by row; "nudge" his
## thought after three wrong. Testing: draws it right.
func _pattern_start() -> void:
	if city.walker:
		city.walker.active = false
	pattern_ui.lang = lang
	var msgs: Array = []
	for m in cur.get("messages", []):
		msgs.append([str(m[0]), tr_(m[1])])
	pattern_ui.open(tr_(cur["owner"]), cur["pattern"], msgs, tr_(cur.get("nudge", {"en": ""})))
	if _skip:
		get_tree().create_timer(0.6).timeout.connect(_shot)
		get_tree().create_timer(1.0).timeout.connect(pattern_ui.draw_answer)
		get_tree().create_timer(3.4).timeout.connect(_shot)
		get_tree().create_timer(4.0).timeout.connect(pattern_ui.close)


## "erp": Fluxora ERP on the office computer (the user's own product, 2026-12-15; fluxora.gd): "mode" "cash" (a cash
## entry from the "paper": "fields" [{label, options, answer}], "amount", "opening", "entry"), "bill" (a bill:
## "customers", "customer", "items" [{name, price, gst}], "want"), "dashboard" (the weeks after: "tiles", "weeks",
## "chart", "secs"; a cutscene). "paper" the lines on the slip beside the keyboard; "nudge" his thought after two
## wrong. Done, "flag" is set and the story goes on. Testing: filled in right.
func _erp_start() -> void:
	if city.walker:
		city.walker.active = false
	erp_ui.lang = lang
	hud.visible = false                                  # (the screen alone: no objective, no map over it)
	map.visible = false
	var sp: Dictionary = cur.duplicate(true)
	sp["nudge"] = tr_(cur.get("nudge", {"en": ""}))
	erp_ui.open(str(cur.get("mode", "cash")), sp)
	if _skip:
		get_tree().create_timer(0.8).timeout.connect(_shot)
		if str(cur.get("mode", "")) != "dashboard":
			get_tree().create_timer(1.2).timeout.connect(erp_ui.solve)
		get_tree().create_timer(3.0).timeout.connect(_shot)
		get_tree().create_timer(3.6).timeout.connect(erp_ui.close)


func _erp_solved() -> void:
	if str(cur.get("do", "")) != "erp":
		return
	if cur.has("flag"):
		flags[str(cur["flag"])] = true
	print("STORY erp %s: done" % str(cur.get("mode", "")))


func _erp_closed() -> void:
	if str(cur.get("do", "")) != "erp":
		return
	hud.visible = true                                   # (indoors the HUD shows the time and what's next; no map)
	if city.walker:
		city.walker.active = true
	_next()


func _pattern_solved() -> void:
	if str(cur.get("do", "")) != "pattern":
		return
	flags[str(cur.get("flag", "pattern_open"))] = true
	print("STORY pattern: unlocked")


func _pattern_closed() -> void:
	if str(cur.get("do", "")) != "pattern":
		return
	if city.walker:
		city.walker.active = true
	_next()


## "lasers": a room at night with an alarm's beams across his way (the user's puzzle list, 2026-12-14): "gates", each
## [x, y0, y1] in the room's own metres (as Blender has it): a curtain of red beams at "heights" from y0 to y1 at that
## x; each gate goes dark and lights again on its own beat ("on", "off" seconds, the next gate "stagger" later). He
## crosses on foot; through a lit gate the alarm goes ("alarm": his thought), and he's back at Mark_"reset", unseen,
## a little more stressed. After three, the beat slows and his "nudge" shows. At "target" (a mark), E: "prompt"
## sets "flag" and goes on. Played, not read: no timer, no meter; the beams themselves say when.
## Testing: a picture of the beams, one trip, then at the target.
var _lz := {}


func _lasers_start() -> void:
	_lz = {"t": 0.0, "tries": 0, "beams": [], "prev": INF, "on": float(cur.get("on", 2.2)), "off": float(cur.get("off", 1.4))}
	if room == null:
		return
	var holder := Node3D.new()
	holder.name = "Lasers"
	room.add_child(holder)
	_lz["holder"] = holder
	var on_mat := StandardMaterial3D.new()
	on_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	on_mat.albedo_color = Color(1.0, 0.08, 0.05, 0.85)
	on_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	on_mat.emission_enabled = true
	on_mat.emission = Color(1.0, 0.1, 0.05)
	on_mat.emission_energy_multiplier = 4.0
	var off_mat := on_mat.duplicate() as StandardMaterial3D
	off_mat.albedo_color = Color(1.0, 0.1, 0.05, 0.08)
	off_mat.emission_energy_multiplier = 0.2
	_lz["on_mat"] = on_mat
	_lz["off_mat"] = off_mat
	for gi in cur["gates"].size():
		var g: Array = cur["gates"][gi]
		var beams: Array = []
		for hh in cur.get("heights", [0.35, 0.85, 1.35]):
			var a := room.global_transform * Vector3(float(g[0]), float(hh), -float(g[1]))
			var b := room.global_transform * Vector3(float(g[0]), float(hh), -float(g[2]))
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.006
			cm.bottom_radius = 0.006
			cm.height = a.distance_to(b)
			cm.radial_segments = 6
			mi.mesh = cm
			mi.material_override = on_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(mi)
			mi.global_position = (a + b) * 0.5
			mi.look_at(b, Vector3.UP if absf((b - a).normalized().y) < 0.9 else Vector3.RIGHT)
			mi.rotate_object_local(Vector3.RIGHT, PI / 2)
			beams.append(mi)
			for end in [a, b]:                               # (the little emitter boxes on the walls)
				var bx := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(0.06, 0.06, 0.06)
				bx.mesh = bm
				holder.add_child(bx)
				bx.global_position = end
		_lz["beams"].append(beams)
	if _skip:
		get_tree().create_timer(1.0).timeout.connect(_shot)


func _lasers_step(dt: float) -> void:
	var w: Node3D = city.walker
	if room == null or w == null or not _lz.has("holder"):
		return
	_lz["t"] = float(_lz["t"]) + dt
	var t: float = _lz["t"]
	var on_s: float = _lz["on"]
	var off_s: float = _lz["off"]
	var stagger := float(cur.get("stagger", 0.9))
	var lit: Array = []
	for gi in _lz["beams"].size():
		var is_on := fmod(t + gi * stagger, on_s + off_s) < on_s
		lit.append(is_on)
		for mi in _lz["beams"][gi]:
			(mi as MeshInstance3D).material_override = _lz["on_mat"] if is_on else _lz["off_mat"]
	var lp := room.global_transform.affine_inverse() * w.global_position   # (where he is, in the room's own metres)
	var bx := lp.x
	var by := -lp.z
	var prev: float = _lz["prev"]
	_lz["prev"] = bx
	if prev != INF:
		for gi in cur["gates"].size():
			var g: Array = cur["gates"][gi]
			var gx := float(g[0])
			if lit[gi] and (prev - gx) * (bx - gx) < 0.0 and by >= minf(float(g[1]), float(g[2])) and by <= maxf(float(g[1]), float(g[2])):
				_lasers_trip()
				return
	var tm := _mark(str(cur["target"]))
	var near := tm != null and Vector2(w.global_position.x - tm.global_position.x, w.global_position.z - tm.global_position.z).length() < 1.2
	goal.text = tr_(cur["goal"]) + ("\nE: " + tr_(cur["prompt"]) if near else "")
	goal.visible = true
	if int(_lz["tries"]) >= 3 and cur.has("nudge"):
		_ensure_lines()
		_sub.text = tr_(cur["nudge"])
		_sub.visible = true
	if _skip and t > 1.6 and not _lz.get("skipped", false):    # (testing: one trip, then at the target)
		_lz["skipped"] = true
		_lasers_trip()
		get_tree().create_timer(0.4).timeout.connect(_shot)
		get_tree().create_timer(1.2).timeout.connect(func():
			if tm:
				w.global_position = tm.global_position + Vector3.UP * 0.1
			_lasers_done())
		return
	var e := Input.is_key_pressed(KEY_E)
	if e and not _e_down and near:
		_lasers_done()
	_e_down = e


func _lasers_trip() -> void:
	_lz["tries"] = int(_lz["tries"]) + 1
	print("STORY lasers: tripped (%d)" % int(_lz["tries"]))
	var beep := AudioStreamPlayer.new()                  # (the alarm: three high chimes)
	beep.stream = RoomSound.sound("chime")
	beep.pitch_scale = 2.2
	beep.volume_db = -4.0
	add_child(beep)
	beep.play()
	beep.finished.connect(beep.queue_free)
	_ensure_lines()
	_sub.text = tr_(cur.get("alarm", {"en": "(The alarm! Back, before anyone comes.)"}))
	_sub.visible = true
	if city.life:
		city.life.stress = minf(100.0, float(city.life.stress) + 4.0)
	var r := _mark(str(cur.get("reset", "door")))
	if r and city.walker:
		city.walker.global_position = r.global_position + Vector3.UP * 0.1
	_lz["prev"] = INF
	if int(_lz["tries"]) >= 3:                             # (stuck: the beat slows)
		_lz["on"] = float(cur.get("on", 2.2)) * 0.75
		_lz["off"] = float(cur.get("off", 1.4)) * 1.6


func _lasers_done() -> void:
	if _lz.has("holder") and is_instance_valid(_lz["holder"]):
		(_lz["holder"] as Node).queue_free()
	flags[str(cur.get("flag", "lasers_crossed"))] = true
	if _sub:
		_sub.visible = false
	print("STORY lasers: through after %d trip(s)" % int(_lz.get("tries", 0)))
	_lz = {}
	_next()


func _jigsaw_solved() -> void:
	if str(cur.get("do", "")) != "jigsaw":
		return
	_jg["solved"] = true
	flags[str(cur.get("flag", "jigsaw_done"))] = true
	print("STORY jigsaw: put back together")


func _jigsaw_closed() -> void:
	if str(cur.get("do", "")) != "jigsaw":
		return
	if city.walker:
		city.walker.active = true
	if _jg.get("solved", false):
		_next()


func _keypad_step() -> void:
	if keypad.visible:
		return
	var w: Node3D = city.walker
	if w == null:
		goal.text = tr_(cur["goal"]) + "\n" + _off_key()
		return
	var spots := [{"kind": "device", "at": _spot_at(cur, cur.get("device", [0, 0, 0])), "title": cur["device_name"]}]
	for cl in cur.get("clues", []):
		spots.append({"kind": "clue", "at": _spot_at(cl if cl.has("mark") else cur, cl["at"]), "title": cl["title"], "text": cl["text"]})
	if _skip and t_step > 1.0:                          # (testing: each clue, then the pad, the code typed)
		_kp["skip_i"] = int(_kp.get("skip_i", 0))
		var k: int = _kp["skip_i"]
		if k < spots.size() - 1:
			_kp["skip_i"] = k + 1
			t_step = 0.2
			_keypad_open(spots[k + 1])
			get_tree().create_timer(0.6).timeout.connect(_shot)
			get_tree().create_timer(1.0).timeout.connect(keypad.close)
		elif not _kp["open"]:
			t_step = 0.0
			_keypad_open(spots[0])
			get_tree().create_timer(0.5).timeout.connect(_shot)         # (the lock as he first sees it)
			var code := str(cur["code"])
			get_tree().create_timer(0.9).timeout.connect(func():
				for ch in code:
					keypad.press(ch)
				keypad.press("ok"))
			get_tree().create_timer(2.4).timeout.connect(_shot)
			get_tree().create_timer(3.0).timeout.connect(keypad.close)
		return
	var best := {}
	var bd := 1.6
	for sp in spots:
		var at: Vector3 = sp["at"]
		if at == Vector3.INF:
			continue
		var dd := Vector2(w.global_position.x - at.x, w.global_position.z - at.z).length()
		if dd < bd:
			bd = dd
			best = sp
	var hint := ""
	if not best.is_empty():
		hint = ("E: " + ("look at " if lang == "en" else "பாரு: ") + tr_(best["title"])) if best["kind"] == "clue" else ("E: " + tr_(best["title"]))
	if int(_kp["tries"]) >= 2 and cur.has("nudge"):     # (his thought, low on the screen)
		_ensure_lines()
		_sub.text = tr_(cur["nudge"])
		_sub.visible = true
	hint += ("\n" if hint != "" else "") + ("Q: leave it" if lang == "en" else "Q: விட்டுடு")
	goal.text = tr_(cur["goal"]) + "\n" + hint
	goal.visible = true
	var e := Input.is_key_pressed(KEY_E)
	if e and not _e_down and not best.is_empty():
		_keypad_open(best)
	_e_down = e
	if Input.is_key_pressed(KEY_Q):
		print("STORY keypad: left it locked")
		if _sub:
			_sub.visible = false
		_next()


func _keypad_open(sp: Dictionary) -> void:
	if city.walker:
		city.walker.active = false
	keypad.lang = lang
	if sp["kind"] == "clue":
		_kp["seen"][tr_(sp["title"])] = true
		keypad.show_clue(tr_(sp["title"]), tr_(sp["text"]))
	else:
		var lines: Array = []
		for ln in cur.get("log", []):
			lines.append(tr_(ln))
		keypad.show_device(tr_(cur["device_name"]), str(cur["code"]), lines, bool(_kp.get("open", false)), str(cur.get("look", "pad")))
	_shot()


func _keypad_tried(ok: bool) -> void:
	if str(cur.get("do", "")) != "keypad":
		return
	if ok:
		_kp["open"] = true
		flags[str(cur["flag"])] = true
		print("STORY keypad: opened after %d wrong" % int(_kp["tries"]))
	else:
		_kp["tries"] = int(_kp["tries"]) + 1


func _keypad_closed() -> void:
	if str(cur.get("do", "")) != "keypad":
		return
	if city.walker:
		city.walker.active = true
	if _kp.get("open", false):
		if _sub:
			_sub.visible = false
		_next()


## "ask": he looks for someone ("who") among people at a place, with no pin: on foot, E asks whoever he stands by,
## and each answers in a line low on the screen ("asks": their lines, one more each time he asks again); E at the
## one he's looking for goes on (the talk that follows). Testing: asks each of the others once, then finds them.
func _ask_step(dt: float) -> void:
	var w: Node3D = city.walker
	_ask["t"] = float(_ask["t"]) - dt
	if _sub and float(_ask["t"]) <= 0.0:
		_sub.visible = false
	var others: Array = []
	for k in cur["cast"]:
		if str(k) != str(cur["who"]):
			others.append(str(k))
	if _skip and t_step > 1.0:
		var i: int = _ask["skip_i"]
		t_step = 0.0
		_ask["skip_i"] = i + 1
		if i < others.size():
			_ask_one(others[i])
			get_tree().create_timer(0.3).timeout.connect(_shot)
		else:
			_next()
		return
	if w == null:
		goal.text = tr_(cur["goal"]) + "\n" + _off_key()
		return
	var best := ""
	var bd := 2.2
	for k in cur["cast"]:
		var a: Node3D = cast.get(str(k))
		if a == null or not a.visible:
			continue
		var dd := Vector2(w.global_position.x - a.global_position.x, w.global_position.z - a.global_position.z).length()
		if dd < bd:
			bd = dd
			best = str(k)
	var hint := ""
	if best != "":
		hint = "E: " + (("talk" if lang == "en" else "பேசுங்க") if best == str(cur["who"]) else (("ask " if lang == "en" else "கேளுங்க: ") + tr_(data["people"].get(best, {}))))
	goal.text = tr_(cur["goal"]) + ("\n" + hint if hint != "" else "")
	var e := Input.is_key_pressed(KEY_E)
	if e and not _e_down and best != "":
		if best == str(cur["who"]):
			if _sub:
				_sub.visible = false
			_e_down = e
			_next()
			return
		_ask_one(best)
	_e_down = e


## "spot": someone to pick out of a crowd by what he was told of them ("who" among the "cast"), before "secs" run out
## (the bus leaves). On foot, E by anyone points him out: the wrong one answers ("wrong": a line each) and it costs
## "penalty" seconds and a little stress; the right one goes on. Out of time: "timeout" flag, his "missed" thought,
## and on. The time left shows at the top. Testing: one wrong pick, then the right one (--storytimeout: neither).
func _spot_step(dt: float) -> void:
	var w: Node3D = city.walker
	_spot["left"] = float(_spot["left"]) - dt
	_spot["t"] = float(_spot["t"]) - dt
	if _sub and float(_spot["t"]) <= 0.0:
		_sub.visible = false
	_ensure_lines()
	var left := maxf(0.0, float(_spot["left"]))
	_status.text = ("The Salem bus leaves in %d:%02d" if lang == "en" else "சேலம் பஸ் கிளம்ப இன்னும் %d:%02d") % [int(left) / 60, int(left) % 60]
	_status.add_theme_color_override("font_color", Color(1.0, 0.5, 0.4) if left < 40.0 else Color(1, 1, 1, 0.92))
	_status.visible = true
	if _skip and "--storytimeout" in OS.get_cmdline_user_args() and t_step > 2.0:   # (testing: the bus goes)
		_spot["left"] = 0.0
	if float(_spot["left"]) <= 0.0:
		flags[str(cur.get("timeout", "spot_missed"))] = true
		_sub.text = tr_(cur["missed"])
		_sub.visible = true
		print("STORY spot: out of time")
		_next()
		_sub.visible = true                              # (his thought stays a moment into the next step)
		return
	var keys: Array = []
	for k in cur["cast"]:
		keys.append(str(k))
	if _skip and t_step > 1.2 and not "--storytimeout" in OS.get_cmdline_user_args():
		t_step = 0.0
		var i: int = _spot["skip_i"]
		_spot["skip_i"] = i + 1
		var wrong := ""
		for k in keys:
			if k != str(cur["who"]):
				wrong = k
				break
		if i == 0 and wrong != "":
			_spot_pick(wrong)
		else:
			_spot_pick(str(cur["who"]))
		_shot()
		return
	if w == null:
		goal.text = tr_(cur["goal"]) + "\n" + _off_key()
		return
	var best := ""
	var bd := 2.2
	for k in keys:
		var a: Node3D = cast.get(k)
		if a == null or not a.visible:
			continue
		var dd := Vector2(w.global_position.x - a.global_position.x, w.global_position.z - a.global_position.z).length()
		if dd < bd:
			bd = dd
			best = k
	var hint := ""
	if best != "":
		hint = "E: " + ("It's him. Call Selvi" if lang == "en" else "இவன் தான். செல்விக்கு கூப்பிடு")
	goal.text = tr_(cur["goal"]) + ("\n" + hint if hint != "" else "")
	var e := Input.is_key_pressed(KEY_E)
	if e and not _e_down and best != "":
		_spot_pick(best)
	_e_down = e


## "provoke": a man who wants him to do something stupid ("who": Suresh at the trap), on foot, in his own view. His
## "lines" come one after another, low on the screen, each with its "anger" (Karthik's, a meter at the top, which
## his stress makes quicker); holding Space he breathes and it eases. What he does is the answer: walk away (more than
## "walk" metres: "walked"), E at him ("grab"), E at the bag on the bonnet ("bag", in the car's frame: "took"); his
## anger full, his hands go to the collar by themselves ("grab"). Looking at "watch" (the police jeep, in the car's
## frame) shows his "watch_line" thought once. With a "calm" flag (people he must hear out: the farmers), staying
## near and under 70% anger for "calm_secs" once everything has been said ends it calmly ("calm").
## Testing: --storychoose=1 walks, 2 grabs, 3 takes; with a "calm" flag 1 is calm, 2 walks, 3 grabs.
func _provoke_step(dt: float) -> void:
	var a: Node3D = cast.get(str(cur["who"]))
	var w: Node3D = city.walker
	var lines: Array = cur["lines"]
	var name := tr_(data["people"].get(str(cur["who"]), {}))
	_ensure_lines()
	var life = city.life if "life" in city else null
	var quick := 1.0 + (float(life.stress) / 200.0 if life else 0.0)      # (a worn man's temper is shorter)
	var breathing := Input.is_key_pressed(KEY_SPACE)
	var grab_pick := "--storychoose=3" if cur["flags"].has("calm") else "--storychoose=2"
	if _skip and not grab_pick in OS.get_cmdline_user_args():
		breathing = true                                  # (testing: a calm player breathes through it; the grab test doesn't)
	_prov["anger"] = clampf(float(_prov["anger"]) - dt * (0.12 if breathing else 0.01), 0.0, 1.0)
	_prov["t"] = float(_prov["t"]) + dt
	var i: int = _prov["i"]
	if i < lines.size():
		var ln: Dictionary = lines[i]
		if float(_prov["t"]) - dt <= 0.0:                 # a new line: said, and it lands
			_sub.text = name + ":  " + tr_(ln)
			_sub.visible = true
			if a:
				a.play("Talk")
			_shot()
		if float(_prov["t"]) < 1.2:                        # (the anger comes in over a second)
			_prov["anger"] = minf(1.0, float(_prov["anger"]) + dt / 1.2 * float(ln.get("anger", 0.1)) * quick)
		if float(_prov["t"]) > clampf(str(tr_(ln)).length() / 12.0, 3.5, 9.0) * (0.3 if _skip else 1.0):
			_prov["i"] = i + 1
			_prov["t"] = 0.0
			if a:
				a.play("Idle")
	else:                                                    # all said: he waits, and needles now and then
		if float(_prov["t"]) > 9.0 and cur.has("taunts"):
			var tl: Array = cur["taunts"]
			_sub.text = name + ":  " + tr_(tl[int(_prov["taunt"]) % tl.size()])
			_sub.visible = true
			_prov["taunt"] = int(_prov["taunt"]) + 1
			_prov["anger"] = minf(1.0, float(_prov["anger"]) + 0.06 * quick)
			_prov["t"] = 0.0
	var nb := int(round(float(_prov["anger"]) * 10.0))
	_status.text = ("Anger " if lang == "en" else "கோபம் ") + "●".repeat(nb) + "○".repeat(10 - nb) + ("      Space: breathe" if lang == "en" else "      Space: மூச்சு விடு")
	_status.add_theme_color_override("font_color", Color(1.0, 0.4, 0.35) if nb >= 7 else Color(1, 1, 1, 0.92))
	_status.visible = true
	var pick := 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--storychoose="):
			pick = int(arg.get_slice("=", 1))
	var ways: Array = ["calm", "walk", "grab"] if cur["flags"].has("calm") else ["walk", "grab", "take"]
	if _skip and _prov["i"] >= lines.size():
		_provoke_end(ways[clampi(pick - 1, 0, 2)])
		return
	if float(_prov["anger"]) >= 1.0:
		_provoke_end("grab")
		return
	if w == null or a == null:
		goal.text = tr_(cur["goal"]) + ("\n" + _off_key() if w == null else "")
		return
	var d := Vector2(w.global_position.x - a.global_position.x, w.global_position.z - a.global_position.z).length()
	if d > float(cur.get("walk", 9.0)):
		_provoke_end("walk")
		return
	if cur["flags"].has("calm") and _prov["i"] >= lines.size() and float(_prov["anger"]) < 0.7:
		_prov["calm_t"] = float(_prov.get("calm_t", 0.0)) + dt          # (heard out: they run out of words)
		if float(_prov["calm_t"]) > float(cur.get("calm_secs", 5.0)):
			_provoke_end("calm")
			return
	else:
		_prov["calm_t"] = 0.0
	if cur.has("watch") and not _prov["seen"]:            # the jeep down the field road, if he looks
		var jp: Vector3 = _w2(cur["watch"])
		var fwd: Vector3 = -w.camera.global_basis.z
		var to_j: Vector3 = jp - w.camera.global_position
		if to_j.length() < 80.0 and Vector2(fwd.x, fwd.z).normalized().dot(Vector2(to_j.x, to_j.z).normalized()) > 0.96:
			_prov["seen"] = true
			flags[str(cur.get("seen_flag", "watch_seen"))] = true
			_sub.text = tr_(cur["watch_line"])
			_sub.visible = true
			_prov["t"] = maxf(float(_prov["t"]), 0.01)
	var near_bag := cur.has("bag") and Vector2(w.global_position.x - _w2(cur["bag"]).x, w.global_position.z - _w2(cur["bag"]).z).length() < 1.6
	var hint := ""
	if near_bag:
		hint = "E: take the bag" if lang == "en" else "E: பைய எடு"
	elif d < 2.2:
		hint = tr_(cur["grab_hint"]) if cur.has("grab_hint") else ("E: grab his collar" if lang == "en" else "E: காலர பிடி")
	goal.text = tr_(cur["goal"]) + ("\n" + hint if hint != "" else "")
	var e := Input.is_key_pressed(KEY_E)
	if e and not _e_down:
		if near_bag:
			_provoke_end("take")
		elif d < 2.2:
			_provoke_end("grab")
	_e_down = e


## "act": a choice made by doing, not from a list ("ways", whichever he does first): "nilam" (an application on
## his phone's land-records app that finds the land: "want"), "call..." (ringing a "contact" from his phone; one with
## "if_standing" that doesn't hold is answered with its "refused" line, and he must find another way), "pay" (E at
## someone, "who", for "amount" from the wallet). Each sets its "flag". Testing: --storychoose=N, the Nth way.
func _act_step() -> void:
	var ways: Dictionary = cur["ways"]
	if _skip and t_step > 1.5 and not _act.has("done"):
		var pick := 1
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--storychoose="):
				pick = int(arg.get_slice("=", 1))
		var order: Array = ways.keys()
		var way: String = order[clampi(pick - 1, 0, order.size() - 1)]
		if way == "nilam":
			var want: Dictionary = ways["nilam"]["want"]
			city.phone.hold(true)
			city.phone._open_app("nilam")
			city.phone.nilam["taluk"] = city.phone.TALUKS.find(str(want["taluk"]))
			city.phone.nilam["village"] = city.phone._nilam_villages().find(str(want["village"]))
			city.phone.nilam["from"] = str(want["from"])
			city.phone.nilam["to"] = str(want["to"])
			_act["done_soon"] = true
			t_step = -100.0                              # (the phone up, the form, the fee, the receipt: pictures of each)
			await get_tree().create_timer(1.0).timeout
			_shot()
			city.phone._nilam_tap("submit")
			await get_tree().create_timer(0.6).timeout
			_shot()
			city.phone._nilam_tap("submit")
			await get_tree().create_timer(0.6).timeout
			_shot()
			city.phone.hold(false)
		elif way.begins_with("call"):
			_act_dial(ways[way]["contact"])
			for w2 in order:                             # (refused: the other call, as a player would)
				if not _act.has("done") and w2 != way and str(w2).begins_with("call"):
					_act_dial(ways[w2]["contact"])
		else:
			_act_pay()
		return
	var hint := ""
	if ways.has("pay") and city.walker:
		var a: Node3D = cast.get(str(ways["pay"]["who"]))
		if a and Vector2(city.walker.global_position.x - a.global_position.x, city.walker.global_position.z - a.global_position.z).length() < 2.2:
			hint = ("E: pay him ₹%s" if lang == "en" else "E: அவருக்கு ₹%s குடு") % str(ways["pay"]["amount"])
			var e := Input.is_key_pressed(KEY_E)
			if e and not _e_down:
				_act_pay()
			_e_down = e
	goal.text = tr_(cur["goal"]) + ("\n" + hint if hint != "" else "")


func _act_done(way: String) -> void:
	if str(cur.get("do", "")) != "act" or _act.has("done"):
		return
	_act["done"] = way
	flags[str(cur["ways"][way]["flag"])] = true
	print("STORY act: %s" % way)
	_next()


func _act_nilam(ok: bool, _form: Dictionary) -> void:
	if ok:
		_act_done("nilam")


func _act_dial(c: Dictionary) -> void:
	if str(cur.get("do", "")) != "act":
		return
	for wk in cur["ways"]:
		var w: Dictionary = cur["ways"][wk]
		if str(wk).begins_with("call") and str(c.get("id", "")) == str(w["contact"].get("id", "")):
			if w.has("if_standing") and not standing.allows(w["if_standing"]):
				_ensure_lines()
				_sub.text = tr_(w["refused"])
				_sub.visible = true
				print("STORY act: %s refused" % wk)
				return
			_act_done(str(wk))
			return


func _act_pay() -> void:
	var amt := int(cur["ways"]["pay"]["amount"])
	if fines and fines.sim.money < amt:
		_ensure_lines()
		_sub.text = "(I don't have ₹%d.)" % amt if lang == "en" else "(என் கிட்ட ₹%d இல்ல.)" % amt
		_sub.visible = true
		return
	if fines:
		fines.sim.money -= amt
	_act_done("pay")


# ---- the prologue's riding lesson ----
## "pillion": who rides behind him on the lesson (the user, 2026-12-26: "place the sales manager in back seat to guide
## him"). He waits by the scooter while Karthik gets on, then sits behind: the cast's Sit clip, the knees apart either
## side of him (people/pillion_legs.gd), a helmet on. On the way back he says where to turn, from the map's route.
## At the green box he gets off and stands by it.
const PillionLegs := preload("res://scripts/people/pillion_legs.gd")
const PILLION_BACK := 0.42                       # m behind the rider's hips, a little higher (the back seat)
const PILLION_UP := 0.05
var _pillion: Node3D


func _pillion_wait(key: String) -> void:
	_cast({key: {}})
	var a: Node3D = cast[key]
	var f: Vector3 = car.forward()
	var side := Vector3(-f.z, 0.0, f.x)                  # (the side away from where Karthik stands)
	if city.walker and (city.walker.global_position - car.global_position).dot(side) > 0.0:
		side = -side
	a.floor_y = NAN
	a.place(car.global_position + side * 1.1 - f * 0.3, car.global_position)
	a.play("Idle")


func _pillion_on(key: String) -> void:
	if not cast.has(key) or car.get("two_wheeler") != true:
		return
	var a: Node3D = cast[key]
	if a.get_parent() != car:
		a.reparent(car, false)
	a.floor_y = 0.0                                      # (not put back on the ground every half second)
	a.transform = Transform3D.IDENTITY
	a.play("Sit")
	a.pose_now()
	var sks: Array = a.model.find_children("*", "Skeleton3D", true, false) if a.model else []
	if not sks.is_empty() and (sks[0] as Node).get_node_or_null("PillionLegs") == null:
		var legs := PillionLegs.new()
		legs.name = "PillionLegs"
		(sks[0] as Node).add_child(legs)
	var sp: Dictionary = car.SPECS.get(car.vehicle, {})
	var hip: Vector3 = sp.get("hip", Vector3(0, 0.93, -0.17)) + Vector3(0.0, PILLION_UP, -PILLION_BACK)
	_pillion = a
	get_tree().create_timer(0.2).timeout.connect(func() -> void:   # (seated once the pose is on: his hips on the seat)
		if not is_instance_valid(a) or a.get_parent() != car or sks.is_empty():
			return
		var sk := sks[0] as Skeleton3D
		var l := sk.find_bone("thigh_l")
		var r := sk.find_bone("thigh_r")
		if l >= 0 and r >= 0:
			var mid := (sk.get_bone_global_pose(l).origin + sk.get_bone_global_pose(r).origin) * 0.5
			a.position += hip - car.global_transform.affine_inverse() * (sk.global_transform * mid)
		var hel := str(sp.get("helmet", ""))
		if hel != "" and ResourceLoader.exists(hel) and not a.has_meta("helmet"):
			a.set_meta("helmet", true)
			car._put_on_helmet(a.model, hel))
	hud.say(tr_(data["people"].get(key, {"en": ""})), "Okay, I'm on. Go easy, sir." if lang == "en" else "சரி, ஏறிட்டேன். மெதுவா போங்க சார்.", 3.0)
	print("STORY pillion: %s on the back seat" % key)


func _pillion_off() -> void:
	if _pillion == null or not is_instance_valid(_pillion):
		_pillion = null
		return
	var a := _pillion
	_pillion = null
	var f: Vector3 = car.forward()
	var at: Vector3 = car.global_position + Vector3(f.z, 0.0, -f.x) * 1.1
	a.reparent(self, false)
	var sk = a.model.find_child("PillionLegs", true, false) if a.model else null
	if sk:
		sk.queue_free()
	for att in a.model.find_children("*", "BoneAttachment3D", true, false) if a.model else []:
		att.queue_free()                                 # (the helmet off, back at the showroom)
	a.remove_meta("helmet")
	a.floor_y = NAN
	a.play("Idle")
	a.place(at, car.global_position)
	print("STORY pillion: off at the showroom")


## Back to the showroom: the salesman says the way, from the map's route a little ahead of them.
func _pillion_guide(dt: float, box: Vector3) -> void:
	if _pillion == null:
		return
	_l["guide_t"] = float(_l.get("guide_t", 0.0)) - dt
	if float(_l["guide_t"]) > 0.0:
		return
	_l["guide_t"] = 7.0
	var me := Vector2(car.global_position.x, car.global_position.z)
	var to := Vector2(box.x, box.z)
	var aim := to
	var r: PackedVector2Array = map._route_ahead(me) if map.has_method("_route_ahead") and not map.route.is_empty() else PackedVector2Array()
	if r.size() >= 2:                                    # (the route 25 m on from him)
		var left := 25.0
		aim = r[r.size() - 1]
		for i in r.size() - 1:
			var sl := r[i].distance_to(r[i + 1])
			if sl >= left:
				aim = r[i].lerp(r[i + 1], left / maxf(sl, 0.01))
				break
			left -= sl
	var f := Vector2(car.forward().x, car.forward().z).normalized()
	var w := (aim - me).normalized()
	var turn := rad_to_deg(f.angle_to(w))
	var right := f.x * w.y - f.y * w.x > 0.0             # (x east, z south: heading north (0,-1), east (1,0) gives +1)
	var en := "Straight on, sir."
	var ta := "நேரா போங்க சார்."
	if me.distance_to(to) < 30.0:
		en = "There, the green box. Stop in it and get off."
		ta = "அதோ, பச்ச கட்டம். அதுல நிறுத்தி இறங்குங்க."
	elif absf(turn) > 125.0:
		en = "We'll turn round. Slowly, look behind first."
		ta = "திரும்பிடலாம். மெதுவா, பின்னாடி பாத்துட்டு."
	elif absf(turn) > 35.0:
		en = "Next turn, " + ("right." if right else "left.") + " Indicator first."
		ta = "அடுத்தது " + ("வலது." if right else "இடது.") + " முதல்ல இண்டிகேட்டர்."
	hud.say(tr_(data["people"].get("salesman", {"en": ""})), en if lang == "en" else ta, 4.0)

## "learn": lessons in order ("lessons": [{"id", "goal", "key", "say"}]), each done by doing it:
##   mount     on the vehicle (F beside it); the engine's running once he's on
##   away      moving at "kmh" (W)
##   brake     stopped (S, Space) inside the box painted "dist" m ahead; past it, the box is put ahead again
##   indicate  an indicator on (Z / C... the game's keys), then a turn of 45° or more with it on
##   horn      the horn (H)
##   camera    another camera (V)
##   park      back at the start, stopped, and off it (F)
## The instructor's "say" as a line under the picture; the goal and its key on the screen as for any step.
var _lesson := -1
var _learn_home := Transform3D()
var _l := {}                                # the lesson now: its state (start heading, the camera then, the box)
var _l_props: Array = []


## The old scooter's engine, as the story has it now (garage.gd engine_k: 0 dead, 0.8 patched, 1 well): through
## the garage when it's his own vehicle, else on the car itself.
func _engine(k: float) -> void:
	var g = city.garage if city.get("garage") != null else null
	if g and str(g.current) != "":
		var v: Dictionary = g.vehicle(str(g.current))
		v["engine_k"] = k
	else:
		car.torque_mul = float(_bd.get("torque", car.torque_mul)) * k


## The breakdown: ridden on towards "toward" until "after_m" metres; then the engine coughs ("cough", said), fades
## over four seconds and dies; the step is done when he has it stopped with the hazards on (the kerb's his to find).
func _breakdown(dt: float) -> void:
	_tick_clock(dt)
	if _skip and t_step > (2.0 if not "--houseride" in OS.get_cmdline_user_args() else 60.0):   # (testing: as a player who did it)
		_engine(0.0)
		car.indicator = 2
		car.linear_velocity = Vector3.ZERO
		_wrecked()
		_next()
		return
	match int(_bd.get("phase", 0)):
		0:
			_bd["m"] = float(_bd["m"]) + absf(float(car.speed)) * dt
			goal.text = tr_(cur.get("goal", {}))
			if float(_bd["m"]) >= float(cur.get("after_m", 500.0)):
				_bd["phase"] = 1
				_bd["t"] = 0.0
				if cur.has("cough"):
					_say(cur["cough"], false)
		1:
			_bd["t"] = float(_bd["t"]) + dt
			var t: float = _bd["t"]
			_engine(clampf(1.0 - t / 4.0, 0.0, 1.0) * (0.25 + 0.75 * absf(sin(t * 7.0))))
			goal.text = tr_(cur.get("goal_cough", cur.get("goal", {})))
			if t > 4.0:
				_engine(0.0)
				_bd["phase"] = 2
		2:
			goal.text = tr_(cur.get("goal_dead", {}))
			if absf(float(car.speed)) < 0.8 and int(car.indicator) == 2:
				print("STORY breakdown: stopped with the hazards on after %.0f m" % float(_bd["m"]))
				_wrecked()
				_pin_ahead()
				_next()


## The vehicle he's leaving, left standing where it is: a still copy of its model, upright on the ground, until he
## takes it again (the next change of vehicle frees it).
var _parked_copy: Node3D = null
var _copy_at := []                                       # [x, z, fx, fz]
var _copy_kind := ""                                     # (which of his it is: saved with a checkpoint)


## Raghavan sir's SUV in his car porch whenever Karthik isn't driving it (the user, 2026-12-24: "place this car inside
## the house"): his house's "suv" [x, z, fx, fz], until the step "suv_until" (seized, after that night).
var _suv: Node3D = null


func _sir_suv() -> void:
	var h: Dictionary = (data.get("places", {}) as Dictionary).get("raghavan_house", {})
	var want: bool = h.has("suv") and car.vehicle != "luxury_suv" and step < int(h.get("suv_until", 1 << 30))
	if not want:
		if is_instance_valid(_suv):                      # (out of the world now, not at the frame's end: the real one
			remove_child(_suv)                           #  is set down where it stood, not on its box)
			_suv.queue_free()
		_suv = null
		return
	if is_instance_valid(_suv):
		return
	var at: Array = h["suv"]
	if Vector2(car.global_position.x - float(at[0]), car.global_position.z - float(at[1])).length() > 160.0:
		return
	var g0: float = city.streamer.height_at(float(at[0]) + 7.0 * float(at[2]), float(at[1]) + 7.0 * float(at[3]))   # (the drive)
	if is_nan(g0):
		return
	var g: float = city.streamer.ground_near(float(at[0]), g0, float(at[1]), 1.2, 2.0)      # (under the porch's roof)
	var ps := load(str((car.SPECS["luxury_suv"] as Dictionary)["glb"])) as PackedScene
	_suv = Node3D.new()
	_suv.name = "SirSuv"
	add_child(_suv)
	_suv.global_transform = Transform3D(Basis.looking_at(-Vector3(float(at[2]), 0.0, float(at[3])).normalized(), Vector3.UP),
		Vector3(float(at[0]), g if not is_nan(g) else g0, float(at[1])))
	var m := ps.instantiate() as Node3D
	m.rotation.y = -PI / 2.0                             # (the glb's nose is +X: jeep.gd turns it so)
	_suv.add_child(m)
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(1.95, 1.5, 4.8)
	cs.shape = bx
	cs.position.y = 0.95
	b.add_child(cs)
	_suv.add_child(b)
	print("STORY sir's SUV in his porch")


func _park_copy() -> void:
	if _parked_copy and is_instance_valid(_parked_copy):
		_parked_copy.queue_free()
	_parked_copy = null
	var spec: Dictionary = car.SPECS.get(car.vehicle, {})
	var ps := load(str(spec.get("glb", ""))) as PackedScene if spec.has("glb") else null
	if ps == null:
		return
	var at: Vector3 = car.global_position
	_copy_at = [at.x, at.z, car.forward().x, car.forward().z]
	_copy_kind = str(car.vehicle)
	var g: float = city.streamer.height_at(at.x, at.z)
	var model := car.get_node_or_null("Model") as Node3D   # (jeep.gd: the glb under the body, turned a quarter)
	_parked_copy = ps.instantiate() as Node3D
	add_child(_parked_copy)
	var yaw: float = (model.global_rotation.y if model else car.global_rotation.y)
	_parked_copy.global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, g if not is_nan(g) else at.y - 0.5, at.z))
	print("STORY parked %s at %.1f, %.1f" % [car.vehicle, at.x, at.z])


## Another vehicle while he's on foot: the one he left was held still (city_test.gd _settle_parked), so this one let
## go, down onto its own wheels, then held (the user, 2026-12-24: "car is floating": sir's SUV hung 0.8 m up).
func _let_down() -> void:
	if city.walker == null or not "_park_t" in city or "--oldfloat" in OS.get_cmdline_user_args():
		return
	car.freeze = false
	car.sleeping = false
	city._park_t = 3.0


## Put the car at [x, z, fx, fz]: on the ground there, facing (fx, fz).
func _start_at(v: Array) -> void:
	var p := Vector3(float(v[0]), 0.0, float(v[1]))
	var g: float = city.streamer.ground_near(p.x, car.global_position.y, p.z, 1.5, 3.0)   # (under a porch's roof,
	if is_nan(g):                                                                         #  not on it)
		g = city.streamer.height_at(p.x, p.z)
	p.y = (g if not is_nan(g) else car.global_position.y) + 0.8
	var f := Vector3(float(v[2]), 0.0, float(v[3])).normalized()
	var basis := Basis.looking_at(-f, Vector3.UP)       # (the body drives along its +Z: jeep.gd FWD)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.global_transform = Transform3D(basis, p)
	car.reset_physics_interpolation()
	print("STORY %s starts at %.1f, %.1f" % [car.vehicle, p.x, p.z])
	if not "--oldseat" in OS.get_cmdline_user_args():
		_reseat(Vector2(p.x, p.z))


## Once the road there is in, the car set on it: placed before its collision had loaded it went by the terrain under
## the city, which can lie below the road (the scooter stood half in the road at Ashwin's on a continue, the user
## 2026-12-28). For ten seconds, every half second: a surface over its wheels' bottom lifts it there and lets it down.
func _reseat(at: Vector2) -> void:
	for i in 20:
		await get_tree().create_timer(0.5).timeout
		if not is_instance_valid(car) or Vector2(car.global_position.x, car.global_position.z).distance_to(at) > 1.5:
			return                                       # (driven off, or put somewhere else)
		var top: float = city.streamer.ground_near(at.x, car.global_position.y, at.y, 1.5, 3.0)   # (not a porch's roof)
		if is_nan(top):
			continue
		if car.global_position.y < top + 0.35:           # (its origin under the road's top: in it)
			car.freeze = false
			car.sleeping = false
			car.linear_velocity = Vector3.ZERO
			car.global_position = Vector3(car.global_position.x, top + 0.8, car.global_position.z)
			car.reset_physics_interpolation()
			if "_park_t" in city:
				city._park_t = 3.0                       # (down onto its wheels, then held: _settle_parked)
			print("STORY reseated %s on the road at y %.2f" % [car.vehicle, top])
		if "--seatshot" in OS.get_cmdline_user_args():   # (testing: a picture once it has settled)
			await get_tree().create_timer(4.0).timeout
			var cam := Camera3D.new()
			city.add_child(cam)
			cam.global_position = car.global_position + car.global_basis.x * 2.6 + Vector3.UP * 0.6
			cam.look_at(car.global_position + Vector3.UP * 0.2, Vector3.UP)
			cam.make_current()
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("res://../build/test_logs/seat.jpg", 0.85)
			print("STORY seatshot, car at y %.2f" % car.global_position.y)
		return


## Badly knocked about on the way, 60% or worse: "wrecked", and Senthil can come for it (the user, 2026-12-20: in a
## very bad condition, ask the mechanic to pick it up). (testing: --storywreck as if it were)
func _wrecked() -> void:
	var worst := 0.0
	for z in car.damage:
		worst = maxf(worst, float(car.damage[z]))
	if "--storywreck" in OS.get_cmdline_user_args():
		worst = 1.0
	flags["wrecked"] = worst >= 0.6
	print("STORY breakdown: damage %d%%%s" % [roundi(worst * 100.0), ", wrecked" if worst >= 0.6 else ""])


## The place a "find_map" a step or two on will ask for, on his Map already (the user, 2026-12-19: he opened the
## Map while Karthik was still talking, and it was empty).
func _pin_ahead() -> void:
	for k in range(1, 10):                               # (the Map's step can sit behind the call to Senthil)
		var i: int = step + int(k)
		if i < data["steps"].size() and str(data["steps"][i].get("do", "")) == "find_map":
			var sp: Dictionary = data["steps"][i]
			city.phone.pin(str(sp["place"]), sp.get("label", data["places"].get(sp["place"], {})))
			return


## Find it on the phone: done once his phone's Map has been open a moment (the place is pinned there).
func _find_map() -> void:
	goal.text = tr_(cur.get("goal", {}))
	if _skip and t_step > 1.5:
		_next()
		return
	if city.phone.is_open and str(city.phone.app) == "map":
		_bd["seen_t"] = float(_bd.get("seen_t", 0.0)) + get_process_delta_time()
		if float(_bd["seen_t"]) > 1.2:
			_next()


## Karthik's own scooter in the story's scenes: the old one ("karthik_scooter"), or, traded in at the dealership,
## the new one he bought in its place ("scooter").
func my_scooter() -> String:
	return "scooter" if flags.get("trade_in", false) else "karthik_scooter"


func _owned_paint(kind: String) -> Color:
	if city.get("garage") == null:
		return Color(0, 0, 0, 0)
	var v: Dictionary = city.garage.by_kind(kind)
	var p = v.get("paint", "")
	return Color.html(str(p)) if p is String and str(p).begins_with("#") else Color(0, 0, 0, 0)


func _next_lesson() -> void:
	for pr in _l_props:
		if is_instance_valid(pr):
			(pr as Node3D).queue_free()
	_l_props = []
	_lesson += 1
	var ls: Array = cur.get("lessons", [])
	if _lesson >= ls.size():
		_pillion_off()
		map.pin = null
		_next()
		return
	var les: Dictionary = ls[_lesson]
	if cur.has("pillion") and _lesson > 0 and _pillion == null:   # (he's on: the salesman gets on behind him)
		_pillion_on(str(cur["pillion"]))
	_l = {"id": str(les["id"]), "t": 0.0, "yaw": car.global_rotation.y, "cam": int(city.get("cam_mode")) if city.get("cam_mode") != null else 0, "ind": false}
	if les.has("say"):
		hud.say(tr_(data["people"].get(str(les.get("who", "salesman")), {"en": ""})), tr_(les["say"]), 5.0)
	match str(les["id"]):
		"brake":
			var fwd: Vector3 = car.global_basis.z               # (a vehicle's nose is its +Z)
			fwd.y = 0.0
			var at: Vector3 = car.global_position + fwd.normalized() * float(les.get("dist", 35.0))
			_l["box"] = at
			_lesson_box(at, car.global_rotation.y, Color(1.0, 0.85, 0.1, 0.55))
		"park":
			_l["box"] = _learn_home.origin
			_lesson_box(_learn_home.origin, _learn_home.basis.get_euler().y, Color(0.2, 0.9, 0.4, 0.55))
			map.pin = Vector2(_learn_home.origin.x, _learn_home.origin.z)   # (the way back on the map, the user 2026-12-26)
			_l["guide_t"] = 2.5
	print("STORY lesson %d: %s" % [_lesson + 1, str(les["id"])])


## A painted box on the road (the brake box, the parking spot) and a cone at each corner.
func _lesson_box(at: Vector3, yaw: float, col: Color) -> void:
	var y: float = city.streamer.height_at(at.x, at.z) if city.get("streamer") and city.streamer.has_method("height_at") else at.y - 0.3
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.4, 0.02, 3.2)
	box.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	box.material_override = m
	city.add_child(box)
	box.global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, y + 0.03, at.z))
	_l_props.append(box)
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(1.0, 0.4, 0.05)
	for c in [Vector3(-1.2, 0, -1.6), Vector3(1.2, 0, -1.6), Vector3(-1.2, 0, 1.6), Vector3(1.2, 0, 1.6)]:
		var cone := MeshInstance3D.new()
		var cy := CylinderMesh.new()
		cy.top_radius = 0.02
		cy.bottom_radius = 0.14
		cy.height = 0.45
		cone.mesh = cy
		cone.material_override = cm
		city.add_child(cone)
		cone.global_position = box.global_transform * c + Vector3.UP * 0.22
		_l_props.append(cone)


## (testing, --learnreal) what a learner would do in each lesson, through the car's own inputs.
func _learn_drive(les: Dictionary) -> void:
	car.autopilot = true
	car.in_steer = 0.0
	car.in_brake = 0.0
	match str(_l["id"]):
		"away":
			car.in_throttle = 0.6
		"brake":
			var at: Vector3 = _l["box"]
			var d := Vector2(car.global_position.x - at.x, car.global_position.z - at.z).length()
			var v: float = absf(float(car.speed))
			var stop_d := v * v / (2.0 * 5.0)                # (braking at ~0.5 g)
			car.in_throttle = 0.0 if d < stop_d + 2.0 else 0.4
			car.in_brake = 1.0 if d < stop_d + 1.5 else 0.0
		"indicate":
			car.indicator = 1
			car.in_throttle = 0.3 if absf(float(car.speed)) < 4.0 else 0.0
			car.in_steer = 0.7
		"horn":
			car.in_throttle = 0.0
			car.in_brake = 1.0
			if float(_l["t"]) > 0.5:
				car.honk()
		"camera":
			if float(_l["t"]) > 0.5:
				city.cam_mode = (int(city.cam_mode) + 1) % 5
	if _skip and int(float(_l["t"]) * 2.0) != int((float(_l["t"]) - get_process_delta_time()) * 2.0):
		var bx: Vector3 = _l.get("box", car.global_position)
		print("STORY learn %s t %.1f: %.1f m/s, box %.1f m, yaw %.0f°, on it %s, lean %.0f°" % [str(_l["id"]), float(_l["t"]), float(car.speed),
			Vector2(car.global_position.x - bx.x, car.global_position.z - bx.z).length(), rad_to_deg(car.global_rotation.y), str(city.walker == null),
			rad_to_deg(float(car.lean))])
	if float(_l["t"]) > 25.0:
		print("STORY lesson %s: not done in 25 s" % str(_l["id"]))
		_next_lesson()


func _learn(dt: float) -> void:
	if _lesson < 0 or _lesson >= (cur.get("lessons", []) as Array).size():
		return
	var les: Dictionary = cur["lessons"][_lesson]
	_l["t"] = float(_l["t"]) + dt
	var on_it: bool = city.walker == null
	var spd: float = absf(float(car.speed))
	var done := false
	match str(_l["id"]):
		"mount":
			done = on_it
			if _skip and float(_l["t"]) > 0.6 and not on_it and city.has_method("toggle_on_foot"):
				city.toggle_on_foot()                        # (testing: F, beside it)
		"away":
			done = on_it and spd * 3.6 >= float(les.get("kmh", 20.0))
		"brake":
			var at: Vector3 = _l["box"]
			var d := Vector2(car.global_position.x - at.x, car.global_position.z - at.z)
			var fwd := Vector2(car.global_basis.z.x, car.global_basis.z.z).normalized()
			if on_it and spd < 0.3 and d.length() < 2.4:
				done = true
			elif d.dot(fwd) > 14.0:                          # (past it: again, a box further on)
				hud.say(tr_(data["people"].get("salesman", {"en": ""})), tr_(les.get("again", {"en": "Past it. Again: brake earlier."})), 3.0)
				_lesson -= 1
				_next_lesson()
				return
		"indicate":
			if int(car.indicator) == 1 or int(car.indicator) == -1:
				if not bool(_l["ind"]):
					_l["ind"] = true
					_l["yaw"] = car.global_rotation.y
				done = absf(wrapf(car.global_rotation.y - float(_l["yaw"]), -PI, PI)) > deg_to_rad(45.0)
		"horn":
			done = bool(car.honked) or float(car.get("_horn_time")) > 0.0
		"camera":
			done = city.get("cam_mode") != null and int(city.cam_mode) != int(_l["cam"])
		"park":
			var at2: Vector3 = _l["box"]
			_pillion_guide(dt, at2)
			done = not on_it and Vector2(city.walker.global_position.x - at2.x, city.walker.global_position.z - at2.z).length() < 4.0 \
				and Vector2(car.global_position.x - at2.x, car.global_position.z - at2.z).length() < 3.5
	if _skip and "--learnreal" in OS.get_cmdline_user_args() and str(_l["id"]) == "mount":
		pass                                               # (getting on: done above, as a player would)
	elif _skip and "--learnreal" in OS.get_cmdline_user_args() and str(_l["id"]) != "park":
		_learn_drive(les)                                  # (testing: the lesson ridden, not ticked: the checks above decide)
	elif _skip and float(_l["t"]) > 0.8:                    # (testing: each lesson as if done)
		done = true
	goal.text = tr_(les.get("goal", {"en": ""})) + ("\n" + tr_(les["key"]) if les.has("key") else "")
	if done:
		print("STORY lesson %s done in %.1f s" % [str(_l["id"]), float(_l["t"])])
		if _skip:
			car.autopilot = false
			car.in_throttle = 0.0
			car.in_steer = 0.0
		if les.has("well"):
			hud.say(tr_(data["people"].get(str(les.get("who", "salesman")), {"en": ""})), tr_(les["well"]), 2.5)
		_next_lesson()


# ---- the prologue's dealership (dealer.gd, garage.gd, finance.gd) ----
## The display vehicles on their podiums (the step's "models": each "at" a Mark_show_N, its "glb" and "paint").
func _place_display() -> void:
	for d in _display:
		if is_instance_valid(d[0]):
			(d[0] as Node3D).queue_free()
	_display = []
	for m in cur.get("models", []):
		var mk := _mark(str(m["at"]))
		if mk == null or not ResourceLoader.exists(str(m["glb"])):
			continue
		var node := (load(str(m["glb"])) as PackedScene).instantiate() as Node3D
		room.add_child(node)
		node.global_transform = Transform3D(mk.global_basis * Basis(Vector3.UP, PI * 0.5), mk.global_position + Vector3.UP * 0.13)
		if m.has("paint"):
			var col := Color.html(str(m["paint"]))
			for mi in node.find_children("*", "MeshInstance3D", true, false):
				var inst := mi as MeshInstance3D
				for si in inst.mesh.get_surface_count():
					var mat := inst.mesh.surface_get_material(si) as BaseMaterial3D
					if mat and mat.resource_name == "Paint":
						var v := mat.duplicate() as BaseMaterial3D
						v.albedo_color = col
						inst.set_surface_override_material(si, v)
		_display.append([node, m])


func _dealer_step() -> void:
	if _in_task or city.walker == null or dealer.visible:
		return
	var need: Array = cur.get("need", ["bike", "scooter"])
	var all_picked := need.all(func(g): return picks.has(g))
	if _skip and t_step > 1.0:                           # (testing: the first of each kind, as a player who looked)
		for d in _display:
			var g := str(d[1]["group"])
			if not picks.has(g) and not d[1].get("display_only", false):
				picks[g] = d[1]
				print("STORY dealer: chose %s (₹%d on the road)" % [str(d[1]["name"]["en"]), Dealer.on_road(d[1])])
		_next()
		return
	var near: Array = []
	var best := 1.9
	for d in _display:
		var dist: float = city.walker.global_position.distance_to((d[0] as Node3D).global_position)
		if dist < best:
			best = dist
			near = d
	var e := Input.is_key_pressed(KEY_E)
	var hint := ""
	if not near.is_empty():
		var m: Dictionary = near[1]
		hint = ("E: look at the %s" if lang == "en" else "E: %s பாருங்க") % tr_(m["name"])
		if e and not _e_down:
			_looking = m
			city.walker.active = false
			dealer.lang = lang
			dealer.open_card(m, str(picks.get(str(m["group"]), {}).get("id", "")) == str(m["id"]))
			_shot()
	if not all_picked and _ring:                         # (a ring round the nearest one he can buy)
		var to: Node3D = null
		for d in _display:
			var dn := d[0] as Node3D
			if not d[1].get("display_only", false) and not picks.has(str(d[1]["group"])) and (to == null
					or dn.global_position.distance_to(city.walker.global_position) < to.global_position.distance_to(city.walker.global_position)):
				to = dn
		_ring.visible = to != null
		if to:
			_ring.global_position = to.global_position + Vector3.UP * 0.04
	if near.is_empty() and all_picked:
		var mk := _mark(str(cur.get("desk", "karthik_sales")))
		if mk:
			_ring.visible = true
			_ring.global_position = mk.global_position + Vector3.UP * 0.03
			if city.walker.global_position.distance_to(mk.global_position) < 1.2:
				hint = "E: talk" if lang == "en" else "E: பேசுங்க"
				if e and not _e_down:
					_ring.visible = false
					_next()
	_e_down = e
	var line := ""
	if not all_picked:
		line = tr_(cur.get("goal", {"en": "Look round the vehicles and choose."}))
	else:
		line = tr_(cur.get("goal_done", {"en": "Go to the sales desk."}))
	goal.text = line + ("\n" + hint if hint != "" else "")


func _dealer_card_closed(chosen: bool) -> void:
	if city.walker:
		city.walker.active = true
	if chosen and not _looking.is_empty():
		picks[str(_looking["group"])] = _looking
		print("STORY dealer: chose %s" % str(_looking["name"]["en"]))
	_looking = {}


## The papers signed: the vehicles his family's now (garage.gd), each loan opened (finance.gd), the down payments
## paid from what he has; traded in, the old scooter's gone.
func _finance_done(result: Dictionary) -> void:
	if str(cur.get("do", "")) != "finance_desk":
		return
	if city.walker:
		city.walker.active = true
	if not bool(result.get("ok", false)):
		flags["finance_declined"] = true
		print("STORY finance: not now")
		_next()
		return
	var g = city.garage
	var cfg: Dictionary = cur["finance"]
	var paid := 0
	var plates: Dictionary = cur.get("plates", {})
	for pl in result["plans"]:
		var m: Dictionary = {}
		for gk in picks:
			if str(picks[gk]["id"]) == str(pl["id"]):
				m = picks[gk]
		var group := str(m["group"])
		var rider := "karthik"
		if group == "scooter" and not flags.get("trade_in", false):
			rider = "divya"
		var vid := "new_" + group
		var name_d: Dictionary = {"en": "the motorcycle", "ta": "மோட்டார் சைக்கிள்"}
		if group == "scooter":
			name_d = {"en": "Divya's scooter", "ta": "திவ்யாவின் ஸ்கூட்டர்"} if rider == "divya" else {"en": "the new scooter", "ta": "புது ஸ்கூட்டர்"}
		if g:
			g.add_vehicle({"id": vid, "kind": str(m["kind"]), "name": name_d, "plate": str(plates.get(group, "")), "rider": rider,
				"fuel_l": 1.0, "paint": str(m.get("paint", "")), "model": str(m["id"])})
			g.finance_vehicle(vid, str(cfg["lender"]), Dealer.on_road(m), int(pl["down"]), int(pl["trade_in"]), float(cfg["rate_pa"]), int(pl["months"]))
		paid += int(pl["down"])
		flags["bought_" + group] = true
		print("STORY finance: %s, down ₹%d, trade-in ₹%d, %d months, EMI %s" % [str(m["name"]["en"]), int(pl["down"]), int(pl["trade_in"]),
			int(pl["months"]), Dealer.Finance.rupees(int(pl["emi"]))])
	if fines:
		fines.sim.money -= paid
	if flags.get("trade_in", false) and g:
		var old: Dictionary = g.vehicle("old_scooter")
		if not old.is_empty():
			g.vehicles.erase(old)
			g.save()
	print("STORY finance: paid ₹%d down, wallet ₹%d" % [paid, fines.sim.money if fines else 0])
	_next()


## "shop": at a counter ("shop", its name), one thing from each of its "rows" (shop.gd); paid from his account. If
## everything bought is "smart" enough ("smart_need") the "flag" is set (a hotel door lets him in). He wears it:
## the shirt's colour on him from then until he's home ("wear": false for things that aren't clothes). Esc leaves
## with nothing ("left" flag).
func _shop_done(bought: Array) -> void:
	if str(cur.get("do", "")) != "shop":
		return
	if city.walker:
		city.walker.active = true
	if bought.is_empty():
		flags[str(cur.get("left", "shop_left"))] = true
		print("STORY shop: left with nothing")
		_next()
		return
	var cost := 0
	var smart := 99
	for it in bought:
		cost += int(it["price"])
		smart = mini(smart, int(it.get("smart", 0)))
	if fines:
		fines.sim.money -= cost
	if smart >= int(cur.get("smart_need", 1)):
		flags[str(cur["flag"])] = true
	for lvl in cur.get("smart_flags", {}):              # (more for more: {"2": "temple_archanai"})
		if smart >= int(lvl):
			flags[str(cur["smart_flags"][lvl])] = true
	if cur.get("wear", true):                          # (clothes; not a temple offering)
		_outfit = {"top": str(bought[0].get("colour", "#ffffff"))}
	print("STORY shop: ₹%d, smart %d" % [cost, smart])
	_next()


func _shop_skip() -> void:
	var pick := 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--storyshop="):
			pick = int(arg.get_slice("=", 1))
	var rows: Array = cur["rows"]
	for r in rows.size():                                 # 1: the cheapest that's smart enough; 2: the cheapest of all; 3: the dearest
		var best := -1
		for i in rows[r]["items"].size():
			var it: Dictionary = rows[r]["items"][i]
			if pick == 1 and int(it.get("smart", 0)) < int(cur.get("smart_need", 1)):
				continue
			if best < 0 or (int(it["price"]) > int(rows[r]["items"][best]["price"]) if pick == 3 \
					else int(it["price"]) < int(rows[r]["items"][best]["price"])):
				best = i
		shop.picked[r] = best
	_shot()
	shop.pay()


## A colour on the parts of a model whose material is called "<part> ..." (the clothes: "Top trousers"); a
## clear colour takes it off again.
func _tint(model: Node3D, part: String, c: Color) -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		for i in m3.mesh.get_surface_count():
			var mat := m3.mesh.surface_get_material(i)
			if mat is BaseMaterial3D and mat.resource_name.to_lower().begins_with(part + " "):
				if c.a == 0.0:
					m3.set_surface_override_material(i, null)
				else:
					var dup := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					dup.albedo_color = c
					m3.set_surface_override_material(i, dup)


func _provoke_end(what: String) -> void:
	flags[str(cur["flags"][what])] = true
	print("STORY provoke: %s (anger %.2f)" % [what, float(_prov.get("anger", 0.0))])
	var life = city.life if "life" in city else null
	if life:
		life.stress = clampf(life.stress + float(_prov.get("anger", 0.0)) * 10.0, 0.0, 100.0)
	_prov = {}
	_next()


func _spot_pick(key: String) -> void:
	if key == str(cur["who"]):
		print("STORY spot: found %s with %d s left" % [key, int(_spot["left"])])
		if _sub:
			_sub.visible = false
		_next()
		return
	if _spot["tried"].has(key):
		return
	_spot["tried"][key] = true
	_spot["left"] = float(_spot["left"]) - float(cur.get("penalty", 20.0))
	var life = city.life if "life" in city else null
	if life:
		life.stress = clampf(life.stress + 3.0, 0.0, 100.0)
	var lines: Array = cur.get("wrong", [])
	var a: Node3D = cast.get(key)
	if a and city.walker:
		a.face(city.walker.global_position)
	_ensure_lines()
	_sub.text = tr_(lines[(_spot["tried"].size() - 1) % lines.size()]) if not lines.is_empty() else ""
	_sub.visible = true
	_spot["t"] = 4.5
	print("STORY spot: wrong man (%s)" % key)


func _ask_one(key: String) -> void:
	var lines: Array = cur.get("asks", {}).get(key, [])
	if lines.is_empty():
		return
	var n: int = int(_ask["n"].get(key, 0))
	_ask["n"][key] = n + 1
	var a: Node3D = cast.get(key)
	if a and city.walker:
		a.face(city.walker.global_position)
	_ensure_lines()
	var p: Dictionary = data["people"].get(key, {})
	var text: String = tr_(lines[mini(n, lines.size() - 1)])
	_sub.text = tr_(p) + ":  " + text
	_sub.visible = true
	_ask["t"] = clampf(text.length() / 12.0, 3.5, 9.0)
	if city.phone:
		city.phone.heard(tr_(p), text)
	print("STORY ask %s: %s" % [key, text.left(40)])


## Talking on foot: the view becomes Karthik's own eyes on the person he's talking to, close, their face and
## shoulders filling it in a soft key light, as one sees a face across a counter or a gate.
func _face_to_face(pick: Node3D = null) -> void:
	var w: Node3D = city.walker
	var who: Node3D = pick
	for ln in ([] if pick else cur.get("lines", [])):
		var k := str(ln.get("who", ""))
		if k != "karthik" and cast.has(k) and (cast[k] as Node3D).visible:
			who = cast[k]
			break
	if who == null:
		return
	who.face(w.global_position)
	var head: Vector3 = who.global_position + Vector3.UP * (1.05 if who.get("seated") else 1.5)
	var d := Vector3(w.global_position.x - who.global_position.x, 0.0, w.global_position.z - who.global_position.z)
	d = d.normalized() if d.length() > 0.05 else -who.global_basis.z
	var at := _pull_in(head, head + d * 1.05 + Vector3.UP * 0.05)
	if at == Vector3.INF:
		at = head + d * 0.8
	if scene_cam == null:
		scene_cam = Camera3D.new()
		scene_cam.far = 4000.0
		add_child(scene_cam)
	scene_cam.fov = 38.0
	scene_cam.global_position = at
	scene_cam.look_at(head - Vector3.UP * 0.06, Vector3.UP)
	scene_cam.make_current()
	_key_light(who, at)
	if w.model:
		w.model.visible = false                         # (it's his eyes: he isn't in the picture)
	w.active = false
	hud.visible = false                                 # (only the face and the words, no map or meters)
	map.visible = false
	_f2f = who


func _f2f_off() -> void:
	_f2f = null
	if face_light:
		face_light.visible = false
	if scene_cam:
		scene_cam.fov = 50.0
	hud.visible = true
	map.visible = true
	var w: Node3D = city.walker
	if w:
		if w.model:
			w.model.visible = w.third_person
		w.active = true
		w.camera.make_current()


## A choice: 1, 2, 3 on the keyboard. The option's flag is set for the steps after; its cost paid, its stress felt.
func _choose() -> void:
	var opts: Array = cur["options"]
	var pick := -1
	for i in opts.size():
		var down := Input.is_key_pressed(KEY_1 + i) or Input.is_key_pressed(KEY_KP_1 + i)
		if down and not _num_down.get(i, false):
			pick = i
		_num_down[i] = down
	if _skip and t_step > 1.0:
		pick = 0
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--storychoose="):
				pick = clampi(int(a.get_slice("=", 1)) - 1, 0, opts.size() - 1)
		while pick < opts.size() - 1 and _shaken(opts[pick]):
			pick += 1
	if pick < 0 or _shaken(opts[pick]):
		return
	var o: Dictionary = opts[pick]
	if o.has("set"):
		flags[str(o["set"])] = true
	if int(o.get("pay", 0)) > 0 and fines:
		fines.sim.money -= int(o["pay"])
	var life = city.life if "life" in city else null
	if life and o.has("stress"):
		life.add_stress(float(o["stress"]))
	print("STORY chose %d: %s" % [pick + 1, tr_(o["text"])])
	_next()


## An option a stressed Karthik can't manage ("max_stress": above it, it's shown greyed with its "shaken" line).
func _shaken(o: Dictionary) -> bool:
	var life = city.life if "life" in city else null
	return (life != null and o.has("max_stress") and life.stress > float(o["max_stress"])) or _short(o)


## An option that costs more than is in his wallet ("pay"): shown, but out of reach.
func _short(o: Dictionary) -> bool:
	var need := int(o.get("need", o.get("pay", 0)))         # ("need": what it will cost later, a shirt and a lunch)
	return need > 0 and fines != null and fines.sim.money < need


## On foot up the building's stair: the power fails at Mark_cut; at Mark_landing the talk begins.
func _climb_step(dt: float) -> void:
	var w: Node3D = city.walker
	if w == null:
		return
	var cut := _mark("cut")
	var top := _mark("landing")
	if _skip and _climb == 0 and t_step > 1.0 and cut:           # (testing: up the stair in two hops)
		w.global_position = cut.global_position + Vector3(0, 0.5, 0)
	if _skip and _climb == 1 and t_step > 2.5 and top:
		w.global_position = top.global_position + Vector3(0, 0.3, 0.4)
	var flat := func(m: Node3D) -> float:
		return Vector2(w.global_position.x - m.global_position.x, w.global_position.z - m.global_position.z).length()
	if _climb == 0 and cut and flat.call(cut) < 1.2:
		_climb = 1
		_power_cut()
	elif _climb == 1 and top and flat.call(top) < 1.4 and w.global_position.y > top.global_position.y - 0.6:
		_climb = 3
		for k in cast:                                            # whoever waits at the top turns to him
			if (cast[k] as Node3D).visible:
				cast[k].face(w.global_position)
		_next()
		return
	var g: Dictionary = cur["goal"] if _climb == 0 else cur.get("goal_dark", cur["goal"])
	goal.text = tr_(g)


func _power_cut() -> void:
	for l in room.find_children("*", "OmniLight3D", true, false):
		(l as Light3D).visible = false
	var dark := StandardMaterial3D.new()                         # the tubes go dark too
	dark.albedo_color = Color(0.85, 0.85, 0.85)
	for mi in room.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for s in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(s)
			if mat and (mat.resource_name.begins_with("tube_glow") or mat.resource_name.begins_with("panel_light")):
				m.set_surface_override_material(s, dark)
	city.dark_room = true
	if _torch == null:
		_torch = SpotLight3D.new()
		_torch.spot_range = 14.0
		_torch.spot_angle = 24.0
		_torch.light_energy = 3.5
		_torch.light_color = Color(1.0, 0.97, 0.9)
		_torch.shadow_enabled = true
	if _torch.get_parent():
		_torch.get_parent().remove_child(_torch)
	city.walker.camera.add_child(_torch)
	_torch.position = Vector3(0.15, -0.15, 0.0)
	_play_sfx("powercut", 0.0)
	print("STORY power cut")


func _play_sfx(kind: String, db: float) -> void:
	if _sfx == null:
		_sfx = AudioStreamPlayer.new()
		add_child(_sfx)
	var p := AudioStreamPlayer.new()                             # (one each: the shout and the stick overlap)
	p.stream = RoomSound.sound(kind)
	p.volume_db = db
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


func _end_climb() -> void:
	_climbing = false
	city.dark_room = false
	if _torch:
		_torch.queue_free()
		_torch = null
	_walk_out()


func _task_done(result: Dictionary) -> void:
	for k in result:
		flags[k] = result[k]
	if result.has("minutes") and fines:                 # chores take game time
		fines.sim.minute += float(result["minutes"])
	if int(result.get("paid", 0)) > 0 and fines:         # a meal out, from the wallet
		fines.sim.money -= int(result["paid"])
	if result.get("energy", 0.0) and city.get("life"):   # what he ate is in him (life.gd energy)
		city.life.energy = clampf(city.life.energy + float(result["energy"]), 0.0, 100.0)
	print("STORY task %s → %s" % [cur.get("task", cur.get("do", "")), str(result)])
	if result.get("signed", false) and room != null and str(room.get_meta("room", "")) == "police" and city.bail:
		city.bail.sign_now()                             # (the story's signing is the register's too)
	_in_task = false
	box.visible = false
	_box_at_top(false)
	if _walker_paused:                                  # (on his feet again where he was)
		_walker_paused = false
		if city.walker:
			city.walker.active = true
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if str(cur.get("do", "")) == "home":
		var v: Dictionary = cur["visits"][_visit]
		if v.get("home_meal", false) and result.get("ate", false) and fines:   # a meal at home: the groceries
			fines.sim.groceries = maxi(fines.sim.groceries - 1, 0)
			_note = ("Groceries: %d meals left this month" if lang == "en" else "மளிகை: இந்த மாசம் இன்னும் %d வேளை") % fines.sim.groceries
			_note_t = 5.0
		_visit += 1
		if _visit >= cur["visits"].size():
			if cur.has("late_after") and fines:          # out of the house after this: late (for later steps)
				var hm: PackedStringArray = str(cur["late_after"]).split(":")
				flags["late_morning"] = fines.sim.minute > float(hm[0]) * 60.0 + float(hm[1])
			if not cur.get("keep", false):               # ("keep": he stays on his feet in the room for what follows)
				if not _out_the_door() and not _out_by_door():   # (from home to the road: on his feet, to his vehicle;
					_walk_out()                          #  elsewhere out at the door he went in by)
			elif _ring:
				_ring.visible = false
			_next()
		return
	if str(cur.get("do", "")) == "eat_out" and room != null:     # eating out: a moment of him eating, then on
		_in_task = true
		if result.get("ate", false) and cast.has("karthik"):
			_dish(str(result.get("meal", "meals")))
			cast["karthik"].play("SitEat")
		get_tree().create_timer(0.5 if _skip else 1.5).timeout.connect(_shot)
		get_tree().create_timer(1.2 if _skip else 3.5).timeout.connect(func():
			for k in ["karthik", "cook"]:
				if cast.has(k):
					cast[k].visible = false
			_in_task = false
			_next())
		return
	_next()


## You on foot in the house: Karthik himself (the story cast's model), standing at a mark of the room.
func _walk_in(at_mark: String) -> void:
	var m := _mark(at_mark)
	if m == null:
		return
	if city.has_method("cancel_switch"):                 # (still getting on or off the scooter: that stops here)
		city.cancel_switch()
	if city.walker == null:
		Walker.avatar = "res://assets/people/story_karthik.glb"
		city.walker = Walker.new()
		city.walker.name = "OnFoot"
		city.walker.walk_speed = 1.4                     # a person's walking pace (the Walk clip plays to it, no sliding feet)
		city.walker.run_speed = 4.2
		city.add_child(city.walker)
		Walker.avatar = ""
	var at := m.global_position
	if room:                                             # (a chair stands on the mark, where he sits: he'd start on it,
		for rb in room.find_children("Body_Move_*", "RigidBody3D", true, false):   #  stood on top. A step behind it)
			var cm := (rb as Node3D).find_children("*", "MeshInstance3D", true, false)
			var c: Vector3 = (cm[0] as MeshInstance3D).global_transform * (cm[0] as MeshInstance3D).get_aabb().get_center() \
				if not cm.is_empty() else (rb as Node3D).global_position
			var d := c - at
			if Vector2(d.x, d.z).length() < 0.45:
				at += m.global_basis.z * 0.65
				break
	city.walker.spawn_at(at + Vector3.UP * 0.1, at - m.global_basis.z)
	city.walker.activate()
	if "--walkindebug" in OS.get_cmdline_user_args():
		for tt in [0.05, 0.5, 1.5, 3.0]:
			get_tree().create_timer(tt).timeout.connect(func():
				print("WALKIN t %.2f y %s floor-hit %s" % [tt, str(city.walker.global_position.y) if city.walker else "-",
					str(city.walker.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP, at + Vector3.DOWN * 3.0)).get("position", "none")) if city.walker else "-"]))
		get_tree().create_timer(1.5).timeout.connect(func():   # (and two seconds of walking forward)
			var p0: Vector3 = city.walker.global_position
			Input.action_press("move_forward")
			await get_tree().create_timer(1.2).timeout
			get_viewport().get_texture().get_image().save_jpg("res://../build/test_logs/walkin_%s_walking.jpg" % at_mark, 0.8)
			await get_tree().create_timer(0.8).timeout
			Input.action_release("move_forward")
			print("WALKIN walked %.2f m in 2 s" % city.walker.global_position.distance_to(p0)))
		get_tree().create_timer(0.7).timeout.connect(func():
			get_viewport().get_texture().get_image().save_jpg("res://../build/test_logs/walkin_%s.jpg" % at_mark, 0.8))
		get_tree().create_timer(0.5).timeout.connect(func():
			var ap = city.walker.get("anim") if city.walker else null
			print("WALKIN %s walker %s anim %s; cast karthik %s" % [at_mark, str(city.walker.global_position) if city.walker else "-",
				str(ap.current_animation) if ap else "-", (str(cast["karthik"].visible) + " " + str(cast["karthik"].global_position)) if cast.has("karthik") else "-"]))
	car.visible = false
	car.freeze = true
	_cams_back()
	map.visible = false                                   # (no city map indoors; the HUD stays for the time and what
	hud.visible = true                                    #  to do next: without it, nothing said what the house wanted
	city.walker.camera.make_current()                     #  of him, the user, 2026-12-14; its speedometer hides on foot)
	if _ring == null:                                    # a soft ring on the floor where to go next
		_ring = MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.42
		tm.outer_radius = 0.5
		_ring.mesh = tm
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.albedo_color = Color(1.0, 0.8, 0.25)
		rm.emission_enabled = true
		rm.emission = Color(1.0, 0.75, 0.2)
		_ring.material_override = rm
		add_child(_ring)
	_ring.visible = true


func _walk_out() -> void:
	if _ring:
		_ring.visible = false
	if city.walker:
		city.walker.deactivate()
		city.walker.queue_free()
		city.walker = null
	city.streamer.target = car                           # (out of the car by F, the city followed him on foot:
	if city.map:                                         #  it follows the car again, as getting back in does)
		city.map.target = car
	if city.traffic:
		city.traffic.player = car
	car.visible = true
	car.freeze = false
	map.visible = true
	hud.visible = true
	city.cam.make_current()


## [x, z, fx, fz]: his vehicle stood there, facing (fx, fz), on whatever floor is there (a workshop's slab), nobody on
## it; he's on his feet (off it first if he wasn't). city_test.gd holds it once it's down on its wheels.
## The car set down out of a room before the street round it has loaded: held still till a ray finds the ground under
## it (a few tries a second, ten seconds at most), then set on it there (it was left 16 m up and dropped, 2026-12-27).
func _ground_car(at: Vector3, d: Vector3, tries: int) -> void:
	if car == null or not is_instance_valid(car):
		return
	var q := PhysicsRayQueryParameters3D.create(Vector3(at.x, at.y + 40.0, at.z), Vector3(at.x, at.y - 60.0, at.z))
	q.exclude = [car.get_rid()]
	var hit: Dictionary = car.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() and tries < 50:
		car.freeze = true
		car.global_position = at + Vector3.UP * 0.45
		get_tree().create_timer(0.2).timeout.connect(func(): _ground_car(at, d, tries + 1))
		return
	if not hit.is_empty():
		at.y = float(hit["position"].y)
	car.freeze = false
	car.linear_velocity = Vector3.ZERO
	car.global_transform = Transform3D(Basis.looking_at(-d, Vector3.UP), at + Vector3.UP * 0.45)
	car.reset_physics_interpolation()
	if "--basementcars" in OS.get_cmdline_user_args():
		print("BASEMENT car set on the ground at %s after %d tries" % [str(at.snapped(Vector3.ONE * 0.1)), tries])


func _park_vehicle(v: Array, off_it := true) -> void:
	if off_it and city.walker == null and city.has_method("leave_on_foot"):
		_walk_out()
		var off: Vector3 = car.global_position + Vector3(car.forward().z, 0.0, -car.forward().x) * 1.2
		city.leave_on_foot(off, car.global_position)
	var d := Vector3(float(v[2]), 0.0, float(v[3])).normalized()
	var at := Vector3(float(v[0]), car.global_position.y, float(v[1]))
	var space: PhysicsDirectSpaceState3D = car.get_world_3d().direct_space_state
	if city.walker:                                      # (from just above where he stands: under a roof, not onto it)
		at.y = city.walker.global_position.y
	var q := PhysicsRayQueryParameters3D.create(Vector3(at.x, at.y + 1.2, at.z), Vector3(at.x, at.y - 3.0, at.z))
	q.exclude = [car.get_rid()] + ([city.walker.get_rid()] if city.walker else [])
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		at.y = float(hit["position"].y)
	elif city.get("streamer") != null and city.streamer.has_method("height_at"):   # (the city still asleep round it, up
		var hy := float(city.streamer.height_at(at.x, at.z))   #  from a room: on the ground where it's known; else the
		if not is_nan(hy) and absf(hy) < 5000.0:            #  car is held where it is till the ground's in, _ground_car)
			at.y = hy
		else:
			_ground_car.call_deferred(at, d, 0)
	car.speed = 0.0
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.freeze = false
	car.global_transform = Transform3D(Basis.looking_at(-d, Vector3.UP), at + Vector3.UP * 0.45)   # (forward is +Z: jeep.gd FWD)
	car.reset_physics_interpolation()
	if car.get("_rider") != null:
		car._rider.visible = false
	if "_park_t" in city:
		city._park_t = 3.0                               # (held once it's down on its wheels: city_test.gd _settle_parked)
	print("STORY vehicle parked at %s facing %s" % [str(at.snapped(Vector3.ONE * 0.1)), str(d)])
	if city.walker and car.has_method("beside_point"):   # (him by it, at the workshop, ready to get on: it was set down
		var side: Vector3 = car.beside_point()           #  on him and knocked him into the road — the user, 2026-12-22)
		var out := Vector3(side.x - at.x, 0.0, side.z - at.z).normalized()
		city.walker.spawn_at(side + out * 0.4 + Vector3.UP * 0.1, at + d * 2.0)


## A place's own face on an ordinary building ("sign" in its place: the bank's board over the door, its ATM by it), put
## up once he's near enough for the street there to be loaded (the user, 2026-12-26: "the building doesn't look like
## a bank").
var _sign_test := ""                             # (testing, --signat=PLACE[,PLACE…]: taken to each place's parking
var _sign_wait := 0.0                            #  in turn, its sign and its people pictured, then quit)


func _put_up_signs(dt: float) -> void:
	_sign_t -= dt
	if _sign_test == "" and _sign_wait == 0.0:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--signat="):
				_sign_test = a.get_slice("=", 1)
				_sign_wait = 12.0
	if _sign_test != "" or _sign_wait > 0.0:
		_sign_wait -= dt
		if _sign_wait <= 0.0:
			if _sign_test == "":
				get_tree().quit()
				return
			var k := _sign_test.get_slice(",", 0)
			_sign_test = _sign_test.substr(k.length() + 1)
			var pk: Array = data["places"][k].get("park", [float(data["places"][k]["x"]), float(data["places"][k]["z"]), 0.0, 1.0])
			_start_at(pk)
			print("STORY signtest: at %s" % k)
			_sign_wait = 14.0
	if _sign_t > 0.0 or city.get("streamer") == null:
		return
	_sign_t = 2.0
	var me: Node3D = city.walker if city.walker else car
	for k in data["places"]:
		var pl: Dictionary = data["places"][k]
		if not pl.has("sign") or _signs.has(k):
			continue
		if Vector2(me.global_position.x - float(pl["x"]), me.global_position.z - float(pl["z"])).length() > 160.0:
			continue
		var d := _door_find(str(k))
		if d.is_empty():
			continue
		_signs[k] = _sign_board(d, pl["sign"])
		if pl["sign"].has("shift"):                      # (along its wall: clear of a street light in front, the user's
			_signs[k].global_position += _signs[k].global_basis.x.normalized() * float(pl["sign"]["shift"])   #  2026-12-27)
		print("STORY sign up at %s" % str(k))
		if "--doorshot" in OS.get_cmdline_user_args():
			_sign_pic(str(k), d)


func _sign_board(d: Dictionary, sg: Dictionary) -> Node3D:
	var out: Vector3 = d["out"]
	var wall: Vector3 = (d["pos"] as Vector3) - out * 0.7
	var root := Node3D.new()
	city.add_child(root)
	root.global_position = wall
	root.look_at(wall - out, Vector3.UP)                  # (its -Z into the wall: its face, +Z, to the street)
	var col := Color(float(sg.get("color", [0.05, 0.38, 0.22])[0]), float(sg.get("color", [0.05, 0.38, 0.22])[1]),
		float(sg.get("color", [0.05, 0.38, 0.22])[2]))
	var bm := StandardMaterial3D.new()
	bm.albedo_color = col
	bm.roughness = 0.5
	var board := MeshInstance3D.new()
	var bx := BoxMesh.new()
	var bh := float(sg.get("h", 1.0))                     # (a building of its own: the board's size and height on its
	var by := float(sg.get("y", 3.3 if int(sg.get("crowd", 0)) > 0 else 3.05))   #  fascia, "h", "y"; "lit": a flex board
	bx.size = Vector3(float(sg.get("w", 4.6)), bh, 0.12)                          #  lit from behind)
	board.mesh = bx
	if sg.get("lit", false):
		bm.emission_enabled = true
		bm.emission = col
		bm.emission_energy_multiplier = 0.9
	board.material_override = bm
	root.add_child(board)
	board.position = Vector3(0.0, by, 0.1 + float(sg.get("z", 0.0)))
	var trim := MeshInstance3D.new()                    # (a light strip under it)
	var tb := BoxMesh.new()
	tb.size = Vector3(bx.size.x, 0.06, 0.16)
	trim.mesh = tb
	var tm := StandardMaterial3D.new()
	tm.albedo_color = Color(1.0, 0.95, 0.8)
	tm.emission_enabled = true
	tm.emission = Color(1.0, 0.92, 0.7)
	tm.emission_energy_multiplier = 1.2
	trim.material_override = tm
	root.add_child(trim)
	trim.position = Vector3(0.0, by - bh * 0.5 - 0.03, 0.12 + float(sg.get("z", 0.0)))
	var tk := float(sg.get("type", 1.0))                  # (the lettering's size on a big board)
	var lines := [[str(sg.get("en", "")), 0.17 * bh * tk, by + 0.15 * bh - (0.25 if int(sg.get("crowd", 0)) > 0 else 0.0)],
		[str(sg.get("ta", "")), 0.13 * bh * tk, by - 0.23 * bh - (0.25 if int(sg.get("crowd", 0)) > 0 else 0.0)]]
	for ln in lines:
		if str(ln[0]) == "":
			continue
		var lb := Label3D.new()
		lb.font = Hud.font(700)                          # (Inter, with Noto Sans Tamil for the Tamil line)
		lb.text = str(ln[0])
		lb.font_size = 160                               # (big type, scaled down: sharp, the Tamil letters readable)
		lb.pixel_size = float(ln[1]) / 100.0
		var tw: float = lb.font.get_string_size(lb.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 160).x * lb.pixel_size
		if tw > bx.size.x * 0.92:                        # (a long line made smaller to fit the board)
			lb.pixel_size *= bx.size.x * 0.92 / tw
		lb.outline_size = 0
		lb.modulate = Color(1, 1, 1)
		lb.double_sided = false
		root.add_child(lb)
		lb.position = Vector3(0.0, float(ln[2]) + (0.25 if int(sg.get("crowd", 0)) > 0 else 0.0), 0.17 + float(sg.get("z", 0.0)))
	if sg.get("atm", false):                             # the ATM kiosk by the door: a lit box, its screen, "ATM"
		var k := MeshInstance3D.new()
		var kb := BoxMesh.new()
		kb.size = Vector3(1.3, 2.3, 1.1)
		k.mesh = kb
		var km := StandardMaterial3D.new()
		km.albedo_color = Color(0.93, 0.93, 0.9)
		k.material_override = km
		root.add_child(k)
		k.position = Vector3(2.4, 1.15, 0.55)
		var band := MeshInstance3D.new()
		var bb := BoxMesh.new()
		bb.size = Vector3(1.32, 0.35, 1.12)
		band.mesh = bb
		band.material_override = bm
		root.add_child(band)
		band.position = Vector3(2.4, 2.1, 0.55)
		var al := Label3D.new()
		al.text = "ATM"
		al.font_size = 64
		al.pixel_size = 0.004
		al.outline_size = 0
		root.add_child(al)
		al.position = Vector3(2.4, 2.1, 1.12)
		var scr := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(0.5, 0.4, 0.02)
		scr.mesh = sb
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color(0.1, 0.3, 0.5)
		sm.emission_enabled = true
		sm.emission = Color(0.2, 0.5, 0.8)
		scr.material_override = sm
		root.add_child(scr)
		scr.position = Vector3(2.4, 1.35, 1.11)
	if int(sg.get("crowd", 0)) > 0 and sg.get("front", true):   # an eating place's front (the user, 2026-12-27: "it not look like
		_mess_front(root, bx.size.x, col)                #  hotel"): an awning, a tube light, a menu board, tables outside
	if int(sg.get("crowd", 0)) > 0:                      # people at its front: waiting for a table, talking after a meal
		var body := StaticBody3D.new()                   #  (crowd.gd's people, standing and talking; solid)
		root.add_child(body)
		var w2: float = bx.size.x * 0.5                  # (standing clear of the tables, which take x -w/4-0.4 .. w/4+1.9)
		var spots := [[-w2 - 0.6, 1.4, 0.6], [-w2 - 0.9, 2.1, -2.4], [w2 + 1.0, 1.3, 3.1], [w2 + 1.4, 2.0, -1.6],
			[-w2 - 1.6, 1.7, 1.2], [w2 + 0.6, 3.2, 2.6], [-w2 - 0.2, 3.3, -2.8], [w2 + 2.0, 1.2, 0.2]]
		for i in mini(int(sg["crowd"]), spots.size()):
			var mk := Node3D.new()
			mk.name = "Crowd_%s_%d" % ["talk" if i % 3 != 2 else "stand", i]
			root.add_child(mk)
			mk.position = Vector3(float(spots[i][0]), 0.0, float(spots[i][1]))
			mk.rotation.y = float(spots[i][2])
		for j in (2 if sg.get("front", true) else 0):    # (two at the tables, eating: on the chairs facing them)
			var mk := Node3D.new()
			mk.name = "Crowd_sit_%d" % (20 + j)
			root.add_child(mk)
			mk.position = Vector3(1.0 + j * 1.6 - bx.size.x * 0.25, 0.0, 2.3 + (-0.6 if j == 0 else 0.6))
			mk.rotation.y = PI if j == 0 else 0.0
		Crowd.fill(root, body, "front_" + str(sg.get("en", "")), 1.0)
	return root


func _box(parent: Node3D, size: Vector3, at: Vector3, c: Color, glow := 0.0, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	m.mesh = bm
	var mt := StandardMaterial3D.new()
	mt.albedo_color = c
	mt.roughness = 0.6
	if glow > 0.0:
		mt.emission_enabled = true
		mt.emission = c
		mt.emission_energy_multiplier = glow
	m.material_override = mt
	parent.add_child(m)
	m.position = at
	m.rotation = rot
	return m


## A mess's front, on the street side of its door (root: +Z out from the wall, +Y up): a sloping awning in its
## colour, a tube light under it, a chalk menu board on a stand, plastic tables with chairs, a steel drum of water.
func _mess_front(root: Node3D, w: float, col: Color) -> void:
	_box(root, Vector3(w + 0.6, 0.05, 1.5), Vector3(0.0, 2.62, 0.75), col.lightened(0.15), 0.0, Vector3(0.22, 0.0, 0.0))
	_box(root, Vector3(w + 0.6, 0.22, 0.04), Vector3(0.0, 2.36, 1.48), col.darkened(0.2))          # (its valance)
	for sx in [-1.0, 1.0]:                                                                          # (two thin posts)
		_box(root, Vector3(0.06, 2.4, 0.06), Vector3(sx * (w * 0.5 + 0.2), 1.2, 1.42), Color(0.25, 0.25, 0.27))
	_box(root, Vector3(1.2, 0.04, 0.05), Vector3(0.0, 2.44, 0.35), Color(0.92, 0.97, 1.0), 3.0)   # (the tube light)
	var mb := _box(root, Vector3(0.62, 0.85, 0.04), Vector3(-w * 0.5 + 0.3, 0.95, 1.7), Color(0.08, 0.12, 0.1), 0.0, Vector3(-0.2, 0.0, 0.0))
	var ml := Label3D.new()                                                                         # (the menu board)
	ml.font = Hud.font(600)
	ml.font_size = 96
	ml.pixel_size = 0.0012
	ml.outline_size = 0
	ml.text = "MEALS ₹120\nபரோட்டா ₹30\nதோசை ₹50\nTEA ₹15"
	ml.modulate = Color(0.95, 0.95, 0.9)
	mb.add_child(ml)
	ml.position = Vector3(0.0, 0.0, 0.025)
	var plastic := [Color(0.85, 0.15, 0.12), Color(0.1, 0.35, 0.7)]
	for i in 2:                                                                                      # (tables, chairs)
		var tx := 1.0 + i * 1.6 - w * 0.25
		var pc: Color = plastic[i % 2]
		_box(root, Vector3(0.75, 0.04, 0.75), Vector3(tx, 0.72, 2.3), pc)
		for lx in [-0.32, 0.32]:
			for lz in [-0.32, 0.32]:
				_box(root, Vector3(0.04, 0.7, 0.04), Vector3(tx + lx, 0.35, 2.3 + lz), pc.darkened(0.2))
		for cz in [-0.6, 0.6]:
			_box(root, Vector3(0.42, 0.04, 0.42), Vector3(tx, 0.44, 2.3 + cz), pc)
			_box(root, Vector3(0.42, 0.42, 0.04), Vector3(tx, 0.66, 2.3 + cz + (0.2 if cz > 0 else -0.2)), pc)
			for lx in [-0.18, 0.18]:
				for lz in [-0.18, 0.18]:
					_box(root, Vector3(0.03, 0.44, 0.03), Vector3(tx + lx, 0.22, 2.3 + cz + lz), pc.darkened(0.2))
	var drum := MeshInstance3D.new()                                                                 # (the water drum)
	var cy := CylinderMesh.new()
	cy.top_radius = 0.28
	cy.bottom_radius = 0.28
	cy.height = 0.8
	drum.mesh = cy
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.75, 0.76, 0.78)
	dm.metallic = 0.8
	dm.roughness = 0.3
	drum.material_override = dm
	root.add_child(drum)
	drum.position = Vector3(w * 0.5 + 0.1, 0.4, 0.5)


## Come by road to a place with a room ("start": "door"): not put inside from the saddle. He gets off where he
## parked, a ring stands at the building's door, he walks to it, E and he's in. After, out at that same door on foot,
## his vehicle where he left it (the user, 2026-12-26: "make the proper process like parking, make the mark in door to
## stand and go inside and do job; after completing he should be in door step, not automatically in vehicle").
const DOOR_REACH := 1.4
var _door := {}                                  # the door he's walking to: pos, out, ring
var _door_in := {}                               # the door he went in by (out by it again)
var _prev_do := ""
var _door_again := false
var _doors := {}                                 # place → its door, once found
var _signs := {}                                 # place → the sign put up over its door
var _sign_t := 0.0


func _door_start() -> bool:
	if room != null or str(cur.get("start", "")) != "door" or not _prev_do in ["drive", "learn", "gigs"] \
			or not city.has_method("leave_on_foot") or "--nodoorwalk" in OS.get_cmdline_user_args():
		return false
	var d := _door_find(str(cur.get("at", data["spawn"])))
	if d.is_empty():
		print("STORY door: none found by %s, straight in" % str(cur.get("at", "")))
		return false
	_door = d
	_door_in = {}
	if city.walker == null:                              # (off the vehicle, beside it, as F does)
		_walk_out()
		var side: Vector3 = car.beside_point() if car.has_method("beside_point") else car.global_position + car.global_basis.x * 1.2
		city.leave_on_foot(side, d["pos"], false)
	var ring := MeshInstance3D.new()                     # the mark at the door: a ring on the step, a soft light over it
	var tm := TorusMesh.new()
	tm.inner_radius = 0.42
	tm.outer_radius = 0.52
	ring.mesh = tm
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(1.0, 0.8, 0.25)
	ring.material_override = rm
	city.add_child(ring)
	ring.global_position = d["pos"] + Vector3.UP * 0.04
	var glow := MeshInstance3D.new()                     # (and a soft column of light over it: seen from the road, past
	var cm := CylinderMesh.new()                         #  the car, the user 2026-12-26)
	cm.top_radius = 0.45
	cm.bottom_radius = 0.48
	cm.height = 2.4
	cm.cap_top = false
	cm.cap_bottom = false
	glow.mesh = cm
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.cull_mode = BaseMaterial3D.CULL_DISABLED
	gm.albedo_color = Color(1.0, 0.8, 0.3, 0.18)
	glow.material_override = gm
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.add_child(glow)
	glow.position = Vector3.UP * 1.2
	_door["ring"] = ring
	map.pin = Vector2(d["pos"].x, d["pos"].z)
	_beam.visible = false
	print("STORY door: %s at %s, %.0f m from the vehicle" % [str(cur.get("room", "")), str((d["pos"] as Vector3).snapped(Vector3.ONE * 0.1)),
		(d["pos"] as Vector3).distance_to(car.global_position)])
	_refresh()
	return true


## The door of the building at a place: the wall of the building nearest where he parks (the one the place stands in,
## first), the point on it nearest the parking, a step out from it on the ground.
func _door_find(key: String) -> Dictionary:
	if _doors.has(key):                                  # (worked out once: the ring and the sign over it agree)
		return _doors[key]
	var d := _door_search(key)
	if not d.is_empty():
		_doors[key] = d
	return d


func _door_search(key: String) -> Dictionary:
	if not data["places"].has(key) or city.get("streamer") == null:
		return {}
	var s = city.streamer
	if data["places"][key].has("door"):                  # (a building of its own, a landmark: its door as written,
		var dr: Array = data["places"][key]["door"]       #  the office's glass doors across its forecourt — the user,
		var dp := Vector3(float(dr[0]), 0.0, float(dr[1]))   #  2026-12-26: the ring went on the house opposite)
		var dg: float = s.ground_near(dp.x, car.global_position.y, dp.z, 1.5, 3.0)   # (the forecourt by the car, not
		if is_nan(dg):                                                                #  the canopy's roof over it)
			dg = s.height_at(dp.x, dp.z)
		dp.y = dg if not is_nan(dg) else car.global_position.y
		return {"pos": dp, "out": Vector3(float(dr[2]), 0.0, float(dr[3])).normalized()}
	var pp := place_pos(key)
	for lm in s.landmarks:                               # (a landmark the place stands in, with a door of its own: the
		if not lm.has("door"):                           #  grand hotel's lobby; as city_doors.gd door_near reads it)
			continue
		if Vector2(float(lm["x"]) - pp.x, float(lm["z"]) - pp.z).length() > 45.0:
			continue
		var c := cos(float(lm["yaw"]))
		var sn := sin(float(lm["yaw"]))
		var bx: float = lm["door"][0]
		var gz: float = -float(lm["door"][1])
		var out := Vector3(sn, 0, c)
		var lp := Vector3(float(lm["x"]) + bx * c + gz * sn, 0.0, float(lm["z"]) - bx * sn + gz * c) + out * 0.7
		var fy := float(lm.get("y", car.global_position.y))   # (from the landmark's own floor, not where the car is just
		var lg: float = s.ground_near(lp.x, fy, lp.z, 3.0, 3.0)   #  then: the mess's board went up 7 m under the street)
		lp.y = lg if not is_nan(lg) else fy + 0.45           # (its footpath, before the ground's collision is in)
		return {"pos": lp, "out": out}
	var anchor := stop_pos(key)
	var here := Vector2(anchor.x, anchor.z)
	if Vector2(car.global_position.x, car.global_position.z).distance_to(here) < 40.0:
		here = Vector2(car.global_position.x, car.global_position.z)   # (where he did stop, by the box)
	var mid := Vector2(place_pos(key).x, place_pos(key).z)
	var polys: Array = []                                # every building near: the doors on them, and what stands between
	var k := Vector2i(floori(here.x / s.tile), floori(here.y / s.tile))
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var node: Node3D = s.loaded.get(k + Vector2i(dx, dz))
			if node == null or not is_instance_valid(node):
				continue
			for b in node.get_meta("bldinfo", []):
				if (b[1] as Vector2).distance_squared_to(here) < 3600.0:
					polys.append(b)
	var cands: Array = []
	for b in polys:
		var centre: Vector2 = b[1]
		var poly: PackedVector2Array = b[0]
		var bonus := 6.0 if Geometry2D.is_point_in_polygon(mid, poly) else 0.0
		for i in poly.size():
			var a := poly[i]
			var e := poly[(i + 1) % poly.size()] - a
			if e.length() < 1.6:                         # (a sliver of wall: no door in it)
				continue
			var q := Geometry2D.get_closest_point_to_segment(here, a + e.normalized() * 0.6, poly[(i + 1) % poly.size()] - e.normalized() * 0.6)
			var nrm := Vector2(e.y, -e.x).normalized()
			if nrm.dot(q - centre) < 0.0:
				nrm = -nrm
			if nrm.dot((here - q).normalized()) < 0.35:   # (a wall turned away from where he parked: its back, a yard)
				continue
			if q.distance_to(here) < 35.0:
				cands.append([q.distance_to(here) - bonus, q, nrm, b])
	cands.sort_custom(func(x, y): return x[0] < y[0])
	var best := {}
	for c in cands:                                      # the nearest with nothing in the way: not a door behind the row
		var q: Vector2 = c[1]                            #  of houses on the street (the user, 2026-12-26, the bank)
		var from := q + (c[2] as Vector2) * 0.7
		var blocked := false
		for b in polys:
			if b == c[3]:
				continue
			var poly: PackedVector2Array = b[0]
			for i in poly.size():
				if Geometry2D.segment_intersects_segment(here, from, poly[i], poly[(i + 1) % poly.size()]) != null:
					blocked = true
					break
			if blocked:
				break
		if not blocked:
			best = {"q": q, "out": Vector3(c[2].x, 0.0, c[2].y)}
			break
	if best.is_empty():
		return {}
	var q: Vector2 = best["q"]
	var at := Vector3(q.x, 0.0, q.y) + (best["out"] as Vector3) * 0.7
	var g: float = s.ground_near(at.x, car.global_position.y, at.z, 2.0, 4.0) if s.has_method("ground_near") else NAN
	if is_nan(g):
		g = s.height_at(at.x, at.z)
	at.y = g if not is_nan(g) else car.global_position.y
	return {"pos": at, "out": best["out"]}


func _door_step() -> void:
	var at: Vector3 = _door["pos"]
	var ring: Node3D = _door.get("ring")
	if is_instance_valid(ring):
		ring.global_position = at + Vector3.UP * (0.04 + sin(t_step * 4.0) * 0.02)
	var w = city.walker
	var near: bool = w != null and Vector2(w.global_position.x - at.x, w.global_position.z - at.z).length() < DOOR_REACH
	var place := tr_(data["places"].get(str(cur.get("at", "")), {}).duplicate()) if data["places"].has(str(cur.get("at", ""))) else ""
	var walk := (("Walk to the door of " + place) if place != "" else "Walk to the door") if lang == "en" else \
		((place + " வாசலுக்கு நடங்க") if place != "" else "வாசலுக்கு நடங்க")
	if w == null:
		goal.text = walk + "\n" + _off_key()
	elif near:
		goal.text = walk + "\n" + ("E: go in" if lang == "en" else "E: உள்ள போங்க")
	else:
		goal.text = walk
	var e := Input.is_key_pressed(KEY_E)
	var shots := "--doorshot" in OS.get_cmdline_user_args()   # (testing: what he sees at the door, before going in)
	if shots and w and t_step > 2.5 and not _door.has("shot"):
		_door["shot"] = true
		await _door_pic("door_at_%s" % str(cur.get("room", "")))
		var cam := Camera3D.new()                        # (and one from the street, the door before it)
		city.add_child(cam)
		var dp: Vector3 = _door["pos"]
		cam.global_position = dp + (_door["out"] as Vector3) * 7.0 + (_door["out"] as Vector3).cross(Vector3.UP) * 3.0 + Vector3.UP * 2.5
		cam.look_at(dp + Vector3.UP * 1.0)
		cam.make_current()
		await _door_pic("door_ring_%s" % str(cur.get("room", "")))
		cam.queue_free()
		if city.walker:
			city.walker.camera.make_current()
	if (near and e and not _e_down) or (_skip and t_step > (3.0 if shots else 1.0)):
		if is_instance_valid(ring):
			ring.queue_free()
		_door_in = {"pos": at, "out": _door["out"]}
		_door = {}
		map.pin = null
		_e_down = true
		print("STORY door: in")
		step -= 1                                        # (the step again from the top, into the room this time: with
		_door_again = true
		_next()                                          #  this same step before it, _door_start lets it in)
		return
	_e_down = e


## Out of a room he walked into from the street: at that door, on his feet, the vehicle where he left it.
func _out_by_door() -> bool:
	if _door_in.is_empty() or not city.has_method("leave_on_foot"):
		return false
	var d := _door_in
	_door_in = {}
	_walk_out()
	var at: Vector3 = d["pos"] + (d["out"] as Vector3) * 0.5
	city.leave_on_foot(at, at + (d["out"] as Vector3) * 3.0)
	print("STORY door: out at %s" % str(at.snapped(Vector3.ONE * 0.1)))
	if "--doorshot" in OS.get_cmdline_user_args():
		get_tree().create_timer(2.0).timeout.connect(_door_pic.bind("door_out"))
	return true


## (testing, --doorshot) A picture of a place's front with its sign, from across its footpath, then the camera back.
var _pic_busy := false
func _sign_pic(k: String, d: Dictionary) -> void:
	await get_tree().create_timer(2.5).timeout          # (its people loaded, standing)
	while _pic_busy:
		await get_tree().process_frame
	_pic_busy = true
	var was := get_viewport().get_camera_3d()
	var cam := Camera3D.new()
	city.add_child(cam)
	var at: Vector3 = (d["pos"] as Vector3) + (d["out"] as Vector3) * 8.0 + Vector3.UP * 1.7
	cam.look_at_from_position(at, (d["pos"] as Vector3) + Vector3.UP * 1.8, Vector3.UP)
	cam.current = true
	await get_tree().process_frame
	await _door_pic("sign_" + k)
	cam.queue_free()
	if was:
		was.current = true
	_pic_busy = false


func _door_pic(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("res://../build/test_logs/%s.jpg" % name, 0.85)
	print("STORY door: picture %s" % name)


## Out of his house with a drive next: not put straight on the road on his vehicle, he comes out of the gate onto
## the footpath a few steps behind it, parked at the kerb, and walks to it (F to get on: city_test.gd leave_on_foot).
## False when it doesn't apply (no drive next, the vehicle isn't at the house): then _walk_out as before.
func _out_the_door() -> bool:
	if room == null or str(room.get_meta("room", "")) != "home" or not city.has_method("leave_on_foot"):
		return false
	var drive_next := false
	for i in range(step + 1, mini(step + 6, data["steps"].size())):
		var nd := str(data["steps"][i].get("do", ""))
		if nd in ["drive", "gigs", "breakdown"]:
			drive_next = true
			break
		if not nd in ["message", "call", "news", "card", "note", "contact", "pin"]:
			break
	var hk := str(cur.get("at", data["spawn"]))
	var home: Vector3 = place_pos(hk) if data["places"].has(hk) else car.global_position
	if not drive_next:
		return false
	if Vector2(car.global_position.x - home.x, car.global_position.z - home.z).length() > 90.0:
		if not data["places"].has(hk) or not data["places"][hk].has("park"):
			return false
		_start_at(data["places"][hk]["park"])            # (a new day, a new chapter: his vehicle was left where the last
		car.linear_velocity = Vector3.ZERO               #  one ended, the office; it's home, by the house, in the morning:
		print("STORY home: the %s brought home" % str(car.vehicle))   #  the user, 2026-12-26, Day 1 began at the office)
	_walk_out()
	var f: Vector3 = car.forward()
	f.y = 0.0
	f = f.normalized()
	var left := Vector3(f.z, 0.0, -f.x)                  # (the kerb: India keeps left, the vehicle at the left edge)
	var space: PhysicsDirectSpaceState3D = car.get_world_3d().direct_space_state
	var base: Vector3 = car.global_position - f * 4.5    # (a few steps behind it: he walks up to it)
	var at := base + left * 2.5
	for k in 40:                                          # out to where the road ends: the footpath, a metre on
		var w := base + left * (1.0 + k * 0.25)
		var q := PhysicsRayQueryParameters3D.create(w + Vector3.UP * 4.0, w + Vector3.DOWN * 4.0)
		q.exclude = [car.get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var sn = Surfaces.shape_node(hit)
		var surf := str((sn as Node).get_meta("surface", "")) if sn is Node else ""
		if not surf in ["asphalt", "earth", "gravel"]:
			at = (hit["position"] as Vector3) + left * 0.9
			break
		at = hit["position"]
	city.leave_on_foot(at, car.global_position)
	print("STORY out of the house on foot: %.1f m from the %s" % [at.distance_to(car.global_position), str(car.vehicle)])
	var pk := at + left * 0.15                           # (a two-wheeler stands in front of the house, nose to the road,
	_house_park = [pk.x, pk.z, -left.x, -left.z]         #  not out in the street — the user, 2026-12-22; put there by the
	#  drive step, once it's chosen what he rides: _next)
	return true


## In from the footpath onto the paving before the house, as far as it's open and level (4 m at most), so his
## two-wheeler stands in the house's own parking; where a wall stands at the footpath it stays by the gate.
func _forecourt(v: Array) -> Array:
	var space: PhysicsDirectSpaceState3D = car.get_world_3d().direct_space_state
	var inward := Vector3(-float(v[2]), 0.0, -float(v[3])).normalized()
	var at := Vector3(float(v[0]), 0.0, float(v[1]))
	var y0: float = city.streamer.ground_near(at.x, car.global_position.y, at.z, 1.5, 3.0)
	if is_nan(y0):
		return v
	var box := BoxShape3D.new()
	box.size = Vector3(1.9, 1.0, 2.2)                    # (the vehicle and him beside it)
	var good := 0.0
	for k in range(1, 9):
		var c := at + inward * k * 0.5
		var y: float = city.streamer.ground_near(c.x, y0, c.z, 1.5, 3.0)
		if is_nan(y) or absf(y - y0) > 0.3:
			break
		y0 = y
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = box
		q.transform = Transform3D(Basis.looking_at(inward, Vector3.UP), Vector3(c.x, y + 0.85, c.z))
		q.exclude = [car.get_rid(), city.walker.get_rid()] if city.walker is CollisionObject3D else [car.get_rid()]
		if not space.intersect_shape(q, 1).is_empty():
			break
		good = k * 0.5
	print("STORY the house's parking: %.1f m in from the footpath" % good)
	return [at.x + inward.x * good, at.z + inward.z * good, v[2], v[3]]


## (testing) --houseride: F from where he comes out, then ride off onto the road.
func _house_ride() -> void:
	await get_tree().create_timer(3.0).timeout
	city.toggle_on_foot()
	await get_tree().create_timer(5.0).timeout
	var from: Vector3 = car.global_position
	print("HOUSERIDE on it %s" % str(city.walker == null))
	Input.action_press("accelerate")
	for i in 6:
		await get_tree().create_timer(0.6).timeout
		print("HOUSERIDE %.1f m, %.1f m/s, up %.2f, at %s" % [from.distance_to(car.global_position), float(car.speed), car.global_basis.y.y, str(car.global_position.snapped(Vector3.ONE * 0.1))])
	Input.action_release("accelerate")
	get_tree().quit()


## Walking the house: go to the next place (the ring), E there does what you came for.
func _home() -> void:
	if _in_task or city.walker == null:
		return
	if interact and is_instance_valid(interact) and interact.busy:   # (looking close at something in the room)
		_e_down = true
		goal.text = ""
		return
	var v: Dictionary = cur["visits"][_visit]
	if cur.has("knock"):                                 # someone at the door, knocking until it's opened
		_knock_t -= get_process_delta_time()
		if _knock_t <= 0.0:
			_knock_t = float(cur["knock"])
			_play_sfx("knock", -4.0)
	var at := Vector3.INF
	if cast.has(str(v["to"])) and (cast[str(v["to"])] as Node3D).visible:   # (to a person: up to them)
		var a: Node3D = cast[str(v["to"])]
		at = a.global_position + (city.walker.global_position - a.global_position).normalized() * 0.9
		at.y = a.global_position.y
	else:
		var m := _mark(str(v["to"]))
		if m == null:
			_task_done({})
			return
		at = m.global_position
	_ring.global_position = at + Vector3.UP * 0.03 + Vector3(0, sin(t_step * 4.0) * 0.02, 0)
	var near := Vector2(city.walker.global_position.x - at.x, city.walker.global_position.z - at.z).length() < float(v.get("reach", 1.1))
	if near and v.get("auto", false):                    # (just getting there is enough: the door, the corridor's end)
		t_step = 0.0
		_start_visit(v)
		return
	var e := Input.is_key_pressed(KEY_E)
	var pay := ""                                        # (Amma here: F gives her money for what's owed, as in free play)
	if city.money and str(cur.get("room", "")) == "home" and cast.has("amma") and (cast["amma"] as Node3D).visible:
		city.money.story_amma = cast["amma"]
		if _skip and not _paid_test and "--storypay" in OS.get_cmdline_user_args():   # (testing: beside her first)
			var am: Node3D = cast["amma"]
			city.walker.global_position = am.global_position - am.global_basis.z * 1.0
			print("STORY pay test: bills %d, wallet %d" % [city.money.bills.size(), fines.sim.money])
		pay = city.money.offer("home", room, city.walker.global_position)
		var f := Input.is_key_pressed(KEY_F)
		if pay != "" and f and not _f_down:
			city.money.go()
		elif pay != "" and _skip and not _paid_test and "--storypay" in OS.get_cmdline_user_args():   # (testing: ₹500 to her once)
			_paid_test = true
			print("STORY pay: '%s', wallet %d" % [pay, fines.sim.money])
			city.money.go()
			city.money._note(500)
			city.hands.put_back()
			print("STORY paid: wallet %d, %s" % [fines.sim.money, str(city.money.bills.map(func(b): return "%s %d/%d" % [b["id"], b["paid"], b["amount"]]))])
		_f_down = f
	if _skip and v.get("home_meal", false) and _peek == -1 and t_step > 0.2:   # (testing: walk him up to the meal)
		_peek = _visit
		var from: Vector3 = city.walker.global_position
		var d := Vector3(at.x - from.x, 0.0, at.z - from.z)
		if d.length() > 2.4:
			var look := at                              # (turned a little towards whoever is home, in the picture)
			for k in cast:
				look = (at + (cast[k] as Node3D).global_position) * 0.5
			city.walker.spawn_at(at - d.normalized() * 2.4, look)
			city.walker._pitch = -0.45                 # (looking down a little, at the room rather than the fan)
			city.walker.head.rotation.x = -0.45
	if _peek == _visit and t_step > 0.7:
		_peek = -2 - _visit
		t_step = 0.0                                    # (the meal card opens a second after the picture)
		_shot()
	var use := ""                                        # (not at the visit's place: the room's things, interactable.gd)
	if not near and interact and is_instance_valid(interact):
		use = interact.offer(city.walker)
	var dv = room.get_node_or_null("DoorView") if room else null   # its front door (door_view.gd)
	if dv and dv.leaf_pivot == null:
		dv = null
	var out_v := str(v["to"]) == "door"
	if dv and out_v and dv.walked_out(city.walker.global_position):   # (walked out through the open door: out)
		t_step = 0.0
		_start_visit(v)
		return
	var door_use := ""                                   # (by the door, not what he came for: E opens it or shuts it)
	if dv and not near and use == "" and dv.near(city.walker.global_position):
		door_use = dv.prompt(lang).trim_prefix("E: ")
	if (near and e and not _e_down) or (_skip and t_step > 1.0):
		if dv and (out_v or cur.has("knock")):           # (going out, or someone at it: the door opened first)
			dv.toggle(true)
			var came := false
			for k in cast:                               # (and whoever knocked steps in; they talk once they're in)
				var ka: Node3D = cast[k]
				if ka.has_meta("knocking"):
					var inside: Vector3 = ka.get_meta("knocking")
					ka.remove_meta("knocking")
					ka.walk_to(inside, 1.2)
					came = true
			if came:
				_in_task = true
				_e_down = true
				goal.text = ""
				await get_tree().create_timer(1.5).timeout
		t_step = 0.0
		_peek = -1
		_start_visit(v)
	elif door_use != "" and e and not _e_down:
		dv.toggle()
	elif use != "" and e and not _e_down:
		interact.go(city.walker)
	_e_down = e
	_note_t -= get_process_delta_time()
	goal.text = tr_(v.get("goal", "")) + ("\n" + ("E: " if lang == "en" else "E: ") + tr_(v.get("prompt", {"en": "go", "ta": "போ"})) if near else "") \
		+ ("\nE: " + use if use != "" else "") + ("\nE: " + door_use if door_use != "" else "") \
		+ ("\n" + _note if _note_t > 0.0 else "") + ("\nF: " + pay if pay != "" else "")


func _start_visit(v: Dictionary) -> void:
	_in_task = true
	if not v.has("task"):                                # walking somewhere, and what he does there
		_visit_do(v)
		return
	var spec: Dictionary = v.duplicate()
	if v.get("home_meal", false) and fines and fines.sim.groceries <= 0:
		# the month's groceries are finished: the next month's bought now (the kirana delivers)
		fines.sim.money -= fines.sim.GROCERY_COST
		fines.sim.groceries += fines.sim.GROCERY_MEALS
		_note = ("Groceries finished: this month's bought  −₹%d" if lang == "en" else "மளிகை தீர்ந்துச்சு: இந்த மாச மளிகை  −₹%d") % fines.sim.GROCERY_COST
		_note_t = 6.0
	if str(v.get("task", "")) == "sign" and city.bail and fines and fines.sim.minute < city.bail.WINDOW:
		await _bench_till_six()                          # (before six the register isn't open: the bench first)
	if fines:
		spec["wallet"] = fines.sim.money
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	tasks.start(str(v.get("task", "ready")), spec, lang, _skip)
	_speak_tip(v)


## The rider app's first order: accepted, the story goes on; turned down, Divya's text, and it's still there.
func _offer_answer(yes: bool) -> void:
	if str(cur.get("do", "")) != "task" or str(cur.get("task", "")) != "phone":
		return
	if yes:
		_task_done({"accepted": true})
	else:
		city.phone.message({"en": "Divya", "ta": "திவ்யா"}, cur.get("decline_says", {"en": "Anna. Friday. Fees.", "ta": "அண்ணா. வெள்ளி. ஃபீஸ்."}))
		city.phone.rider_offer(cur.get("app", {}), cur.get("order", []))


func _otp_typed() -> void:
	if str(cur.get("do", "")) == "task" and str(cur.get("task", "")) == "otp":
		_task_done({"otp": true})


## A task's tip is said by whoever gave it (in his ear, remembered): a subtitle over the task, not a box of text.
const TIP_BY := {"Raghavan": "raghavan", "Amma": "amma", "Hotel owner": "cook", "Suresh": "suresh", "Divya": "divya"}


func _speak_tip(spec: Dictionary) -> void:
	if not spec.has("tip"):
		return
	var by := "karthik"
	var label := str(spec.get("tip_who", {}).get("en", "")) if spec.get("tip_who") is Dictionary else ""
	for k in TIP_BY:
		if label.begins_with(k):
			by = TIP_BY[k]
	_say({"who": by, "en": str(spec["tip"].get("en", "")), "ta": str(spec["tip"].get("ta", ""))}, false)
	ui.move_child(box, ui.get_child_count() - 1)        # (over the task's picture, above it: its buttons are below)
	_box_at_top(true)


func _box_at_top(on: bool) -> void:
	box.anchor_top = 0.0 if on else 1.0
	box.anchor_bottom = 0.0 if on else 1.0
	box.offset_top = 20.0 if on else -200.0
	box.offset_bottom = 150.0 if on else -40.0


## Early at the station: Selvi sends him to the visitors' bench on the left wall, and he sits there till six
## (W gets him up; she says it again when he comes back).
func _bench_till_six() -> void:
	city.hud.say("Constable Selvi" if lang == "en" else "கான்ஸ்டபிள் செல்வி",
		"Six to seven, Karthik. Sit on the bench till six." if lang == "en" else "ஆறு மணியிலிருந்து ஏழு வரைக்கும், கார்த்திக். ஆறு மணி வரைக்கும் பெஞ்சுல உக்காரு.", 4.0)
	var c := _mark("constable")
	var seat: Node3D = null
	if c:
		seat = Node3D.new()                              # (the bench has no mark: 3.55 m left of her chair, 1.55 m nearer the door)
		c.get_parent().add_child(seat)
		seat.position = c.position + Vector3(-3.55, 0.0, 1.55)
		seat.rotation.y = -PI / 2.0                      # facing into the room (its -Z, as a room mark faces: life.sit_wait)
	print("STORY early at the register (%s): on the bench till six" % city.phone._now())
	if city.life.busy:                                   # (already sitting or sleeping: the minutes just go by)
		fines.sim.minute = city.bail.WINDOW + 1.0
	else:
		if _skip:
			get_tree().create_timer(1.0).timeout.connect(_shot)   # (testing: the view from the bench)
		await city.life.sit_wait(seat, city.bail.WINDOW + 1.0, "Sit")
	if seat:
		seat.queue_free()
	if fines.sim.minute < city.bail.WINDOW:              # (he got up early)
		city.hud.say("Constable Selvi" if lang == "en" else "கான்ஸ்டபிள் செல்வி",
			"Not yet. Six." if lang == "en" else "இன்னும் இல்ல. ஆறு மணி.", 3.0)
		await _bench_till_six()


## Something to sit on where he's told to sit and wait (the user, 2027-01-01: "check his sitting": at the police
## station's front desk there was no chair, he sat on air). None within 0.6 m of the mark: one of the room's own chairs
## copied there, facing the way the mark does, its seat just behind him.
func _seat_at(m: Node3D) -> void:
	if m == null or room == null:
		return
	var best: MeshInstance3D = null
	var bd := INF
	for c in room.find_children("Move_chair*", "MeshInstance3D", true, false):
		var d: float = Vector2(c.global_position.x - m.global_position.x, c.global_position.z - m.global_position.z).length()
		if d < 0.6:
			return
		if d < bd:
			bd = d
			best = c
	if best == null or room.find_child("SeatFor_" + m.name, true, false):
		return
	var chair := MeshInstance3D.new()
	chair.name = "SeatFor_" + m.name
	chair.mesh = best.mesh
	chair.material_override = best.material_override
	for i in best.get_surface_override_material_count():
		chair.set_surface_override_material(i, best.get_surface_override_material(i))
	room.add_child(chair)
	var yaw := m.global_rotation.y                       # (the chairs face -Z, as the marks do)
	chair.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(best.global_basis.get_scale()),
		Vector3(m.global_position.x, best.global_position.y, m.global_position.z) + m.global_basis.z * 0.05)
	print("STORY a chair for %s (from %s)" % [m.name, best.name])


## A visit without a picture task: what he does when he gets there.
##   "sleep_until": "06:10"  lies down; his eyes close and the night goes by (life.gd), to that time the next day
##   "wait": minutes         sits there (the mark faces the way he sits) while the clock runs, stress "stress_per_hour"
##   "hand_phone": true      hands his phone over (it's gone from his pocket until "phone_back")
##   "phone_back": true      gets it back
##   (none of these)         just being there (and E) is enough: the next step follows
func _visit_do(v: Dictionary) -> void:
	var life = city.life
	if v.has("sleep_until") and life:
		var hm: PackedStringArray = str(v["sleep_until"]).split(":")
		var to := float(hm[0]) * 60.0 + float(hm[1])
		var mins: float = to - fines.sim.minute + (1440.0 if to <= fines.sim.minute + 30.0 else 0.0)   # (a night, not a nap)
		var m0: float = fines.sim.minute
		await life._pass(mins, "night's sleep", null, {"sleep": true, "stress": -8.0, "food": 0.0})
		life.tiredness = 0.0
		_slept = true
		print("STORY slept %.0f min: %.0f → day %d %.0f" % [mins, m0, fines.sim.day, fines.sim.minute])
	elif v.has("wait") and life:
		var m := _mark(str(v["to"]))
		var s0: float = life.stress
		var m0: float = fines.sim.minute
		var mins := float(v["wait"])
		if v.has("until"):                               # (till a time of day: the drivers' hours)
			var hm: PackedStringArray = str(v["until"]).split(":")
			mins = float(hm[0]) * 60.0 + float(hm[1]) - fines.sim.minute
		mins = maxf(mins, 0.0) * (0.2 if _skip else 1.0)
		if str(v.get("pose", "Sit")).begins_with("Sit"):
			_seat_at(m)
		if _skip and "--sitshot" in OS.get_cmdline_user_args():   # (testing: long enough to see him sat, a picture)
			mins = 80.0
			get_tree().create_timer(3.2).timeout.connect(_shot)
		await life.sit_wait(m, fines.sim.minute + mins, str(v.get("pose", "Sit")))
		life.stress = clampf(s0 + float(v.get("stress_per_hour", 0.0)) * (fines.sim.minute - m0) / 60.0, 0.0, 100.0)
		if _skip and v.has("until"):                     # (testing: the rest of the wait at once)
			var hm2: PackedStringArray = str(v["until"]).split(":")
			fines.sim.minute = maxf(fines.sim.minute, float(hm2[0]) * 60.0 + float(hm2[1]))
	if v.get("wall", false):                             # at his wall: pin what he has (wall.gd); done when he steps back
		for it in city.hands.items:
			wall.add(it)
		for ph in city.phone.photos:
			if str(ph.get("tag", "")) != "":
				var w: Dictionary = ph.duplicate()
				w["id"] = ph["tag"]
				w["tag"] = ph["tag"]
				w["title"] = ph["label"]
				w["kind"] = "photo" if ph.has("tex") else "recording"
				wall.add(w)
		for cc in _claim_cards():                         # (their claims, in red: tie each to what breaks it)
			wall.add(cc)
		wall.open(lang)
		if _skip:                                        # (testing: everything up, two threads, then back)
			var i := 0
			for it in wall.pool:
				wall.state["pins"][str(it["id"])] = Vector2(0.15 + (i % 5) * 0.17, 0.35 + floori(i / 5.0) * 0.3)
				i += 1
			if wall.pool.size() >= 3:
				wall.state["threads"] = [[str(wall.pool[0]["id"]), str(wall.pool[1]["id"])], [str(wall.pool[1]["id"]), str(wall.pool[2]["id"])]]
			if "--walllook" in OS.get_cmdline_user_args() and not wall.pool.is_empty():   # (testing: one under the
				wall.set("_hover", str(wall.pool[0]["id"]))                                    #  mouse, one held up)
				for j in 9:                                    # (and a pocketful, to see the tray)
					wall.add({"id": "look%d" % j, "kind": ["note", "card", "recording", "paper"][j % 4],
						"title": {"en": "Sample %d" % (j + 1), "ta": "மாதிரி %d" % (j + 1)}, "body": {"en": "What he wrote down.", "ta": "அவர் எழுதினது."}})
				var held := str(wall.pool[0]["id"])
				for it in wall.pool:
					if it.has("tex"):
						held = str(it["id"])
				get_tree().create_timer(1.0).timeout.connect(func(): wall.set("_hover", ""); wall.set("_inspect", held))
				get_tree().create_timer(1.3).timeout.connect(_shot)
			get_tree().create_timer(0.8).timeout.connect(_shot)
			get_tree().create_timer(1.6).timeout.connect(func():
				wall.visible = false
				wall.closed.emit())
		return
	if v.get("hand_phone", false):
		city.phone.hold(false)
		city.phone.taken = true
	if v.get("phone_back", false):
		city.phone.taken = false
	_task_done({})


# ---- riding as a passenger ----
## "ride": Karthik in the back seat of someone else's vehicle ("vehicle", "paint"), the streets going past the window,
## for "secs"; then the picture goes dark and the next step finds him there. "cast": people where it sets off
## (Amma at the gate), placed in the vehicle's frame as scenes are.
var _ride_path := PackedVector3Array()
var _ride_i2 := 0
var _ride_speed := 0.0
var _ride_used := {}
var _ride_snd: AudioStreamPlayer
var _window: Control                     # the back seat's window: a dark frame and the rear grille's bars
var _ride_paper: Node3D                  # "paper": the morning's paper lying in the road, seen on the way (paper_in_road)
var _ride_paper_news: Control
var _ride_paper_vp: SubViewport


func _draw_window() -> void:
	var vs := _window.get_viewport_rect().size
	var c := Color(0.02, 0.02, 0.025)
	var m := Vector4(vs.x * 0.07, vs.y * 0.1, vs.x * 0.07, vs.y * 0.2)     # left, top, right, bottom
	_window.draw_rect(Rect2(0, 0, vs.x, m.y), c)
	_window.draw_rect(Rect2(0, vs.y - m.w, vs.x, m.w), c)
	_window.draw_rect(Rect2(0, 0, m.x, vs.y), c)
	_window.draw_rect(Rect2(vs.x - m.z, 0, m.z, vs.y), c)
	var r := 60.0                                         # rounded inner corners
	for k in 4:
		var cx: float = m.x if k % 2 == 0 else vs.x - m.z
		var cy: float = m.y if k < 2 else vs.y - m.w
		var sx := 1.0 if k % 2 == 0 else -1.0
		var sy := 1.0 if k < 2 else -1.0
		var pts := PackedVector2Array([Vector2(cx, cy)])
		for i in 9:
			var a := PI * 0.5 * i / 8.0
			pts.append(Vector2(cx + sx * (r - r * sin(a)), cy + sy * (r - r * cos(a))))
		_window.draw_colored_polygon(pts, c)
	for i in 3:                                           # the steel bars of a police jeep's back
		var x := m.x + (vs.x - m.x - m.z) * (i + 1) / 4.0
		_window.draw_rect(Rect2(x - 5.0, m.y, 10.0, vs.y - m.y - m.w), Color(0.08, 0.08, 0.09))
	_window.draw_rect(Rect2(m.x, vs.y - m.w - 70.0, vs.x - m.x - m.z, 8.0), Color(0.08, 0.08, 0.09))


func _ride_start() -> void:
	_walk_out()
	_unload_room()
	if car.vehicle != str(cur.get("vehicle", "xuv")):
		var pc: Array = cur.get("paint", [0.95, 0.95, 0.93])
		car.configure(str(cur.get("vehicle", "xuv")), Color(pc[0], pc[1], pc[2]))
	car.visible = false                                  # (we're inside it: the window's frame is drawn over the view)
	car.freeze = true
	map.visible = false
	hud.visible = false
	_window.visible = true
	_anchor()
	_cast(cur.get("cast", {}))
	_ride_path = PackedVector3Array()
	_ride_i2 = 0
	_ride_speed = 0.0
	_ride_used = {}
	if scene_cam == null:
		scene_cam = Camera3D.new()
		scene_cam.far = 4000.0
		add_child(scene_cam)
	scene_cam.fov = 62.0
	scene_cam.make_current()
	_ride_snd = AudioStreamPlayer.new()
	_ride_snd.stream = RoomSound.sound("engine")
	(_ride_snd.stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
	(_ride_snd.stream as AudioStreamWAV).loop_end = (_ride_snd.stream as AudioStreamWAV).data.size() / 2
	_ride_snd.volume_db = -14.0
	add_child(_ride_snd)
	_ride_snd.play()
	scene_cam.fov = 62.0
	_ride_paper = null


## The paper in the road (the user, 2027-01-01: "while going to the police station, the newspaper on the road"): part
## way there the jeep stops at the kerb, and lying in the road by his window is this morning's paper, its front page
## the builder's new project with his photo (printed before he was found); the wind lifts its edge; the look goes
## down to it and back, and on. The page is news.gd's, drawn into a picture laid on the road.
func _paper_in_road(fwd: Vector3, left: Vector3) -> void:
	_ride_paper_news = News.new()
	ui.add_child(_ride_paper_news)
	_ride_paper_news.open(cur["paper"].merged({"medium": "paper"}), lang)
	var pg: Control = _ride_paper_news._page
	_ride_paper_news.visible = false
	_ride_paper_news.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ride_paper_news.set_process_unhandled_key_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_ride_paper_vp = SubViewport.new()
	_ride_paper_vp.size = Vector2i(820, 1180)
	_ride_paper_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_ride_paper_vp)
	pg.get_parent().remove_child(pg)
	_ride_paper_vp.add_child(pg)
	pg.position = Vector2.ZERO
	pg.rotation = 0.0
	pg.scale = Vector2.ONE
	pg.queue_redraw()
	var pm := PlaneMesh.new()
	pm.size = Vector2(0.62, 0.89)
	pm.subdivide_width = 6
	pm.subdivide_depth = 8
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """shader_type spatial;
render_mode cull_disabled;
uniform sampler2D page : source_color, filter_linear_mipmap;
void vertex() {
	float lift = smoothstep(0.35, 1.0, UV.y) * (0.5 + 0.5 * sin(TIME * 3.1 + VERTEX.x * 5.0));
	VERTEX.y += lift * 0.07 + sin(UV.x * 9.0) * 0.006;   // the far edge lifting in the wind, a crease or two
}
void fragment() {
	ALBEDO = texture(page, UV).rgb * 0.9;
	ROUGHNESS = 0.95;
}"""
	mat.set_shader_parameter("page", _ride_paper_vp.get_texture())
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = mat
	mi.name = "PaperInRoad"
	add_child(mi)
	var at: Vector3 = car.global_position + left * 1.9 + fwd * 0.2
	at.y = car.global_position.y + 0.02
	var seat: Vector3 = car.global_position + left * 0.45 - fwd * 0.7
	var z := Vector3(seat.x - at.x, 0.0, seat.z - at.z).normalized()   # its foot to him: the page the right way up
	var b := Basis(Vector3.UP.cross(z).normalized(), Vector3.UP, z).rotated(Vector3.UP, deg_to_rad(-9.0))
	mi.global_transform = Transform3D(b, at)
	_ride_paper = mi
	Sfx.play(self, "page_turn", null, -16.0)


func _paper_gone() -> void:
	if _ride_paper:
		_ride_paper.queue_free()
		_ride_paper = null
	if _ride_paper_news:
		_ride_paper_news.queue_free()
		_ride_paper_news = null
	if _ride_paper_vp:
		_ride_paper_vp.queue_free()
		_ride_paper_vp = null


## The next stretch of street from p: a road piece that starts or ends there (the bigger roads first, none twice); at
## the start, the street he's on, from the point of it nearest the gate onwards.
func _ride_next(p: Vector3, first: bool) -> PackedVector3Array:
	var best := PackedVector3Array()
	var score := INF
	var rank := {"trunk": 0.0, "primary": 0.0, "secondary": 2.0, "tertiary": 4.0, "residential": 8.0, "unclassified": 8.0}
	for k in city.streamer.loaded:
		for r in (city.streamer.loaded[k] as Node3D).get_meta("roads", []):
			if not rank.has(str(r["c"])):
				continue
			var a = r["p"]
			var n: int = a.size() / 3
			if n < 2:
				continue
			var key := "%.1f,%.1f" % [a[0], a[2]]
			if _ride_used.has(key):
				continue
			if first:                                       # the nearest point of any street, then along it
				for i in n:
					var d := Vector2(a[i * 3] - p.x, a[i * 3 + 2] - p.z).length()
					if d < score:
						score = d
						best = PackedVector3Array()
						var fwd: bool = i < n - 1
						var j := i
						while j >= 0 and j < n:
							best.append(Vector3(a[j * 3], a[j * 3 + 1], a[j * 3 + 2]))
							j += 1 if fwd else -1
						_ride_used[key] = true
				continue
			for flip in [false, true]:
				var e := (n - 1) * 3 if flip else 0
				var d := Vector2(a[e] - p.x, a[e + 2] - p.z).length()
				if d > 30.0:
					continue
				var sc: float = d + float(rank[str(r["c"])]) + randf() * 3.0
				if sc < score:
					score = sc
					best = PackedVector3Array()
					for i in n:
						var j: int = n - 1 - i if flip else i
						best.append(Vector3(a[j * 3], a[j * 3 + 1], a[j * 3 + 2]))
	if not best.is_empty() and not first:
		_ride_used["%.1f,%.1f" % [best[0].x, best[0].z]] = true
		_ride_used["%.1f,%.1f" % [best[best.size() - 1].x, best[best.size() - 1].z]] = true
	if best.is_empty() and not first and _ride_path.size() >= 2:   # a dead end: turn round, back the way we came
		for i in _ride_path.size():
			best.append(_ride_path[_ride_path.size() - 1 - i])
	return best


func _ride(dt: float) -> void:
	var secs := float(cur.get("secs", 25.0)) * (0.25 if _skip else 1.0)
	if _ride_path.is_empty() or _ride_i2 >= _ride_path.size() - 1:
		var from: Vector3 = car.global_position if _ride_path.is_empty() else _ride_path[_ride_path.size() - 1]
		var nxt := _ride_next(from, _ride_path.is_empty())
		if not nxt.is_empty():
			_ride_path = nxt
			_ride_i2 = 0
	var p0 := secs * 0.42                                # the paper: stopping for it, the look, then on
	var p_hold := 7.0 * (0.6 if _skip else 1.0)
	var at_paper: bool = cur.has("paper") and t_step > p0 - 2.5 and t_step < p0 + p_hold
	if _ride_path.size() >= 2 and _ride_i2 < _ride_path.size() - 1 and t_step > 2.5:          # (a moment at the gate first, then away)
		_ride_speed = move_toward(_ride_speed, 0.0 if at_paper else 9.0, dt * (4.0 if at_paper else 2.0))
		var a := _ride_path[_ride_i2]
		var b := _ride_path[_ride_i2 + 1]
		var dir := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
		var tgt := b + Vector3(dir.z, 0.0, -dir.x) * 1.1      # keeping left
		var to := Vector3(tgt.x - car.global_position.x, 0.0, tgt.z - car.global_position.z)
		if to.length() < 1.5:
			_ride_i2 += 1
		var stepv := to.normalized() * minf(_ride_speed * dt, to.length())
		var y := lerpf(car.global_position.y, b.y, minf(1.0, dt * 3.0))   # (the road's own height: the street
		car.global_position = Vector3(car.global_position.x + stepv.x, y, car.global_position.z + stepv.z)   # may not be loaded yet)
		if to.length() > 0.2:
			var want := atan2(-to.x, -to.z)
			car.rotation.y = lerp_angle(car.rotation.y, want, minf(1.0, dt * 2.0))
	var fwd: Vector3 = Vector3(car.forward().x, 0.0, car.forward().z).normalized()
	var left := Vector3(-fwd.z, 0.0, fwd.x)
	var seat: Vector3 = car.global_position + Vector3.UP * float(cur.get("eye", 1.45)) - fwd * 0.7 + left * 0.45 \
		+ Vector3.UP * sin(t_step * 9.0) * 0.008 * _ride_speed / 9.0
	scene_cam.global_position = seat                     # the back seat, on the footpath side: out of his window
	var look := seat + fwd * 1.6 + left * 2.0 - Vector3.UP * 0.2
	if cur.has("paper"):
		if _ride_paper == null and t_step > p0 and t_step < p0 + p_hold:
			_paper_in_road(fwd, left)
		var k := 0.0
		if _ride_paper:
			k = smoothstep(p0, p0 + 1.2, t_step) * (1.0 - smoothstep(p0 + p_hold - 1.2, p0 + p_hold, t_step))
			var rt := (_ride_paper.global_position - seat).cross(Vector3.UP).normalized()   # (his right: the page
			look = look.lerp(_ride_paper.global_position + Vector3.UP * 0.05 + rt * 0.12, k)   #  between the grille's bars)
			if t_step > p0 + p_hold + 3.0:               # (left behind: gone)
				_paper_gone()
		scene_cam.fov = lerpf(62.0, 33.0, k)
		if _shots != "" and _ride_paper and absf(t_step - (p0 + p_hold * 0.5)) < dt * 0.6:
			_shot()
	scene_cam.look_at(look, Vector3.UP)
	if _shots != "" and int(t_step / 6.0) != int((t_step - dt) / 6.0):   # (testing: the view every 6 s)
		_shot()
	if t_step > secs:
		_paper_gone()
		scene_cam.fov = 62.0
		_window.visible = false
		car.visible = true
		if _ride_snd:
			_ride_snd.queue_free()
			_ride_snd = null
		_clear_cast()
		_cams_back()
		car.freeze = false
		_park = str(cur.get("park", ""))                # (the car's set down there, out of sight, for later)
		_next()


## "wait": somewhere to be until a time ("until": "21:00"): on foot, E sits him down where he is (the kerb, a step)
## and the evening goes by (life.gd sit_wait); already that late, on at once.
func _wait_step() -> void:
	var hm: PackedStringArray = str(cur["until"]).split(":")
	var to := float(hm[0]) * 60.0 + float(hm[1])
	if fines.sim.minute >= to or (fines.sim.minute < 240.0 and to > 720.0):   # (past it, or past midnight)
		_next()
		return
	if _in_task:
		return
	if _skip and t_step > 1.0 and city.walker == null and city.has_method("toggle_on_foot"):
		car.speed = 0.0
		city.toggle_on_foot()
	var e := Input.is_key_pressed(KEY_E)
	if city.walker and ((e and not _e_down) or (_skip and t_step > 1.5)):
		_in_task = true
		await city.life.sit_wait(null, to if not _skip else minf(to, fines.sim.minute + 20.0))
		_in_task = false
		if _skip:
			fines.sim.minute = to
	_e_down = e
	var hint := _off_key() if city.walker == null else ("E: sit and wait" if lang == "en" else "E: உட்கார்ந்து காத்திருங்க")
	goal.text = tr_(cur["goal"]) + "\n" + hint


## "gate": someone won't let him by, and two ways round it, both done, not chosen from a list: take out his wallet
## and hold a note out to them (a "bribe" or more: "sets"["bribe"]); or go to the stall nearby ("cast"'s "seller"),
## buy tea and vadai ("price") and bring them back ("sets"["tea"]). "no_note": {en, ta}: money won't do any more (a
## second night, after he's been treated as a man and not a lock): the wallet only gets that thought, tea is the way.
var _has_tea := false


func _gate() -> void:
	var a: Node3D = cast.get(str(cur["who"]))
	var sl: Node3D = cast.get("seller")
	if a == null or city.walker == null or _in_task:
		return
	var w: Vector3 = city.walker.global_position
	var near_him := w.distance_to(a.global_position) < 2.4
	var near_stall := sl != null and w.distance_to(sl.global_position) < 2.4
	var e := Input.is_key_pressed(KEY_E)
	var pick := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--storychoose="):
			pick = int(arg.get_slice("=", 1))
	if _skip and t_step > 1.0:                           # (testing: 1 the note, 2 the tea)
		if pick != 2 and not cur.has("no_note"):
			_gate_note(int(cur.get("bribe", 300)))
			return
		var to: Node3D = a if _has_tea else sl
		city.walker.global_position = to.global_position + Vector3(1.0, 0.1, 0.0)
		near_him = _has_tea
		near_stall = not _has_tea
		e = true
		_e_down = false
	if e and not _e_down:
		if near_stall and not _has_tea:
			var price := int(cur.get("price", 40))
			if fines.sim.money >= price:
				fines.sim.money -= price
				_has_tea = true
				_play_sfx("clink", -6.0)
				city.hands.items.append({"id": "tea", "kind": "note", "title": {"en": "Tea and vadai", "ta": "டீ, வடை"},
					"body": {"en": "Two glasses of tea, two vadai in newspaper.", "ta": "ரெண்டு கிளாஸ் டீ, பேப்பர்ல ரெண்டு வடை."}})
		elif near_him and _has_tea:
			city.hands.take("tea")
			flags[str(cur["sets"]["tea"])] = true
			print("STORY gate → tea")
			_next()
			return
		elif near_him and cur.has("no_note"):
			_say({"who": "karthik", "en": cur["no_note"]["en"], "ta": cur["no_note"]["ta"]}, false)
			get_tree().create_timer(2.5).timeout.connect(func(): box.visible = false)
		elif near_him:
			city.hands.give({"id": "wallet", "kind": "wallet", "title": {"en": "Wallet", "ta": "பர்ஸ்"}})
			if not city.hands.note_given.is_connected(_gate_note):
				city.hands.note_given.connect(_gate_note)
	_e_down = e
	var hint := ""
	if near_stall and not _has_tea:
		hint = ("E: tea and vadai, ₹%d" if lang == "en" else "E: டீ, வடை, ₹%d") % int(cur.get("price", 40))
	elif near_him and _has_tea:
		hint = "E: give him the tea" if lang == "en" else "E: அவருக்கு டீ குடுங்க"
	elif near_him and not cur.has("no_note"):
		hint = "E: your wallet" if lang == "en" else "E: உங்க பர்ஸ்"
	goal.text = tr_(cur["goal"]) + ("\n" + hint if hint != "" else "")


func _gate_note(amount: int) -> void:
	if str(cur.get("do", "")) != "gate":
		return
	if city.hands.note_given.is_connected(_gate_note):
		city.hands.note_given.disconnect(_gate_note)
	city.hands.take("wallet")
	if amount < int(cur.get("bribe", 300)):              # too little: he pushes it back
		_say({"who": str(cur["who"]), "en": "₹%d? For that you can go home. Go." % amount, "ta": "₹%d-ஆ? அதுக்கு வீட்டுக்கு போ. போ." % amount}, false)
		get_tree().create_timer(2.5).timeout.connect(func(): box.visible = false)
		return
	fines.sim.money -= amount
	flags[str(cur["sets"]["bribe"])] = true
	print("STORY gate → note %d" % amount)
	_next()


## Where a piece of evidence stands, by the court's own points (the "court" step's claims: each point and the
## evidence that answers it): "" (not found), "bought" (paid for: it walks on one leg), "one leg" (honest, but
## nothing else he has answers the same point yet), "two legs" (another honest piece answers it too: a fact needs two
## legs, as Sundaram says), "before the court" (the trial has heard it). The wall stamps its cards with it.
var _claims: Array = []


func evidence_status(tag: String) -> String:
	var e: Dictionary = evidence.get(tag, {})
	if e.is_empty():
		return ""
	if flags.get("court_done", false):
		return "before the court"
	if _claims.is_empty():
		for st in data["steps"]:
			if str(st.get("do", "")) == "court":
				_claims = st.get("claims", [])
	var backed := false
	for c in _claims:
		var ans: Array = c.get("answers", [])
		if not tag in ans:
			continue
		for t2 in ans:
			if str(t2) != tag and evidence.has(str(t2)) and not bool(evidence[str(t2)].get("paid", false)):
				backed = true
	if bool(e.get("paid", false)):
		return "bought, backed" if backed else "bought"
	return "two legs" if backed else "one leg"


## "evidence": the newest recording on his phone with "speaker" in it becomes evidence ("tag", "label"; "label_paid"
## when the flag "paid" is set: a bought word); either way the wall gets his memory of it ("memory": a card).
## The prosecution's six claims (the court step's own), as red cards for the wall.
const Music := preload("res://scripts/audio/music.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
const CLAIM_TITLES := [["9:52 PM: the message from my phone", "இரவு 9:52: என் ஃபோன்ல இருந்து மெசேஜ்"],
	["10:12 PM: the SUV on Lawley Road, a man my size", "இரவு 10:12: லாலி ரோட்டுல எஸ்யூவி, என் உயரத்துல ஒருத்தர்"],
	["Only I drove it, only I knew where the key hung", "நான் மட்டும்தான் ஓட்டினேன், சாவி எங்க இருக்குன்னு எனக்கு மட்டும்தான் தெரியும்"],
	["I withdrew four lakhs that day", "அன்னைக்கு நாலு லட்சம் நான் எடுத்தேன்"],
	["I needed money: Divya's fees", "எனக்கு பணம் தேவை: திவ்யா ஃபீஸ்"],
	["My alibi is only my delivery app", "என் அலிபி என் டெலிவரி ஆப் மட்டும்தான்"]]
## What would answer each claim: a nudge on his wall's red card while it stands (wall.gd), never the evidence itself.
## Before, he learned what he'd missed only from the conviction card, after the trial.
const CLAIM_HINTS := [["Where was my phone at 9:40? Someone at the office building saw who went in.",
		"9:40-க்கு என் ஃபோன் எங்க இருந்தது? ஆஃபீஸ் கட்டடத்துல யார் உள்ள போனாங்கன்னு யாரோ பார்த்திருப்பாங்க."],
	["Was that driver really me? Something that shows how the real one dresses, or where I was.",
		"ஓட்டினது நிஜமா நானா? உண்மையானவன் எப்படி உடுத்துவான், இல்ல நான் எங்க இருந்தேன்னு காட்டுற ஏதாவது."],
	["Who else could have had the key that night? The garage knows who asked for one.",
		"அன்னைக்கு ராத்திரி வேற யார் கிட்ட சாவி இருந்திருக்கலாம்? யார் சாவி கேட்டாங்கன்னு கேரேஜுக்கு தெரியும்."],
	["What was the cash for? Sir would have written it down somewhere.",
		"அந்தப் பணம் எதுக்கு? சார் எங்கயாவது எழுதி வச்சிருப்பார்."],
	["Someone needed money more than me. Who was in debt, and to whom?",
		"என்னை விட வேற ஒருத்தருக்கு பணம் அதிகமா தேவைப்பட்டது. யாருக்கு கடன், யார் கிட்ட?"],
	["Not just my phone: proof that I was at the drops myself. A face, a camera at a door.",
		"ஃபோன் மட்டும் இல்ல, நானே டெலிவரியில இருந்தேன்னு ஆதாரம். ஒரு முகம், ஒரு வாசல் கேமரா."]]


func _claim_cards() -> Array:
	var out := []
	for s in data["steps"]:
		if str(s.get("do", "")) == "court":
			var cl: Array = s.get("claims", [])
			for i in cl.size():
				var t: Array = CLAIM_TITLES[i] if i < CLAIM_TITLES.size() else ["Their claim", "அவங்க குற்றச்சாட்டு"]
				var hn: Array = CLAIM_HINTS[i] if i < CLAIM_HINTS.size() else ["", ""]
				out.append({"id": "claim_%d" % i, "kind": "claim", "title": {"en": "Their claim", "ta": "அவங்க குற்றச்சாட்டு"},
					"body": {"en": t[0], "ta": t[1]}, "answers": cl[i].get("answers", []), "hint": {"en": hn[0], "ta": hn[1]}})
			break
	return out


func _evidence() -> void:
	var who := tr_(data["people"].get(str(cur["speaker"]), {}))
	for ph in city.phone.photos:
		if ph.has("lines") and str(ph.get("tag", "")) == "":
			var has := false
			for ln in ph["lines"]:
				if str(ln[0]) == who:
					has = true
			if has:
				ph["tag"] = str(cur["tag"])
				ph["label"] = cur.get("label_paid", cur["label"]) if flags.get(str(cur.get("paid", "-")), false) else cur["label"]
				print("STORY evidence: recording → %s" % ph["tag"])
				break
	if cur.has("memory"):
		var mem: Dictionary = (cur["memory"] as Dictionary).duplicate()
		mem["tag"] = str(cur["tag"])                     # (the wall stamps it with where it stands: evidence_status)
		wall.add(mem)
	var paid: bool = flags.get(str(cur.get("paid", "-")), false)   # (what was bought walks on one leg: court.gd)
	flags["ev_" + str(cur["tag"])] = "paid" if paid else "yes"
	Sfx.play(self, "clue", null, -8.0)                   # (something found: two soft bell notes, synth.gd)
	var m: Dictionary = cur.get("memory", {})
	evidence[str(cur["tag"])] = {"title": m.get("title", cur.get("label", {})), "body": m.get("body", {}), "paid": paid,
		"doubt": cur.get("doubt", {}), "doubt_unless": cur.get("doubt_unless", [])}   # (a card the other side can pick at, unless backed)
	print("STORY evidence %s%s" % [str(cur["tag"]), " (paid)" if paid else ""])


## "dvr": someone's monitor with a recorder's footage on it (dvr.gd), worked by him: he steps up to it with E, plays
## and scrubs it, and takes pictures of the screen with his phone. The step is done when he steps back with at least
## one picture of it (until then E at "who" opens it again: "(I should have a picture of that.)").
func _photo_hook() -> void:
	if not city.phone.photo_taken.is_connected(_on_photo):
		city.phone.photo_taken.connect(_on_photo)


func _on_photo(tag: String) -> void:
	if doorbell.visible and not city.phone.photos.is_empty():   # a picture of her tablet: that night's clip
		var fd: Dictionary = doorbell.frame_tag()
		city.phone.photos[0]["tag"] = fd["tag"]
		city.phone.photos[0]["label"] = fd["label"]
		flags["doorbell_photo"] = true
		print("STORY photo of the doorbell clip")
	elif dvr.visible and not city.phone.photos.is_empty():   # a picture of the monitor: what's on the screen right now
		var ft: Dictionary = dvr.frame_tag()
		city.phone.photos[0]["tag"] = ft["tag"]
		city.phone.photos[0]["label"] = ft["label"]
		flags["dvr_photo"] = true
		flags[str(ft["tag"])] = true
		if ft.get("card", false):
			flags["dvr_card"] = true
		print("STORY photo of the screen: %s at %s" % [ft["tag"], dvr.hms(dvr.t)])
	elif str(cur.get("do", "")) == "deal" and tag == "qr_" + str(cur["who"]):
		city.phone.photos.pop_front()                   # (a scan, not a picture he keeps)
		_deal_pay()


## "tail": {"gap": metres}: a black sedan that keeps that far behind him along the way he drives, from where he
## starts; when he stops, it stops, and it stays parked there till his next drive.
func _tail_start(spec: Dictionary) -> void:
	var ps := load("res://assets/vehicles/fleet_sedan.glb") as PackedScene
	if ps == null:
		return
	_tail = ps.instantiate() as Node3D
	add_child(_tail)
	_tail_gap = float(spec.get("gap", 24.0))
	_paint(_tail, Color(0.03, 0.03, 0.035))
	var back: Vector3 = car.global_position - car.forward() * _tail_gap
	_crumbs = [back, car.global_position]
	_crumb_d = [0.0, _tail_gap]
	_chase = {}
	if spec.has("chase"):                                # (he can shake it: see _chase_tick)
		_chase = (spec["chase"] as Dictionary).duplicate()
		_chase["d"] = 0.0
		_chase["v"] = maxf(absf(car.speed), 6.0)
		_chase["clear"] = 0.0
		_ensure_lines()
		_sub.text = tr_(_chase["start"])
		_sub.visible = true
		_chase["sub_t"] = 6.0
	_tail_tick()


## Things set out at a place for a scene (a tea stall, a workshop: city_props, in the car's frame), until the next drive.
func _set_props(list: Array) -> void:
	for pr in list:
		var ps := load(str(pr["scene"])) as PackedScene
		if ps == null:
			continue
		var pn := ps.instantiate() as Node3D
		add_child(pn)
		var world: bool = pr.has("world")                # (at a place of its own: the fair on CODISSIA's forecourt)
		var at := Vector3(float(pr["world"][0]), _o.y, float(pr["world"][1])) if world else _w2(pr["pos"])
		var gy: float = city.streamer.height_at(at.x, at.z)
		at.y = (gy if not is_nan(gy) else at.y) + float(pr.get("lift", 0.0))   # (a paved fair over the grass)
		var lk := Vector3(float(pr["look_world"][0]), 0.0, float(pr["look_world"][1])) if world else _w2(pr.get("look", [0.0, 0.0]))
		pn.global_position = at
		pn.rotation.y = atan2(lk.x - at.x, lk.z - at.z) + float(pr.get("turn", 0.0))
		if pr.has("paint"):                              # (a car's body colour: Suresh's black sedan)
			_paint(pn, Color.html(str(pr["paint"])))
		if pr.has("lamp"):                               # (a bulb that is lit: [x, y, z] in the prop, warm)
			var lamp := OmniLight3D.new()
			lamp.position = Vector3(float(pr["lamp"][0]), float(pr["lamp"][1]), float(pr["lamp"][2]))
			lamp.light_color = Color(1.0, 0.78, 0.5)
			lamp.light_energy = float(pr.get("lamp_energy", 2.5))
			lamp.omni_range = float(pr.get("lamp_range", 9.0))
			pn.add_child(lamp)
		_props.append(pn)


## A car's "Paint" surfaces in one colour, glossy.
func _paint(n: Node3D, c: Color) -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = c
	paint.metallic = 0.6
	paint.roughness = 0.25
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		for i in m3.mesh.get_surface_count():
			var mat := m3.get_active_material(i)
			if mat and mat.resource_name == "Paint":
				m3.set_surface_override_material(i, paint)


func _tail_tick() -> void:
	if _tail == null:
		return
	var here: Vector3 = car.global_position
	if here.distance_to(_crumbs[-1]) > 40.0:            # (the car was moved, not driven: it's behind him again)
		_crumbs = [here - car.forward() * _tail_gap, here]
		_crumb_d = [0.0, _tail_gap]
		if not _chase.is_empty():
			_chase["d"] = 0.0
	elif here.distance_to(_crumbs[-1]) > 0.6:
		_crumb_d.append(_crumb_d[-1] + here.distance_to(_crumbs[-1]))
		_crumbs.append(here)
	if not _chase.is_empty():
		_chase_tick(here)
		return
	var left := _tail_gap                                 # walk back along the crumbs from where he is
	var at: Vector3 = _crumbs[0]
	var ahead: Vector3 = _crumbs[min(1, _crumbs.size() - 1)]
	var prev := here
	for i in range(_crumbs.size() - 1, -1, -1):
		var seg := prev.distance_to(_crumbs[i])
		if seg >= left:
			at = prev.lerp(_crumbs[i], left / maxf(seg, 0.001))
			ahead = prev
			break
		left -= seg
		prev = _crumbs[i]
	while _crumbs.size() > 400:
		_crumbs.pop_front()
		_crumb_d.pop_front()
	_tail.global_position = at                           # (on the road where he was: the crumbs carry its height)
	var dir := Vector3(ahead.x - at.x, 0.0, ahead.z - at.z)
	if dir.length() > 0.05:
		_tail.rotation.y = atan2(dir.x, dir.z)


## "chase" on a tail: it drives his way at its own pace, "top" m/s on the straight and down to "turn" in a sharp
## bend (a scooter takes the lanes' corners better than a sedan), never closer than "gap" and never past him. Clear
## of it by more than "lose" metres for "secs" seconds, he has lost it: "flag", and his "lost" thought; it drives
## off. Its distance behind him shows at the top. Testing: --storylose loses it after two seconds.
func _chase_tick(here: Vector3) -> void:
	var dt := get_process_delta_time()
	var total: float = _crumb_d[-1] + here.distance_to(_crumbs[-1])
	var d: float = _chase["d"]
	var a0 := _path_at(d)
	var a1 := _path_at(d + 6.0)
	var a2 := _path_at(d + 12.0)
	var bend := Vector2(a1.x - a0.x, a1.z - a0.z).angle_to(Vector2(a2.x - a1.x, a2.z - a1.z))
	var lim := lerpf(float(_chase.get("top", 19.0)), float(_chase.get("turn", 7.0)), clampf((absf(bend) - 0.25) / 0.6, 0.0, 1.0))
	var target := total - _tail_gap
	var v: float = _chase["v"]
	if d < target:
		v = move_toward(v, lim, 4.0 * dt) if v < lim else move_toward(v, lim, 9.0 * dt)
	else:
		v = minf(v, absf(car.speed))
	d = minf(d + v * dt, target)
	_chase["v"] = v
	_chase["d"] = d
	var behind := total - d
	var lose := float(_chase.get("lose", 100.0))
	_chase["clear"] = (float(_chase["clear"]) + dt) if behind > lose else maxf(0.0, float(_chase["clear"]) - dt * 2.0)
	_chase["sub_t"] = float(_chase.get("sub_t", 0.0)) - dt
	if _sub and float(_chase["sub_t"]) <= 0.0:
		_sub.visible = false
	var gone: bool = float(_chase["clear"]) > float(_chase.get("secs", 4.0)) or d < _crumb_d[0]
	if _skip and "--storylose" in OS.get_cmdline_user_args() and t_step > 2.0:
		gone = true
	if gone:
		flags[str(_chase.get("flag", "tail_lost"))] = true
		print("STORY chase: lost it (%.0f m behind)" % behind)
		_music_piece = ""                                # (shaken off: the chase's piece fades, the street again)
		Music.play(get_tree(), _music_piece, 4.0)
		_ensure_lines()
		_sub.text = tr_(_chase["lost"])
		_sub.visible = true
		_status.visible = false
		_chase = {}
		_tail_end()
		return
	var at := _path_at(d)
	_tail.global_position = at
	var dir := Vector3(a1.x - at.x, 0.0, a1.z - at.z)
	if dir.length() > 0.05:
		_tail.rotation.y = atan2(dir.x, dir.z)
	_ensure_lines()
	_status.text = ("Black sedan: %d m behind" if lang == "en" else "கருப்பு செடான்: %d மீ பின்னாடி") % int(behind)
	_status.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6) if behind > lose else Color(1.0, 0.55, 0.45))
	_status.visible = true


## The point "dist" metres along the way he drove (past the last crumb: towards where he is now).
func _path_at(dist: float) -> Vector3:
	var n := _crumbs.size()
	if dist >= _crumb_d[n - 1]:
		var here: Vector3 = car.global_position
		var seg := here.distance_to(_crumbs[n - 1])
		return _crumbs[n - 1].lerp(here, clampf((dist - _crumb_d[n - 1]) / maxf(seg, 0.001), 0.0, 1.0))
	var lo := 0
	var hi := n - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if _crumb_d[mid] <= dist:
			lo = mid
		else:
			hi = mid
	var span := maxf(_crumb_d[hi] - _crumb_d[lo], 0.001)
	return _crumbs[lo].lerp(_crumbs[hi], clampf((dist - _crumb_d[lo]) / span, 0.0, 1.0))


func _tail_end() -> void:
	if _tail:
		_tail.queue_free()
	_tail = null
	_crumbs.clear()
	_crumb_d.clear()


## The doorbell in Ashwin's door frame, beside him, looking at whoever is at the door (Karthik): a few seconds of
## him, and the clock (doorbell.gd keeps it for E05).
func _doorbell_capture() -> void:
	var a: Node3D = cast.get("ashwin")
	var w = city.walker
	if a == null or w == null:
		return
	var to_him: Vector3 = w.global_position - a.global_position
	to_him.y = 0.0
	if to_him.length() < 0.2:
		return
	var side := to_him.normalized().cross(Vector3.UP)
	var from: Vector3 = a.global_position + side * 0.8 + to_him.normalized() * 0.1 + Vector3.UP * 1.65
	if w.model:
		w.model.visible = true                           # (his body, for the camera, even in his own eyes)
	await doorbell.capture(self, get_viewport().world_3d, from, w.global_position + Vector3.UP * 1.1, fines.sim.minute, fines.sim.day)
	if w.model and is_instance_valid(w):
		w.model.visible = w.third_person


## "snapshot": a family photo, taken in the room he's in (an album's picture: "group" stood in a row before the room's
## wide camera, facing it), warm and faded like an old print, then put in his hands ("item": a photo) to look at.
func _snapshot() -> void:
	var cm := room.find_child("Cam_wide", true, false) as Node3D if room else null
	var lk := room.find_child("Look_wide", true, false) as Node3D if room else null
	if cm == null or lk == null:
		_snap_ready = true
		return
	var flat := Vector3(lk.global_position.x - cm.global_position.x, 0.0, lk.global_position.z - cm.global_position.z)
	var floor_y: float = _mark("karthik").global_position.y if _mark("karthik") else lk.global_position.y - 1.0
	var mid := Vector3(cm.global_position.x, floor_y, cm.global_position.z) + flat.normalized() * minf(flat.length() * 0.55, 2.3)
	var side := flat.normalized().cross(Vector3.UP)
	mid -= side * 0.5                                    # (clear of the plastic chairs in the middle of the room)
	var group: Array = cur.get("group", [])
	var spec := {}
	for k in group:
		spec[k] = {}
	_cast(spec)
	for i in group.size():
		var a: Node3D = cast[group[i]]
		a.floor_y = floor_y
		var at := mid + side * (float(i) - (group.size() - 1) * 0.5) * 0.62
		a.place(at, Vector3(cm.global_position.x, floor_y, cm.global_position.z))
		a.play("Idle")
	var w = city.walker
	var shown: bool = w != null and w.model != null and w.model.visible
	if shown:
		w.model.visible = false
	var vp := SubViewport.new()
	vp.size = Vector2i(720, 480)
	vp.world_3d = get_viewport().world_3d
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var cam := Camera3D.new()
	cam.fov = 48.0
	vp.add_child(cam)
	var from := Vector3(cm.global_position.x, floor_y + 1.45, cm.global_position.z) + flat.normalized() * 0.1
	cam.global_transform = Transform3D(Basis.looking_at(mid + Vector3.UP * 1.2 - from, Vector3.UP), from)
	cam.make_current()
	for i in 4:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	if shown and is_instance_valid(w):
		w.model.visible = true
	for k in group:
		cast[k].visible = false
	for y in img.get_height():                           # an old print: warm, faded, the corners darker
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			var dx := (x / float(img.get_width())) - 0.5
			var dy := (y / float(img.get_height())) - 0.5
			var v := 1.0 - 0.7 * (dx * dx + dy * dy)
			c = Color(c.r * 0.88 + 0.1, c.g * 0.8 + 0.08, c.b * 0.62 + 0.06) * v
			img.set_pixel(x, y, c)
	var item: Dictionary = cur["item"].duplicate()
	item["tex"] = ImageTexture.create_from_image(img)
	city.hands.give(item)
	if city.walker:
		city.walker.active = false
	_snap_ready = true
	t_step = 0.0
	print("STORY snapshot: %s" % str(group))
	if _skip:
		await get_tree().create_timer(0.6).timeout
		_shot()


## "doorbell": she holds out her tablet with the app open on that night's clip; he can take a picture of it (P on his
## phone's camera); Enter gives it back.
func _doorbell_open() -> void:
	if city.walker:
		city.walker.active = false
	_in_task = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	doorbell.open(lang)
	if _skip:                                           # (testing: a picture of it, then back)
		await get_tree().create_timer(1.2).timeout
		_shot()
		await city.phone._take_photo()
		await get_tree().create_timer(0.4).timeout
		doorbell.close()


func _doorbell_closed() -> void:
	if str(cur.get("do", "")) != "doorbell":
		return
	_in_task = false
	if city.walker:
		city.walker.active = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_next()


## A checkpoint: a step Continue can start from in the middle of a day (the user, 2026-12-24: after picking up
## Raghavan, after a task, go on from there). By rule: every drive and delivery shift (he's at the wheel, nothing
## half done, the room left), and a room scene straight after a drive (arrived: the bank, the office, the station,
## home). A step's own "checkpoint": true / false says otherwise.
func _checkpoint() -> bool:
	if cur.has("checkpoint"):
		return bool(cur["checkpoint"])
	var what := str(cur.get("do", ""))
	if what in ["drive", "gigs"]:
		return true
	if not (what in ["home", "dealer"] and cur.has("room")):
		return false
	var i := step - 1                                   # (the passenger's or customer's word on the ride in between)
	while i > 0 and str(data["steps"][i].get("do", "")) in ["comfort_verdict", "deliver_verdict"]:
		i -= 1
	return i >= 0 and str(data["steps"][i].get("do", "")) == "drive"


## The story's own save, each morning and at each checkpoint (mid_day): where it is, what he found, his money and
## his bail (story mode doesn't touch the free roam's save file); at a checkpoint also what he's on and where, what
## he left parked, the weather, how worn he is. A morning is kept apart too (MORNING), its pictures beside it.
## His body as it is now into the saved story, nothing else of it touched: out of hospital (hospital.gd), seen to,
## so a Continue from the last checkpoint doesn't have him at no health and send him back in (the user, 2026-12-30).
func note_health() -> void:
	if _skip or not FileAccess.file_exists(SAVE) or city.life == null:
		return
	for a in OS.get_cmdline_user_args():                 # (a test begun at some step: never over his save)
		if a.begins_with("--storyfrom=") or a.begins_with("--mechanictest"):
			return
	var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if not (d is Dictionary):
		return
	d["hurt"] = city.life.hurt
	d["stress"] = city.life.stress
	if d.get("car") is Dictionary and car and is_instance_valid(car):   # (his vehicle where it's been brought to, the
		(d["car"] as Dictionary)["at"] = [car.global_position.x, car.global_position.z, car.forward().x, car.forward().z]
		# and him outside its door (still in the ward now): Continue had him back where he'd been before he went
		# down, kilometres from the vehicle (the user, 2027-01-02: "where is my parked vehicle?")
		var dr = city.get("doors")
		if dr != null and not (dr.inside as Dictionary).is_empty():
			var dp: Vector3 = dr.inside["pos"]
			var out: Vector3 = dr.inside["out"]
			var es: Vector3 = dr.exit_spot(dp, out)
			var w := es if es != Vector3.INF else dp + out * 2.0
			var lk := w + out * 5.0
			(d["car"] as Dictionary)["foot"] = [w.x, w.y if es != Vector3.INF else dp.y, w.z, lk.x, lk.z]
		# hospital's parking: the checkpoint had it where he went down, and Continue put it back there, kilometres
		# off, the user 2026-12-31: "better keep my vehicle in the hospital parking itself")
	var fa := FileAccess.open(SAVE, FileAccess.WRITE)
	if fa:
		fa.store_string(JSON.stringify(d))
		print("STORY save: his health noted (hurt %.0f)" % city.life.hurt)


func _story_save(mid_day := false) -> void:
	if not "--storysave" in OS.get_cmdline_user_args():
		if _skip:
			return
		for a in OS.get_cmdline_user_args():             # (a test begun at some step, or of the mechanic: never over his save)
			if a.begins_with("--storyfrom=") or a.begins_with("--mechanictest"):
				return
	if city.money:
		city.money._save()
	if city.bail:
		city.bail._save()
	if city.get("garage") != null:                     # (what he owns, as it is now: into the save data first)
		city.garage.save()
	var pdir := PHOTO_DIR if mid_day else PHOTO_DIR.path_join("morning")   # (a checkpoint's don't overwrite a morning's)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(pdir))
	var strip := func(arr: Array, what: String) -> Array:   # (pictures don't go in a text file: each beside it, as a
		var out := []                                       #  PNG, its path in the save)
		for i in arr.size():
			var c: Dictionary = (arr[i] as Dictionary).duplicate()
			if c.get("tex") is Texture2D:
				var path := pdir.path_join("%s_%d.png" % [what, i])
				var tx := c["tex"] as Texture2D            # (written already, as this file: not again at every drive)
				if str(tx.get_meta("saved_as", "")) != path or not FileAccess.file_exists(path):
					tx.get_image().save_png(ProjectSettings.globalize_path(path))
					tx.set_meta("saved_as", path)
				c["tex_path"] = path
			c.erase("tex")
			out.append(c)
		return out
	var pins := {}
	for k in wall.state["pins"]:
		var v: Vector2 = wall.state["pins"][k]
		pins[k] = [v.x, v.y]
	var d := {"step": step, "step_sig": _step_sig(step), "day": fines.sim.day, "minute": fines.sim.minute, "money": fines.sim.money, "lang": lang,
		"flags": flags, "evidence": evidence, "accounts": city.fines._save_data.get("accounts", {}),
		"bail": city.fines._save_data.get("bail", {}), "stress": city.life.stress if city.life else 0.0,
		"goods": city.fines._save_data.get("goods", {}), "hurt": city.life.hurt if city.life else 0.0,
		"contacts": city.phone.contacts, "pins": city.phone.pins, "notes": city.phone.notes,
		"items": strip.call(city.hands.items, "item"), "wall": strip.call(wall.pool, "wall"), "wall_pins": pins, "threads": wall.state["threads"],
		"photos": strip.call(city.phone.photos, "photo"),
		"standing": standing.save(), "moved": moved, "version": 3,
		"chapter": chapter_path, "garage": city.fines._save_data.get("garage", {})}
	d["challans"] = fines.challans
	if city.life:
		d["energy"] = city.life.energy
		d["tiredness"] = city.life.tiredness
	if mid_day:
		d["checkpoint"] = true
		d["car"] = {"kind": str(car.vehicle), "at": [car.global_position.x, car.global_position.z, car.forward().x, car.forward().z]}
		if city.walker:                                 # (on foot by it, as he was: walking up to sir's SUV)
			var w: Vector3 = city.walker.global_position
			var lk: Vector3 = w - city.walker.global_basis.z * 5.0
			d["car"]["foot"] = [w.x, w.y, w.z, lk.x, lk.z]
		if _parked_copy and is_instance_valid(_parked_copy) and not _copy_at.is_empty():
			d["parked"] = {"kind": _copy_kind, "at": _copy_at}
		d["weather"] = str(city.weather.story_weather) if city.get("weather") else "clear"
		d["day_top"] = day_top
		d["outfit"] = _outfit
	var text := JSON.stringify(d)
	for path in ([SAVE] if mid_day else [SAVE, MORNING]):
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f:
			f.store_string(text)
	print("STORY saved at step %d (day %d)%s" % [step, fines.sim.day, " checkpoint: %s, %s" % [str(cur.get("do", "")),
		str(car.vehicle)] if mid_day else ""])
	if "--savecheck" in OS.get_cmdline_user_args():
		print("SAVECHECK saved  " + _fingerprint())


## The save Continue reads: the last morning's after a conviction (the "retry" step), else the latest.
## (testing: --storyretry, as a conviction would)
func _save_path() -> String:
	if (Engine.has_meta("story_retry") or "--storyretry" in OS.get_cmdline_user_args()) and FileAccess.file_exists(MORNING):
		return MORNING
	return SAVE


## A drive that begins at his house (the steps before it, past the talk, a morning at home): its vehicle stands by
## the house. If it's elsewhere, there it is put (and whatever was left parked elsewhere is his own again).
func _from_home_drive(i: int) -> bool:
	if i < 0 or i >= data["steps"].size() or str(data["steps"][i].get("do", "")) != "drive":
		return false
	var j := i - 1
	while j >= 0 and str(data["steps"][j].get("do", "")) in ["talk", "message", "call", "news", "card", "note", "contact", "pin", "choose"]:
		j -= 1
	if j < 0 or str(data["steps"][j].get("do", "")) != "home" or str(data["steps"][j].get("room", "")) != "home":
		return false
	var hk := str(data["steps"][j].get("at", data["spawn"]))
	if not data["places"].has(hk) or not data["places"][hk].has("park"):
		return false
	var h := place_pos(hk)
	if Vector2(car.global_position.x - h.x, car.global_position.z - h.z).length() > 90.0:
		_start_at(data["places"][hk]["park"])
		print("STORY continued: the %s brought home for the ride from the house" % str(car.vehicle))
	return true


## The middle of a day, as a checkpoint left it: on what he was riding, where it stood (the city loaded the world
## there: spawn_point), what he'd left parked, the sky, how worn he was, the fines unpaid. He's at the wheel: the step
## itself then puts him where it begins (sir's SUV in the porch, a room he walks into).
func _load_checkpoint(d: Dictionary) -> void:
	var c: Dictionary = d.get("car", {})
	if c.has("kind") and str(c["kind"]) != "" and car.vehicle != str(c["kind"]):
		car.configure(str(c["kind"]), _owned_paint(str(c["kind"])))
	if c.has("at"):
		_start_at(c["at"])
	var pk: Dictionary = d.get("parked", {})
	if _from_home_drive(int(d.get("step", -1))):         # (a ride from the house: his vehicle by the house, whatever an
		pk = {}                                          #  older save had — the office, the user 2026-12-26: Day 25 began
	elif pk.has("kind") and pk.has("at"):                #  at Raghavan sir's office)
		_copy_parked(str(pk["kind"]), pk["at"])
	if d.has("weather") and city.get("weather"):
		city.weather.set_weather(str(d["weather"]))
	day_top = str(d.get("day_top", ""))
	_outfit = d.get("outfit", {}) if d.get("outfit") is Dictionary else {}
	if city.life:
		city.life._clock = city.life._clock_now()          # (the load isn't hours awake)
	if c.get("foot") is Array and city.has_method("leave_on_foot"):   # (he'd got off: on foot beside it again)
		var ft: Array = c["foot"]
		var gy: float = city.streamer.height_at(float(ft[0]), float(ft[2]))   # (on the ground there, now it's loaded)
		var y := maxf(gy, float(ft[1]) - 0.4) if not is_nan(gy) else float(ft[1])
		if not is_nan(gy) and gy > float(ft[1]) + 0.8:  # (well above where he stood: a roof over him, the porch at
			y = float(ft[1]) + 0.05                      #  sir's house (the user, 2027-01-01: stood on top of it))
		city.leave_on_foot(Vector3(float(ft[0]), y, float(ft[2])), Vector3(float(ft[3]), y, float(ft[4])))
		if is_nan(gy) and city.walker:                  # (the ground there not in yet: he'd fall through it, the user
			_hold_till_ground(city.walker)              #  2026-12-30's "floating" under the city)
	_sir_suv()
	if city.walker and "--footcheck" in OS.get_cmdline_user_args():   # (testing: where he stands once it's all in)
		get_tree().create_timer(12.0).timeout.connect(func(): if city.walker: print("FOOTCHECK ", city.walker.global_position))
	print("STORY checkpoint: %s the %s, parked %s, %s" % ["on foot by" if city.walker else "on", str(car.vehicle), str(pk.get("kind", "nothing")),
		str(d.get("weather", ""))])


## Held where he's put (no physics) until the city's ground under him has loaded, then set on it; 20 s at most.
func _hold_till_ground(w: CharacterBody3D) -> void:
	w.set_physics_process(false)
	var at := w.global_position
	for i in 80:
		await get_tree().create_timer(0.25).timeout
		if not is_instance_valid(w):
			return
		var gy: float = city.streamer.height_at(at.x, at.z)
		if not is_nan(gy):
			var y: float = city.streamer.ground_near(at.x, at.y, at.z, 0.7, 6.0)   # (from his knees down: from 5 m up it
			#  found the porch roof over him at sir's house, and he stood on top of it: the user, 2027-01-01)
			w.global_position = Vector3(at.x, (y if not is_nan(y) else gy) + 0.3, at.z)
			w.velocity = Vector3.ZERO
			w.reset_physics_interpolation()
			print("STORY on foot: held %.1f s till the ground was in, set on it at y %.1f" % [(i + 1) * 0.25, w.global_position.y])
			break
	w.set_physics_process(true)


## His other vehicle, standing where he left it (a checkpoint continued: the scooter at sir's gate while he drives
## the SUV), as _park_copy leaves one.
func _copy_parked(kind: String, at: Array) -> void:
	var spec: Dictionary = car.SPECS.get(kind, {})
	var ps := load(str(spec.get("glb", ""))) as PackedScene if spec.has("glb") else null
	if ps == null:
		return
	if _parked_copy and is_instance_valid(_parked_copy):
		_parked_copy.queue_free()
	var x := float(at[0])
	var z := float(at[1])
	var g: float = city.streamer.height_at(x, z)
	_parked_copy = ps.instantiate() as Node3D
	add_child(_parked_copy)
	var f := Vector3(float(at[2]), 0.0, float(at[3])).normalized()
	var body := Basis.looking_at(-f, Vector3.UP)          # (the body along +Z; its glb's nose +X, turned a quarter)
	_parked_copy.global_transform = Transform3D(body * Basis(Vector3.UP, -PI / 2.0), Vector3(x, g if not is_nan(g) else 0.0, z))
	_copy_at = at
	_copy_kind = kind
	print("STORY parked %s at %.1f, %.1f (continued)" % [kind, x, z])


## A step's fingerprint (its contents), saved with its number: when steps are added or taken out before it, a save
## still finds its place.
func _step_sig(i: int) -> String:
	var steps: Array = data["steps"]
	return str(JSON.stringify(steps[i]).hash()) if i >= 0 and i < steps.size() else ""


func _find_step(i: int, sig: String) -> int:
	if sig == "" or _step_sig(i) == sig:
		return i
	for off in range(1, 200):                           # (the nearest step that is the same step)
		for j in [i + off, i - off]:
			if _step_sig(j) == sig:
				print("STORY save: step %d is now step %d (the story changed)" % [i, j])
				return j
	push_warning("STORY save: step %d not found by its contents; resuming at its number" % i)
	return i


## (testing) What a save holds, in one line: printed after saving and after loading, to compare (--savecheck).
func _fingerprint() -> String:
	var fl: Array = flags.keys()
	fl.sort()
	var ev: Array = evidence.keys()
	ev.sort()
	var wp: Array = wall.pool.map(func(p): return str(p["id"]))
	wp.sort()
	var gv: Array = city.garage.vehicles.map(func(v): return "%s:%.0f" % [v["id"], float(v.get("condition", 100))]) if city.get("garage") else []
	return "day %d %.0fmin money %d · %d flags #%d · evidence %s · wall %d cards #%d, %d pins, %d threads · contacts %d · phone pins %d · notes %d · items %d · photos %d · garage %s · owes_bala %d · stress %.0f" % [
		fines.sim.day, fines.sim.minute, fines.sim.money, fl.size(), str(fl).hash() % 100000, str(ev), wp.size(), str(wp).hash() % 100000,
		wall.state["pins"].size(), wall.state["threads"].size(), city.phone.contacts.size(), city.phone.pins.size(),
		city.phone.notes.size(), city.hands.items.size(), city.phone.photos.size(), str(gv),
		int(city.money.owes_bala) if city.money else -1, city.life.stress if city.life else -1.0] \
		+ " · on %s at %.0f,%.0f · weather %s · energy %.0f tired %.0f · challans %d" % [str(car.vehicle), car.global_position.x,
		car.global_position.z, str(city.weather.story_weather) if city.get("weather") else "-", city.life.energy if city.life else -1.0,
		city.life.tiredness if city.life else -1.0, fines.challans.size()]


func _story_load() -> void:
	var path := _save_path()
	if Engine.has_meta("story_retry"):
		Engine.remove_meta("story_retry")
	if not FileAccess.file_exists(path):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary:
		return
	_just_loaded = true
	var ch := str(d.get("chapter", CHAPTER))             # (version 3: the chapter it was in; older saves: the slice)
	if ch != chapter_path and FileAccess.file_exists(ch):
		load_chapter(ch)
	step = _find_step(int(d["step"]), str(d.get("step_sig", ""))) - 1
	fines.sim.day = int(d.get("day", 1))
	fines.sim.minute = float(d.get("minute", 420.0))
	fines.sim.money = int(d.get("money", 0))
	lang = str(d.get("lang", lang))
	flags = d.get("flags", {})
	evidence = d.get("evidence", {})
	moved = d.get("moved", {})
	if city.money:
		city.money.load_state(d.get("accounts", {}))
	if d.get("garage") is Dictionary and not (d["garage"] as Dictionary).is_empty() and city.get("garage") != null:
		city.fines._save_data["garage"] = d["garage"]       # (what he owns and owes, as it was: the dealership's branch)
		city.garage.load_state(d["garage"])
		print("STORY continued: garage %s" % str(city.garage.vehicles.map(func(v): return "%s %s cond %.0f engine %.1f" % [v["id"], v["kind"],
			float(v.get("condition", 100.0)), float(v.get("engine_k", 1.0))])))
	if city.bail:
		city.bail.load_state(d.get("bail", {}))
	if city.life:
		city.life.stress = float(d.get("stress", 0.0))
		city.life.hurt = float(d.get("hurt", 0.0))
	if d.get("goods") is Dictionary:                    # (his bag, as it was that morning)
		city.fines._save_data["goods"] = d["goods"]
	for c in d.get("contacts", []):
		city.phone.add_contact(c)
	for pn in d.get("pins", []):
		city.phone.pin(str(pn["place"]), pn.get("label", {}))
	city.phone.notes = d.get("notes", [])
	var with_tex := func(it: Dictionary) -> Dictionary:    # (a picture saved beside the save: back as a texture)
		if it.has("tex_path") and FileAccess.file_exists(str(it["tex_path"])):
			var img := Image.load_from_file(ProjectSettings.globalize_path(str(it["tex_path"])))
			if img:
				it["tex"] = ImageTexture.create_from_image(img)
		return it
	for it in d.get("items", []):
		city.hands.items.append(with_tex.call(it))
	for it in d.get("wall", []):
		wall.add(with_tex.call(it))
	city.phone.photos.clear()                            # (his recordings and pictures: evidence, Sekar's word...)
	for it in d.get("photos", []):
		city.phone.photos.append(with_tex.call(it))
	for k in d.get("wall_pins", {}):
		var v: Array = d["wall_pins"][k]
		wall.state["pins"][k] = Vector2(float(v[0]), float(v[1]))
	wall.state["threads"] = d.get("threads", [])
	standing.city = city
	standing.load(d.get("standing", {}), flags)             # (a save from before standing: rebuilt from its flags)
	if d.get("challans") is Array:                      # (the fines unpaid, as fines.gd loads them)
		fines.challans = (d["challans"] as Array).filter(func(c): return c is Dictionary)
	if city.life:
		city.life.energy = float(d.get("energy", city.life.energy))
		city.life.tiredness = float(d.get("tiredness", city.life.tiredness))
	if d.get("checkpoint", false):
		_load_checkpoint(d)
	elif not (_skip and not "--storysave" in OS.get_cmdline_user_args()):   # a morning: the latest and the morning
		var text := FileAccess.get_file_as_string(path)                     # both (a save from before MORNING; after a
		for p in [SAVE, MORNING]:                                           # retry, not the court's door again)
			if p != path:
				var fw := FileAccess.open(p, FileAccess.WRITE)
				if fw:
					fw.store_string(text)
	print("STORY continued at step %d (day %d)%s" % [int(d["step"]), fines.sim.day, " from a checkpoint" if d.get("checkpoint", false) else ""])
	if "--savecheck" in OS.get_cmdline_user_args():
		print("SAVECHECK loaded " + _fingerprint())


## What he did, counted (standing.gd): the flags that came true since the last step move suspicion, reputation and
## trust; a value crossing its mark sends its notice (a text, as people send them).
func _settle() -> void:
	standing.city = city
	for n in standing.settle(flags):
		city.phone.message(n["from"], n["text"])
		print("STANDING notice (%s %s): %s" % [str(n["value"]), str(n["at"]), str(n["text"]["en"]).left(50)])
	if "--storystanding" in OS.get_cmdline_user_args():
		print("STANDING now: " + standing.summary())


var _court_had: Array = []                 # the evidence tags he had in court
var _court_claims: Array = []              # the prosecution's points (each with the tags that answer it)


## An evidence tag's name for the player (its label in the story; the lobby camera and rider app are made in code).
func _ev_name(tag: String) -> Dictionary:
	match tag:
		"E07":
			return {"en": "The lobby camera at the office (from Kathir, 9:39-9:58)", "ta": "ஆஃபீஸ் லாபி கேமரா (கதிர் கிட்ட, 9:39-9:58)"}
		"E04":
			return {"en": "The rider app's trip record", "ta": "ரைடர் ஆப் பயண பதிவு"}
	for s in data["steps"]:
		if str(s.get("do", "")) == "evidence" and str(s.get("tag", "")) == tag:
			return s.get("label", s.get("memory", {}).get("title", {"en": tag}))
	return {"en": tag, "ta": tag}


func _court_done(result: Dictionary) -> void:
	if str(cur.get("do", "")) != "court":
		return
	_in_task = false
	flags["court_points"] = int(result["won"])
	flags["court_won"] = int(result["won"]) * 2 > int(result["of"])
	# the critical evidence irrecoverably lost: almost nothing answered and the ledger taken (Pandi's paid word
	# alone doesn't hold): the one ending that convicts him (docs/OPEN_WORLD_PLAN_2026-11-14.md phase 9)
	flags["convicted"] = int(result["won"]) <= 1 and not evidence.has("E15")
	# what would have cleared him, this time: the ledger if it's gone, and for each point he had nothing to answer
	# with, the evidence that answers it (the conviction card names them: not the same line for everyone)
	var missed: Array = []
	if not evidence.has("E15"):
		missed.append("E15")
	for c in _court_claims:
		var answered := false
		for tg in c["answers"]:
			if str(tg) in _court_had or str(tg) in missed:   # (already named: the ledger's own point)
				answered = true
		if not answered:
			for tg in c["answers"]:
				if not str(tg) in missed and not str(tg).ends_with("T") and not str(tg).ends_with("L"):
					missed.append(str(tg))
					break
	flags["court_missed"] = missed
	flags["court_done"] = true                       # (the wall's cards: "before the court")
	print("STORY court: %d of %d points%s" % [result["won"], result["of"], " (convicted)" if flags["convicted"] else ""])
	_next()


## "dial": done when he calls "who" from his contacts (phone.gd's dialled, after it rings out).
func _on_dial(c: Dictionary) -> void:
	if str(cur.get("do", "")) != "dial" or str(c.get("id", "")) != str(cur["who"]):
		return
	print("STORY dialled %s" % str(c.get("id", "")))
	_next()


## "news": what the city is told about sir's death (news.gd): "medium" radio / tv / paper, its words in the step. He
## listens or reads; E reads on, and at the end he's back where he was.
func _news_open() -> void:
	_in_task = true
	if cur.get("in_room", false) and room != null:      # (at home: the radio in the kitchen, the TV in the hall)
		if _news_room == null:
			_news_room = NewsRoom.new()
			_news_room.name = "NewsRoom"
			add_child(_news_room)
		_news_room.open(self, cur)
		return
	if city.walker:
		city.walker.active = false
	news.open(cur, lang)
	if _skip:                                           # (testing: a look at it, a picture, on)
		await get_tree().create_timer(2.6).timeout
		if news.medium == "tv":
			news.line_i = 1
			await get_tree().create_timer(0.4).timeout
		_shot()
		await get_tree().create_timer(0.3).timeout
		if news.visible:
			news.close()
			news.closed.emit()


func _news_closed() -> void:
	if str(cur.get("do", "")) != "news":
		return
	_in_task = false
	if city.walker:
		city.walker.active = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_next()


func _dvr_open() -> void:
	if city.walker:
		city.walker.active = false
	_in_task = true
	dvr.open(lang)
	if _skip:                                           # (testing: 9:39 he comes in, a picture; 9:58 he leaves, another; then back)
		dvr.t = 21.0 * 3600 + 2393.0
		dvr.playing = false
		await get_tree().create_timer(0.5).timeout
		await city.phone._take_photo()
		dvr.t = 21.0 * 3600 + 3494.0
		await get_tree().create_timer(0.5).timeout
		await city.phone._take_photo()
		_shot()
		dvr.close()
		dvr.closed.emit()


func _dvr_closed() -> void:
	if str(cur.get("do", "")) != "dvr":
		return
	_in_task = false
	if city.walker:
		city.walker.active = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if flags.get("dvr_photo", false):
		_next()
		return
	_say({"who": "karthik", "en": "(I should have a picture of that. On my phone.)", "ta": "(அத ஒரு படம் எடுத்திருக்கணும். என் ஃபோன்ல.)"}, false)
	get_tree().create_timer(3.0).timeout.connect(func(): box.visible = false)


func _dvr_step() -> void:
	if _in_task or dvr.visible:
		return
	var a: Node3D = cast.get(str(cur["who"]))
	var near: bool = city.walker != null and a != null and city.walker.global_position.distance_to(a.global_position) < 2.6
	var e := Input.is_key_pressed(KEY_E)
	if near and e and not _e_down:
		_dvr_open()
	_e_down = e
	goal.text = tr_(cur["goal"]) + ("\n" + ("E: his screen" if lang == "en" else "E: அவர் ஸ்கிரீன்") if near else "")


## "deal": he wants money for it ("price"), by UPI: the QR code on his counter ("qr": where, in the scene frame), which
## Karthik's phone camera scans (P, the camera, a picture of the code) and the money goes; "sets"["paid"]. Or he walks
## away ("away" metres, or onto his scooter): "sets"["walked"]. Short of money, the payment fails and the code stays.
var _qr: Node3D


func _deal_start() -> void:
	_anchor()
	_cast(cur.get("cast", {}))
	if _qr == null:
		_qr = Node3D.new()
		add_child(_qr)
		var stand := MeshInstance3D.new()                # a printed QR on a little acrylic stand
		var qm := QuadMesh.new()
		qm.size = Vector2(0.22, 0.28)
		stand.mesh = qm
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = _qr_texture()
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		stand.material_override = mat
		stand.position = Vector3(0, 1.15, 0)
		_qr.add_child(stand)
		var leg := MeshInstance3D.new()                  # (on a stool by his shutter, at a hand's height)
		var bm := BoxMesh.new()
		bm.size = Vector3(0.4, 1.0, 0.4)
		leg.mesh = bm
		leg.position = Vector3(0, 0.5, 0)
		_qr.add_child(leg)
	_qr.visible = true
	var qm: Node3D = _mark(str(cur["qr_mark"])) if cur.has("qr_mark") and room != null else null
	if qm:                                               # (on his counter: the stand only, no stool)
		_qr.global_position = qm.global_position + Vector3.UP * 0.05
		_qr.get_child(0).position = Vector3(0, 0.13, 0)
		_qr.get_child(1).visible = false
	else:
		var at := _w2(cur.get("qr", [-3.0, 2.0]))
		var g: float = city.streamer.height_at(at.x, at.z)
		_qr.global_position = Vector3(at.x, g if not is_nan(g) else _o.y, at.z)
		_qr.get_child(0).position = Vector3(0, 1.15, 0)
		_qr.get_child(1).visible = true
	var a: Node3D = cast.get(str(cur["who"]))
	if a:
		_qr.look_at(Vector3(a.global_position.x, _qr.global_position.y, a.global_position.z), Vector3.UP)   # (its face, +z, to the customer)
	city.phone.target(_qr.get_child(0), "qr_" + str(cur["who"]), {"en": "QR", "ta": "QR"}, 3.0)
	if _skip:
		var pick := 1
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--storychoose="):
				pick = int(arg.get_slice("=", 1))
		var price := int(cur.get("price", 0))          # (read now: by the time the wait's over, cur may be the next step)
		await get_tree().create_timer(1.0).timeout
		if pick == 1 and city.money and city.money.frozen and fines.sim.money >= price:
			_deal_note(price)                            # (frozen: the cash, at once)
		elif pick == 1 and str(cur.get("do", "")) == "deal":   # (still the deal after the wait: not the next step's)
			_deal_pay()
		if str(cur.get("do", "")) == "deal":
			_deal_end("walked")


func _deal() -> void:
	var a: Node3D = cast.get(str(cur["who"]))
	if a == null:
		return
	var door: Node3D = _mark("door") if room != null else null
	if city.walker == null or city.walker.global_position.distance_to(a.global_position) > float(cur.get("away", 18.0)) \
			or (door != null and city.walker.global_position.distance_to(door.global_position) < 1.0):   # (out of his shop)
		if t_step > 1.0:
			_deal_end("walked")
		return
	var near: bool = city.walker.global_position.distance_to(_qr.global_position) < 3.0
	var hint := ("P: your phone, the camera: scan the QR (₹%d)" if lang == "en" else "P: உங்க ஃபோன், கேமரா: QR ஸ்கேன் (₹%d)") % int(cur["price"])
	var cash_ok: bool = city.money != null and city.money.frozen
	if cash_ok and city.walker.global_position.distance_to(a.global_position) < 2.6:
		hint = ("E: your wallet (₹%d of ₹%d in his hand)" if lang == "en" else "E: உங்க பர்ஸ் (₹%d / ₹%d அவர் கையில)") % [_cash_in, int(cur["price"])]
		var e := Input.is_key_pressed(KEY_E)
		if e and not _e_down and not city.hands.is_busy():
			city.hands.give({"id": "wallet", "kind": "wallet", "title": {"en": "Wallet", "ta": "பர்ஸ்"}})
			if not city.hands.note_given.is_connected(_deal_note):
				city.hands.note_given.connect(_deal_note)
		_e_down = e
	goal.text = tr_(cur["goal"]) + ("\n" + hint if near or cash_ok else "")


## Cash for the deal, a note at a time; what's held out stays with him until it's all there (then it's paid).
var _cash_in := 0


func _deal_note(amount: int) -> void:
	if str(cur.get("do", "")) != "deal":
		return
	fines.sim.money -= amount
	_cash_in += amount
	if _cash_in >= int(cur["price"]):
		_cash_in = 0
		if city.hands.note_given.is_connected(_deal_note):
			city.hands.note_given.disconnect(_deal_note)
		_play_sfx("clink", -6.0)
		_deal_end("paid")
	elif fines.sim.money <= 0:                          # all he had: he takes it back
		fines.sim.money += _cash_in
		_say({"who": str(cur["who"]), "en": "₹%d? Come back when you have five." % _cash_in, "ta": "₹%d-ஆ? அஞ்சாயிரம் இருக்கும்போது வா." % _cash_in}, false)
		get_tree().create_timer(3.0).timeout.connect(func(): box.visible = false)
		_cash_in = 0
	else:
		city.hands.give({"id": "wallet", "kind": "wallet", "title": {"en": "Wallet", "ta": "பர்ஸ்"}})


func _deal_pay() -> void:
	var price := int(cur.get("price", 0))
	if city.money and city.money.frozen:
		city.money.pay_online(price, tr_(cur.get("payee", {"en": "merchant"})))
		_say({"who": str(cur["who"]), "en": "Frozen? Then cash. Five thousand, in my hand.", "ta": "முடக்கமா? அப்போ கேஷ். அஞ்சாயிரம், என் கையில."}, false)
		get_tree().create_timer(3.0).timeout.connect(func(): box.visible = false)
		return
	if fines.sim.money < price:
		Sfx.play(self, "pay_fail", null, -6.0)
		city.phone.message({"en": "UPI", "ta": "UPI"}, {"en": "Payment of ₹%d failed: not enough balance." % price,
			"ta": "₹%d பேமென்ட் தோல்வி: பேலன்ஸ் போதாது." % price})
		return
	fines.sim.money -= price
	Sfx.play(self, "pay_ok", null, -6.0)                 # (our own chime: synth.gd, no app's sound)
	city.phone.message({"en": "UPI", "ta": "UPI"}, {"en": "₹%d paid to %s." % [price, tr_(cur.get("payee", {"en": "merchant"}))],
		"ta": "₹%d %s-க்கு அனுப்பப்பட்டது." % [price, tr_(cur.get("payee", {"en": "merchant"}))]})
	_play_sfx("clink", -6.0)
	_deal_end("paid")


func _deal_end(how: String) -> void:
	if how == "walked" and _cash_in > 0:                # (the notes he'd held out go back in his wallet)
		fines.sim.money += _cash_in
		_cash_in = 0
	if city.hands.note_given.is_connected(_deal_note):
		city.hands.note_given.disconnect(_deal_note)
	city.phone.clear_targets()
	if _qr:
		_qr.visible = false
	flags[str(cur["sets"][how])] = true
	print("STORY deal → %s" % how)
	_next()


static func _qr_texture() -> ImageTexture:
	var n := 29
	var img := Image.create(n + 4, n + 4, false, Image.FORMAT_RGB8)
	img.fill(Color.WHITE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4120
	for y in n:
		for x in n:
			if rng.randf() < 0.5:
				img.set_pixel(x + 2, y + 2, Color.BLACK)
	for c in [Vector2i(0, 0), Vector2i(n - 7, 0), Vector2i(0, n - 7)]:   # the three finder squares
		for y in 7:
			for x in 7:
				var ring := maxi(absi(x - 3), absi(y - 3))
				img.set_pixel(c.x + x + 2, c.y + y + 2, Color.BLACK if ring != 2 else Color.WHITE)
	return ImageTexture.create_from_image(img)


## Somewhere to eat: on foot at the door of any of the eateries, E for the menu.
func _eat_out() -> void:
	if _in_task:
		return
	var here: Vector3 = city.walker.global_position if city.walker else car.global_position
	var near_k := ""
	for k in cur["eateries"]:
		var q := place_pos(str(k))
		if Vector2(here.x - q.x, here.z - q.z).length() < 8.0:
			near_k = str(k)
	var e := Input.is_key_pressed(KEY_E)
	if (near_k != "" and city.walker != null and e and not _e_down) or (_skip and t_step > 1.0) \
			or (cur.get("auto", false) and t_step > 0.3):   # ("auto": in already, up the hotel's lift from its basement)
		if near_k == "":
			near_k = str(cur["eateries"][0])
			for a in OS.get_cmdline_user_args():      # (testing: --eatat=<place> eats there)
				if a.begins_with("--eatat="):
					near_k = a.get_slice("=", 1)
		_in_task = true
		_beam.visible = false
		map.pin = null
		if cur.get("auto", false) and room != null and city.walker:   # (up the lift: off his feet in the basement, the
			_walk_out()                                  #  table's cast Karthik is him now)
		var spec: Dictionary = cur.duplicate()
		spec["title"] = data["places"][near_k]
		spec["eatery"] = near_k                         # (its own menu: story/food.json eateries)
		spec["menu"] = cur["menus"].get(near_k, cur["menus"].values()[0])
		spec.merge(cur.get("tips", {}).get(near_k, {}), true)   # (a place's own tip: the five-star's host)
		if fines:
			spec["wallet"] = fines.sim.money
		_load_room(str(cur.get("rooms", {}).get(near_k, "mess")), near_k)   # inside (a mess, or the five-star's
		# restaurant): Karthik at his table, the owner (or the host) at the counter
		var who := {"karthik": {"mark": "karthik_eat", "anim": "Sit"}, "cook": {"mark": "cook", "anim": "Idle"}}
		if cur.has("with"):                              # (someone eating with him: Raghavan's treat, at the five-star)
			who[str(cur["with"])] = {"mark": str(cur["with"]) + "_eat", "anim": "Sit"}
		_cast(who)
		_dish("")                                       # an empty leaf till he orders
		for n in (room.find_children("Sign_*", "", true, false) if room else []):   # the board over the hatch: its name
			(n as Node3D).visible = str(n.name) == "Sign_" + near_k
		_cams_on()
		_room_cam("wide")                               # walking in: the hall, the place's name over the hatch
		_shot()
		var at_table := "pair" if cur.has("with") and room and room.find_child("Cam_pair", true, false) else "eat"
		get_tree().create_timer(0.6 if _skip else 2.0).timeout.connect(func():   # then at his table
			_room_cam(at_table)
			_shot())
		get_tree().create_timer(1.2 if _skip else 3.6).timeout.connect(func():   # a look round, then the menu
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			tasks.start("meal", spec, lang, _skip)
			_shot())                                    # (testing: the menu)
	_e_down = e
	var hint := ""
	if near_k != "":
		hint = (_off_key()) if city.walker == null else \
			(("E: go in and eat at " if lang == "en" else "E: சாப்பிட உள்ளே போங்க: ") + tr_(data["places"][near_k]))
	goal.text = tr_(cur["goal"]) + ("\n" + hint if hint != "" else "")


## Does the story use E where you stand (a room of its own, an eatery's door)? The city's doors (city_doors.gd)
## stay out of its way there.
func claims_e(p: Vector3) -> bool:
	if not _door.is_empty():                             # (walking to the story's door: its E, not the city's)
		return true
	if str(cur.get("do", "")) == "gigs" and _gig_on_foot():   # (an order on foot: E is the counter's, the bag's, the door's)
		return true
	match str(cur.get("do", "")):
		"home":
			return true
		"eat_out":
			for k in cur["eateries"]:
				var q := place_pos(str(k))
				if Vector2(p.x - q.x, p.z - q.z).length() < 10.0:
					return true
	return false


## Minutes since noon (so 11 PM is before 12:30 AM): comparing night times across midnight.
func _since_noon(m: float) -> float:
	return fmod(m - 720.0 + 2880.0, 1440.0)


## Minutes since 04:00: a day's order for "clock_forward" (the morning before the evening, after midnight later
## still). Since noon, a morning looked later than the evening it was moving to, and the clock stayed put.
func _since_dawn(m: float) -> float:
	return fmod(m - 240.0 + 2880.0, 1440.0)


## A delivery shift on the rider app: an order is offered (a restaurant to pick up from, a neighbourhood to drop
## at, the pay and the time to be there by); E takes it, Q ends the shift. Ride to the restaurant, then to the
## customer: paid on arrival (with a tip when on time), and the next order comes in. The shift ends on Q or at
## "until"; the story goes on (home).
var _gig_take := 0                    # the rider app's answer: 1 taken, 2 shift ended


var _shift0 := {}                     # the vehicle and the clock as the shift began
var _shift_fuel_in := 0.0             # litres put in at a bunk during the shift


func _shift_now() -> Dictionary:
	var g = city.get("garage")
	var v: Dictionary = g.vehicle(str(g.current)) if g else {}
	return {"odo": float(v.get("odo_km", 0.0)), "fuel": float(v.get("fuel_l", 0.0)), "id": str(v.get("id", "")),
		"day": fines.sim.day if fines else 0, "minute": fines.sim.minute if fines else 0.0}


func _shift_filled(vehicle_id: String, litres: float, _rupees: int) -> void:
	if str(cur.get("do", "")) == "gigs" and vehicle_id == str(_shift0.get("id", "")):
		_shift_fuel_in += litres


## The shift's account on the rider app: orders, distance, fuel used and what it cost, the time, earned, and what's
## left of it after the petrol.
func _shift_account() -> Dictionary:
	var now := _shift_now()
	var km := maxf(float(now["odo"]) - float(_shift0.get("odo", now["odo"])), 0.0)
	var used := maxf(float(_shift0.get("fuel", now["fuel"])) + _shift_fuel_in - float(now["fuel"]), 0.0)
	var cost := int(round(used * 101.5))
	var mins := (int(now["day"]) - int(_shift0.get("day", now["day"]))) * 1440.0 + float(now["minute"]) - float(_shift0.get("minute", now["minute"]))
	var net := _gig_earned - cost
	print("STORY shift: %d orders, %.1f km, %.2f L (₹%d), %d min, earned ₹%d, net ₹%d" % [_gig_done, km, used, cost, int(mins), _gig_earned, net])
	return {"en": "Shift ended: %d orders · %.1f km · petrol %.2f L (≈ ₹%d) · %d h %02d min · earned ₹%d · after petrol ₹%d." % [_gig_done, km, used, cost,
		int(mins) / 60, int(mins) % 60, _gig_earned, net],
		"ta": "ஷிஃப்ட் முடிஞ்சது: %d ஆர்டர் · %.1f கி.மீ · பெட்ரோல் %.2f லி (≈ ₹%d) · %d ம %02d நி · சம்பாத்தியம் ₹%d · பெட்ரோல் போக ₹%d." % [_gig_done, km, used, cost,
		int(mins) / 60, int(mins) % 60, _gig_earned, net]}


func _gig_answer(yes: bool) -> void:
	if str(cur.get("do", "")) == "gigs":
		_gig_take = 1 if yes else 2


## The next orders: three, one from each of the three nearest restaurants (as many as there are), each to its own drop
## at least 900 m from it, its pay by the ride, the time it's due by from the whole way there. All on the rider app to
## pick from (the user, 2026-12-30: "allow me to pick the delivery, not only a fixed one"): the first picked to begin
## with; Accept takes the one picked (phone.gd rider["pick"]), E too.
var _gig_choices: Array = []


func _gig_order(here: Vector3, pick: String, no: int) -> Dictionary:
	var drops: Array = cur["drops"].filter(func(k): return place_pos(str(k)).distance_to(place_pos(pick)) > 900.0)
	if drops.is_empty():
		drops = cur["drops"]
	var drop: String = str(drops[randi() % drops.size()])
	var km := (here.distance_to(place_pos(pick)) + place_pos(pick).distance_to(place_pos(drop))) * 1.3 / 1000.0
	var ride_km := place_pos(pick).distance_to(place_pos(drop)) * 1.3 / 1000.0
	var pay := int(round((30.0 + ride_km * 12.0) / 5.0)) * 5
	var by := fmod((fines.sim.minute if fines else 1320.0) + km / float(cur.get("speed_kmh", 25.0)) * 60.0 + 12.0, 1440.0)
	return {"state": "offer", "pick": pick, "drop": drop, "pay": pay, "by": by, "no": no, "km": km}


func _gig_offer() -> void:
	var here: Vector3 = car.global_position
	var picks: Array = cur["pickups"].duplicate()
	picks.sort_custom(func(a, b): return place_pos(str(a)).distance_to(here) < place_pos(str(b)).distance_to(here))
	var no0 := 4472 + _gig_done * 3 + randi() % 20
	_gig_choices = []
	for i in mini(3, picks.size()):
		_gig_choices.append(_gig_order(here, str(picks[i]), no0 + i))
	_gig_choices.shuffle()
	_gig = _gig_choices[0]
	get_tree().create_timer(4.0 if not _skip else 0.5).timeout.connect(func():   # (after the last one's message)
		if str(cur.get("do", "")) != "gigs" or str(_gig.get("state", "")) != "offer":
			return
		if not city.phone.rider_answer.is_connected(_gig_answer):
			city.phone.rider_answer.connect(_gig_answer)
		var cards: Array = []
		for o in _gig_choices:
			cards.append([data["places"][o["pick"]],
				{"en": "to " + tr_(data["places"][o["drop"]]), "ta": tr_(data["places"][o["drop"]]) + "-க்கு"},
				{"en": "₹%d · %.1f km · by %s" % [o["pay"], o["km"], _clock12_of(float(o["by"]))],
					"ta": "₹%d · %.1f கி.மீ · %s-க்குள்" % [o["pay"], o["km"], _clock12_of(float(o["by"]))]}])
		var o0: Dictionary = _gig_choices[0]
		city.phone.rider_offer(cur.get("app", {"en": "QuickBite Rider", "ta": "குவிக்பைட் ரைடர்"}), [
			{"en": "Order #%d · pickup %s" % [o0["no"], tr_(data["places"][o0["pick"]])], "ta": "ஆர்டர் #%d · பிக்அப் %s" % [o0["no"], tr_(data["places"][o0["pick"]])]},
			{"en": "Drop: %s, by %s" % [tr_(data["places"][o0["drop"]]), _clock12_of(float(o0["by"]))], "ta": "டிராப்: %s, %s-க்குள்" % [tr_(data["places"][o0["drop"]]), _clock12_of(float(o0["by"]))]},
			{"en": "Pay ₹%d" % o0["pay"], "ta": "கூலி ₹%d" % o0["pay"]}], {"en": "End shift", "ta": "ஷிஃப்ட் முடி"}, cards))
	map.pin = null
	_beam.visible = false
	goal.text = ""
	t_step = 0.0
	get_tree().create_timer(4.2 if not _skip else 2.0).timeout.connect(_shot)   # (testing: each order as it comes in)


func _gig_goal() -> void:
	var app = cur.get("app", {"en": "QuickBite Rider", "ta": "குவிக்பைட் ரைடர்"})
	var by := _clock12_of(float(_gig.get("by", 0.0)))
	goal.text = _gig_line()                              # (on the rider app and the map's pin, and in the objective box:
	match str(_gig.get("state", "")):                    #  the user, 2026-12-28, "instruction box absent")
		"pickup":
			city.phone.rider_job(app, [{"en": "Order #%d: pick up at" % _gig["no"], "ta": "ஆர்டர் #%d: பிக்அப்" % _gig["no"]}, data["places"][_gig["pick"]]],
				{"en": "Cancelling costs a ₹%d fine" % GIG_FINE, "ta": "ரத்து செஞ்சா ₹%d அபராதம்" % GIG_FINE})
		"drop":
			city.phone.rider_job(app, [{"en": "Order #%d: deliver to" % _gig["no"], "ta": "ஆர்டர் #%d: டெலிவரி" % _gig["no"]}, data["places"][_gig["drop"]],
				{"en": "by " + by, "ta": by + "-க்குள்"}],
				{"en": "₹%d: the fine and the food's bill" % GIG_FINE_FOOD, "ta": "₹%d: அபராதமும் சாப்பாட்டு பில்லும்" % GIG_FINE_FOOD})
	if not city.phone.rider_cancel.is_connected(_gig_cancel):
		city.phone.rider_cancel.connect(_gig_cancel)


## The shift's objective, for the box at the top left: the order waiting (E take, Q pass), the pickup, the drop.
func _gig_line() -> String:
	var ta := lang == "ta"
	match str(_gig.get("state", "")):
		"offer":
			return "புது ஆர்டர் ஃபோன்ல: E ஏத்துக்கோ · Q ஷிஃப்ட் முடி" if ta else "New order on the phone: E accept · Q end the shift"
		"pickup":
			return ("ஆர்டர் #%d: %s-ல பிக்அப்" if ta else "Order #%d: pick up at %s") % [_gig["no"], tr_(data["places"][_gig["pick"]])]
		"drop":
			return ("ஆர்டர் #%d: %s-க்கு %s-க்குள் டெலிவரி" if ta else "Order #%d: deliver to %s by %s") % [_gig["no"],
				tr_(data["places"][_gig["drop"]]), _clock12_of(float(_gig["by"]))]
		"collect":
			return ("ஆர்டர் #%d: கவுண்டர்ல வாங்குங்க" if ta else "Order #%d: collect it at the counter") % _gig["no"]
		"stow":
			return (("ஆர்டர் #%d: டெலிவரி பையில வைங்க" if ta else "Order #%d: put it in the delivery bag") if _gig_held else
				("ஆர்டர் #%d: ஸ்கூட்டர்ல ஏறி கிளம்புங்க" if ta else "Order #%d: on the scooter and go")) % _gig["no"]
		"unstow":
			return ("ஆர்டர் #%d: பையிலிருந்து எடுங்க" if ta else "Order #%d: take it out of the bag") % _gig["no"]
		"handover":
			return ("ஆர்டர் #%d: வாசல்ல கொடுங்க" if ta else "Order #%d: hand it over at the door") % _gig["no"]
	return "குவிக்பைட்: அடுத்த ஆர்டருக்கு காத்திருங்க" if ta else "QuickBite: waiting for the next order"


func _clock12_of(m: float) -> String:
	var h := int(m / 60.0) % 24
	return "%d:%02d %s" % [(h + 11) % 12 + 1, int(m) % 60, "AM" if h < 12 else "PM"]


func _gigs(dt: float) -> void:
	_tick_clock(dt)
	if str(_shift0.get("id", "")).is_empty():            # (on the vehicle at last: its readings now are the start)
		var now := _shift_now()
		if not str(now["id"]).is_empty():
			_shift0 = now
	if _skip and city.walker and city.has_method("toggle_on_foot") and not _gig_on_foot():   # (testing: back on the scooter)
		city.walker.global_position = car.global_position + Vector3.UP
		city.toggle_on_foot()
	var e := Input.is_key_pressed(KEY_E)
	var q := Input.is_key_pressed(KEY_Q)
	var e_tap := e and not _e_down                        # (E pressed this frame: on foot, at the counter, the bag, the door)
	var e_hit := _gig_take == 1
	var q_hit := _gig_take == 2
	_gig_take = 0
	_e_down = e
	_q_down = q
	var late_night: bool = fines != null and cur.has("until") and _since_noon(fines.sim.minute) > _since_noon(_hhmm(str(cur["until"])))
	match str(_gig.get("state", "")):
		"offer":
			if t_step < 4.0:                             # (the next order shows once the "paid" note has gone)
				goal.text = ""
				return
			goal.text = _gig_line()
			if _skip and t_step > 4.5:                 # (testing: take two more orders, then go home)
				if _gig_done < 2:
					e_hit = true
				else:
					q_hit = true
				city.phone.rider["mode"] = "job"
				city.phone.hold(false)
			if q_hit or late_night:
				city.phone.message(cur.get("app", {"en": "QuickBite Rider", "ta": "குவிக்பைட் ரைடர்"}), _shift_account())
				city.phone.rider_clear()
				print("STORY gigs: %d orders, ₹%d" % [_gig_done, _gig_earned])
				flags["gig_orders"] = _gig_done
				_next()
				return
			if e_hit:
				var pk := int(city.phone.rider.get("pick", 0)) if city.phone.rider.has("pick") else 0
				if ("--gigpick=" in " ".join(OS.get_cmdline_user_args())) and _gig_done == 0:   # (testing: which one)
					for a in OS.get_cmdline_user_args():
						if a.begins_with("--gigpick="):
							pk = int(a.get_slice("=", 1))
				if pk >= 0 and pk < _gig_choices.size():
					_gig = _gig_choices[pk]
				print("STORY gig picked %d of %d: #%d %s → %s ₹%d" % [pk, _gig_choices.size(), _gig["no"], _gig["pick"], _gig["drop"], _gig["pay"]])
				_gig["state"] = "pickup"
				t_step = 0.0
				_jumped = false
				_gig_goal()
		"pickup", "drop":
			var key: String = _gig["pick"] if _gig["state"] == "pickup" else _gig["drop"]
			var p := stop_pos(key)
			var g: float = city.streamer.height_at(p.x, p.z)
			map.pin = Vector2(p.x, p.z)
			_beam.visible = true
			_beam.global_position = Vector3(p.x, (g if not is_nan(g) else car.global_position.y) + 35.0, p.z)
			if _skip and t_step > 1.0 and not _gig_test_cancelled and ("--gigcancel=" + str(_gig["state"])) in OS.get_cmdline_user_args():
				_gig_test_cancelled = true               # (testing: the first order cancelled at that stage, both taps)
				_shot()
				city.phone.rider_cancel_tap()
				city.phone.rider_cancel_tap()
				return
			if _skip and t_step > 2.0 and not _jumped:  # (testing: jump there, spending the ride's minutes)
				var mins := Vector2(car.global_position.x - p.x, car.global_position.z - p.z).length() * 1.3 / 1000.0 / float(cur.get("speed_kmh", 25.0)) * 60.0
				if _place_at(p):
					fines.sim.minute = fmod(fines.sim.minute + mins, 1440.0)
					_jumped = true
				return
			var d := Vector2(car.global_position.x - p.x, car.global_position.z - p.z).length()
			if d < (15.0 if data["places"][key].has("park") else 45.0) + (60.0 if _skip else 0.0) and absf(car.speed) < 1.5 and (_jumped or not _skip):
				_jumped = false
				t_step = 0.0
				if not "--oldgig" in OS.get_cmdline_user_args():   # (off the scooter, in on foot: the user 2026-12-28
					_gig_arrive()                        #  "make him get the food from hotel and place it inside the
					return                               #  bag and make the delivery")
				if _gig["state"] == "pickup":
					pass                                 # (the app moves on to the drop: _gig_goal)
					_gig["state"] = "drop"
					_gig_goal()
				else:
					_gig_pay()
		"collect", "stow", "unstow", "handover":
			_gig_foot(e_tap)


## The order under way cancelled on the rider app (its Cancel button, tapped twice): on the way to the pickup a
## fine; with the food in his bag, the fine and the restaurant's bill. Out of the wallet, and what it can't cover
## out of the next payouts; the shift's earnings less it; the next order offered (the user, 2026-12-29: "cancel
## delivery midway and pay fine").
func _gig_cancel() -> void:
	if str(cur.get("do", "")) != "gigs" or not str(_gig.get("state", "")) in ["pickup", "drop"]:
		return
	var food: bool = _gig["state"] == "drop"
	var fine := GIG_FINE_FOOD if food else GIG_FINE
	var took := 0
	if not (city.money and city.money.get("frozen")):
		took = fines.pay(fine) if fines else 0
	_gig_due += fine - took
	_gig_earned -= fine
	var app = cur.get("app", {"en": "QuickBite Rider", "ta": "குவிக்பைட் ரைடர்"})
	var rest := fine - took
	city.phone.message(app, {
		"en": "Order #%d cancelled. Fine ₹%d%s%s." % [_gig["no"], fine, " (the fine and the food's bill)" if food else "",
			(": ₹%d from your next payouts" % rest) if rest > 0 else " taken from your wallet"],
		"ta": "ஆர்டர் #%d ரத்து. அபராதம் ₹%d%s%s." % [_gig["no"], fine, " (அபராதமும் சாப்பாட்டு பில்லும்)" if food else "",
			(": ₹%d அடுத்த பேமென்ட்ல பிடிக்கப்படும்" % rest) if rest > 0 else " வாலெட்டிலிருந்து எடுக்கப்பட்டது"]})
	print("STORY gig #%d cancelled (%s): fine %d, paid %d, due %d" % [_gig["no"], "food in the bag" if food else "before pickup", fine, took, _gig_due])
	_jumped = false
	_gig_offer()


## The order paid into the app and the next one offered.
func _gig_pay() -> void:
	var ontime := _since_noon(fines.sim.minute) <= _since_noon(float(_gig["by"]))
	var early := _since_noon(float(_gig["by"])) - _since_noon(fines.sim.minute)
	var tip: int = (40 if early >= FAST_EARLY else 10 + randi() % 3 * 10) if ontime else 0   # (fast: the full tip)
	var paid: int = int(_gig["pay"]) + tip
	var held := mini(_gig_due, paid)                   # (a cancellation fine still owed: out of this payout first)
	_gig_due -= held
	paid -= held
	if city.money:
		city.money.earn(paid, cur.get("app", {"en": "QuickBite Rider", "ta": "குவிக்பைட் ரைடர்"}))
	else:
		fines.sim.money += paid
	_gig_done += 1
	_gig_earned += paid + held                         # (the fine came off the shift's earnings when it was cancelled)
	city.phone.message(cur.get("app", {"en": "QuickBite Rider", "ta": "குவிக்பைட் ரைடர்"}),
		{"en": "Order #%d delivered. ₹%d credited%s%s." % [_gig["no"], paid, ((" (₹%d tip, fast delivery)" if tip >= 40 else " (₹%d tip)") % tip) if tip else " (late: no tip)",
			(", ₹%d held for a cancellation fine" % held) if held > 0 else ""],
		"ta": "ஆர்டர் #%d டெலிவரி. ₹%d வந்துச்சு%s%s." % [_gig["no"], paid, (" (₹%d டிப்)" % tip) if tip else " (தாமதம்)",
			(", ₹%d அபராதத்துக்கு பிடிச்சது" % held) if held > 0 else ""]})
	print("STORY gig #%d %s → %s paid %d %s" % [_gig["no"], _gig["pick"], _gig["drop"], paid, "ontime" if ontime else "late"])
	_gig_offer()


var _gig_man: Node3D                                     # the counter man at the pickup, the customer at the drop
var _gig_held := false                                   # the parcel in Karthik's hand
var _gig_wait := 0.0


func _gig_on_foot() -> bool:
	return str(_gig.get("state", "")) in ["collect", "stow", "unstow", "handover"]


## Stopped at the pickup or the drop: someone at the kerb's side, and the rest on foot.
func _gig_arrive() -> void:
	city.phone.rider.erase("cancel")                   # (there now, on foot: the order's done from here, no cancelling)
	city.phone.rider.erase("confirm")
	var picking: bool = _gig["state"] == "pickup"
	_gig["state"] = "collect" if picking else "unstow"
	_gig_wait = 0.0
	_beam.visible = false
	if _gig_man and is_instance_valid(_gig_man):
		_gig_man.queue_free()
	_anchor()
	var at := _w2([-2.81, 1.0])                         # (where the cook stood for the first order: the kerb side, ahead)
	var a := Actor.new()
	add_child(a)
	var who := ("crowd_m%d" % (2 + randi() % 4)) if picking or randf() < 0.6 else ("crowd_w%d" % (1 + randi() % 3))
	a.setup(who, "gig_counter" if picking else "gig_customer", Callable(city.streamer, "height_at"), Color(0.06, 0.05, 0.04))
	if a.model == null:
		a.setup("crowd_m2", "gig_counter", Callable(city.streamer, "height_at"), Color(0.06, 0.05, 0.04))
	Clips.add(a.model, "w" if who.begins_with("crowd_w") else "m")
	a.place(at, car.global_position)
	if picking:
		Clips.hold(a.model, "parcel")                    # (the order ready in his hand, in its carry bag)
	a.play("Idle")
	_gig_man = a
	map.pin = Vector2(at.x, at.z)
	_gig_goal()
	print("STORY gig #%d %s: on foot, %s at %s" % [_gig["no"], _gig["state"], who, str(at.snapped(Vector3.ONE * 0.1))])


func _gig_bag() -> Vector3:
	var b: Node3D = car.get_node_or_null("DeliveryBag") as Node3D
	return b.global_transform * Vector3(0, 0.1, 0) if b else car.global_position + Vector3.UP * 1.0


func _gig_foot(e_tap: bool) -> void:
	var w = city.walker
	var st := str(_gig["state"])
	_gig_wait -= get_process_delta_time()
	goal.text = _gig_line()
	if w == null:                                        # (still on it: off first)
		if st == "stow" and _gig_held:                   # (on it with the parcel still in hand: into the bag as he gets on)
			_gig_held = false
			print("STORY gig #%d: in the bag (got on with it)" % _gig["no"])
		if st == "stow" and not _gig_held:               # (the parcel in the bag: back on and away)
			_gig["state"] = "drop"
			if _gig_man and is_instance_valid(_gig_man):
				_gig_man.queue_free()
			_gig_man = null
			_gig_goal()
			return
		goal.text += "\n" + _off_key()
		if _skip and t_step > 1.0 and city.has_method("toggle_on_foot"):
			car.speed = 0.0
			city.toggle_on_foot()
		return
	if _gig_wait > 0.0:
		return
	var man: Node3D = _gig_man if _gig_man and is_instance_valid(_gig_man) else null
	var bag := _gig_bag()
	var hint := ""
	match st:
		"collect":
			if man == null:
				return
			var near: bool = w.global_position.distance_to(man.global_position) < 2.2
			if near:
				man.face(w.global_position)
				hint = "E: ஆர்டர் வாங்குங்க" if lang == "ta" else "E: collect the order"
			if _skip and t_step > 1.5:
				w.global_position = man.global_position + Vector3(man.global_basis.z.x, 0.0, man.global_basis.z.z).normalized() * 1.2 + Vector3.UP * 0.1
				near = true
				e_tap = true
			if near and e_tap:
				man.play("crowd/Give")
				_say_gig(man, ["#%d? Here, two parottas, one chicken. Hot, careful.", "#%d. Biryani and raita. Keep it straight, anna.",
					"Order %d, ready. Curd rice is packed separately.", "#%d? Take it. The gravy's tied tight."][randi() % 4] % _gig["no"])
				w.reach(man.global_position + Vector3.UP * 1.0, "grip", 0.3)
				_gig_wait = 1.0
				_gig_held = true                             # (his: the bag goes into his hand as the reach gets there)
				get_tree().create_timer(0.7).timeout.connect(func():
					if is_instance_valid(man):
						Clips.hold(man.model, "")
					if city.walker and city.walker.model:
						Clips.hold(city.walker.model, "parcel")
					_gig_held = true
					Sfx.play(self, "paper_shuffle", w.global_position + Vector3.UP, -8.0))
				if _skip:                                   # (testing: a picture as it happens)
					get_tree().create_timer(0.5).timeout.connect(_shot)
				_gig["state"] = "stow"
				t_step = 0.0
				map.pin = Vector2(car.global_position.x, car.global_position.z)
				return
		"stow", "unstow":
			var near: bool = Vector2(w.global_position.x - bag.x, w.global_position.z - bag.z).length() < 1.9
			if st == "stow" and not _gig_held:
				if w.global_position.distance_to(car.global_position) < 6.0:   # (by it: not from a street off)
					hint = _on_key()
			elif near:
				hint = ("E: பையில வைங்க" if lang == "ta" else "E: put it in the bag") if st == "stow" else ("E: பையிலிருந்து எடுங்க" if lang == "ta" else "E: take it out of the bag")
			if _skip and t_step > 1.8 and (st == "unstow" or _gig_held):
				w.global_position = car.global_position + car.global_basis.x * 1.1 + Vector3.UP * 0.1
				near = true
				e_tap = true
			if _skip and st == "stow" and not _gig_held and t_step > 3.0 and city.has_method("toggle_on_foot"):
				w.global_position = car.global_position + Vector3.UP
				city.toggle_on_foot()
				return
			if near and e_tap and (st == "unstow" or _gig_held):
				w.reach(bag, "grip", 0.35)
				_gig_wait = 1.1
				var putting := st == "stow"
				_gig_held = not putting
				get_tree().create_timer(0.55).timeout.connect(func():
					if city.walker and city.walker.model:
						Clips.hold(city.walker.model, "" if putting else "parcel")
					Sfx.play(self, "paper_shuffle", bag, -6.0))
				if _skip:                                   # (testing: a picture as it happens)
					get_tree().create_timer(0.5).timeout.connect(_shot)
				if not putting:
					_gig["state"] = "handover"
					t_step = 0.0
					if man:
						map.pin = Vector2(man.global_position.x, man.global_position.z)
				print("STORY gig #%d: %s" % [_gig["no"], "in the bag" if putting else "out of the bag"])
				return
		"handover":
			if man == null:
				return
			var near: bool = w.global_position.distance_to(man.global_position) < 2.2
			if near:
				man.face(w.global_position)
				hint = "E: ஆர்டரைக் கொடுங்க" if lang == "ta" else "E: hand it over"
			if _skip and t_step > 1.5:
				w.global_position = man.global_position + Vector3(man.global_basis.z.x, 0.0, man.global_basis.z.z).normalized() * 1.2 + Vector3.UP * 0.1
				near = true
				e_tap = true
			if near and e_tap:
				w.reach(man.global_position + Vector3.UP * 1.0, "grip", 0.3)
				_gig_wait = 99.0
				get_tree().create_timer(0.6).timeout.connect(func():
					if city.walker and city.walker.model:
						Clips.hold(city.walker.model, "")
					_gig_held = false
					if is_instance_valid(man):
						Clips.hold(man.model, "parcel")
						man.play("crowd/Nod")
					_say_gig(man, ["Thanks, anna.", "Super, still hot. Thank you!", "Thanks. Five stars, don't worry.", "Ah, finally. Thanks, bro."][randi() % 4]))
				if _skip:                                   # (testing: a picture as it happens)
					get_tree().create_timer(0.5).timeout.connect(_shot)
				get_tree().create_timer(2.6).timeout.connect(func():
					if is_instance_valid(man):
						man.queue_free()
					_gig_man = null
					_gig_wait = 0.0
					_gig_pay())
				return
	if hint != "":
		goal.text += "\n" + hint


func _say_gig(man: Node3D, text: String) -> void:
	if city.hud:
		city.hud.say("Counter" if str(_gig.get("state", "")) in ["collect"] else "Customer", text, 3.0)


func _hhmm(s: String) -> float:
	var hm: PackedStringArray = s.split(":")
	return float(hm[0]) * 60.0 + float(hm[1])


## The dish on Karthik's leaf in the mess: the one ordered (room_mess Food_<kind>: tools/story_rooms.py food), or none.
func _dish(kind: String) -> void:
	if room == null:
		return
	for n in room.find_children("Food_*", "", true, false):
		(n as Node3D).visible = str(n.name) == "Food_" + kind


func _advance_line() -> void:
	line_i += 1
	t_step = 0.0
	if line_i >= cur["lines"].size():
		_next()
	else:
		_refresh()
		_shot()


## Where he's to ride, and the key back on when he's off it. (Written only as the step began, "F: back on the scooter"
## stayed up the whole ride: the user's pictures, 2026-12-24.)
func _drive_goal() -> void:
	_goal_foot = city.walker != null
	print("STORY drive goal, %s" % ("on foot: the key back on shows" if _goal_foot else "riding: no key"))
	goal.text = tr_(cur["goal"]) + "\n" + tr_(data["places"][cur["to"]]) + ("\n" + _on_key() if _goal_foot and _goal_near else "")


var _goal_foot := false
var _goal_near := false                                 # (by the vehicle: the key back on only then, not from a
														#  street or a town off, the user 2026-12-31)


func _drive(dt: float) -> void:
	var near: bool = city.walker != null and is_instance_valid(car) and city.walker.global_position.distance_to(car.global_position) < 6.0
	if _goal_foot != (city.walker != null) or _goal_near != near:
		_goal_near = near
		_drive_goal()
	_tick_clock(dt)
	_tail_tick()
	var p := stop_pos(cur["to"])
	var g: float = city.streamer.height_at(p.x, p.z)
	_beam.global_position = Vector3(p.x, (g if not is_nan(g) else car.global_position.y) + 35.0, p.z)
	if _skip and t_step > 1.5 and city.walker and city.has_method("toggle_on_foot"):   # (testing: back in, as a player would)
		city.walker.global_position = car.global_position + Vector3.UP
		city.toggle_on_foot()
	if _skip and t_step > 3.0 and not _jumped:            # (testing: jump to the place)
		if _skip_minutes > 0.0 and fines:                 # (and spend the minutes a real drive would take)
			fines.sim.minute += _skip_minutes
			_skip_minutes = 0.0
		_place_at(p)
	if cur.get("comfort", false):
		_comfort(dt)
		_ride_talk(dt)
	_sir_suv()
	var place: Dictionary = data["places"][cur["to"]]
	var spot: Array = place.get("park", [])                # (a two-wheeler's by the kerb; a car's inside, in the porch)
	if car.get("two_wheeler") != true and place.has("park_car"):
		spot = place["park_car"]
	if not spot.is_empty():
		map.pin = Vector2(p.x, p.z)
		_park_mark(spot)
	var d := Vector2(car.global_position.x - p.x, car.global_position.z - p.z).length()
	var r := (float(cur.get("radius", 40.0)) if spot.is_empty() else float(place.get("park_near", PARK_NEAR))) + (90.0 if _skip else 0.0)
	if _skip and not _jumped:                            # (testing: not there until the car is set down)
		return
	if d < r and absf(car.speed) < 1.5:
		if cur.has("by") and fines:
			var hm: PackedStringArray = str(cur["by"]).split(":")
			on_time = fines.sim.minute <= float(hm[0]) * 60.0 + float(hm[1])
			_arrive_min = fines.sim.minute
			var tf := str(cur.get("ontime_flag" if on_time else "late_flag", ""))   # (a deadline that changes what follows)
			if tf != "":
				flags[tf] = true
			print("STORY drive by %s: %s (%02d:%02d)" % [cur["by"], "on time" if on_time else "late",
				int(fines.sim.minute) / 60, int(fines.sim.minute) % 60])
		map.pin = null
		_beam.visible = false
		if cur.get("comfort", false):
			stars = clampf(5.0 - _pen - float((fines.challans.size() if fines else 0) - _challans0), 1.0, 5.0)
			pass                                         # (his word on the ride is the verdict: comfort_verdict)
		_next()


## A place with a parking spot of its own ("park": [x, z, fx, fz], the way he'd face): a box painted on the road there
## with a P in it, the size of what he's driving; stopped in it (or within PARK_NEAR m of its middle) and he's there.
## (The user, 2026-12-24: "give me a mark to park my vehicle", at Raghavan's gate.)
const PARK_NEAR := 3.0
const PARK_SHOW := 60.0
var _mark_box: Node3D
var _mark_at := []


func _unmark() -> void:
	if is_instance_valid(_mark_box):
		_mark_box.queue_free()
	_mark_box = null


func _park_mark(spot: Array) -> void:
	var c := Vector2(float(spot[0]), float(spot[1]))
	var d := Vector2(car.global_position.x, car.global_position.z).distance_to(c)
	(_beam.material_override as StandardMaterial3D).albedo_color.a = 0.28 * clampf((d - 6.0) / 30.0, 0.0, 1.0)    # (near, the box itself shows the place)
	if d > PARK_SHOW:
		return
	if goal.visible and cur.has("goal"):
		goal.text = tr_(cur["goal"]) + "\n" + ("Park in the box marked P" if lang == "en" else "P குறி போட்ட கட்டத்துல நிறுத்துங்க")
	if is_instance_valid(_mark_box) and _mark_at == spot:
		return
	if is_nan(city.streamer.height_at(c.x, c.y)):
		return
	_unmark()
	_mark_at = spot
	var f := Vector2(float(spot[2]), float(spot[3])).normalized()
	var r := Vector2(-f.y, f.x)
	var two: bool = car.get("two_wheeler") == true
	var hw := 0.75 if two else 1.35
	var hl := 1.35 if two else 2.8
	var out := c - f * 8.0                                  # (the open way in to it: its height)
	var y0: float = city.streamer.height_at(out.x, out.y)
	if is_nan(y0):
		y0 = car.global_position.y
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var pt := func(x: float, z: float) -> Vector3:
		var q := c + r * x + f * z
		var g: float = city.streamer.ground_near(q.x, y0, q.y, 1.2, 2.0)   # (under a porch's roof, not on it)
		return Vector3(q.x, (g if not is_nan(g) else y0) + 0.035, q.y)
	var bar := func(x0: float, z0: float, x1: float, z1: float) -> void:     # (a painted strip, laid to the road)
		var n := maxi(1, ceili((z1 - z0) / 0.7))
		for i in n:
			var za := lerpf(z0, z1, float(i) / n)
			var zb := lerpf(z0, z1, float(i + 1) / n)
			var a: Vector3 = pt.call(x0, za)
			var b: Vector3 = pt.call(x1, za)
			var e: Vector3 = pt.call(x1, zb)
			var h: Vector3 = pt.call(x0, zb)
			for v in [a, b, e, a, e, h]:
				st.add_vertex(v)
	var w := 0.1
	bar.call(-hw, -hl, -hw + w, hl)
	bar.call(hw - w, -hl, hw, hl)
	bar.call(-hw, -hl, hw, -hl + w)
	bar.call(-hw, hl - w, hw, hl)
	var u := 0.11 if two else 0.2                            # (the P, read from behind: its stem on the left)
	bar.call(-2.0 * u, -3.0 * u, -u, 3.0 * u)
	bar.call(-u, 2.0 * u, 1.4 * u, 3.0 * u)
	bar.call(-u, -0.5 * u, 1.4 * u, 0.5 * u)
	bar.call(1.4 * u, 0.0, 2.3 * u, 2.5 * u)
	var mi := MeshInstance3D.new()
	mi.name = "ParkMark"
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.8, 0.25)
	m.roughness = 0.7
	m.emission_enabled = true                                # (seen at night as well)
	m.emission = Color(1.0, 0.7, 0.15)
	m.emission_energy_multiplier = 0.55
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mark_box = mi
	add_child(mi)


## A passenger feels harsh changes of speed or direction: over 3.5 m/s² costs comfort while it lasts, a sudden
## jolt (a bump into something) costs a whole star.
func _comfort(dt: float) -> void:
	if dt <= 0.0:
		return
	var v: Vector3 = car.linear_velocity
	var dv := Vector3(v.x - _prev_v.x, 0.0, v.z - _prev_v.z)
	_prev_v = v
	var acc := dv.length() / dt
	if dv.length() > 3.0:
		_pen += 1.0
		_say({"who": "raghavan", "en": "Aiyo!", "ta": "ஐயோ!"}, false)
		get_tree().create_timer(1.8).timeout.connect(func():
			if str(cur.get("do", "")) == "drive":
				box.visible = false)
	elif acc > 3.5:
		_pen += (acc - 3.5) * dt * 0.12


func _ride_talk(dt: float) -> void:
	if not cur.has("ride_talk"):
		return
	var rt: Dictionary = cur["ride_talk"]
	if _ride_i < 0:
		if t_step > float(rt["after"]) * (0.1 if _skip else 1.0):
			_ride_i = 0
			_ride_t = 0.0
			_refresh()
		return
	_ride_t += dt
	if _ride_t > 5.5 and _ride_i < rt["lines"].size():
		_ride_i += 1
		_ride_t = 0.0
		_refresh()


func _tick_clock(dt: float) -> void:
	if fines == null:
		return
	if cur.get("realtime", false):
		fines.sim.minute += dt / 60.0                    # one game minute a real minute: real travel times
	elif city.driving and city.walker == null:
		fines.sim.advance(dt * DRIVE_CLOCK / 30.0, 0.0)   # at the wheel: 5 game minutes a real minute (GAME_RULES.md §1)
	else:
		fines.sim.advance(dt, 0.0)


## Move the car to a place, waiting for the city there to load first. True once it's set down there.
func _place_at(p: Vector3) -> bool:
	if _jumped:
		return true
	var k := Vector2i(floori(p.x / city.streamer.tile), floori(p.z / city.streamer.tile))
	if not city.streamer.loaded.has(k):
		car.freeze = true
		car.global_position = Vector3(p.x, 600.0, p.z)
		return false
	if city._place_car(p):
		_jumped = true
	return _jumped


func _clock12() -> String:
	var m := int(fines.sim.minute if fines else 0) % 1440
	var h := m / 60
	var ap := "AM" if h < 12 else "PM"
	h = h % 12
	if h == 0:
		h = 12
	return "%d:%02d %s" % [h, m % 60, ap]


# ---- the screen ----
func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20                               # over the map and the HUD, so scene cards cover them
	add_child(layer)
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui)
	backdrop = ColorRect.new()
	backdrop.color = Color(0.02, 0.02, 0.03, 1.0)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(backdrop)
	big = _label(46, Color(1.0, 0.92, 0.75))
	big.set_anchors_preset(Control.PRESET_CENTER)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big.position = Vector2(-600, -90)
	big.size = Vector2(1200, 70)
	ui.add_child(big)
	small = _label(22, Color(0.85, 0.85, 0.85))
	small.set_anchors_preset(Control.PRESET_CENTER)
	small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	small.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	small.position = Vector2(-500, -10)
	small.size = Vector2(1000, 80)
	ui.add_child(small)
	box = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.05, 0.07, 0.86)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	box.add_theme_stylebox_override("panel", sb)
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.anchor_top = 1.0
	box.anchor_bottom = 1.0
	box.offset_left = -430
	box.offset_right = 430
	box.offset_top = -200
	box.offset_bottom = -40
	ui.add_child(box)
	var vb := VBoxContainer.new()
	box.add_child(vb)
	who = _label(20, Color.WHITE)
	vb.add_child(who)
	said = _label(22, Color(0.95, 0.95, 0.95))
	said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	said.custom_minimum_size = Vector2(440, 60)
	vb.add_child(said)
	hint = _label(14, Color(0.6, 0.6, 0.65))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vb.add_child(hint)
	goal = _label(20, Color(1.0, 0.85, 0.4))
	goal.anchor_left = 0.5
	goal.anchor_right = 0.5
	goal.offset_left = -450
	goal.offset_right = 450
	goal.offset_top = 18
	goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ui.add_child(goal)
	for top in [true, false]:                             # cinematic bars for cutscenes
		var b := ColorRect.new()
		b.color = Color.BLACK
		b.anchor_right = 1.0
		b.anchor_top = 0.0 if top else 0.89
		b.anchor_bottom = 0.11 if top else 1.0
		b.visible = false
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ui.add_child(b)
		ui.move_child(b, 1)
		bars.append(b)
	_window = Control.new()
	_window.set_anchors_preset(Control.PRESET_FULL_RECT)
	_window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.visible = false
	_window.draw.connect(_draw_window)
	ui.add_child(_window)
	ui.move_child(_window, 0)
	table = Table.new()
	table.visible = false
	table.said.connect(func(line: Dictionary):
		_say(line)
		if _f2f:
			_f2f.play("Talk" if str(line["who"]) == str(_f2f.get("who")) else "Idle")
		_shot()
		if _shots != "" and line == cur["lines"][-1]:     # (testing: the table while he waits, and the phone held up)
			get_tree().create_timer(1.3).timeout.connect(_shot)
			get_tree().create_timer(2.6).timeout.connect(_shot))
	table.finished.connect(func(result: Dictionary):
		for k in result:
			flags[k] = result[k]
		print("STORY table → %s" % str(result))
		for c in cur.get("remember", []):              # what he'll write down from memory, for the wall
			wall.add(c)
		box.anchor_top = 1.0
		box.anchor_bottom = 1.0
		box.anchor_left = 0.5
		box.anchor_right = 0.5
		box.offset_top = -200
		box.offset_bottom = -40
		box.offset_left = -430
		box.offset_right = 430
		_next())
	ui.add_child(table)
	wall = Wall.new()
	wall.status_fn = evidence_status
	wall.visible = false
	wall.closed.connect(func():
		if str(cur.get("do", "")) == "home" and _in_task:
			_task_done({"pinned": wall.pinned(), "tied": wall.tied()}))
	ui.add_child(wall)
	dvr = Dvr.new()
	dvr.visible = false
	dvr.closed.connect(_dvr_closed)
	ui.add_child(dvr)
	news = News.new()
	news.visible = false
	news.closed.connect(_news_closed)
	ui.add_child(news)
	court = Court.new()
	court.visible = false
	court.finished.connect(_court_done)
	ui.add_child(court)
	shop = Shop.new()
	shop.finished.connect(_shop_done)
	ui.add_child(shop)
	dealer = Dealer.new()
	dealer.card_closed.connect(_dealer_card_closed)
	dealer.finance_done.connect(_finance_done)
	ui.add_child(dealer)
	pattern_ui = Pattern.new()
	pattern_ui.solved.connect(_pattern_solved)
	pattern_ui.closed.connect(_pattern_closed)
	ui.add_child(pattern_ui)
	erp_ui = Fluxora.new()
	erp_ui.solved.connect(_erp_solved)
	erp_ui.closed.connect(_erp_closed)
	ui.add_child(erp_ui)
	jigsaw = Jigsaw.new()
	jigsaw.solved.connect(_jigsaw_solved)
	jigsaw.closed.connect(_jigsaw_closed)
	ui.add_child(jigsaw)
	keypad = Keypad.new()
	keypad.closed.connect(_keypad_closed)
	keypad.tried.connect(_keypad_tried)
	ui.add_child(keypad)
	doorbell = Doorbell.new()
	doorbell.visible = false
	doorbell.closed.connect(_doorbell_closed)
	ui.add_child(doorbell)
	tasks = Tasks.new()
	tasks.visible = false
	tasks.finished.connect(_task_done)
	tasks.stage_changed.connect(_shot)
	tasks.dish_chosen.connect(_dish)
	ui.add_child(tasks)
	if not "--nobrush3d" in OS.get_cmdline_user_args():   # brushing in the bathroom in 3D (brush3d.gd; --nobrush3d: the
		                                                 # old close-up pictures)
		var b3 := preload("res://scripts/story/brush3d.gd").new()
		b3.city = city
		b3.story = self
		b3.shots = _shots
		add_child(b3)
		tasks.scene_chore = b3
	if not "--nodress3d" in OS.get_cmdline_user_args():   # getting dressed at his wardrobe in 3D (dress3d.gd; --nodress3d:
		var dr := preload("res://scripts/story/dress3d.gd").new()   # the old shirts on a card)
		dr.city = city
		dr.story = self
		dr.tasks = tasks
		dr.shots = _shots
		add_child(dr)
		tasks.scene_chores.append(dr)
	if not "--nodine3d" in OS.get_cmdline_user_args():   # meals at home at the table in 3D (dine3d.gd; --nodine3d: the
		var d3 := preload("res://scripts/story/dine3d.gd").new()   # old leaf picture)
		d3.city = city
		d3.story = self
		d3.shots = _shots
		add_child(d3)
		tasks.scene_meal = d3
	if not "--nordering" in OS.get_cmdline_user_args():  # ordering at eateries (order_screen.gd; --nordering: the old card)
		var os_ := preload("res://scripts/story/order_screen.gd").new()
		os_.story = self
		os_.shots = _shots
		os_.visible = false
		ui.add_child(os_)
		tasks.scene_order = os_
	prompt = _label(18, Color(1, 1, 1, 0.9))
	prompt.anchor_left = 0.5
	prompt.anchor_right = 0.5
	prompt.anchor_top = 0.62
	prompt.offset_left = -400
	prompt.offset_right = 400
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.visible = false
	ui.add_child(prompt)
	clock = _label(18, Color(0.9, 0.9, 0.9))
	clock.offset_left = 24
	clock.offset_top = 18
	ui.add_child(clock)
	_refresh()


func _label(size: int, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _say(line: Dictionary, arrow := true) -> void:
	var key := "%d:%d:%s" % [step, line_i, str(line.get("en", "")).left(12)]
	if line.has("pay") and not _paid.has(key) and fines:
		_paid[key] = true
		fines.sim.money += int(line["pay"])
		pass                                             # (handed over in the line itself: no notice)
	var p: Dictionary = data["people"].get(line["who"], {})
	who.text = tr_(p)
	if city and city.phone:
		city.phone.heard(tr_(p), tr_(line))
	who.add_theme_color_override("font_color", Color.html(str(p.get("colour", "#ffffff"))))
	said.text = tr_(line)
	# (what to press, said: the user, 2026-12-19 — a bare arrow didn't tell him Enter moved it on)
	hint.text = ("E / Enter: next  ▸" if lang == "en" else "E / Enter: அடுத்து  ▸") if arrow else ""
	box.visible = true
	_voice_line(str(line.get("who", "")), str(tr_(line)).strip_edges())


## The line spoken, when it has a voice (tools/voice/parler_voices.py: AI4Bharat Indic Parler-TTS, one clip a line and
## language, at res://assets/voice/<lang>/<id>.mp3, id = the first 16 hex of sha1("<who>|<the line as shown>")): the
## previous line stopped, this one played; a line without a clip (not made yet, or its text changed since) is silent.
## Karthik's thoughts (a line all in brackets) come quieter and roomier, baked into their clips. --novoice: off;
## --voicelog: each line's clip printed, found or missing (testing).
var _voice: AudioStreamPlayer
const NO_VOICE := "--novoice"


func _voice_line(who_k: String, text: String) -> void:
	if who_k == "" or text == "" or NO_VOICE in OS.get_cmdline_user_args():
		return
	var path := "res://assets/voice/%s/%s.mp3" % [lang, ("%s|%s" % [who_k, text]).sha1_text().left(16)]
	if _voice == null:
		_voice = AudioStreamPlayer.new()
		_voice.name = "Voice"
		_voice.bus = "Voice"                             # (its own level in the settings: audio_bus.gd)
		add_child(_voice)
	_voice.stop()
	if "--voicelog" in OS.get_cmdline_user_args():
		print("VOICE %s %s %s" % [who_k, path, "found" if ResourceLoader.exists(path) else "missing"])
	if ResourceLoader.exists(path):
		_voice.stream = load(path)
		_voice.play()


## The line acted: its speaker and everyone with them (the cast here, and Karthik on foot near them).
func _act_line(line: Dictionary) -> void:
	if acting == null:
		acting = preload("res://scripts/story/acting.gd").new()
		add_child(acting)
	var people := {}
	for k in cast:
		if is_instance_valid(cast[k]) and (cast[k] as Node3D).visible:
			people[k] = cast[k]
	if not people.has("karthik") and city and city.walker and city.walker.model:
		var near := false
		for k in people:
			near = near or (people[k] as Node3D).global_position.distance_to(city.walker.global_position) < 6.0
		if near:
			people["karthik"] = city.walker
	var moods := {}                                      # how each feels about Karthik shows (standing.gd), when he's there
	if people.has("karthik"):
		line = line.duplicate()
		var spk := str(line.get("who", ""))
		for k in people:
			if k != "karthik":
				moods[k] = standing.mood(str(k))
				standing.met(str(k))
		if spk != "karthik" and not line.has("emotion"):
			line["emotion"] = moods.get(spk, "neutral")
			line["intensity"] = "low"
		if line_i == 0 and spk != "karthik" and not line.has("gesture"):   # (opening a talk: their greeting)
			var g := standing.greeting(spk)
			if g != "":
				line["gesture"] = g
		if not line.has("to") and spk != "karthik":
			line["to"] = "karthik"
	var fk := "%d:%d" % [step, line_i]                   # a line's "feel": {who: {feeling: change}}, once
	if line.has("feel") and not _felt.has(fk):
		_felt[fk] = true
		for k in line["feel"]:
			for f in line["feel"][k]:
				standing.feel(str(k), str(f), float(line["feel"][k][f]), "step %d" % step)
	acting.line(line, people, moods)
	if _shots != "":                                     # (testing: a picture once the acting has begun)
		get_tree().create_timer(1.6).timeout.connect(_shot)


func _refresh() -> void:
	if ui == null:
		return
	var kind := str(cur.get("do", ""))
	backdrop.visible = step < 0 or kind in ["card", "jump"] or (kind == "talk" and cur.get("backdrop", false))
	big.visible = kind in ["card", "jump"]
	small.visible = kind in ["card", "jump"]
	box.visible = false
	goal.visible = kind in ["drive", "free", "meet", "home", "eat_out", "gigs", "climb", "covert", "keypad", "ask", "spot", "provoke", "act", "breakdown", "find_map", "dial",
		"dealer", "learn"] or (kind == "news" and cur.get("in_room", false))   # (the showroom told him nothing: no goal, no "E: look", the user, 2026-12-26)
	clock.visible = kind in ["drive", "free", "talk", "comfort_verdict", "deliver_verdict", "task", "lapse", "meet", "home", "eat_out", "gigs", "climb", "choose", "breakdown", "find_map"]
	if kind in ["talk", "choose"] and cur.has("goal"):   # (the corner's objective moves on with the story: not the ride
		goal.text = tr_(cur["goal"])                     #  he was on while the scooter lies dead, the user's choice)
	if step < 0:
		big.visible = false                          # (no title shown: the story's name would give it away)
		small.visible = true
		small.text = "Loading Coimbatore…" if lang == "en" else "கோயம்புத்தூர் ஏறுது…"
		return
	match kind:
		"card":
			Sfx.play(self, "chapter", null, -10.0, 0.0)      # (a low, warm swell under the card: synth.gd)
			var sfx_i := 0
			for snd in cur.get("sfx", []):                   # (a card's own sounds, in turn: "sfx": ["handcuffs", ...])
				var nm := str(snd)
				get_tree().create_timer(0.5 + sfx_i * 1.3).timeout.connect(func(): Sfx.play(self, nm, null, -6.0))
				sfx_i += 1
			big.text = tr_(cur.get("big", ""))
			small.text = tr_(cur.get("small", ""))
			if cur.get("missed", false) and not (flags.get("court_missed", []) as Array).is_empty():
				var names: Array = []
				for tg in flags["court_missed"]:
					names.append(tr_(_ev_name(str(tg))))
				small.text += ("\n\nWhat would have cleared him:\n" if lang == "en" else "\n\nஅவன விடுவிச்சிருக்கக்கூடியது:\n") \
					+ "\n".join(names)
		"jump":                                          # a cut: only the time and the place, no narration
			big.text = _clock12()
			small.text = tr_(data["places"][cur["to"]])
		"talk", "comfort_verdict", "deliver_verdict":
			_say(cur["lines"][line_i])
			_act_line(cur["lines"][line_i])
			var lw := str(cur["lines"][line_i]["who"])
			if _f2f and kind == "talk" and lw != "karthik" and lw != str(_f2f.get("who")) and cast.has(lw) \
					and (cast[lw] as Node3D).visible:      # (someone else in the room speaks: Divya after Amma; look at her)
				_f2f.play("Idle")
				_face_to_face(cast[lw])
			if _f2f and kind == "talk":                  # face to face: he talks when it's his line, listens to Karthik's
				_f2f.play("Talk" if str(cur["lines"][line_i]["who"]) == str(_f2f.get("who")) else "Idle")
		"drive":
			_drive_goal()
			if cur.has("ride_talk") and _ride_i >= 0 and _ride_i < cur["ride_talk"]["lines"].size():
				_say(cur["ride_talk"]["lines"][_ride_i], false)
		"free":
			goal.text = tr_(cur["goal"])
		"dial":                                          # (whom to ring and how: it never showed, the user 2026-12-20)
			goal.text = tr_(cur.get("goal", {}))
		"choose":
			who.text = ""
			var lines: Array = [tr_(cur["prompt"]), ""]
			for i in cur["options"].size():
				var o: Dictionary = cur["options"][i]
				if _short(o):                            # can't pay for it: shown, but out of reach
					lines.append("%d   %s   %s" % [i + 1, tr_(o["text"]), "(not enough in your wallet)" if lang == "en" else "(பர்ஸ்ல போதுமான காசு இல்ல)"])
				elif _shaken(o):                         # too stressed for this one: shown, but out of reach
					lines.append("%d   %s" % [i + 1, tr_(o.get("shaken", {"en": "(you can't, now)", "ta": "(இப்போ முடியாது)"}))])
				else:
					lines.append("%d   %s" % [i + 1, tr_(o["text"])])
			said.text = "\n".join(lines)
			hint.text = ("Press 1 – %d" if lang == "en" else "1 – %d அழுத்துங்க") % cur["options"].size()
			box.visible = true


func _shot() -> void:
	if _shots == "":
		return
	var view: Camera3D = null
	for a in OS.get_cmdline_user_args():                 # (testing: --storyview=x,y,z,lx,ly,lz shoots from there instead, heights above the ground)
		if a.begins_with("--storyview="):
			var v := a.get_slice("=", 1).split_floats(",")
			if v.size() == 6:
				view = Camera3D.new()
				add_child(view)
				var g0: float = city.streamer.height_at(v[0], v[2])     # (heights above the ground there)
				var g1: float = city.streamer.height_at(v[3], v[5])
				view.global_position = Vector3(v[0], v[1] + (g0 if not is_nan(g0) else 0.0), v[2])
				view.look_at(Vector3(v[3], v[4] + (g1 if not is_nan(g1) else 0.0), v[5]))
				view.current = true
				if "--shotlight" in OS.get_cmdline_user_args():   # (a flash on the camera: what stands in the dark)
					var fl := DirectionalLight3D.new()
					fl.light_energy = 1.2
					view.add_child(fl)
	for i in 3:                                          # (a room just loaded draws a frame or two later)
		await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if view:
		view.queue_free()
	img.save_jpg("%s/story_%02d.jpg" % [_shots, _shot_n], 0.85)
	print("STORYSHOT %02d step %d %s line %d" % [_shot_n, step, str(cur.get("do", "")), line_i])
	_shot_n += 1
