extends Node3D
## Food businesses in the city and eating what he buys (the food shopping brief). The data is story/shops.json (every
## menu, price, day's stock and opening hour; goods.gd reads it); the wallet is the one he has (fines.sim.money), the
## bag the one he has (goods.gd, the save file's "goods"); the counter screen is store.gd; the eating is eater.gd's.
##
##   stalls   the street's own stalls and carts (city_streamer.gd's stall props, where the map has them: bazaars,
##            main roads, bus stops, junctions; their sellers are city_activity.gd's) are businesses: a wooden stall a
##            tea stall (the ones with a bench) or a bajji stall, a push cart a juice cart or a fast-food cart, a snack
##            cart a snack cart. Walk up to the front: "E: buy at <its board>"; the seller turns to him, greets him,
##            the menu opens; paid, the seller hands it over (crowd/Give) and it's in his bag. Out of hours: "closed,
##            opens at …"; the seller's gone home (city_activity.gd asks spot_open). Sold out: the card says so.
##   shops    in a building (city_doors.gd: a kirana, a bakery, a sweet shop, a juice shop, a fast-food outlet, a tea
##            shop, a restaurant): the same at the counter, by the shopkeeper (room_counter).
##   tables   a stall that has seats ("seats" in shops.json) has a steel table and two plastic chairs beside it, set
##            down on clear footpath (never on the road, a building, the bench or the stall: checked) while he's near.
##            Inside, the room's own tables (its Crowd_sit chairs with a table in front, a free one).
##   eating   from the bag (B, Enter on food or a drink): he goes to the nearest free seat within a few metres and
##            sits (player.gd sit_down_at), what he chose is set on the table in front of him (food_kit.gd: a puff on
##            its paper, tea in its glass, a packet, a bottle) and he eats it as anyone does (eater.gd: each its own
##            way, the packet opened, the cap off, the portion going down); E stops (an unfinished packet or bottle
##            goes back in the bag), then he stands up. What he ate feeds him (life.gd energy), by how much he ate.
## Saved: the bag and the wallet (as before), each shop's stock today (save_data["shops"]).

const Goods := preload("res://scripts/city/goods.gd")
const Kit := preload("res://scripts/story/food_kit.gd")
const Eater := preload("res://scripts/story/eater.gd")
const Food := preload("res://scripts/story/food.gd")
const FOOT_LAYER := 4
const NEAR_BUY := 2.4                  # m from where a buyer stands at a stall
const SEAT_REACH := 6.0                # m: a seat this near is where he goes to eat
const TABLE_TOP := 0.76
const CHAIR_BACK := 0.47               # m: a chair's middle from the table's middle

var city
var _label: Label
var _e_down := false
var _scan_t := 0.0
var stalls: Array = []                 # the stall businesses near him: {id, kind, pos, yaw, prop}
var tables := {}                       # stall id → its table set (Node3D), seats in its meta "seats"
var _at := {}                          # the business he's at (stall or room counter)
var _selling := {}                     # the business whose counter is open: {id, kind, seller, room}
var eating := false
var _meal := {}                        # the meal: {eater, servings, items, energy, seat}
var _pause := 0.0
var quiet := false                     # (testing: no prompts)


func L(en: String, ta: String) -> String:
	return ta if lang() == "ta" else en


func lang() -> String:
	return city.story.lang if city and city.story else "en"


func hour() -> float:
	return (float(city.fines.sim.minute) if city and city.fines else 600.0) / 60.0


func day() -> int:
	return int(city.fines.sim.day) if city and city.fines else 0


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 22
	add_child(layer)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 18)
	_label.add_theme_color_override("font_color", Color(1, 1, 1))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_label.add_theme_constant_override("outline_size", 6)
	_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_label.position = Vector2(-300, -180)
	_label.size = Vector2(600, 30)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layer.add_child(_label)
	if city and city.store:
		city.store.finished.connect(_sold)
	if "--foodtest" in " ".join(OS.get_cmdline_user_args()):
		run_test.call_deferred()


# ---- which stall is which ----

## A stall's business, from its prop and its place (the same every visit): a wooden stall with a bench (city_activity.gd
## puts one down at half of them) a tea stall, the others bajji stalls; push carts juice or fast food; snack carts.
static func kind_of_spot(id: String, prop: String) -> String:
	if prop == "bhel":
		return "snack_cart"
	if prop == "cart":
		return "juice_shop" if absi(hash(id + "cart")) % 2 == 0 else "fastfood_cart"
	var tea := absi(hash(id + "tea")) % 2 == 0 or "--teatest" in OS.get_cmdline_user_args()
	return "tea_stall" if tea else "bajji_stall"


## Is a stall open at this hour? (city_activity.gd: its seller is there only then.)
func spot_open(id: String, prop: String, h: float) -> bool:
	return Goods.open_at(kind_of_spot(id, prop), h)


func _scan(at: Vector3) -> void:
	stalls.clear()
	var s = city.streamer
	for k in s.loaded:
		var node: Node3D = s.loaded[k]
		var c := Vector2((k.x + 0.5) * s.tile, (k.y + 0.5) * s.tile)
		if c.distance_to(Vector2(at.x, at.z)) > 90.0 + s.tile:
			continue
		for sp in node.get_meta("spots", []):
			if str(sp[0]) != "stall":
				continue
			var pos: Vector3 = sp[1]
			if pos.distance_to(at) > 90.0:
				continue
			var id := "stall%d,%d" % [roundi(pos.x), roundi(pos.z)]
			var prop := str(sp[3]) if sp.size() > 3 else "stall0"
			stalls.append({"id": id, "kind": kind_of_spot(id, prop), "pos": pos, "yaw": float(sp[2]), "prop": prop})
	# their tables: set down near him, taken up far away
	var want := {}
	for b in stalls:
		if (b["pos"] as Vector3).distance_to(at) < 60.0 and Goods.business(b["kind"]).get("seats", false):
			want[b["id"]] = b
	for id in tables.keys():
		if not want.has(id) and (tables[id] as Node3D).global_position.distance_to(at) > 80.0:
			tables[id].queue_free()
			tables.erase(id)
	for id in want:
		if not tables.has(id):
			var t := _place_table(want[id])
			if t:
				tables[id] = t


