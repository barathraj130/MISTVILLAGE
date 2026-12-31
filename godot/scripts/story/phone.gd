extends Control
## Karthik's phone (GAME_DESIGN.md §8: the phone is the menu). P holds it up and puts it away; the mouse taps it.
## Apps:
##   Notes      what he has to do: the story's goals land here (no goal line on the screen), the newest on top
##   Messages   texts from people (the story sends them)
##   Contacts   people he can reach, with where they are and when
##   Map        the places pinned for him (the story's leads)
##   Camera     a viewfinder over the world: left click takes a photo. Things the story is looking for ("targets":
##              a node, a tag) are recognised when they're in the middle of the picture and near enough
##   Recorder   records what people say while it runs (story.gd hands it every line); a recording is evidence
##   Photos     the photos and recordings, to look at again
##   Tamil Nilam  the state's land-records service (when the story gives it him: enable_nilam): an application for a
##              patta extract, district, taluk and village from its lists, the survey numbers typed in, ₹50 by UPI
## A buzz and a dot on the phone's corner when something new arrives; a ringing call slides it up by itself
## (Enter or Answer). Nothing on the phone is narration: it is what is on the phone.
const Prof := preload("res://scripts/drive/prof.gd")
const PK := preload("res://scripts/ui/phone_kit.gd")
const Hud := preload("res://scripts/ui/hud_style.gd")

signal photo_taken(tag: String)
signal recording_stopped(clip: Dictionary)
signal call_answered
signal opened_app(app: String)
signal rider_answer(accepted: bool)            # the delivery app: an order taken (or turned down)
signal otp_done                                # the delivery app: the customer's code typed in right
signal rider_cancel                            # the delivery app: the order under way cancelled (its fine: the story)
signal dialled(contact: Dictionary)            # a call he made (a contact tapped): it rings out, then they speak
signal nilam_done(ok: bool, form: Dictionary)  # a Tamil Nilam application paid for (ok: the land is where he said)

const W := 300.0
const H := 560.0
var e_blocked := false                 # (bus_ride.gd: E is the bus stop's, not the ringing phone's)
var APPS := ["notes", "messages", "contacts", "map", "camera", "recorder", "photos", "rider", "vandi"]   # (+ "case" from the night
                                                                                                  #  of the murder, "nilam")
const APP_NAME := {"notes": ["Notes", "குறிப்பு"], "messages": ["Messages", "மெசேஜ்"], "contacts": ["Contacts", "தொடர்புகள்"],
	"map": ["Map", "மேப்"], "camera": ["Camera", "கேமரா"], "recorder": ["Recorder", "ரெக்கார்டர்"], "photos": ["Photos", "படங்கள்"],
	"rider": ["QuickBite", "குவிக்பைட்"], "vandi": ["Vandi", "வண்டி"], "nilam": ["Tamil Nilam", "தமிழ் நிலம்"], "case": ["The night", "அந்த ராத்திரி"]}
const APP_COL := {"notes": Color(0.95, 0.75, 0.2), "messages": Color(0.25, 0.7, 0.35), "contacts": Color(0.3, 0.55, 0.9),
	"map": Color(0.2, 0.65, 0.6), "camera": Color(0.35, 0.35, 0.4), "recorder": Color(0.85, 0.25, 0.25),
	"photos": Color(0.75, 0.4, 0.8), "rider": Color(0.9, 0.35, 0.1), "vandi": Color(0.95, 0.78, 0.1), "nilam": Color(0.1, 0.45, 0.3),
	"case": Color(0.55, 0.45, 0.3)}
const BG := Color(0.07, 0.08, 0.1)
const FG := Color(0.95, 0.95, 0.97)
const DIM := Color(0.6, 0.62, 0.68)

var lang := "en"
var city                                       # city_test.gd (the clock, the wallet, the walker's camera)
var is_open := false
var app := ""
var notes: Array = []                          # [{"text": {en, ta}, "done": bool}]
var statements: Array = []                     # what people told him (citizens.gd interviews): [{"who", "text", "how"}],
											   #  the newest first; under his notes, in his own words
var messages: Array = []                       # [{"from": {en, ta}, "text": {en, ta}, "time": "9:52 PM", "read": bool}]
var contacts: Array = []                       # [{"name": {en, ta}, "number": "98...", "where": {en, ta}}]
var pins: Array = []                           # [{"place": key, "label": {en, ta}}]
var photos: Array = []                         # [{"tex": Texture2D, "tag": "", "label": {en, ta}}] or recordings:
                                               #   [{"lines": [[who, text]...], "tag": "", "label": {en, ta}}]
var targets: Array = []                        # [{"node": Node3D, "tag": "", "label": {en, ta}, "reach": metres}]
var recording := false
var taken := false                             # handed over (at the station): P finds an empty pocket
var unread := 0
var ringing := {}                              # an incoming call: {"from": {en, ta}}
var calling := {}                              # a call going out: the contact, until it's picked up
var _call_t := 0.0
var rider := {}                                # the delivery app's screen: {"mode": offer | job | otp, "app", "lines", "code",
                                               #  "typed", "decline": label of the turn-down button}
var nilam := {}                                # the land-records form: taluk, village, survey numbers, the field typed in, its stage
const TALUKS := ["Coimbatore North", "Coimbatore South", "Perur", "Madukkarai", "Sulur", "Pollachi"]
const VILLAGES := {"Coimbatore North": ["Ganapathy", "Saravanampatti", "Thudiyalur"], "Coimbatore South": ["Ukkadam", "Selvapuram", "Kuniyamuthur"],
	"Perur": ["Perur", "Theethipalayam", "Pudhur Vayal", "Alandurai", "Madampatti"], "Madukkarai": ["Madukkarai", "Myleripalayam", "Chettipalayam"],
	"Sulur": ["Sulur", "Kannampalayam", "Irugur"], "Pollachi": ["Pollachi", "Kinathukadavu", "Zaminkaliyapuram"]}
var _rec: Array = []
var _rec_t := 0.0
var _view := -1                                # Photos / Messages: the one open (-1: the list)
var _slide := 0.0                              # 0 put away … 1 held up
var _t := 0.0
var _flash := 0.0
var _snap := false
var _p_down := false
var _buzz: AudioStreamPlayer
var font: Font


func _ready() -> void:
	font = Hud.font(400)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_buzz = AudioStreamPlayer.new()
	_buzz.stream = _tone([[180.0, 0.18], [0.0, 0.08], [180.0, 0.18]], 0.5, true)
	_buzz.volume_db = -8.0
	add_child(_buzz)
	for arg in OS.get_cmdline_user_args():            # (testing: --phoneclick=SECS,APP: up, a real click on the app)
		if arg.begins_with("--phoneclick="):
			var pv := arg.get_slice("=", 1).split(",")
			get_tree().create_timer(float(pv[0])).timeout.connect(func():
				hold(true)
				await get_tree().create_timer(1.0).timeout
				var at: Vector2 = _app_rect(APPS.find(pv[1])).get_center()
				print("PHONECLICK before: open=%s app='%s' mouse_mode=%d at %s" % [is_open, app, Input.mouse_mode, at])
				for down in [true, false]:
					var ev := InputEventMouseButton.new()
					ev.button_index = MOUSE_BUTTON_LEFT
					ev.pressed = down
					ev.position = at
					ev.global_position = at
					Input.parse_input_event(ev)
					await get_tree().process_frame
				await get_tree().create_timer(0.5).timeout
				var hov = get_viewport().gui_get_hovered_control() if get_viewport().has_method("gui_get_hovered_control") else null
				print("PHONECLICK after: open=%s app='%s' hovered=%s" % [is_open, app, hov.get_path() if hov else "none"]))
	for arg in OS.get_cmdline_user_args():            # (testing: --snapat=SECS,PATH a screenshot, then quit)
		if arg.begins_with("--snapat="):
			var v := arg.get_slice("=", 1).split(",")
			get_tree().create_timer(float(v[0])).timeout.connect(func():
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_jpg(v[1], 0.85)
				get_tree().quit())
	for arg in OS.get_cmdline_user_args():            # (testing: --phoneshow=APP holds it up at that app after a while)
		if arg.begins_with("--phoneshow="):
			get_tree().create_timer(12.0).timeout.connect(func():
				note({"en": "Drive Raghavan sir to the office in Gandhipuram, smoothly.", "ta": "ராகவன் சார ஆஃபீஸ் கூட்டிட்டு போங்க"})
				message({"en": "Divya", "ta": "திவ்யா"}, {"en": "Anna, fees on Friday. Don't forget!!", "ta": "அண்ணா, வெள்ளி ஃபீஸ்!!"})
				add_contact({"name": {"en": "Kathir (CCTV repair)", "ta": "கதிர்"}, "number": "98431 •••••", "where": {"en": "Saibaba Colony, 10 AM – 7 PM", "ta": "சாயிபாபா காலனி"}})
				hold(true)
				_open_app(arg.get_slice("=", 1) if arg.get_slice("=", 1) != "home" else ""))


func L(en: String, ta: String) -> String:
	return ta if lang == "ta" else en


func t_(d) -> String:
	if d is Dictionary:
		return str(d.get(lang, d.get("en", "")))
	return str(d)


# ---- what the story puts on it ----
func note(text, buzz := true) -> void:
	for n in notes:
		n["done"] = true
	notes.push_front({"text": text, "done": false})
	if buzz:
		_arrive()


func message(from, text, time := "") -> void:
	messages.push_front({"from": from, "text": text, "time": time if time != "" else _now(), "read": false})
	_arrive()


## The numbers he has from the start (the user, 2026-12-19: Contacts opened on an empty page): home, and sir. A
## call to one of them, when the story isn't waiting on it, is answered in a line ("reply").
const BASE_CONTACTS := [
	{"id": "amma", "name": {"en": "Amma", "ta": "அம்மா"}, "number": "94431 •••••", "where": {"en": "Home", "ta": "வீடு"},
		"reply": ["Amma", "Kanna, I'm at the vegetable shop. Is everything all right? Call me later, da.",
			"கண்ணா, காய்கறிக் கடையில இருக்கேன். எல்லாம் சரி தானே? அப்புறம் கூப்பிடு டா."]},
	{"id": "divya", "name": {"en": "Divya", "ta": "திவ்யா"}, "number": "97890 •••••", "where": {"en": "Sister", "ta": "தங்கச்சி"},
		"reply": ["Divya", "Anna, I'm in class! Message me. Bye!", "அண்ணா, கிளாஸ்ல இருக்கேன்! மெசேஜ் பண்ணு. பை!"]},
	{"id": "road_mechanic", "name": {"en": "Roadside mechanic", "ta": "ரோட்சைட் மெக்கானிக்"}, "number": "98940 •••••", "where": {"en": "Comes to you", "ta": "நேரில் வருவார்"}},
	{"id": "raghavan", "name": {"en": "Raghavan sir", "ta": "ராகவன் சார்"}, "number": "98422 •••••", "where": {"en": "Work", "ta": "வேலை"},
		"reply": ["", "(It rings and rings. No answer.)", "(அடிக்குது, அடிக்குது. யாரும் எடுக்கல.)"]},
]


