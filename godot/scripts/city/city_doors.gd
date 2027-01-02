extends Node3D
## Every building in the city can be walked into. On foot, step up to any wall of a building and the door is
## there: "E: go in". You come into a room that suits the building, loaded well below the street while you're
## inside (the rooms of tools/building_interiors.py, tools/story_rooms.py and tools/city_rooms.py):
##   houses, bungalows, cottages            → one of the houses (a family's hall, an old courtyard house, a modern flat)
##   apartment blocks                       → the modern flat
##   shops (a shop on the ground floor)     → a kirana, a tea stall or a restaurant (the same one every time)
##   commercial blocks and tall buildings  → an office
##   hotels                                 → a hotel lobby
##   landmarks                              → their own room (landmarks.json "room", door at "door")
##   Karthik's own house in Ganapathy       → his home (slice.json places.home): his cot, Amma's kitchen
## Inside, E at a room's own spot does what there is to do there (life.gd: eat, sleep, a match, a film...). Public
## rooms have people in them (crowd.gd: on the benches, in the queues, in the pews and the stand; room_walkers.gd:
## walking through) and the sound of them (room_sound.gd).
## E by the doorway inside (or walking out through it) brings you back out where you went in.
const Prof := preload("res://scripts/drive/prof.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")

const ROOMS := "res://assets/interiors/room_%s.glb"
const DoorView := preload("res://scripts/city/door_view.gd")
const Crowd := preload("res://scripts/city/crowd.gd")
const RoomWalkers := preload("res://scripts/city/room_walkers.gd")
const RoomSound := preload("res://scripts/city/room_sound.gd")
const DEPTH := 300.0                 # rooms sit this far below the street
const REACH := 1.6                   # how near a wall you must be for its door
const SHOPS := ["kirana", "bakery", "tea", "restaurant", "kirana", "sweets", "restaurant", "bank", "medical", "hardware", "bakery",
	"juice_shop", "fastfood", "kirana", "tea", "medical"]
## Shops kept in another room's model (a medical and a hardware shop are a counter like the kirana's; a bakery and a
## juice shop are the tea shop's room, its jars and tables; a sweet shop the kirana's shelves; fast food the restaurant's).
const ROOM_MODEL := {"medical": "kirana", "hardware": "kirana", "bakery": "tea", "juice_shop": "tea", "sweets": "kirana",
	"fastfood": "restaurant"}
## Rooms with a counter to buy things at (goods.gd STOCK), by the shopkeeper ("Staff").
const COUNTERS := ["kirana", "medical", "hardware", "fuel"]
const Goods := preload("res://scripts/city/goods.gd")
const Interact := preload("res://scripts/story/interactable.gd")
const Social := preload("res://scripts/city/social.gd")
const HOMES := ["house_mid", "house_old", "house_flat", "house_mid", "house_flat"]   # (Karthik's own "home" is the story's)
const KIT_ROOM := {"apartment": "house_flat", "bungalow": "house", "city_house": "house", "tn_house": "house", "hill_cottage": "house",
	"commercial": "office", "shop_house": "shop", "hotel": "hotel", "mill_shed": "office"}
const NAMES := {"home": "Karthik's house", "house_mid": "the house", "house_old": "the house", "house_flat": "the flat",
	"station": "the station", "bus": "the bus stand", "airport": "the airport", "mall_avinashi": "the mall",
	"mall_sathy": "the mall", "church": "the church", "stadium": "the stadium",
	"collectorate": "the Collectorate", "college": "the college", "trade_fair": "the expo hall",
	"hospital_gov": "the hospital", "hospital_pvt": "the hospital", "temple_hall": "the temple", "kirana": "the kirana store", "tea": "the tea stall", "restaurant": "the restaurant",
	"medical": "the medical shop", "hardware": "the hardware shop", "bakery": "the bakery", "sweets": "the sweet shop",
	"juice_shop": "the juice shop", "fastfood": "the fast-food place",
	"bank": "the bank", "office": "the offices", "hotel": "the hotel", "temple": "the temple", "hospital": "the hospital",
	"fine_dining": "the restaurant", "mess": "the mess", "police": "the police station", "coopbank": "the bank",
	"fuel": "the store"}

var city                             # city_test.gd: walker, streamer, story, indoors
var inside := {}                     # the door you came in by, while you're inside
var _room: Node3D
var _things: Node3D                  # the room's things he can use (interactable.gd), if it has any
var social: Node                     # the room's people noticing what he does (social.gd), where there are people
var _exit := Vector3.ZERO
var _going_out := false
var _near := {}                      # the door you're standing at, if any
var _t := 0.0
var _e_down := false
var _label: Label
var _home := Vector2(INF, INF)       # where Karthik's house stands (the story's "home" place)
var _police := Vector2(INF, INF)     # Nagar Police Station (the story's "police" place): its building is the station
var _bank := Vector2(INF, INF)       # Kovai Nagar Co-op Bank (the story's "bank"): its building is the bank's hall
var _eats: Array[Vector2] = []       # the story's eateries (a place with a board: Hotel Anna Mess, the lunch messes): a mess inside


func _ready() -> void:
	var f := FileAccess.open("res://story/slice.json", FileAccess.READ)
	if f:
		var h = (JSON.parse_string(f.get_as_text()) as Dictionary).get("places", {}).get("home", {})
		if h is Dictionary and h.has("x"):
			_home = Vector2(float(h["x"]), float(h["z"]))
		f.seek(0)
		var pl = (JSON.parse_string(f.get_as_text()) as Dictionary).get("places", {}).get("police", {})
		if pl is Dictionary and pl.has("x"):
			_police = Vector2(float(pl["x"]), float(pl["z"]))
		f.seek(0)
		var bk = (JSON.parse_string(f.get_as_text()) as Dictionary).get("places", {}).get("bank", {})
		if bk is Dictionary and bk.has("x"):
			_bank = Vector2(float(bk["x"]), float(bk["z"]))
		f.seek(0)
		var places: Dictionary = (JSON.parse_string(f.get_as_text()) as Dictionary).get("places", {})
		for pk in places:                                 # (the user, 2026-12-28: E at the hotel came into a house)
			var pv = places[pk]
			if pv is Dictionary and pv.has("sign") and pv.has("x") and str(pk) != "bank":
				_eats.append(Vector2(float(pv["x"]), float(pv["z"])))
	for a in OS.get_cmdline_user_args():                # (testing: --doortest=N walks into N buildings near the start,
		if a.begins_with("--soundtest="):              # (testing: every room sound written as WAVs into the folder)
			RoomSound.save_all(a.get_slice("=", 1))
		if a == "--walktest":                           # (testing: Karthik walking and running, filmed from the side)
			_walk_test.call_deferred()
		if a.begins_with("--doortest="):                #  --doorat=<landmark> into that landmark; screenshots in --shots)
			_door_test.call_deferred(int(a.get_slice("=", 1)))
		if a == "--eaterycheck":                        # (testing: what each building by the story's eateries opens into)
			_eatery_check.call_deferred()
		if a == "--socialtest":                         # (testing: into the nearest office: social.gd's test)
			_social_test.call_deferred()
		if a.begins_with("--roomtest="):                # (testing: into the nearest of each kind of room, a picture
			_room_test.call_deferred(a.get_slice("=", 1).split(","))   #  of its people at work: --shots)
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_label = Label.new()
	_label.anchor_left = 0.5
	_label.anchor_right = 0.5
	_label.anchor_top = 1.0
	_label.anchor_bottom = 1.0
	_label.offset_left = -300
	_label.offset_right = 300
	_label.offset_top = -120
	_label.offset_bottom = -90
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 20)
	_label.add_theme_color_override("font_color", Color(1, 0.95, 0.8))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_label.add_theme_constant_override("outline_size", 6)
	layer.add_child(_label)