# ---- tables and chairs ----

## The ground at (x, z) near y: [height, surface] (city_streamer.gd tags every shape: asphalt is road), or [] if none.
func _ground(x: float, y: float, z: float) -> Array:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, y + 1.2, z), Vector3(x, y - 1.5, z))
	q.collision_mask = 1
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return []
	var o = hit["collider"]
	var surf := "ground"
	if o is CollisionObject3D:
		var owner_id: int = (o as CollisionObject3D).shape_find_owner(int(hit["shape"]))
		var cs = (o as CollisionObject3D).shape_owner_get_owner(owner_id)
		if cs is Node and (cs as Node).has_meta("surface"):
			surf = str((cs as Node).get_meta("surface"))
	if o is VehicleBody3D or o is RigidBody3D:
		return []
	return [float(hit["position"].y), surf]


## Is this footprint free to set a table down: footpath or open ground (not the road), level, nothing standing there
## (a pole, a tree, a parked bike, a wall, the stall, its bench)?
func _clear_spot(c: Vector3, side: Vector3, bench: Node3D) -> float:
	var g := _ground(c.x, c.y, c.z)
	if g.is_empty() or str(g[1]) == "asphalt" or absf(float(g[0]) - c.y) > 0.4:
		_why = "ground %s" % (str(g) if not g.is_empty() else "none")
		return NAN
	var y0 := float(g[0])
	for o in [Vector3.ZERO, side * CHAIR_BACK, -side * CHAIR_BACK, side * 0.85, -side * 0.85]:
		var p: Vector3 = c + o
		var gg := _ground(p.x, y0, p.z)
		if gg.is_empty() or str(gg[1]) == "asphalt" or absf(float(gg[0]) - y0) > 0.12:
			_why = "uneven or road under a chair %s" % (str(gg) if not gg.is_empty() else "none")
			return NAN
		if city.streamer.solid_at(Vector3(p.x, y0, p.z)):
			_why = "something standing there"
			return NAN
		if bench and Vector2(p.x - bench.global_position.x, p.z - bench.global_position.z).length() < 1.4:
			_why = "the bench"
			return NAN
	# nothing solid at table height (a wall, a building's corner, the stall's own counter)
	var space := get_world_3d().direct_space_state
	var box := BoxShape3D.new()
	box.size = Vector3(1.9, 0.9, 0.9)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.collision_mask = 1 | FOOT_LAYER
	q.transform = Transform3D(Basis(side, Vector3.UP, side.cross(Vector3.UP)), Vector3(c.x, y0 + 0.6, c.z))
	for r in space.intersect_shape(q, 4):
		var o = r["collider"]
		if o is StaticBody3D or o is CSGShape3D:
			_why = "solid at table height: %s" % str(o.name)
			return NAN
	return y0


var _why := ""


## A steel table and two plastic chairs beside a stall (its "seats"), where the ground is clear; null if nowhere is.
func _place_table(b: Dictionary) -> Node3D:
	var f := Vector3(sin(float(b["yaw"])), 0, cos(float(b["yaw"])))   # (the stall's front, toward the street)
	var side := Vector3(f.z, 0, -f.x)
	var pos: Vector3 = b["pos"]
	var act = city.get_node_or_null("Activity")
	var bench: Node3D = act.bench_at(b["id"]) if act else null
	# beside the stall on the side away from its bench, a step back from the kerb; then the other side, then behind
	for off in [-side * 2.5 - f * 0.3, -side * 2.5 + f * 0.7, side * 2.6 - f * 0.3, -side * 3.6 - f * 0.4, side * 3.6 - f * 0.4,
			-f * 2.2 - side * 1.6, -f * 2.2 + side * 1.6]:
		var c: Vector3 = pos + off
		var y0 := _clear_spot(c, side, bench)
		if is_nan(y0):
			if _fails >= 0 and "--foodtest" in " ".join(OS.get_cmdline_user_args()):
				print("FOODTABLE %s no table at %s: %s" % [b["id"], str(c.snapped(Vector3.ONE * 0.1)), _why])
			continue
		var t := _table_set(Vector3(c.x, y0, c.z), side, str(b["id"]))
		return t
	return null


func _box_mesh(parent: Node3D, size: Vector3, at: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)


static var _mats := {}


static func _mat(key: String, col: Color, rough := 0.5, metal := 0.0) -> StandardMaterial3D:
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = rough
		m.metallic = metal
		_mats[key] = m
	return _mats[key]


## The set: the table's middle at c (on the ground), its two chairs along `axis`, facing it. Solid (to him and to the
## people walking: the street's furniture layer). Its seats: [{pos (the floor under the hips), fwd (to the table),
## table_y, taken}].
func _table_set(c: Vector3, axis: Vector3, id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "EatTable_" + id
	add_child(root)
	root.global_transform = Transform3D(Basis(axis, Vector3.UP, axis.cross(Vector3.UP)), c)
	var steel := _mat("table_steel", Color(0.78, 0.79, 0.8), 0.3, 0.7)
	_box_mesh(root, Vector3(0.66, 0.025, 0.66), Vector3(0, TABLE_TOP - 0.0125, 0), steel)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			_box_mesh(root, Vector3(0.03, TABLE_TOP - 0.025, 0.03), Vector3(sx * 0.29, (TABLE_TOP - 0.025) * 0.5, sz * 0.29), steel)
	var body := StaticBody3D.new()
	body.collision_layer = FOOT_LAYER | 1
	body.collision_mask = 0
	root.add_child(body)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.66, TABLE_TOP, 0.66)
	cs.shape = bs
	cs.position = Vector3(0, TABLE_TOP * 0.5, 0)
	body.add_child(cs)
	var seats: Array = []
	var cols := [Color(0.72, 0.1, 0.08), Color(0.12, 0.35, 0.7)]
	for i in 2:
		var sgn := -1.0 if i == 0 else 1.0
		var ch := Node3D.new()
		root.add_child(ch)
		ch.position = Vector3(sgn * CHAIR_BACK, 0, 0)
		ch.rotation.y = PI / 2 if sgn < 0 else -PI / 2       # (its front, +Z, to the table)
		var pm := _mat("chair_%d" % i, cols[(absi(hash(id)) + i) % 2], 0.45)
		_box_mesh(ch, Vector3(0.42, 0.03, 0.4), Vector3(0, 0.43, 0.0), pm)
		_box_mesh(ch, Vector3(0.42, 0.42, 0.03), Vector3(0, 0.66, -0.2), pm)
		for lx in [-1, 1]:
			for lz in [-1, 1]:
				_box_mesh(ch, Vector3(0.03, 0.43, 0.03), Vector3(lx * 0.18, 0.215, lz * 0.17), pm)
		var ccs := CollisionShape3D.new()
		var cb := BoxShape3D.new()
		cb.size = Vector3(0.42, 0.44, 0.4)
		ccs.shape = cb
		ccs.position = ch.position + Vector3(0, 0.22, 0)
		body.add_child(ccs)
		var to_t := (root.global_position - ch.global_position)
		seats.append({"pos": ch.global_position, "fwd": Vector3(to_t.x, 0, to_t.z).normalized(), "table_y": c.y + TABLE_TOP,
			"taken": false, "shape": ccs})
	root.set_meta("seats", seats)
	return root