func _base_contacts() -> void:
	var have := {}
	for k in contacts:
		have[str(k.get("id", ""))] = true
	var add: Array = []
	for c in BASE_CONTACTS:
		if not have.has(str(c["id"])):
			add.append(c.duplicate(true))
	if not add.is_empty():
		contacts = add + contacts


func add_contact(c: Dictionary) -> void:
	for k in contacts:                           # (once: Bala's number may be there already, from the bills)
		if c.has("id") and str(k.get("id", "")) == str(c["id"]):
			return
	contacts.append(c)
	_arrive()


func pin(place: String, label) -> void:
	for p in pins:                               # (pinned once: a step may pin what's already on it)
		if str(p.get("place", "")) == place:
			return
	pins.push_front({"place": place, "label": label})


## The delivery app: an order pings in and the phone comes up by itself (a rider looks at once); Accept or turn
## it down (rider_answer). A job: the order being done, on the app's screen. An OTP: the keypad for the customer's code.
func rider_offer(app, lines: Array, decline = null, choices: Array = []) -> void:
	rider = {"mode": "offer", "app": app, "lines": lines, "decline": decline if decline != null else {"en": "Decline", "ta": "வேண்டாம்"}}
	if choices.size() > 1:                     # (several orders to pick from: each [line, line, line], a card each; tap one,
		rider["choices"] = choices             #  or 1-3, then Accept takes it: rider["pick"]. The user, 2026-12-30: "allow
		rider["pick"] = 0                      #  me to pick the delivery, not only a fixed one")
	_ping()
	hold(true)
	_open_app("rider")


func rider_job(app, lines: Array, cancel = null) -> void:
	rider = {"mode": "job", "app": app, "lines": lines}
	if cancel != null:                         # (what cancelling now costs, shown on its button: a tap, then a second
		rider["cancel"] = cancel               #  tap to be sure, the user 2026-12-29 "cancel a delivery midway")


func rider_otp(app, lines: Array, code: String) -> void:
	rider = {"mode": "otp", "app": app, "lines": lines, "code": code, "typed": ""}
	hold(true)
	_open_app("rider")


## DigiLocker (the government's own document wallet, its real name: a public service) open on his phone, held out
## to a traffic constable: the licence, the vehicle's RC, its insurance, each marked as issued and verified.
## docs: {"name", "dl", "plate", "model", "insurance"}. put_docs_away() closes it.
var docs := {}


func show_docs(d: Dictionary) -> void:
	docs = d
	hold(true)
	_open_app("digilocker")


func put_docs_away() -> void:
	if app == "digilocker":
		_open_app("")
		hold(false)
	docs = {}


func rider_clear() -> void:
	rider = {}
	if app == "rider":
		_open_app("")


func _ping() -> void:
	if _buzz and is_inside_tree() and not taken:
		_buzz.play()


func _rider_key(k: String) -> void:
	if str(rider.get("mode", "")) != "otp":
		return
	var t := str(rider["typed"])
	if k == "⌫":
		t = t.left(maxi(t.length() - 1, 0))
	elif t.length() < 4:
		t += k
	rider["typed"] = t
	if t.length() == 4:
		if t == str(rider["code"]):
			rider = {"mode": "job", "app": rider["app"], "lines": [{"en": "Delivered ✓", "ta": "டெலிவரி ஆச்சு ✓"}]}
			get_tree().create_timer(0.8).timeout.connect(func():
				hold(false)
				otp_done.emit())
		else:
			rider["typed"] = ""
			rider["wrong"] = 1.0


func _rider_keys() -> Array:
	var s := _screen()
	var out: Array = []
	var w := (s.size.x - 40.0) / 3.0
	var labels := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "", "0", "⌫"]
	for i in 12:
		if labels[i] != "":
			out.append([Rect2(s.position.x + 12.0 + (i % 3) * (w + 8.0), s.end.y - 214.0 + floori(i / 3.0) * 52.0, w, 44.0), labels[i]])   # (at the foot)
	return out


## The order under way: its Cancel button, the width of the screen at its foot.
func _rider_cancel_btn() -> Rect2:
	var s := _screen()
	return Rect2(s.position.x + 12.0, s.end.y - 80.0, s.size.x - 24.0, 56.0)


## A tap on Cancel: the first asks again (the fine in red), a second within 4 s cancels it.
func rider_cancel_tap() -> void:
	if str(rider.get("mode", "")) != "job" or not rider.has("cancel"):
		return
	if float(rider.get("confirm", 0.0)) <= 0.0:
		rider["confirm"] = 4.0
		return
	rider = {"mode": "job", "app": rider["app"], "lines": [{"en": "Order cancelled", "ta": "ஆர்டர் ரத்து"}]}
	rider_cancel.emit()


func _rider_choice_rect(i: int) -> Rect2:
	var s := _screen()
	return Rect2(s.position.x + 8.0, s.position.y + 112.0 + i * 90.0, s.size.x - 16.0, 82.0)


func _rider_btn(i: int) -> Rect2:
	var s := _screen()
	return Rect2(s.position.x + 12.0 + i * (s.size.x * 0.5 - 6.0), s.end.y - 80.0, s.size.x * 0.5 - 18.0, 56.0)


## The land-records app on his phone, for an application: "want" is what the land really is ({taluk, village,
## from, to}); what he fills in decides whether it's found.
func enable_nilam(want: Dictionary) -> void:
	if not "nilam" in APPS:
		APPS.append("nilam")
	nilam = {"want": want, "taluk": 0, "village": 0, "from": "", "to": "", "field": "from", "stage": "form", "msg": ""}
	_ping()


func _nilam_villages() -> Array:
	return VILLAGES[TALUKS[int(nilam["taluk"])]]


func _nilam_key(k: String) -> void:
	if str(nilam.get("stage", "")) != "form":
		return
	var f := str(nilam["field"])
	var t := str(nilam[f])
	if k == "⌫":
		t = t.left(maxi(t.length() - 1, 0))
	elif t.length() < 3:
		t += k
	nilam[f] = t
	if f == "from" and t.length() == 3:
		nilam["field"] = "to"


## Its rows: [rect, what] for the form's taps (the taluk's and village's arrows, the two numbers, the keys, submit).
func _nilam_rects() -> Array:
	var s := _screen()
	var x0 := s.position.x + 10.0
	var w := s.size.x - 20.0
	var out: Array = []
	out.append([Rect2(x0, s.position.y + 112.0, 36.0, 34.0), "taluk-"])
	out.append([Rect2(x0 + w - 36.0, s.position.y + 112.0, 36.0, 34.0), "taluk+"])
	out.append([Rect2(x0, s.position.y + 168.0, 36.0, 34.0), "village-"])
	out.append([Rect2(x0 + w - 36.0, s.position.y + 168.0, 36.0, 34.0), "village+"])
	out.append([Rect2(x0, s.position.y + 226.0, w * 0.5 - 6.0, 34.0), "from"])
	out.append([Rect2(x0 + w * 0.5 + 6.0, s.position.y + 226.0, w * 0.5 - 6.0, 34.0), "to"])
	var kw := (w - 16.0) / 3.0
	var labels := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "", "0", "⌫"]
	for i in 12:
		if labels[i] != "":
			out.append([Rect2(x0 + (i % 3) * (kw + 8.0), s.position.y + 272.0 + floori(i / 3.0) * 40.0, kw, 34.0), labels[i]])
	out.append([Rect2(x0, s.end.y - 50.0, w, 40.0), "submit"])
	return out


func _nilam_tap(what: String) -> void:
	match str(nilam.get("stage", "")):
		"form":
			match what:
				"taluk-", "taluk+":
					nilam["taluk"] = (int(nilam["taluk"]) + (1 if what == "taluk+" else -1) + TALUKS.size()) % TALUKS.size()
					nilam["village"] = 0
				"village-", "village+":
					var n := _nilam_villages().size()
					nilam["village"] = (int(nilam["village"]) + (1 if what == "village+" else -1) + n) % n
				"from", "to":
					nilam["field"] = what
				"submit":
					if str(nilam["from"]).length() < 3 or str(nilam["to"]).length() < 3:
						nilam["msg"] = L("Enter the survey numbers.", "சர்வே எண்கள போடுங்க.")
						return
					nilam["stage"] = "pay"
					nilam["msg"] = ""
				_:
					_nilam_key(what)
		"pay":
			if what == "submit":
				var want: Dictionary = nilam["want"]
				var ok: bool = TALUKS[int(nilam["taluk"])] == str(want["taluk"]) and _nilam_villages()[int(nilam["village"])] == str(want["village"]) \
					and str(nilam["from"]) == str(want["from"]) and str(nilam["to"]) == str(want["to"])
				if city and city.fines:
					city.fines.sim.money -= 50
				var form := {"taluk": TALUKS[int(nilam["taluk"])], "village": _nilam_villages()[int(nilam["village"])], "from": nilam["from"], "to": nilam["to"]}
				if ok:
					nilam["stage"] = "done"
					nilam["msg"] = L("Application no. TN-NLM-2026-0884213\nPatta extract: ready in 15 working days.\nYou will get an SMS.",
						"விண்ணப்ப எண் TN-NLM-2026-0884213\nபட்டா நகல்: 15 வேலை நாள்ல கிடைக்கும்.\nSMS வரும்.")
				else:
					nilam["stage"] = "form"
					nilam["msg"] = L("No records found for survey nos. %s–%s in %s village. (₹50 not refunded.)" % [form["from"], form["to"], form["village"]],
						"%s கிராமத்துல சர்வே எண் %s–%s பதிவு இல்ல. (₹50 திரும்ப வராது.)" % [form["village"], form["from"], form["to"]])
				nilam_done.emit(ok, form)


func call_from(from) -> void:
	ringing = {"from": from}
	_ring_sound(true)
	hold(true)


func target(node: Node3D, tag: String, label, reach := 6.0) -> void:
	targets.append({"node": node, "tag": tag, "label": label, "reach": reach})


func clear_targets() -> void:
	targets.clear()


## A spoken line, while the recorder runs.
func heard(who: String, text: String) -> void:
	if recording:
		_rec.append([who, text])


func has_photo(tag: String) -> bool:
	for p in photos:
		if str(p.get("tag", "")) == tag:
			return true
	return false


func _arrive() -> void:
	unread += 1
	if taken:
		return
	if _buzz and is_inside_tree():
		_buzz.play()


func _now() -> String:
	if city and city.fines:
		var m: float = city.fines.sim.minute
		var h := floori(m / 60.0) % 24
		return "%d:%02d %s" % [12 if h % 12 == 0 else h % 12, floori(fmod(m, 60.0)), "AM" if h < 12 else "PM"]
	return ""