func _process(dt: float) -> void:
	var _p0 := Time.get_ticks_usec()
	_process_timed(dt)
	Prof.add("doors", _p0)


func _process_timed(dt: float) -> void:
	var w: Node3D = city.walker if city else null
	var e := Input.is_key_pressed(KEY_E)
	var pressed := e and not _e_down
	_e_down = e
	if w == null:
		_label.text = ""
		if not inside.is_empty():                       # (back in the car somehow: drop the room)
			_drop_room()
		return
	if not inside.is_empty():
		var life = city.life if "life" in city else null
		if life and life.busy:
			_label.text = ""
			return
		var at_door := w.global_position.distance_to(_exit) < 1.8
		var dv = _room.get_node_or_null("DoorView") if _room else null   # (its door: door_view.gd)
		if dv and dv.leaf_pivot == null:
			dv = null
		if dv and dv.walked_out(w.global_position) and not _going_out:   # walked out through the open door: out
			_going_out = true
			leave(w)
			_going_out = false
			return
		var store = city.store if "store" in city else null
		if store and store.visible:
			_label.text = ""
			return
		var fs = city.get("food_shops")                 # (a food business: its counter, its menu: food_shops.gd)
		if fs and store and not at_door and fs.is_food_room(str(inside["room"])) and _staff_near(w):
			_label.text = fs.room_label(str(inside["room"]), str(inside["key"]))
			if pressed:
				fs.open_counter({"id": "room" + str(inside["key"]), "kind": str(inside["room"])}, _room.find_child("StaffPerson", true, false) as Node3D)
			return
		var counter := _counter_near(w) if store and not at_door else false
		if counter:
			var lg: String = city.story.lang if city.story else "en"
			var hk: String = {"kirana": "Kirana", "medical": "Medical", "hardware": "Hardware", "fuel": "Petrol bunk"}[inside["room"]]
			if not city.fines.sim.is_open(hk):          # (the shutter half down: the same hours as the hill towns')
				_label.text = ("கடை மூடியாச்சு (%s)" if lg == "ta" else "Closed now (%s)") % city.fines.sim.hours_text(hk)
				return
			_label.text = ("E: கவுண்டர்: வாங்குங்க" if lg == "ta" else "E: the counter: buy things")
			if pressed:
				store.lang = lg
				store.open(str(Goods.SHOP_NAMES[inside["room"]][lg]), Goods.STOCK[inside["room"]], city.fines.sim.money)
			return
		var todo: Dictionary = life.offer(inside["room"], _room, w.global_position) if life and not at_door else {}
		var bail = city.bail if "bail" in city else null
		var sign: String = bail.offer(inside["room"], _room, w.global_position) if bail and not at_door else ""
		var money = city.money if "money" in city else null
		var pay: String = money.offer(inside["room"], _room, w.global_position) if money and not at_door and sign == "" else ""
		if pay != "":
			sign = pay
		var jobs = city.odd_jobs if "odd_jobs" in city else null   # (the mall's food court, when he's broke)
		var job: String = jobs.offer(inside["room"], _room, w.global_position) if jobs and not at_door and sign == "" and todo.is_empty() else ""
		if job != "":
			sign = job
		if jobs and jobs.busy:
			_label.text = ""
			return
		if _things and is_instance_valid(_things) and _things.busy:
			_label.text = ""
			return
		var use: String = _things.offer(w) if _things and is_instance_valid(_things) and not at_door and todo.is_empty() and sign == "" else ""
		var greet := ""                                   # (by the front desk of a building with people: say why he's here)
		if use == "" and social and is_instance_valid(social) and not at_door and todo.is_empty() and sign == "":
			var sp := _room.find_child("StaffPerson", true, false) as Node3D
			if sp and Vector2(sp.global_position.x - w.global_position.x, sp.global_position.z - w.global_position.z).length() < 2.2:
				greet = social.greet_offer()
		if greet != "":
			sign = greet
		if use != "":
			sign = use
		if dv and at_door:                                # by the door: E opens it or shuts it; open, he walks out
			var lgd: String = city.story.lang if city.story else "en"
			_label.text = dv.prompt(lgd) + ((" · walk out" if lgd == "en" else " · வெளியே நடங்க") if dv.is_open else "")
			if pressed:
				dv.toggle()
			return
		_label.text = ("Inside %s · E: go out" % NAMES.get(inside["room"], "the building")) if at_door else \
			("E: %s" % todo["offer"] if not todo.is_empty() else ("E: " + sign if sign != "" else ""))
		if at_door and pressed:
			_through(w, _exit + Vector3.UP * 1.0, func(): leave(w))
		elif pressed and use != "":
			_things.go(w)
		elif pressed and greet != "":
			social.greet()
		elif pressed and job != "":
			jobs.go()
		elif pressed and pay != "":
			money.go()
		elif pressed and sign != "":
			bail.go()
		elif pressed and not todo.is_empty():
			life.go(todo, _room)
		return
	var ride = city.ride_hail if "ride_hail" in city else null   # (an auto or cab he booked: its line, its E)
	if ride and ride.busy and ride.label() != "":
		_label.text = ride.label()
		if pressed:
			ride.press()
		return
	var bus = city.bus_ride if "bus_ride" in city else null   # (the bus his: its line, its E)
	if bus and bus.busy:
		_label.text = bus.label()
		if pressed:
			bus.press()
		return
	if _story_busy():
		_label.text = ""
		return
	_t -= dt
	if _t <= 0.0:
		_t = 0.15
		_near = door_near(w.global_position)
	if bus and _near.is_empty():                        # (at a bus shelter, no door near: the stop's own line)
		var bl: String = bus.offer(w)
		if bl != "":
			_label.text = bl
			if pressed and bl.begins_with("E"):
				bus.press()
			return
	_label.text = ("E: go into %s" % NAMES.get(_near.get("room", ""), "the building")) if not _near.is_empty() else ""
	var day_now: int = int(city.fines.sim.day) if city.fines else 0
	if not _near.is_empty() and Social.ROOMS.has(str(_near.get("room", ""))) and Social.barred(str(_near.get("key", "")), day_now):
		_label.text = ("The guard shakes his head: not today" if (city.story == null or city.story.lang == "en") else "செக்யூரிட்டி தலையாட்டுறாரு: இன்னைக்கு இல்ல")
		return
	if pressed and not _near.is_empty():
		var d := _near
		_through(w, Vector3(d["pos"].x, w.global_position.y + 1.05, d["pos"].z) - d["out"] * 0.05, func(): enter(d, w))