## The free seats near p (outside: the tables'; inside a room: its chairs with a table in front).
func seats_near(p: Vector3, reach := SEAT_REACH) -> Array:
	var out: Array = []
	for id in tables:
		for st in (tables[id] as Node3D).get_meta("seats", []):
			if not st["taken"] and (st["pos"] as Vector3).distance_to(p) < reach:
				out.append(st)
	var doors = city.get("doors")
	if doors and not doors.inside.is_empty() and doors.get("_room") != null:
		out.append_array(_room_seats(doors._room, p, reach))
	out.sort_custom(func(a, b): return (a["pos"] as Vector3).distance_to(p) < (b["pos"] as Vector3).distance_to(p))
	return out


## A room's chairs (Crowd_sit_n) that nobody's in and that have a table in front of them (a ray down onto it).
var _dbg_seats := false


func _room_seats(room: Node3D, p: Vector3, reach: float) -> Array:
	var out: Array = []
	var people: Array = room.find_children("*", "Node3D", true, false).filter(func(n): return n.has_meta("crowd_pose"))
	var space := get_world_3d().direct_space_state
	for m in room.find_children("Crowd_sit_*", "", true, false):
		var mk := m as Node3D
		if mk.global_position.distance_to(p) > reach:
			continue
		var busy := false
		for pp in people:
			if (pp as Node3D).global_position.distance_to(mk.global_position) < 0.4:
				busy = true
		if busy:
			if _dbg_seats:
				print("FOODSEAT %s: taken" % mk.name)
			continue
		var f := -mk.global_basis.z
		f = Vector3(f.x, 0, f.z).normalized()
		var hit := {}
		for dd in [0.42, 0.55, 0.32, 0.68]:               # (a table's near edge isn't always the same reach away)
			var over: Vector3 = mk.global_position + f * float(dd)
			var q := PhysicsRayQueryParameters3D.create(over + Vector3.UP * 1.3, over + Vector3.UP * 0.3)
			hit = space.intersect_ray(q)
			if not hit.is_empty() and float(hit["position"].y) - mk.global_position.y > 0.6:
				break
		if hit.is_empty() or float(hit["position"].y) - mk.global_position.y < 0.6:
			# (a bench along the wall with no table: a tea shop's way; a small steel table set before it, if the floor
			#  there is clear: the room's own, kept for the visit)
			var tt := _bench_table(room, mk, f)
			if tt.is_empty():
				if _dbg_seats:
					print("FOODSEAT %s: no table in front and no room for one" % mk.name)
				continue
			out.append({"pos": mk.global_position, "fwd": f, "table_y": float(tt["y"]), "taken": false})
			continue
		var ty := float(hit["position"].y) - mk.global_position.y
		if ty < 0.6 or ty > 0.95:
			if _dbg_seats:
				print("FOODSEAT %s: what's in front is %.2f m up (not a table)" % [mk.name, ty])
			continue
		out.append({"pos": mk.global_position, "fwd": f, "table_y": float(hit["position"].y), "taken": false})
	return out


## A small table before a bench seat in a room (made once per seat, a child of the room: gone with it). {} if the
## floor before the seat isn't clear (a wall, a counter, another bench).
func _bench_table(room: Node3D, mk: Node3D, f: Vector3) -> Dictionary:
	var nm := "EatTable_" + String(mk.name)
	var have := room.find_child(nm, false, false) as Node3D
	if have:
		return {"y": float(have.get_meta("top"))}
	var c := mk.global_position + f * 0.5
	var space := get_world_3d().direct_space_state
	var box := BoxShape3D.new()
	box.size = Vector3(0.5, 0.6, 0.45)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.transform = Transform3D(Basis.looking_at(f, Vector3.UP), c + Vector3.UP * 0.45)
	if not space.intersect_shape(q, 1).is_empty():
		return {}
	var t := Node3D.new()
	t.name = nm
	room.add_child(t)
	t.global_transform = Transform3D(Basis.looking_at(f, Vector3.UP), c)
	var top := 0.72
	var steel := _mat("table_steel", Color(0.78, 0.79, 0.8), 0.3, 0.7)
	_box_mesh(t, Vector3(0.55, 0.025, 0.42), Vector3(0, top - 0.0125, 0), steel)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			_box_mesh(t, Vector3(0.03, top - 0.025, 0.03), Vector3(sx * 0.24, (top - 0.025) * 0.5, sz * 0.18), steel)
	var body := StaticBody3D.new()
	t.add_child(body)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.55, top, 0.42)
	cs.shape = bs
	cs.position = Vector3(0, top * 0.5, 0)
	body.add_child(cs)
	t.set_meta("top", c.y + top)
	return {"y": c.y + top}