# ---- holding it ----
func hold(up: bool) -> void:
	if up == is_open:
		return
	is_open = up
	if up:
		unread = 0
		_view = -1
		if ringing.is_empty() and app == "camera":
			app = ""
		mouse_filter = Control.MOUSE_FILTER_STOP
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		if not ringing.is_empty():                 # (a call can't be put away: answer it)
			is_open = true
			return
		app = "" if app == "camera" else app
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		if city and city.walker and city.walker.active:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(dt: float) -> void:
	var _p0 := Time.get_ticks_usec()
	_process_timed(dt)
	Prof.add("phone", _p0)


func _process_timed(dt: float) -> void:
	_t += dt
	if not "case" in APPS:                               # ("The night": his notes on the case, once there is one — not
		var st = city.story if city and "story" in city else null   #  before Raghavan sir is killed, the user 2026-12-26)
		if st and st.get("flags") is Dictionary and (st.flags.get("raghavan_dead", false) or "--interviewtest" in OS.get_cmdline_user_args()):
			APPS.append("case")
	_slide = move_toward(_slide, 1.0 if is_open else 0.0, dt * 5.0)
	_flash = maxf(_flash - dt * 3.0, 0.0)
	if rider.has("wrong"):
		rider["wrong"] = maxf(float(rider["wrong"]) - dt * 2.0, 0.0)
	if float(rider.get("confirm", 0.0)) > 0.0:
		rider["confirm"] = maxf(float(rider["confirm"]) - dt, 0.0)
	if recording:
		_rec_t += dt
	if not calling.is_empty():                     # it rings at their end; then they pick up (the talk is theirs)
		_call_t -= dt
		if _call_t <= 0.0:
			var c := calling
			calling = {}
			hold(false)
			dialled.emit(c)
			var st = city.story if city and "story" in city else null
			var waiting: bool = st != null and str(st.cur.get("do", "")) == "dial" and str(st.cur.get("who", "")) == str(c.get("id", ""))
			if c.has("reply") and not waiting and city and city.get("hud"):
				var rp: Array = c["reply"]
				city.hud.say(str(rp[0]), str(rp[2] if lang == "ta" else rp[1]), 4.0)
	var p := Input.is_key_pressed(KEY_P)
	if p and not _p_down and not _blocked() and not taken:
		if app == "camera" and is_open:
			_open_app("")
		else:
			hold(not is_open)
	_p_down = p
	queue_redraw()


func _blocked() -> bool:
	var st = city.story if city and "story" in city else null
	return st != null and st.tasks and st.tasks.visible


func _rect() -> Rect2:
	var vs := get_viewport_rect().size
	var y := lerpf(vs.y + 20.0, vs.y - H - 30.0, _ease(_slide))
	return Rect2(vs.x - W - 40.0, y, W, H)


func _ease(x: float) -> float:
	return 1.0 - pow(1.0 - x, 3.0)


func _screen() -> Rect2:
	return _rect().grow_individual(-12.0, -42.0, -12.0, -40.0)


func _app_rect(i: int) -> Rect2:
	var s := _screen()
	var cw := (s.size.x - 30.0) / 3.0
	return Rect2(s.position.x + 15.0 + (i % 3) * cw + 8.0, s.position.y + 60.0 + floori(i / 3.0) * 110.0, cw - 16.0, cw - 16.0)


## The Map app's button for the whole city's map and its search (city_map.gd open_search).
func _map_btn() -> Rect2:
	var s := _screen()
	return Rect2(s.position.x + 8.0, s.end.y - 62.0, s.size.x - 16.0, 50.0)


## Vandi: the destination line, then the auto's and the cab's cards (0, 1), and under them a cancel button (2).
func _vandi_row(i: int) -> Rect2:
	var s := _screen()
	return Rect2(s.position.x + 8.0, s.position.y + 120.0 + i * 84.0, s.size.x - 16.0, 74.0)


func _vandi_dest() -> Rect2:
	var s := _screen()
	return Rect2(s.position.x + 8.0, s.position.y + 64.0, s.size.x - 16.0, 50.0)


func _vandi(s: Rect2) -> void:
	var rh = city.ride_hail if city and "ride_hail" in city else null
	if rh == null:
		return
	var x := s.position.x + 18.0
	if rh.busy:
		_card(_vandi_row(0), true)
		var r0 := _vandi_row(0)
		var st: String = {"waiting": L("On its way · %d min" % rh.eta_min, "வருது · %d நிமிஷம்" % rh.eta_min),
			"coming": L("Almost there", "கிட்ட வந்தாச்சு"), "here": L("Waiting for you by the road", "ரோட்டு ஓரத்துல காத்திருக்கு"),
			"riding": L("On the way to %s" % rh.dest_name(), "%s போறோம்" % rh.dest_name())}.get(rh.state, "")
		Hud.text(self, Vector2(x, r0.position.y + 28.0), (L("Auto", "ஆட்டோ") if rh.kind == "auto" else L("Cab", "கார்")) + " · ₹%d" % rh.fare, 17.0, PK.FG, 700)
		Hud.text(self, Vector2(x, r0.position.y + 52.0), st, 14.0, APP_COL["vandi"], 500)
		if rh.state in ["waiting", "coming"]:
			PK.pill(self, _vandi_row(2).grow(-10.0), L("Cancel ride", "சவாரி வேண்டாம்"), PK.RED)
		return
	var m: float = rh.trip_m()
	var many: bool = rh.dests().size() > 1
	if many:                                          # (where to: tapped, the next place)
		_card(_vandi_dest(), true)
	Hud.text(self, Vector2(x, s.position.y + 84.0), L("To %s" % rh.dest_name(), "%s" % rh.dest_name()), 15.0, PK.FG, 600)
	if m > 0.0:
		Hud.text(self, Vector2(x, s.position.y + 104.0), "%.1f km" % (m / 1000.0), 13.0, PK.DIM, 400)
	if many:
		Hud.text(self, Vector2(s.position.x, s.position.y + 94.0), L("Change ›", "மாத்த ›"), 13.0, APP_COL["vandi"], 600,
			HORIZONTAL_ALIGNMENT_RIGHT, s.size.x - 24.0)
	var no: String = rh.refuse()
	for i in 2:
		var r := _vandi_row(i)
		var k := "auto" if i == 0 else "taxi"
		_card(r, no == "")
		Hud.text(self, Vector2(x, r.position.y + 30.0), L("Auto rickshaw", "ஆட்டோ") if i == 0 else L("Cab", "கார் (டாக்சி)"), 17.0,
			PK.FG if no == "" else PK.DIM, 700)
		Hud.text(self, Vector2(x, r.position.y + 54.0), L("Cheaper · 3 seats", "குறைவு · 3 பேர்") if i == 0 else L("AC · 4 seats", "ஏசி · 4 பேர்"), 13.0, PK.DIM, 400)
		if m > 0.0:
			Hud.text(self, Vector2(r.position.x, r.position.y + 42.0), "₹%d" % rh.fare_for(k, m), 20.0, PK.FG if no == "" else PK.DIM, 700,
				HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 16.0)
	if no != "":
		_wrap(Vector2(x, _vandi_row(2).position.y + 24.0), no, 14, PK.DIM, s.size.x - 36.0, 3)


func _row(i: int, h := 64.0) -> Rect2:
	var s := _screen()
	return Rect2(s.position.x + 8.0, s.position.y + 56.0 + i * (h + 6.0), s.size.x - 16.0, h)


func _back_rect() -> Rect2:
	var r := _rect()
	return Rect2(r.get_center().x - 40.0, r.end.y - 34.0, 80.0, 26.0)


# ---- input ----
func _gui_input(e: InputEvent) -> void:
	if not is_open:
		return
	if app == "camera":
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_take_photo()
		accept_event()
		return
	if not (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT):
		return
	accept_event()
	_tap(e.position)


## A click on it. (Taken in _input too, before anything else on the screen: a Control over it caught the clicks
## and no app would open — the user, 2026-12-19.)
func _tap(q: Vector2) -> void:
	if not ringing.is_empty():
		var s := _screen()
		if Rect2(s.position.x + 20.0, s.end.y - 90.0, s.size.x - 40.0, 60.0).has_point(q):
			answer()
		return
	if _back_rect().has_point(q):
		_back()
		return
	if not _rect().has_point(q):
		hold(false)
		return
	match app:
		"":
			for i in APPS.size():
				if _app_rect(i).has_point(q):
					_open_app(APPS[i])
		"messages":
			if _view < 0:
				for i in mini(messages.size(), 6):
					if _row(i).has_point(q):
						_view = i
						messages[i]["read"] = true
		"contacts":
			for i in mini(contacts.size(), 6):
				if _row(i, 70.0).has_point(q):
					calling = contacts[i]
					_call_t = 2.5
		"map":                                       # a place tapped: the way there on his maps (the user, 2026-12-20)
			if _map_btn().has_point(q) and city and city.get("map"):   # the whole map, to search and go (the user, 2026-12-21)
				hold(false)
				city.map.open_search()
				return
			for i in mini(pins.size(), 6):
				if _row(i, 46.0).has_point(q):
					var st = city.story if city and "story" in city else null
					if st and city.get("map"):
						var pp: Vector3 = st.place_pos(str(pins[i]["place"]))
						city.map.pin = Vector2(pp.x, pp.z)
						if city.get("hud"):
							city.hud.warn(L("Route set: follow the blue line", "வழி போட்டாச்சு: நீலக் கோட்டைப் பின்பற்றுங்க"), 3.0)
						hold(false)
		"photos":
			if _view < 0:
				for i in mini(photos.size(), 8):
					if _thumb(i).has_point(q):
						_view = i
			else:
				_view = -1
		"vandi":                                      # an auto or a cab to his vehicle (city/ride_hail.gd)
			var rh = city.ride_hail if city and "ride_hail" in city else null
			if rh == null:
				return
			if rh.busy:
				if _vandi_row(2).has_point(q) and rh.state in ["waiting", "coming"]:
					rh.press()
				return
			if _vandi_dest().has_point(q):
				rh.next_dest()
				return
			for i in 2:
				if _vandi_row(i).has_point(q) and rh.refuse() == "":
					var no: String = rh.book("auto" if i == 0 else "taxi")
					if no != "" and city.get("hud"):
						city.hud.warn(no, 3.0)
					elif no == "":
						hold(false)
		"recorder":
			var s := _screen()
			if Rect2(s.get_center() - Vector2(60, 60), Vector2(120, 120)).has_point(q):
				_toggle_rec()
		"nilam":
			for r in _nilam_rects():
				if (r[0] as Rect2).has_point(q):
					_nilam_tap(str(r[1]))
					break
		"rider":
			match str(rider.get("mode", "")):
				"offer":
					if _rider_btn(1).has_point(q):
						_rider_take(true)
					elif _rider_btn(0).has_point(q):
						_rider_take(false)
					else:
						for i in (rider.get("choices", []) as Array).size():
							if _rider_choice_rect(i).has_point(q):
								rider["pick"] = i
				"otp":
					for k in _rider_keys():
						if (k[0] as Rect2).has_point(q):
							_rider_key(str(k[1]))
				"job":
					if rider.has("cancel") and _rider_cancel_btn().has_point(q):
						rider_cancel_tap()