var _going := false                  # (his hand is on the door: E again does nothing till he's through)


## His hand on the door first (player.gd reach), then through it.
func _through(w: Node3D, handle: Vector3, then: Callable) -> void:
	if _going:
		return
	_going = true
	if w.has_method("reach"):
		await w.reach(handle, "open", 0.2)
	_going = false
	if is_instance_valid(w):
		then.call()


## By the room's shopkeeper (its Staff mark), whatever the room.
func _staff_near(w: Node3D) -> bool:
	var m := _room.find_child("Staff", true, false) as Node3D if _room else null
	return m != null and Vector2(m.global_position.x - w.global_position.x, m.global_position.z - w.global_position.z).length() < 2.2


## By the shopkeeper of a shop with a counter (COUNTERS).
func _counter_near(w: Node3D) -> bool:
	if not inside.get("room", "") in COUNTERS or _room == null:
		return false
	var m := _room.find_child("Staff", true, false) as Node3D
	return m != null and Vector2(m.global_position.x - w.global_position.x, m.global_position.z - w.global_position.z).length() < 2.2


## The story has its own E here (a room of its own, an eatery's door): the doors keep out of its way.
func _story_busy() -> bool:
	var st = city.story if city else null
	if st == null:
		return false
	if st.room != null:
		return true
	if st.box and st.box.visible:                       # (someone is talking: their words, not a door's)
		return true
	return st.has_method("claims_e") and st.claims_e(city.walker.global_position)


## The door of the building wall nearest p, if p is within REACH of it: {pos, out, room, key}.
func door_near(p: Vector3) -> Dictionary:
	var s = city.streamer
	var here := Vector2(p.x, p.z)
	var best := {}
	var bd := REACH
	for lm in s.landmarks:                              # a landmark's own door first
		if lm.has("door") and lm.has("room"):
			var c := cos(float(lm["yaw"]))
			var sn := sin(float(lm["yaw"]))
			var bx: float = lm["door"][0]
			var gz: float = -float(lm["door"][1])
			var dp := Vector2(float(lm["x"]) + bx * c + gz * sn, float(lm["z"]) - bx * sn + gz * c)
			if here.distance_to(dp) < 3.0:
				return {"pos": Vector3(dp.x, p.y, dp.y), "out": Vector3(sn, 0, c), "room": lm["room"], "key": lm["name"]}
	var k := Vector2i(floori(p.x / s.tile), floori(p.z / s.tile))
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var node: Node3D = s.loaded.get(k + Vector2i(dx, dz))
			if node == null:
				continue
			for b in node.get_meta("bldinfo", []):
				var centre: Vector2 = b[1]
				if centre.distance_squared_to(here) > 3600.0:
					continue
				var poly: PackedVector2Array = b[0]
				for i in poly.size():
					var a := poly[i]
					var q := Geometry2D.get_closest_point_to_segment(here, a, poly[(i + 1) % poly.size()])
					var d := q.distance_to(here)
					if d < bd:
						var ed := poly[(i + 1) % poly.size()] - a
						var nrm := Vector2(ed.y, -ed.x).normalized()
						if nrm.dot(q - centre) < 0.0:
							nrm = -nrm
						bd = d
						best = {"pos": Vector3(q.x, p.y, q.y), "out": Vector3(nrm.x, 0, nrm.y),
							"room": "home" if centre.distance_to(_home) < 10.0 else ("police" if centre.distance_to(_police) < 25.0 else
								("coopbank" if centre.distance_to(_bank) < 25.0 else ("mess" if _eatery(centre) else _room_for(b, s)))),
							"key": "%d,%d" % [roundi(centre.x), roundi(centre.y)]}
	return best


## A building of one of the story's eateries (its board within 12 m of the building's centre).
func _eatery(c: Vector2) -> bool:
	for e in _eats:
		if c.distance_to(e) < 12.0:                     # (the eatery's own building, not its neighbours)
			return true
	return false


## Which room a building opens into (the same every time: picked by where it stands).
func _room_for(b: Array, s) -> String:
	var floors: int = b[2]
	var shop: bool = b[3]
	var variant: int = b[5]
	var h: int = absi(hash(Vector2i(roundi(b[1].x), roundi(b[1].y))))
	var vnames: Array = s.index.get("variants", [])
	if variant >= 0 and variant < vnames.size():
		for pre in KIT_ROOM:
			if str(vnames[variant]).begins_with(pre):
				var r: String = KIT_ROOM[pre]
				if r == "shop":
					return SHOPS[h % SHOPS.size()]
				return HOMES[h % HOMES.size()] if r == "house" else r
	if shop:
		return SHOPS[h % SHOPS.size()]
	if floors >= 5:
		return "office"
	return HOMES[h % HOMES.size()]