# ---- buying ----

func _process(dt: float) -> void:
	if city == null or city.streamer == null:
		return
	if eating:
		_eat_step(dt)
		return
	var w: Node3D = city.walker
	var me: Node3D = w if w else city.car
	if me == null:
		return
	_scan_t -= dt
	if _scan_t <= 0.0 and not city.indoors:
		_scan_t = 1.0
		_scan(me.global_position)
	var e := Input.is_key_pressed(KEY_E)
	var pressed := e and not _e_down
	_e_down = e
	_label.text = ""
	if w == null or city.indoors or quiet or (city.store and city.store.visible) or (city.bag and city.bag.visible):
		return
	if city.story and (city.story.room != null or (city.story.box and city.story.box.visible)):
		return
	_at = {}
	var bd := NEAR_BUY
	for b in stalls:
		var f := Vector3(sin(float(b["yaw"])), 0, cos(float(b["yaw"])))
		var front: Vector3 = (b["pos"] as Vector3) + f * 1.0
		var d := Vector2(front.x - w.global_position.x, front.z - w.global_position.z).length()
		if d < bd:
			bd = d
			_at = b
	if _at.is_empty():
		return
	var kind := str(_at["kind"])
	var nm := Goods.board(kind, str(_at["id"]), lang())
	if not Goods.open_at(kind, hour()):
		_label.text = L("%s · closed · opens at %s", "%s · மூடியிருக்கு · %s-க்கு திறக்கும்") % [nm, Goods.clock(float(Goods.business(kind)["hours"][0]))]
		return
	_label.text = L("E: buy at %s", "E: %s-ல வாங்குங்க") % nm
	if pressed:
		open_counter(_at, null)


## The counter of a business: the seller (a stall's, a shop's shopkeeper) turns to him and greets him, the menu opens
## with what's on today (stock left, what's served at this hour). b: {id, kind}; seller: the person behind it, or null
## (a stall's: found from city_activity.gd).
func open_counter(b: Dictionary, seller: Node3D) -> bool:
	var kind := str(b["kind"])
	var biz := Goods.business(kind)
	if biz.is_empty():
		return false
	var h := hour()
	var nm := Goods.board(kind, str(b["id"]), lang())
	if not Goods.open_at(kind, h):
		city.hud.warn(L("%s is closed. Open %s.", "%s மூடியிருக்கு. %s.") % [nm, Goods.hours_text(kind)], 3.5)
		print("SHOP closed %s (%s) at %.2f h" % [nm, kind, h])
		return false
	if seller == null:
		var act = city.get_node_or_null("Activity")
		seller = act.seller(str(b["id"])) if act else null
	var w: Node3D = city.walker
	if seller and w:                                     # the seller turns to him, a word
		var to := w.global_position - seller.global_position
		seller.global_rotation = Vector3(0, atan2(to.x, to.z), 0)
		_play(seller, "Talk")
	var sd: Dictionary = city.fines._save_data
	var menu: Array = []
	for c in Goods.menu_of(kind):
		var items: Array = []
		for it in c["items"]:
			var id := str(it[0])
			var left := Goods.left_in(sd, str(b["id"]), kind, id, day())
			var note := ""
			if not Goods.served_at(kind, id, h):
				var sv: Array = biz["serve"][id]
				note = L("Served %s – %s", "%s – %s மட்டும்") % [Goods.clock(float(sv[0])), Goods.clock(float(sv[1]))]
			items.append({"id": id, "price": int(it[1]), "left": left, "note": note})
		menu.append({"cat": str(c["cat"]), "items": items})
	var greet := Goods.line(kind, "greet", lang(), day() * 7 + int(h))
	city.hud.say(L("Shopkeeper", "கடைக்காரர்"), greet, 3.0)
	_selling = {"id": str(b["id"]), "kind": kind, "seller": seller, "name": nm}
	if w:
		w.set_physics_process(false)
		(w as CharacterBody3D).velocity = Vector3.ZERO
	city.store.lang = lang()
	city.store.open_shop({"title": nm, "sub": "%s · %s" % [str(biz.get(lang(), biz.get("en", ""))), Goods.hours_text(kind)],
		"greet": greet, "menu": menu, "wallet": int(city.fines.sim.money)})
	print("SHOP open %s (%s) at %.2f h, wallet %d" % [nm, kind, h, int(city.fines.sim.money)])
	return true


## Bought (city_test.gd _bought has taken the money and put it in the bag): the shop's stock goes down, the seller
## hands it over, a word of thanks; where there are seats, a word on where to sit.
func _sold(items: Dictionary) -> void:
	if _selling.is_empty():
		return
	var s := _selling
	_selling = {}
	var w: Node3D = city.walker
	if w:
		w.set_physics_process(true)
	if items.is_empty():
		return
	for id in items:
		Goods.sell(city.fines._save_data, str(s["id"]), str(s["kind"]), str(id), int(items[id]), day())
	city.fines.save()
	var seller: Node3D = s.get("seller")
	if seller and is_instance_valid(seller):
		_play(seller, "crowd/Give")                       # (handing it over the counter)
		get_tree().create_timer(2.2).timeout.connect(func(): if is_instance_valid(seller): _play(seller, "Idle"))
	if w and w.has_method("reach") and seller and is_instance_valid(seller):
		w.reach(seller.global_position + Vector3.UP * 1.05 + (w.global_position - seller.global_position).normalized() * 0.35, "take", 0.4)
	var thanks := Goods.line(str(s["kind"]), "thanks", lang(), day())
	if thanks != "":
		city.hud.say(L("Shopkeeper", "கடைக்காரர்"), thanks, 3.0)
	print("SHOP sold at %s: %s; stock now %s" % [str(s["name"]), str(items), str(Goods.stock(city.fines._save_data, str(s["id"]), str(s["kind"]), day()))])


func _play(person: Node3D, clip: String) -> void:
	var aps := person.find_children("*", "AnimationPlayer", true, false)
	if aps.is_empty():
		return
	var ap := aps[0] as AnimationPlayer
	if not ap.has_animation(clip):
		load("res://scripts/city/crowd_clips.gd").add(person, str(person.get_meta("sex", "m")))
	if ap.has_animation(clip):
		ap.play(clip, 0.3)