func _unhandled_key_input(e: InputEvent) -> void:
	if not is_open or not (e is InputEventKey) or not e.pressed or e.echo:
		return
	if not ringing.is_empty() and (e.keycode == KEY_ENTER or e.keycode == KEY_KP_ENTER or (e.keycode == KEY_E and not e_blocked)):
		answer()
		get_viewport().set_input_as_handled()
	elif app == "rider" and str(rider.get("mode", "")) == "otp" and (e.keycode >= KEY_0 and e.keycode <= KEY_9 or e.keycode == KEY_BACKSPACE):
		_rider_key("⌫" if e.keycode == KEY_BACKSPACE else str(e.keycode - KEY_0))
		get_viewport().set_input_as_handled()
	elif app == "nilam" and str(nilam.get("stage", "")) == "form" and (e.keycode >= KEY_0 and e.keycode <= KEY_9 or e.keycode == KEY_BACKSPACE):
		_nilam_key("⌫" if e.keycode == KEY_BACKSPACE else str(e.keycode - KEY_0))
		get_viewport().set_input_as_handled()
	elif app == "nilam" and (e.keycode == KEY_ENTER or e.keycode == KEY_KP_ENTER):
		_nilam_tap("submit")
		get_viewport().set_input_as_handled()
	elif app == "rider" and str(rider.get("mode", "")) == "offer" and rider.has("choices") and e.keycode >= KEY_1 \
			and e.keycode < KEY_1 + (rider["choices"] as Array).size():
		rider["pick"] = e.keycode - KEY_1
		get_viewport().set_input_as_handled()
	elif app == "rider" and str(rider.get("mode", "")) == "offer" and (e.keycode == KEY_ENTER or e.keycode == KEY_KP_ENTER):
		_rider_take(true)
		get_viewport().set_input_as_handled()
	elif e.keycode == KEY_ESCAPE or e.keycode == KEY_BACKSPACE:
		_back()
		get_viewport().set_input_as_handled()


func _back() -> void:
	if _view >= 0:
		_view = -1
	elif app != "":
		_open_app("")
	else:
		hold(false)


func _open_app(a: String) -> void:
	app = a
	if a == "contacts":
		_base_contacts()
	_view = -1
	if a == "camera":
		mouse_filter = Control.MOUSE_FILTER_STOP
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED   # look around through it; the click is caught in _input
	elif is_open:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	opened_app.emit(a)


func _input(e: InputEvent) -> void:
	if is_open and app != "camera" and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT \
			and _rect().has_point(e.position):
		_tap(e.position)
		get_viewport().set_input_as_handled()
		return
	if is_open and app == "camera" and e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_LEFT:
			_take_photo()
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			_open_app("")
		get_viewport().set_input_as_handled()


func _rider_take(yes: bool) -> void:
	if str(rider.get("mode", "")) != "offer":
		return
	if yes:
		rider["mode"] = "job"
		hold(false)
	rider_answer.emit(yes)


func answer() -> void:
	if ringing.is_empty():
		return
	ringing = {}
	_ring_sound(false)
	call_answered.emit()
	hold(false)


func _toggle_rec() -> void:
	recording = not recording
	if recording:
		_rec = []
		_rec_t = 0.0
		return
	var clip := {"lines": _rec.duplicate(), "secs": _rec_t, "tag": "", "label": {"en": "Recording %d" % (photos.size() + 1),
		"ta": "ரெக்கார்டிங் %d" % (photos.size() + 1)}}
	photos.push_front(clip)
	recording_stopped.emit(clip)


func _take_photo() -> void:
	if _snap:
		return
	_snap = true
	var cam := get_viewport().get_camera_3d()
	var tag := ""
	var label = {"en": "Photo", "ta": "படம்"}
	if cam:
		for tg in targets:
			var n: Node3D = tg["node"]
			if n == null or not is_instance_valid(n):
				continue
			var p := n.global_position
			var to := p - cam.global_position
			var ang := (-cam.global_basis.z).angle_to(to)
			if to.length() < float(tg["reach"]) and ang < deg_to_rad(16.0):
				tag = tg["tag"]
				label = tg["label"]
	var gang = city.gang if city and "gang" in city else null
	if tag == "" and gang and gang.in_view(cam):        # the man who keeps turning up (gang.gd): not evidence, a face
		label = {"en": "The man in dark grey, again", "ta": "அடர் சாம்பல் சட்டை ஆள், மறுபடியும்"}
		if city.story:
			city.story.flags["watcher_photo"] = true
		print("PHONE a picture of the watcher")
	visible = false                                    # (the photo is of the world, not of the viewfinder)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	visible = true
	img.resize(480, int(480.0 * img.get_height() / img.get_width()))
	photos.push_front({"tex": ImageTexture.create_from_image(img), "tag": tag, "label": label})
	_flash = 1.0
	preload("res://scripts/audio/sfx.gd").play(self, "shutter", null, -4.0)   # (the camera's click: synth.gd)
	_snap = false
	photo_taken.emit(tag)


# ---- drawing ----
func _text(pos: Vector2, s: String, size: int, col: Color, w := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(font, pos, s, align, w, size, col)


func _wrap(pos: Vector2, s: String, size: int, col: Color, w: float, max_lines := 12) -> float:
	draw_multiline_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, w, size, max_lines, col)
	var n := font.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, w, size, max_lines).y
	return n


func _draw() -> void:
	if app == "camera" and is_open:
		_draw_viewfinder()
		return
	if _slide <= 0.01:
		if unread > 0 and not taken:                   # the phone's corner in his pocket, lit: something new
			var vs := get_viewport_rect().size
			var c := Vector2(vs.x - 60.0, vs.y - 300.0)
			var k := 0.5 + 0.5 * sin(_t * 5.0)
			PK.rr(self, Rect2(c - Vector2(15, 26), Vector2(30, 52)), PK.BODY, 8.0, PK.RIM, 1.0)
			PK.rr(self, Rect2(c - Vector2(12, 22), Vector2(24, 44)), Color(0.25, 0.45, 0.8, 0.55 + 0.4 * k), 6.0)
			draw_circle(c + Vector2(14, -24), 7.0, PK.RED)
		return
	var r := _rect()
	var glass := PK.body(self, r)
	var s := _screen()
	var busy := not ringing.is_empty() or not calling.is_empty()
	var light := not busy and (app == "rider" or app == "nilam" or app == "digilocker")
	if busy:
		PK.rr_grad(self, glass, PK.RADIUS - 6.0, [Color(0.1, 0.14, 0.26), Color(0.06, 0.08, 0.14), Color(0.03, 0.04, 0.07)])
	elif app == "":
		PK.wallpaper(self, glass)
	elif light:
		PK.rr(self, glass, Color(0.965, 0.96, 0.955), PK.RADIUS - 6.0)
	else:
		PK.rr(self, glass, PK.DARK_BG, PK.RADIUS - 6.0)
	_draw_content(s, glass)
	PK.status(self, glass, _now(), true)
	PK.camera_hole(self, glass)
	if recording:
		var rp := Vector2(glass.position.x + 92.0, glass.position.y + 17.0)
		draw_circle(rp, 4.0, Color(0.95, 0.2, 0.2, 0.5 + 0.5 * sin(_t * 6.0)))
		Hud.text(self, rp + Vector2(8, 4), "REC", 9.0, Color(1, 0.5, 0.5), 700)
	if city and city.fines and not busy:            # (what's in his account, always in sight)
		var mt := "₹%s" % _money(city.fines.sim.money)
		var mw := Hud.width_of(mt, 12.0, 600) + 18.0
		var mr := Rect2(s.end.x - mw - 6.0, s.position.y + 4.0, mw, 20.0)
		PK.rr(self, mr, Color(0, 0, 0, 0.28) if not light else Color(1, 1, 1, 0.22), 10.0)
		Hud.text(self, Vector2(mr.position.x, mr.position.y + 14.5), mt, 12.0, PK.FG, 600, HORIZONTAL_ALIGNMENT_CENTER, mr.size.x)
	PK.nav(self, _back_rect(), not light)
	if _flash > 0.0:
		PK.rr(self, glass, Color(1, 1, 1, _flash), PK.RADIUS - 6.0)


func _card(rr: Rect2, hi := false) -> void:
	PK.rr(self, rr, PK.CARD_HI if hi else PK.CARD, 14.0)