func enter(d: Dictionary, walker: Node3D) -> void:
	var path: String = load("res://scripts/city/city_streamer.gd").baked(ROOMS % ROOM_MODEL.get(d["room"], d["room"]))
	if not ResourceLoader.exists(path):
		return
	inside = d
	_latch(d)
	_room = (load(path) as PackedScene).instantiate() as Node3D
	if path.ends_with("_ao.glb"):
		load("res://scripts/city/city_streamer.gd").use_baked_ao(_room)
	_room.name = "Room"
	add_child(_room)
	_room.global_position = d["pos"] + Vector3(0, -DEPTH, 0)
	_room.rotation.y = atan2(d["out"].x, d["out"].z)
	var body := StaticBody3D.new()                      # walls and furniture are solid
	_room.add_child(body)
	for mi in _room.find_children("*", "MeshInstance3D", true, false):
		var cs := CollisionShape3D.new()
		cs.shape = (mi as MeshInstance3D).mesh.create_trimesh_shape()
		cs.transform = _room.global_transform.affine_inverse() * (mi as MeshInstance3D).global_transform
		var m3 := (mi as MeshInstance3D).mesh
		for si in m3.get_surface_count():                  # (glass: people see through it, social.gd)
			var mat := m3.surface_get_material(si)
			if mat and mat.resource_name.to_lower().contains("glass"):
				cs.set_meta("see_through", true)
		body.add_child(cs)
	var eatery: bool = Goods.business(str(d["room"])).get("seats", false)   # (a place to eat: some tables kept free)
	var people := Crowd.fill(_room, body, d["key"], 0.4 if eatery else 0.7, str(d["room"]))   # the station's travellers, the mall's shoppers...
	var walking := RoomWalkers.new()                       # and some walking through
	walking.name = "Walkers"
	_room.add_child(walking)
	people += walking.setup(_room, d["key"], walker)
	var sound := RoomSound.new()                           # and how it sounds
	sound.name = "Sound"
	_room.add_child(sound)
	var t0 := Time.get_ticks_msec()
	sound.setup(d["room"], people)
	if Time.get_ticks_msec() - t0 > 50:
		print("DOOR sound for %s made in %d ms" % [d["room"], Time.get_ticks_msec() - t0])
	var lights := _room.find_children("Light_*", "", true, false)
	for e in lights:                                    # the room's own lights (story rooms), else a ceiling light
		var l := OmniLight3D.new()
		l.omni_range = 6.5
		l.light_energy = 1.2
		if String(e.name).begins_with("Light_lamp"):     # an oil lamp, a bulb: warm
			l.light_color = Color(1.0, 0.72, 0.42)
		(e as Node3D).add_child(l)
	if lights.is_empty():
		var light := OmniLight3D.new()
		light.omni_range = 12.0
		light.light_energy = 1.1
		light.light_color = Color(1.0, 0.97, 0.9)
		light.position = Vector3(0, 2.9, 0)
		_room.add_child(light)
	var entry := _room.find_child("Entry", true, false) as Node3D
	var ex := _room.find_child("Exit", true, false) as Node3D
	if entry == null:                                   # (a story room: its door mark is both)
		entry = _room.find_child("Mark_door", true, false) as Node3D
		ex = entry
	_exit = ex.global_position if ex else _room.global_position
	var veil := CollisionShape3D.new()                   # just outside the doorway, unseen: the camera stays in
	var vb := BoxShape3D.new()                             # (it would look out at the city 300 m above)
	vb.size = Vector3(6.0, 6.0, 0.1)
	veil.shape = vb
	body.add_child(veil)
	veil.global_transform = Transform3D(_room.global_basis, _exit + _room.global_basis.z * 0.75 + Vector3(0, 2.5, 0))
	var staff := _room.find_child("Staff", true, false) as Node3D
	if staff:
		var srng := RandomNumberGenerator.new()          # one of the crowd people (the same one every visit)
		srng.seed = hash(d["key"] + "staff")
		var npc := Crowd.person(_room, srng)
		if npc:
			npc.name = "StaffPerson"
			npc.global_position = staff.global_position
			var to_door := _exit - staff.global_position
			npc.rotation.y = atan2(to_door.x, to_door.z)
			var sdo: Array = Crowd.STAFF_DO.get(str(d["room"]), ["Idle", "crowd/HandsFront"])   # at their work
			Crowd.busy(npc, sdo, srng, 0.0)
			var life := Crowd.Life.new()
			life.name = "StaffLife"
			life.people.append([npc, sdo, srng.randf_range(12.0, 30.0)])
			_room.add_child(life)
	_things = Interact.attach(_room, ROOM_MODEL.get(d["room"], d["room"]), city, city.story if "story" in city else null)
	social = Social.attach(_room, str(d["room"]), str(d["key"]), city)
	var dex := ex.global_position if ex else _room.global_position   # the street through the doorway (door_view.gd)
	DoorView.attach(city, _room, dex, d["out"], d["pos"], d["out"])
	var at: Vector3 = entry.global_position if entry else _room.global_position
	var into := (_room.global_position - at)
	walker.global_position = at + Vector3(0, 0.15, 0) + Vector3(into.x, 0, into.z).normalized() * 0.8
	walker.velocity = Vector3.ZERO
	walker.rotation.y = atan2(-into.x, -into.z)
	city.indoors = true
	print("DOOR in %s (%s)%s" % [d["room"], d["key"], (" · %d people" % people) if people > 0 else ""])


## A house's front gate: its latch as he goes in or out (assets/sfx/gate_latch).
func _latch(d: Dictionary) -> void:
	if str(d.get("room", "")) == "home" or str(d.get("room", "")).begins_with("house_"):
		Sfx.play(self, "gate_latch", null, -10.0)