## Inside a shop (city_doors.gd): by its shopkeeper, is this room a food business? Then its counter is ours.
func is_food_room(room: String) -> bool:
	return Goods.business(room).get("room", false)


func room_label(room: String, key: String) -> String:
	var nm := Goods.board(room, key, lang())
	if not Goods.open_at(room, hour()):
		return L("%s · closed · open %s", "%s · மூடியிருக்கு · %s") % [nm, Goods.hours_text(room)]
	return L("E: the counter: %s", "E: கவுண்டர்: %s") % nm


# ---- eating ----

## Eat or drink what's in the bag (ids, one each): at the nearest free seat with a table. "" when he sat down to it, else
## why not (no seat near).
func eat(ids: Array) -> String:
	if eating:
		return L("(Already eating.)", "(சாப்பிட்டுட்டு இருக்கார்.)")
	var w: Node3D = city.walker
	if w == null:
		return L("Get off the vehicle first.", "முதல்ல வண்டியிலிருந்து இறங்குங்க.")
	var seats := seats_near(w.global_position)
	if seats.is_empty():
		var doors = city.get("doors")
		if doors and not doors.inside.is_empty() and is_food_room(str(doors.inside["room"])):
			return L("Every table's taken. Wait, or eat outside.", "எல்லா டேபிளும் நிறைஞ்சிருக்கு. கொஞ்சம் காத்திருங்க.")
		return L("Find a seat to eat: a stall's table, a bakery's, a tea shop's.", "உட்கார ஒரு இடம் வேணும்: கடை டேபிள், பேக்கரி, டீக்கடை.")
	_sit_and_eat(seats[0], ids)
	return ""


func _sit_and_eat(seat: Dictionary, ids: Array) -> void:
	eating = true
	seat["taken"] = true
	var w = city.walker
	if city.bag:
		city.bag.visible = false
	w.set_physics_process(false)
	(w as CharacterBody3D).velocity = Vector3.ZERO
	var f: Vector3 = seat["fwd"]
	var my := atan2(f.x, f.z)
	_meal = {"seat": seat, "items": ids, "servings": [], "eater": null, "stop": false, "t": 0.0}
	await w.sit_down_at(seat["pos"], my - PI, "Sit")
	if not is_instance_valid(w):
		eating = false
		return
	var fwd: Vector3 = f
	var right := fwd.cross(Vector3.UP).normalized()
	var base: Vector3 = seat["pos"]
	var ty := float(seat["table_y"])
	# what he chose, on the table: the first food where his hand goes, a second food to its left, a drink to its right
	var foods: Array = []
	var drinks: Array = []
	for id in ids:
		var it := Goods.item(str(id))
		var dish := str(it.get("dish", ""))
		if dish == "":
			continue
		(drinks if str(it.get("kind", "")) == "drink" else foods).append([str(id), dish])
	var order: Array = foods.slice(0, 2) + drinks.slice(0, 1)
	var spots := {"food0": fwd * 0.42 + right * 0.1, "food1": fwd * 0.44 - right * 0.24, "drink": fwd * 0.36 + right * 0.31}
	var energy := 0.0
	var stress := 0.0
	var used: Array = []
	var fi := 0
	for o in order:
		var it2 := Goods.item(str(o[0]))
		if not Goods.take(city.fines._save_data, str(o[0])):
			continue
		used.append(str(o[0]))
		energy += float(it2.get("energy", 0.0))
		stress += float(it2.get("stress", 0.0))
		var sv := Kit.build(str(o[1]))
		add_child(sv)
		var at: Vector3 = spots["drink"] if str(it2.get("kind", "")) == "drink" else spots["food%d" % fi]
		if str(it2.get("kind", "")) != "drink":
			fi += 1
		sv.global_transform = Transform3D(Basis(right, Vector3.UP, -fwd), Vector3(base.x + at.x, ty + 0.002, base.z + at.z))
		(_meal["servings"] as Array).append(sv)
	city.fines.save()
	_meal["used"] = used
	_meal["energy"] = energy
	_meal["stress"] = stress
	if (_meal["servings"] as Array).is_empty():
		await _stand()
		return
	var ea = Eater.new()
	add_child(ea)
	ea.setup(w.model, fwd, _meal["servings"])
	_meal["eater"] = ea
	_pause = 0.6
	city.hud.warn(L("Eating · E: stop and get up", "சாப்பிடுறார் · E: நிறுத்து"), 4.0)
	print("EATOUT sat at %s and has %s on the table" % [str(Vector3(base.x, ty, base.z).snapped(Vector3.ONE * 0.1)), str(used)])


func _eat_step(dt: float) -> void:
	var e := Input.is_key_pressed(KEY_E)
	var pressed := e and not _e_down
	_e_down = e
	var ea = _meal.get("eater")
	if ea == null or not is_instance_valid(ea):
		return
	_meal["t"] = float(_meal["t"]) + dt
	if pressed and not _meal["stop"]:
		_meal["stop"] = true
	if ea.busy():
		return
	if _meal["stop"]:
		_finish()
		return
	_pause -= dt
	if _pause > 0.0:
		return
	_pause = randf_range(0.5, 1.4)
	if not ea.bite(-1):
		_finish()