func _draw_content(s: Rect2, glass: Rect2) -> void:
	if not ringing.is_empty():
		_draw_call(s)
		return
	if not calling.is_empty():
		var cc := s.get_center() + Vector2(0, -80)
		var k := fmod(_t, 1.4) / 1.4
		draw_arc(cc, 52.0 + k * 30.0, 0.0, TAU, 48, Color(PK.ACCENT, 0.5 * (1.0 - k)), 2.0, true)
		PK.avatar(self, cc, 46.0, t_(calling["name"]), PK.name_col(t_(calling["name"])))
		Hud.text(self, Vector2(s.position.x, cc.y + 90.0), t_(calling["name"]), 21.0, PK.FG, 600, HORIZONTAL_ALIGNMENT_CENTER, s.size.x)
		Hud.text(self, Vector2(s.position.x, cc.y + 116.0), L("Calling…", "அழைக்கிறது…"), 14.0, PK.DIM, 400, HORIZONTAL_ALIGNMENT_CENTER, s.size.x)
		return
	match app:
		"":
			var h := _now()                               # (the clock, under the apps, over the hills)
			for i in APPS.size():
				var a: String = APPS[i]
				var ar := _app_rect(i)
				PK.icon(self, ar.grow(-4.0), APP_COL[a])
				_glyph(a, ar)
				var lb := L(APP_NAME[a][0], APP_NAME[a][1])
				Hud.text(self, Vector2(ar.position.x - 10.0, ar.end.y + 15.0), lb, 12.0, Color(0, 0, 0, 0.5), 500, HORIZONTAL_ALIGNMENT_CENTER, ar.size.x + 20.0)
				Hud.text(self, Vector2(ar.position.x - 10.0, ar.end.y + 14.0), lb, 12.0, PK.FG, 500, HORIZONTAL_ALIGNMENT_CENTER, ar.size.x + 20.0)
				if a == "messages" and _unread_msgs() > 0:
					var bp := ar.position + Vector2(ar.size.x - 6.0, 6.0)
					draw_circle(bp, 10.0, PK.RED)
					Hud.text(self, bp + Vector2(-10, 4.5), str(_unread_msgs()), 11.0, Color.WHITE, 700, HORIZONTAL_ALIGNMENT_CENTER, 20.0)
			if h != "":
				Hud.text(self, Vector2(s.position.x, s.end.y - 34.0), h.get_slice(" ", 0), 34.0, Color(1, 1, 1, 0.9), 300, HORIZONTAL_ALIGNMENT_CENTER, s.size.x)
		"notes":
			_title(s, APP_NAME["notes"], APP_COL["notes"])
			var y := s.position.y + 76.0
			for n in notes.slice(0, 7 if statements.is_empty() else 3):
				var col := PK.DIM if n["done"] else PK.FG
				var th := font.get_multiline_string_size(t_(n["text"]), HORIZONTAL_ALIGNMENT_LEFT, s.size.x - 52.0, 15, 4).y
				_card(Rect2(s.position.x + 8.0, y - 18.0, s.size.x - 16.0, th + 16.0), not n["done"])
				if not n["done"]:
					draw_circle(Vector2(s.position.x + 22.0, y - 4.0), 5.0, APP_COL["notes"])
				else:
					draw_arc(Vector2(s.position.x + 22.0, y - 4.0), 5.0, 0.0, TAU, 16, PK.DIM, 1.2, true)
				_wrap(Vector2(s.position.x + 34.0, y), t_(n["text"]), 15, col, s.size.x - 52.0, 4)
				y += th + 24.0
				if y > s.end.y - 30.0:
					break
			if not statements.is_empty() and y < s.end.y - 80.0:   # what people told him
				Hud.text(self, Vector2(s.position.x + 12.0, y), L("What people said", "மக்கள் சொன்னது"), 13.0, APP_COL["notes"], 700)
				y += 20.0
				for st in statements:
					y += _wrap(Vector2(s.position.x + 12.0, y), "%s: %s (%s)" % [t_(st["who"]), t_(st["text"]), t_(st["how"])],
						13, PK.FG, s.size.x - 24.0, 4) + 10.0
					if y > s.end.y - 30.0:
						break
		"case":
			_title(s, APP_NAME["case"], APP_COL["case"])
			_case(s)
		"messages":
			if _view >= 0 and _view < messages.size():
				var m: Dictionary = messages[_view]
				var who := t_(m["from"])
				PK.avatar(self, Vector2(s.position.x + 26.0, s.position.y + 46.0), 15.0, who, PK.name_col(who))
				Hud.text(self, Vector2(s.position.x + 48.0, s.position.y + 51.0), who, 17.0, PK.FG, 600)
				draw_line(Vector2(s.position.x, s.position.y + 70.0), Vector2(s.end.x, s.position.y + 70.0), Color(1, 1, 1, 0.08), 1.0)
				var b := Rect2(s.position.x + 12.0, s.position.y + 90.0, s.size.x - 60.0, 10.0)
				var h := font.get_multiline_string_size(t_(m["text"]), HORIZONTAL_ALIGNMENT_LEFT, b.size.x - 24.0, 15).y
				b.size.y = h + 24.0
				PK.rr(self, b, Color(0.2, 0.22, 0.27), 16.0)
				PK.rr(self, Rect2(b.position.x, b.end.y - 16.0, 16.0, 16.0), Color(0.2, 0.22, 0.27), 3.0)   # (the bubble's tail corner)
				_wrap(b.position + Vector2(12, 21), t_(m["text"]), 15, PK.FG, b.size.x - 24.0)
				Hud.text(self, Vector2(b.position.x + 4.0, b.end.y + 16.0), str(m["time"]), 11.0, PK.DIM)
			else:
				_title(s, APP_NAME["messages"], APP_COL["messages"])
				for i in mini(messages.size(), 6):
					var m: Dictionary = messages[i]
					var rr := _row(i)
					var who := t_(m["from"])
					_card(rr)
					PK.avatar(self, rr.position + Vector2(26, rr.size.y * 0.5), 17.0, who, PK.name_col(who))
					Hud.text(self, rr.position + Vector2(52, 25), who, 15.0, PK.FG if not m["read"] else PK.DIM, 700 if not m["read"] else 500)
					Hud.text(self, rr.position + Vector2(rr.size.x - 70.0, 25), str(m["time"]), 10.0, PK.DIM, 400, HORIZONTAL_ALIGNMENT_RIGHT, 62.0)
					Hud.text(self, rr.position + Vector2(52, 46), t_(m["text"]).left(24) + "…", 12.0, PK.DIM)
					if not m["read"]:
						draw_circle(rr.position + Vector2(rr.size.x - 14.0, 42.0), 5.0, APP_COL["messages"])
		"contacts":
			_title(s, APP_NAME["contacts"], APP_COL["contacts"])
			for i in mini(contacts.size(), 6):
				var c: Dictionary = contacts[i]
				var rr := _row(i, 70.0)
				var nm := t_(c["name"])
				_card(rr)
				PK.avatar(self, rr.position + Vector2(26, 26), 17.0, nm, PK.name_col(nm))
				Hud.text(self, rr.position + Vector2(52, 22), nm, 15.0, PK.FG, 600, HORIZONTAL_ALIGNMENT_LEFT, rr.size.x - 92.0)
				Hud.text(self, rr.position + Vector2(52, 40), str(c.get("number", "")), 12.0, PK.DIM)
				Hud.text(self, rr.position + Vector2(52, 58), t_(c.get("where", "")), 11.0, PK.DIM, 400, HORIZONTAL_ALIGNMENT_LEFT, rr.size.x - 60.0)
				PK.round_button(self, rr.position + Vector2(rr.size.x - 24.0, 26.0), 13.0, PK.GREEN, "phone")
		"map":
			_title(s, APP_NAME["map"], APP_COL["map"])
			if pins.is_empty():                            # (the user, 2026-12-19: an empty black page, "map shows nothing")
				var cy := s.position.y + s.size.y * 0.42
				draw_circle(Vector2(s.get_center().x, cy - 8.0), 16.0, Color(1, 1, 1, 0.12))
				draw_colored_polygon(PackedVector2Array([Vector2(s.get_center().x - 14.0, cy), Vector2(s.get_center().x + 14.0, cy),
					Vector2(s.get_center().x, cy + 22.0)]), Color(1, 1, 1, 0.12))
				Hud.text(self, Vector2(s.position.x, cy + 56.0), L("No places saved yet", "இன்னும் இடம் எதுவும் சேமிக்கல"), 15.0, PK.FG, 600,
					HORIZONTAL_ALIGNMENT_CENTER, s.size.x)
				Hud.text(self, Vector2(s.position.x, cy + 80.0), L("Places he looks up show here", "அவன் தேடும் இடங்கள் இங்க வரும்"), 12.0, PK.DIM,
					400, HORIZONTAL_ALIGNMENT_CENTER, s.size.x)
			for i in mini(pins.size(), 6):
				var rr := _row(i, 46.0)
				_card(rr)
				var pc := rr.position + Vector2(20, 21)
				draw_circle(pc, 8.0, PK.RED)
				draw_colored_polygon(PackedVector2Array([pc + Vector2(-7, 3), pc + Vector2(7, 3), pc + Vector2(0, 14)]), PK.RED)
				draw_circle(pc, 3.0, Color.WHITE)
				Hud.text(self, rr.position + Vector2(38, 28), t_(pins[i]["label"]), 13.0, PK.FG, 500, HORIZONTAL_ALIGNMENT_LEFT, rr.size.x - 46.0)
			var mb := _map_btn()
			PK.rr(self, mb, APP_COL["map"], 14.0)
			draw_arc(mb.position + Vector2(28, 23), 8.0, 0.0, TAU, 20, Color.WHITE, 2.5, true)
			draw_line(mb.position + Vector2(34, 29), mb.position + Vector2(40, 35), Color.WHITE, 3.0, true)
			Hud.text(self, mb.position + Vector2(52, 31), L("Search places · full map", "இடம் தேட · முழு மேப்"), 15.0, Color.WHITE, 600,
				HORIZONTAL_ALIGNMENT_LEFT, mb.size.x - 60.0)
			if not pins.is_empty():
				Hud.text(self, Vector2(s.position.x, _row(mini(pins.size(), 6), 46.0).position.y + 22.0),
					L("Tap a place: the way there on your map", "இடத்தைத் தொடுங்க: வழி மேப்ல வரும்"), 12.0, PK.DIM, 400,
					HORIZONTAL_ALIGNMENT_CENTER, s.size.x)
		"recorder":
			_title(s, APP_NAME["recorder"], APP_COL["recorder"])
			var c := s.get_center()
			draw_circle(c, 64.0, Color(1, 1, 1, 0.05))
			draw_arc(c, 64.0, 0.0, TAU, 64, Color(1, 1, 1, 0.15), 2.0, true)
			if recording:
				PK.rr(self, Rect2(c - Vector2(22, 22), Vector2(44, 44)), PK.RED, 8.0)
				Hud.text(self, Vector2(s.position.x, c.y + 104.0), "%d:%02d" % [floori(_rec_t / 60.0), floori(fmod(_rec_t, 60.0))], 26.0, PK.FG, 300, HORIZONTAL_ALIGNMENT_CENTER, s.size.x)
				for k in 24:                               # (the level, moving while anyone speaks)
					var hh := 6.0 + 26.0 * absf(sin(_t * 7.0 + k * 0.9)) * (1.0 if _rec.size() > 0 else 0.3)
					PK.rr(self, Rect2(s.position.x + 30.0 + k * 9.5, c.y + 150.0 - hh * 0.5, 5.0, hh), Color(0.95, 0.4, 0.4), 2.5)
			else:
				draw_circle(c, 32.0, PK.RED)
				Hud.text(self, Vector2(s.position.x, c.y + 104.0), L("Tap to record", "பதிவு செய்ய தட்டுங்க"), 13.0, PK.DIM, 400, HORIZONTAL_ALIGNMENT_CENTER, s.size.x)
		"rider":
			_draw_rider(s, glass)
		"digilocker":
			_draw_docs(s, glass)
		"nilam":
			_draw_nilam(s, glass)
		"vandi":
			_title(s, APP_NAME["vandi"], APP_COL["vandi"])
			_vandi(s)
		"photos":
			_title(s, APP_NAME["photos"], APP_COL["photos"])
			if _view >= 0 and _view < photos.size():
				var p: Dictionary = photos[_view]
				if p.has("tex"):
					var tex: Texture2D = p["tex"]
					var w := s.size.x - 16.0
					draw_texture_rect(tex, Rect2(s.position.x + 8.0, s.position.y + 70.0, w, w * tex.get_height() / tex.get_width()), false)
				else:
					var y := s.position.y + 76.0
					for ln in p["lines"]:
						y += _wrap(Vector2(s.position.x + 12.0, y), "%s: %s" % ln, 14, PK.FG, s.size.x - 24.0, 4) + 8.0
						if y > s.end.y - 30.0:
							break
			else:
				for i in mini(photos.size(), 8):
					var tr := _thumb(i)
					var p: Dictionary = photos[i]
					if p.has("tex"):
						draw_texture_rect(p["tex"], tr, false)
						draw_rect(tr, Color(1, 1, 1, 0.12), false, 1.0)
					else:
						PK.rr(self, tr, Color(0.25, 0.12, 0.13), 10.0)
						draw_circle(tr.get_center(), 14.0, PK.RED)