func leave(walker: Node3D) -> void:
	if inside.is_empty():
		return
	var d := inside
	_latch(d)
	_drop_room()
	var at: Vector3 = d["pos"] + d["out"] * 1.4
	var road := _road_side(at, d["pos"], d["out"])       # out to the street: on the footpath by the road, facing it
	var along := false
	var porch := _porch_spot(d["pos"], d["out"])        # (a forecourt before the door, a porch over it: the hospital's)
	if not road.is_empty() and porch != Vector3.INF and Vector2(road["pos"].x - d["pos"].x, road["pos"].z - d["pos"].z).length() > 7.0:
		walker.global_position = porch + Vector3(0, 0.4, 0)   # (a few steps out of the door, facing the street)
		walker.rotation.y = atan2(-d["out"].x, -d["out"].z)
		walker.velocity = Vector3.ZERO
		print("DOOR out of %s, under its porch at %s (the door at y %.2f)" % [d["room"], str(porch), d["pos"].y])
		return
	if road.is_empty() or Vector2(road["pos"].x - d["pos"].x, road["pos"].z - d["pos"].z).length() > 15.0:
		var sp := _front_of(d["pos"], d["out"])         # (the street found is off to the side, not before the door: the
		if sp != Vector3.INF:                            #  hospital's drive isn't a street, and he came out 26 m along
			road = {"pos": sp}                           #  the lane beside it, the user, 2027-01-01: "I am in empty
			along = true                                 #  place"): straight out of the door instead, where his vehicle is
	if road.is_empty():
		walker.global_position = at + Vector3(0, 0.4, 0)
		walker.rotation.y = atan2(-d["out"].x, -d["out"].z)
	else:
		walker.global_position = road["pos"] + Vector3(0, 0.4, 0)
		walker.rotation.y = atan2(-d["out"].x, -d["out"].z)            # (his back to the building, the street before him)
		if along:                                        # (a step out of the door: turned along the front, the way with
			var side: Vector3 = d["out"].cross(Vector3.UP)   #  the most room behind him, so the camera isn't in a wall)
			var space := (city as Node3D).get_world_3d().direct_space_state
			var eye: Vector3 = road["pos"] + Vector3.UP * 1.6
			var room := func(dir: Vector3) -> float:
				var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + dir * 8.0))
				return 8.0 if h.is_empty() else eye.distance_to(h["position"])
			var face: Vector3 = side if room.call(-side) >= room.call(side) else -side
			walker.rotation.y = atan2(-face.x, -face.z)
	walker.velocity = Vector3.ZERO
	print("DOOR out of %s" % d["room"])


## Three metres out of a door onto open ground before it (the floor found from above the door's head: under a porch
## roof, not on it), clear to stand in. INF if it's a wall, a drop or a car there.
func exit_spot(door: Vector3, out: Vector3) -> Vector3:
	return _porch_spot(door, out)


func _porch_spot(door: Vector3, out: Vector3) -> Vector3:
	var space := (city as Node3D).get_world_3d().direct_space_state
	for dist in [3.0, 2.2, 3.8]:
		var p: Vector3 = door + out * dist
		var hq := PhysicsRayQueryParameters3D.create(Vector3(p.x, door.y + 1.2, p.z), Vector3(p.x, door.y - 2.5, p.z))
		var hit := space.intersect_ray(hq)
		if hit.is_empty() or (hit["normal"] as Vector3).y < 0.8:
			continue
		var g: Vector3 = hit["position"]
		var bq := PhysicsRayQueryParameters3D.create(g + Vector3.UP * 0.5, g + Vector3.UP * 1.8)
		if not space.intersect_ray(bq).is_empty():
			continue
		var wq := PhysicsRayQueryParameters3D.create(door + Vector3.UP * 1.0 + out * 0.4, g + Vector3.UP * 1.0)
		if not space.intersect_ray(wq).is_empty():
			continue
		return g
	return Vector3.INF


## The road nearest a door (within 40 m): a place on its edge, the door's side (on the footpath, a step off the
## carriageway), and which way the road is from there. Empty if there's none near.
func _road_side(at: Vector3, door := Vector3.INF, out := Vector3.ZERO) -> Dictionary:
	var s = city.streamer
	if s == null:
		return {}
	var best := INF
	var bq := Vector3.ZERO
	var bw := 0.0
	for k in s.loaded:
		var node: Node3D = s.loaded[k]
		if node == null or not is_instance_valid(node):
			continue
		for r in node.get_meta("roads", []):
			if r.get("fly", false) or not str(r["c"]) in ["trunk", "primary", "secondary", "tertiary", "unclassified",
					"residential", "living_street"]:
				continue
			var p: PackedFloat32Array = r["p"]
			for i in p.size() / 3 - 1:
				var a := Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2])
				var b := Vector3(p[i * 3 + 3], p[i * 3 + 4], p[i * 3 + 5])
				var q := Geometry3D.get_closest_point_to_segment(Vector3(at.x, a.y, at.z), a, b)
				if door != Vector3.INF and Vector2(q.x - door.x, q.z - door.z).dot(Vector2(out.x, out.z)) < 1.0:
					continue                                 # (behind the door: a road the building stands over)
				var dd := Vector2(q.x - at.x, q.z - at.z).length_squared()
				if dd < best:
					best = dd
					bq = q
					bw = float(r["w"]) * 0.5
	if best > 40.0 * 40.0:
		return {}
	var away := Vector3(at.x - bq.x, 0.0, at.z - bq.z)
	if away.length() < 0.1:
		away = Vector3(1, 0, 0)
	away = away.normalized()
	var along := away.cross(Vector3.UP)
	# a place on the road's edge, open to the sky at the street's level: not under a porch or on a roof (a landmark
	# can stand over the road's line). The door's side first, then along the road both ways, then the far side.
	for side in [1.0, -1.0]:
		for step in [0.0, 4.0, -4.0, 8.0, -8.0, 12.0, -12.0, 18.0, -18.0]:
			var spot: Vector3 = bq + away * side * maxf(bw - 0.8, 0.5) + along * step
			if door != Vector3.INF and Vector2(spot.x - door.x, spot.z - door.z).dot(Vector2(out.x, out.z)) < 1.0:
				continue
			var y := _clear_ground(spot)
			if not is_nan(y):
				return {"pos": Vector3(spot.x, y, spot.z), "face": away * side}
	return {}


## The ground at (x, z) if a man can stand there under the open sky: the first thing straight down from high above
## is level ground near the street's own height, not a roof, a porch or a wall top. NAN otherwise.
func _clear_ground(p: Vector3) -> float:
	var s = city.streamer
	var road_y: float = s.height_at(p.x, p.z) if s else p.y
	if is_nan(road_y):
		road_y = p.y
	var space := (city as Node3D).get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, road_y + 30.0, p.z), Vector3(p.x, road_y - 5.0, p.z))
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return NAN
	var hy: float = hit["position"].y
	if absf(hy - road_y) > 1.2 or (hit["normal"] as Vector3).y < 0.8:
		return NAN
	return hy