## Done (all of it, or stopped): what he ate feeds him; an unfinished packet or bottle (over half left) back in the bag;
## the table cleared; up from the seat.
func _finish() -> void:
	if not _meal.has("eater") or _meal.get("done", false):
		return
	_meal["done"] = true
	var ea = _meal["eater"]
	var share: float = float(ea.eaten) / maxf(float(ea.total), 1.0)
	var back: Array = []
	for sv in _meal["servings"]:
		var dish := str((sv as Node3D).get_meta("dish", ""))
		var left := 0
		var all := 0
		for p in (sv as Node3D).get_meta("parts", []):
			left += int(p["left"])
			all += int(p["bites"])
		if (dish in Kit.PACKETS or dish in ["water_bottle", "soft_drink", "goli_soda"]) and all > 0 and float(left) / float(all) > 0.5:
			for id in _meal["used"]:
				if str(Goods.item(str(id)).get("dish", "")) == dish and not str(id) in back:
					back.append(str(id))
					break
	for id in back:
		Goods.add(city.fines._save_data, id, 1)
	var life = city.life
	if life:
		life.energy = clampf(life.energy + float(_meal["energy"]) * share, 0.0, 100.0)
		life.add_stress(float(_meal["stress"]) * share)
		life.save()
	city.fines.save()
	ea.release()
	print("EATOUT done: ate %d of %d bites (%.0f %%), energy +%.0f%s" % [int(ea.eaten), int(ea.total), share * 100.0,
		float(_meal["energy"]) * share, ", back in the bag: %s" % str(back) if not back.is_empty() else ""])
	if not back.is_empty():
		city.hud.warn(L("The rest back in the bag.", "மீதி பையில."), 3.0)
	await get_tree().create_timer(0.4).timeout
	await _stand()


func _stand() -> void:
	var w = city.walker
	if w and is_instance_valid(w):
		await w.stand_up_from_seat()
		w.set_physics_process(true)
		(w as CharacterBody3D).velocity = Vector3.ZERO
	for sv in _meal.get("servings", []):
		if is_instance_valid(sv):
			(sv as Node3D).queue_free()
	var ea = _meal.get("eater")
	if ea and is_instance_valid(ea):
		ea.queue_free()
	if _meal.has("seat"):
		_meal["seat"]["taken"] = false
	_meal = {}
	eating = false


# ---- (testing) --foodtest ----
## --foodtest[=x,z]: the whole thing at the nearest stall with a table (or near x,z): Karthik on foot at its front at
## 5 PM; one snack bought; three things at once; too little money; a sold-out thing; the stall closed at 3 AM; the tea
## and a bun eaten at its table; a water bottle drunk and put back half full; a bakery's puff and tea; the bag, the
## wallet and the shops' stock saved to a test file and read back (never the player's own save). Pictures in
## --shots=DIR (default user://foodtest). One FOODTEST line per check, PASS or FAIL.
var _shots := ""
var _fails := 0


func _ok(what: String, ok: bool, detail := "") -> void:
	if not ok:
		_fails += 1
	print("FOODTEST %s %s%s" % ["PASS" if ok else "FAIL", what, (": " + detail) if detail != "" else ""])


func _shot(name: String) -> void:
	for i in 4:
		await RenderingServer.frame_post_draw
	if _shots != "":
		get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [_shots, name], 0.88)


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _buy(want: Dictionary) -> Dictionary:           # (at the open counter: these, Pay, confirm) → what the bag gained
	var st = city.store
	for id in want:
		for i in int(want[id]):
			st.change_id(str(id), 1)
	st.pay()
	if st.state != "confirm":
		st.leave()
		return {}
	st.confirm()
	return want


