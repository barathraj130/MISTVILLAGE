extends RefCounted
## Things Karthik can buy and carry (the bag, B; the shops' counters, store.gd), what each does, and what each kind of
## shop sells. Prices are Coimbatore's, 2026 (₹). Kept in the save file with the wallet: fines._save_data["goods"].
##   food / drink   eaten from the bag: energy (life.gd), a little stress off
##   aid            first aid: "hurt" off (life.gd); a kit is three uses
##   safety         carried, not used on anyone: the torch lights the way at night; the whistle and the pepper
##                  spray see off a threat on a dark lane (city_threats.gd); the disc lock keeps the scooter where
##                  he left it. Legal to carry: a police check doesn't mind them.

const GOODS := {
	"water": {"en": "Water bottle, 1 L", "ta": "தண்ணீர் பாட்டில், 1 லி", "price": 20, "kind": "drink", "energy": 4.0, "stress": -2.0},
	"banana": {"en": "Bananas, two", "ta": "வாழைப்பழம், ரெண்டு", "price": 15, "kind": "food", "energy": 12.0},
	"biscuits": {"en": "Biscuits, a packet", "ta": "பிஸ்கட், ஒரு பாக்கெட்", "price": 20, "kind": "food", "energy": 14.0},
	"bun": {"en": "Sweet bun", "ta": "பன்", "price": 25, "kind": "food", "energy": 16.0},
	"vada_parcel": {"en": "Vada parcel, two", "ta": "வடை பார்சல், ரெண்டு", "price": 30, "kind": "food", "energy": 20.0, "stress": -3.0},
	"tea_flask": {"en": "Tea in a flask", "ta": "ஃப்ளாஸ்க்ல டீ", "price": 40, "kind": "drink", "energy": 6.0, "stress": -6.0},
	"idli_parcel": {"en": "Idli parcel, four with chutney", "ta": "இட்லி பார்சல், நாலு, சட்னியோட", "price": 60, "kind": "food", "energy": 40.0, "stress": -2.0},
	"ors": {"en": "ORS sachets", "ta": "ORS பாக்கெட்", "price": 25, "kind": "drink", "energy": 6.0, "hurt": -4.0},
	"first_aid": {"en": "First-aid kit", "ta": "முதலுதவி பெட்டி", "price": 250, "kind": "aid", "hurt": -40.0, "uses": 3},
	"bandage": {"en": "Bandage and antiseptic", "ta": "கட்டு, ஆன்டிசெப்டிக்", "price": 60, "kind": "aid", "hurt": -15.0},
	"balm": {"en": "Pain balm", "ta": "வலி தைலம்", "price": 45, "kind": "aid", "hurt": -8.0, "stress": -4.0},
	"paracetamol": {"en": "Paracetamol, a strip", "ta": "பாராசிட்டமால், ஒரு அட்டை", "price": 30, "kind": "aid", "hurt": -10.0, "uses": 4},
	"torch": {"en": "Torch (LED)", "ta": "டார்ச் (LED)", "price": 220, "kind": "safety"},
	"whistle": {"en": "Whistle", "ta": "விசில்", "price": 30, "kind": "safety"},
	"pepper_spray": {"en": "Pepper spray", "ta": "பெப்பர் ஸ்ப்ரே", "price": 349, "kind": "safety"},
	"disc_lock": {"en": "Scooter disc lock", "ta": "ஸ்கூட்டர் டிஸ்க் லாக்", "price": 650, "kind": "safety"},
}

## What each kind of shop has on its shelves (the city's kiranas, tea stalls and medicals; the hill towns' too).
const STOCK := {
	"kirana": ["water", "banana", "biscuits", "bun", "ors", "torch", "whistle"],
	"tea": ["tea_flask", "vada_parcel", "bun", "water"],
	"medical": ["first_aid", "bandage", "balm", "paracetamol", "ors", "water"],
	"hardware": ["torch", "whistle", "pepper_spray", "disc_lock"],
	"fuel": ["water", "biscuits", "ors", "torch"],
	"restaurant": ["idli_parcel", "vada_parcel", "water"],
	"mess": ["idli_parcel", "water"],
}