## Just outside a building's front, straight out from its door mark (which stands inside the building's solid): past
## the first wall met at waist height going out, a step further, on level ground. INF if none within 12 m.
func _front_of(door: Vector3, out: Vector3) -> Vector3:
	var s = city.streamer
	var space := (city as Node3D).get_world_3d().direct_space_state
	var gy0: float = s.height_at(door.x, door.z) if s else door.y
	var y0 := minf(door.y, gy0) if not is_nan(gy0) else door.y
	var from := Vector3(door.x, y0 + 1.0, door.z)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + out * 12.0))
	var start := 1.4
	if not hit.is_empty():
		start = Vector2(hit["position"].x - door.x, hit["position"].z - door.z).length() + 1.0
	for k in [0.0, 0.6, 1.4, 2.4]:
		var p: Vector3 = door + out * (start + float(k))
		var g := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, y0 + 1.7, p.z), Vector3(p.x, y0 - 3.0, p.z)))
		if not g.is_empty() and (g["normal"] as Vector3).y > 0.8:
			return Vector3(p.x, (g["position"] as Vector3).y, p.z)
	return Vector3.INF


func _drop_room() -> void:
	inside = {}
	if _room:
		_room.queue_free()
		_room = null
	city.indoors = false


## (testing) Out of the car, then up to the wall of building after building (or the landmark of --doorat), in through
## its door, a look round, and out again: a screenshot outside and inside each time. --doordo: the outing there too
## (life.gd: the match, the film...), with screenshots of the offer, while it lasts and after.
func _eatery_check() -> void:
	await get_tree().create_timer(10.0).timeout
	var s = city.streamer
	for e in _eats:
		city.car.global_position = Vector3(e.x + 12.0, city.car.global_position.y + 2.0, e.y + 12.0)
		await get_tree().create_timer(12.0).timeout
		for k in s.loaded:
			var node: Node3D = s.loaded[k]
			if node == null:
				continue
			for b in node.get_meta("bldinfo", []):
				var c: Vector2 = b[1]
				if c.distance_to(e) < 40.0:
					var d := door_near(Vector3(b[0][0].x, 0, b[0][0].y))
					print("EATERY %s building at %.0f,%.0f (%.0f m): %s" % [e, c.x, c.y, c.distance_to(e), d.get("room", "?")])


func _door_test(n: int) -> void:
	var tree := get_tree()
	if city.fines:
		city.fines.persist = false                      # (a test doesn't touch the saved game)
	await tree.create_timer(12.0).timeout
	city.toggle_on_foot()
	await tree.create_timer(2.0).timeout
	var shots: String = city.shots_dir
	var at := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--doorat="):
			at = a.get_slice("=", 1)
	var seen := {}
	var life = city.life if "life" in city else null
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--doorlife=") and life:         # energy,tiredness,stress to start from
			var v := a.get_slice("=", 1).split(",")
			life.energy = float(v[0])
			life.tiredness = float(v[1])
			life.stress = float(v[2])
	for k in n:
		var w: Node3D = city.walker
		var d := {}
		if at != "":
			for lm in city.streamer.landmarks:
				if lm["name"] == at and lm.has("door"):
					var c := cos(float(lm["yaw"]))
					var sn := sin(float(lm["yaw"]))
					var gz: float = -float(lm["door"][1])
					var p := Vector3(float(lm["x"]) + lm["door"][0] * c + gz * sn, float(lm["y"]) + 1.0,
						float(lm["z"]) - lm["door"][0] * sn + gz * c)
					w.global_position = p + Vector3(sn, 0, c) * 2.0
					await tree.create_timer(8.0).timeout
					d = door_near(w.global_position)
		elif "--doorhome" in OS.get_cmdline_user_args():  # Karthik's house: set down in its street, in at its wall
			w.global_position = Vector3(_home.x, w.global_position.y + 40.0, _home.y)
			w.velocity = Vector3.ZERO
			await tree.create_timer(1.0).timeout
			while not (w as CharacterBody3D).is_on_floor():
				await tree.create_timer(0.5).timeout
			await tree.create_timer(3.0).timeout
			d = _a_door(w.global_position, seen)
			if not d.is_empty():
				w.global_position = d["pos"] + d["out"] * 0.9 + Vector3(0, 0.6, 0)
				await tree.create_timer(1.5).timeout
				d = door_near(w.global_position)
			print("DOORTEST home: %.0f m from the house's place" % Vector2(w.global_position.x, w.global_position.z).distance_to(_home))
		else:
			d = _a_door(w.global_position, seen)
			if not d.is_empty():
				w.global_position = d["pos"] + d["out"] * 0.9 + Vector3(0, 0.6, 0)
				w.rotation.y = atan2(d["out"].x, d["out"].z)
				await tree.create_timer(1.5).timeout
				d = door_near(w.global_position)
		if d.is_empty():
			print("DOORTEST %d no door" % k)
			continue
		for a2 in OS.get_cmdline_user_args():          # --doorroom=a,b,c: building k opens into room k of these
			if a2.begins_with("--doorroom="):
				var rs := a2.get_slice("=", 1).split(",")
				d["room"] = rs[k % rs.size()]
		seen[d["key"]] = true
		if shots != "":
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("%s/door_%02d_out.jpg" % [shots, k], 0.85)
		var dd := d                                     # (his hand on the door first, as when you press E)
		_through(w, Vector3(d["pos"].x, w.global_position.y + 1.05, d["pos"].z) - d["out"] * 0.05, func(): enter(dd, w))
		await tree.create_timer(0.3).timeout
		if shots != "" and k == 0:
			await _shot(shots, "door_%02d_hand" % k)
		while _going:
			await tree.process_frame
		await tree.create_timer(2.5).timeout
		if shots != "":
			if "_pitch" in w:                               # (the view level, looking into the room)
				w._pitch = -0.2
				w.head.rotation.x = -0.2
			await tree.create_timer(0.3).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("%s/door_%02d_in_%s.jpg" % [shots, k, d["room"]], 0.85)
		if "--doorwatch" in OS.get_cmdline_user_args():   # (and a few seconds of the people in it)
			for j in 4:
				await tree.create_timer(1.5).timeout
				await _shot(shots, "door_%02d_watch_%d" % [k, j])
		if "--doorbuy" in OS.get_cmdline_user_args() and d["room"] in COUNTERS:   # (testing: buy at the counter, use it)
			var m2 := _room.find_child("Staff", true, false) as Node3D
			w.global_position = m2.global_position + Vector3(0, 0.1, 0)
			await tree.create_timer(1.0).timeout
			print("DOORTEST counter %s: %s, says \"%s\" at %s" % [d["room"], _counter_near(w), _label.text, city.fines.sim.clock_text(city.fines.sim.minute)])
			var st = city.store
			st.open(str(Goods.SHOP_NAMES[d["room"]]["en"]), Goods.STOCK[d["room"]], city.fines.sim.money)
			st.change(0, 1)
			st.change(1, 2)
			await tree.create_timer(0.6).timeout
			await _shot(shots, "door_%02d_counter" % k)
			var before: int = city.fines.sim.money
			st.pay()
			print("DOORTEST bought: bag %s, paid %d" % [str(Goods.bag(city.fines._save_data)), before - city.fines.sim.money])
			if life and Goods.has(city.fines._save_data, "first_aid"):
				life.hurt = 50.0
				print("DOORTEST first aid: %s → hurt %.0f" % [city.bag.use("first_aid"), life.hurt])
			city.bag.toggle()
			await tree.create_timer(0.6).timeout
			await _shot(shots, "door_%02d_bag" % k)
			city.bag.toggle()
		if "--doordo" in OS.get_cmdline_user_args() and life and life.DOINGS.has(d["room"]):   # (and what's done there)
			for j in life.DOINGS[d["room"]].size():
				var m := _room.find_child(life.DOINGS[d["room"]][j]["mark"], true, false) as Node3D
				if m == null:
					print("DOORTEST no mark %s" % life.DOINGS[d["room"]][j]["mark"])
					continue
				w.global_position = m.global_position + Vector3(0, 0.1, 0)
				await tree.create_timer(1.0).timeout
				var todo: Dictionary = life.offer(d["room"], _room, w.global_position)
				print("DOORTEST offer %s: %s" % [d["room"], todo.get("offer", "none")])
				if todo.is_empty():
					continue
				_shot(shots, "door_%02d_%d_offer" % [k, j])
				await RenderingServer.frame_post_draw
				life.go(todo, _room)
				await tree.create_timer(3.5).timeout
				await _shot(shots, "door_%02d_%d_during" % [k, j])
				await tree.create_timer(5.0).timeout
				await _shot(shots, "door_%02d_%d_after" % [k, j])
				await tree.create_timer(4.0).timeout
		leave(w)
		await tree.create_timer(1.0).timeout
		print("DOORTEST %d %s %s ok" % [k, d["key"], d["room"]])
	tree.quit()