func _draw_nilam(s: Rect2, glass: Rect2) -> void:
	var green: Color = APP_COL["nilam"]
	PK.header(self, glass, s.position.y + 56.0, green)
	Hud.text(self, s.position + Vector2(12, 30), L("Tamil Nilam · e-Services", "தமிழ் நிலம் · இ-சேவைகள்"), 15.0, Color.WHITE, 700)
	Hud.text(self, s.position + Vector2(12, 48), L("Revenue Dept., Govt. of Tamil Nadu", "வருவாய் துறை, தமிழ்நாடு அரசு"), 10.0, Color(0.85, 0.95, 0.88))
	var ink := Color(0.1, 0.1, 0.12)
	var dim := Color(0.4, 0.42, 0.45)
	var field := Color(0.91, 0.93, 0.91)
	var x0 := s.position.x + 10.0
	var w := s.size.x - 20.0
	var stage := str(nilam.get("stage", ""))
	if stage == "":
		Hud.text(self, Vector2(x0, s.position.y + 88.0), L("No application open.", "விண்ணப்பம் எதுவும் இல்ல."), 14.0, dim)
		return
	Hud.text(self, Vector2(x0, s.position.y + 74.0), L("Patta extract: application", "பட்டா நகல்: விண்ணப்பம்"), 14.0, ink, 700)
	Hud.text(self, Vector2(x0, s.position.y + 90.0), L("District: Coimbatore", "மாவட்டம்: கோயம்புத்தூர்"), 12.0, dim)
	if stage == "done":
		_wrap(Vector2(x0, s.position.y + 130.0), str(nilam["msg"]), 15, Color(0.1, 0.45, 0.25), w, 8)
		return
	var vill: Array = _nilam_villages()
	for row in [[112.0, L("Taluk", "வட்டம்"), TALUKS[int(nilam["taluk"])]], [168.0, L("Village", "கிராமம்"), vill[int(nilam["village"])]]]:
		Hud.text(self, Vector2(x0 + 4.0, s.position.y + row[0] - 4.0), row[1], 10.0, dim, 600)
		PK.rr(self, Rect2(x0, s.position.y + row[0], w, 34.0), field, 10.0)
		Hud.text(self, Vector2(x0, s.position.y + row[0] + 22.0), str(row[2]), 14.0, ink, 600, HORIZONTAL_ALIGNMENT_CENTER, w)
		Hud.text(self, Vector2(x0 + 12.0, s.position.y + row[0] + 24.0), "‹", 22.0, green, 700)
		Hud.text(self, Vector2(x0 + w - 22.0, s.position.y + row[0] + 24.0), "›", 22.0, green, 700)
	Hud.text(self, Vector2(x0 + 4.0, s.position.y + 222.0), L("Survey no.   from            to", "சர்வே எண்   முதல்            வரை"), 10.0, dim, 600)
	for f in ["from", "to"]:
		var r := Rect2(x0 + (0.0 if f == "from" else w * 0.5 + 6.0), s.position.y + 226.0, w * 0.5 - 6.0, 34.0)
		var on: bool = str(nilam["field"]) == str(f) and stage == "form"
		PK.rr(self, r, field, 10.0, green if on else Color(0, 0, 0, 0), 2.0 if on else 0.0)
		_text(r.position + Vector2(0, 24), str(nilam[f]) + ("_" if on and fmod(_t, 1.0) < 0.5 else ""), 17, ink, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	if stage == "pay":
		Hud.text(self, Vector2(x0, s.position.y + 296.0), L("Fee: ₹50", "கட்டணம்: ₹50"), 17.0, ink, 700)
		_wrap(Vector2(x0, s.position.y + 322.0), L("Pay by UPI from your account. Then the application is sent.", "உங்க கணக்குல இருந்து UPI-ல கட்டுங்க. அப்புறம் விண்ணப்பம் போகும்."), 13, dim, w, 4)
	else:
		for r in _nilam_rects():
			var k := str(r[1])
			if k.length() == 1 or k == "⌫":
				PK.rr(self, r[0], Color(0.88, 0.89, 0.9), 10.0)
				Hud.text(self, (r[0] as Rect2).position + Vector2(0, 24), k, 16.0, ink, 500, HORIZONTAL_ALIGNMENT_CENTER, (r[0] as Rect2).size.x)
	if str(nilam.get("msg", "")) != "":
		_wrap(Vector2(x0, s.end.y - 92.0), str(nilam["msg"]), 12, Color(0.75, 0.15, 0.1), w, 3)
	PK.pill(self, Rect2(x0, s.end.y - 50.0, w, 40.0), L("Pay ₹50 by UPI", "UPI-ல ₹50 கட்டு") if stage == "pay" else L("Submit", "சமர்ப்பி"), green)


func _draw_docs(s: Rect2, glass: Rect2) -> void:
	var brand := Color(0.12, 0.27, 0.55)
	PK.header(self, glass, s.position.y + 56.0, brand)
	var lk := s.position + Vector2(24, 36)                  # (its mark: a cloud with a lock)
	draw_circle(lk + Vector2(-4, 1), 7.0, Color.WHITE)
	draw_circle(lk + Vector2(5, -1), 9.0, Color.WHITE)
	PK.rr(self, Rect2(lk + Vector2(-2, -2), Vector2(9, 8)), brand, 2.0)
	Hud.text(self, s.position + Vector2(42, 42), "DigiLocker", 17.0, Color.WHITE, 700)
	var ink := Color(0.1, 0.1, 0.12)
	var dim := Color(0.4, 0.4, 0.45)
	var y := s.position.y + 70.0
	Hud.text(self, Vector2(s.position.x + 12.0, y + 6.0), L("Issued documents", "வழங்கப்பட்ட ஆவணங்கள்"), 13.0, dim, 600)
	y += 16.0
	var cards := [
		[L("Driving Licence", "ஓட்டுநர் உரிமம்"), L("Transport Dept., Govt. of Tamil Nadu", "போக்குவரத்துத் துறை, தமிழ்நாடு அரசு"),
			[str(docs.get("name", "KARTHIK")), "DL No. " + str(docs.get("dl", "TN38 20190004471")), L("Valid till 14-03-2039 · MCWG, LMV", "14-03-2039 வரை · MCWG, LMV")]],
		[L("Registration Certificate", "பதிவுச் சான்றிதழ் (RC)"), L("Ministry of Road Transport", "சாலைப் போக்குவரத்து அமைச்சகம்"),
			[str(docs.get("plate", "")), str(docs.get("model", "")), L("Owner: ", "உரிமையாளர்: ") + str(docs.get("owner", docs.get("name", "KARTHIK")))]],
		[L("Insurance", "காப்பீடு"), L("Third party", "மூன்றாம் தரப்பு"), [str(docs.get("insurance", L("Valid till 02-08-2027", "02-08-2027 வரை")))]]]
	for c in cards:
		var rows: Array = c[2]
		var h := 46.0 + rows.size() * 17.0
		var cr := Rect2(s.position.x + 8.0, y, s.size.x - 16.0, h)
		PK.rr(self, cr, Color.WHITE, 12.0, Color(0, 0, 0, 0.08), 1.0)
		PK.rr(self, Rect2(cr.position, Vector2(5.0, h)), brand, 2.5)
		Hud.text(self, Vector2(cr.position.x + 14.0, cr.position.y + 19.0), str(c[0]), 14.0, ink, 700)
		Hud.text(self, Vector2(cr.position.x + 14.0, cr.position.y + 35.0), str(c[1]), 10.5, dim, 400, HORIZONTAL_ALIGNMENT_LEFT, cr.size.x - 24.0)
		var badge := L("✓ Verified", "✓ சரிபார்க்கப்பட்டது")
		var bw := Hud.width_of(badge, 10.0, 700) + 12.0
		PK.rr(self, Rect2(cr.end.x - bw - 8.0, cr.position.y + 8.0, bw, 17.0), Color(PK.GREEN, 0.15), 8.0)
		Hud.text(self, Vector2(cr.end.x - bw - 8.0, cr.position.y + 20.5), badge, 10.0, PK.GREEN, 700, HORIZONTAL_ALIGNMENT_CENTER, bw)
		for k in rows.size():
			Hud.text(self, Vector2(cr.position.x + 14.0, cr.position.y + 56.0 + k * 17.0), str(rows[k]), 12.5, ink, 500 if k == 0 else 400, HORIZONTAL_ALIGNMENT_LEFT, cr.size.x - 24.0)
		y += h + 8.0


func _draw_rider(s: Rect2, glass: Rect2) -> void:
	var brand: Color = APP_COL["rider"]
	PK.header(self, glass, s.position.y + 56.0, brand)
	var bag := s.position + Vector2(24, 36)                 # (the app's mark: a delivery bag)
	PK.rr(self, Rect2(bag - Vector2(11, 9), Vector2(22, 18)), Color.WHITE, 4.0)
	draw_arc(bag + Vector2(0, -9), 6.0, PI, TAU, 10, Color.WHITE, 2.0, true)
	draw_line(bag + Vector2(-6, 0), bag + Vector2(6, 0), brand, 2.0)
	Hud.text(self, s.position + Vector2(42, 42), t_(rider.get("app", {"en": "QuickBite Rider", "ta": "குவிக்பைட் ரைடர்"})), 17.0, Color.WHITE, 700)
	var ink := Color(0.1, 0.1, 0.12)
	var dim := Color(0.4, 0.4, 0.45)
	var mode := str(rider.get("mode", ""))
	var y := s.position.y + 84.0
	if mode == "":
		Hud.text(self, Vector2(s.position.x + 12.0, y + 4.0), L("No order now.", "இப்போ ஆர்டர் இல்ல."), 14.0, dim)
		Hud.text(self, Vector2(s.position.x + 12.0, y + 24.0), L("● Online", "● ஆன்லைன்"), 12.0, PK.GREEN, 700)
		return
	if mode == "otp":                                       # (a screen of its own: the order, the code, the keys)
		_draw_rider_otp(s, brand, ink, dim)
		return
	if mode == "offer" and rider.has("choices"):            # (orders to pick from, a card each)
		_draw_rider_choices(s, brand, ink, dim, y)
		return
	var lines: Array = rider.get("lines", [])
	var top := y - 18.0
	var card_h := 30.0 if mode == "offer" else 0.0
	for ln in lines:
		card_h += font.get_multiline_string_size(t_(ln), HORIZONTAL_ALIGNMENT_LEFT, s.size.x - 60.0, 14, 3).y + 10.0
	var card := Rect2(s.position.x + 8.0, top, s.size.x - 16.0, card_h + 16.0)
	PK.rr(self, Rect2(card.position + Vector2(0, 2), card.size), Color(0, 0, 0, 0.08), 14.0)
	PK.rr(self, card, Color.WHITE, 14.0)
	if mode == "offer":
		Hud.text(self, Vector2(s.position.x + 20.0, y + 2.0), L("New order nearby", "அருகில் புது ஆர்டர்"), 16.0, ink, 700)
		var k := 0.5 + 0.5 * sin(_t * 5.0)
		draw_circle(Vector2(card.end.x - 18.0, y - 4.0), 5.0, Color(brand, 0.5 + 0.5 * k))
		y += 30.0
	var dots: Array = []
	for i in lines.size():
		var tx := t_(lines[i])
		var dc := brand if i == 0 else (PK.GREEN if i == 1 else dim)
		draw_circle(Vector2(s.position.x + 26.0, y - 5.0), 4.5 if i < 2 else 3.0, dc)
		dots.append(y - 5.0)
		y += _wrap(Vector2(s.position.x + 40.0, y), tx, 14, ink if i < 2 else dim, s.size.x - 60.0, 3) + 10.0
	if dots.size() >= 2:                                    # (pickup to drop, a dotted route)
		var a: float = dots[0] + 8.0
		while a < float(dots[1]) - 8.0:
			draw_line(Vector2(s.position.x + 26.0, a), Vector2(s.position.x + 26.0, a + 3.0), Color(dim, 0.6), 1.5)
			a += 6.0
	match mode:
		"offer":
			var a := _rider_btn(0)
			var b := _rider_btn(1)
			PK.pill(self, a, t_(rider["decline"]), Color(0.45, 0.46, 0.5), false, 15.0)
			PK.pill(self, b, L("Accept", "ஏத்துக்கோ"), PK.GREEN, true, 17.0)
		"job":
			if rider.has("cancel"):
				var sure := float(rider.get("confirm", 0.0)) > 0.0
				if sure:
					Hud.text(self, Vector2(s.position.x + 14.0, _rider_cancel_btn().position.y - 12.0),
						t_(rider["cancel"]), 13.0, Color(0.75, 0.12, 0.1), 700)
				PK.pill(self, _rider_cancel_btn(), L("Tap again to cancel", "ரத்து செய்ய மறுபடி தட்டு") if sure else L("Cancel order", "ஆர்டர் ரத்து"),
					Color(0.75, 0.12, 0.1), sure, 15.0)


## Orders nearby, to pick from: "N orders nearby · tap one", a card each (the restaurant to the drop, the pay and
## the distance, the time it's due by), the picked one with the app's colour round it and a tick; Decline and Accept
## at the foot (Accept takes the picked one).
func _draw_rider_choices(s: Rect2, brand: Color, ink: Color, dim: Color, y: float) -> void:
	var ch: Array = rider["choices"]
	var pick := int(rider.get("pick", 0))
	Hud.text(self, Vector2(s.position.x + 14.0, y + 2.0), L("%d orders nearby · tap one" % ch.size(), "அருகில் %d ஆர்டர் · ஒன்றை தட்டுங்க" % ch.size()), 15.0, ink, 700)
	Hud.text(self, Vector2(s.position.x + 14.0, y + 20.0), L("Early by 8 min: +₹40 tip", "8 நிமிஷம் முன்னாடி: +₹40 டிப்"), 12.0, dim)
	var k := 0.5 + 0.5 * sin(_t * 5.0)
	draw_circle(Vector2(s.end.x - 22.0, y - 3.0), 5.0, Color(brand, 0.5 + 0.5 * k))
	for i in ch.size():
		var r := _rider_choice_rect(i)
		var on := i == pick
		PK.rr(self, Rect2(r.position + Vector2(0, 2), r.size), Color(0, 0, 0, 0.08), 14.0)
		PK.rr(self, r, Color(1.0, 0.97, 0.94) if on else Color.WHITE, 14.0, brand if on else Color(0.86, 0.86, 0.88), 2.5 if on else 1.0)
		var lines: Array = ch[i]
		var ly := r.position.y + 25.0
		for j in mini(lines.size(), 3):
			Hud.text(self, Vector2(r.position.x + 14.0, ly), t_(lines[j]), 14.0 if j == 0 else 13.0, ink if j != 1 else dim,
				700 if j != 1 else 500, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - (48.0 if j == 0 else 24.0))
			ly += 22.0
		var c := Vector2(r.end.x - 20.0, r.position.y + 20.0)
		if on:
			draw_circle(c, 10.0, brand)
			draw_polyline(PackedVector2Array([c + Vector2(-5, 0), c + Vector2(-1.5, 4), c + Vector2(5, -4)]), Color.WHITE, 2.2, true)
		else:
			draw_arc(c, 9.0, 0.0, TAU, 24, Color(0.75, 0.75, 0.78), 1.5, true)
	PK.pill(self, _rider_btn(0), t_(rider["decline"]), Color(0.45, 0.46, 0.5), false, 15.0)
	PK.pill(self, _rider_btn(1), L("Accept", "ஏத்துக்கோ"), PK.GREEN, true, 17.0)


## The hand-over: the order in a card at the top, "Ask the customer for the OTP" over four boxes, a word under
## them (what to do; or "Wrong OTP, ask again" in red), and the keypad at the foot of the screen (the user,
## 2026-12-28: the boxes were drawn over the order's lines).
func _draw_rider_otp(s: Rect2, brand: Color, ink: Color, dim: Color) -> void:
	var x0 := s.position.x + 8.0
	var w := s.size.x - 16.0
	var lines: Array = rider.get("lines", [])
	var card := Rect2(x0, s.position.y + 66.0, w, 22.0 + 20.0 * mini(lines.size(), 3))
	PK.rr(self, Rect2(card.position + Vector2(0, 2), card.size), Color(0, 0, 0, 0.08), 14.0)
	PK.rr(self, card, Color.WHITE, 14.0)
	var y := card.position.y + 22.0
	for i in mini(lines.size(), 3):
		var big := i == 0
		draw_circle(Vector2(x0 + 14.0, y - 5.0), 4.0 if big else 3.0, brand if big else (PK.GREEN if i == 1 else dim))
		Hud.text(self, Vector2(x0 + 26.0, y), t_(lines[i]), 13.0 if big else 12.0, ink if i < 2 else dim, 700 if big else 400,
			HORIZONTAL_ALIGNMENT_LEFT, w - 34.0)
		y += 20.0
	var keys := _rider_keys()
	var key_top: float = (keys[0][0] as Rect2).position.y
	var bw := 48.0
	var gap := 10.0
	var bx0 := s.position.x + (s.size.x - (bw * 4.0 + gap * 3.0)) * 0.5
	var by := key_top - 92.0
	Hud.text(self, Vector2(s.position.x, by - 14.0), L("Ask the customer for the OTP", "வாடிக்கையாளர் கிட்ட OTP கேளுங்க"), 14.0, ink, 700,
		HORIZONTAL_ALIGNMENT_CENTER, s.size.x)
	var t := str(rider.get("typed", ""))
	var wrong := float(rider.get("wrong", 0.0))
	for i in 4:
		var bx := Rect2(bx0 + i * (bw + gap) + sin(wrong * 30.0) * wrong * 6.0, by, bw, 54.0)
		var on := i == t.length()
		PK.rr(self, bx, Color(1.0, 0.97, 0.94) if on else Color.WHITE, 12.0,
			PK.RED if wrong > 0.0 else (brand if on else Color(0.82, 0.82, 0.85)), 2.5 if on or wrong > 0.0 else 1.0)
		if i < t.length():
			Hud.text(self, Vector2(bx.position.x, bx.position.y + 38.0), t[i], 28.0, ink, 700, HORIZONTAL_ALIGNMENT_CENTER, bx.size.x)
		elif on and fmod(_t, 1.0) < 0.55:                    # (the caret in the box being typed)
			draw_line(bx.position + Vector2(bw * 0.5, 14.0), bx.position + Vector2(bw * 0.5, 40.0), brand, 2.0)
	var note := L("Wrong OTP · ask again", "OTP தப்பு · மறுபடி கேளுங்க") if wrong > 0.0 else L("Tap the keys, or type 0-9", "கீ-ஐ தட்டுங்க, அல்லது 0-9 டைப் பண்ணுங்க")
	Hud.text(self, Vector2(s.position.x, by + 74.0), note, 12.0, PK.RED if wrong > 0.0 else dim, 600 if wrong > 0.0 else 400,
		HORIZONTAL_ALIGNMENT_CENTER, s.size.x)
	for k in keys:
		var kr: Rect2 = k[0]
		var back := str(k[1]) == "⌫"
		PK.rr(self, Rect2(kr.position + Vector2(0, 2), kr.size), Color(0, 0, 0, 0.06), 12.0)
		PK.rr(self, kr, Color(0.95, 0.95, 0.96) if back else Color.WHITE, 12.0, Color(0.86, 0.86, 0.88), 1.0)
		Hud.text(self, kr.position + Vector2(0, kr.size.y * 0.5 + 8.0), str(k[1]), 22.0 if not back else 18.0, ink, 600,
			HORIZONTAL_ALIGNMENT_CENTER, kr.size.x)


func _thumb(i: int) -> Rect2:
	var s := _screen()
	var w := (s.size.x - 24.0) / 2.0
	return Rect2(s.position.x + 8.0 + (i % 2) * (w + 8.0), s.position.y + 60.0 + floori(i / 2.0) * (w * 0.6 + 8.0), w, w * 0.6)


## The night of Day 3 as he has it, 9:30 to 11:15 PM down the screen: each piece of evidence he has at its time
## (story/knowledge.json "timeline"), each thing he's been told with a time (citizens.gd heard); of two accounts that
## don't fit each other, the weaker (heard, or less sure) in red. Only what he has: an empty night at first.
var _know := {}


func _case(s: Rect2) -> void:
	if _know.is_empty():
		_know = JSON.parse_string(FileAccess.get_file_as_string("res://story/knowledge.json"))
	var t0 := 21.5 * 60.0
	var t1 := 23.25 * 60.0
	var top := s.position.y + 74.0
	var bot := s.end.y - 24.0
	var x := s.position.x + 58.0
	var ym := func(hm: String) -> float:
		var p := hm.split(":")
		return top + (float(p[0]) * 60.0 + float(p[1]) - t0) / (t1 - t0) * (bot - top)
	draw_line(Vector2(x, top), Vector2(x, bot), DIM, 2.0)
	for q in range(0, 8):                                # (a mark each quarter of an hour)
		var m := t0 + q * 15.0
		var yy: float = top + (m - t0) / (t1 - t0) * (bot - top)
		draw_line(Vector2(x - 5, yy), Vector2(x + 5, yy), DIM, 1.0)
		_text(Vector2(s.position.x + 8.0, yy + 4.0), "%d:%02d" % [int(m / 60.0) - 12, int(m) % 60], 11, DIM)
	var rows: Array = []
	var ev: Dictionary = city.story.evidence if city and city.story and city.story.get("evidence") is Dictionary else {}
	for e in _know.get("timeline", []):
		if ev.has(str(e["tag"])):
			rows.append([str(e["at"]), "%s  %s" % [e["tag"], t_(e)], Color(0.95, 0.8, 0.35)])
	var heard: Array = city.citizens.heard if city and city.get("citizens") else []
	for r in _know.get("records", []):
		if r.has("at") and str(r["id"]) in heard:
			var bad := false                             # (of two that don't fit, the weaker: heard, or less sure)
			for r2 in _know.get("records", []):
				var pair: bool = (str(r.get("contradicts", "")) == str(r2["id"]) or str(r2.get("contradicts", "")) == str(r["id"]))
				if pair and str(r2["id"]) in heard and float(r.get("confidence", 0.5)) + (0.3 if r.get("firsthand", false) else 0.0) \
						< float(r2.get("confidence", 0.5)) + (0.3 if r2.get("firsthand", false) else 0.0):
					bad = true
			var who := str(r["who"])
			var nm := who.capitalize()
			if city and city.get("citizens"):
				var pp: Dictionary = city.citizens._person(who)
				nm = t_(pp.get("name", {"en": nm}))
			rows.append([str(r["at"]), "%s%s: %s" % [L("(doesn't fit) ", "(பொருந்தவில்லை) ") if bad else "", nm, t_(r["text"])],
				Color(0.95, 0.4, 0.35) if bad else FG])
	rows.sort_custom(func(a, b): return str(a[0]) < str(b[0]))
	if rows.is_empty():
		_wrap(Vector2(x + 14.0, top + 20.0), L("Nothing yet. What do I know of that night?", "இன்னும் ஒண்ணுமில்ல. அந்த ராத்திரி பத்தி எனக்கு என்ன தெரியும்?"), 14, DIM, s.size.x - 80.0, 3)
		return
	var last := -1e9
	for row in rows:
		var yy: float = ym.call(row[0])
		draw_circle(Vector2(x, yy), 4.0, row[2])
		var ty := maxf(yy + 4.0, last + 6.0)
		draw_line(Vector2(x + 4.0, yy), Vector2(x + 12.0, ty - 4.0), Color(row[2], 0.6), 1.0)
		var h := _wrap(Vector2(x + 14.0, ty), row[1], 12, row[2], s.end.x - x - 22.0, 3)
		last = ty + h


func _title(s: Rect2, n: Array, col := PK.ACCENT) -> void:
	PK.rr(self, Rect2(s.position.x + 12.0, s.position.y + 32.0, 4.0, 20.0), col, 2.0)
	Hud.text(self, Vector2(s.position.x + 24.0, s.position.y + 49.0), L(n[0], n[1]), 20.0, PK.FG, 700)


func _unread_msgs() -> int:
	var n := 0
	for m in messages:
		if not m["read"]:
			n += 1
	return n


func _money(v: int) -> String:
	var s := str(absi(v))
	if s.length() > 3:                                 # Indian grouping: 1,23,456
		var head := s.left(s.length() - 3)
		var parts: Array = []
		while head.length() > 2:
			parts.push_front(head.right(2))
			head = head.left(head.length() - 2)
		if head != "":
			parts.push_front(head)
		s = ",".join(parts) + "," + s.right(3)
	return ("-" if v < 0 else "") + s


func _draw_call(s: Rect2) -> void:
	var who := t_(ringing["from"])
	var c := s.get_center() + Vector2(0, -90)
	var k := fmod(_t, 1.2) / 1.2
	for q in 2:                                          # (rings going out from the caller)
		var kk := fmod(k + q * 0.5, 1.0)
		draw_arc(c, 52.0 + kk * 40.0, 0.0, TAU, 48, Color(PK.GREEN, 0.55 * (1.0 - kk)), 2.0, true)
	var known := false                                   # (a name he has saved, or only a number)
	for ct in contacts:
		if t_(ct["name"]) == who:
			known = true
	if known:
		PK.avatar(self, c, 46.0, who, PK.name_col(who))
	else:
		PK.silhouette(self, c, 46.0)
	Hud.text(self, Vector2(s.position.x, c.y - 70.0), L("Incoming call", "உள்வரும் அழைப்பு"), 13.0, PK.DIM, 500, HORIZONTAL_ALIGNMENT_CENTER, s.size.x)
	Hud.text(self, Vector2(s.position.x, c.y + 86.0), who, 22.0, PK.FG, 600, HORIZONTAL_ALIGNMENT_CENTER, s.size.x)
	Hud.text(self, Vector2(s.position.x, c.y + 110.0), L("Mobile · Coimbatore", "மொபைல் · கோயம்புத்தூர்"), 12.0, PK.DIM, 400, HORIZONTAL_ALIGNMENT_CENTER, s.size.x)
	var b := Rect2(s.position.x + 20.0, s.end.y - 90.0, s.size.x - 40.0, 60.0)
	var bob := sin(_t * 8.0) * 2.0
	PK.rr(self, Rect2(b.position + Vector2(0, bob), b.size), PK.GREEN, 30.0)
	PK.round_button(self, Vector2(b.position.x + 30.0, b.get_center().y + bob), 22.0, PK.GREEN.lightened(0.15), "phone")
	Hud.text(self, Vector2(b.position.x + 30.0, b.get_center().y + 7.0 + bob), L("Answer", "எடு"), 19.0, Color.WHITE, 700, HORIZONTAL_ALIGNMENT_CENTER, b.size.x - 30.0)


func _draw_viewfinder() -> void:
	var vs := get_viewport_rect().size
	var c := vs * 0.5
	var col := Color(1, 1, 1, 0.85)
	for sx in [-1, 1]:                                 # the corners of the frame and the focus square
		for sy in [-1, 1]:
			var p := c + Vector2(sx * vs.x * 0.3, sy * vs.y * 0.3)
			draw_line(p, p - Vector2(sx * 40.0, 0), col, 3.0)
			draw_line(p, p - Vector2(0, sy * 40.0), col, 3.0)
	draw_rect(Rect2(c - Vector2(40, 40), Vector2(80, 80)), Color(1, 0.85, 0.3, 0.8), false, 2.0)
	draw_circle(Vector2(c.x, vs.y - 70.0), 26.0, Color(1, 1, 1, 0.9))
	draw_circle(Vector2(c.x, vs.y - 70.0), 21.0, Color(0.85, 0.85, 0.88))
	if _flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, vs), Color(1, 1, 1, _flash))