func run_test() -> void:
	var args := OS.get_cmdline_user_args()
	_shots = "user://foodtest"
	for a in args:
		if a.begins_with("--shots="):
			_shots = a.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_shots) if _shots.begins_with("user://") else _shots)
	if _shots.begins_with("user://"):
		_shots = ProjectSettings.globalize_path(_shots)
	var sim = city.fines.sim
	sim.minute = 17.0 * 60.0
	sim.money = 500
	city.fines._save_data["goods"] = {}
	city.fines._save_data["shops"] = {}
	await _wait(8.0)
	# the nearest stall with seats, near the start (or --foodtest=x,z)
	var at: Vector3 = city.car.global_position
	for a in args:
		if a.begins_with("--foodtest="):
			var v := a.get_slice("=", 1).split(",")
			var hh: float = city.streamer.height_at(float(v[0]), float(v[1]))
			city.car.global_position = Vector3(float(v[0]), (hh if not is_nan(hh) else at.y) + 1.5, float(v[1]))
			city.car.linear_velocity = Vector3.ZERO
			await _wait(15.0)
			at = city.car.global_position
	_scan(at)
	var cands: Array = stalls.filter(func(b): return Goods.business(b["kind"]).get("seats", false))
	cands.sort_custom(func(a, b): return (a["pos"] as Vector3).distance_to(at) < (b["pos"] as Vector3).distance_to(at))
	var b: Dictionary = {}
	for c in cands.slice(0, 12):                       # (one whose table finds clear ground)
		city.car.global_position = (c["pos"] as Vector3) + Vector3(sin(float(c["yaw"])), 0, cos(float(c["yaw"]))) * 6.0 + Vector3.UP * 1.0
		city.car.linear_velocity = Vector3.ZERO
		await _wait(3.0)
		_scan(c["pos"])
		if tables.has(c["id"]):
			b = c
			break
	_ok("a stall with a table near", not b.is_empty(), "%d stalls within 90 m, %d with seats" % [stalls.size(), cands.size()])
	if b.is_empty():
		get_tree().quit()
		return
	print("FOODTEST stall %s: %s '%s' (%s) at %s" % [b["id"], b["kind"], Goods.board(b["kind"], b["id"], "en"), b["prop"], str((b["pos"] as Vector3).snapped(Vector3.ONE * 0.1))])
	city.toggle_on_foot()
	await _wait(1.5)
	var w: Node3D = city.walker
	var f := Vector3(sin(float(b["yaw"])), 0, cos(float(b["yaw"])))
	var front: Vector3 = (b["pos"] as Vector3) + f * 1.0
	var gy: float = city.streamer.ground_near(front.x, (b["pos"] as Vector3).y, front.z)
	w.global_position = Vector3(front.x, (gy if not is_nan(gy) else (b["pos"] as Vector3).y) + 0.1, front.z)
	w.rotation.y = atan2(f.x, f.z)
	await _wait(5.0)                                  # (the seller comes: city_activity.gd)
	var cam := Camera3D.new()
	add_child(cam)
	cam.global_position = front + f * 3.2 + Vector3(f.z, 0, -f.x) * 2.0 + Vector3.UP * 1.9
	cam.look_at((b["pos"] as Vector3) + Vector3.UP * 1.0)
	cam.make_current()
	await _shot("1_stall")
	var act = city.get_node_or_null("Activity")
	_ok("the stall has its seller", act != null and act.seller(b["id"]) != null)
	# 1. one snack
	var kind := str(b["kind"])
	var snacks: Array = []
	var drinks: Array = []
	for c in Goods.menu_of(kind):
		for it in c["items"]:
			var k2 := str(Goods.item(str(it[0])).get("kind", ""))
			(drinks if k2 == "drink" else snacks).append(str(it[0]))
	var snack: String = snacks[0] if not snacks.is_empty() else drinks[0]
	var m0 := int(sim.money)
	_ok("counter opens", open_counter(b, null))
	await _wait(1.5)
	await _shot("2_menu")
	_buy({snack: 1})
	await _wait(0.5)
	var price := Goods.price_in(kind, snack)
	_ok("buy one %s" % snack, int(sim.money) == m0 - price and int(Goods.bag(city.fines._save_data).get(snack, 0)) == 1, "wallet %d → %d, bag %s" % [m0, int(sim.money), str(Goods.bag(city.fines._save_data))])
	# 2. several at once
	var drink: String = "tea" if "tea" in drinks else (drinks[0] if not drinks.is_empty() else snack)
	var other: String = snacks[1] if snacks.size() > 1 else snack
	var want := {drink: 2, other: 1}
	m0 = int(sim.money)
	open_counter(b, null)
	await _wait(0.6)
	for id in want:
		for i in int(want[id]):
			city.store.change_id(id, 1)
	await _shot("3_basket")
	city.store.pay()
	await _shot("3b_confirm")
	city.store.confirm()
	await _wait(0.5)
	var cost := Goods.price_in(kind, drink) * 2 + Goods.price_in(kind, other)
	_ok("buy several (2 %s, 1 %s)" % [drink, other], int(sim.money) == m0 - cost, "paid %d, expected %d; bag %s" % [m0 - int(sim.money), cost, str(Goods.bag(city.fines._save_data))])
	# 3. not enough money
	var keep := int(sim.money)
	sim.money = 3
	var before: Dictionary = Goods.bag(city.fines._save_data).duplicate()
	open_counter(b, null)
	await _wait(0.6)
	city.store.change_id(snack, 1)
	city.store.pay()
	await _shot("4_not_enough")
	var refused: bool = city.store.state == "menu" and city.store.visible and str(city.store.msg).contains("short")
	city.store.leave()
	_ok("not enough money: refused, nothing taken", refused and int(sim.money) == 3 and Goods.bag(city.fines._save_data) == before, "message: %s" % city.store.msg)
	sim.money = keep
	# 4. sold out
	var stocked := ""
	for c in Goods.menu_of(kind):
		for it in c["items"]:
			if int(it[2]) > 0 and stocked == "":
				stocked = str(it[0])
	if stocked != "":
		Goods.stock(city.fines._save_data, b["id"], kind, day())[stocked] = 0
		open_counter(b, null)
		await _wait(0.6)
		city.store.change_id(stocked, 1)
		await _shot("5_sold_out")
		_ok("sold out: %s can't be added" % stocked, not city.store.counts.has(stocked), "message: %s" % city.store.msg)
		city.store.leave()
		city.fines._save_data["shops"].erase(b["id"])        # (restocked, for the rest of the test)
	# 5. closed
	sim.minute = 3.0 * 60.0
	_ok("closed at 3 AM", not open_counter(b, null) and not city.store.visible)
	await _wait(1.2)
	_e_down = false
	_process(0.016)
	await _shot("6_closed")
	print("FOODTEST closed label: %s" % _label.text)
	sim.minute = 17.0 * 60.0
	await _wait(1.0)
	# 6. eating: the drink and the snack at the table
	var e0: float = city.life.energy if city.life else 0.0
	if city.life:
		city.life.energy = 40.0
		e0 = 40.0
	city.bag.toggle()
	city.bag.tray = [drink]
	await _wait(0.8)
	await _shot("7_bag")
	var n_other := int(Goods.bag(city.fines._save_data).get(other, 0))
	var why: String = city.bag.use(other)
	_ok("sits down to eat", why == "" and eating, why)
	var t0 := Time.get_ticks_msec()
	var shot_n := 0
	var ecam := Camera3D.new()
	add_child(ecam)
	while eating and Time.get_ticks_msec() - t0 < 150000:
		await _wait(0.5)
		if _meal.get("eater") and is_instance_valid(w.model):
			var fw: Vector3 = (_meal["seat"]["fwd"] as Vector3)
			var rt := fw.cross(Vector3.UP).normalized()
			var hp: Vector3 = w.model.global_position + Vector3.UP * 1.05
			ecam.global_position = hp + fw * 1.25 + rt * 0.55 + Vector3.UP * 0.25
			ecam.look_at(hp + fw * 0.3 - Vector3.UP * 0.2)
			ecam.make_current()
			shot_n += 1
			if shot_n % 2 == 0 and shot_n <= 40:
				await _shot("8_eat_%02d" % shot_n)
	var ea_done: bool = not eating
	_ok("ate and got up", ea_done and int(Goods.bag(city.fines._save_data).get(other, 0)) == n_other - 1 and int(Goods.bag(city.fines._save_data).get(drink, 0)) == 1,
		"bag now %s, energy %.0f → %.0f" % [str(Goods.bag(city.fines._save_data)), e0, city.life.energy if city.life else 0.0])
	_ok("eating fed him", city.life == null or city.life.energy > e0 + 5.0)
	cam.make_current()
	# 7. a water bottle: drunk a little, stopped, back in the bag
	if "water_bottle" in drinks:
		open_counter(b, null)
		await _wait(0.5)
		_buy({"water_bottle": 1})
		await _wait(0.5)
		city.bag.toggle()
		city.bag.tray.clear()
		city.bag.use("water_bottle")
		var t1 := Time.get_ticks_msec()
		while eating and Time.get_ticks_msec() - t1 < 60000:
			await _wait(0.5)
			var ea2 = _meal.get("eater")
			if ea2 and int(ea2.eaten) >= 1 and not _meal["stop"]:
				_meal["stop"] = true
			if ea2 and is_instance_valid(w.model) and int(ea2.eaten) == 0:
				var fw2: Vector3 = (_meal["seat"]["fwd"] as Vector3)
				ecam.global_position = w.model.global_position + Vector3.UP * 1.3 + fw2 * 1.2 + fw2.cross(Vector3.UP) * 0.5
				ecam.look_at(w.model.global_position + Vector3.UP * 0.95 + fw2 * 0.3)
				ecam.make_current()
				await _shot("9_bottle_%d" % (Time.get_ticks_msec() / 500 % 100))
		cam.make_current()
		_ok("a bottle drunk from and kept", not eating and int(Goods.bag(city.fines._save_data).get("water_bottle", 0)) == 1, "bag %s" % str(Goods.bag(city.fines._save_data)))
	# 8. a bakery: in at its door, a puff and a tea at the counter, eaten at one of its tables
	var doors = city.get("doors")
	if doors:
		var dd: Vector3 = w.global_position
		var bk := {"pos": dd + Vector3(3, 0, 0), "out": Vector3(0, 0, 1), "room": "bakery", "key": "foodtest_bakery"}
		doors.enter(bk, w)
		await _wait(2.5)
		var staff := doors._room.find_child("Staff", true, false) as Node3D
		var sp := doors._room.find_child("StaffPerson", true, false) as Node3D
		if staff:
			var to_door: Vector3 = (doors._exit - staff.global_position)
			to_door = Vector3(to_door.x, 0, to_door.z).normalized()
			w.global_position = staff.global_position + to_door * 1.3 + Vector3.UP * 0.1
			w.rotation.y = atan2(to_door.x, to_door.z)
			await _wait(1.0)
			doors._e_down = false
			doors._process_timed(0.016)
			print("FOODTEST bakery counter label: %s" % doors._label.text)
			var bcam := Camera3D.new()
			doors._room.add_child(bcam)
			bcam.global_position = w.global_position + to_door * 2.2 + Vector3.UP * 1.7 + to_door.cross(Vector3.UP) * 1.0
			bcam.look_at(staff.global_position + Vector3.UP * 1.1)
			bcam.make_current()
			_ok("bakery counter opens", open_counter({"id": "roomfoodtest_bakery", "kind": "bakery"}, sp))
			await _wait(1.5)
			await _shot("10_bakery_menu")
			m0 = int(sim.money)
			_buy({"puff": 1, "tea": 1})
			await _wait(1.0)
			await _shot("10b_bakery_handover")
			_ok("bought a puff and a tea", int(sim.money) == m0 - Goods.price_in("bakery", "puff") - Goods.price_in("bakery", "tea"), "wallet %d → %d" % [m0, int(sim.money)])
			_dbg_seats = true
			print("FOODSEAT marks: %d" % doors._room.find_children("Crowd_sit_*", "", true, false).size())
			var seats := seats_near(w.global_position, 12.0)
			_dbg_seats = false
			_ok("the bakery has a free table", not seats.is_empty(), "%d free" % seats.size())
			if not seats.is_empty():
				w.global_position = (seats[0]["pos"] as Vector3) - (seats[0]["fwd"] as Vector3) * 0.9 + Vector3.UP * 0.1
				await _wait(0.6)
				city.bag.toggle()
				city.bag.tray = ["tea"]
				var tea_before := int(Goods.bag(city.fines._save_data).get("tea", 0))
				var why2: String = city.bag.use("puff")
				_ok("sits at the bakery's table", why2 == "" and eating, why2)
				var t2 := Time.get_ticks_msec()
				var k2 := 0
				while eating and Time.get_ticks_msec() - t2 < 150000:
					await _wait(0.5)
					if _meal.get("eater") and is_instance_valid(w.model):
						var fw3: Vector3 = (_meal["seat"]["fwd"] as Vector3)
						var hp3: Vector3 = w.model.global_position + Vector3.UP * 1.05
						bcam.global_position = hp3 + fw3 * 1.2 - fw3.cross(Vector3.UP) * 0.6 + Vector3.UP * 0.25
						bcam.look_at(hp3 + fw3 * 0.3 - Vector3.UP * 0.2)
						k2 += 1
						if k2 % 2 == 0 and k2 <= 50:
							await _shot("11_bakery_eat_%02d" % k2)
				_ok("ate the puff and drank the tea", not eating and not Goods.bag(city.fines._save_data).has("puff") and int(Goods.bag(city.fines._save_data).get("tea", 0)) == tea_before - 1, "bag %s" % str(Goods.bag(city.fines._save_data)))
		doors.leave(w)
		await _wait(1.0)
	# 9. saved and loaded (a test file, not the player's)
	const Sim := preload("res://scripts/drive/sim.gd")
	var test_path := "user://foodtest_save.json"
	Sim.path = test_path
	city.fines.persist = true
	city.fines.save()
	city.fines.persist = false
	var f2 = load("res://scripts/city/fines.gd").new()
	f2.load_wallet()
	Sim.path = Sim.SAVE_PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))
	var ints := func(d) -> String: return JSON.stringify(JSON.parse_string(JSON.stringify(d)))   # (as the file has it)
	var same_bag: bool = ints.call(Goods.bag(f2._save_data)) == ints.call(Goods.bag(city.fines._save_data))
	var same_stock: bool = ints.call(f2._save_data.get("shops", {})) == ints.call(city.fines._save_data.get("shops", {}))
	_ok("bag, wallet and stock saved and read back", same_bag and same_stock and int(f2.sim.money) == int(sim.money),
		"bag %s, wallet %d, shops %d" % [str(Goods.bag(f2._save_data)), int(f2.sim.money), (f2._save_data.get("shops", {}) as Dictionary).size()])
	print("FOODTEST done: %d failed" % _fails)
	get_tree().quit()