## (testing) The wall of the nearest building not yet visited, as a door.
func _a_door(p: Vector3, seen: Dictionary) -> Dictionary:
	var s = city.streamer
	var here := Vector2(p.x, p.z)
	var best := {}
	var bd := 120.0
	for node in s.loaded.values():
		for b in (node as Node3D).get_meta("bldinfo", []):
			var centre: Vector2 = b[1]
			var key := "%d,%d" % [roundi(centre.x), roundi(centre.y)]
			if seen.has(key) or centre.distance_to(here) > bd:
				continue
			var poly: PackedVector2Array = b[0]
			var q := Geometry2D.get_closest_point_to_segment(here, poly[0], poly[1])
			var nrm := Vector2(poly[1].y - poly[0].y, -(poly[1].x - poly[0].x)).normalized()
			if nrm.dot(q - centre) < 0.0:
				nrm = -nrm
			bd = centre.distance_to(here)
			best = {"pos": Vector3(q.x, p.y, q.y), "out": Vector3(nrm.x, 0, nrm.y), "room": _room_for(b, s), "key": key}
	return best


func _shot(dir: String, name: String) -> void:
	if dir == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [dir, name], 0.85)


## (testing) --walktest --shots=DIR: out of the car, Karthik runs along the road, stops, walks, turns, filmed from the
## side by a camera that keeps pace: frames in DIR (walk_NNN.jpg) to judge the gait by.
func _walk_test() -> void:
	var tree := get_tree()
	if city.fines:
		city.fines.persist = false
	await tree.create_timer(12.0).timeout
	city.toggle_on_foot()
	await tree.create_timer(2.0).timeout
	var w: Node3D = city.walker
	if "--walktired" in OS.get_cmdline_user_args() and "life" in city and city.life:   # (and he drops off mid-walk)
		city.life.tiredness = 99.8
	var cam := Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	var plan := [["move_forward", "run", 3.0], ["", "", 1.2], ["move_forward", "", 3.0], ["move_forward", "", 1.0, 0.8],
		["", "", 1.5]]                                     # run along the road, stop, walk, turn, stop
	var n := 0
	for p in plan:
		var t := 0.0
		if p[0] != "":
			Input.action_press(p[0])
		if p[1] != "":
			Input.action_press(p[1])
		while t < p[2]:
			if p.size() > 3:                               # turning while walking
				w.rotation.y += p[3] * get_process_delta_time()
			var side: Vector3 = w.global_basis.x
			cam.global_position = w.global_position + side * 3.2 + Vector3(0, 1.0, 0)
			cam.look_at(w.global_position + Vector3(0, 0.9, 0))
			cam.make_current()
			await RenderingServer.frame_post_draw
			if city.shots_dir != "" and n % 3 == 0:
				get_viewport().get_texture().get_image().save_jpg("%s/walk_%03d.jpg" % [city.shots_dir, n / 3], 0.8)
			n += 1
			t += get_process_delta_time()
		for act in [p[0], p[1]]:
			if act != "":
				Input.action_release(act)
	while "life" in city and city.life and city.life.busy:   # (asleep on his feet: until he's up again)
		await tree.create_timer(1.0).timeout
	print("WALKTEST frames %d" % (n / 3))
	tree.quit()


## (testing) Out of the car, into the nearest office building (social.gd runs its test inside).
func _social_test() -> void:
	var tree := get_tree()
	await tree.create_timer(12.0).timeout
	city.toggle_on_foot()
	await tree.create_timer(1.5).timeout
	var w: Node3D = city.walker
	var seen := {}
	for k in 400:
		var d := _a_door(w.global_position, seen)
		if d.is_empty():
			break
		seen[d["key"]] = true
		if str(d["room"]) == "office":
			print("SOCIALTEST into the office at %s" % d["key"])
			w.global_position = d["pos"] + d["out"] * 0.9 + Vector3(0, 0.6, 0)
			await tree.physics_frame
			enter(d, w)
			return
	print("SOCIALTEST no office near")
	tree.quit()