func _glyph(a: String, r: Rect2) -> void:
	var c := r.get_center()
	var w := Color(1, 1, 1, 0.92)
	match a:
		"vandi":                                         # an auto rickshaw from the side: its canopy, its three wheels
			draw_colored_polygon(PackedVector2Array([c + Vector2(-16, 8), c + Vector2(-16, -6), c + Vector2(-8, -14),
				c + Vector2(10, -14), c + Vector2(16, -2), c + Vector2(16, 8)]), w)
			draw_rect(Rect2(c + Vector2(-6, -10), Vector2(12, 9)), APP_COL["vandi"])
			draw_circle(c + Vector2(-10, 10), 4.0, Color(0.15, 0.15, 0.15))
			draw_circle(c + Vector2(11, 10), 4.0, Color(0.15, 0.15, 0.15))
		"rider":                                         # a delivery bag
			draw_rect(Rect2(c - Vector2(15, 9), Vector2(30, 24)), w)
			draw_arc(c + Vector2(0, -9), 8.0, PI, TAU, 12, w, 3.0, true)
			draw_line(c + Vector2(-8, 3), c + Vector2(8, 3), APP_COL["rider"], 3.0)
		"nilam":                                         # a field's boundary stones on a plot
			draw_rect(Rect2(c - Vector2(16, 12), Vector2(32, 24)), w, false, 2.0)
			draw_line(c + Vector2(-16, 0), c + Vector2(16, 0), w, 1.5)
			draw_line(c + Vector2(0, -12), c + Vector2(0, 12), w, 1.5)
		"notes":
			for k in 3:
				draw_line(c + Vector2(-16, -10 + k * 10), c + Vector2(16, -10 + k * 10), w, 3.0)
		"case":
			draw_line(c + Vector2(-8, -16), c + Vector2(-8, 16), w, 2.0)
			for k in 3:
				draw_circle(c + Vector2(-8, -10 + k * 10), 3.0, w)
				draw_line(c + Vector2(-2, -10 + k * 10), c + Vector2(14, -10 + k * 10), w, 2.0)
		"messages":
			draw_rect(Rect2(c - Vector2(18, 13), Vector2(36, 24)), w)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-8, 11), c + Vector2(4, 11), c + Vector2(-10, 20)]), w)
		"contacts":
			draw_circle(c + Vector2(0, -7), 8.0, w)
			draw_rect(Rect2(c + Vector2(-13, 4), Vector2(26, 12)), w)
		"map":
			draw_circle(c + Vector2(0, -5), 10.0, w)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-9, -1), c + Vector2(9, -1), c + Vector2(0, 16)]), w)
			draw_circle(c + Vector2(0, -5), 4.0, APP_COL["map"])
		"camera":
			draw_rect(Rect2(c - Vector2(18, 11), Vector2(36, 24)), w)
			draw_circle(c + Vector2(0, 1), 8.0, APP_COL["camera"])
		"recorder":
			draw_circle(c, 12.0, w)
		"photos":
			draw_rect(Rect2(c - Vector2(16, 12), Vector2(32, 24)), w)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-14, 10), c + Vector2(-2, -4), c + Vector2(10, 10)]), APP_COL["photos"])