## The old food goods, eaten as which dish (story/food.json: its look on the table and how it's eaten, eater.gd).
const DISH_OF := {"water": "water_bottle", "banana": "banana", "biscuits": "biscuits", "bun": "bun", "vada_parcel": "vada",
	"tea_flask": "tea", "idli_parcel": "idli", "ors": "water_bottle"}
## Drinks among the dishes (food_kit.gd DRINKS, kept in step): drunk, not eaten.
const DRINK_DISHES := ["tea", "filter_coffee", "fresh_lime", "water_bottle", "soft_drink", "goli_soda", "fresh_juice",
	"watermelon_juice", "milkshake", "rose_milk"]
const SHOPS_PATH := "res://story/shops.json"
const Food := preload("res://scripts/story/food.gd")
static var _shops := {}

## Shop names as their boards read them (generic, no real brands).
const SHOP_NAMES := {
	"kirana": {"en": "Kirana store", "ta": "மளிகைக் கடை"},
	"tea": {"en": "Tea stall", "ta": "டீக்கடை"},
	"medical": {"en": "Medical shop", "ta": "மருந்துக் கடை"},
	"hardware": {"en": "Hardware and electricals", "ta": "ஹார்டுவேர், எலக்ட்ரிகல்ஸ்"},
	"fuel": {"en": "Fuel station store", "ta": "பெட்ரோல் பங்க் கடை"},
	"restaurant": {"en": "Restaurant counter: parcels", "ta": "ஹோட்டல் கவுண்டர்: பார்சல்"},
	"mess": {"en": "Mess counter: parcels", "ta": "மெஸ் கவுண்டர்: பார்சல்"},
}


static func name_of(id: String, lang: String) -> String:
	var g: Dictionary = item(id)
	return str(g.get(lang, g.get("en", id)))


## The bag: {id: count} (a kit's count is its uses left), in the save data so it lasts.
static func bag(save_data: Dictionary) -> Dictionary:
	if not save_data.has("goods") or not save_data["goods"] is Dictionary:
		save_data["goods"] = {}
	return save_data["goods"]


static func add(save_data: Dictionary, id: String, n := 1) -> void:
	var b := bag(save_data)
	b[id] = int(b.get(id, 0)) + n * int(item(id).get("uses", 1))


static func has(save_data: Dictionary, id: String) -> bool:
	return int(bag(save_data).get(id, 0)) > 0


static func take(save_data: Dictionary, id: String) -> bool:
	var b := bag(save_data)
	if int(b.get(id, 0)) <= 0:
		return false
	b[id] = int(b[id]) - 1
	if int(b[id]) <= 0:
		b.erase(id)
	return true


# ---- the food businesses (story/shops.json): menus, prices, stock, hours ----

## Anything that can be bought and carried: a goods.gd thing, or a dish from story/food.json (its names, energy,
## and "dish": the food it is on the table). {} when there is no such thing.
static func item(id: String) -> Dictionary:
	if GOODS.has(id):
		var g: Dictionary = (GOODS[id] as Dictionary).duplicate()
		if DISH_OF.has(id):
			g["dish"] = DISH_OF[id]
		return g
	if not (Food.data()["dishes"] as Dictionary).has(id):
		return {}
	var d: Dictionary = Food.dish(id)
	var drink := id in DRINK_DISHES
	return {"en": str(d.get("en", id)), "ta": str(d.get("ta", d.get("en", id))), "kind": "drink" if drink else "food",
		"energy": float(d.get("energy", 10)), "stress": -4.0 if id in ["tea", "filter_coffee"] else -1.0, "dish": id,
		"desc": d.get("desc", {})}