func _room_test(kinds: Array) -> void:
	var tree := get_tree()
	await tree.create_timer(12.0).timeout
	city.toggle_on_foot()
	await tree.create_timer(1.5).timeout
	var w: Node3D = city.walker
	var home: Vector3 = w.global_position
	for kind in kinds:
		var seen := {}
		var found := false
		var forced := false
		for k in 601:
			var d := _a_door(home, seen)
			if k == 600 or d.is_empty():                 # (no such door near: that kind of room at the nearest door,
				if forced or _a_door(home, {}).is_empty():  #  e.g. the dealership's showroom, reached in the story)
					break
				forced = true
				d = _a_door(home, {})
				d["room"] = kind
				d["key"] = "test_" + str(kind)
			seen[d["key"]] = true
			if str(d["room"]) != str(kind):
				continue
			found = true
			w.global_position = d["pos"] + d["out"] * 0.9 + Vector3(0, 0.6, 0)
			await tree.physics_frame
			enter(d, w)
			await tree.create_timer(20.0 if "--roomwalkprobe" in OS.get_cmdline_user_args() else 3.0).timeout
			if "_pitch" in w:
				w._pitch = -0.2
				w.head.rotation.x = -0.2
			await tree.create_timer(0.4).timeout
			await RenderingServer.frame_post_draw
			var doing := []
			for n in _room.find_children("*", "Node3D", true, false):
				if n.has_meta("doing"):
					doing.append(str(n.get_meta("doing")).trim_prefix("crowd/"))
			print("ROOMTEST %s (%s): %s" % [kind, d["key"], ", ".join(doing)])
			get_viewport().get_texture().get_image().save_jpg("%s/room_%s.jpg" % [city.shots_dir, kind], 0.85)
			if "--sitcine" in OS.get_cmdline_user_args() and city.get("life"):   # (testing: the room's sit, as it plays)
				var lf = city.life
				var dd: Dictionary = lf.DOINGS.get(str(kind), [{}])[0]
				var fs: Node3D = lf._free_seat(_room, w.global_position)
				print("SITCINE seat %s" % [fs.name if fs else "none"])
				if fs:
					w.global_position = fs.global_position + (-fs.global_basis.z) * 1.2 + Vector3(0, 0.1, 0)
					await tree.create_timer(0.5).timeout
					lf.go(dd, _room)
					for i in 6:
						await tree.create_timer(1.6).timeout
						await RenderingServer.frame_post_draw
						get_viewport().get_texture().get_image().save_jpg("%s/sitcine_%d.jpg" % [city.shots_dir, i], 0.85)
					while lf.busy:
						await tree.create_timer(0.5).timeout
					await tree.create_timer(1.5).timeout
					await RenderingServer.frame_post_draw
					get_viewport().get_texture().get_image().save_jpg("%s/sitcine_after.jpg" % city.shots_dir, 0.85)
					print("SITCINE done at %s" % str(w.global_position.snapped(Vector3.ONE * 0.1)))
			if "--doorviewshot" in OS.get_cmdline_user_args():   # (testing: turned to the doorway, the street through it)
				await tree.create_timer(1.5).timeout
				var dv := _room.find_child("DoorView", true, false) as Node3D
				if dv:
					var back := dv.global_position + dv.global_basis.z * 2.6
					w.global_position = Vector3(back.x, w.global_position.y, back.z)
					var to := dv.global_position - back
					w._model_yaw = atan2(to.x, to.z)
					w.rotation.y = w._model_yaw - PI
					w._pitch = 0.0
					w.head.rotation.x = 0.0
					await tree.create_timer(1.2).timeout
					await RenderingServer.frame_post_draw
					get_viewport().get_texture().get_image().save_jpg("%s/door_%s.jpg" % [city.shots_dir, kind], 0.85)
					var cm := get_viewport().get_camera_3d()
					var sv := dv.get_node_or_null("Street") as SubViewport
					if sv:
						sv.get_texture().get_image().save_jpg("%s/door_%s_street.jpg" % [city.shots_dir, kind], 0.85)
						print("DOORVIEWCAM at %s near %.2f street door %s out %s" % [str(dv._cam.global_position.snapped(Vector3.ONE * 0.1)), dv._cam.near, str(dv.street_xf.origin.snapped(Vector3.ONE * 0.1)), str((-dv.street_xf.basis.z).snapped(Vector3.ONE * 0.01))])
					print("DOORVIEWSHOT dv %s out %s walker %s cam %s (%s) exit %s" % [str(dv.global_position.snapped(Vector3.ONE * 0.01)), str((-dv.global_basis.z).snapped(Vector3.ONE * 0.01)), str(w.global_position.snapped(Vector3.ONE * 0.01)), str(cm.global_position.snapped(Vector3.ONE * 0.01)) if cm else "-", cm.name if cm else "-", str(_exit.snapped(Vector3.ONE * 0.01))])
					w._model_yaw += 0.55
					w.rotation.y += 0.55
					await tree.create_timer(0.8).timeout
					await RenderingServer.frame_post_draw
					get_viewport().get_texture().get_image().save_jpg("%s/door_%s_side.jpg" % [city.shots_dir, kind], 0.85)
					await tree.create_timer(2.0).timeout
					var f_open := Engine.get_frames_per_second()
					dv.toggle(false)                           # shut, then open and walked out through
					await tree.create_timer(1.2).timeout
					w._model_yaw -= 0.55
					w.rotation.y -= 0.55
					await tree.create_timer(0.5).timeout
					await RenderingServer.frame_post_draw
					get_viewport().get_texture().get_image().save_jpg("%s/door_%s_shut.jpg" % [city.shots_dir, kind], 0.85)
					await tree.create_timer(2.0).timeout
					print("DOORVIEWFPS %s: door open, in view %.0f fps; shut %.0f fps" % [kind, f_open, Engine.get_frames_per_second()])
					dv.toggle(true)
					await tree.create_timer(1.0).timeout
					var tgt: Vector3 = dv.global_position - dv.global_basis.z * (dv.wall_z + 0.5)
					for i in 160:
						if inside.is_empty():
							break
						var step := (tgt - w.global_position)
						step.y = 0.0
						w.velocity = step.normalized() * 1.3
						w.global_position += step.normalized() * minf(step.length(), 0.05)
						await tree.physics_frame
					print("DOORVIEWWALK out: %s, at %.2f m out, opening %.2f m, wall %.2f m out" % [str(inside.is_empty()), (w.global_position - dv.global_position).dot(-dv.global_basis.z) if is_instance_valid(dv) else -1.0, dv.opening if is_instance_valid(dv) else -1.0, dv.wall_z if is_instance_valid(dv) else -1.0])
					if inside.is_empty():
						break
			leave(w)
			await tree.create_timer(1.0).timeout
			break
		if not found:
			print("ROOMTEST no %s near" % kind)
	tree.quit()