# ---- sounds ----
func _ring_sound(on: bool) -> void:
	if on:
		_buzz.stream = _tone([[440.0, 0.4], [480.0, 0.4], [0.0, 1.2]], 0.35, false)
		(_buzz.stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
		(_buzz.stream as AudioStreamWAV).loop_end = int(2.0 * 22050)
		_buzz.play()
	else:
		_buzz.stop()
		_buzz.stream = _tone([[180.0, 0.18], [0.0, 0.08], [180.0, 0.18]], 0.5, true)


## A short sound from steps of [frequency, seconds] (0: silence); "rough" makes it a vibration's buzz.
static func _tone(steps: Array, amp: float, rough: bool) -> AudioStreamWAV:
	var rate := 22050
	var data := PackedByteArray()
	var ph := 0.0
	for st in steps:
		var n := int(float(st[1]) * rate)
		for i in n:
			var v := 0.0
			if float(st[0]) > 0.0:
				ph += float(st[0]) / rate
				v = sin(TAU * ph) if not rough else signf(sin(TAU * ph)) * 0.6 + sin(TAU * ph * 2.0) * 0.3
				var edge := minf(1.0, minf(i, n - i) / 200.0)
				v *= amp * edge
			var s := clampi(int(v * 32767.0), -32768, 32767)
			data.append(s & 0xff)
			data.append((s >> 8) & 0xff)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w