static func shops() -> Dictionary:
	if _shops.is_empty():
		var j = JSON.parse_string(FileAccess.get_file_as_string(SHOPS_PATH))
		_shops = (j.get("businesses", {}) as Dictionary) if j is Dictionary else {}
	return _shops


static func business(kind: String) -> Dictionary:
	return shops().get(kind, {})


## A business's menu: [{cat, items: [[id, price, stock a day]]}].
static func menu_of(kind: String) -> Array:
	return business(kind).get("menu", [])


static func price_in(kind: String, id: String) -> int:
	for c in menu_of(kind):
		for it in c["items"]:
			if str(it[0]) == id:
				return int(it[1])
	return int(GOODS.get(id, {}).get("price", 0))


## Open at this hour of the day (0..24)? A close under the open runs past midnight.
static func open_at(kind: String, hour: float) -> bool:
	var h: Array = business(kind).get("hours", [0.0, 24.0])
	var a := float(h[0])
	var b := float(h[1])
	return (hour >= a and hour < b) if b > a else (hour >= a or hour < b)


## Served now? (Tiffin in the morning, meals at lunch: the menu's "serve" hours; the rest whenever it's open.)
static func served_at(kind: String, id: String, hour: float) -> bool:
	var sv: Dictionary = business(kind).get("serve", {})
	if not sv.has(id):
		return true
	return hour >= float(sv[id][0]) and hour < float(sv[id][1])


static func hours_text(kind: String) -> String:
	var h: Array = business(kind).get("hours", [0.0, 24.0])
	return "%s – %s" % [clock(float(h[0])), clock(float(h[1]))]


static func clock(hour: float) -> String:
	var hh := int(floor(fmod(hour, 24.0)))
	var mm := int(round((hour - floor(hour)) * 60.0))
	return "%d:%02d %s" % [12 if hh % 12 == 0 else hh % 12, mm, "AM" if hh < 12 else "PM"]


## The board a shop's sign reads (the same one for that shop every visit).
static func board(kind: String, shop_id: String, lang: String) -> String:
	var b: Dictionary = business(kind)
	var bs: Array = b.get("boards", [])
	if bs.is_empty():
		return str(b.get(lang, b.get("en", kind)))
	var one: Dictionary = bs[absi(hash(shop_id)) % bs.size()]
	return str(one.get(lang, one.get("en", "")))


## What the vendor says (key: greet | thanks), one of them, varied by the visit.
static func line(kind: String, key: String, lang: String, salt := 0) -> String:
	var ls: Array = business(kind).get(key, [])
	if ls.is_empty():
		return ""
	var one: Dictionary = ls[absi(salt) % ls.size()]
	return str(one.get(lang, one.get("en", "")))


## A shop's stock today: {id: left} for the things with a day's stock (the rest never run out). Restocked each new
## game day. Kept in the save file (save_data["shops"][shop_id]), so a sold-out stall stays sold out until morning.
static func stock(save_data: Dictionary, shop_id: String, kind: String, day: int) -> Dictionary:
	if not save_data.has("shops") or not save_data["shops"] is Dictionary:
		save_data["shops"] = {}
	var all: Dictionary = save_data["shops"]
	var st = all.get(shop_id, {})
	if not st is Dictionary or int(st.get("day", -999)) != day:
		var fresh := {}
		for c in menu_of(kind):
			for it in c["items"]:
				if int(it[2]) > 0:
					fresh[str(it[0])] = int(it[2])
		st = {"day": day, "kind": kind, "stock": fresh}
		all[shop_id] = st
	return st["stock"]


## How many of id the shop has left today: -1 when it never runs out.
static func left_in(save_data: Dictionary, shop_id: String, kind: String, id: String, day: int) -> int:
	var s := stock(save_data, shop_id, kind, day)
	return int(s[id]) if s.has(id) else -1


static func sell(save_data: Dictionary, shop_id: String, kind: String, id: String, n: int, day: int) -> void:
	var s := stock(save_data, shop_id, kind, day)
	if s.has(id):
		s[id] = maxi(int(s[id]) - n, 0)
