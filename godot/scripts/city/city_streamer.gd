extends Node3D
const Prof := preload("res://scripts/drive/prof.gd")
const Living := preload("res://scripts/city/sf_living.gd")   # (the street women's height: WOMAN_TALL)
## Streams the real Coimbatore (tools/citygen/chunk.py → assets/city/) in 256 m tiles around a target:
## tiles within `radius` tiles load, tiles beyond `radius + 1` unload. Reading a binary tile, building its
## meshes, MultiMeshes and collision shapes all happens on worker threads; the main thread only adds the
## finished nodes, at most `per_frame` tiles a frame, nearest first. Nothing global is kept except the index
## and the designed-building meshes.
##
## A tile holds: ground (33 × 33 heights, 8 m grid, heightmap collision); roads (worn asphalt with their
## paint, road_surface shader, concave collision); kerbed paver footpaths along every street with streetlights on
## the bigger ones; buildings — designed ones (building_kit MultiMeshes) within KIT_RANGE with plain
## facade blocks standing in for them beyond, and facade blocks for every other footprint (concave collision).
## Game frame: x = east, z = south, y = elevation (metres). Tile format: see tools/citygen/chunk.py.

const DIR := "res://assets/city/"
const Kit := preload("res://scripts/drive/building_kit.gd")
const RANK := {"trunk": 0.03, "primary": 0.03, "secondary": 0.03, "tertiary": 0.03, "unclassified": 0.03,
	"residential": 0.03, "living_street": 0.03, "service": 0.03, "track": 0.03, "footway": 0.03}   # = chunk.py LIFT: one height, no steps
const FLOOR := 3.2
const KIT_NEAR := 120.0                    # full designs out to here, then their far versions
const KIT_RANGE := 900.0                   # far versions out to here at most; beyond, plain stand-ins (in the haze)
const KERB := 0.2
static var SEP_LIFT := 0.0 if "--oldsep" in OS.get_cmdline_user_args() else 0.3                                  # a separator strip's top above where the city data has it (_strips)
const EDGE_W := {4: 1.25, 5: 1.05, 6: 1.6, 7: 1.2}     # street-edge strips' widths by street type (_street_edge)
const LAMP_STEP := 28.0
const LANDMARKS := "res://assets/landmarks/landmarks.json"   # designed buildings of their own (tools/hotel_grand.py...)
const MARK := {"motorway": 3, "trunk": 3, "primary": 2, "secondary": 2, "tertiary": 1, "unclassified": 1, "residential": 1}

@export var radius := 3                    # tiles each way to keep loaded (3 → 7 × 7 tiles ≈ 1.8 km square)
@export var per_frame := 1                 # tiles added to the scene per frame at most
var target: Node3D
var index := {}
## Divided main roads (tools/citygen/divided.py): {"cx,cz": {"road index": [right, left, median, ...] cm per point}}:
## how far each one-way carriageway reaches, so the two don't lie over each other, and the raised median between.
var divided := {}
## Where a road runs over a wider one beside it (tools/citygen/overlaps.py): {"cx,cz": {"road index": [right, left,
## sink, open, ...] per point}}, in cm: how far it is still laid each way of its line, and how much under the other.
var overlaps := {}
## Junction asphalt that ran out into a main road's median and stopped in the grass (tools/citygen/stubs.py):
## {"cx,cz": [outline [x, z, ...], ...]}, left out of the junctions there (_cut_stubs). --oldstubs: as before.
var stubs := {}
## The roads that aren't asphalt (tools/citygen/surfaces.py): {"cx,cz": {"x2,z2" (a piece's first point): "earth" |
## "gravel" | "concrete"}}. Each is its own mesh with its own material (rural_road.gdshader) and its own collision
## surface (jeep.gd feels earth and gravel under its wheels). --allasphalt: every road asphalt, as before.
var surfaces := {}
const SURFACE_KIND := {"earth": 0, "gravel": 1, "concrete": 2}
var surface_mats := {}
var tile := 256.0
var classes: Array = []
var loaded := {}                           # Vector2i → Node3D
# The ground beyond the loaded tiles: one plane to the horizon under the whole map (the city's ground shader on it),
# kept just under the lowest loaded tile, so past the streamed city there's open ground in the haze, not the sky's
# grey underside (the "void"). --nofarground: without it.
var far_ground: MeshInstance3D
var tile_hmin := {}                        # Vector2i → the tile's lowest ground
# ...and on it, forest (the user: the empty land filled with deep-forest structure): the far ground painted as canopy
# (city_ground.gdshader far_forest) and a ring of cheap canopy cards (the drive's 96-triangle far canopies) from just
# past the streamed tiles to FAR_FOREST_R, on a fixed world grid (they don't slide as you move), never on a loaded
# tile. --nofarforest: the plain far ground.
var far_cards: Array = []                  # MultiMeshInstance3D per card model
var _far_cards_at := Vector2(INF, INF)
var _far_cards_n := -1
const FAR_FOREST_R := 2600.0
const FAR_CARD_CELL := 64.0
var pending := {}                          # Vector2i → task id
var queued := {}                           # Vector2i → requested and not yet added (pending or waiting in ready_q)
var ready_q: Array = []                    # [key, resources] made on a worker, waiting for the main thread
var _mutex := Mutex.new()
var road_mat: Material
var ground_mat: Material
var building_mat: Material
var walk_mat: Material
var kerb_mat: Material
var yard_mat: Material
var wall_mat: Material
var lamp_mesh: ArrayMesh
var pool_mesh: Mesh                        # the pool of light on the road under each street lamp (shaders/lamp_pool)
var pool_mat: ShaderMaterial
var prop_meshes := {}                      # prop type → Mesh (1 traffic signal, 2 bus shelter, 3 speed breaker)
var kit
var landmarks: Array = []                  # {glb, x, y, z, yaw, lots: [[x, z]...], labels}: each in place of the blocks
										   # on its lots, its Tamil / Hindi lettering drawn here (labels)
var kit_meshes: Array = []                 # variant index → Mesh (or null)
var kit_near := KIT_NEAR                   # (--kitnear=N overrides, for comparing near and far versions)
var kit_range := KIT_RANGE                 # the preset's (graphics.gd "kit_range": Low 400 m: the far houses are 1,500
                                           #  triangles each, ~3 000 in view to 900 m were half the frame's, --tricensus)
var kit_far_meshes: Array = []             # variant index → its far version (tools/kit_far.py) or null
var kit_boxes: Array = []                  # variant index → AABB of the design (far stand-in and collision)
var tree_meshes: Array = []                # [near Mesh, far LOD Mesh] per tree kind
# The forest pockets (assets/city/forest_pockets.json, tools/citygen/forest_pockets.py): real green areas planted as
# layered woodland: canopy trees by species (banyan, tamarind, neem, rain tree, gulmohar, bamboo clumps, palms) and
# an under-storey of shrubs, inside their outlines with the roads, paths and buildings cut out.
var forest_pockets: Array = []             # [{id, polys: [[outer PackedVector2Array, [holes]]], bbox Rect2, mix}]
var forest_kinds: Dictionary = {}          # species → [index into forest_meshes]
var forest_meshes: Array = []              # [near Mesh, far Mesh, crown card Mesh]
var under_meshes: Array = []               # [near Mesh, far Mesh]: the under-storey (shrubs)
const FOREST_GRID := 8.0                   # canopy trees on a jittered world grid (no seams where tiles meet)
const UNDER_GRID := 3.5
static var FOREST_CELL := 64.0                   # their MultiMeshes by 64 m cells (fewer draw calls), the near versions only close by
const FOREST_NEAR := 0.0                   # full trees within this of their cell (the light version beyond, to FOREST_FAR)
                                           # (12 m was ~180 full trees, 3-4 M triangles, at Pudhur Vayal: --tricensus)
const FOREST_MID := 110.0                  # the far version to here, the crown cards (~300-800 triangles) beyond
const FOREST_CARD := 250.0                 # the crown cards to here (one draw a species a cell, 300-800 triangles a tree)...
const FOREST_FAR := 900.0                  # ...and beyond, to here, every tree of a cell in one draw as the 96-triangle far
                                           # canopy (the cards to 900 m were 3.3 M triangles and 2 400 draws at Pudhur Vayal)
var forest_far_canopy: Array = []          # the far ring's canopy meshes (veg_far_canopy_*.gltf)
var forest_canopy_scale: Array = []        # forest_meshes index → that species' crown size as a far canopy's scale
const UNDER_FAR := 70.0                    # the shrubs: near only
# The city's open ground filled as thick tree cover (the user: the empty land in the city, not the mountain): every
# point of a tile not on or near a road, footpath, junction, building (and its front and doors), yard, wall, parking,
# street prop, parked vehicle, stall, bus stop, landmark lot or water. A keep-clear map at FILL_CELL per tile, built
# in the worker. No trunk colliders in the city's forest: it never blocks a walker or a car. --nocityfill: without.
const FILL_CELL := 2.0
const FILL_MIX := {"canopy": 1.1, "under": 3.5,
	"species": {"banyan": 0.12, "tamarind": 0.24, "neem": 0.22, "rain": 0.12, "bamboo": 0.18, "gul": 0.04, "palm": 0.08}}
var near_roads := {}                       # tile → x0, z0, x1, z1, half width, ... (tools/citygen/nearroads.py)
var water_polys: Array = []                # [PackedVector2Array, Rect2]: tanks and lakes (assets/city/water.bin)
var story_spots: Array = []                # Vector2: the story's places (slice.json, prologue.json "places"): kept clear
var bike_meshes: Array = []                # parked scooters and motorcycles
var bike_boxes: Array = []                 # their AABBs (read once here: workers mustn't touch meshes)
static var LIFE_CELL := 64.0                # (street life, trees and designed buildings: their MultiMeshes by these cells. Measured
                                            #  2026-12-07: 128 and 256 m draw far more triangles, slower; 64 m stays)
static var BLD_CELL := 64.0
const TREE_NEAR := 25.0                     # full trees this near (from their 64 m cell's centre), the far version beyond
                                           # (70 m: every leaf of a street tree 115 m off, 20-35 k triangles each)
const TREE_CARD := 250.0                    # street trees' far version to here, their crown card beyond (to 500 m)
var tree_cards: Array = []                 # tree_meshes index → its crown card Mesh, or null (palms: none)
var life_far: Array = []                    # life kind → far Mesh or null (trees and bushes: veg_*_far)
var life_meshes: Array = []                # life kind → Mesh (index.json life_kinds)
var life_boxes: Array = []                 # life kind → its mesh's AABB, read here once (workers mustn't touch meshes)
## The street's furniture is solid to people on foot (him, the walkers, the citizens; their eyes: ped_steer.gd), not to
## cars: trees and palms, poles, signs, bollards, bins, drums, the people standing about (a cylinder each, their own
## size), stalls, carts, thatched shops, benches, transformers, shrines, flex boards and goods (a box each, their
## model's). On a layer of its own (FOOT_LAYER), one physics-server body a tile, as the parked vehicles are.
const FOOT_LAYER := 4
const SOLID_CYL := {"pole": [0.14, 7.0], "sign": [0.08, 2.6], "bollard": [0.12, 0.9], "bin": [0.3, 1.0], "drums": [0.42, 1.0],
	"veg_neem1": [0.28, 3.0], "veg_neem2": [0.28, 3.0], "veg_rain1": [0.34, 3.0], "veg_gul1": [0.26, 3.0], "city_palm_1": [0.24, 4.0],
	"city_palm_2": [0.24, 4.0], "veg_bush1": [0.45, 1.0], "veg_bush2": [0.45, 1.0], "veg_bush3": [0.45, 1.0]}
const SOLID_BOX := ["stall0", "stall1", "thatched", "cart", "bhel", "bench", "transformer", "shrine", "flex0", "flex1", "flex2",
	"goods", "flowers"]
var street_body: StaticBody3D
var parked_body: StaticBody3D              # parked cars, autos, lorries and bikes are solid (you can hit them): their
var parked_rids := {}                      #  shapes are on physics-server bodies (one a tile) that report as this node
var pothole_mesh: Mesh                     # potholes: a flat quad each, shaped by shaders/pothole.gdshader
var pothole_mat: ShaderMaterial
var potholes := {}                         # Vector2i (8 m cell) → [[centre, radius], ...] of the loaded tiles
## How many potholes per 20 m of road, by its class (Coimbatore: the residential lanes are the worst).
const POTHOLES := {"trunk": 0.03, "primary": 0.06, "secondary": 0.12, "tertiary": 0.2, "unclassified": 0.4,
	"residential": 0.35, "living_street": 0.3, "service": 0.4}
var life_names: Array = []                 # life kind → name (index.json life_kinds, then our own extra kinds)
var bhel_kind := -1                        # the snack cart (life_bhel.glb): it stands in for every third push cart
## The Sketchfab street crowd (tools/sketchfab_people.py, tools/sketchfab_living.py): each stands in for every third
## standing man / woman of the city's own (always the same person at the same spot); walkers keep their own figures.
## Near Karthik the same person comes alive (city_living.gd, sf_living.gd). "@i": in her colour i (sfa_<name>_t<i-1>.jpg).
const SF_PEOPLE := {"men": ["sf_man_kurta_blue", "sf_man_kurta_red", "sf_man_suit", "sf_man_office", "sf_man_old_coat"],   # (the
		# veshti and dhoti men taken out 2026-12-10: trousers now)
	"women": ["sf_woman_office", "sf_woman_office2"]}     # (the saree women taken out 2026-12-07: churidar now)
const SF_STANDS_FOR := {"street_man_shirt_stand": "men", "street_man_veshti": "men", "street_man_lungi": "men",
	"street_woman_saree_red": "women", "street_woman_saree_green": "women", "street_woman_saree_blue": "women"}
var sf_kinds := {}                         # "men" / "women" → their life kind indices
## The street's parked cars, autos and lorries: each one you can get into (take_parked: F beside it on foot), as the
## vehicle it is (jeep.gd's own kinds).
const TAKE_AS := {"fleet_hatchback": "hatchback", "fleet_sedan": "sedan", "fleet_auto": "auto", "fleet_lorry": "lorry"}
var takeable: Array = []                   # parked vehicles you can take: {xf, key, mm, idx, prid, shape, node}
var taken := {}                            # Vector3i (its place, to 0.5 m) → true: taken, so not parked there again
var wire_mat: StandardMaterial3D
var shrub_mesh: Mesh                       # planting on the medians
var pier_mesh: Mesh                        # flyover pier and lamp (tools/flyover.py)
var fly_lamp_mesh: Mesh
var breaker_faces := PackedVector3Array()
var signal_shader: Shader
var body: StaticBody3D
var stats := {"loaded": 0, "built": 0, "unloaded": 0, "buildings": 0, "designed": 0}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sepview="):
			_sepview = a.get_slice("=", 1)
	kit_range = float(load("res://scripts/graphics.gd").value("kit_range"))
	for a in OS.get_cmdline_user_args():                # (testing: --batchcell=64 the old cells, 256 a tile's)
		if a.begins_with("--batchcell="):
			LIFE_CELL = float(a.get_slice("=", 1))
			FOREST_CELL = LIFE_CELL
			BLD_CELL = LIFE_CELL
	index = JSON.parse_string(FileAccess.get_file_as_string(DIR + "index.json"))
	if FileAccess.file_exists(DIR + "divided.json") and not "--olddivided" in OS.get_cmdline_user_args():
		var dj = JSON.parse_string(FileAccess.get_file_as_string(DIR + "divided.json"))
		divided = dj if dj is Dictionary else {}
	if FileAccess.file_exists(DIR + "stubs.json") and not "--oldstubs" in OS.get_cmdline_user_args():
		var sj = JSON.parse_string(FileAccess.get_file_as_string(DIR + "stubs.json"))
		stubs = sj if sj is Dictionary else {}
	if FileAccess.file_exists(DIR + "overlaps.json") and not "--oldoverlaps" in OS.get_cmdline_user_args():
		var oj = JSON.parse_string(FileAccess.get_file_as_string(DIR + "overlaps.json"))
		overlaps = oj if oj is Dictionary else {}
	var nf := FileAccess.open(DIR + "nearroads.bin", FileAccess.READ)   # the next tiles' roads that reach into each (_forest)
	if nf and nf.get_buffer(4).get_string_from_ascii() == "CNRD":
		for _i in nf.get_32():
			var nb := nf.get_buffer(12)
			near_roads[Vector2i(nb.decode_s32(0), nb.decode_s32(4))] = nf.get_buffer(nb.decode_s32(8) * 20).to_float32_array()
	if FileAccess.file_exists(DIR + "surfaces.json"):        # what the roads that aren't asphalt are made of
		var sj = JSON.parse_string(FileAccess.get_file_as_string(DIR + "surfaces.json"))
		if sj is Dictionary:
			surfaces = sj
	tile = float(index["tile"])
	classes = index.get("classes", [])
	body = StaticBody3D.new()
	body.name = "CityCollision"
	add_child(body)
	var pq := QuadMesh.new()
	pq.size = Vector2(2, 2)
	pq.orientation = PlaneMesh.FACE_Y
	pothole_mesh = pq
	pothole_mat = ShaderMaterial.new()
	pothole_mat.shader = preload("res://shaders/pothole.gdshader")
	pq.material = pothole_mat
	parked_body = StaticBody3D.new()
	parked_body.name = "ParkedVehicles"
	add_child(parked_body)
	street_body = StaticBody3D.new()
	street_body.name = "StreetFurniture"
	street_body.collision_layer = FOOT_LAYER
	street_body.collision_mask = 0
	add_child(street_body)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--kitnear="):
			kit_near = float(a.get_slice("=", 1))
		if a.begins_with("--kitrange="):
			kit_range = float(a.get_slice("=", 1))
	if FileAccess.file_exists(LANDMARKS):
		landmarks = JSON.parse_string(FileAccess.get_file_as_string(LANDMARKS))
	lamp_mesh = _lamp()
	var pq2 := QuadMesh.new()
	pq2.size = Vector2(2, 2)
	pq2.orientation = PlaneMesh.FACE_Y
	pool_mat = ShaderMaterial.new()
	pool_mat.shader = preload("res://shaders/lamp_pool.gdshader")
	pq2.material = pool_mat
	pool_mesh = pq2
	signal_shader = _signal_shader()
	# Coimbatore street trees: natural neem, rain tree and gulmohar (tools/vegetation.py) and coconut palms
	# (tools/trees_tn.py); far versions from the lighter palm / neem models
	for pair in [["city_props/veg_neem1", "city_props/veg_neem1_far"], ["city_props/veg_neem2", "city_props/veg_neem2_far"],
			["city_props/veg_rain1", "city_props/veg_rain1_far"], ["city_props/veg_gul1", "city_props/veg_gul1_far"],
			["models/city_palm_1", "models/city_palm_1_far"], ["models/city_palm_2", "models/city_palm_2_far"]]:
		var near_m := _scene_mesh("res://assets/%s.glb" % pair[0])
		var far_m: Mesh = _scene_mesh("res://assets/%s.glb" % pair[1]) if pair[1].begins_with("city_props") else _gltf_mesh("res://assets/%s.glb" % pair[1])
		if near_m:
			tree_meshes.append([near_m, far_m if far_m else near_m])
			var card_p := "res://assets/%s_card.glb" % pair[0]     # (the crown card past TREE_CARD; the palms have none)
			tree_cards.append(_scene_mesh(card_p) if ResourceLoader.exists(card_p) else null)
	_forest_setup()
	# street life (tools/citygen/life.py): one mesh per kind
	for kname in index.get("life_kinds", []):
		var path := ""
		for cand in ["res://assets/city_props/life_%s.glb", "res://assets/city_props/%s.glb", "res://assets/vehicles/%s.glb",
				"res://assets/people/%s.glb", "res://assets/models/%s.glb"]:
			if ResourceLoader.exists(cand % kname):
				path = cand % kname
				break
		var lm: Mesh = _scene_mesh(path, Living.WOMAN_TALL if Living.woman_file(path) else 1.0) if path != "" else null
		if lm and not (kname.begins_with("veg_") or kname.begins_with("city_palm")):
			lm = _with_lods(lm)
		life_meshes.append(lm)
		var far_path := "res://assets/city_props/%s_far.glb" % kname
		life_far.append(_scene_mesh(far_path) if ResourceLoader.exists(far_path) else null)
	life_names = index.get("life_kinds", []).duplicate()
	if "cart" in life_names and ResourceLoader.exists("res://assets/city_props/life_bhel.glb"):
		bhel_kind = life_meshes.size()
		life_meshes.append(_with_lods(_scene_mesh("res://assets/city_props/life_bhel.glb")))
		life_far.append(null)
		life_names.append("bhel")
	for group in SF_PEOPLE:
		sf_kinds[group] = []
		for nm in SF_PEOPLE[group]:
			var pp := "res://assets/people/%s.glb" % nm.get_slice("@", 0)
			var tint := "res://assets/people/sfa_%s_t%d.jpg" % [nm.get_slice("@", 0).substr(3), int(nm.get_slice("@", 1)) - 1]
			if ResourceLoader.exists(pp) and (not nm.contains("@") or ResourceLoader.exists(tint)):
				var pm := _scene_mesh(pp, Living.WOMAN_TALL if Living.woman_file(pp) else 1.0)
				if nm.contains("@"):                           # (her colour: the same mesh, its texture another)
					pm = _retextured(pm, load(tint) as Texture2D)
				sf_kinds[group].append(life_meshes.size())
				life_meshes.append(_with_lods(pm))
				life_far.append(null)
				life_names.append(nm)
	for m in life_meshes:
		life_boxes.append((m as Mesh).get_aabb() if m else AABB())
	shrub_mesh = _gltf_mesh("res://assets/models/veg_hedgerow_bush_0_lod.gltf")
	if not "--oldmedian" in OS.get_cmdline_user_args():   # (the street's leafy bush on the median, not the faceted far copy
		var lb := _scene_mesh("res://assets/city_props/veg_bush1.glb")   #  of the hedgerow one: it read as green rocks)
		if lb:
			shrub_mesh = lb
			if "--mediandebug" in OS.get_cmdline_user_args():
				print("MEDIAN bush aabb ", lb.get_aabb())
	pier_mesh = _gltf_mesh("res://assets/city_props/flyover_pier.glb")
	fly_lamp_mesh = _gltf_mesh("res://assets/city_props/flyover_lamp.glb")
	# parked two-wheelers (tools/twowheeler.py), four paints each
	for kind in ["scooter", "motorcycle"]:
		for ci in 4:
			var bm := _with_lods(_gltf_mesh("res://assets/vehicles/bike_%s_%d.glb" % [kind, ci]))
			if bm:
				bike_meshes.append(bm)
				bike_boxes.append(bm.get_aabb())
	var sig: Mesh = _designed_signal()
	prop_meshes = {1: sig if sig else _signal(), 2: _shelter(), 3: _breaker()}
	var booth: Mesh = _scene_mesh("res://assets/city_props/police_booth.glb")      # 4: traffic police umbrella booth
	if booth:
		prop_meshes[4] = booth
	breaker_faces = (prop_meshes[3] as Mesh).get_faces()        # read here: workers must not touch the mesh
	kit = Kit.new()
	if kit.setup():
		for vname in index.get("variants", []):
			kit_meshes.append(_with_lods(kit.mesh(vname)))
			kit_boxes.append(kit_meshes[-1].get_aabb() if kit_meshes[-1] else AABB())
			kit_far_meshes.append(kit.mesh_far(vname))
	else:
		kit = null


func set_materials(road: Material, ground: Material, buildings: Material, walk: Material = null, kerb: Material = null) -> void:
	road_mat = road
	ground_mat = ground
	building_mat = buildings
	walk_mat = walk
	kerb_mat = kerb
	if walk is StandardMaterial3D:                        # the footpaths: the same pavers, with contact shading at
		var sw := walk as StandardMaterial3D               #  both edges (footpath.gdshader)
		var fm := ShaderMaterial.new()
		fm.shader = preload("res://shaders/footpath.gdshader")
		fm.set_shader_parameter("albedo_tex", sw.albedo_texture)
		fm.set_shader_parameter("normal_tex", sw.normal_texture)
		fm.set_shader_parameter("rough_tex", sw.roughness_texture)
		fm.set_shader_parameter("tint", Color(sw.albedo_color.r, sw.albedo_color.g, sw.albedo_color.b))
		walk_mat = fm
	if "--noshaderao" in OS.get_cmdline_user_args():     # (testing: the shaders' contact shading off, to compare)
		for m in [road, buildings, kit.material if kit else null, walk_mat]:
			if m is ShaderMaterial:
				(m as ShaderMaterial).set_shader_parameter("ao_k", 0.0)


## The material for a road that isn't asphalt (made once, shared by every tile): rural_road.gdshader, with the
## asphalt's own noise texture.
func _surface_mat(surf: String) -> ShaderMaterial:
	if surface_mats.has(surf):
		return surface_mats[surf]
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://shaders/rural_road.gdshader")
	sm.set_shader_parameter("kind", SURFACE_KIND.get(surf, 0))
	if road_mat is ShaderMaterial:
		sm.set_shader_parameter("noise_tex", (road_mat as ShaderMaterial).get_shader_parameter("noise_tex"))
	surface_mats[surf] = sm
	return sm


func set_yard_materials(yard: Material, wall: Material) -> void:
	yard_mat = yard
	wall_mat = wall


## The few residential lanes that are dark at night, always (city_threats.gd _index picks them, by the same rule): no lamp
## along the middle of them.
static func _dark_lanes(roads: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for r in roads:
		if str(r["c"]) != "residential" and str(r["c"]) != "living_street":
			continue
		var p: PackedFloat32Array = r["p"]
		if p.size() < 6 or absi(hash(Vector2i(roundi(p[0]), roundi(p[2])))) % 30 != 0:
			continue
		var mid := p.size() / 3 / 2
		out.append(Vector2(p[mid * 3], p[mid * 3 + 2]))
	return out


static func _on_dark_lane(q: Vector3, lanes: PackedVector2Array) -> bool:
	for d in lanes:
		if d.distance_to(Vector2(q.x, q.z)) < 45.0:
			return true
	return false


## Where a tile's lamps throw their light, for the real ones (street_lights.gd).
func _pool_spots(pools: MultiMeshInstance3D, tile_node: Node3D) -> void:
	var at := PackedVector3Array()
	for i in pools.multimesh.instance_count:
		at.append(tile_node.position + pools.multimesh.get_instance_transform(i).origin)
	pools.set_meta("at", at)
	pools.add_to_group("lamp_pools")


## A streetlight: an 8 m galvanised pole with an arm reaching over the road (+z) and a lamp head.
func _lamp() -> ArrayMesh:
	var am := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pole := CylinderMesh.new()
	pole.top_radius = 0.06
	pole.bottom_radius = 0.09
	pole.height = 8.0
	pole.radial_segments = 8
	st.append_from(pole, 0, Transform3D(Basis(), Vector3(0, 4.0, 0)))
	var arm := BoxMesh.new()
	arm.size = Vector3(0.08, 0.08, 1.8)
	st.append_from(arm, 0, Transform3D(Basis(), Vector3(0, 7.9, 0.9)))
	var foot := BoxMesh.new()
	foot.size = Vector3(0.35, 0.5, 0.35)
	st.append_from(foot, 0, Transform3D(Basis(), Vector3(0, 0.25, 0)))
	st.commit(am)
	var head := BoxMesh.new()
	head.size = Vector3(0.32, 0.12, 0.65)
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	st2.append_from(head, 0, Transform3D(Basis(), Vector3(0, 7.82, 1.75)))
	st2.commit(am)
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.42, 0.43, 0.44)
	metal.metallic = 0.7
	metal.roughness = 0.45
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.9, 0.9, 0.85)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.92, 0.78)
	glow.emission_energy_multiplier = 0.4
	am.surface_set_material(0, metal)
	am.surface_set_material(1, glow)
	return am


## Leaving the tree (the game quitting, the scene changing): the tiles still being built on worker threads are
## finished first, so none of them reads this streamer (its meshes, landmarks, mutex) after it is gone.
func _exit_tree() -> void:
	for k in pending.keys():
		WorkerThreadPool.wait_for_task_completion(pending[k])
	pending.clear()
	var surf = load("res://scripts/surfaces.gd")         # (our forest_at off its static: see city_water.gd _exit_tree)
	if surf.where.is_valid() and surf.where.get_object() == self:
		surf.where = Callable()


## (testing) --sepview=/abs/file.jpg: 40 s in, a picture of the nearest separator strip (a divided main road's middle)
## from beside it and a little above, then quit.
static var _sepview := ""
static var sep_pts: Array = []
var _sv_done := false


func _sep_shot() -> void:
	_sv_done = true
	var me := target.global_position
	var best = null
	for e in sep_pts:
		if best == null or (e[0] as Vector3).distance_to(me) < (best[0] as Vector3).distance_to(me):
			best = e
	if best == null:
		print("SEPVIEW none loaded")
		get_tree().quit()
		return
	var at: Vector3 = best[0]
	var side: Vector3 = best[1]
	var fwd := Vector3(-side.z, 0, side.x)
	var cam := Camera3D.new()
	add_child(cam)
	cam.global_position = at + side * 7.0 - fwd * 6.0 + Vector3.UP * 2.2
	cam.look_at(at + fwd * 4.0, Vector3.UP)
	cam.make_current()
	for i in 30:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(_sepview, 0.85)
	print("SEPVIEW at %s" % str(at.snapped(Vector3.ONE * 0.1)))
	get_tree().quit()


func _process(_dt: float) -> void:
	if _sepview != "" and not _sv_done and Time.get_ticks_msec() > 45000 and target:
		_sep_shot()
	var _p0 := Time.get_ticks_usec()
	_process_timed(_dt)
	Prof.add("streamer", _p0)


func _process_timed(_dt: float) -> void:
	_budget_from = Time.get_ticks_usec()
	if target == null:
		return
	_far_ground_follow()
	var c := Vector2i(floori(target.global_position.x / tile), floori(target.global_position.z / tile))
	var want: Array = []
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var k := Vector2i(c.x + dx, c.y + dz)
			if not loaded.has(k) and not queued.has(k) and index["tiles"].has("%d,%d" % [k.x, k.y]):
				want.append(k)
	want.sort_custom(func(a, b): return (a - c).length_squared() < (b - c).length_squared())
	var busy := pending.size()
	for k in want:
		if busy >= 3:                      # a few at a time: the rest of the frame stays smooth
			break
		pending[k] = WorkerThreadPool.add_task(_build.bind(k))
		queued[k] = true                   # requested: not again until it has been added or dropped
		busy += 1
	var n := 0
	_mutex.lock()
	var backlog := ready_q.size()
	_mutex.unlock()
	var limit := per_frame + (2 if backlog > 4 else 0)
	while n < limit:
		_mutex.lock()
		var item = ready_q.pop_front() if not ready_q.is_empty() else null
		_mutex.unlock()
		if item == null:
			break
		var ik: Vector2i = item[0]
		if absi(ik.x - c.x) > radius + 1 or absi(ik.y - c.y) > radius + 1:
			queued.erase(ik)
			continue                       # built for a place we have already left: drop it
		var _t0 := Time.get_ticks_usec()
		_instance(ik, item[1])
		var spent := (Time.get_ticks_usec() - _t0) / 1000.0     # (what a tile costs the main thread: TILES / VIEWBENCH lines)
		stats["inst_ms"] = float(stats.get("inst_ms", 0.0)) + spent
		stats["inst_n"] = int(stats.get("inst_n", 0)) + 1
		stats["inst_max"] = maxf(float(stats.get("inst_max", 0.0)), spent)
		n += 1
	for k in loaded.keys():
		if absi(k.x - c.x) > radius + 1 or absi(k.y - c.y) > radius + 1:
			(loaded[k] as Node3D).queue_free()
			loaded.erase(k)
			stats["unloaded"] += 1
	for k in pending.keys():
		if WorkerThreadPool.is_task_completed(pending[k]):
			WorkerThreadPool.wait_for_task_completion(pending[k])
			pending.erase(k)


# ----------------------------------------------------------------------------- worker side
static func _s32(v: int) -> int:
	return v - 4294967296 if v >= 2147483648 else v


## (testing: --chunks=DIR/ the tiles from another folder, to compare)
static var _chunks: String = _chunks_dir()


static func _chunks_dir() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--chunks="):
			return a.get_slice("=", 1)
	return DIR + "chunks/"


func _build(k: Vector2i) -> void:
	var path := _chunks + "CBE_%d_%d.bin" % [k.x, k.y]
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		_mutex.lock()
		ready_q.append([k, {}])
		_mutex.unlock()
		return
	if f.get_buffer(4).get_string_from_ascii() != "CBE6":
		_mutex.lock()
		ready_q.append([k, {}])
		_mutex.unlock()
		return
	f.get_32()
	f.get_32()
	var hn := f.get_32()
	var h := f.get_buffer(hn * hn * 4).to_float32_array()
	var roads: Array = []
	for _r in _s32(f.get_32()):
		var cid := f.get_8()
		var fl := f.get_8()
		var np := f.get_16()
		var w := f.get_float()
		var a0 := f.get_float()
		var ln := f.get_float()
		var c0 := f.get_float()
		var c1 := f.get_float()
		roads.append({"c": classes[cid] if cid < classes.size() else "residential", "o": fl & 1, "b": fl & 2, "w": w, "a0": a0, "len": ln, "c0": c0, "c1": c1,
			"p": f.get_buffer(np * 12).to_float32_array()})
	var dv: Dictionary = divided.get("%d,%d" % [k.x, k.y], {})
	for dk in dv:
		var ri := int(dk)
		if ri < roads.size() and (dv[dk] as Array).size() == (roads[ri]["p"] as PackedFloat32Array).size():
			var ed := PackedVector3Array()                       # (right, left, median) in metres at each point
			for q in (dv[dk] as Array).size() / 3:
				ed.append(Vector3(dv[dk][q * 3], dv[dk][q * 3 + 1], dv[dk][q * 3 + 2]) * 0.01)
			roads[ri]["edge"] = ed
	var ov: Dictionary = overlaps.get("%d,%d" % [k.x, k.y], {})
	for ok in ov:
		var ri := int(ok)
		var ob := Marshalls.base64_to_raw(str(ov[ok]))           # (16-bit numbers, four a point)
		if ri < roads.size() and ob.size() * 3 == (roads[ri]["p"] as PackedFloat32Array).size() * 8:
			var tr := PackedVector3Array()                       # (right, left, sink) in metres at each point
			var op := PackedByteArray()                          # (asphalt beyond its edge: 1 right, 2 left, 3 both)
			for q in ob.size() / 8:
				tr.append(Vector3(ob.decode_s16(q * 8), ob.decode_s16(q * 8 + 2), ob.decode_s16(q * 8 + 4)) * 0.01)
				op.append(ob.decode_s16(q * 8 + 6))
			roads[ri]["trim"] = tr
			roads[ri]["open"] = op
	var blds: Array = []
	for _b in _s32(f.get_32()):
		var floors := f.get_8()
		var fl := f.get_8()
		var col := Color(f.get_8() / 255.0, f.get_8() / 255.0, f.get_8() / 255.0)
		var rnd := f.get_8() / 255.0
		var nv := f.get_16()
		var base := f.get_float()
		var variant := _s32(f.get_32())
		var kd := f.get_buffer(28).to_float32_array()
		var xz := f.get_buffer(nv * 8).to_float32_array()
		blds.append([floors, fl, col, rnd, base, variant, kd, xz])
	var walks: Array = []
	for _w in _s32(f.get_32()):
		var wf := f.get_8()
		f.get_8()
		var wn := f.get_16()
		var ww := f.get_float()
		walks.append([wf, ww, f.get_buffer(wn * 12).to_float32_array()])
	var juncs: Array = []
	for _j in _s32(f.get_32()):
		var jn := f.get_16()
		juncs.append(f.get_buffer(jn * 12).to_float32_array())
	for se in (stubs.get("ends", {}) as Dictionary).get("%d,%d" % [k.x, k.y], []):   # (as drawn: _roads)
		if int(se[0]) < roads.size():
			roads[int(se[0])]["pull%d" % int(se[1])] = float(se[2])
	if stubs.has("%d,%d" % [k.x, k.y]):
		juncs = _cut_stubs(juncs, stubs["%d,%d" % [k.x, k.y]])
	var props: Array = []
	for _p in _s32(f.get_32()):
		var kind := f.get_8()
		var pv := f.get_buffer(20).to_float32_array()
		props.append([kind, pv])
	var yards: Array = []
	if f.get_position() < f.get_length():
		for _y in _s32(f.get_32()):
			var yk := f.get_8()
			var yn := f.get_16()
			yards.append([yk, f.get_buffer(yn * 12).to_float32_array()])
	var life: Array = []
	var wires: Array = []
	if f.get_position() < f.get_length():
		for _l in _s32(f.get_32()):
			var lk := f.get_8()
			life.append([lk, f.get_buffer(20).to_float32_array()])
		for _w in _s32(f.get_32()):
			var wk2 := f.get_8()
			var wn2 := f.get_16()
			wires.append([wk2, f.get_buffer(wn2 * 12).to_float32_array()])
	_raise_flyovers(roads)
	var out := {}
	var fill := _fill_mask(k, roads, blds, walks, juncs, props, yards, life)   # (the city fill's keep-clear map)
	out["road_segs"] = _road_segs(roads)
	var jt := []                                              # the junctions' asphalt: its triangles, flat
	for jn in juncs:
		var jq: PackedFloat32Array = jn
		for i in range(0, jq.size() - 8, 9):
			jt.append(PackedVector2Array([Vector2(jq[i], jq[i + 2]), Vector2(jq[i + 3], jq[i + 5]), Vector2(jq[i + 6], jq[i + 8])]))
	out["junc_tris"] = jt
	_ground(k, hn, h, out, fill)
	_roads(roads, out, k)
	_buildings(blds, out)
	walks = _clear_separators(walks, roads)
	var land := [k, hn, h, float(index["hstep"]), tile, _asphalt_cells(_segs_here(k, out), jt)]
	_walks(walks + _end_walks(roads, walks, k, out), out, land, _dark_lanes(roads))
	out["walks_raw"] = walks                                  # (the footpaths' lines, for the people walking them)
	_junctions(juncs, out)
	_props(props, out)
	_yards(yards, out, land, roads)
	_forest(k, hn, h, out, fill)
	_life(life + out.get("lot_cars", []), out, roads)
	if _ra_on:
		_ra_keep(k, out, life)
	_potholes(roads, out)
	_wires(wires, out)
	out["roads_raw"] = roads
	if lm_prep:
		_prepare_landmarks(k)                              # (their models and collision, here off the main thread)
	_mutex.lock()
	ready_q.append([k, out])
	_mutex.unlock()


func _ground(k: Vector2i, n: int, h: PackedFloat32Array, out: Dictionary, fill := PackedByteArray()) -> void:
	var step: float = float(index["hstep"])
	var x0 := k.x * tile
	var z0 := k.y * tile
	h = _level(x0, z0, n, step, h, _segs_here(k, out))
	var v := PackedVector3Array()
	var nm := PackedVector3Array()
	var idx := PackedInt32Array()
	v.resize(n * n)
	nm.resize(n * n)
	for i in n:
		for j in n:
			v[i * n + j] = Vector3(x0 + j * step, h[i * n + j], z0 + i * step)
	for i in n:
		for j in n:
			var l := v[i * n + maxi(j - 1, 0)]
			var r := v[i * n + mini(j + 1, n - 1)]
			var u := v[maxi(i - 1, 0) * n + j]
			var dn := v[mini(i + 1, n - 1) * n + j]
			nm[i * n + j] = (dn - u).cross(r - l).normalized()
	for i in n - 1:
		for j in n - 1:
			var a := i * n + j
			idx.append_array([a, a + 1, a + n, a + 1, a + n + 1, a + n])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nm
	arr[Mesh.ARRAY_INDEX] = idx
	var floor_c := _forest_floor(x0, z0, n, step, fill)    # (inside a forest pocket or the fill: leaf litter, city_ground.gdshader)
	if not floor_c.is_empty():
		arr[Mesh.ARRAY_COLOR] = floor_c
	var gm := ArrayMesh.new()
	gm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	out["ground_mesh"] = gm
	var hs := HeightMapShape3D.new()
	hs.map_width = n
	hs.map_depth = n
	hs.map_data = h
	out["ground_shape"] = hs
	var hm := INF
	for hv in h:
		hm = minf(hm, hv)
	out["hmin"] = hm


## A road's end (0 or its last point) that goes nowhere: no junction there, no other road within its width of it,
## and not cut at the tile's edge (it carries on in the next tile).
func _dead_end(roads: Array, ri: int, e: int, k: Vector2i) -> bool:
	var r: Dictionary = roads[ri]
	if r.get("fly", false) or r.get("under", false) or float(r["c0"] if e == 0 else r["c1"]) > 0.0:
		return false
	var p: PackedFloat32Array = r["p"]
	var at := Vector2(p[e * 3], p[e * 3 + 2])
	var x0 := k.x * tile
	var z0 := k.y * tile
	if at.x - x0 < 1.0 or x0 + tile - at.x < 1.0 or at.y - z0 < 1.0 or z0 + tile - at.y < 1.0:
		return false
	var reach := float(r["w"]) * 0.5 + 2.0
	for oi in roads.size():
		if oi == ri:
			continue
		var op: PackedFloat32Array = roads[oi]["p"]
		var near := reach + float(roads[oi]["w"]) * 0.5
		for q in op.size() / 3:
			if absf(op[q * 3] - at.x) < near and absf(op[q * 3 + 2] - at.y) < near \
					and Vector2(op[q * 3], op[q * 3 + 2]).distance_to(at) < near:
				return false
	return true


func _roads(roads: Array, out: Dictionary, k := Vector2i.ZERO) -> void:
	_mark_overlaps(roads)
	_flyovers(roads, out)
	if not (out.get("fly_ramps", []) as Array).is_empty() and not "--oldfly" in OS.get_cmdline_user_args():
		for r in roads:                                  # (the ramps a ground road runs beside: traffic keeps its lane
			if r.get("fly", false):                      #  clear of their walls, city_traffic.gd _place)
				continue
			var rp3: PackedFloat32Array = r["p"]
			var reach := float(r["w"]) * 0.5 + 3.0
			var near_r: Array = []
			for poly in out["fly_ramps"]:
				for q in rp3.size() / 3:
					var pt := Vector2(rp3[q * 3], rp3[q * 3 + 2])
					var pg: PackedVector2Array = poly
					var dmin := INF
					for e in 4:
						dmin = minf(dmin, pt.distance_to(Geometry2D.get_closest_point_to_segment(pt, pg[e], pg[(e + 1) % 4])))
					if dmin < reach or Geometry2D.is_point_in_polygon(pt, pg):
						near_r.append(pg)
						break
			if not near_r.is_empty():
				r["ramps"] = near_r
	if "--flyramplog" in OS.get_cmdline_user_args():      # (testing: ground roads whose middle runs inside a ramp's walls)
		for r in roads:
			if r.get("fly", false):
				continue
			var rp2: PackedFloat32Array = r["p"]
			for q in rp2.size() / 3:
				var pt := Vector2(rp2[q * 3], rp2[q * 3 + 2])
				var din := _in_ramp(out, pt, 0.0)
				if din >= 0.0:
					print("FLYRAMP road %s w %.1f point %.1f,%.1f is %.1f m inside a ramp, edge=%s" % [r["c"], float(r["w"]), pt.x, pt.y, din, r.has("edge")])
	var joins := _joins(roads)
	var patches: Array = joins["patches"]
	var tsurf: Dictionary = surfaces.get("%d,%d" % [k.x, k.y], {}) if not "--allasphalt" in OS.get_cmdline_user_args() else {}
	var rs := []                                              # each piece's surface ("" asphalt)
	for r in roads:
		var p0: PackedFloat32Array = r["p"]
		rs.append(str(tsurf.get("%d,%d" % [roundi(p0[0] * 2.0), roundi(p0[2] * 2.0)], "")) if p0.size() >= 3 else "")
	var trans := _transition(roads, rs)                      # {road index: [metres from start, from end] to a change of surface}
	var ends: Array = []                                      # dead ends: [left edge, right edge, outward] (_walks banks them)
	out["road_ends"] = ends
	var edges: Array = []
	out["road_edges"] = edges
	out["road_segs"] = _road_segs(roads)
	for surf in ["", "earth", "gravel", "concrete"]:
		if surf != "" and not surf in rs:
			continue
		var v := PackedVector3Array()
		var nm := PackedVector3Array()
		var cl := PackedColorArray()
		var uv := PackedVector2Array()
		var uv2 := PackedVector2Array()
		var idx := PackedInt32Array()
		var faces := PackedVector3Array()
		for ri in roads.size():
			if rs[ri] != surf:
				continue
			var r: Dictionary = roads[ri]
			var p: PackedFloat32Array = r["p"]
			var cnt := p.size() / 3
			if cnt < 2:
				continue
			var half: float = float(r["w"]) * 0.5
			var lift: float = RANK.get(r["c"], 0.02) + 0.06
			var pts := PackedVector3Array()
			for q in cnt:
				pts.append(Vector3(p[q * 3], p[q * 3 + 1] + lift, p[q * 3 + 2]))
			for se in 2:                                    # (its end was hidden under a junction cut back there: stubs)
				var back := float(r.get("pull%d" % se, 0.0))
				var qi := 0 if se == 0 else cnt - 1
				var go := 1 if se == 0 else -1
				while back > 0.0 and qi + go >= 0 and qi + go < cnt:
					var step := pts[qi].distance_to(pts[qi + go])
					if step > back + 0.05:
						var way := pts[qi].direction_to(pts[qi + go])
						var from := pts[qi] + way * back
						for q in range(0 if se == 0 else cnt - 1, qi + go, go):   # (those passed: a hair apart behind it)
							pts[q] = from - way * 0.01 * absi(qi - q)
						break
					back -= step
					qi += go
			var miter: Dictionary = joins["miter"].get(ri, {})          # {0 or cnt-1: [tangent, width scale]}
			var code: int = MARK.get(r["c"], 0)
			if code > 0 and half >= 6.0:
				code = 3
			if r.get("under", false):
				code = 0                                # runs inside a wider road: that road's paint is the one you see
			var ring := _is_ring(r)                      # (round a roundabout, plain asphalt: the junctions cover most of
			if ring:                                    #  it, and what was left of its lines stood about as odd dashes:
				code = 0                                #  the user, 2026-12-26, "correct these road")
			var med := _has_median(r)                   #  junctions, the same: the user, 2026-12-26, "correct these road")
			var col := Color(minf(half, 9.0) / 10.0, (code + (0 if ring else 4 * int(r["o"]))) / 8.0, 1.0 if med else 0.0)
			var along: float = r["a0"]
			var wl := Vector2(r["len"], roundf(float(r["c1"]) * 10.0) * 1000.0 + roundf(float(r["c0"]) * 10.0))
			var base := v.size()
			var tr: Array = trans.get(ri, [])
			var span := float(30.0 if surf == "" else 20.0)
			var run := 0.0
			var total := 0.0
			for q in cnt - 1:
				total += pts[q].distance_to(pts[q + 1])
			for q in cnt:
				if q > 0:
					run += pts[q].distance_to(pts[q - 1])
				if not tr.is_empty():                              # (alpha: 0 at the end where the surface changes)
					var a_s := smoothstep(0.0, span, run) if tr[0] else 1.0
					var a_e := smoothstep(0.0, span, total - run) if tr[1] else 1.0
					col.a = minf(a_s, a_e)
				var t := pts[mini(q + 1, cnt - 1)] - pts[maxi(q - 1, 0)]
				var sc := 1.0
				if miter.has(q):                                    # (meeting the next road end to end: one shared edge)
					t = miter[q][0]
					sc = miter[q][1]
				elif q > 0 and q < cnt - 1 and not _oldbends:
					var ta := Vector3(pts[q].x - pts[q - 1].x, 0, pts[q].z - pts[q - 1].z).normalized()   # (a bend in it: its
					var tb := Vector3(pts[q + 1].x - pts[q].x, 0, pts[q + 1].z - pts[q].z).normalized()   #  full width round
					if ta.dot(tb) < 0.985 and ta.dot(tb) > -0.9:                                          #  the corner; it
						t = (ta + tb).normalized()                                                        #  pinched there, a
						sc = 1.0 / maxf(t.dot(ta), 0.6)                                                   #  wedge of land open)
				var l := Vector3(t.z, 0, -t.x).normalized()
				if q > 0:
					along += pts[q].distance_to(pts[q - 1])
				var hl := half                                  # (a divided road's carriageway: to the median, not over
				var hr := half                                  #  the other one; its lanes painted from its own middle)
				if r.has("edge"):
					hr = r["edge"][q].x
					hl = r["edge"][q].y
				var he := (hl + hr) * 0.5
				col.r = minf(he, 9.0) / 10.0
				var u0 := 0.0                                   # (where another road covers part of it, only the rest is
				var u1 := he / 3.0                              #  laid, the lines on it staying where they were)
				var dn := Vector3.ZERO
				var sl := sc
				var sr := sc
				if r.has("trim"):
					var tm: Vector3 = r["trim"][q]
					if not miter.has(q):                          # (a bend: the side another road covers stays as cut)
						sl = sc if tm.y > hl - 0.02 else 1.0
						sr = sc if tm.x > hr - 0.02 else 1.0
					u0 = (hl - tm.y) / 6.0
					u1 = (hl + tm.x) / 6.0
					hl = tm.y
					hr = tm.x
					dn.y = -tm.z
				v.append(pts[q] + l * hl * sl + dn)
				v.append(pts[q] - l * hr * sr + dn)
				nm.append(Vector3.UP)
				nm.append(Vector3.UP)
				var cl_l := col                                 # (blue under a half: that edge has more road beyond it,
				var cl_r := col                                 #  no edge line or dirt along it: road_surface.gdshader)
				if r.has("open"):                               #  (with a median down it: 0.7 for 1)
					cl_l.b = (0.7 if med else 0.4) if int(r["open"][q]) & 2 else (1.0 if med else 0.0)
					cl_r.b = (0.7 if med else 0.4) if int(r["open"][q]) & 1 else (1.0 if med else 0.0)
				if ring:
					cl_l.b = 0.4
					cl_r.b = 0.4
				if r.get("fly", false) and not med and float(p[q * 3 + 1]) - float(r["ground"][q]) < 0.5:
					cl_l.b = 0.4                                 # (the foot of a flyover's ramp, level with the roads it
					cl_r.b = 0.4                                 #  comes down among)
				cl.append(cl_l)
				cl.append(cl_r)
				uv.append(Vector2(u0, along / 6.0))
				uv.append(Vector2(u1, along / 6.0))
				uv2.append(wl)
				uv2.append(wl)
			for q in cnt - 1:
				var a := base + q * 2
				if r.has("trim") and _trimmed(r, q, half):       # (running into another road: its own lines would cross
					var b4 := v.size()                           #  that road's at a slant; plain asphalt there)
					for c4 in 4:
						v.append(v[a + c4])
						nm.append(Vector3.UP)
						cl.append(Color(cl[a + c4].r, 0.0, (0.4 if cl[a + c4].b < 0.85 else 0.0) if med else cl[a + c4].b, cl[a + c4].a))
						uv.append(uv[a + c4])
						uv2.append(uv2[a + c4])
					idx.append_array([b4, b4 + 2, b4 + 1, b4 + 1, b4 + 2, b4 + 3])
				else:
					idx.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
				faces.append_array([v[a], v[a + 2], v[a + 1], v[a + 1], v[a + 2], v[a + 3]])
			if r.has("edge") and not r.get("fly", false):        # its half of the middle: plain asphalt under the median
				for q in cnt - 1:                                #  (_medians) and across its openings
					var m0 := absf(r["edge"][q].z)
					var m1 := absf(r["edge"][q + 1].z)
					if m0 + m1 < 0.02 or r.has("trim") and r["trim"][q].x < r["edge"][q].x - 0.01:   # (not where its
						continue                                    #  middle side lies inside another road)
					var ra0 := v[base + q * 2 + 1]
					var rb0 := v[base + q * 2 + 3]
					var ra1 := ra0 + (ra0 - v[base + q * 2]).normalized() * (m0 + 0.1)
					var rb1 := rb0 + (rb0 - v[base + q * 2 + 2]).normalized() * (m1 + 0.1)
					var b3 := v.size()
					for q3 in [ra0, rb0, ra1, rb1]:
						v.append(q3)
						nm.append(Vector3.UP)
						cl.append(Color(1, 0, 0))
						uv.append(Vector2(q3.x, q3.z) / 6.0)
						uv2.append(Vector2.ZERO)
					idx.append_array([b3, b3 + 1, b3 + 2, b3 + 2, b3 + 1, b3 + 3])
					faces.append_array([ra0, rb0, ra1, ra1, rb0, rb1])
			if not r.get("fly", false):                          # its bare edges, for the verge down to the land (_walks)
				for q in cnt - 1:
					for sd in 2:                                 # (0 its left, 1 its right)
						if r.has("edge") and sd == 1 and absf(r["edge"][q].z) > 0.01:
							continue                             # (the middle of a divided road)
						if r.has("trim"):
							var full: Vector3 = r["edge"][q] if r.has("edge") else Vector3(half, half, 0.0)
							var tq: Vector3 = r["trim"][q]
							if (tq.y < full.y - 0.02) if sd == 0 else (tq.x < full.x - 0.02):
								continue                         # (it runs into another road there)
							if int(r["open"][q]) & (2 if sd == 0 else 1):
								continue                         # (or alongside one)
						var ea := v[base + q * 2 + sd]
						var eb := v[base + q * 2 + 2 + sd]
						var ew := ea - v[base + q * 2 + 1 - sd]
						ew.y = 0.0
						if ew.length() > 0.3 and ea.distance_squared_to(eb) > 0.01:
							edges.append([ea, eb, ew.normalized()])
			for e in [0, cnt - 1]:                               # a dead end: a bank of earth from its edge down to
				if _dead_end(roads, ri, e, k):                   #  the ground (the user, 2026-12-20: a gap between
					var nb := 1 if e == 0 else cnt - 2           #  the road and the land where it stops)
					var o := pts[e] - pts[nb]
					o.y = 0.0
					if o.length() > 0.01:
						o = o.normalized()
						var ln := Vector3(o.z, 0, -o.x)
						ends.append([pts[e] + ln * half, pts[e] - ln * half, o])
		for pt in patches:                                        # a sharp or uneven meeting: a patch over it (convex: a fan)
			var psurf: String = rs[pt[2]] if rs[pt[2]] == rs[pt[3]] else ""   # (earth only between two earth roads)
			if psurf != surf:
				continue
			var y: float = pt[0]
			var hull: PackedVector2Array = pt[1]
			var c := Vector3(hull[0].x, y, hull[0].y)
			for kk in range(1, hull.size() - 2):
				var a0 := Vector3(hull[kk].x, y, hull[kk].y)
				var a1 := Vector3(hull[kk + 1].x, y, hull[kk + 1].y)
				if (a0 - c).cross(a1 - c).y > 0.0:                 # (facing up)
					var tmp := a0
					a0 = a1
					a1 = tmp
				var base2 := v.size()
				for q3 in [c, a0, a1]:
					v.append(q3)
					nm.append(Vector3.UP)
					cl.append(Color(1, 0, 0))                    # (a junction's look: no lanes, just wear)
					uv.append(Vector2(q3.x, q3.z) / 6.0)
					uv2.append(Vector2.ZERO)
				idx.append_array([base2, base2 + 1, base2 + 2])
				faces.append_array([v[base2], v[base2 + 1], v[base2 + 2]])
		if v.is_empty():
			continue
		var ra := []
		ra.resize(Mesh.ARRAY_MAX)
		ra[Mesh.ARRAY_VERTEX] = v
		ra[Mesh.ARRAY_NORMAL] = nm
		ra[Mesh.ARRAY_COLOR] = cl
		ra[Mesh.ARRAY_TEX_UV] = uv
		ra[Mesh.ARRAY_TEX_UV2] = uv2
		ra[Mesh.ARRAY_INDEX] = idx
		var rm := ArrayMesh.new()
		rm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ra)
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		if surf == "":
			out["road_mesh"] = rm
			out["road_shape"] = shape
		else:
			if not out.has("rural"):
				out["rural"] = []
			out["rural"].append([surf, rm, shape])
	_medians(roads, out)


## Is it a roundabout's own road: one-way, short, going round in a ring (or the part of one in this tile)?
static func _is_ring(r: Dictionary) -> bool:
	var p: PackedFloat32Array = r["p"]
	var n := p.size() / 3
	if int(r["o"]) == 0 or r.get("fly", false) or float(r["len"]) > 260.0 or n < 4 or "--oldrings" in OS.get_cmdline_user_args():
		return false
	if float(r["c0"]) > 0.0 or float(r["c1"]) > 0.0:
		return false
	var turn := 0.0
	var run := 0.0
	for i in n - 1:
		var a := Vector2(p[i * 3 + 3] - p[i * 3], p[i * 3 + 5] - p[i * 3 + 2])
		run += a.length()
		if i < n - 2:
			turn += a.angle_to(Vector2(p[i * 3 + 6] - p[i * 3 + 3], p[i * 3 + 8] - p[i * 3 + 5]))
	return run > 8.0 and absf(turn) > TAU * 0.6 * run / float(r["len"])


## Which ends of which roads meet a road of another surface (asphalt going on as earth, earth leaving a main
## road): {road index: [at start, at end]}, for the worn, dusty stretch either side of the change.
static func _transition(roads: Array, rs: Array) -> Dictionary:
	var ends := {}
	for i in roads.size():
		var p: PackedFloat32Array = roads[i]["p"]
		var n := p.size() / 3
		if n < 2:
			continue
		for at_end in [false, true]:
			var q := n - 1 if at_end else 0
			var key := Vector2i(roundi(p[q * 3] * 2.0), roundi(p[q * 3 + 2] * 2.0))
			if not ends.has(key):
				ends[key] = []
			ends[key].append([i, at_end])
	var out := {}
	for key in ends:
		var lst: Array = ends[key]
		for e in lst:
			for o in lst:
				if o[0] != e[0] and rs[o[0]] != rs[e[0]] and (rs[o[0]] == "" or rs[e[0]] == ""):
					if not out.has(e[0]):
						out[e[0]] = [false, false]
					out[e[0]][1 if e[1] else 0] = true
	return out


## Where two road pieces meet end to end with no junction surface over the place (a road going on as another
## way, a bend where the map splits a way), each ribbon would end square to itself: a wedge of bare ground open on
## the outside of the bend (a wheel drops into it) and the two ends overlapping on the inside. A gentle bend
## (up to 60°, about the same width) gets a mitred join: both ends on the bisector, the half-width stretched to
## keep the road's width, one shared edge, the paint going on through it. A sharper one, or a change of width, gets
## a round patch over the meeting (a small junction surface, solid like the road). Returns {"miter": {road index:
## {vertex: [tangent, scale]}}, "patches": [[centre, radius]]}.
static func _joins(roads: Array) -> Dictionary:
	if "--nojoins" in OS.get_cmdline_user_args():           # (testing: the roads as they were, for a before picture)
		return {"miter": {}, "patches": []}
	return _joins_core(roads)


static func _flat_len(p: PackedFloat32Array) -> float:
	var out := 0.0
	for i in p.size() / 3 - 1:
		out += Vector2(p[i * 3 + 3] - p[i * 3], p[i * 3 + 5] - p[i * 3 + 2]).length()
	return out


static func _joins_core(roads: Array) -> Dictionary:
	var ends := {}
	for i in roads.size():
		var r: Dictionary = roads[i]
		var p: PackedFloat32Array = r["p"]
		var n := p.size() / 3
		if n < 2:
			continue
		var fly: bool = r.get("fly", false) or (r.get("b", 0) and float(r["len"]) >= 250.0)
		for at_end in [false, true]:
			if float(r["c1"] if at_end else r["c0"]) > 0.0:
				continue                                         # (a junction surface covers this end)
			var e := Vector3(p[(n - 1) * 3], p[(n - 1) * 3 + 1], p[(n - 1) * 3 + 2]) if at_end else Vector3(p[0], p[1], p[2])
			var o := Vector3(p[(n - 2) * 3], p[(n - 2) * 3 + 1], p[(n - 2) * 3 + 2]) if at_end else Vector3(p[3], p[4], p[5])
			var key := Vector2i(roundi(e.x * 2.0), roundi(e.z * 2.0))
			if fly and not at_end and float(r["a0"]) > 0.05 or fly and at_end and float(r["a0"]) + _flat_len(p) < float(r["len"]) - 0.05:
				continue                                         # (cut at a tile's edge, up on the ramp)
			if not ends.has(key):
				ends[key] = []
			ends[key].append([i, at_end, Vector3(e.x - o.x, 0, e.z - o.z).normalized(), e])
	var miter := {}
	var patches: Array = []
	for key in ends:
		var lst: Array = ends[key]
		if lst.size() != 2 or lst[0][0] == lst[1][0]:
			continue
		var ra: Dictionary = roads[lst[0][0]]
		var rb: Dictionary = roads[lst[1][0]]
		var da: Vector3 = lst[0][2]
		var db: Vector3 = lst[1][2]
		var straight := -da.dot(db)                             # 1: straight on
		if straight > 0.99999:
			continue                                             # (straight on: the ends already meet)
		var lift: float = RANK.get(ra["c"], 0.02) + 0.06
		if straight >= 0.5 and absf(float(ra["w"]) - float(rb["w"])) < 0.6:
			var m := (da - db).normalized()                     # out of a, into b
			var sc := 1.0 / maxf(m.dot(da), 0.5)
			for e in [lst[0], lst[1]]:
				var ri: int = e[0]
				var rr: Dictionary = roads[ri]
				var nn: int = (rr["p"] as PackedFloat32Array).size() / 3
				var own_dir: Vector3 = m if bool(e[1]) == (e == lst[0]) else -m
				if not miter.has(ri):
					miter[ri] = {}
				miter[ri][nn - 1 if e[1] else 0] = [own_dir, sc]
		elif not (ra.get("fly", false) or rb.get("fly", false)):   # the two ends' edges and a disc round the joint, as one shape
			var c: Vector3 = lst[0][3]
			var rad := maxf(float(ra["w"]), float(rb["w"])) * 0.5 + 0.3
			var hull_pts := PackedVector2Array()
			for e in [lst[0], lst[1]]:
				var rr: Dictionary = roads[e[0]]
				var pp: PackedFloat32Array = rr["p"]
				var nn := pp.size() / 3
				var q0 := nn - 1 if e[1] else 0
				var q1 := nn - 2 if e[1] else 1
				var tt := Vector2(pp[q0 * 3] - pp[q1 * 3], pp[q0 * 3 + 2] - pp[q1 * 3 + 2]).normalized()
				var ll := Vector2(tt.y, -tt.x) * float(rr["w"]) * 0.5
				var ep := Vector2(pp[q0 * 3], pp[q0 * 3 + 2])
				hull_pts.append(ep + ll)
				hull_pts.append(ep - ll)
			for k in 20:
				hull_pts.append(Vector2(c.x, c.z) + Vector2(cos(TAU * k / 20.0), sin(TAU * k / 20.0)) * rad)
			patches.append([maxf(c.y, (lst[1][3] as Vector3).y) + lift + 0.01, Geometry2D.convex_hull(hull_pts), lst[0][0], lst[1][0]])
	return {"miter": miter, "patches": patches}


## Where the map has several roads on top of each other (each direction, slip lanes, a service lane mapped
## inside the main road), each would paint its own dashes and zebras: dots everywhere. A piece that mostly runs
## inside another, wider carriageway is marked "under" and leaves the painting to that road.
static func _mark_overlaps(roads: Array) -> void:
	for i in roads.size():
		var r: Dictionary = roads[i]
		if r.get("fly", false):
			continue
		var p: PackedFloat32Array = r["p"]
		var n := p.size() / 3
		if n < 2:
			continue
		var inside := 0
		for k in n:
			var q := Vector2(p[k * 3], p[k * 3 + 2])
			for j in roads.size():
				if j == i:
					continue
				var o: Dictionary = roads[j]
				if o.get("fly", false):
					continue                         # a flyover passes over, it does not cover
				var ow: float = o["w"]
				if r.has("edge") and o.has("edge") and _opposite(r, o):
					continue                         # the other carriageway of a divided road: side by side (divided.py)
				if ow < float(r["w"]) or (ow == float(r["w"]) and j > i):
					continue
				var op: PackedFloat32Array = o["p"]
				var hit := false
				for m in op.size() / 3 - 1:
					var a := Vector2(op[m * 3], op[m * 3 + 2])
					var b := Vector2(op[m * 3 + 3], op[m * 3 + 5])
					if q.distance_to(Geometry2D.get_closest_point_to_segment(q, a, b)) < ow * 0.5 - 0.3:
						hit = true
						break
				if hit:
					inside += 1
					break
		r["under"] = inside >= int(ceil(n * 0.4))


## Is a road between its points q and q + 1 laid less than four fifths as wide as it is (overlaps.py)?
static func _trimmed(r: Dictionary, q: int, half: float) -> bool:
	for i in [q, q + 1]:
		var full := half * 2.0
		if r.has("edge"):
			full = r["edge"][i].x + r["edge"][i].y
		if r["trim"][i].x + r["trim"][i].y < full * 0.8:
			return true
	return false


## Two one-way roads running against each other.
static func _opposite(r: Dictionary, o: Dictionary) -> bool:
	var a: PackedFloat32Array = r["p"]
	var b: PackedFloat32Array = o["p"]
	var na := a.size() - 3
	var nb := b.size() - 3
	return Vector2(a[na] - a[0], a[na + 2] - a[2]).dot(Vector2(b[nb] - b[0], b[nb + 2] - b[2])) < 0.0


const FLY_H := 8.6                         # flyover deck height above the road it crosses (~7 m clear)
const FLY_RAMP := 140.0                    # ramp length at each end


## The one place on the map where two flyovers cross (Gandhipuram): both decks were at one height and their walls ran
## across each other's lanes (the user, 2026-12-26: "correct these road"). The narrower goes over the other there:
## its length (which way it is) → [where along it, how much higher, level this far either side, the slopes' length].
const FLY_OVER := {1586: [1152.0, 7.4, 34.0, 170.0]}


static func _fly_elev(along: float, len: float) -> float:
	var over := 0.0
	if FLY_OVER.has(roundi(len)) and not "--oldfly" in OS.get_cmdline_user_args():
		var o: Array = FLY_OVER[roundi(len)]
		over = float(o[1]) * (1.0 - smoothstep(0.0, float(o[3]), absf(along - float(o[0])) - float(o[2])))
	return over + FLY_H * smoothstep(0.0, FLY_RAMP, along) * smoothstep(0.0, FLY_RAMP, len - along) \
		+ 0.045 * smoothstep(0.0, 4.0, along) * smoothstep(0.0, 4.0, len - along)   # (its foot stays just over a junction's
		                                                                          #  asphalt: its stop line and crossing lay under it)


## Long bridge ways in the city are flyovers (the map draws them over the road below): lift them up on
## ramps at each end, so the road and its paint are not drawn on top of the road beneath.
static func _raise_flyovers(roads: Array) -> void:
	for r in roads:
		if not r.get("b", 0) or float(r["len"]) < 250.0:
			continue
		var p: PackedFloat32Array = (r["p"] as PackedFloat32Array).duplicate()
		var along: float = r["a0"]
		var n := p.size() / 3
		var ground := PackedFloat32Array()
		for i in n:
			if i > 0:
				along += Vector2(p[i * 3] - p[i * 3 - 3], p[i * 3 + 2] - p[i * 3 - 1]).length()
			ground.append(p[i * 3 + 1])
			p[i * 3 + 1] += _fly_elev(along, float(r["len"]))
		r["p"] = p
		r["ground"] = ground
		r["fly"] = true


## The flyover (tools/flyover.py design): New-Jersey crash barriers along both edges, the girder deck with its
## sloped underside, reinforced-earth panel walls on the ramps, hammerhead piers every 30 m and double-arm
## lamps along the right-hand edge; barriers and piers are solid.
const NJ := [Vector2(0.0, 0.0), Vector2(0.0, 0.075), Vector2(0.05, 0.33), Vector2(0.18, 0.81), Vector2(0.2, 0.9),
	Vector2(0.38, 0.9), Vector2(0.38, 0.0)]
const PIER_CAP_TOP := 7.0                  # in flyover_pier.glb: ground 0, cap top 7 m, cap across 0.84 × 19.7 m
const PIER_DECK_W := 19.7


func _flyovers(roads: Array, out: Dictionary) -> void:
	var t := [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array(), PackedVector2Array(), PackedInt32Array()]
	var faces := PackedVector3Array()
	var barrier := Color(0.74, 0.74, 0.71)
	var girder := Color(0.55, 0.54, 0.51)
	var panel_a := Color(0.6, 0.58, 0.54)
	var segs := _road_segs(roads)                          # (the roads on the ground: no pier in them)
	var panel_b := Color(0.42, 0.41, 0.39)
	var fly_legs: Array = []                        # (the gates' legs: nobody stands, nothing's parked there)
	out["fly_legs"] = fly_legs
	var fly_ramps: Array = []                       # (the ramps' solid walls on the ground: [a, b, half width], kept clear)
	out["fly_ramps"] = fly_ramps
	var piers: Array = []
	var lamps2: Array = []
	var pools2: Array = []                          # (the light each flyover lamp throws on the deck: lamp_pool)
	var decks: Array = []                           # (the flyovers' own decks: [a, b, half width, road], for a crossing)
	for r in roads:
		if r.get("fly", false):
			var dp: PackedFloat32Array = r["p"]
			for i in dp.size() / 3 - 1:
				decks.append([Vector3(dp[i * 3], dp[i * 3 + 1], dp[i * 3 + 2]), Vector3(dp[i * 3 + 3], dp[i * 3 + 4], dp[i * 3 + 5]), float(r["w"]) * 0.5, r])
	for r in roads:
		if not r.get("fly", false):
			continue
		var p: PackedFloat32Array = r["p"]
		var g: PackedFloat32Array = r["ground"]
		var n := p.size() / 3
		var half: float = float(r["w"]) * 0.5
		var lift: float = RANK.get(r["c"], 0.02) + 0.06
		var hls := PackedFloat32Array()                # to its left and right edge at each point (divided.py: clear of the
		var hrs := PackedFloat32Array()                #  other carriageway and of the road alongside on the ground)
		var lefts := PackedVector3Array()              # the driver's left there, as _roads lays the deck
		for q in n:
			hls.append(r["edge"][q].y if r.has("edge") else half)
			hrs.append(r["edge"][q].x if r.has("edge") else half)
			var q0 := maxi(q - 1, 0) * 3
			var q1 := mini(q + 1, n - 1) * 3
			lefts.append(Vector3(p[q1 + 2] - p[q0 + 2], 0, p[q0] - p[q1]).normalized())
		var along: float = r["a0"]
		var next_pier := ceilf(along / 30.0) * 30.0
		var next_lamp := ceilf((along - 15.0) / 30.0) * 30.0 + 15.0
		for i in n - 1:
			var a := Vector3(p[i * 3], p[i * 3 + 1] + lift, p[i * 3 + 2])
			var b := Vector3(p[i * 3 + 3], p[i * 3 + 4] + lift, p[i * 3 + 5])
			var seg := Vector3(b.x - a.x, 0, b.z - a.z)
			var L := seg.length()
			if L < 0.05:
				continue
			var dir := seg / L
			var sd := Vector3(dir.z, 0, -dir.x)            # one side; the other is -sd
			var ea := a.y - lift - g[i]
			var eb := b.y - lift - g[i + 1]
			if minf(ea, eb) < 4.5 and maxf(ea, eb) > 0.25:  # (a car stood half in the wall: the user, 2026-12-27): its outline
				var la4 := a + lefts[i] * (hls[i] + 0.4)
				var lb4 := b + lefts[i + 1] * (hls[i + 1] + 0.4)
				var ra4 := a - lefts[i] * (hrs[i] + 0.4)
				var rb4 := b - lefts[i + 1] * (hrs[i + 1] + 0.4)
				fly_ramps.append(PackedVector2Array([Vector2(la4.x, la4.z), Vector2(lb4.x, lb4.z), Vector2(rb4.x, rb4.z), Vector2(ra4.x, ra4.z)]))
			for s in [1.0, -1.0]:
				var side: Vector3 = sd * s
				var na: Vector3 = lefts[i] * s
				var nb: Vector3 = lefts[i + 1] * s
				var ha: float = hls[i] if s > 0.0 else hrs[i]
				var hb: float = hls[i + 1] if s > 0.0 else hrs[i + 1]
				# barrier: the profile swept from the carriageway edge outwards
				for k in NJ.size() - 1:
					var p0: Vector2 = NJ[k]
					var p1: Vector2 = NJ[k + 1]
					var a0 := a + na * (ha + p0.x) + Vector3(0, p0.y, 0)
					var a1 := a + na * (ha + p1.x) + Vector3(0, p1.y, 0)
					var b0 := b + nb * (hb + p0.x) + Vector3(0, p0.y, 0)
					var b1 := b + nb * (hb + p1.x) + Vector3(0, p1.y, 0)
					var nrm := (b0 - a0).cross(a1 - a0).normalized()
					var out_way := -side + Vector3.UP * 0.01 if k < 4 else (Vector3.UP if k == 4 else side)
					if nrm.dot(out_way) < 0.0:             # (its flat top faced down: seen from above, one looked through
						nrm = -nrm                         #  the wall at the grass far below)
					_quad(t, a0, b0, b1, a1, nrm, barrier, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
				var ia := a + na * ha
				var ib := b + nb * hb
				faces.append_array([ia, ib, ib + Vector3(0, 0.9, 0), ia, ib + Vector3(0, 0.9, 0), ia + Vector3(0, 0.9, 0)])
				# between the two carriageways' decks: a concrete top from wall to wall, not a slot with grass at the bottom
				if s < 0.0 and r.has("edge") and not "--oldfly" in OS.get_cmdline_user_args():
					var wa := absf(r["edge"][i].z)              # (the half of the middle on this side)
					var wb := absf(r["edge"][i + 1].z)
					if maxf(wa, wb) > 0.38 and maxf(wa, wb) < 3.0:
						_quad(t, a + na * (ha + 0.36) + Vector3(0, 0.88, 0), b + nb * (hb + 0.36) + Vector3(0, 0.88, 0),
							b + nb * (hb + wb + 0.05) + Vector3(0, 0.88, 0), a + na * (ha + wa + 0.05) + Vector3(0, 0.88, 0), Vector3.UP, barrier,
							Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
				# outer face: girder edge in the air, a panel wall on the ramps
				var oa := a + na * (ha + 0.38)
				var ob := b + nb * (hb + 0.38)
				if ea > 2.5 and eb > 2.5:
					var fascia := girder if "--oldfly" in OS.get_cmdline_user_args() else Color(0.8, 0.79, 0.76)
					_quad(t, oa, ob, ob + Vector3(0, -0.56, 0), oa + Vector3(0, -0.56, 0), side, fascia,
						Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
					if not "--oldfly" in OS.get_cmdline_user_args():   # (the deck's edge: a pale precast fascia, a dark
						var dj := side * 0.012                   #  drip groove along its foot, the user 2026-12-27)
						_quad(t, oa + Vector3(0, -0.46, 0) + dj, ob + Vector3(0, -0.46, 0) + dj, ob + Vector3(0, -0.52, 0) + dj,
							oa + Vector3(0, -0.52, 0) + dj, side, Color(0.2, 0.19, 0.18), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
					var ua := a + na * (ha - 0.82) + Vector3(0, -1.6, 0)
					var ub := b + nb * (hb - 0.82) + Vector3(0, -1.6, 0)
					_quad(t, oa + Vector3(0, -0.56, 0), ob + Vector3(0, -0.56, 0), ub, ua, (side + Vector3.DOWN).normalized(), girder,
						Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
				else:
					var steps := maxi(1, int(L / 1.5))
					for q in steps:
						var f0 := float(q) / steps
						var f1 := float(q + 1) / steps
						var pa := oa.lerp(ob, f0)
						var pb := oa.lerp(ob, f1)
						var ga := lerpf(g[i], g[i + 1], f0) - 0.4
						var gb := lerpf(g[i], g[i + 1], f1) - 0.4
						if "--oldfly" in OS.get_cmdline_user_args():
							var col := panel_a if int((along + L * f0) / 1.5) % 3 != 0 else panel_b
							_quad(t, pa, pb, Vector3(pb.x, gb, pb.z), Vector3(pa.x, ga, pa.z), side, col,
								Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
							continue
						# the ramp's retaining wall finished as one is built (the user, 2026-12-27, "engineer the bridge
						# finishing good"): a pale coping band under the crash barrier standing a little proud, precast
						# panels in a grid of two shades below it, a darker plinth at the foot
						var colk := int((along + L * f0) / 1.5)
						if q == 0 and minf(ea, eb) > 1.8 and "--flyramplog" in OS.get_cmdline_user_args():
							print("FLYRAMP wall at %.1f,%.1f facing %.2f,%.2f height %.1f" % [pa.x, pa.z, side.x, side.z, pa.y - ga])
						var out4 := side * 0.05
						var cop := 0.38
						var plinth := 0.6
						_quad(t, pa + out4, pb + out4, pb + out4 + Vector3(0, -cop, 0), pa + out4 + Vector3(0, -cop, 0), side, Color(0.86, 0.85, 0.82),
							Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
						_quad(t, pa + out4 + Vector3(0, -cop, 0), pb + out4 + Vector3(0, -cop, 0), pb + Vector3(0, -cop, 0), pa + Vector3(0, -cop, 0),
							Vector3.DOWN, girder, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)   # (its drip edge)
						var ta := pa.y - cop
						var tb := pb.y - cop
						var la := ga + plinth
						var lb := gb + plinth
						var jd := (pb - pa).normalized() * 0.03        # (the joint at the panel column's start, top to plinth)
						_quad(t, Vector3(pa.x, ta, pa.z) - jd + side * 0.012, Vector3(pa.x, ta, pa.z) + jd + side * 0.012,
							Vector3(pa.x, la, pa.z) + jd + side * 0.012, Vector3(pa.x, la, pa.z) - jd + side * 0.012, side, Color(0.22, 0.21, 0.2),
							Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
						var row := 0
						while row < 12 and (ta - row * 1.5 > la + 0.02 or tb - row * 1.5 > lb + 0.02):
							var y0a := maxf(ta - row * 1.5, la)
							var y0b := maxf(tb - row * 1.5, lb)
							var y1a := maxf(ta - (row + 1) * 1.5, la)
							var y1b := maxf(tb - (row + 1) * 1.5, lb)
							var shade := Color(0.7, 0.68, 0.64) if (colk + row) % 2 == 0 else Color(0.56, 0.55, 0.52)
							_quad(t, Vector3(pa.x, y0a, pa.z), Vector3(pb.x, y0b, pb.z), Vector3(pb.x, y1b, pb.z), Vector3(pa.x, y1a, pa.z), side, shade,
								Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
							var j := side * 0.012                    # (the joint under the panel, a dark line)
							_quad(t, Vector3(pa.x, y1a + 0.03, pa.z) + j, Vector3(pb.x, y1b + 0.03, pb.z) + j, Vector3(pb.x, y1b - 0.03, pb.z) + j,
								Vector3(pa.x, y1a - 0.03, pa.z) + j, side, Color(0.22, 0.21, 0.2), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
							row += 1
						_quad(t, Vector3(pa.x, minf(la, pa.y), pa.z) + out4 * 0.6, Vector3(pb.x, minf(lb, pb.y), pb.z) + out4 * 0.6,
							Vector3(pb.x, gb, pb.z) + out4 * 0.6, Vector3(pa.x, ga, pa.z) + out4 * 0.6, side, Color(0.34, 0.33, 0.31),
							Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
					if minf(ea, eb) > 0.9 and not "--oldfly" in OS.get_cmdline_user_args():   # (solid, as it looks)
						var ba := Vector3(oa.x, g[i] - 0.4, oa.z)
						var bb := Vector3(ob.x, g[i + 1] - 0.4, ob.z)
						faces.append_array([oa, ob, bb, oa, bb, ba])
			if ea > 2.5 and eb > 2.5:                     # the flat soffit between the girder edges
				var ua := a + lefts[i] * (hls[i] - 0.82) + Vector3(0, -1.6, 0)
				var ub := b + lefts[i + 1] * (hls[i + 1] - 0.82) + Vector3(0, -1.6, 0)
				var va := a - lefts[i] * (hrs[i] - 0.82) + Vector3(0, -1.6, 0)
				var vb := b - lefts[i + 1] * (hrs[i + 1] - 0.82) + Vector3(0, -1.6, 0)
				_quad(t, ua, ub, vb, va, Vector3.DOWN, Color(1.0, 0.98, 0.94), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
			elif maxf(ea, eb) > 2.5 and not "--oldfly" in OS.get_cmdline_user_args():
				# where the open deck comes down onto the ramp: the wall across under it (it was open, one saw and rode
				# into the hollow ramp: the user, 2026-12-26, "complete bridge")
				var hi := i if ea > eb else i + 1
				var top := a if ea > eb else b
				var w0 := top + lefts[hi] * (hls[hi] + 0.38)
				var w1 := top - lefts[hi] * (hrs[hi] + 0.38)
				var g0 := Vector3(w0.x, g[hi] - 0.4, w0.z)
				var g1 := Vector3(w1.x, g[hi] - 0.4, w1.z)
				var face := dir * (-1.0 if ea > eb else 1.0)
				w0.y -= 0.1
				w1.y -= 0.1
				_quad(t, w0, w1, g1, g0, face, panel_a, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
				faces.append_array([w0, w1, g1, w0, g1, g0])
			# hammerhead piers and lamps
			var basis_x := dir
			var basis_z := dir.cross(Vector3.UP)
			while next_pier <= along + L:
				var f := (next_pier - along) / L
				var dl := lerpf(hls[i], hls[i + 1], f)
				var dr := lerpf(hrs[i], hrs[i + 1], f)
				var c := a.lerp(b, f) + sd * (dl - dr) * 0.5       # (under the middle of the deck)
				var e := lerpf(ea, eb, f)
				if e > 4.5:
					var off := _pier_clear(Vector2(c.x, c.z), Vector2(sd.x, sd.z), minf(dl, dr) - 1.6, segs)
					if off == INF:                         # (the whole width under the deck is road: a gate over it, a
						if not "--oldfly" in OS.get_cmdline_user_args():   #  leg beyond each side and a beam under the deck)
							_portal(t, faces, c, sd, dir, minf(dl, dr), e, lift, segs, girder, fly_legs)
						next_pier += 30.0
						continue
					c += sd * off
					if _deck_near(decks, r, c, 1.8) < -3.0:    # (it would stand through the flyover below)
						next_pier += 30.0
						continue
					var gy := c.y - lift - e
					var sy := (e + lift - 1.6) / PIER_CAP_TOP
					var sz := (dl + dr + 0.76) / PIER_DECK_W
					piers.append(Transform3D(Basis(basis_x, Vector3.UP * sy, basis_z * sz), Vector3(c.x, gy, c.z)))
					for k in 4:                            # column collision: a 1.9 m square
						var ang := k * PI * 0.5
						var q0 := Vector3(c.x, gy, c.z) + (basis_x * cos(ang) + basis_z * sin(ang)) * 0.95 * 1.41
						var q1 := Vector3(c.x, gy, c.z) + (basis_x * cos(ang + PI * 0.5) + basis_z * sin(ang + PI * 0.5)) * 0.95 * 1.41
						var top := Vector3(0, e - 1.6, 0)
						faces.append_array([q0, q1, q1 + top, q0, q1 + top, q0 + top])
				next_pier += 30.0
			while next_lamp <= along + L:
				var f := (next_lamp - along) / L
				var c := a.lerp(b, f)
				var right := Vector3(-dir.z, 0, dir.x)          # the driver's right: the median side of a divided road
				var lr := lerpf(hrs[i], hrs[i + 1], f)
				if _deck_near(decks, r, c + right * lr, 3.0) > 3.0:   # (under the flyover above: its post went up through it)
					pass
				elif not r.has("edge") or r["edge"][i].z == 0.0 or dir.x + dir.z * 0.01 > 0.0:   # (one row for the two carriageways)
					lamps2.append(Transform3D(Basis(basis_x, Vector3.UP, basis_z), c + right * (lr + 0.19) + Vector3(0, 0.9, 0)))
				pools2.append(Transform3D(Basis().scaled(Vector3(7.5, 1.0, 7.5)), c + right * (lr - 2.4) + Vector3(0, 0.12, 0)))   # (its light on the deck)
				next_lamp += 30.0
			along += L
	if (t[0] as PackedVector3Array).is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = t[0]
	arr[Mesh.ARRAY_NORMAL] = t[1]
	arr[Mesh.ARRAY_COLOR] = t[2]
	arr[Mesh.ARRAY_INDEX] = t[5]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	out["fly_mesh"] = m
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	out["fly_shape"] = shape
	for pair in [["fly_piers", piers, pier_mesh], ["fly_lamps", lamps2, fly_lamp_mesh], ["fly_pools", pools2, pool_mesh]]:
		var xs: Array = pair[1]
		if xs.is_empty() or pair[2] == null:
			continue
		var mm := _MM.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = pair[2]
		mm.instance_count = xs.size()
		for i in xs.size():
			mm.set_instance_transform(i, xs[i])
		out[pair[0]] = mm


## How much higher (+) or lower (−) another flyover's deck is where it passes over or under c, within `more` metres of
## its edge; 0 where none does.
static func _deck_near(decks: Array, r: Dictionary, c: Vector3, more: float) -> float:
	for d in decks:
		if is_same(d[3], r):
			continue
		var a := Vector2(d[0].x, d[0].z)
		var b := Vector2(d[1].x, d[1].z)
		var q := Vector2(c.x, c.z)
		var on := Geometry2D.get_closest_point_to_segment(q, a, b)
		if on.distance_to(q) < float(d[2]) + more:
			var y := lerpf(d[0].y, d[1].y, a.distance_to(on) / maxf(a.distance_to(b), 0.01))
			if absf(y - c.y) > 3.0:
				return y - c.y
	return 0.0


## Two-way main roads get a raised centre median, as on Indian city roads (trunk / primary, or 11 m and wider).
static func _has_median(r: Dictionary) -> bool:
	return int(r["o"]) == 0 and (r["c"] in ["trunk", "motorway", "primary"] or float(r["w"]) >= 11.0)


## Where other roads meet a divided road along its length, not only at its ends (the user, 2026-12-19: a turning,
## and the median ran straight across it): road index → [[point (x, z), how far round it stays open]]. A meeting
## is another road's end that is a junction (c0 / c1 set) near this road's line, or another road crossing it.
static func _median_gaps(roads: Array) -> Dictionary:
	var out := {}
	var segs: Array = []                                 # [road index, a, b] of every road, flat
	var ends: Array = []                                 # [road index, point, its half width]: roads that end at a junction
	for ri in roads.size():
		var r: Dictionary = roads[ri]
		var p: PackedFloat32Array = r["p"]
		var cnt := p.size() / 3
		if cnt < 2:
			continue
		var plen := 0.0
		for i in cnt - 1:
			var a := Vector2(p[i * 3], p[i * 3 + 2])
			var b := Vector2(p[i * 3 + 3], p[i * 3 + 5])
			segs.append([ri, a, b, p[i * 3 + 1], p[i * 3 + 4]])
			plen += a.distance_to(b)
		if float(r["c0"]) > 0.0 and float(r["a0"]) < 0.05:
			ends.append([ri, Vector2(p[0], p[2]), float(r["w"]) * 0.5, p[1]])
		if float(r["c1"]) > 0.0 and float(r["a0"]) + plen > float(r["len"]) - 0.05:
			ends.append([ri, Vector2(p[(cnt - 1) * 3], p[(cnt - 1) * 3 + 2]), float(r["w"]) * 0.5, p[(cnt - 1) * 3 + 1]])
	for ri in roads.size():
		var r: Dictionary = roads[ri]
		if not _has_median(r):
			continue
		var hw := float(r["w"]) * 0.5
		var list: Array = []
		for s in segs:
			if int(s[0]) != ri:
				continue
			var a: Vector2 = s[1]
			var b: Vector2 = s[2]
			var high := (float(s[3]) + float(s[4])) * 0.5    # (a road passing over or under this one does not meet it)
			for e in ends:                               # a road ending on this one (a side street, a T)
				if int(e[0]) == ri or absf(float(e[3]) - high) > 3.0:
					continue
				var q: Vector2 = e[1]
				if Geometry2D.get_closest_point_to_segment(q, a, b).distance_to(q) < hw + 2.0:
					list.append([q, float(e[2]) + 4.0])
			for o in segs:                               # a road crossing it
				if int(o[0]) == ri or _has_same_line(roads[int(o[0])], r):
					continue
				var x = Geometry2D.segment_intersects_segment(a, b, o[1], o[2])
				if x != null and absf((float(o[3]) + float(o[4])) * 0.5 - high) < 3.0:
					list.append([x as Vector2, float(roads[int(o[0])]["w"]) * 0.5 + 4.0])
		if not list.is_empty():
			out[ri] = list
	return out


## (two pieces of the same road, cut at a tile's edge: not a crossing)
static func _has_same_line(o: Dictionary, r: Dictionary) -> bool:
	return o["c"] == r["c"] and absf(float(o["len"]) - float(r["len"])) < 0.01 and absf(float(o["w"]) - float(r["w"])) < 0.01


## The city data's separator strips that would stand in a divided road's carriageway or its new median, taken out
## (made for narrower roads); one between the main road and a service lane, or in a wide gap, stays.
static func _clear_separators(walks: Array, roads: Array) -> Array:
	var segs: Array = []
	for r in roads:
		if not r.has("edge"):
			continue
		var p: PackedFloat32Array = r["p"]
		for i in p.size() / 3 - 1:
			if r.get("fly", false) and p[i * 3 + 1] - float(r["ground"][i]) > 4.0:
				continue                                     # (under a flyover's deck they may stand; in its ramp not)
			var a := Vector2(p[i * 3], p[i * 3 + 2])
			var b := Vector2(p[i * 3 + 3], p[i * 3 + 5])
			if a.distance_to(b) > 0.05:
				segs.append([a, b, r["edge"][i]])
	if segs.is_empty():
		return walks
	var out: Array = []
	for wk in walks:
		if not int(wk[0]) & 8:
			out.append(wk)
			continue
		var p: PackedFloat32Array = wk[2]
		var run := PackedFloat32Array()
		for i in p.size() / 3:
			var q := Vector2(p[i * 3], p[i * 3 + 2])
			var hit := false
			for s in segs:
				var a: Vector2 = s[0]
				var ab: Vector2 = (s[1] as Vector2) - a
				var L := ab.length()
				ab /= L
				var al := (q - a).dot(ab)
				if al < -0.5 or al > L + 0.5:
					continue
				var la := (q - a).dot(Vector2(-ab.y, ab.x))   # + the driver's right
				if la > -(s[2] as Vector3).y - 0.2 and la < (s[2] as Vector3).x + absf((s[2] as Vector3).z) * 2.0 + 0.2:
					hit = true
					break
			if not hit:
				run.append_array([p[i * 3], p[i * 3 + 1], p[i * 3 + 2]])
			if (hit or i == p.size() / 3 - 1) and not run.is_empty():
				if run.size() >= 6:
					var w2: Array = (wk as Array).duplicate()
					w2[2] = run
					out.append(w2)
				run = PackedFloat32Array()
	return out


const PORTAL_CLEAR := 5.0                             # m under a gate's beam at least: a lorry's height and some

## A gate under a flyover whose whole width is road: a leg on the first clear ground beyond each edge of the deck (9 m
## out at most), a beam across under the girder. None where a road crosses there as well.
func _portal(t: Array, faces: PackedVector3Array, c: Vector3, sd: Vector3, dir: Vector3, half: float, e: float, lift: float,
		segs: Array, col: Color, legs_out: Array) -> void:
	var legs: Array = []
	for s in [1.0, -1.0]:
		var o := half - 0.5
		while o <= half + 9.0 and _on_road(c.x + sd.x * o * s, c.z + sd.z * o * s, segs, 1.0):
			o += 0.5
		if o > half + 9.0:
			return
		legs.append(c + sd * o * s)
	var gy := c.y - lift - e
	var under := c.y - 1.6                                # (the girder's soffit)
	var floor_y := gy                                     # (the highest road under the beam, end to end: the ground at the
	var span: Vector3 = legs[1] - legs[0]                 #  deck's middle wasn't it, the road below runs up a ramp)
	for k in int(span.length()) + 1:
		var q: Vector3 = legs[0] + span * (float(k) / maxf(span.length(), 1.0))
		floor_y = maxf(floor_y, _road_y(q.x, q.z, segs))
	if "--portallog" in OS.get_cmdline_user_args():
		print("PORTAL %s at %.0f, %.0f: %.1f m under the beam" % ["skipped" if (under - 1.2) - floor_y < PORTAL_CLEAR else "built",
			c.x, c.z, (under - 1.2) - floor_y])
	if (under - 1.2) - floor_y < PORTAL_CLEAR:            # (its beam over the road too low: no gate there. A car ran
		return                                            #  into one at car height, the user 2026-12-26)
	for l in legs:
		legs_out.append(Vector2(l.x, l.z))
	for l in legs:
		_solid_box(t, faces, Vector3(l.x, (gy - 0.4 + under) * 0.5, l.z), dir * 0.7, sd * 0.55, (under - gy + 0.4) * 0.5, col)
	var m: Vector3 = (legs[0] + legs[1]) * 0.5
	var L: float = (legs[0] as Vector3).distance_to(legs[1]) * 0.5 + 0.7
	_solid_box(t, faces, Vector3(m.x, under - 0.6, m.z), dir * 0.8, sd * L, 0.6, col)


## The height of the road at (x, z), the highest one there (-INF: none).
static func _road_y(x: float, z: float, segs: Array) -> float:
	var q := Vector2(x, z)
	var best := -INF
	for sg in segs:
		var a: Vector3 = sg[0]
		var b: Vector3 = sg[1]
		var r: float = float(sg[2])
		if q.x < minf(a.x, b.x) - r or q.x > maxf(a.x, b.x) + r or q.y < minf(a.z, b.z) - r or q.y > maxf(a.z, b.z) + r:
			continue
		var a2 := Vector2(a.x, a.z)
		var d := Vector2(b.x, b.z) - a2
		var t := clampf((q - a2).dot(d) / maxf(d.length_squared(), 0.0001), 0.0, 1.0)
		if q.distance_to(a2 + d * t) < r:
			best = maxf(best, lerpf(a.y, b.y, t))
	return best


## Is this where a leg of a flyover's gate stands, or in (or within a car's width of) a flyover's ramp walls?
static func _by_leg(out: Dictionary, x: float, z: float) -> bool:
	for l in out.get("fly_legs", []):
		if (l as Vector2).distance_squared_to(Vector2(x, z)) < 2.6:
			return true
	if "--oldfly" in OS.get_cmdline_user_args():
		return false
	return _in_ramp(out, Vector2(x, z), 1.6) >= 0.0


## How far inside a flyover ramp's outline (with a margin round it) this point is, or -1 when it isn't.
static func _in_ramp(out: Dictionary, q: Vector2, margin: float) -> float:
	for rp in out.get("fly_ramps", []):
		var poly: PackedVector2Array = rp
		var inside := Geometry2D.is_point_in_polygon(q, poly)
		var d := INF
		for e in 4:
			d = minf(d, q.distance_to(Geometry2D.get_closest_point_to_segment(q, poly[e], poly[(e + 1) % 4])))
		if inside or d < margin:
			return d + margin if inside else margin - d
	return -1.0


## A solid block: its middle, half its two level sides, half its height.
func _solid_box(t: Array, faces: PackedVector3Array, m: Vector3, u: Vector3, v: Vector3, h: float, col: Color) -> void:
	var up := Vector3.UP * h
	for f in [[u, v, up], [-u, v, up], [v, u, up], [-v, u, up], [up, u, v], [-up, u, v]]:
		var o: Vector3 = m + f[0]
		var a: Vector3 = o - f[1] - f[2]
		var b: Vector3 = o + f[1] - f[2]
		var d: Vector3 = o + f[1] + f[2]
		var e2: Vector3 = o - f[1] + f[2]
		_quad(t, a, b, d, e2, (f[0] as Vector3).normalized(), col, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		faces.append_array([a, b, d, a, d, e2])


## How far to the side of the deck's middle a flyover's pier goes so as not to stand in a carriageway below: 0 where
## it's clear, else the nearest clear place still under the deck; INF: none.
static func _pier_clear(c: Vector2, side: Vector2, most: float, segs: Array) -> float:
	var o := 0.0
	while o <= most:
		for s in [1.0, -1.0]:
			var q: Vector2 = c + side * o * float(s)
			if not _on_road(q.x, q.y, segs, 1.1):
				return o * float(s)
		o += 0.5
	return INF


## The median: 1.2 m wide, 0.25 m high, kerbs painted black and yellow, a planted top; it stops short of each
## junction (the way's clear zones) so traffic can turn; solid to drive into.
static var _gap_n := 0                                 # (median pieces left open at mid-way junctions: --mediangaps prints it)
func _medians(roads: Array, out: Dictionary) -> void:
	var t := [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array(), PackedVector2Array(), PackedInt32Array()]
	var faces := PackedVector3Array()
	var plants: Array = []
	var black := Color(0.06, 0.06, 0.06)
	var yellow := Color(0.85, 0.66, 0.08)
	var soil := Color(0.3, 0.22, 0.15)
	var gaps := _median_gaps(roads)
	var jtris: Array = out.get("junc_tris", []) if not "--oldmedians" in OS.get_cmdline_user_args() else []
	for ri in roads.size():
		var r: Dictionary = roads[ri]
		if r.has("edge") and not r.get("fly", false):
			_half_median(r, t, faces, plants, jtris)
			continue
		if not _has_median(r):
			continue
		var open_at: Array = gaps.get(ri, [])
		var p: PackedFloat32Array = r["p"]
		var cnt := p.size() / 3
		if cnt < 2:
			continue
		var lift: float = RANK.get(r["c"], 0.02) + 0.06
		var hw := 0.6
		var hh := 0.25
		var along: float = r["a0"]
		var L: float = r["len"]
		var c0: float = r["c0"] + 3.0 if r["c0"] > 0.0 else 0.0
		var c1: float = r["c1"] + 3.0 if r["c1"] > 0.0 else 0.0
		for i in cnt - 1:
			var a := Vector3(p[i * 3], p[i * 3 + 1] + lift, p[i * 3 + 2])
			var b := Vector3(p[i * 3 + 3], p[i * 3 + 4] + lift, p[i * 3 + 5])
			var seg := Vector3(b.x - a.x, 0, b.z - a.z)
			var sl := seg.length()
			if sl < 0.05:
				continue
			var a0 := along
			along += Vector3(b - a).length()
			if a0 < c0 or along > L - c1:                    # leave the junction open
				continue
			if r.has("trim") and _trimmed(r, i, float(r["w"]) * 0.5):   # (its middle isn't one there: inside another road)
				continue
			var shut := false                                # (a side road joining or crossing mid-way: open there too)
			for g in open_at:
				var gp: Vector2 = g[0]
				if Geometry2D.get_closest_point_to_segment(gp, Vector2(a.x, a.z), Vector2(b.x, b.z)).distance_to(gp) < float(g[1]):
					shut = true
					break
			var above: bool = r.get("fly", false) and a.y - lift - float(r["ground"][i]) > 3.0   # (a flyover, over the junction)
			if not shut and not above and _in_junction((a.x + b.x) * 0.5, (a.z + b.z) * 0.5, jtris):   # (none out in a junction)
				shut = true
			if shut:
				_gap_n += 1
				continue
			var sd := Vector3(seg.z, 0, -seg.x) / sl * hw
			var up := Vector3(0, hh, 0)
			var col := black if int(a0 / 1.0) % 2 == 0 else yellow
			_quad(t, a + sd + up, b + sd + up, b - sd + up, a - sd + up, Vector3.UP, soil, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
			for side in [sd, -sd]:
				var nrm: Vector3 = side.normalized()
				_quad(t, a + side - Vector3(0, 0.05, 0), b + side - Vector3(0, 0.05, 0), b + side + up, a + side + up, nrm, col,
					Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
				faces.append_array([a + side, b + side, b + side + up, a + side, b + side + up, a + side + up])
			faces.append_array([a + sd + up, b + sd + up, b - sd + up, a + sd + up, b - sd + up, a - sd + up])
			if "--oldmedian" in OS.get_cmdline_user_args():
				if int(a0 / 3.0) != int(along / 3.0):
					plants.append(Transform3D(Basis(Vector3.UP, a0).scaled(Vector3.ONE * 0.28), (a + b) * 0.5 + up - Vector3(0, 0.08, 0)))
			else:                                            # a planted hedge along the top: a bush every 1.4 m of a few
				var k0 := int(a0 / 1.4)                      #  sizes, fuller and wider than tall (the user, 2026-12-27: the
				var k1 := int(along / 1.4)                   #  lone small ones read as green rocks)
				for k in range(k0, k1):
					var fk := (float(k) * 1.4 - a0) / maxf(along - a0, 0.01)
					var h01 := fposmod(sin(float(k) * 12.9898) * 43758.5453, 1.0)
					var sc := 0.62 + 0.18 * h01
					plants.append(Transform3D(Basis(Vector3.UP, float(k) * 2.4).scaled(Vector3(sc * 1.25, sc, sc * 1.25)),
						a.lerp(b, clampf(fk, 0.0, 1.0)) + up + Vector3(0, 0.06, 0)))
		# end caps where the median stops
	if (t[0] as PackedVector3Array).is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = t[0]
	arr[Mesh.ARRAY_NORMAL] = t[1]
	arr[Mesh.ARRAY_COLOR] = t[2]
	arr[Mesh.ARRAY_INDEX] = t[5]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	out["median_mesh"] = m
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	out["median_shape"] = shape
	if not plants.is_empty() and shrub_mesh:
		var mm := _MM.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = shrub_mesh
		mm.instance_count = plants.size()
		for i in plants.size():
			mm.set_instance_transform(i, plants[i])
		out["median_plants"] = mm


## A divided road's own half of the median between its two carriageways (tools/citygen/divided.py): the kerb on its
## side, the planted top as far as the middle, an end where it stops for a junction. The other half is the other road's.
func _half_median(r: Dictionary, t: Array, faces: PackedVector3Array, plants: Array, jtris: Array) -> void:
	var p: PackedFloat32Array = r["p"]
	var ed: PackedVector3Array = r["edge"]
	var cnt := ed.size()
	var lift: float = RANK.get(r["c"], 0.02) + 0.06
	var up := Vector3(0, 0.25, 0)
	var dn := Vector3(0, 0.05, 0)
	var black := Color(0.06, 0.06, 0.06)
	var yellow := Color(0.85, 0.66, 0.08)
	var soil := Color(0.3, 0.22, 0.15)
	var z := Vector2.ZERO
	var kerb: PackedVector3Array = []
	var mid: PackedVector3Array = []
	for q in cnt:
		var at := Vector3(p[q * 3], p[q * 3 + 1] + lift, p[q * 3 + 2])
		var a := maxi(q - 1, 0) * 3
		var b := mini(q + 1, cnt - 1) * 3
		var rt := Vector3(p[a + 2] - p[b + 2], 0, p[b] - p[a]).normalized()   # the driver's right
		kerb.append(at + rt * ed[q].x)
		mid.append(at + rt * (ed[q].x + absf(ed[q].z) + 0.15))
	var shut := []                                            # (out in a junction's asphalt: none there, the user
	for q in cnt - 1:                                         #  2026-12-24, "plants are in the middle" of the road)
		var mm := (mid[q] + mid[q + 1]) * 0.5
		shut.append(ed[q].z < 0.3 or ed[q + 1].z < 0.3 or _in_junction(mm.x, mm.z, jtris))
	var along: float = r["a0"]
	for q in cnt - 1:
		var a0 := along
		along += Vector2(p[q * 3 + 3] - p[q * 3], p[q * 3 + 5] - p[q * 3 + 2]).length()
		if shut[q] or along - a0 < 0.05:
			continue
		var ka := kerb[q]
		var kb := kerb[q + 1]
		var ma := mid[q]
		var mb := mid[q + 1]
		var side := (ka - ma).normalized()
		_quad(t, ka + up, kb + up, mb + up, ma + up, Vector3.UP, soil, z, z, z, z, z)
		faces.append_array([ka + up, kb + up, mb + up, ka + up, mb + up, ma + up, ka, kb, kb + up, ka, kb + up, ka + up])
		var steps := maxi(1, roundi(along - a0))             # (the kerb painted by the metre)
		for i in steps:
			var c0 := ka.lerp(kb, float(i) / steps)
			var c1 := ka.lerp(kb, float(i + 1) / steps)
			_quad(t, c0 - dn, c1 - dn, c1 + up, c0 + up, side, black if (int(a0) + i) % 2 == 0 else yellow, z, z, z, z, z)
		var fw := (kb - ka).normalized()
		if q == 0 and a0 < 0.05 or q > 0 and shut[q - 1]:
			_quad(t, ka - dn, ma - dn, ma + up, ka + up, -fw, yellow, z, z, z, z, z)
			faces.append_array([ka, ma, ma + up, ka, ma + up, ka + up])
		if q == cnt - 2 and along > float(r["len"]) - 0.05 or q < cnt - 2 and shut[q + 1]:
			_quad(t, kb - dn, mb - dn, mb + up, kb + up, fw, yellow, z, z, z, z, z)
			faces.append_array([kb, mb, mb + up, kb, mb + up, kb + up])
		if fw.x + fw.z * 0.01 > 0.0:                          # (the shrubs, every 3 m down the middle: one road plants them)
			var old_m := "--oldmedian" in OS.get_cmdline_user_args()
			var gap := 3.0 if old_m else 1.4                     # (a fuller hedge, bushes of a few sizes: the user
			for i in range(ceili(a0 / gap), ceili(along / gap)):  #  2026-12-27, the lone small ones read as rocks)
				var f := (i * gap - a0) / (along - a0)
				var pl := ma.lerp(mb, f)
				if _in_junction(pl.x, pl.z, jtris):                 # (a long piece reaching out into one)
					continue
				var h01 := fposmod(sin(float(i) * 12.9898) * 43758.5453, 1.0)
				var sc := 0.62 + 0.18 * h01
				var sv := Vector3.ONE * 0.28 if old_m else Vector3(sc * 1.25, sc, sc * 1.25)
				plants.append(Transform3D(Basis(Vector3.UP, i * 1.7).scaled(sv), pl + up - Vector3(0, 0.08 if old_m else -0.06, 0)))


## Facade blocks for every footprint (into "near" or, for designed buildings, "far"), designed buildings as
## MultiMeshes per variant, one concave collision shape for all of them.
func _buildings(blds: Array, out: Dictionary) -> void:
	var near := [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array(), PackedVector2Array(), PackedInt32Array()]
	var far := [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array(), PackedVector2Array(), PackedInt32Array()]
	var faces := PackedVector3Array()
	var kits := {}
	var info: Array = []                             # [outline, centre, floors, shop, base, variant]: for doors (CityDoors)
	for b in blds:
		var floors: int = b[0]
		var shop := 1.0 if (int(b[1]) & 1) else 0.0
		var col: Color = b[2]
		var rnd: float = b[3]
		var base: float = b[4]
		var variant: int = b[5]
		var kd: PackedFloat32Array = b[6]
		var xz: PackedFloat32Array = b[7]
		var n := xz.size() / 2
		var poly := PackedVector2Array()
		var centre := Vector2.ZERO
		for i in n:
			poly.append(Vector2(xz[i * 2], xz[i * 2 + 1]))
			centre += poly[i]
		centre /= n
		if _landmark_lot(centre) or _in_clear(poly):
			continue                                     # a landmark of its own stands here (_landmarks)
		var designed := variant >= 0 and variant < kit_meshes.size() and kit_meshes[variant] != null
		var t: Array = far if designed else near
		var roof_y := base + 0.3 + floors * FLOOR
		var top := roof_y + 0.6
		var xf := Transform3D()
		if designed:
			# the far stand-in and the collision follow the placed design, not the raw OSM outline
			var nz0 := Vector3(kd[3], 0, kd[4])
			var nx0 := Vector3(nz0.z, 0, -nz0.x)
			xf = Transform3D(Basis(nx0 * kd[5], Vector3.UP, nz0 * kd[6]), Vector3(kd[0], kd[1], kd[2]))
			var bx: AABB = kit_boxes[variant]
			poly = PackedVector2Array()
			for c2 in [Vector2(bx.position.x, bx.position.z), Vector2(bx.end.x, bx.position.z), Vector2(bx.end.x, bx.end.z),
					Vector2(bx.position.x, bx.end.z)]:
				var w3 := xf * Vector3(c2.x, 0, c2.y)
				poly.append(Vector2(w3.x, w3.z))
			n = 4
			centre = (poly[0] + poly[2]) * 0.5
			top = kd[1] + bx.end.y * 0.92
			roof_y = top
		info.append([poly, centre, floors, shop > 0.5, base, variant])
		var along := 0.0
		for i in n:
			var p0 := poly[i]
			var p1 := poly[(i + 1) % n]
			var e := p1 - p0
			var el := e.length()
			if el < 0.05:
				continue
			var nrm := Vector3(e.y, 0, -e.x).normalized()
			if Vector2(nrm.x, nrm.z).dot((p0 + p1) * 0.5 - centre) < 0.0:
				nrm = -nrm
			var a := Vector3(p0.x, base - 0.5, p0.y)
			var bb := Vector3(p1.x, base - 0.5, p1.y)
			var cc := Vector3(p1.x, top, p1.y)
			var d := Vector3(p0.x, top, p0.y)
			_quad(t, a, bb, cc, d, nrm, Color(col.r, col.g, col.b, 1.0), Vector2(along, -0.5), Vector2(along + el, -0.5),
				Vector2(along + el, top - base), Vector2(along, top - base), Vector2(rnd, shop))
			faces.append_array([a, bb, cc, a, cc, d])
			along += el
		var tris := Geometry2D.triangulate_polygon(poly)
		for q in range(0, tris.size(), 3):
			_tri(t, Vector3(poly[tris[q]].x, roof_y, poly[tris[q]].y), Vector3(poly[tris[q + 1]].x, roof_y, poly[tris[q + 1]].y),
				Vector3(poly[tris[q + 2]].x, roof_y, poly[tris[q + 2]].y), Color(0.55, 0.54, 0.52, 0.0))
		if designed:
			# grouped per variant and per 64 m cell, so each group gets its own distance LOD and culling
			var gk := Vector3i(variant, floori(kd[0] / BLD_CELL), floori(kd[2] / BLD_CELL))
			if not kits.has(gk):
				kits[gk] = []
			kits[gk].append(xf)
	out["bldinfo"] = info
	for pair in [["near_mesh", near], ["far_mesh", far]]:
		var t: Array = pair[1]
		if (t[0] as PackedVector3Array).is_empty():
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = t[0]
		arr[Mesh.ARRAY_NORMAL] = t[1]
		arr[Mesh.ARRAY_COLOR] = t[2]
		arr[Mesh.ARRAY_TEX_UV] = t[3]
		arr[Mesh.ARRAY_TEX_UV2] = t[4]
		arr[Mesh.ARRAY_INDEX] = t[5]
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out[pair[0]] = m
	var mms: Array = []
	for gk in kits:
		var variant: int = gk.x
		var xs: Array = kits[gk]
		for lod in 2:                              # 0 the full design (near), 1 its far version
			var m: Mesh = kit_meshes[variant] if lod == 0 else kit_far_meshes[variant]
			if m == null:
				continue
			var mm := _MM.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = m
			mm.instance_count = xs.size()
			for i in xs.size():
				mm.set_instance_transform(i, xs[i])
			mms.append([mm, lod])
	out["kits"] = mms
	if not faces.is_empty():
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		out["building_shape"] = shape
	out["n_blds"] = blds.size()
	out["n_kit"] = kits.values().reduce(func(acc, a): return acc + a.size(), 0)


## The tile's ground height at x, z (g = [tile key, n, heights, step, tile size]): the same two triangles per cell as
## _ground (held at the tile's edge for points just over it).
static func _ground_at(g: Array, x: float, z: float) -> float:
	var k: Vector2i = g[0]
	var n: int = g[1]
	var h: PackedFloat32Array = g[2]
	var st: float = g[3]
	var fx := clampf((x - k.x * float(g[4])) / st, 0.0, n - 1.0)
	var fz := clampf((z - k.y * float(g[4])) / st, 0.0, n - 1.0)
	var j := clampi(int(floor(fx)), 0, n - 2)
	var i := clampi(int(floor(fz)), 0, n - 2)
	var u := fx - j
	var v := fz - i
	if u + v <= 1.0:
		return h[i * n + j] + (h[i * n + j + 1] - h[i * n + j]) * u + (h[(i + 1) * n + j] - h[i * n + j]) * v
	var h11 := h[(i + 1) * n + j + 1]
	return h11 + (h[(i + 1) * n + j] - h11) * (1.0 - u) + (h[i * n + j + 1] - h11) * (1.0 - v)


## Where a face hanging from p (a footpath's back, a strip's end) stops: in the ground below it, however far down
## the land lies (roads on banks stand metres over it), and at least 0.3 m down.
static func _down(g: Array, p: Vector3) -> Vector3:
	return Vector3(p.x, minf(p.y - 0.3, _ground_at(g, p.x, p.z) - 0.15), p.z)


## Streets without a footpath (docs/COIMBATORE_STREETS.md): colony — a 0.5 m concrete edge strip flush with the
## road and a slab-covered drain behind it; old town — an open drain channel at the road edge with slab bridges;
## industrial and outskirts — a gravel shoulder. The strip data sits at footpath height, at least 0.15 above the road
## and 0.05 above the ground; the edges sit 0.04 below that: just over the road's surface (lifted 0.09) and never
## under the ground (it covered them: a strip of bare earth between the road and the houses). Where the ground
## stands higher, a face drops from the strip's road edge to the road.
func _street_edge(kb: Array, faces: PackedVector3Array, a: Vector3, b: Vector3, ra: Vector3, rb: Vector3, hw: float,
		styp: int, along: float, L: float, g: Array) -> void:
	var dn := Vector3(0, -0.04, 0)
	var e0 := a + ra * (hw + 0.2) + dn
	var e1 := b + rb * (hw + 0.2) + dn
	var concrete := Color(0.7, 0.69, 0.66)
	var slab := Color(0.56, 0.55, 0.52)
	var dark := Color(0.04, 0.04, 0.035)
	var gravel := Color(0.55, 0.42, 0.32)
	var rd := (ra + rb).normalized()
	_quad(kb, e1, e0, e0 + Vector3(0, -0.6, 0), e1 + Vector3(0, -0.6, 0), rd,
		concrete if styp == 4 else (slab if styp == 5 else gravel), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	if styp == 4:
		var s0 := e0 - ra * 0.5
		var s1 := e1 - rb * 0.5
		_quad(kb, e0, e1, s1, s0, Vector3.UP, concrete, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		var d0 := s0 - ra * 0.75 + Vector3(0, 0.02, 0)
		var d1 := s1 - rb * 0.75 + Vector3(0, 0.02, 0)
		_quad(kb, s0 + Vector3(0, 0.02, 0), s1 + Vector3(0, 0.02, 0), d1, d0, Vector3.UP, slab,
			Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		_quad(kb, d0, d1, _down(g, d1), _down(g, d0), -ra, slab, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		faces.append_array([e0, e1, d1, e0, d1, d0])
		_apron(kb, faces, g, d0, d1, -ra, -rb, EARTH)
	elif styp == 5:
		var w := 0.45
		var low := Vector3(0, -0.35, 0)
		var o0 := e0 - ra * w
		var o1 := e1 - rb * w
		_quad(kb, e0 + low, e1 + low, o1 + low, o0 + low, Vector3.UP, dark, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		_quad(kb, e0, e1, e1 + low, e0 + low, -ra, slab, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		_quad(kb, o1, o0, o0 + low, o1 + low, ra, slab, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		_quad(kb, o0, o1, o1 - rb * 0.6, o0 - ra * 0.6, Vector3.UP, concrete, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		_quad(kb, o0 - ra * 0.6, o1 - rb * 0.6, _down(g, o1 - rb * 0.6), _down(g, o0 - ra * 0.6), -rd, slab,
			Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		if int(along / 5.0) != int((along + L) / 5.0):                     # a slab bridge to the doors
			var mid := e0.lerp(e1, 0.5) + Vector3(0, 0.02, 0)
			var dd := (e1 - e0).normalized()
			_quad(kb, mid - dd * 0.5, mid + dd * 0.5, mid + dd * 0.5 - ra * (w + 0.1), mid - dd * 0.5 - ra * (w + 0.1),
				Vector3.UP, concrete, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		faces.append_array([e0 + low, e1 + low, o1 + low, e0 + low, o1 + low, o0 + low])
	else:
		var w2 := 1.6 if styp == 6 else 1.2
		var g0 := e0 - ra * w2 + Vector3(0, -0.03, 0)
		var g1 := e1 - rb * w2 + Vector3(0, -0.03, 0)
		_quad(kb, e0, e1, g1, g0, Vector3.UP, gravel, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		_quad(kb, g0, g1, _down(g, g1), _down(g, g0), -rd, gravel, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		faces.append_array([e0, e1, g1, e0, g1, g0])
		_apron(kb, faces, g, g0, g1, -ra, -rb, EARTH)


const EARTH := Color(0.42, 0.36, 0.27)


## A bank from an edge (p0–p1, a footpath's back, a strip's end) down or up to the ground beyond it, out along
## o0/o1, no steeper than about 30° (a person walks it; a slot behind a raised footpath trapped him), a low one no
## more than 15° (a tired scooter pulls up it from a stop: the user, 2026-12-24, "can't able to ride to road from
## land"), part of the collision, and never out over a road's or a junction's asphalt (it lay on it like a slab).
## Its width follows the drop (0.3–2.5 m); "lift" keeps its low end that far above the drawn ground
## (a junction ramp ends at the road, a touch over the ground there).
func _apron(kb: Array, faces: PackedVector3Array, g: Array, p0: Vector3, p1: Vector3, o0: Vector3, o1: Vector3,
		col: Color, lift := 0.02) -> void:
	var q := []
	for e in [[p0, o0], [p1, o1]]:
		var p: Vector3 = e[0]
		var o: Vector3 = (e[1] as Vector3).normalized()
		var probe := p + o * 1.0
		var drop := p.y - (_ground_at(g, probe.x, probe.z) + lift)
		var w := clampf(absf(drop) / (0.55 if absf(drop) > 0.45 or _oldbanks else 0.27), 0.3, 2.5)
		if g.size() > 5 and not _oldbanks:
			while w > 0.0 and _on_asphalt(p + o * w, g):
				w -= 0.25
			w = maxf(w, 0.0)
		var end := p + o * w
		end.y = _ground_at(g, end.x, end.z) + lift
		q.append(end)
	if absf(p0.y - q[0].y) < 0.04 and absf(p1.y - q[1].y) < 0.04:
		return                                          # (level with the ground already)
	if p0.distance_squared_to(q[0]) < 0.01 or p1.distance_squared_to(q[1]) < 0.01:
		return                                          # (no room for one before the asphalt)
	_quad(kb, p0, p1, q[1], q[0], Vector3.UP, col, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	faces.append_array([p0, p1, q[1], p0, q[1], q[0]])


## Is p over asphalt? (g: a tile's ground, then its asphalt in cells of 8 m, _asphalt_cells)
static func _on_asphalt(p: Vector3, g: Array) -> bool:
	var c: Array = (g[5] as Dictionary).get(Vector2i(floori(p.x / 8.0), floori(p.z / 8.0)), [])
	if c.is_empty():
		return false
	var q := Vector2(p.x, p.z)
	for sg in c[0]:                                       # (its ends square, as it's laid: _on_road rounds them)
		var s0 := Vector2(sg[0].x, sg[0].z)
		var e := Vector2(sg[1].x, sg[1].z) - s0
		var ln := e.length()
		if ln < 0.01:
			continue
		var t := (q - s0).dot(e) / ln
		if t > -0.02 and t < ln + 0.02 and absf((q - s0).cross(e)) / ln < float(sg[2]) + 0.02:
			return true
	return _in_junction(p.x, p.z, c[1])


## A tile's asphalt by cells of 8 m: cell → [road pieces, junction triangles] that reach into it.
static func _asphalt_cells(segs: Array, tris: Array) -> Dictionary:
	var out := {}
	for i in segs.size() + tris.size():
		var r: Rect2
		var tri := i >= segs.size()
		if tri:
			var t: PackedVector2Array = tris[i - segs.size()]
			r = Rect2(t[0], Vector2.ZERO).expand(t[1]).expand(t[2])
		else:
			var s: Array = segs[i]
			r = Rect2(Vector2(s[0].x, s[0].z), Vector2.ZERO).expand(Vector2(s[1].x, s[1].z)).grow(float(s[2]) + 0.1)
		for x in range(floori(r.position.x / 8.0), floori(r.end.x / 8.0) + 1):
			for z in range(floori(r.position.y / 8.0), floori(r.end.y / 8.0) + 1):
				var k := Vector2i(x, z)
				if not out.has(k):
					out[k] = [[], []]
				out[k][1 if tri else 0].append(tris[i - segs.size()] if tri else segs[i])
	return out


static var _oldbanks := "--oldbanks" in OS.get_cmdline_user_args()   # (testing: as before 2026-12-24)


## Where a road simply stops and a footpath runs up beside it, the footpath goes on across the end of it (it stopped too,
## and the asphalt ended square against the grass: the user, 2026-12-24, by Raghavan's gate).
func _end_walks(roads: Array, walks: Array, k: Vector2i, out: Dictionary) -> Array:
	var add := []
	if "--oldends" in OS.get_cmdline_user_args():
		return add
	var segs: Array = out["road_segs"]
	var tips := []                                            # each footpath's two ends: [place, the footpath]
	for wk in walks:
		if int(wk[0]) & 8 == 0 and (wk[2] as PackedFloat32Array).size() >= 6:
			var wp: PackedFloat32Array = wk[2]
			tips.append([Vector3(wp[0], wp[1], wp[2]), wk])
			tips.append([Vector3(wp[wp.size() - 3], wp[wp.size() - 2], wp[wp.size() - 1]), wk])
	for r in roads:
		var p: PackedFloat32Array = r["p"]
		var n := p.size() / 3
		if n < 2 or r.get("fly", false) or r.get("under", false) or r.has("edge"):
			continue
		for at_end in [false, true]:
			if float(r["c1"] if at_end else r["c0"]) > 0.0:
				continue
			var q := n - 1 if at_end else 0
			var b := n - 2 if at_end else 1
			var e := Vector3(p[q * 3], p[q * 3 + 1], p[q * 3 + 2])
			var o := Vector3(e.x - p[b * 3], 0, e.z - p[b * 3 + 2]).normalized()
			if minf(fposmod(e.x, tile), fposmod(-e.x, tile)) < 4.0 or minf(fposmod(e.z, tile), fposmod(-e.z, tile)) < 4.0:
				continue                                      # (it goes on in the next tile)
			var on := e + o * 1.5
			if _on_road(on.x, on.z, segs, 0.0) and not _only_road(on, segs, e) or _in_junction(on.x, on.z, out["junc_tris"]):
				continue                                      # (another road carries on from it)
			var ln := Vector3(o.z, 0, -o.x)
			var half := float(r["w"]) * 0.5
			var best: Array = []
			var bd := 3.0
			for tp in tips:
				for s in [1.0, -1.0]:
					var side: Vector3 = e + ln * (half + 0.25 + float(tp[1][1]) * 0.5) * float(s)
					var d := Vector2(side.x - tp[0].x, side.z - tp[0].z).length()
					if d < bd and absf(tp[0].y - e.y) < 1.0:
						bd = d
						best = tp
			if best.is_empty():
				continue
			var w: float = best[1][1]
			var far := half + 0.25 + w * 0.5
			var run := PackedFloat32Array()
			var m := ceili(far * 2.0)
			for i in m + 1:                                   # (from its right to its left, the road on this one's right)
				var c := e + ln * lerpf(-far, far, float(i) / m) + o * (0.25 + w * 0.5)
				if not _on_road(c.x, c.z, segs, w * 0.5 + 0.15) or _only_road(c, segs, e):
					run.append_array([c.x, best[0].y, c.z])
				elif run.size() < 6:
					run.clear()
				else:
					break
			if run.size() >= 9:
				add.append([(int(best[1][0]) & ~3) | 4, w, run])
	return add


## Is the only road at q the one that ends at e (its last piece's round end)?
static func _only_road(q: Vector3, segs: Array, e: Vector3) -> bool:
	for sg in segs:
		if (sg[0] as Vector3).distance_squared_to(e) < 0.01 or (sg[1] as Vector3).distance_squared_to(e) < 0.01:
			continue
		if _on_road(q.x, q.z, [sg], 1.05):
			return false
	return true


## Footpath strips: paver top, a skirt down the outer edge into the ground, and the kerb on the road side
## (painted black and white on the main roads); streetlights every LAMP_STEP metres on the bigger streets.
func _walks(walks: Array, out: Dictionary, g: Array, dark_lanes := PackedVector2Array()) -> void:
	var top := [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array(), PackedVector2Array(), PackedInt32Array()]
	var kb := [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array(), PackedVector2Array(), PackedInt32Array()]
	var faces := PackedVector3Array()
	if not "--oldopenings" in OS.get_cmdline_user_args():
		walks = _cut_openings(walks)
		_opening_slabs(kb, faces, g)
	var lamps: Array = []
	var seps: Array = []
	var white := Color(0.86, 0.86, 0.82)
	var black := Color(0.08, 0.08, 0.08)
	var grey := Color(0.62, 0.61, 0.58)
	for wk in walks:
		var fl: int = wk[0]
		var hw: float = float(wk[1]) * 0.5
		var p: PackedFloat32Array = wk[2]
		var n := p.size() / 3
		if n < 2:
			continue
		var pts := PackedVector3Array()
		for i in n:
			pts.append(Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2]))
		var road_right := (fl & 4) != 0
		# mitred offsets at each point, so bends join cleanly instead of overlapping blocks
		var rws := PackedVector3Array()
		for i in n:
			var t0 := pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]
			t0.y = 0.0
			t0 = t0.normalized() if t0.length() > 0.001 else Vector3.RIGHT
			var r0 := Vector3(t0.z, 0, -t0.x) if road_right else Vector3(-t0.z, 0, t0.x)
			if i > 0 and i < n - 1:
				var ta := Vector3(pts[i].x - pts[i - 1].x, 0, pts[i].z - pts[i - 1].z).normalized()
				var ra := Vector3(ta.z, 0, -ta.x) if road_right else Vector3(-ta.z, 0, ta.x)
				r0 = r0 / maxf(r0.dot(ra), 0.5)
			rws.append(r0)
		var along := 0.0
		var next_lamp := LAMP_STEP * 0.5
		for i in n - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var seg := b - a
			var L := Vector2(seg.x, seg.z).length()
			if L < 0.05:
				continue
			var t := Vector3(seg.x, 0, seg.z) / L
			var rw := Vector3(t.z, 0, -t.x) if road_right else Vector3(-t.z, 0, t.x)      # towards the road
			var ai := a + rws[i] * hw
			var bi := b + rws[i + 1] * hw
			var ao := a - rws[i] * hw
			var bo := b - rws[i + 1] * hw
			var styp := (fl >> 4) & 7                   # street type (tools/citygen/life.py TYPES)
			if styp >= 4 and (fl & 8) == 0:
				_street_edge(kb, faces, a, b, rws[i], rws[i + 1], hw, styp, along, L, g)
				if not road_right:                       # (a lamp on one side of the small streets too: they were black
					while next_lamp <= along + L:        #  at night, the user, 2026-12-26; not on the few dark lanes)
						var q := a + seg * ((next_lamp - along) / L) + rw * (hw - 0.3)
						if not _on_dark_lane(q, dark_lanes):
							lamps.append(Transform3D(Basis(Vector3.UP.cross(rw).normalized(), Vector3.UP, rw), q))
						next_lamp += LAMP_STEP + 6.0
				along += L
				continue
			var sep := (fl & 8) != 0                     # a separator / median: planted, kerbed both sides
			if sep and _sepview != "" and sep_pts.size() < 4000:   # (testing: where they are, --sepview)
				sep_pts.append([a, Vector3(t.z, 0, -t.x)])
			if sep:                                      # (raised over the carriageways: widened 25 % on 2026-12-07 they
				var sl := Vector3(0, SEP_LIFT, 0)        #  covered its kerb and left the shrubs standing in the road —
				ai += sl                                 #  the user, 2026-12-22: "plants are in middle of road, give
				bi += sl                                 #  center median to the main roads")
				ao += sl
				bo += sl
			var col := grey
			if fl & 1:
				col = white if int(along / 1.2) % 2 == 0 else black
			if sep:
				col = black if int(along / 1.0) % 2 == 0 else Color(0.85, 0.66, 0.08)
				_quad(kb, ai, bi, bo, ao, Vector3.UP, Color(0.3, 0.22, 0.15), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO,
					Vector2.ZERO, Vector2.ZERO)
				if int(along / 3.0) != int((along + L) / 3.0) and shrub_mesh:
					seps.append(Transform3D(Basis(Vector3.UP, along).scaled(Vector3.ONE * 0.28), (a + b) * 0.5 + Vector3(0, SEP_LIFT - 0.08, 0)))
			else:
				_quad(top, ai, bi, bo, ao, Vector3.UP, Color.WHITE, Vector2(hw, along) / 2.0, Vector2(hw, along + L) / 2.0,
					Vector2(-hw, along + L) / 2.0, Vector2(-hw, along) / 2.0, Vector2(hw, 0.0))   # (UV2.x: its half width, footpath.gdshader)
			faces.append_array([ai, bi, bo, ai, bo, ao])
			if sep:
				_quad(kb, ao, bo, _down(g, bo), _down(g, ao), -rw, col, Vector2.ZERO, Vector2.ZERO,
					Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
			else:                                        # behind it, a bank to the ground (not a drop: a slot he fell into)
				_apron(kb, faces, g, ao, bo, -rws[i], -rws[i + 1], EARTH)
			# kerb: 0.2 m wide, a touch above the footpath, its face dropping to the road
			var up := Vector3(0, 0.02, 0)
			var ki := ai + rws[i] * KERB + up
			var kj := bi + rws[i + 1] * KERB + up
			_quad(kb, ai + up, bi + up, kj, ki, Vector3.UP, col, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
			var drop := Vector3(0, -1.0, 0)                # (below the road even where the footpath is 0.55 up, or the
			                                               # road beside it lies lower at a junction)
			_quad(kb, ki, kj, kj + drop, ki + drop, rw, col, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
			faces.append_array([ai + up, bi + up, kj, ai + up, kj, ki])
			if fl & 2 and not sep:
				while next_lamp <= along + L:
					var q := a + seg * ((next_lamp - along) / L) + rw * (hw - 0.35)
					var xz := Vector3.UP.cross(rw).normalized()
					lamps.append(Transform3D(Basis(xz, Vector3.UP, rw), q))
					next_lamp += LAMP_STEP
			along += L
		# its two ends close down into the ground: where a strip stops (a junction, a gate) it stood open over the land
		if (fl & 8) == 0:
			var st := (fl >> 4) & 7
			for e in [[0, -1.0], [n - 1, 1.0]]:
				var q: int = e[0]
				var tq := pts[mini(q + 1, n - 1)] - pts[maxi(q - 1, 0)]
				tq.y = 0.0
				if tq.length() < 0.001:
					continue
				tq = tq.normalized() * float(e[1])
				var near_e: Vector3
				var far_e: Vector3
				if st >= 4:
					near_e = pts[q] + rws[q] * (hw + 0.2) + Vector3(0, -0.04, 0)
					far_e = near_e - rws[q] * EDGE_W.get(st, 1.2)
				else:
					near_e = pts[q] + rws[q] * (hw + KERB) + Vector3(0, 0.02, 0)
					far_e = pts[q] - rws[q] * hw
				_quad(kb, near_e, far_e, _down(g, far_e), _down(g, near_e), tq, Color(0.5, 0.48, 0.45),
					Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
				if not "--noramps" in OS.get_cmdline_user_args():
					_apron(kb, faces, g, far_e, near_e, tq, tq, Color(0.6, 0.59, 0.56), 0.12)   # a kerb ramp at the junction
	if not seps.is_empty():
		var smm := _MM.new()
		smm.transform_format = MultiMesh.TRANSFORM_3D
		smm.mesh = shrub_mesh
		smm.instance_count = seps.size()
		for i in seps.size():
			smm.set_instance_transform(i, seps[i])
		out["sep_plants"] = smm
	for e in out.get("road_ends", []):                    # (the roads' dead ends: banked down to the ground)
		_apron(kb, faces, g, e[0], e[1], e[2], e[2], EARTH)
		_apron(kb, faces, g, e[1], e[0], e[2], e[2], EARTH)   # (both windings: seen from either side)
	var esegs: Array = out.get("road_segs", [])
	var no_faces := PackedVector3Array()                  # (--oldbanks: a low one was looks only, a hard step to a wheel)
	for e in out.get("road_edges", []) if not "--noverges" in OS.get_cmdline_user_args() else []:
		var dip := Vector3(0, -0.015, 0)                  # (a hair under the asphalt: a footpath's kerb or a road there hides it)
		var a: Vector3 = e[0] + dip
		var b: Vector3 = e[1] + dip
		var w: Vector3 = e[2]
		var high := maxf(a.y - _ground_at(g, a.x + w.x * 0.4, a.z + w.z * 0.4), b.y - _ground_at(g, b.x + w.x * 0.4, b.z + w.z * 0.4))
		if high < (0.06 if _oldbanks else 0.04) or _on_road((a.x + b.x) * 0.5 + w.x * 0.7, (a.z + b.z) * 0.5 + w.z * 0.7, esegs, 0.0):
			continue                                      # (level already, or another road beside it)
		if w.dot(Vector3(b.z - a.z, 0, a.x - b.x)) > 0.0:  # (facing up whichever side of the road it's on)
			_apron(kb, faces if high > 0.15 or not _oldbanks else no_faces, g, a, b, w, w, EARTH)
		else:
			_apron(kb, faces if high > 0.15 or not _oldbanks else no_faces, g, b, a, w, w, EARTH)
	for pair in [["walk_mesh", top], ["kerb_mesh", kb]]:
		var t2: Array = pair[1]
		if (t2[0] as PackedVector3Array).is_empty():
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = t2[0]
		arr[Mesh.ARRAY_NORMAL] = t2[1]
		arr[Mesh.ARRAY_COLOR] = t2[2]
		arr[Mesh.ARRAY_TEX_UV] = t2[3]
		arr[Mesh.ARRAY_INDEX] = t2[5]
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out[pair[0]] = m
	if not faces.is_empty():
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		shape.backface_collision = true                  # (some strips' faces wind downwards: one-sided, people
		out["walk_shape"] = shape                        #  sank through them to the ground, legs in the footpath)
	lamps = lamps.filter(func(x: Transform3D) -> bool: return not _in_driveway(x.origin.x, x.origin.z))   # (none on a
	if not lamps.is_empty():                             #  landmark's driveway: one stood in the hotel's, 2026-12-27)
		var mm := _MM.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = lamp_mesh
		mm.instance_count = lamps.size()
		for i in lamps.size():
			mm.set_instance_transform(i, lamps[i])
		out["lamps"] = mm
		var pm := _MM.new()                             # (under each head, 1.75 m out over the road: its light)
		pm.transform_format = MultiMesh.TRANSFORM_3D
		pm.mesh = pool_mesh
		pm.instance_count = lamps.size()
		var psegs: Array = out.get("road_segs", [])
		for i in lamps.size():
			var lx: Transform3D = lamps[i]
			var pc: Vector3 = lx * Vector3(0, 0.13, 2.6)       # (the road is drawn 9 cm over its centreline)
			var ry := _road_y(pc.x, pc.z, psegs) if not "--oldpools" in OS.get_cmdline_user_args() else -INF
			if ry > -INF:                                      # (on the road itself, not the footpath's height out over it:
				pc.y = minf(pc.y, ry + 0.12)                   #  it floated at his ankles, lighting them, the user 2026-12-28)
			pm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(9.5, 1.0, 9.5)), pc))
		out["lamp_pools"] = pm


## The junctions' triangles less the stubs' outlines, each piece on its own triangle's slope.
static func _cut_stubs(juncs: Array, outlines: Array) -> Array:
	var out := []
	for j in juncs:
		var p: PackedFloat32Array = j
		var tris: Array = []
		for i in range(0, p.size() - 8, 9):
			tris.append([Vector3(p[i], p[i + 1], p[i + 2]), Vector3(p[i + 3], p[i + 4], p[i + 5]), Vector3(p[i + 6], p[i + 7], p[i + 8])])
		for o in outlines:
			var cut := PackedVector2Array()
			for q in (o as Array).size() / 2:
				cut.append(Vector2(o[q * 2], o[q * 2 + 1]))
			var next: Array = []
			for t in tris:
				var flat := PackedVector2Array([Vector2(t[0].x, t[0].z), Vector2(t[1].x, t[1].z), Vector2(t[2].x, t[2].z)])
				if Geometry2D.intersect_polygons(flat, cut).is_empty():
					next.append(t)
					continue
				var pl := Plane(t[0], t[1], t[2])
				if absf(pl.normal.y) < 0.1:
					continue
				for piece in Geometry2D.clip_polygons(flat, cut):
					var ix := Geometry2D.triangulate_polygon(piece)
					for c in range(0, ix.size(), 3):
						var tri := []
						for c3 in 3:
							var v: Vector2 = piece[ix[c + c3]]
							tri.append(Vector3(v.x, (pl.d - pl.normal.x * v.x - pl.normal.z * v.y) / pl.normal.y, v.y))
						next.append(tri)
			tris = next
		var flat_out := PackedFloat32Array()
		for t in tris:
			for v in t:
				flat_out.append_array([v.x, v.y, v.z])
		if not flat_out.is_empty():
			out.append(flat_out)
	return out


## Junction surfaces: flat-shaded asphalt triangles over the road ends (road shader, junction mode: no lanes).
func _junctions(juncs: Array, out: Dictionary) -> void:
	var v := PackedVector3Array()
	var nm := PackedVector3Array()
	var cl := PackedColorArray()
	var uv := PackedVector2Array()
	for j in juncs:
		var p: PackedFloat32Array = j
		for i in range(0, p.size() / 3 - 2, 3):
			var a := Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2])
			var b := Vector3(p[i * 3 + 3], p[i * 3 + 4], p[i * 3 + 5])
			var c := Vector3(p[i * 3 + 6], p[i * 3 + 7], p[i * 3 + 8])
			if (b - a).cross(c - a).y < 0.0:
				var tmp := b
				b = c
				c = tmp
			for q in [a, c, b]:
				v.append(q)
				nm.append(Vector3.UP)
				cl.append(Color(1, 0, 0))
				uv.append(Vector2(q.x, q.z) / 6.0)
	if v.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nm
	arr[Mesh.ARRAY_COLOR] = cl
	arr[Mesh.ARRAY_TEX_UV] = uv
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	out["junc_mesh"] = m
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(v)
	out["junc_shape"] = shape


func _props(props: Array, out: Dictionary) -> void:
	var by := {}
	var shelters: Array = []                                  # [position, yaw facing the road]
	for pr in props:
		var kind: int = pr[0]
		var pv: PackedFloat32Array = pr[1]
		var f := Vector3(sin(pv[3]), 0, cos(pv[3]))
		var x := Vector3.UP.cross(f).normalized()
		var xf := Transform3D(Basis(x * (pv[4] if kind == 3 else 1.0), Vector3.UP, f), Vector3(pv[0], pv[1], pv[2]))
		if not prop_meshes.has(kind):
			continue
		if kind != 1 and _in_opening(pv[0], pv[2]) and not "--oldopenings" in OS.get_cmdline_user_args():
			continue                                          # (no shelter or hump across a bunk's way in)
		if not by.has(kind):
			by[kind] = []
		by[kind].append([xf, signal_phase(pv[0], pv[2], pv[3])])
		if kind == 2:                                         # a bus shelter: people wait there (city_activity.gd)
			shelters.append([Vector3(pv[0], pv[1], pv[2]), atan2(f.x, f.z)])
	var mms := []
	var hump := PackedVector3Array()
	for kind in by:
		var mm := _MM.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = kind == 1
		mm.mesh = prop_meshes[kind]
		mm.instance_count = by[kind].size()
		for i in by[kind].size():
			mm.set_instance_transform(i, by[kind][i][0])
			if kind == 1:
				mm.set_instance_custom_data(i, Color(by[kind][i][1], 0, 0, 0))
			if kind == 3:                                # the hump is felt: its surface joins the collision
				var hx: Transform3D = by[kind][i][0]
				for q in breaker_faces:
					hump.append(hx * q)
		mms.append(mm)
	out["props"] = mms
	out["shelters"] = shelters
	var sigs: Array = []                          # for traffic: [position, yaw, phase] of every signal head
	for pr in props:
		if pr[0] == 1:
			var pv2: PackedFloat32Array = pr[1]
			sigs.append([Vector3(pv2[0], pv2[1], pv2[2]), pv2[3], signal_phase(pv2[0], pv2[2], pv2[3])])
	out["signals"] = sigs
	if not hump.is_empty():
		var hs := ConcavePolygonShape3D.new()
		hs.set_faces(hump)
		out["hump_shape"] = hs


## Where a signal is in its 40 s cycle (0..1): the two approaches along one axis are green together, the crossing
## axis half a cycle later; each junction starts at its own offset. Traffic can use the same rule.
## Whether a signal with this phase shows green / amber / red right now (same clock as the lenses' shader TIME).
## Indian timing: a 90 s cycle — 40 s green, 4 s amber, 46 s red; the crossing road runs half a cycle later, so
## each side gets one second of all-red between them.
const SIG_CYCLE := 90.0
const SIG_GREEN := 40.0
const SIG_AMBER := 44.0


static func signal_state(phase: float) -> int:
	var t := fposmod(Time.get_ticks_msec() / 1000.0 + phase * SIG_CYCLE, SIG_CYCLE)
	return 0 if t < SIG_GREEN else (1 if t < SIG_AMBER else 2)        # 0 green, 1 amber, 2 red


static func signal_phase(x: float, z: float, yaw: float) -> float:
	var axis := 0.0 if absf(cos(yaw)) > absf(sin(yaw)) else 0.5
	var jx := floorf(x / 60.0)
	var jz := floorf(z / 60.0)
	var off := fposmod(sin(jx * 12.9898 + jz * 78.233) * 43758.5453, 1.0)
	return fposmod(axis + off, 1.0)


## Signal lenses: lit by the cycle (green 17 s, amber 3 s, red 20 s), INSTANCE_CUSTOM.r = phase.
## The designed Coimbatore signal (tools/traffic_signal.py): pole with striped base, mast arm with two overhead
## heads, a near-side head, the countdown timer and a FREE LEFT board. Its lenses and timer face are lit here,
## on the same 40 s cycle the traffic obeys (signal_state); INSTANCE_CUSTOM.r carries each approach's phase.
func _designed_signal() -> Mesh:
	var m: Mesh = _scene_mesh("res://assets/city_props/signal_india.glb")
	if m == null:
		m = _scene_mesh("res://assets/city_props/traffic_signal.glb")
	if m == null:
		return null
	for i in m.get_surface_count():
		var cur := m.surface_get_material(i)
		var nm := cur.resource_name if cur else ""
		if nm.begins_with("SigLens Red"):
			m.surface_set_material(i, _lens(Color(1.0, 0.07, 0.03), 0))
		elif nm.begins_with("SigLens Amber"):
			m.surface_set_material(i, _lens(Color(1.0, 0.55, 0.02), 1))
		elif nm.begins_with("SigLens Green"):
			m.surface_set_material(i, _lens(Color(0.1, 1.0, 0.55), 2))
		elif nm.begins_with("SigArrow"):
			var am := ShaderMaterial.new()
			am.shader = _arrow_shader()
			am.set_shader_parameter("kind", 0 if nm.contains("Left") else (1 if nm.contains("Straight") else 2))
			m.surface_set_material(i, am)
		elif nm.begins_with("SigTimer"):
			var tm := ShaderMaterial.new()
			tm.shader = _timer_shader()
			m.surface_set_material(i, tm)
	return m


## A green-arrow aspect (left, straight, right) drawn on its lens quad. The left arrow is always lit (FREE LEFT);
## straight and right only while the signal is green.
static var _arrow_sh: Shader
static func _arrow_shader() -> Shader:
	if _arrow_sh:
		return _arrow_sh
	_arrow_sh = Shader.new()
	_arrow_sh.code = """shader_type spatial;
uniform int kind = 0;           // 0 left, 1 straight, 2 right
uniform float cycle = 90.0;
varying float ph;
void vertex() { ph = INSTANCE_CUSTOM.r; }
void fragment() {
	vec2 p = vec2(UV.x, 1.0 - UV.y) * 2.0 - 1.0;
	if (kind == 0) p = vec2(-p.x, p.y);
	if (kind == 1) p = vec2(p.y, -p.x);
	// an arrow pointing to +x: a shaft and a head
	bool shaft = p.x > -0.62 && p.x < 0.15 && abs(p.y) < 0.13;
	bool headp = p.x >= 0.1 && p.x < 0.62 && abs(p.y) < (0.62 - p.x) * 0.95;
	bool disc = dot(p, p) < 0.95;
	float t = mod(TIME + ph * cycle, cycle);
	bool on = kind == 0 || t < 40.0;
	bool glyph = disc && (shaft || headp);
	ALBEDO = vec3(0.01, 0.02, 0.015);
	ROUGHNESS = 0.1;
	EMISSION = glyph ? (on ? vec3(0.1, 1.0, 0.5) * 6.0 : vec3(0.004, 0.02, 0.01)) : vec3(0.0);
}
"""
	return _arrow_sh


## The countdown: two seven-segment digits on the timer's face, the seconds left of red (red) or green (green),
## dark through amber.
static func _timer_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
uniform float cycle = 90.0;
varying float ph;
void vertex() { ph = INSTANCE_CUSTOM.r; }
bool seg(vec2 p, int bits) {
	bool on = false;
	if ((bits & 1) != 0 && p.y > 0.9 && p.x > 0.15 && p.x < 0.85) on = true;                 // a
	if ((bits & 2) != 0 && p.x > 0.85 && p.y > 0.52 && p.y < 0.93) on = true;                // b
	if ((bits & 4) != 0 && p.x > 0.85 && p.y > 0.07 && p.y < 0.48) on = true;                // c
	if ((bits & 8) != 0 && p.y < 0.1 && p.x > 0.15 && p.x < 0.85) on = true;                 // d
	if ((bits & 16) != 0 && p.x < 0.15 && p.y > 0.07 && p.y < 0.48) on = true;               // e
	if ((bits & 32) != 0 && p.x < 0.15 && p.y > 0.52 && p.y < 0.93) on = true;               // f
	if ((bits & 64) != 0 && p.y > 0.45 && p.y < 0.55 && p.x > 0.15 && p.x < 0.85) on = true; // g
	return on;
}
void fragment() {
	float t = mod(TIME + ph * cycle, cycle);
	int state = t < 40.0 ? 0 : (t < 44.0 ? 1 : 2);
	int v = state == 0 ? int(ceil(40.0 - t)) : (state == 2 ? int(ceil(90.0 - t)) : -1);
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	int which = uv.x < 0.5 ? 0 : 1;
	vec2 p = (vec2(fract(uv.x * 2.0), uv.y) - vec2(0.2, 0.12)) / vec2(0.6, 0.76);
	int masks[10] = {63, 6, 91, 79, 102, 109, 125, 7, 127, 111};
	bool inside = p.x >= 0.0 && p.x <= 1.0 && p.y >= 0.0 && p.y <= 1.0;
	bool lit = false;
	bool ghost = inside && seg(p, 127);
	if (v >= 0 && inside) {
		int d = which == 0 ? v / 10 : v % 10;
		lit = (which == 1 || d > 0) && seg(p, masks[d]);
	}
	vec3 c = state == 0 ? vec3(0.1, 1.0, 0.5) : vec3(1.0, 0.08, 0.03);
	ALBEDO = vec3(0.015);
	ROUGHNESS = 0.3;
	EMISSION = lit ? c * 5.0 : (ghost ? vec3(0.012) : vec3(0.0));
}
"""
	return sh


func _signal_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
uniform vec3 col : source_color;
uniform int which = 0;          // 0 red, 1 amber, 2 green
uniform float cycle = 90.0;
varying float ph;
void vertex() { ph = INSTANCE_CUSTOM.r; }
void fragment() {
	float t = mod(TIME + ph * cycle, cycle);
	bool on = which == 2 ? t < 40.0 : (which == 1 ? (t >= 40.0 && t < 44.0) : t >= 44.0);
	ALBEDO = col * (on ? 0.9 : 0.06);
	ROUGHNESS = on ? 0.3 : 0.08;
	EMISSION = on ? col * 7.0 : vec3(0.0);
}
"""
	return sh


func _lens(c: Color, which: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = signal_shader
	m.set_shader_parameter("col", c)
	m.set_shader_parameter("which", which)
	return m


## leaf material name → painted atlas (tools/leaf_atlas.py, copied by tools/export_life.py)
const LEAVES := {"Neem Leaf": "neem", "Rain Tree Leaf": "rain", "Gulmohar Leaf": "gulmohar", "Bush Leaf": "bush",
	"Prosopis Leaf": "rain", "Banyan Leaf": "banyan", "Tamarind Leaf": "tamarind", "Bamboo Leaf": "bamboo"}
static var _leaf_mats := {}
static var _grass: ShaderMaterial
static var _leaf_shader: Shader
static var _bark: StandardMaterial3D
static var _culm: StandardMaterial3D


## Every mesh of a glTF scene merged into one ArrayMesh (one surface per source surface, transforms baked):
## vehicles, people and props come as several parts. Leaf and bark materials get the game's own versions.
static func _retextured(m: Mesh, tex: Texture2D) -> Mesh:
	var out := (m as ArrayMesh).duplicate() as ArrayMesh
	for i in out.get_surface_count():
		var mat := out.surface_get_material(i)
		if mat is BaseMaterial3D and (mat as BaseMaterial3D).albedo_texture != null:
			var dup := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
			dup.albedo_texture = tex
			out.surface_set_material(i, dup)
	return out


static func _scene_mesh(path: String, tall := 1.0) -> Mesh:
	if not ResourceLoader.exists(path):
		return null
	var sc := (load(path) as PackedScene).instantiate() as Node3D
	var am := ArrayMesh.new()
	for n in sc.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var xf := Transform3D()
		var nd: Node = mi
		while nd and nd != sc:
			xf = (nd as Node3D).transform * xf
			nd = nd.get_parent()
		xf = Transform3D(Basis().scaled(Vector3.ONE * tall), Vector3.ZERO) * xf   # (a street woman: taller, sf_living.gd)
		for si in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for i in vs.size():
				vs[i] = xf * vs[i]
			arr[Mesh.ARRAY_VERTEX] = vs
			if arr[Mesh.ARRAY_NORMAL] != null:
				var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				for i in ns.size():
					ns[i] = (xf.basis * ns[i]).normalized()
				arr[Mesh.ARRAY_NORMAL] = ns
			arr[Mesh.ARRAY_TANGENT] = null
			for ci in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
				arr[ci] = null                       # (some bought models carry extra channels: not needed, not allowed here)
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			var mat := mi.get_active_material(si)
			am.surface_set_material(am.get_surface_count() - 1, _game_material(mat))
	sc.free()
	return am


static func _game_material(mat: Material) -> Material:
	var nm := mat.resource_name if mat else ""
	for key in LEAVES:
		if nm.begins_with(key):
			if not _leaf_mats.has(key):
				if _leaf_shader == null:
					_leaf_shader = Shader.new()
					# the atlas cut out by its alpha; vertex colour r = light (dark deep in the crown), g = a yellow tint
					_leaf_shader.code = """shader_type spatial;
render_mode cull_disabled;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
void fragment() {
	vec4 t = texture(atlas, UV);
	if (t.a < 0.5) discard;
	vec3 c = t.rgb * mix(0.62, 1.35, COLOR.r) * mix(vec3(1.0), vec3(1.2, 1.08, 0.6), COLOR.g * 0.45);
	ALBEDO = c;
	ROUGHNESS = 0.55;
	BACKLIGHT = c * 0.7;
}
"""
				var sm := ShaderMaterial.new()
				sm.shader = _leaf_shader
				sm.set_shader_parameter("atlas", load("res://assets/city_props/leaves/%s.png" % LEAVES[key]))
				_leaf_mats[key] = sm
			return _leaf_mats[key]
	if nm.begins_with("Grass Blade"):
		if _grass == null:
			var sh := Shader.new()
			sh.code = """shader_type spatial;
render_mode cull_disabled;
void fragment() {
	vec3 c = mix(vec3(0.1, 0.13, 0.04), vec3(0.3, 0.3, 0.1), COLOR.r);
	ALBEDO = c;
	ROUGHNESS = 0.6;
	BACKLIGHT = c * 0.5;
}
"""
			_grass = ShaderMaterial.new()
			_grass.shader = sh
		return _grass
	if nm.begins_with("Bamboo Culm"):                    # (the bark's grain, green going yellow)
		if _culm == null:
			_culm = StandardMaterial3D.new()
			_culm.albedo_texture = load("res://assets/city_props/leaves/bark.png")
			_culm.albedo_color = Color(0.62, 0.72, 0.32)
			_culm.roughness = 0.5
		return _culm
	if nm.begins_with("Bark"):
		if _bark == null:
			_bark = StandardMaterial3D.new()
			_bark.albedo_texture = load("res://assets/city_props/leaves/bark.png")
			_bark.albedo_color = Color(1.75, 1.7, 1.62)   # (the texture averages 45, 36, 28 of 255, ~3 % reflectance:
			_bark.roughness = 0.95                        #  trunks read pure black; bark is nearer 10 %)
		return _bark
	return mat


## A landmark with "opening": its driveway's footpath cut away, the kerb dropped (the strip's ends ramp down, as at
## a junction) and a concrete slab from the road into the lot: the bunks, the user 2026-12-28 ("give opening from
## road": the footpath and its kerb stood across the forecourt's front).
func _in_opening(x: float, z: float) -> bool:
	for lm in landmarks:
		if not lm.get("opening", false) or not lm.has("driveway"):
			continue
		var dx := x - float(lm["x"])
		var dz := z - float(lm["z"])
		if dx * dx + dz * dz > 3600.0:
			continue
		var c := cos(float(lm["yaw"]))
		var sn := sin(float(lm["yaw"]))
		var lx := dx * c - dz * sn
		var lz := dx * sn + dz * c
		var r: Array = lm["driveway"]
		if lx >= float(r[0]) and lx <= float(r[1]) and -lz >= float(r[2]) and -lz <= float(r[3]):
			return true
	return false


func _cut_openings(walks: Array) -> Array:
	var near: Array = []
	for lm in landmarks:
		if lm.get("opening", false) and lm.has("driveway"):
			near.append(Vector2(float(lm["x"]), float(lm["z"])))
	if near.is_empty():
		return walks
	var res: Array = []
	for wk in walks:
		var p: PackedFloat32Array = wk[2]
		var n := p.size() / 3
		var close := false
		for i in n - 1:                                  # (by its segments: a long straight one's ends are far off)
			var sa := Vector2(p[i * 3], p[i * 3 + 2])
			var sb := Vector2(p[i * 3 + 3], p[i * 3 + 5])
			for c in near:
				if Geometry2D.get_closest_point_to_segment(c, sa, sb).distance_squared_to(c) < 6400.0:
					close = true
		if not close or n < 2:
			res.append(wk)
			continue
		var run := PackedFloat32Array()
		var cut := false
		for i in n - 1:
			var a := Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2])
			var b := Vector3(p[i * 3 + 3], p[i * 3 + 4], p[i * 3 + 5])
			var steps := maxi(1, ceili(a.distance_to(b) / 0.75))
			for j in steps + (1 if i == n - 2 else 0):
				var q := a.lerp(b, float(j) / steps)
				if _in_opening(q.x, q.z):
					cut = true
					if run.size() >= 6:
						var w2: Array = wk.duplicate()
						w2[2] = run
						res.append(w2)
					run = PackedFloat32Array()
				else:
					run.append_array([q.x, q.y, q.z])
		if not cut:
			res.append(wk)
		elif run.size() >= 6:
			var w3: Array = wk.duplicate()
			w3[2] = run
			res.append(w3)
	return res


## The concrete slab of an opening, from just onto the road (+z, the lot's front) back onto the forecourt; only in the
## tile its landmark stands in, so it's drawn once.
func _opening_slabs(kb: Array, faces: PackedVector3Array, g: Array) -> void:
	var k: Vector2i = g[0]
	var ts: float = g[4]
	for lm in landmarks:
		if not lm.get("opening", false) or not lm.has("driveway"):
			continue
		var o := Vector3(float(lm["x"]), float(lm["y"]), float(lm["z"]))
		if floori(o.x / ts) != k.x or floori(o.z / ts) != k.y:
			continue
		var r: Array = lm["driveway"]
		var bs := Basis(Vector3.UP, float(lm["yaw"]))
		var z0 := -float(r[3])                              # (the lot's side)
		var z1: float = float(lm.get("opening_to", 9.6))    # (the road's edge, a hand onto it)
		var col := Color(0.6, 0.59, 0.56)
		var x0 := float(r[0])
		var x1 := float(r[1])
		var lot := 0.05
		var road := 0.025
		var c00 := o + bs * Vector3(x0, lot, z0)
		var c10 := o + bs * Vector3(x1, lot, z0)
		var c11 := o + bs * Vector3(x1, road, z1)
		var c01 := o + bs * Vector3(x0, road, z1)
		_quad(kb, c00, c01, c11, c10, Vector3.UP, col, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		faces.append_array([c00, c01, c11, c00, c11, c10])
		var dn := Vector3(0, -0.6, 0)
		for e in [[c01, c00, -bs.x], [c10, c11, bs.x]]:      # (its sides down into the ground)
			_quad(kb, e[0], e[1], (e[1] as Vector3) + dn, (e[0] as Vector3) + dn, e[2], col.darkened(0.2), Vector2.ZERO,
				Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)


## A landmark's way in kept clear of street life (a car parked at the kerb, a cart, a mirror on a pole: the Siruvani
## Grand's car park ramp, the user 2026-12-27): its "driveway" [x0, x1, y0, y1] in the design's own frame (Blender
## metres, the front at -y), out over the footpath to the road.
func _in_driveway(x: float, z: float) -> bool:
	for lm in landmarks:
		if not lm.has("driveway"):
			continue
		var dx := x - float(lm["x"])
		var dz := z - float(lm["z"])
		if dx * dx + dz * dz > 3600.0:
			continue
		var c := cos(float(lm["yaw"]))
		var sn := sin(float(lm["yaw"]))
		var lx := dx * c - dz * sn                       # (the world back into the lot: godot local x, z)
		var lz := dx * sn + dz * c
		var r: Array = lm["driveway"]
		if lx >= float(r[0]) and lx <= float(r[1]) and -lz >= float(r[2]) and -lz <= float(r[3]):
			return true
	return false


## Street life: one MultiMesh per kind; people, kolams and bikes only near, trees and poles further.
func _life(life: Array, out: Dictionary, roads: Array = []) -> void:
	var by := {}
	var parked: Array = []
	var spots: Array = []                                     # stalls, carts, shades: [kind, position, yaw] (city_activity.gd)
	var solids: Array = []                                    # the furniture: [pos, radius, height] or [Transform3D, AABB]
	var names0: Array = life_names
	var segs := _road_segs(roads)
	for rec in life:
		var kind: int = rec[0]
		if kind >= life_meshes.size() or life_meshes[kind] == null:
			continue
		var v: PackedFloat32Array = rec[1]
		if _by_leg(out, v[0], v[2]) or _in_driveway(v[0], v[2]):
			continue
		var nm0: String = names0[kind] if kind < names0.size() else ""
		if nm0 == "cart" and bhel_kind >= 0 and posmod(floori(v[0] * 7.0 + v[2] * 13.0), 3) == 0:
			kind = bhel_kind                        # a bhel puri cart instead of fruit (the same spot each visit)
			if OS.is_debug_build() and "--where=bhel" in OS.get_cmdline_user_args():
				print("BHEL at %.1f,%.1f,%.1f" % [v[0], v[1], v[2]])
		elif SF_STANDS_FOR.has(nm0):
			var grp: Array = sf_kinds.get(SF_STANDS_FOR[nm0], [])
			var hsh := floori(v[0] * 7.0 + v[2] * 13.0)
			var women: bool = SF_STANDS_FOR[nm0] == "women"
			if not grp.is_empty() and (nm0.contains("saree") or nm0.contains("veshti") or nm0.contains("lungi") or posmod(hsh, 3) == 0):
				# (every saree: the real women; every veshti and lungi too: men in trousers, the user 2026-12-10)
				kind = grp[posmod(hsh / 3, grp.size())]
				if OS.is_debug_build() and "--where=people" in OS.get_cmdline_user_args():
					print("PERSON %s at %.1f,%.1f,%.1f yaw %.2f" % [life_names[kind], v[0], v[1], v[2], v[3]])
		if (nm0.begins_with("veg_") or nm0.begins_with("city_palm")) and _on_road(v[0], v[2], segs, 0.6):
			continue                                    # (a tree out in the lanes: not planted)
		if (nm0.begins_with("fleet_") or nm0.begins_with("bike_") or nm0 == "cart") and v.size() < 6:   # (6: in a lot)
			v = _park_on_road(v, segs, 1.3 if nm0 == "fleet_lorry" else (0.95 if nm0.begins_with("fleet_") else 0.45))
		var a := v[3]
		var x := Vector3(cos(a), 0, sin(a))
		var bs := Basis(x, Vector3.UP, x.cross(Vector3.UP)).scaled(Vector3.ONE * v[4])
		if (nm0.begins_with("fleet_") or nm0.begins_with("bike_")) and kind < life_boxes.size():
			var bb: AABB = life_boxes[kind]                 # (its box: the car's own size, where it really stands)
			if bb.size.length() > 0.1:
				var pxf := Transform3D(bs, Vector3(v[0], v[1], v[2]))
				var lk := Vector3i(kind, floori(v[0] / LIFE_CELL), floori(v[2] / LIFE_CELL))
				var lname: String = life_names[kind] if kind < life_names.size() else ""
				if TAKE_AS.has(lname):                       # (one you can take: its kind, its MultiMesh and place there)
					if taken.has(Vector3i(roundi(v[0] * 2.0), 0, roundi(v[2] * 2.0))):
						continue                             # (taken: it isn't parked here any more)
					parked.append([pxf, bb, TAKE_AS[lname], lk, by.get(lk, []).size()])
				else:
					parked.append([pxf, bb])
		# visibility ranges are measured from each MultiMesh's centre, so the things are grouped in 64 m cells
		if nm0 in ["stall0", "stall1", "cart", "shade0", "shade1", "shade2", "goods", "flowers"]:   # (where people stand and buy)
			spots.append(["stall" if nm0.begins_with("stall") or nm0 == "cart" else "shade", Vector3(v[0], v[1], v[2]), v[3],
				"bhel" if kind == bhel_kind else nm0])     # (the prop: a stall, a push cart, a snack cart: food_shops.gd)
		var key := Vector3i(kind, floori(v[0] / LIFE_CELL), floori(v[2] / LIFE_CELL))
		if not by.has(key):
			by[key] = []
		by[key].append(Transform3D(bs, Vector3(v[0], v[1], v[2])))
		var lnm: String = names0[kind] if kind < names0.size() else ""
		if lnm.begins_with("street_") or lnm.begins_with("sf_"):     # (someone standing about: a body's width)
			solids.append([Vector3(v[0], v[1], v[2]), 0.26, 1.7, true])   # (true: a person, not furniture)
		elif SOLID_CYL.has(lnm):
			var cy: Array = SOLID_CYL[lnm]
			solids.append([Vector3(v[0], v[1], v[2]), float(cy[0]) * v[4], float(cy[1]) * v[4]])
		elif lnm in SOLID_BOX and kind < life_boxes.size() and (life_boxes[kind] as AABB).size.length() > 0.1:
			solids.append([Transform3D(bs, Vector3(v[0], v[1], v[2])), life_boxes[kind]])
	var mms := []
	var names: Array = life_names
	for key in by:
		var kind: int = key.x
		var mm := _MM.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = life_meshes[kind]
		mm.instance_count = by[key].size()
		for i in by[key].size():
			mm.set_instance_transform(i, by[key][i])
		var nm: String = names[kind]
		mm.set_meta("life_key", key)
		if nm.begins_with("street_") or nm.begins_with("sf_"):     # (people: city_bystanders.gd finds them)
			mm.set_meta("people", "%d,%d,%d" % [key.x, key.y, key.z])
		if kind < life_far.size() and life_far[kind] != null:
			var fm := _MM.new()
			fm.transform_format = MultiMesh.TRANSFORM_3D
			fm.mesh = life_far[kind]
			fm.instance_count = by[key].size()
			for i in by[key].size():
				fm.set_instance_transform(i, by[key][i])
			if mm.has_meta("people"):
				fm.set_meta("people", mm.get_meta("people"))
			var near := (TREE_NEAR if nm.begins_with("veg_") and not nm.begins_with("veg_bush") else 40.0) + LIFE_CELL * 0.71
			mms.append([mm, near, 0.0, false])
			mms.append([fm, (320.0 if not nm.begins_with("veg_bush") else 150.0) + LIFE_CELL * 0.71, near - 4.0])
			mms.append([fm, near, 0.0, true])               # the near ones' shadow, from the far mesh
			continue
		var far := 60.0
		if nm.begins_with("veg_") or nm.begins_with("city_palm") or nm == "pole" or nm == "transformer":
			far = 320.0
		elif nm.begins_with("fleet") or nm.begins_with("stall") or nm.begins_with("shade") or nm.begins_with("flex") \
				or nm == "shrine" or nm == "thatched" or nm == "bhel":
			far = 140.0
		if nm.begins_with("fleet") or nm.begins_with("bike_") or nm == "cart" or nm == "bhel":
			mm.set_meta("lod_bias", 6.0)            # keep detail: a coarse level drops bodies and leaves floating wheels
		mms.append([mm, far + LIFE_CELL * 0.71, 0.0])
	out["life"] = mms
	out["parked"] = parked
	out["solids"] = solids
	out["spots"] = spots


## Potholes along the tile's roads: every 20 m a chance by the road's class (POTHOLES), sometimes two or three
## together; somewhere across the carriageway, not on its very edge; 0.5–1.3 m across. Seeded by the road's own
## points, so each is always where it was. out["potholes"]: a MultiMesh and [[centre, radius, the road's direction]].
func _potholes(roads: Array, out: Dictionary) -> void:
	var list: Array = []
	for r in roads:
		if r.get("fly", false) or not POTHOLES.has(r["c"]):
			continue
		var p: PackedFloat32Array = r["p"]
		var n := p.size() / 3
		if n < 2:
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(Vector3i(roundi(p[0] * 10.0), roundi(p[2] * 10.0), n))
		var half: float = float(r["w"]) * 0.5
		var lift: float = RANK.get(r["c"], 0.02) + 0.06 + 0.02          # (2 cm over the road: nearer, it lost the depth test)
		var chance: float = POTHOLES[r["c"]]
		var carry := rng.randf() * 20.0
		for i in n - 1:
			var a := Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2])
			var b := Vector3(p[i * 3 + 3], p[i * 3 + 4], p[i * 3 + 5])
			var L := a.distance_to(b)
			var dir := (b - a) / maxf(L, 0.01)
			var side := Vector3(dir.z, 0, -dir.x).normalized()
			var at := carry
			while at < L:
				if rng.randf() < chance:
					var count := 1 if rng.randf() < 0.75 else rng.randi_range(2, 3)
					for _c in count:
						var off := rng.randf_range(-1.0, 1.0) * maxf(half - 0.7, 0.2)
						var c := a + dir * (at + rng.randf_range(-1.5, 1.5)) + side * off + Vector3(0, lift, 0)
						list.append([c, rng.randf_range(0.25, 0.65), rng.randf() * TAU, rng.randf(), dir])
				at += 20.0
			carry = at - L
	if list.is_empty():
		return
	var mm := _MM.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = pothole_mesh
	mm.instance_count = list.size()
	var holes: Array = []
	for i in list.size():
		var h: Array = list[i]
		var rad: float = h[1]
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, h[2]).scaled(Vector3(rad, 1.0, rad)), h[0]))
		mm.set_instance_custom_data(i, Color(h[3], 0, 0, 0))
		holes.append([h[0], rad, h[4]])
	out["potholes"] = [mm, holes]


## The pothole under a point (a wheel's contact), or [] (the loaded tiles' 8 m cells).
func pothole_at(at: Vector3) -> Array:
	for h in potholes.get(Vector2i(floori(at.x / 8.0), floori(at.z / 8.0)), []):
		var c: Vector3 = h[0]
		if Vector2(at.x - c.x, at.z - c.z).length() < float(h[1]) * 0.8 and absf(at.y - c.y) < 0.6:
			return h
	return []


## The tile's drivable road centrelines as segments [a, b, half width] (flyovers left out: nothing parks up there).
static func _road_segs(roads: Array) -> Array:
	var segs := []
	for r in roads:
		if r.get("fly", false):
			continue
		var p: PackedFloat32Array = r["p"]
		var half: float = float(r["w"]) * 0.5
		for i in p.size() / 3 - 1:
			segs.append([Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2]), Vector3(p[i * 3 + 3], p[i * 3 + 4], p[i * 3 + 5]), half])
	return segs


## Is (x, z) on a carriageway (within its half width + margin)? (trees: the user, 2026-12-20, "trees are in the middle
## of the road": the map's trees and the yards' plantings, never on one)
static func _on_road(x: float, z: float, segs: Array, margin: float) -> bool:
	var q := Vector2(x, z)
	for sg in segs:
		var a: Vector3 = sg[0]
		var b: Vector3 = sg[1]
		var r: float = float(sg[2]) + margin
		if q.x < minf(a.x, b.x) - r or q.x > maxf(a.x, b.x) + r or q.y < minf(a.z, b.z) - r or q.y > maxf(a.z, b.z) + r:
			continue
		var a2 := Vector2(a.x, a.z)
		var e := Vector2(b.x, b.z) - a2
		var t := clampf((q - a2).dot(e) / maxf(e.length_squared(), 0.0001), 0.0, 1.0)
		if q.distance_to(a2 + e * t) < r:
			return true
	return false


## A parked vehicle (from the map pipeline, its height from the terrain model) on the road the game actually built:
## if it stands on a carriageway it's set on that road's surface (it floated above or sank into it), and if it
## stands out in the lanes it's moved to the edge, where people really park (keep: half its width from the edge).
static func _park_on_road(v: PackedFloat32Array, segs: Array, keep: float) -> PackedFloat32Array:
	var q := Vector2(v[0], v[2])
	var best := INF
	var bp := Vector3.ZERO
	var bn := Vector2.ZERO
	var bh := 0.0
	for sg in segs:
		var a: Vector3 = sg[0]
		var b: Vector3 = sg[1]
		var ab := Vector2(b.x - a.x, b.z - a.z)
		var l2 := ab.length_squared()
		var t := 0.0 if l2 < 1e-6 else clampf((q - Vector2(a.x, a.z)).dot(ab) / l2, 0.0, 1.0)
		var pr := a.lerp(b, t)
		var d := (q - Vector2(pr.x, pr.z)).length()
		if d - float(sg[2]) < best:
			best = d - float(sg[2])
			bp = pr
			bh = sg[2]
			bn = (q - Vector2(pr.x, pr.z)) / d if d > 0.01 else Vector2(-ab.y, ab.x).normalized()
	if best > 0.6:                          # off the carriageway (a yard, a dirt shoulder): the terrain height is right
		return v
	var out := v.duplicate()
	if OS.get_cmdline_user_args().has("--parklog"):
		print("PARK dy=%.2f d_from_edge=%.2f" % [bp.y + 0.09 - v[1], bh + best - bh])
	var d := bh + best
	if d < bh - keep:                       # out in the lanes: to the edge
		var e := Vector2(bp.x, bp.z) + bn * (bh - keep)
		out[0] = e.x
		out[2] = e.y
	out[1] = bp.y + 0.09                    # the road surface (streamer RANK + 0.06 above the centreline points)
	return out


## Overhead wires between the poles of a run: three conductors sagging 0.9 m at 8.55 m, a cable bundle lower down.
func _wires(wires: Array, out: Dictionary) -> void:
	var t := [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array(), PackedVector2Array(), PackedInt32Array()]
	for w in wires:
		var p: PackedFloat32Array = w[1]
		var n := p.size() / 3
		var offs := [[-0.7, 8.55, 0.9], [0.0, 8.55, 0.9], [0.7, 8.55, 0.9]]
		if w[0] == 2:
			offs.append([0.35, 6.0, 1.6])
		for i in n - 1:
			var a := Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2])
			var b := Vector3(p[i * 3 + 3], p[i * 3 + 4], p[i * 3 + 5])
			if a.distance_to(b) > 60.0:
				continue
			var dirw := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
			var side := Vector3(dirw.z, 0, -dirw.x)
			for o in offs:
				var prev := Vector3.ZERO
				for s_ in 11:
					var f := s_ / 10.0
					var q := a.lerp(b, f) + side * float(o[0]) + Vector3(0, float(o[1]) - float(o[2]) * 4.0 * f * (1.0 - f), 0)
					if s_ > 0:
						var up := Vector3(0, 0.012, 0)
						_quad(t, prev - up, q - up, q + up, prev + up, side, Color(0.02, 0.02, 0.02), Vector2.ZERO, Vector2.ZERO,
							Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
						_quad(t, q - up, prev - up, prev + up, q + up, -side, Color(0.02, 0.02, 0.02), Vector2.ZERO, Vector2.ZERO,
							Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
					prev = q
	if (t[0] as PackedVector3Array).is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = t[0]
	arr[Mesh.ARRAY_NORMAL] = t[1]
	arr[Mesh.ARRAY_COLOR] = t[2]
	arr[Mesh.ARRAY_INDEX] = t[5]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	out["wires"] = m


## The same mesh with automatic levels of detail (Godot picks a coarser one as it gets smaller on screen):
## a parked bike of 8 000 triangles drops to a few hundred a street away.
static func _with_lods(m: Mesh) -> Mesh:
	if m == null or not (m is ArrayMesh):
		return m
	var im := ImporterMesh.new()
	for si in m.get_surface_count():
		var arr := m.surface_get_arrays(si)
		if arr[Mesh.ARRAY_INDEX] == null:
			var ix := PackedInt32Array()
			ix.resize((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
			for i in ix.size():
				ix[i] = i
			arr[Mesh.ARRAY_INDEX] = ix
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, m.surface_get_material(si))
	im.generate_lods(25.0, 60.0, [])
	return im.get_mesh()


static func _gltf_mesh(path: String) -> Mesh:
	if not ResourceLoader.exists(path):
		return null
	var sc := (load(path) as PackedScene).instantiate()
	var found: Mesh = null
	for n in sc.find_children("*", "MeshInstance3D", true, false):
		found = (n as MeshInstance3D).mesh
		break
	sc.free()
	return found


## Yards: paver forecourts, concrete yards and footpath corners with skirts into the ground, plastered compound
## walls with a coping, and trees (two LODs).
func _yards(yards: Array, out: Dictionary, g: Array = [], roads: Array = []) -> void:
	var ysegs := _road_segs(roads)
	var pav := [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array(), PackedVector2Array(), PackedInt32Array()]
	var con := [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array(), PackedVector2Array(), PackedInt32Array()]
	var skirt := [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array(), PackedVector2Array(), PackedInt32Array()]
	var wall := [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array(), PackedVector2Array(), PackedInt32Array()]
	var faces := PackedVector3Array()
	var trees := {}
	var bikes := {}
	var lots: Array = []
	var gate := {}
	var paints := [Color(0.95, 0.9, 0.82), Color(0.93, 0.6, 0.6), Color(0.62, 0.84, 0.68), Color(0.62, 0.76, 0.92),
		Color(0.95, 0.85, 0.55), Color(0.88, 0.88, 0.86), Color(0.8, 0.72, 0.9)]
	for yd in yards:
		var kind: int = yd[0]
		var p: PackedFloat32Array = yd[1]
		var n := p.size() / 3
		var yp := PackedVector2Array()                   # (a yard or a wall in a landmark's clear outline: it goes
		for i in n:                                      #  with the buildings there, the landmark has its own)
			yp.append(Vector2(p[i * 3], p[i * 3 + 2]))
		if _in_clear(yp) or _over_parking(yp):
			continue
		if kind == 1 or kind == 2 or kind == 6:
			var t: Array = con if kind == 2 else pav
			for i in range(0, n - 2, 3):
				var a := Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2])
				var b := Vector3(p[i * 3 + 3], p[i * 3 + 4], p[i * 3 + 5])
				var c := Vector3(p[i * 3 + 6], p[i * 3 + 7], p[i * 3 + 8])
				if _cut_yards and _in_opening((a.x + b.x + c.x) / 3.0, (a.z + b.z + c.z) / 3.0):
					continue                             # (a paved front left on a bunk's way in: 0.26 m up at Sundarapuram)
				if (b - a).cross(c - a).y < 0.0:
					var tmp := b
					b = c
					c = tmp
				var vi: int = t[0].size()
				t[0].append_array([a, c, b])
				t[1].append_array([Vector3.UP, Vector3.UP, Vector3.UP])
				t[2].append_array([Color.WHITE, Color.WHITE, Color.WHITE])
				t[3].append_array([Vector2(a.x, a.z) / 2.0, Vector2(c.x, c.z) / 2.0, Vector2(b.x, b.z) / 2.0])
				t[4].append_array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
				t[5].append_array([vi, vi + 1, vi + 2])
				faces.append_array([a, c, b])
		elif kind > 100:
			if (kind == 101 or kind == 102) and not bike_meshes.is_empty():
				var row := _park_bikes(p, kind == 101, bikes)
				if not row.is_empty() and not g.is_empty() and not _bare_bikes:
					_bike_pad(row, p, g, con, faces)
			var cen := Vector3.ZERO                          # (its middle: the banks go away from it)
			for i in n:
				cen += Vector3(p[i * 3], 0, p[i * 3 + 2])
			cen /= maxf(n, 1)
			for i in n - 1:
				if g.is_empty():
					break
				var a2 := Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2])
				var b2 := Vector3(p[i * 3 + 3], p[i * 3 + 4], p[i * 3 + 5])
				var e2 := b2 - a2
				var o := Vector3(e2.z, 0, -e2.x).normalized()
				if ((a2 + b2) * 0.5 - cen).dot(o) < 0.0:
					o = -o
				if _cut_yards and _in_opening((a2.x + b2.x) * 0.5, (a2.z + b2.z) * 0.5):
					continue                                    # (its edge on a bunk's way in: gone with it)
				_apron(skirt, faces, g, a2, b2, o, o, EARTH)    # a bank off its edge, not a drop
				if kind == 106 and not _oldbanks and _on_asphalt((a2 + b2) * 0.5 + o * 0.32, g):
					var dk := o * 0.3 - Vector3(0, 0.18, 0)     # (a corner at a junction: its kerb slopes to the asphalt;
					var kc := Color(0.62, 0.61, 0.58)           #  a slot of bare land lay open between them)
					_quad(skirt, a2, b2, b2 + dk, a2 + dk, Vector3.UP, kc, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
					_quad(skirt, b2, a2, a2 + dk, b2 + dk, Vector3.UP, kc, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
					faces.append_array([a2, b2, b2 + dk, a2, b2 + dk, a2 + dk])
			for i in n - 1:
				var a := Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2])
				var b := Vector3(p[i * 3 + 3], p[i * 3 + 4], p[i * 3 + 5])
				if _cut_yards and _in_opening((a.x + b.x) * 0.5, (a.z + b.z) * 0.5):
					continue
				var e := b - a
				var nrm := Vector3(e.z, 0, -e.x).normalized()
				var dn := Vector3(0, -0.6, 0)
				_quad(skirt, a, b, b + dn, a + dn, nrm, Color(0.5, 0.48, 0.45), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
				_quad(skirt, b, a, a + dn, b + dn, -nrm, Color(0.5, 0.48, 0.45), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		elif kind == 3 or kind == 5:
			if not _old_lots:
				var lp := _lot_poly(p, out)
				if not lp.is_empty():
					lp.append(_lot_gate(p, ysegs, lp[1]))
					lots.append(lp)
					gate = lp[2]
					if "--lotlog" in OS.get_cmdline_user_args():
						print("LOT by %s, %d corners, gate %s" % [lp[1].get("name", ""), (lp[0] as PackedVector2Array).size(), str(gate.get("at", "none"))])
			var h := 1.5 if kind == 3 else 2.4
			var th := 0.12
			var col: Color = paints[int(absf(p[0] * 0.37 + p[2] * 0.91)) % paints.size()] if kind == 3 else Color(0.88, 0.87, 0.83)
			var along := 0.0
			var runs: Array = []                          # [a, b]: the wall's straight runs, a gateway left out of one
			for i in n - 1:
				var a0 := Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2])
				var b0 := Vector3(p[i * 3 + 3], p[i * 3 + 4], p[i * 3 + 5])
				if not gate.is_empty() and int(gate["i"]) == i:
					var t0: float = gate["t0"]
					var t1: float = gate["t1"]
					if t0 > 0.05:
						runs.append([a0, a0.lerp(b0, t0)])
					if t1 < 0.95:
						runs.append([a0.lerp(b0, t1), b0])
				else:
					runs.append([a0, b0])
			gate = {}
			for run in runs:
				var a: Vector3 = run[0]
				var b: Vector3 = run[1]
				var e := Vector3(b.x - a.x, 0, b.z - a.z)
				var L := e.length()
				if L < 0.05:
					continue
				var s := Vector3(e.z, 0, -e.x) / L * th
				var lo := Vector3(0, -0.5, 0)
				var hi := Vector3(0, h, 0)
				for side in [s, -s]:
					var nrm: Vector3 = side.normalized()
					_quad(wall, a + side + lo, b + side + lo, b + side + hi, a + side + hi, nrm, col,
						Vector2(along, -0.5), Vector2(along + L, -0.5), Vector2(along + L, h), Vector2(along, h), Vector2.ZERO)
				# coping: a slightly wider cap in grey
				var cs := s * 1.6
				var ch := Vector3(0, h + 0.07, 0)
				_quad(wall, a + cs + ch, b + cs + ch, b - cs + ch, a - cs + ch, Vector3.UP, Color(0.6, 0.59, 0.56),
					Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
				for side in [cs, -cs]:
					_quad(wall, a + side + hi, b + side + hi, b + side + ch, a + side + ch, side.normalized(), Color(0.6, 0.59, 0.56),
						Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
				faces.append_array([a + s + lo, b + s + lo, b + s + hi, a + s + lo, b + s + hi, a + s + hi])
				along += L
		elif kind == 4 and not tree_meshes.is_empty():
			if fmod(absf(p[0] * 3.7 + p[2] * 1.3), 1.0) > 0.6:     # thin the planting a little
				continue
			var q := Vector3(p[0], p[1] - 0.1, p[2])
			if _on_road(q.x, q.z, ysegs, 0.6) or in_parking(q.x, q.z):
				continue
			var hsh := absf(sin(q.x * 12.9898 + q.z * 78.233) * 43758.5453)
			var ti := int(hsh) % tree_meshes.size()
			var sc := 0.75 + fmod(hsh, 1.0) * 0.6
			var tkey := Vector3i(ti, floori(q.x / LIFE_CELL), floori(q.z / LIFE_CELL))
			if not trees.has(tkey):
				trees[tkey] = []
			trees[tkey].append(Transform3D(Basis(Vector3.UP, fmod(hsh * 7.0, TAU)).scaled(Vector3(sc, sc, sc)), q))
	if not g.is_empty():                                 # (a landmark's own parking: its outline, in the tile its
		var tk: Vector2i = g[0]                          #  middle is in)
		var ts: float = g[4]
		for lm in landmarks:
			if not lm.has("parking"):
				continue
			var pp := _parking_poly(lm)
			var pc := Vector2.ZERO
			for q in pp:
				pc += q
			pc /= pp.size()
			if floori(pc.x / ts) == tk.x and floori(pc.y / ts) == tk.y:
				lots.append([pp, lm])
	var lot_cars: Array = []
	var lot_bays: Array = []
	for lp in lots:
		_lot(lp, g, con, faces, bikes, lot_cars, lot_bays)
	out["lot_cars"] = lot_cars
	out["lot_bays"] = lot_bays
	for pair in [["pave_mesh", pav], ["yard_mesh", con], ["skirt_mesh", skirt], ["wall_mesh", wall]]:
		var t2: Array = pair[1]
		if (t2[0] as PackedVector3Array).is_empty():
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = t2[0]
		arr[Mesh.ARRAY_NORMAL] = t2[1]
		arr[Mesh.ARRAY_COLOR] = t2[2]
		arr[Mesh.ARRAY_TEX_UV] = t2[3]
		arr[Mesh.ARRAY_INDEX] = t2[5]
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out[pair[0]] = m
	if not faces.is_empty():
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		shape.backface_collision = true
		out["yard_shape"] = shape
	var tm := []
	for tkey in trees:
		var card: Mesh = tree_cards[tkey.x] if tkey.x < tree_cards.size() else null
		for lod in (4 if card else 3):                  # 0 near, 1 far, 2 the near set's shadow from the far mesh, 3 card
			var mm := _MM.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = card if lod == 3 else tree_meshes[tkey.x][mini(lod, 1)]
			mm.instance_count = trees[tkey].size()
			for i in trees[tkey].size():
				mm.set_instance_transform(i, trees[tkey][i])
			tm.append([mm, lod, card != null])
	out["trees"] = tm
	var bm2 := []
	var pb: Array = []
	for bi in bikes:
		bikes[bi] = (bikes[bi] as Array).filter(func(x: Transform3D) -> bool: return not _by_leg(out, x.origin.x, x.origin.z))
		if bikes[bi].is_empty():
			continue
		var mm := _MM.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = bike_meshes[bi]
		mm.instance_count = bikes[bi].size()
		for i in bikes[bi].size():
			mm.set_instance_transform(i, bikes[bi][i])
			if bi < bike_boxes.size():                # (solid, as the street's parked vehicles are)
				pb.append([bikes[bi][i], bike_boxes[bi]])
		bm2.append(mm)
	out["bikes"] = bm2
	out["parked_bikes"] = pb


## Parking by the big public places (the user, 2026-12-30, at the private hospital: "why is it empty land, make it
## vehicle parking, as usually happens in India"): a closed compound wall with no building in it, 25-6000 m², near
## one of these, is the place's parking: concrete, rows of two-wheelers nose to the wall and down the middle, a row of
## cars where it's wide enough, some bays empty. (--oldlots: the bare ground, as before)
const LOT_PLACES := ["hospital", "hospital_private", "mall_avinashi", "mall_sathy", "collectorate", "psg_tech",
	"codissia", "stadium", "station", "bus_central", "bus_town", "airport"]
var _old_lots := "--oldlots" in OS.get_cmdline_user_args()


## The wall's ground plan as a polygon, if it's a lot (closed, empty, by one of LOT_PLACES); else empty. With it,
## the landmark's own pad (the building and its front, in the landmark's frame) for keeping vehicles off it.
func _lot_poly(p: PackedFloat32Array, out: Dictionary) -> Array:
	var n := p.size() / 3
	if n < 3:
		return []
	var gap := Vector2(p[0] - p[(n - 1) * 3], p[2] - p[(n - 1) * 3 + 2]).length()
	if gap > 45.0:                                       # (closed, or a U with its open side to the place)
		return []
	var poly := PackedVector2Array()
	var c := Vector2.ZERO
	for i in (n - 1 if gap < 1.5 else n):
		poly.append(Vector2(p[i * 3], p[i * 3 + 2]))
		c += poly[-1]
	c /= poly.size()
	var area := 0.0
	for i in poly.size():
		area += poly[i].cross(poly[(i + 1) % poly.size()])
	area = absf(area) * 0.5
	if area < 250.0 or area > 6000.0:
		return []
	var near := {}
	for lm in landmarks:
		if String(lm.get("name", "")) in LOT_PLACES and Vector2(float(lm["x"]), float(lm["z"])).distance_to(c) < 110.0:
			near = lm
			break
	if near.is_empty():
		return []
	for bi in out.get("bldinfo", []):                   # (a building in it: a house's or a mill's own compound)
		if Geometry2D.is_point_in_polygon(Vector2((bi[1] as Vector2).x, (bi[1] as Vector2).y), poly):
			return []
	return [poly, near]


## The lot's way in (the user, 2026-12-30: "give road open", driven to over the open ground): 6 m left out of the
## wall run nearest a road, where it's nearest; {i: the run, t0, t1: the gap along it, at: its middle}.
const LOT_GATE := 6.0
static func _off_pad(lm: Dictionary, q: Vector2, grow: float) -> bool:
	var pad: Array = lm.get("pad", [-1, 1, -1, 1])
	var d := (q - Vector2(float(lm["x"]), float(lm["z"]))).rotated(float(lm.get("yaw", 0.0)))
	return d.x < float(pad[0]) - grow or d.x > float(pad[1]) + grow or d.y < float(pad[2]) - grow or d.y > float(pad[3]) + grow


func _lot_gate(p: PackedFloat32Array, segs: Array, lm: Dictionary) -> Dictionary:
	var n := p.size() / 3
	var best := INF
	var out := {}
	for i in n - 1:
		var a := Vector2(p[i * 3], p[i * 3 + 2])
		var b := Vector2(p[i * 3 + 3], p[i * 3 + 5])
		var L := a.distance_to(b)
		if L < LOT_GATE + 1.0:
			continue
		for k in 9:                                      # (along the run: the point of it nearest a road)
			var t := lerpf((LOT_GATE * 0.5 + 0.5) / L, 1.0 - (LOT_GATE * 0.5 + 0.5) / L, k / 8.0)
			var q := a.lerp(b, t)
			if not _off_pad(lm, q, LOT_GATE):            # (not a run under the place's own building or its front)
				continue
			var d := INF
			for sg in segs:
				var s0: Vector3 = sg[0]
				var s1: Vector3 = sg[1]
				d = minf(d, Geometry2D.get_closest_point_to_segment(q, Vector2(s0.x, s0.z), Vector2(s1.x, s1.z)).distance_to(q))
			if d < best:
				best = d
				out = {"i": i, "t0": t - LOT_GATE * 0.5 / L, "t1": t + LOT_GATE * 0.5 / L, "at": q}
	return out


## Fills the lot: concrete over it (1 m squares on the ground), and its rows of vehicles.
func _lot(lp: Array, g: Array, con: Array, faces: PackedVector3Array, bikes: Dictionary, cars: Array, bays: Array) -> void:
	var poly: PackedVector2Array = lp[0]
	var lm: Dictionary = lp[1]
	var lpos := Vector2(float(lm["x"]), float(lm["z"]))
	var pad: Array = lm.get("pad", [-1, 1, -1, 1])
	var lyaw := float(lm.get("yaw", 0.0))
	var off_pad := func(q: Vector2) -> bool: return _off_pad(lm, q, 1.5)   # (not on the landmark's building and front)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for q in poly:
		lo = lo.min(q)
		hi = hi.max(q)
	var gy := func(x: float, z: float) -> float: return _ground_at(g, x, z) + 0.05
	for ix in range(floori(lo.x), ceili(hi.x)):
		for iz in range(floori(lo.y), ceili(hi.y)):
			if not Geometry2D.is_point_in_polygon(Vector2(ix + 0.5, iz + 0.5), poly):
				continue
			var a := Vector3(ix, gy.call(ix, iz), iz)
			var b := Vector3(ix + 1, gy.call(ix + 1, iz), iz)
			var c := Vector3(ix + 1, gy.call(ix + 1, iz + 1), iz + 1)
			var d := Vector3(ix, gy.call(ix, iz + 1), iz + 1)
			for tri in [[a, c, d], [a, b, c]]:              # (clockwise from above: Godot's front)
				var vi: int = con[0].size()
				con[0].append_array(tri)
				con[1].append_array([Vector3.UP, Vector3.UP, Vector3.UP])
				con[2].append_array([Color.WHITE, Color.WHITE, Color.WHITE])
				for v3 in tri:
					con[3].append(Vector2(v3.x, v3.z) / 2.0)
					con[4].append(Vector2.ZERO)
				con[5].append_array([vi, vi + 1, vi + 2])
				faces.append_array(tri)
	# its rows: along its longest side, from that wall across to the far one
	var best := 0.0
	var dir := Vector2.RIGHT
	var base := poly[0]
	for i in poly.size():
		var e := poly[(i + 1) % poly.size()] - poly[i]
		if e.length() > best:
			best = e.length()
			dir = e.normalized()
			base = poly[i]
	var across := Vector2(-dir.y, dir.x)
	var mid := Vector2.ZERO
	for q in poly:
		mid += q
	mid /= poly.size()
	if (mid - base).dot(across) < 0.0:
		across = -across
	var depth := 0.0
	for q in poly:
		depth = maxf(depth, (q - base).dot(across))
	var gate: Dictionary = lp[2] if lp.size() > 2 else {}
	if not gate.is_empty():                              # (his bay: inside the way in, a little to one side, facing
		var gin: Vector2 = (mid - (gate["at"] as Vector2)) #  out, kept clear; hospital.gd parks his vehicle in it)
		var wall_d: Vector2 = Vector2.ZERO
		for i in poly.size():
			var e2 := poly[(i + 1) % poly.size()] - poly[i]
			if Geometry2D.get_closest_point_to_segment(gate["at"], poly[i], poly[(i + 1) % poly.size()]).distance_to(gate["at"]) < 0.5:
				wall_d = e2.normalized()
				break
		var nin := Vector2(-wall_d.y, wall_d.x) if wall_d != Vector2.ZERO else gin.normalized()
		if nin.dot(gin) < 0.0:
			nin = -nin
		var bq: Vector2 = (gate["at"] as Vector2) + nin * 5.0 + wall_d * 2.0
		if Geometry2D.is_point_in_polygon(bq, poly):
			bays.append([Vector3(bq.x, gy.call(bq.x, bq.y), bq.y), Vector3(-nin.x, 0.0, -nin.y), String(lm.get("name", ""))])
	var inside := func(q: Vector2, half_len: float, half_w: float) -> bool:   # (the whole vehicle, and a little round it)
		if not gate.is_empty() and q.distance_to(gate["at"]) < LOT_GATE + half_len + 1.5:
			return false                                 # (the way in kept clear)
		for cx in [-1.0, 1.0]:
			for cz in [-1.0, 1.0]:
				var k: Vector2 = q + across * (half_len + 0.3) * cx + dir * (half_w + 0.2) * cz
				if not Geometry2D.is_point_in_polygon(k, poly) or not off_pad.call(k):
					return false
		return true
	var hsh := func(q: Vector2, salt: float) -> float: return fposmod(sin(q.x * 12.9898 + q.y * 78.233 + salt) * 43758.5453, 1.0)
	var car_kinds: Array = []
	for nm in ["fleet_hatchback", "fleet_sedan", "fleet_auto"]:
		var ki := life_names.find(nm)
		if ki >= 0 and ki < life_meshes.size() and life_meshes[ki] != null:
			car_kinds.append(ki)
	var rows: Array = []                                 # [how far across, "bikes" | "cars"]
	var at := 1.3
	var row_i := 0
	while at < depth - 1.0:
		var cars_here := row_i % 3 == 2 and depth > 14.0 and not car_kinds.is_empty() and at + 5.0 < depth - 1.0
		if cars_here:
			rows.append([at + 2.5, "cars"])
			at += 5.0 + 3.5
		else:
			rows.append([at, "bikes"])
			at += 2.2 + (3.2 if row_i % 2 == 1 else 0.4)   # (two rows back to back, then an aisle)
		row_i += 1
	for r in rows:
		var w: float = r[0]
		var is_car: bool = r[1] == "cars"
		var pitch := 2.7 if is_car else 0.85
		var t := 0.6
		while t < best:
			var q := base + dir * t + across * w
			t += pitch
			var j: float = hsh.call(q, 1.0)
			if j < (0.3 if is_car else 0.18):              # (a bay empty)
				continue
			if is_car:
				if not inside.call(q, 2.4, 1.0):
					continue
				var ki: int = car_kinds[int(j * 997.0) % car_kinds.size()]
				var fwd := across if j > 0.6 else -across
				var yaw := atan2(fwd.y, fwd.x)              # (the model's length is its own x: nose-in, side by side)
				var y: float = gy.call(q.x, q.y)
				cars.append([ki, PackedFloat32Array([q.x, y, q.y, yaw, 1.0, 1.0])])
			else:
				if bike_meshes.is_empty() or not inside.call(q, 1.0, 0.35):
					continue
				var bi := int(j * 7919.0) % bike_meshes.size()
				var a3 := Vector3(across.x, 0, across.y)
				var basis := Basis.looking_at(a3 if j > 0.55 else -a3, Vector3.UP).rotated(Vector3.UP, PI * 0.5 + (j - 0.5) * 0.3)
				if not bikes.has(bi):
					bikes[bi] = []
				bikes[bi].append(Transform3D(basis, Vector3(q.x, gy.call(q.x, q.y) + 0.02, q.y)))


## Parked two-wheelers in a forecourt (shops: 2–5) or a house yard (0–2): a row along the yard's long side, nose
## towards the building, each a little askew.
## Under the yard's parked two-wheelers, a concrete pad (the user, 2027-01-02: "parking, not bare wall": the bikes
## stood on the sand): the row's length and a bike's length plus a little, in 1 m squares on the ground, only inside
## the yard. (--barebikes: on the ground as before)
var _bare_bikes := "--barebikes" in OS.get_cmdline_user_args()
func _bike_pad(row: Dictionary, p: PackedFloat32Array, g: Array, con: Array, faces: PackedVector3Array) -> void:
	var poly := PackedVector2Array()
	var n := p.size() / 3
	for i in n:
		poly.append(Vector2(p[i * 3], p[i * 3 + 2]))
	var c: Vector3 = row["c"]
	var dir: Vector3 = row["dir"]
	var across := Vector3(dir.z, 0, -dir.x)
	var half_l := float(row["len"]) * 0.5 + 0.6
	var gy := func(q: Vector3) -> Vector3: return Vector3(q.x, _ground_at(g, q.x, q.z) + 0.045, q.z)
	var steps := ceili(half_l * 2.0)
	for i in steps:
		for j in 3:                                      # (three 0.9 m strips across: 2.7 m, a bike's length and room)
			var u0 := -half_l + i * (half_l * 2.0 / steps)
			var u1 := u0 + half_l * 2.0 / steps
			var v0 := -1.35 + j * 0.9
			var v1 := v0 + 0.9
			var m := c + dir * ((u0 + u1) * 0.5) + across * ((v0 + v1) * 0.5)
			if not Geometry2D.is_point_in_polygon(Vector2(m.x, m.z), poly):
				continue
			var a: Vector3 = gy.call(c + dir * u0 + across * v0)
			var b: Vector3 = gy.call(c + dir * u1 + across * v0)
			var cc: Vector3 = gy.call(c + dir * u1 + across * v1)
			var d: Vector3 = gy.call(c + dir * u0 + across * v1)
			_quad(con, a, b, cc, d, Vector3.UP, Color.WHITE, Vector2(a.x, a.z) / 2.0, Vector2(b.x, b.z) / 2.0,
				Vector2(cc.x, cc.z) / 2.0, Vector2(d.x, d.z) / 2.0, Vector2.ZERO)
			faces.append_array([a, b, cc, a, cc, d])


func _park_bikes(p: PackedFloat32Array, shop: bool, bikes: Dictionary) -> Dictionary:
	var n := p.size() / 3
	if n < 4:
		return {}
	# only inside a closed compound: an open wall (a front wall alone, a U open to the street) has its middle on the
	# footpath or the road, where bikes were standing in the traffic
	if Vector2(p[0] - p[(n - 1) * 3], p[2] - p[(n - 1) * 3 + 2]).length() > 0.5:
		return {}
	var poly := PackedVector2Array()
	for i in n - 1:
		poly.append(Vector2(p[i * 3], p[i * 3 + 2]))
	var c := Vector3.ZERO
	var best := 0.0
	var dir := Vector3.RIGHT
	for i in n - 1:
		var a := Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2])
		var b := Vector3(p[i * 3 + 3], p[i * 3 + 4], p[i * 3 + 5])
		c += a
		var e := Vector3(b.x - a.x, 0, b.z - a.z)
		if e.length() > best:
			best = e.length()
			dir = e.normalized()
	c /= n - 1
	if not (is_finite(c.x) and is_finite(c.z)):
		return {}
	var h := fposmod(absf(sin(c.x * 12.9898 + c.z * 78.233) * 43758.5453), 1000.0)
	var count := (2 + int(h) % 4) if shop else (int(h) % 3)
	count = mini(count, int(best / 0.9) - 1)
	var across := Vector3(dir.z, 0, -dir.x)
	var placed := 0
	for k in count:
		var q := c + dir * ((k - (count - 1) * 0.5) * 0.9) + Vector3(0, 0.02, 0)
		if not Geometry2D.is_point_in_polygon(Vector2(q.x, q.z), poly):     # the whole bike inside the yard
			continue
		if not Geometry2D.is_point_in_polygon(Vector2(q.x, q.z) + Vector2(dir.z, -dir.x) * 1.0, poly) \
				or not Geometry2D.is_point_in_polygon(Vector2(q.x, q.z) - Vector2(dir.z, -dir.x) * 1.0, poly):
			continue
		var jit := fmod(h * (k + 3.1), 1.0)
		var bi := posmod(int(h * (k + 1.7)), bike_meshes.size())
		var basis := Basis.looking_at(across if jit > 0.5 else -across, Vector3.UP).rotated(Vector3.UP, PI * 0.5 + (jit - 0.5) * 0.35)
		if not bikes.has(bi):
			bikes[bi] = []
		bikes[bi].append(Transform3D(basis, q))
		placed += 1
	if placed == 0:
		return {}
	return {"c": Vector3(c.x, 0.0, c.z), "dir": dir, "len": count * 0.9}


static func _mat(c: Color, metal := 0.0, rough := 0.6, emit := Color.BLACK, energy := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = energy
	return m


static func _box(st: SurfaceTool, size: Vector3, at: Vector3) -> void:
	var b := BoxMesh.new()
	b.size = size
	st.append_from(b, 0, Transform3D(Basis(), at))


## Traffic signal: black-and-yellow pole at the left kerb, a head on the pole and one on the arm over the road (+x),
## lenses facing the oncoming driver (+z); green lit.
func _signal() -> ArrayMesh:
	var am := ArrayMesh.new()
	var parts := [
		[_mat(Color(0.12, 0.12, 0.12), 0.5, 0.5), func(st):
			var pole := CylinderMesh.new()
			pole.top_radius = 0.08
			pole.bottom_radius = 0.1
			pole.height = 5.6
			pole.radial_segments = 10
			st.append_from(pole, 0, Transform3D(Basis(), Vector3(0, 2.8, 0)))
			_box(st, Vector3(3.6, 0.12, 0.12), Vector3(1.8, 5.5, 0))
			_box(st, Vector3(0.36, 1.05, 0.28), Vector3(0, 3.1, 0.2))
			_box(st, Vector3(0.36, 1.05, 0.28), Vector3(3.3, 4.85, 0.0))],
		[_mat(Color(0.85, 0.7, 0.05), 0.2, 0.5), func(st):
			for k in 4:
				_box(st, Vector3(0.22, 0.3, 0.22), Vector3(0, 0.35 + k * 0.6, 0))],
		[_lens(Color(1.0, 0.08, 0.04), 0), func(st):
			_box(st, Vector3(0.22, 0.22, 0.04), Vector3(0, 3.45, 0.35))
			_box(st, Vector3(0.22, 0.22, 0.04), Vector3(3.3, 5.2, 0.15))],
		[_lens(Color(1.0, 0.6, 0.05), 1), func(st):
			_box(st, Vector3(0.22, 0.22, 0.04), Vector3(0, 3.1, 0.35))
			_box(st, Vector3(0.22, 0.22, 0.04), Vector3(3.3, 4.85, 0.15))],
		[_lens(Color(0.1, 1.0, 0.45), 2), func(st):
			_box(st, Vector3(0.22, 0.22, 0.04), Vector3(0, 2.75, 0.35))
			_box(st, Vector3(0.22, 0.22, 0.04), Vector3(3.3, 4.5, 0.15))],
	]
	return _parts_mesh(am, parts)


## Bus shelter: four posts, a sloping roof, a back panel and a bench; 4 m along the kerb (x), open to the road (+z).
func _shelter() -> ArrayMesh:
	var am := ArrayMesh.new()
	var parts := [
		[_mat(Color(0.55, 0.56, 0.57), 0.7, 0.4), func(st):
			for sx in [-1.9, 1.9]:
				for sz in [-0.65, 0.55]:
					_box(st, Vector3(0.08, 2.6, 0.08), Vector3(sx, 1.3, sz))
			_box(st, Vector3(3.6, 0.06, 0.4), Vector3(0, 0.45, -0.4))
			for sx in [-1.5, 0.0, 1.5]:
				_box(st, Vector3(0.06, 0.45, 0.3), Vector3(sx, 0.22, -0.4))],
		[_mat(Color(0.1, 0.3, 0.55), 0.3, 0.5), func(st):
			_box(st, Vector3(4.3, 0.08, 1.9), Vector3(0, 2.66, -0.05))
			_box(st, Vector3(3.8, 0.4, 0.04), Vector3(0, 2.4, 0.86))],
		[_mat(Color(0.75, 0.82, 0.85, 1.0), 0.0, 0.1), func(st):
			_box(st, Vector3(3.8, 1.6, 0.03), Vector3(0, 1.45, -0.68))],
	]
	return _parts_mesh(am, parts)


## Speed breaker: a 3 m hump, 0.1 m high, 1 m across (scaled to the road width), painted yellow and black.
func _breaker() -> ArrayMesh:
	var am := ArrayMesh.new()
	var prof := [[-1.5, 0.0], [-0.9, 0.06], [-0.3, 0.1], [0.3, 0.1], [0.9, 0.06], [1.5, 0.0]]
	for col_i in 2:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n := 10
		for k in n:
			if k % 2 != col_i:
				continue
			var x0 := -0.5 + float(k) / n
			var x1 := x0 + 1.0 / n
			for i in prof.size() - 1:
				var z0: float = prof[i][0]
				var y0: float = prof[i][1]
				var z1: float = prof[i + 1][0]
				var y1: float = prof[i + 1][1]
				var a := Vector3(x0, y0, z0)
				var b := Vector3(x1, y0, z0)
				var c := Vector3(x1, y1, z1)
				var d := Vector3(x0, y1, z1)
				var nrm := (c - b).cross(a - b).normalized()
				if nrm.y < 0:
					nrm = -nrm
				st.set_normal(nrm)
				for q in [a, c, b, a, d, c]:
					st.add_vertex(q)
		st.commit(am)
		am.surface_set_material(am.get_surface_count() - 1,
			_mat(Color(0.9, 0.72, 0.05) if col_i == 0 else Color(0.05, 0.05, 0.05), 0.0, 0.7))
	return am


func _parts_mesh(am: ArrayMesh, parts: Array) -> ArrayMesh:
	for pt in parts:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		(pt[1] as Callable).call(st)
		st.commit(am)
		am.surface_set_material(am.get_surface_count() - 1, pt[0])
	return am


func _quad(t: Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3, nrm: Vector3, col: Color,
		ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2, u2: Vector2) -> void:
	var i: int = t[0].size()
	t[0].append_array([a, b, c, d])
	t[1].append_array([nrm, nrm, nrm, nrm])
	t[2].append_array([col, col, col, col])
	t[3].append_array([ua, ub, uc, ud])
	t[4].append_array([u2, u2, u2, u2])
	if (b - a).cross(c - a).dot(nrm) > 0.0:
		t[5].append_array([i, i + 2, i + 1, i, i + 3, i + 2])
	else:
		t[5].append_array([i, i + 1, i + 2, i, i + 2, i + 3])


func _tri(t: Array, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var i: int = t[0].size()
	t[0].append_array([a, b, c])
	t[1].append_array([Vector3.UP, Vector3.UP, Vector3.UP])
	t[2].append_array([col, col, col])
	t[3].append_array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	t[4].append_array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	if (b - a).cross(c - a).dot(Vector3.UP) > 0.0:
		t[5].append_array([i, i + 2, i + 1])
	else:
		t[5].append_array([i, i + 1, i + 2])


# ----------------------------------------------------------------------------- main thread

## Worker threads don't make MultiMeshes (a renderer resource: made off the main thread, now and then it crashed the
## game as it started): they fill one of these with the same fields, and _instance makes the real one from it.
class _MM:
	var transform_format := MultiMesh.TRANSFORM_3D
	var mesh: Mesh
	var use_custom_data := false
	var xforms: Array[Transform3D] = []
	var custom: Array[Color] = []
	var real: MultiMesh
	var instance_count := 0:
		set(v):
			instance_count = v
			xforms.resize(v)
			custom.resize(v)

	func set_instance_transform(i: int, t: Transform3D) -> void:
		xforms[i] = t

	func set_instance_custom_data(i: int, c: Color) -> void:
		custom[i] = c



## The tile's parked vehicles you can take, each with its MultiMesh instance and its collision
## shape (the same order as parked_list), forgotten when the tile goes.
func _note_takeable(node: Node3D, parked_list: Array) -> void:
	if not node.has_meta("parked_rid"):
		return
	var by_key := {}
	for c in node.get_children():
		if c is MultiMeshInstance3D and c.has_meta("life_key"):
			by_key[c.get_meta("life_key")] = c
	var added := false
	for i in parked_list.size():
		var pk: Array = parked_list[i]
		if pk.size() < 5 or not by_key.has(pk[3]):
			continue
		takeable.append({"xf": pk[0], "key": pk[2], "mmi": by_key[pk[3]], "idx": pk[4], "prid": node.get_meta("parked_rid"),
			"shape": i, "node": node})
		added = true
	if added:
		node.tree_exiting.connect(func() -> void: takeable = takeable.filter(func(t: Dictionary) -> bool: return t["node"] != node))


## The parked vehicle you can take nearest `at` (within `r` m, flat): gone from the street (its instance and its
## collision), and what it was and where it stood returned ({} if none): city_test.gd puts your car there as it.
func take_parked(at: Vector3, r: float) -> Dictionary:
	var best := {}
	var bd := r
	for t in takeable:
		var o: Vector3 = (t["xf"] as Transform3D).origin
		var dd := Vector2(o.x - at.x, o.z - at.z).length()
		if dd < bd and is_instance_valid(t["mmi"]):
			bd = dd
			best = t
	if best.is_empty():
		return {}
	takeable.erase(best)
	var mmi := best["mmi"] as MultiMeshInstance3D
	mmi.multimesh.set_instance_transform(int(best["idx"]), Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3(0, -500, 0)))
	PhysicsServer3D.body_set_shape_disabled(best["prid"], int(best["shape"]), true)
	var o2: Vector3 = (best["xf"] as Transform3D).origin
	taken[Vector3i(roundi(o2.x * 2.0), 0, roundi(o2.z * 2.0))] = true
	return {"xf": best["xf"], "key": best["key"]}


## The real MultiMesh for a worker's _MM (made once, on the main thread).
func _real(x) -> MultiMesh:
	if x is MultiMesh or x == null:
		return x
	var m: _MM = x
	if m.real == null:
		var mm := MultiMesh.new()
		mm.transform_format = m.transform_format
		mm.use_custom_data = m.use_custom_data
		mm.mesh = m.mesh
		mm.instance_count = m.instance_count
		for i in m.instance_count:                     # (one at a time: the whole buffer in one call, packed on the
			mm.set_instance_transform(i, m.xforms[i])  #  worker, was tried 2026-12-04 and loaded tiles 2-4x slower,
			if m.use_custom_data:                      #  with longer frames: the renderer spreads these)
				mm.set_instance_custom_data(i, m.custom[i])
		m.real = mm
	return m.real


## Setting a tile up costs the main thread most of 100 ms (its meshes, MultiMeshes, collision): spread over frames,
## it pauses whenever this frame's share (TILE_BUDGET) is spent and goes on in the next; its ground and roads (and
## their collision) go in first, at once. It stays "queued" until done, and "loaded" (seen by traffic, the story)
## only when complete. A tile dropped meanwhile stops.
const TILE_BUDGET := 5000                  # µs of a frame for setting tiles up
var _budget_from := 0


## (measuring, 2026-12-04) each stretch of a tile's setup between two pauses, by what it builds: its main-thread time
## into Prof ("tile_<what>") and the longest one seen (stats "seg_max"), so a spike can be traced to its stretch.
var _seg_from := 0


func _seg(label: String) -> void:
	var us := Time.get_ticks_usec() - _seg_from
	Prof.totals["tile_" + label] = Prof.totals.get("tile_" + label, 0) + us
	var mx: Dictionary = stats.get("seg_max", {})
	if us > int(mx.get(label, 0)):
		mx[label] = us
		stats["seg_max"] = mx


func _due(node: Node3D, label := "?") -> bool:
	if not is_inside_tree():
		return true                                        # (the city is going: stop)
	_seg(label)
	if Time.get_ticks_usec() - _budget_from > TILE_BUDGET:
		await get_tree().process_frame
		_budget_from = Time.get_ticks_usec()
	_seg_from = Time.get_ticks_usec()
	return not is_instance_valid(node) or not node.is_inside_tree()


func _instance(k: Vector2i, d: Dictionary) -> void:
	if loaded.has(k) or d.is_empty():
		queued.erase(k)
		return
	_seg_from = Time.get_ticks_usec()
	var node := Node3D.new()
	node.name = "CBE_%d_%d" % [k.x, k.y]
	add_child(node)
	var gmi := MeshInstance3D.new()
	gmi.mesh = d["ground_mesh"]
	gmi.material_override = ground_mat
	node.add_child(gmi)
	if d.has("hmin"):
		tile_hmin[k] = float(d["hmin"])
	var step: float = float(index["hstep"])
	var cs := CollisionShape3D.new()
	cs.shape = d["ground_shape"]
	cs.scale = Vector3(step, 1, step)
	cs.position = Vector3(k.x * tile + tile * 0.5, 0, k.y * tile + tile * 0.5)
	_shape(node, cs, "ground")
	if d.has("road_mesh"):
		var rmi := MeshInstance3D.new()
		rmi.mesh = d["road_mesh"]
		rmi.material_override = road_mat
		rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(rmi)
		var rcs := CollisionShape3D.new()
		rcs.shape = d["road_shape"]
		_shape(node, rcs, "asphalt")
	for rr in d.get("rural", []):                             # earth, gravel, concrete: their own look and feel
		var smi := MeshInstance3D.new()
		smi.mesh = rr[1]
		smi.material_override = _surface_mat(str(rr[0]))
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(smi)
		var scs := CollisionShape3D.new()
		scs.shape = rr[2]
		_shape(node, scs, {"earth": "earth", "gravel": "gravel", "concrete": "concrete"}[rr[0]])
	if await _due(node, "ground_roads"):
		queued.erase(k)
		return
	if d.has("near_mesh"):
		var bmi := MeshInstance3D.new()
		bmi.mesh = d["near_mesh"]
		bmi.material_override = building_mat
		node.add_child(bmi)
	if d.has("far_mesh"):
		var fmi := MeshInstance3D.new()
		fmi.mesh = d["far_mesh"]
		fmi.material_override = building_mat
		fmi.visibility_range_begin = kit_range - 10.0
		node.add_child(fmi)
	for km in ([] if "--nokits" in OS.get_cmdline_user_args() else d.get("kits", [])):
		if await _due(node, "buildings_kits"):
			queued.erase(k)
			return
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = _real(km[0])
		if km[1] == 0:
			mmi.visibility_range_end = kit_near + 10.0
		else:
			mmi.visibility_range_begin = kit_near
			mmi.visibility_range_end = kit_range + 10.0
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mmi)
	if d.has("walk_mesh"):
		var wmi := MeshInstance3D.new()
		wmi.mesh = d["walk_mesh"]
		wmi.material_override = walk_mat
		wmi.visibility_range_end = 700.0
		node.add_child(wmi)
	if d.has("kerb_mesh") and not "--nokerbs" in OS.get_cmdline_user_args():
		var kmi := MeshInstance3D.new()
		kmi.mesh = d["kerb_mesh"]
		kmi.material_override = kerb_mat
		kmi.visibility_range_end = 500.0
		kmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(kmi)
	if d.has("walk_shape"):
		var wcs := CollisionShape3D.new()
		wcs.shape = d["walk_shape"]
		_shape(node, wcs)
	if d.has("junc_mesh"):
		var jmi := MeshInstance3D.new()
		jmi.mesh = d["junc_mesh"]
		jmi.material_override = road_mat
		jmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(jmi)
		var jcs := CollisionShape3D.new()
		jcs.shape = d["junc_shape"]
		_shape(node, jcs, "asphalt")
	for pm in d.get("props", []):
		if await _due(node, "walks_props"):
			queued.erase(k)
			return
		var pmi := MultiMeshInstance3D.new()
		pmi.multimesh = _real(pm)
		pmi.visibility_range_end = 350.0
		node.add_child(pmi)
	if d.has("hump_shape"):
		var hcs := CollisionShape3D.new()
		hcs.shape = d["hump_shape"]
		_shape(node, hcs, "asphalt")
	for pair in [["pave_mesh", walk_mat, 400.0], ["yard_mesh", yard_mat, 400.0], ["skirt_mesh", kerb_mat, 300.0], ["wall_mesh", wall_mat, 450.0]]:
		if d.has(pair[0]) and not "--noyards" in OS.get_cmdline_user_args():
			var ymi := MeshInstance3D.new()
			ymi.mesh = d[pair[0]]
			ymi.material_override = pair[1]
			ymi.visibility_range_end = pair[2]
			node.add_child(ymi)
	if d.has("yard_shape"):
		var ycs := CollisionShape3D.new()
		ycs.shape = d["yard_shape"]
		_shape(node, ycs, "ground")
	var skip := OS.get_cmdline_user_args()
	if forest_pause and await _due(node, "yards"):    # (a pause before the forest, and between its pieces: all
		queued.erase(k)                                    #  of it in one go was 130-580 ms of a frame, --spikelog)
		return
	for tr in ([] if "--notrees" in skip else d.get("forest", [])):   # (the forest pockets: their own, shorter ranges)
		if forest_pause and await _due(node, "forest"):
			queued.erase(k)
			return
		var fmi := MultiMeshInstance3D.new()
		fmi.set_meta("layer", ("Shrub%d" if tr[2] else "Forest%d") % tr[1])   # (for --tricensus)
		fmi.multimesh = _real(tr[0])
		var cr := FOREST_CELL * 0.71
		if tr[2] and tr[1] == 0:                      # shrubs: the full version close by...
			fmi.visibility_range_end = FOREST_NEAR + cr
			fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif tr[2]:                                    # ...the light one (a sixth of the triangles) to UNDER_FAR
			fmi.visibility_range_begin = FOREST_NEAR + cr - 4.0
			fmi.visibility_range_end = UNDER_FAR + cr
			fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif tr[1] == 0:
			fmi.visibility_range_end = FOREST_NEAR + cr
			fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif tr[1] == 2:
			fmi.visibility_range_end = FOREST_NEAR + cr
			fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		elif tr[1] == 1:
			fmi.visibility_range_begin = FOREST_NEAR + cr - 4.0
			fmi.visibility_range_end = FOREST_MID
			fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif tr[1] == 3:
			fmi.visibility_range_begin = FOREST_MID - 6.0
			fmi.visibility_range_end = FOREST_CARD
			fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:                                          # 4: every tree of the cell as the 96-triangle far canopy
			fmi.visibility_range_begin = FOREST_CARD - 6.0
			fmi.visibility_range_end = FOREST_FAR
			fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(fmi)
	for tr in ([] if "--notrees" in skip else d.get("trees", [])):
		if await _due(node, "trees"):
			queued.erase(k)
			return
		var tmi := MultiMeshInstance3D.new()
		tmi.multimesh = _real(tr[0])
		if tr[1] == 0:
			tmi.visibility_range_end = TREE_NEAR + LIFE_CELL * 0.71
			tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif tr[1] == 2:
			# the near trees' shadows come from the light far version (an eighth of the triangles)
			tmi.visibility_range_end = TREE_NEAR + LIFE_CELL * 0.71
			tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		elif tr[1] == 1:
			tmi.visibility_range_begin = TREE_NEAR + LIFE_CELL * 0.71 - 4.0
			tmi.visibility_range_end = TREE_CARD if tr.size() > 2 and tr[2] else 500.0
			tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:                                           # 3: the crown card
			tmi.visibility_range_begin = TREE_CARD - 6.0
			tmi.visibility_range_end = 500.0
			tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(tmi)
	if d.has("median_mesh") and not "--nokerbs" in OS.get_cmdline_user_args():
		var mdi := MeshInstance3D.new()
		mdi.mesh = d["median_mesh"]
		mdi.material_override = kerb_mat
		mdi.visibility_range_end = 600.0
		node.add_child(mdi)
		var mcs := CollisionShape3D.new()
		mcs.shape = d["median_shape"]
		_shape(node, mcs)
	if d.has("fly_mesh"):
		var fmi2 := MeshInstance3D.new()
		fmi2.mesh = d["fly_mesh"]
		fmi2.material_override = kerb_mat
		node.add_child(fmi2)
		var fcs := CollisionShape3D.new()
		fcs.shape = d["fly_shape"]
		_shape(node, fcs)
	for fk in ["fly_piers", "fly_lamps", "fly_pools"]:
		if d.has(fk):
			var fpi := MultiMeshInstance3D.new()
			fpi.multimesh = _real(d[fk])
			fpi.visibility_range_end = 900.0 if fk != "fly_pools" else 300.0
			fpi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if fk == "fly_pools" else fpi.cast_shadow
			node.add_child(fpi)
			if fk == "fly_pools":
				_pool_spots(fpi, node)
	if d.has("sep_plants"):
		var spi := MultiMeshInstance3D.new()
		spi.multimesh = _real(d["sep_plants"])
		spi.visibility_range_end = 250.0
		node.add_child(spi)
	if d.has("median_plants"):
		var mpi := MultiMeshInstance3D.new()
		mpi.multimesh = _real(d["median_plants"])
		mpi.visibility_range_end = 250.0
		node.add_child(mpi)
	if await _due(node, "plants"):
		queued.erase(k)
		return
	var no_parked := "--nolife" in OS.get_cmdline_user_args() or "--noparked" in OS.get_cmdline_user_args()
	var parked_list: Array = [] if no_parked else d.get("parked", []) + d.get("parked_bikes", [])
	if not parked_list.is_empty():
		# one physics-server body per tile, no nodes: thousands of CollisionShape3D nodes under one body had it
		# rebuilt whenever a tile came or went (physics 20 → 40-56 ms a frame). Crashes still see parked_body.
		var prid := PhysicsServer3D.body_create()
		PhysicsServer3D.body_set_mode(prid, PhysicsServer3D.BODY_MODE_STATIC)
		PhysicsServer3D.body_set_space(prid, get_world_3d().space)
		PhysicsServer3D.body_attach_object_instance_id(prid, parked_body.get_instance_id())
		var shapes: Array = []
		for pk in parked_list:
			var xf: Transform3D = pk[0]
			var bb: AABB = pk[1]
			var sh := PhysicsServer3D.box_shape_create()
			PhysicsServer3D.shape_set_data(sh, bb.size * xf.basis.get_scale() * Vector3(0.96, 0.92, 0.96) * 0.5)   # (a little inside the body)
			PhysicsServer3D.body_add_shape(prid, sh, Transform3D(xf.basis.orthonormalized(), xf * bb.get_center()))
			shapes.append(sh)
		parked_rids[prid] = shapes.size()
		node.set_meta("parked_rid", prid)
		node.tree_exiting.connect(func() -> void:
			parked_rids.erase(prid)
			PhysicsServer3D.free_rid(prid)
			for sh in shapes:
				PhysicsServer3D.free_rid(sh))
	var solid_list: Array = [] if no_parked or "--nosolids" in OS.get_cmdline_user_args() else d.get("solids", [])
	if not solid_list.is_empty():
		# two bodies: the furniture (poles, trees, signs, bollards, bins, stalls, benches...) solid to vehicles too
		# (layer 1, what a car collides with: before, a car drove through a bin or a lamp pole), and the people standing
		# about solid only to people on foot (a car meets them through the pedestrian system, not as a wall)
		var srid := PhysicsServer3D.body_create()
		PhysicsServer3D.body_set_mode(srid, PhysicsServer3D.BODY_MODE_STATIC)
		PhysicsServer3D.body_set_space(srid, get_world_3d().space)
		PhysicsServer3D.body_set_collision_layer(srid, FOOT_LAYER | (0 if "--ghostfurniture" in OS.get_cmdline_user_args() else 1))
		PhysicsServer3D.body_set_collision_mask(srid, 0)
		PhysicsServer3D.body_attach_object_instance_id(srid, street_body.get_instance_id())
		var hrid := PhysicsServer3D.body_create()
		PhysicsServer3D.body_set_mode(hrid, PhysicsServer3D.BODY_MODE_STATIC)
		PhysicsServer3D.body_set_space(hrid, get_world_3d().space)
		PhysicsServer3D.body_set_collision_layer(hrid, FOOT_LAYER)
		PhysicsServer3D.body_set_collision_mask(hrid, 0)
		PhysicsServer3D.body_attach_object_instance_id(hrid, street_body.get_instance_id())
		var sshapes: Array = []
		for so in solid_list:
			var on := hrid if so.size() > 3 and so[3] == true else srid
			var sh2: RID
			if so[0] is Transform3D:
				var sx: Transform3D = so[0]
				var sb: AABB = so[1]
				sh2 = PhysicsServer3D.box_shape_create()
				PhysicsServer3D.shape_set_data(sh2, sb.size * sx.basis.get_scale() * 0.5 * Vector3(0.95, 1.0, 0.95))
				PhysicsServer3D.body_add_shape(on, sh2, Transform3D(sx.basis.orthonormalized(), sx * sb.get_center()))
			else:
				sh2 = PhysicsServer3D.cylinder_shape_create()
				PhysicsServer3D.shape_set_data(sh2, {"radius": float(so[1]), "height": float(so[2])})
				PhysicsServer3D.body_add_shape(on, sh2, Transform3D(Basis(), (so[0] as Vector3) + Vector3.UP * float(so[2]) * 0.5))
			sshapes.append(sh2)
		node.tree_exiting.connect(func() -> void:
			PhysicsServer3D.free_rid(srid)
			PhysicsServer3D.free_rid(hrid)
			for sh3 in sshapes:
				PhysicsServer3D.free_rid(sh3))
	for lm in ([] if "--nolife" in OS.get_cmdline_user_args() else d.get("life", [])):
		if await _due(node, "furniture_life"):
			queued.erase(k)
			return
		var lmi2 := MultiMeshInstance3D.new()
		lmi2.multimesh = _real(lm[0])
		lmi2.visibility_range_end = lm[1]
		lmi2.visibility_range_begin = lm[2]
		lmi2.lod_bias = lm[0].get_meta("lod_bias", 1.0)
		if lm[0].has_meta("people"):
			lmi2.set_meta("people", lm[0].get_meta("people"))
		if lm[0].has_meta("life_key"):
			lmi2.set_meta("life_key", lm[0].get_meta("life_key"))
		if lm.size() > 3:
			lmi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if lm[3] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif lm[1] < 150.0 or lm[2] > 0.0:
			lmi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(lmi2)
	_note_takeable(node, parked_list)
	if d.has("wires"):
		var wmi2 := MeshInstance3D.new()
		wmi2.mesh = d["wires"]
		if wire_mat == null:
			wire_mat = StandardMaterial3D.new()
			wire_mat.albedo_color = Color(0.03, 0.03, 0.03)
			wire_mat.roughness = 0.6
		wmi2.material_override = wire_mat
		wmi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wmi2.visibility_range_end = 250.0
		node.add_child(wmi2)
	if d.has("potholes") and not "--nopotholes" in OS.get_cmdline_user_args():
		var pmi := MultiMeshInstance3D.new()
		pmi.multimesh = _real(d["potholes"][0])
		# (no visibility range: it would count from the middle of the whole tile's set, and holes far from it vanished)
		pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(pmi)
		var cells: Array = []
		for h in d["potholes"][1]:
			var cell := Vector2i(floori((h[0] as Vector3).x / 8.0), floori((h[0] as Vector3).z / 8.0))
			for dx in [-1, 0, 1]:                                    # (in its neighbours too: one near an edge)
				for dz in [-1, 0, 1]:
					var ck := cell + Vector2i(dx, dz)
					if not potholes.has(ck):
						potholes[ck] = []
					potholes[ck].append(h)
					cells.append(ck)
		var mine: Array = d["potholes"][1]
		node.tree_exiting.connect(func() -> void:
			for ck in cells:
				if potholes.has(ck):
					potholes[ck] = (potholes[ck] as Array).filter(func(x): return not x in mine)
					if (potholes[ck] as Array).is_empty():
						potholes.erase(ck))
	for bm3 in d.get("bikes", []):
		var bmi := MultiMeshInstance3D.new()
		bmi.multimesh = _real(bm3)
		bmi.visibility_range_end = 70.0
		bmi.lod_bias = 6.0                  # keep detail: a coarse level drops the painted body and leaves floating wheels
		bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(bmi)
	if d.has("lamp_pools"):
		var lpi := MultiMeshInstance3D.new()
		lpi.multimesh = _real(d["lamp_pools"])
		lpi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(lpi)
		_pool_spots(lpi, node)
	if d.has("lamps"):
		var lmi := MultiMeshInstance3D.new()
		lmi.multimesh = _real(d["lamps"])
		lmi.add_to_group("city_lamps")                 # (city_ambient_fx.gd: moths round their heads at night)
		lmi.visibility_range_end = 450.0
		node.add_child(lmi)
	if d.has("building_shape"):
		var bcs := CollisionShape3D.new()
		bcs.shape = d["building_shape"]
		_shape(node, bcs)
	node.set_meta("roads", d["roads_raw"])
	node.set_meta("walks", d.get("walks_raw", []))
	node.set_meta("spots", d.get("spots", []))
	node.set_meta("lot_bays", d.get("lot_bays", []))
	node.set_meta("shelters", d.get("shelters", []))
	node.set_meta("signals", d.get("signals", []))
	node.set_meta("bldinfo", d.get("bldinfo", []))
	if await _due(node, "bldcollision_meta"):
		queued.erase(k)
		return
	_landmarks(k, node)
	_seg("landmarks")
	loaded[k] = node
	queued.erase(k)
	stats["built"] += 1
	stats["loaded"] = loaded.size()
	stats["buildings"] += int(d.get("n_blds", 0))
	stats["designed"] += int(d.get("n_kit", 0))


## The landmarks' clear outlines (everything in them goes), as polygons, once.
var _clear_polys: Array = []
var _clear_built := false


func _clears() -> Array:
	if not _clear_built:
		_clear_built = true
		for lm in landmarks:
			if lm.has("clear"):
				var cp := PackedVector2Array()
				for q in lm["clear"]:
					cp.append(Vector2(q[0], q[1]))
				_clear_polys.append(cp)
	return _clear_polys


## A landmark's own parking (the user, 2027-01-02, at the church: "parking, not bare wall": the bikes stood on the
## sand by a wall): "parking": [[x, z], ...] world corners, built as the big places' lots are (_lot: concrete, rows
## of two-wheelers, a row of cars where it's wide enough), open to the landmark's yard: no wall.
func _parking_poly(lm: Dictionary) -> PackedVector2Array:
	var pp := PackedVector2Array()
	for q in lm["parking"]:
		pp.append(Vector2(float(q[0]), float(q[1])))
	return pp


## A yard or a wall over a landmark's parking (its ground is the parking's now).
func _over_parking(poly: PackedVector2Array) -> bool:
	if poly.size() < 2:
		return false
	for lm in landmarks:
		if not lm.has("parking"):
			continue
		var pp := _parking_poly(lm)
		for q in poly:
			if Geometry2D.is_point_in_polygon(q, pp):
				return true
		if poly.size() >= 3 and not Geometry2D.intersect_polygons(poly, pp).is_empty():
			return true
	return false


func in_parking(x: float, z: float, grow := 0.0) -> bool:
	for lm in landmarks:
		if not lm.has("parking"):
			continue
		var pp := _parking_poly(lm)
		if Geometry2D.is_point_in_polygon(Vector2(x, z), pp):
			return true
		if grow > 0.0:
			for i in pp.size():
				if Geometry2D.get_closest_point_to_segment(Vector2(x, z), pp[i], pp[(i + 1) % pp.size()]).distance_to(Vector2(x, z)) < grow:
					return true
	return false


## Does a footprint (or a yard, a wall) overlap a landmark's clear outline at all? Its centre alone wasn't enough: a
## building half over a petrol bunk's lot stayed and stood through its canopy, and a compound wall across its front.
func _in_clear(poly: PackedVector2Array) -> bool:
	if poly.size() < 2:
		return false
	for cp in _clears():
		for q in poly:
			if Geometry2D.is_point_in_polygon(q, cp):
				return true
		if poly.size() >= 3 and not Geometry2D.intersect_polygons(poly, cp).is_empty():
			return true
	return false


## Is a footprint centred here the lot of a landmark (whose own design replaces it)?
func _landmark_lot(c: Vector2) -> bool:
	for lm in landmarks:
		for lot in lm.get("lots", []):
			if c.distance_to(Vector2(lot[0], lot[1])) < 3.0:
				return true
		if lm.has("parking") and Geometry2D.is_point_in_polygon(c, _parking_poly(lm)):
			return true
		if lm.has("clear"):                          # (an outline whose blocks all go: a bus stand's yard)
			var poly := PackedVector2Array()
			for q in lm["clear"]:
				poly.append(Vector2(q[0], q[1]))
			if Geometry2D.is_point_in_polygon(c, poly):
				return true
	return false


## The ground under a landmark levelled to its floor ("pad": [x0, x1, y0, y1] of the design, Blender metres), easing
## back to the land around over LEVEL_EASE metres: real buildings stand on levelled lots, not on the DEM's slopes.
const LEVEL_EASE := 6.0
## The ground under a road, and the grid points round it that shape it there, is never raised: a plot's level ran on
## over the road as grass (at Raghavan's gate: the user, 2026-12-24, "road and land connect also missing").
func _level(x0: float, z0: float, n: int, step: float, h: PackedFloat32Array, segs: Array) -> PackedFloat32Array:
	var out := h.duplicate()
	for lm in landmarks:
		if not lm.has("pad"):
			continue
		var pad: Array = lm["pad"]
		var c := cos(float(lm["yaw"]))
		var sn := sin(float(lm["yaw"]))
		var reach: float = Vector2(pad[1] - pad[0], pad[3] - pad[2]).length() * 0.5 + LEVEL_EASE + 60.0
		if absf(float(lm["x"]) - (x0 + tile * 0.5)) > tile * 0.5 + reach or absf(float(lm["z"]) - (z0 + tile * 0.5)) > tile * 0.5 + reach:
			continue
		for i in n:
			for j in n:
				var dx := x0 + j * step - float(lm["x"])
				var dz := z0 + i * step - float(lm["z"])
				var bx := dx * c - dz * sn                  # into the design's frame (Blender x, y)
				var by := -(dx * sn + dz * c)
				var ox := maxf(maxf(float(pad[0]) - bx, bx - float(pad[1])), 0.0)
				var oy := maxf(maxf(float(pad[2]) - by, by - float(pad[3])), 0.0)
				var d := Vector2(ox, oy).length()
				if d >= LEVEL_EASE:
					continue
				var t := smoothstep(0.0, 1.0, d / LEVEL_EASE)
				var to := lerpf(float(lm["y"]) - 0.05, out[i * n + j], t)
				if to > h[i * n + j] and not _oldlevel and _on_road(x0 + j * step, z0 + i * step, segs, step * 1.05):
					to = h[i * n + j]
				out[i * n + j] = to
	return out


var _oldbends := "--oldbends" in OS.get_cmdline_user_args()
var _oldlevel := "--oldlevel" in OS.get_cmdline_user_args()
var _cut_yards := not "--oldopenings" in OS.get_cmdline_user_args()   # (testing: as before)


## The roads that matter in a tile: its own, and the next tiles' that reach into it.
func _segs_here(k: Vector2i, out: Dictionary) -> Array:
	var segs: Array = (out.get("road_segs", []) as Array).duplicate()
	var nr: PackedFloat32Array = near_roads.get(k, PackedFloat32Array())
	for q in range(0, nr.size(), 5):
		segs.append([Vector3(nr[q], 0, nr[q + 1]), Vector3(nr[q + 2], 0, nr[q + 3]), nr[q + 4]])
	return segs


static func _in_junction(x: float, z: float, tris: Array) -> bool:
	var q := Vector2(x, z)
	for t in tris:
		var a: Vector2 = t[0]
		if absf(a.x - x) < 60.0 and absf(a.y - z) < 60.0 and Geometry2D.point_is_inside_triangle(q, a, t[1], t[2]):
			return true
	return false


func _forest_setup() -> void:
	var path := DIR + "forest_pockets.json"
	if "--noforest" in OS.get_cmdline_user_args() or not FileAccess.file_exists(path):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		return
	for pk in data.get("pockets", []):
		var polys: Array = []
		for pp in pk["polys"]:
			var outer := PackedVector2Array()
			for v in pp["outer"]:
				outer.append(Vector2(v[0], v[1]))
			var holes: Array = []
			for hh in pp["holes"]:
				var hp := PackedVector2Array()
				for v in hh:
					hp.append(Vector2(v[0], v[1]))
				holes.append(hp)
			polys.append([outer, holes])
		var b: Array = pk["bbox"]
		forest_pockets.append({"id": pk["id"], "polys": polys, "mix": pk["mix"],
			"bbox": Rect2(b[0], b[1], b[2] - b[0], b[3] - b[1])})
	# the species: our own trees (tools/vegetation.py → tools/export_life.py), near and far versions; neem, rain tree,
	# gulmohar and the palms are the street trees' own
	var own := {"banyan": ["banyan1", "banyan2"], "tamarind": ["tamarind1", "tamarind2"], "bamboo": ["bamboo1", "bamboo2"]}
	for sp in own:
		forest_kinds[sp] = []
		for nm in own[sp]:
			var nm_mesh := _scene_mesh("res://assets/city_props/veg_%s.glb" % nm)
			var fm_mesh := _scene_mesh("res://assets/city_props/veg_%s_far.glb" % nm)
			var cm_mesh := _scene_mesh("res://assets/city_props/veg_%s_card.glb" % nm)
			if nm_mesh:
				forest_kinds[sp].append(forest_meshes.size())
				fm_mesh = fm_mesh if fm_mesh else nm_mesh
				forest_meshes.append([nm_mesh, fm_mesh, cm_mesh if cm_mesh else fm_mesh])
	var street := {"neem": [0, 1], "rain": [2], "gul": [3], "palm": [4, 5]}
	var cards := {0: "neem1", 1: "neem2", 2: "rain1", 3: "gul1"}
	for sp in street:
		forest_kinds[sp] = []
		for ti in street[sp]:
			if ti < tree_meshes.size():
				forest_kinds[sp].append(forest_meshes.size())
				var cm: Mesh = _scene_mesh("res://assets/city_props/veg_%s_card.glb" % cards[ti]) if cards.has(ti) else null
				forest_meshes.append([tree_meshes[ti][0], tree_meshes[ti][1], cm if cm else tree_meshes[ti][1]])
	for i in 3:                                   # (the far canopy tier: sized to each species' crown card)
		var fc := _scene_mesh("res://assets/models/veg_far_canopy_%d.gltf" % i)
		if fc:
			forest_far_canopy.append(fc)
	if not forest_far_canopy.is_empty():
		var ref: AABB = (forest_far_canopy[0] as Mesh).get_aabb()
		for fmp in forest_meshes:
			var cb: AABB = (fmp[2] as Mesh).get_aabb()
			var w := (cb.size.x + cb.size.z) * 0.5 / maxf((ref.size.x + ref.size.z) * 0.5, 0.01)
			forest_canopy_scale.append(Vector3(w, cb.size.y / maxf(ref.size.y, 0.01), w))
	for nm in ["bush1", "bush2", "bush3"]:
		var bn := _scene_mesh("res://assets/city_props/veg_%s.glb" % nm)
		var bf := _scene_mesh("res://assets/city_props/veg_%s_far.glb" % nm)
		if bn:
			under_meshes.append([bn, bf if bf else bn])
	for sp_path in ["res://story/slice.json", "res://story/prologue.json"]:   # (the story's places: 25 m kept clear)
		if FileAccess.file_exists(sp_path):
			var sd = JSON.parse_string(FileAccess.get_file_as_string(sp_path))
			if sd is Dictionary:
				for pl in (sd.get("places", {}) as Dictionary).values():
					if pl is Dictionary and pl.has("x") and pl.has("z"):
						story_spots.append(Vector2(float(pl["x"]), float(pl["z"])))
	var wf := FileAccess.open("res://assets/city/water.bin", FileAccess.READ)   # (the tanks and lakes: kept clear)
	if wf and wf.get_buffer(4).get_string_from_ascii() == "CWAT":
		for _i in wf.get_32():
			wf.get_8()
			wf.get_float()
			wf.get_float()
			for _r in 5:
				wf.get_float()
			var np := wf.get_16()
			var poly := PackedVector2Array()
			var lo := Vector2(INF, INF)
			var hi := Vector2(-INF, -INF)
			for _k in np:
				var pp := Vector2(wf.get_float(), wf.get_float())
				poly.append(pp)
				lo = lo.min(pp)
				hi = hi.max(pp)
			for _k in np:
				wf.get_float()
			wf.get_buffer(wf.get_16())
			water_polys.append([poly, Rect2(lo, hi - lo)])
	load("res://scripts/surfaces.gd").where = forest_at   # (stage 3: the forest floor, for feet and tyres)
	print("FOREST %d pockets, %d tree meshes, %d under-storey, %d water bodies kept clear" % [forest_pockets.size(), forest_meshes.size(), under_meshes.size(), water_polys.size()])


## The ground's vertex colours in a tile a forest pocket touches: red 0 inside a pocket (the forest floor), 1 outside;
## empty (no colours: the shader reads white) where no pocket is near. The same world point gets the same colour in
## both tiles at an edge, so the floor runs on across them.
## (world physics stage 3) "forest" if (x, z) is inside a forest pocket, else "" (surfaces.gd: the floor underfoot
## and under the tyres).
func forest_at(x: float, z: float) -> String:
	var p := Vector2(x, z)
	for pk in forest_pockets:
		if (pk["bbox"] as Rect2).has_point(p) and _in_pocket(p, pk):
			return "forest"
	return ""


func _forest_floor(x0: float, z0: float, n: int, step: float, fill := PackedByteArray()) -> PackedColorArray:
	var out := PackedColorArray()
	var rect := Rect2(x0 - 4.0, z0 - 4.0, tile + 8.0, tile + 8.0)
	var mine: Array = []
	for pk in forest_pockets:
		if (pk["bbox"] as Rect2).intersects(rect):
			mine.append(pk)
	if mine.is_empty() and fill.is_empty():
		return out
	out.resize(n * n)
	for i in n:
		for j in n:
			var p := Vector2(x0 + j * step, z0 + i * step)
			var inside := false
			for pk in mine:
				if (pk["bbox"] as Rect2).has_point(p) and _in_pocket(p, pk):
					inside = true
					break
			if not inside and not fill.is_empty():
				inside = _fill_free(fill, x0, z0, p.x, p.y)
			out[i * n + j] = Color(0.0 if inside else 1.0, 1.0, 1.0, 1.0)
	return out


## (testing) --fillprobe=x,z: which keep-clear rule first marks that point (printed once per tile).
var _probed := {}
func _probe(m: PackedByteArray, nn: int, x0: float, z0: float, rule: String) -> void:
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--fillprobe="):
			continue
		var xz := arg.get_slice("=", 1).split(",")
		var px := float(xz[0])
		var pz := float(xz[1])
		var i := floori((px - x0) / FILL_CELL)
		var j := floori((pz - z0) / FILL_CELL)
		if i < 0 or j < 0 or i >= nn or j >= nn:
			return
		var key := "%d,%d" % [x0, z0]
		if m[j * nn + i] == 1 and not _probed.has(key):
			_probed[key] = true
			print("FILLPROBE %.0f,%.0f is kept clear by: %s" % [px, pz, rule])
		elif rule == "water" and m[j * nn + i] == 0:
			print("FILLPROBE %.0f,%.0f is free" % [px, pz])


## Is (x, z) free for the city fill (inside this tile's keep-clear map and nothing near it)?
func _fill_free(m: PackedByteArray, x0: float, z0: float, x: float, z: float) -> bool:
	var nn := int(tile / FILL_CELL)
	var i := floori((x - x0) / FILL_CELL)
	var j := floori((z - z0) / FILL_CELL)
	if i < 0 or j < 0 or i >= nn or j >= nn:
		return false
	return m[j * nn + i] == 0


static func _mk_seg(m: PackedByteArray, nn: int, x0: float, z0: float, a: Vector2, b: Vector2, r: float) -> void:
	var lo := a.min(b) - Vector2(r, r)
	var hi := a.max(b) + Vector2(r, r)
	var i0 := maxi(0, floori((lo.x - x0) / FILL_CELL))
	var i1 := mini(nn - 1, floori((hi.x - x0) / FILL_CELL))
	var j0 := maxi(0, floori((lo.y - z0) / FILL_CELL))
	var j1 := mini(nn - 1, floori((hi.y - z0) / FILL_CELL))
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var p := Vector2(x0 + (i + 0.5) * FILL_CELL, z0 + (j + 0.5) * FILL_CELL)
			if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) <= r:
				m[j * nn + i] = 1


static func _mk_poly(m: PackedByteArray, nn: int, x0: float, z0: float, poly: PackedVector2Array, r: float) -> void:
	if poly.size() < 3:
		return
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for v in poly:
		lo = lo.min(v)
		hi = hi.max(v)
	var i0 := maxi(0, floori((lo.x - x0) / FILL_CELL))
	var i1 := mini(nn - 1, floori((hi.x - x0) / FILL_CELL))
	var j0 := maxi(0, floori((lo.y - z0) / FILL_CELL))
	var j1 := mini(nn - 1, floori((hi.y - z0) / FILL_CELL))
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			if Geometry2D.is_point_in_polygon(Vector2(x0 + (i + 0.5) * FILL_CELL, z0 + (j + 0.5) * FILL_CELL), poly):
				m[j * nn + i] = 1
	if r > 0.0:
		for q in poly.size():
			_mk_seg(m, nn, x0, z0, poly[q], poly[(q + 1) % poly.size()], r)


## The tile's keep-clear map for the city fill: 1 where nothing may grow (see FILL_CELL's note). Empty when the fill
## is off or there's nothing to plant with.
func _fill_mask(k: Vector2i, roads: Array, blds: Array, walks: Array, juncs: Array, props: Array, yards: Array,
		life: Array) -> PackedByteArray:
	var m := PackedByteArray()
	if "--nocityfill" in OS.get_cmdline_user_args() or forest_meshes.is_empty():
		return m
	var nn := int(tile / FILL_CELL)
	m.resize(nn * nn)
	m.fill(0)
	var x0 := k.x * tile
	var z0 := k.y * tile
	for r in roads:                                      # roads (flyovers too: nothing under a deck), width + 3 m
		var p: PackedFloat32Array = r["p"]
		var hw := float(r["w"]) * 0.5 + 3.0
		for q in p.size() / 3 - 1:
			_mk_seg(m, nn, x0, z0, Vector2(p[q * 3], p[q * 3 + 2]), Vector2(p[q * 3 + 3], p[q * 3 + 5]), hw)
	_probe(m, nn, x0, z0, "roads")
	for w in walks:                                      # footpaths, width + 1.5 m
		var p: PackedFloat32Array = w[2]
		var hw := float(w[1]) * 0.5 + 1.5
		for q in p.size() / 3 - 1:
			_mk_seg(m, nn, x0, z0, Vector2(p[q * 3], p[q * 3 + 2]), Vector2(p[q * 3 + 3], p[q * 3 + 5]), hw)
	_probe(m, nn, x0, z0, "walks")
	for jv in juncs:                                     # junction surfaces + 3 m
		var p: PackedFloat32Array = jv
		var poly := PackedVector2Array()
		for q in p.size() / 3:
			poly.append(Vector2(p[q * 3], p[q * 3 + 2]))
		_mk_poly(m, nn, x0, z0, poly, 3.0)
	_probe(m, nn, x0, z0, "junctions")
	for b in blds:                                       # buildings + 4 m: their fronts, doors, steps
		var xz: PackedFloat32Array = b[7]
		var poly := PackedVector2Array()
		for q in xz.size() / 2:
			poly.append(Vector2(xz[q * 2], xz[q * 2 + 1]))
		_mk_poly(m, nn, x0, z0, poly, 4.0)
	_probe(m, nn, x0, z0, "buildings")
	for yd in yards:                                     # paved yards and parking (triangles), walls + 1.5 m
		var yk: int = yd[0]
		var p: PackedFloat32Array = yd[1]
		var cnt := p.size() / 3
		if yk == 1 or yk == 2 or yk == 6:
			for q in range(0, cnt - 2, 3):
				_mk_poly(m, nn, x0, z0, PackedVector2Array([Vector2(p[q * 3], p[q * 3 + 2]), Vector2(p[q * 3 + 3], p[q * 3 + 5]),
					Vector2(p[q * 3 + 6], p[q * 3 + 8])]), 1.0)
		elif yk == 3 or yk == 5:
			for q in cnt - 1:
				_mk_seg(m, nn, x0, z0, Vector2(p[q * 3], p[q * 3 + 2]), Vector2(p[q * 3 + 3], p[q * 3 + 5]), 1.5)
	_probe(m, nn, x0, z0, "yards")
	for pr in props:                                     # street props: poles, signals, shelters, humps + 3 m
		var pv: PackedFloat32Array = pr[1]
		_mk_seg(m, nn, x0, z0, Vector2(pv[0], pv[2]), Vector2(pv[0], pv[2]), 3.0)
	_probe(m, nn, x0, z0, "props")
	for lf in life:                                      # parked vehicles, stalls, carts, people + 4 m
		var v: PackedFloat32Array = lf[1]
		_mk_seg(m, nn, x0, z0, Vector2(v[0], v[2]), Vector2(v[0], v[2]), 4.0)
	_probe(m, nn, x0, z0, "life")
	for lm in landmarks:                                 # landmark lots: their pads + 6 m
		if not lm.has("pad"):
			continue
		var pad: Array = lm["pad"]
		var c := cos(float(lm["yaw"]))
		var sn := sin(float(lm["yaw"]))
		var cx := float(lm["x"])
		var cz := float(lm["z"])
		if absf(cx - (x0 + tile * 0.5)) > tile + 80.0 or absf(cz - (z0 + tile * 0.5)) > tile + 80.0:
			continue
		var poly := PackedVector2Array()
		for corner in [[pad[0], pad[2]], [pad[1], pad[2]], [pad[1], pad[3]], [pad[0], pad[3]]]:
			var lx: float = corner[0]
			var lz: float = corner[1]
			poly.append(Vector2(cx + lx * c + lz * sn, cz - lx * sn + lz * c))
		_mk_poly(m, nn, x0, z0, poly, 6.0)
	_probe(m, nn, x0, z0, "landmark pads")
	for lmc in landmarks:                                # landmarks' clear outlines (a bunk's lot and its forecourt to
		if not lmc.has("clear"):                         #  the road, where cars drive in and out) + 8 m
			continue
		var cp := PackedVector2Array()
		for q in lmc["clear"]:
			cp.append(Vector2(q[0], q[1]))
		var lo := Vector2(INF, INF)
		for v in cp:
			lo = lo.min(v)
		if absf(lo.x - (x0 + tile * 0.5)) < tile + 120.0 and absf(lo.y - (z0 + tile * 0.5)) < tile + 120.0:
			_mk_poly(m, nn, x0, z0, cp, 8.0)
	_probe(m, nn, x0, z0, "clear outlines")
	for sp in story_spots:
		if absf(sp.x - (x0 + tile * 0.5)) < tile * 0.5 + 30.0 and absf(sp.y - (z0 + tile * 0.5)) < tile * 0.5 + 30.0:
			_mk_seg(m, nn, x0, z0, sp, sp, 25.0)
	_probe(m, nn, x0, z0, "story places")
	var rect := Rect2(x0, z0, tile, tile)
	for wp in water_polys:                               # tanks and lakes + 8 m of shore
		if (wp[1] as Rect2).grow(10.0).intersects(rect):
			_mk_poly(m, nn, x0, z0, wp[0], 8.0)
	_probe(m, nn, x0, z0, "water")
	return m


static func _in_pocket(p: Vector2, pk: Dictionary) -> bool:
	for pp in pk["polys"]:
		if Geometry2D.is_point_in_polygon(p, pp[0]):
			for hole in pp[1]:
				if Geometry2D.is_point_in_polygon(p, hole):
					return false
			return true
	return false


static func _hash2(x: float, z: float, salt: float) -> float:
	return fposmod(sin(x * 12.9898 + z * 78.233 + salt * 37.719) * 43758.5453, 1.0)


## The pockets in tile k planted (in the worker thread): canopy trees on a jittered world grid, each kept if inside
## a pocket's outline (roads, paths, buildings already cut out), its species by the pocket's mix, in drifts (a
## low-frequency pattern, so bamboo stands in clumps and the big trees in groves, not evenly salted), its height and
## turn varied; an under-storey of shrubs on a finer grid. One MultiMesh a species a 64 m cell, near / far / shadow,
## as the street trees are.
func _forest(k: Vector2i, n: int, h: PackedFloat32Array, out: Dictionary, fill := PackedByteArray()) -> void:
	if forest_pockets.is_empty() or forest_meshes.is_empty():
		return
	var x0 := k.x * tile
	var z0 := k.y * tile
	var rect := Rect2(x0, z0, tile, tile)
	var mine: Array = []
	for pk in forest_pockets:
		if (pk["bbox"] as Rect2).intersects(rect):
			mine.append(pk)
	if mine.is_empty() and fill.is_empty():
		return
	var step: float = float(index["hstep"])
	var segs := _segs_here(k, out)
	var hl := _level(x0, z0, n, step, h, segs)
	var gh := func(x: float, z: float) -> float:        # (the tile's own levelled ground, as its mesh is drawn)
		var fx := clampf((x - x0) / step, 0.0, n - 1.001)
		var fz := clampf((z - z0) / step, 0.0, n - 1.001)
		var j := int(fx)
		var i := int(fz)
		var tx := fx - j
		var tz := fz - i
		var a: float = lerpf(hl[i * n + j], hl[i * n + j + 1], tx)
		var b: float = lerpf(hl[(i + 1) * n + j], hl[(i + 1) * n + j + 1], tx)
		return lerpf(a, b, tz)
	var groups := {}
	var placed := 0
	var jtris: Array = out.get("junc_tris", [])
	var notree := "--treesinroad" in OS.get_cmdline_user_args()     # (testing: as before)
	for layer in [["canopy", FOREST_GRID], ["under", UNDER_GRID]]:
		var g: float = layer[1]
		var gx0 := floori(x0 / g)
		var gz0 := floori(z0 / g)
		for gi in range(gx0, floori((x0 + tile) / g) + 1):
			for gj in range(gz0, floori((z0 + tile) / g) + 1):
				var px := (gi + 0.15 + 0.7 * _hash2(gi, gj, 1.0)) * g
				var pz := (gj + 0.15 + 0.7 * _hash2(gi, gj, 2.0)) * g
				if px < x0 or px >= x0 + tile or pz < z0 or pz >= z0 + tile:
					continue                             # (each world point in one tile only)
				var p2 := Vector2(px, pz)
				var pk: Dictionary = {}
				for c in mine:
					if (c["bbox"] as Rect2).has_point(p2) and _in_pocket(p2, c):
						pk = c
						break
				if pk.is_empty():
					if fill.is_empty() or not _fill_free(fill, x0, z0, px, pz):
						continue
					pk = {"mix": FILL_MIX}                 # (the city's open ground: thick tree cover)
				var mix: Dictionary = pk["mix"]
				var dens: float = float(mix["canopy" if layer[0] == "canopy" else "under"]) * g * g / 100.0
				if _hash2(gi, gj, 3.0) > dens:
					continue
				if not notree and _on_road(px, pz, segs, 1.8 if layer[0] == "canopy" else 1.2) \
						or not notree and _in_junction(px, pz, jtris) \
						or in_parking(px, pz, 2.5 if layer[0] == "canopy" else 0.5):   # (no tree or bush in a road:
					continue                                  #  the user, 2026-12-24; the pockets' outlines run over them)
				var mi := -1
				var sc := 1.0
				if layer[0] == "canopy":
					var drift := 0.5 + 0.5 * sin(px * 0.031 + pz * 0.017) * cos(px * 0.013 - pz * 0.027)   # (groves)
					var r := fposmod(_hash2(gi, gj, 4.0) * 0.6 + drift * 0.4, 1.0)
					var acc := 0.0
					var sp := ""
					for name in mix["species"]:
						acc += float(mix["species"][name])
						if r <= acc:
							sp = name
							break
					if sp == "" or not forest_kinds.has(sp) or (forest_kinds[sp] as Array).is_empty():
						continue
					var ks: Array = forest_kinds[sp]
					mi = ks[int(_hash2(gi, gj, 5.0) * ks.size()) % ks.size()]
					sc = 0.8 + 0.45 * _hash2(gi, gj, 6.0)
				else:
					if under_meshes.is_empty():
						continue
					mi = forest_meshes.size() + int(_hash2(gi, gj, 5.0) * under_meshes.size()) % under_meshes.size()
					sc = 0.7 + 0.7 * _hash2(gi, gj, 6.0)
				var y: float = gh.call(px, pz) - 0.1
				var key := Vector3i(mi, floori(px / FOREST_CELL), floori(pz / FOREST_CELL))
				if not groups.has(key):
					groups[key] = []
				groups[key].append(Transform3D(Basis(Vector3.UP, _hash2(gi, gj, 7.0) * TAU).scaled(Vector3(sc, sc * (0.9 + 0.2 * _hash2(gi, gj, 8.0)), sc)), Vector3(px, y, pz)))
				placed += 1
	var fm := []
	for key in groups:
		var shrub: bool = key.x >= forest_meshes.size()
		var pair: Array = forest_meshes[key.x] if not shrub else under_meshes[key.x - forest_meshes.size()]
		for lod in 4:                                   # 0 near, 1 far, 2 the near set's shadow from the far mesh, 3 card
			if shrub and lod > 1:
				continue                                 # (shrubs: near and far, no shadow of their own, no card)
			var mm := _MM.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = pair[2] if lod == 3 else pair[mini(lod, 1)]
			mm.instance_count = groups[key].size()
			for i in groups[key].size():
				mm.set_instance_transform(i, groups[key][i])
			fm.append([mm, lod, shrub])
	if not forest_far_canopy.is_empty():               # lod 4: a cell's trees, all species, as one far canopy draw
		var cells := {}
		for key in groups:
			if key.x >= forest_meshes.size() or key.x >= forest_canopy_scale.size():
				continue
			var c := Vector2i(key.y, key.z)
			if not cells.has(c):
				cells[c] = []
			var sc: Vector3 = forest_canopy_scale[key.x]
			for t in groups[key]:
				cells[c].append(Transform3D(t.basis.scaled(sc), t.origin))
		for c in cells:
			var mm4 := _MM.new()
			mm4.transform_format = MultiMesh.TRANSFORM_3D
			mm4.mesh = forest_far_canopy[int(_hash2(c.x, c.y, 17.0) * forest_far_canopy.size()) % forest_far_canopy.size()]
			mm4.instance_count = cells[c].size()
			for i in cells[c].size():
				mm4.set_instance_transform(i, cells[c][i])
			fm.append([mm4, 4, false])
	out["forest"] = fm
	out["forest_n"] = placed
	if "--filldebug" in OS.get_cmdline_user_args():
		var free := 0
		for c in fill:
			if c == 0:
				free += 1
		print("FILL tile %s: %d of %d cells free (%.0f%%), %d planted, pockets %d" % [str(k), free, fill.size(), 100.0 * free / maxi(fill.size(), 1), placed, mine.size()])


## (testing) --roadaudit: once the tiles round the start are in, every road in them checked: plants standing on a
## carriageway (forest, yards), and places across it where the land shows instead of asphalt (a ray down every 2 m,
## five across). "ROADAUDIT ..." with the worst places, then it quits.
var _ra_on := " ".join(OS.get_cmdline_user_args()).contains("--roadaudit")
var _ra := {}                                    # tile → [road segments, plants [x, z]]
var _ra_mx := Mutex.new()


func _ra_keep(k: Vector2i, out: Dictionary, life: Array) -> void:
	var pl := []                                 # [kind, x, z]
	for tr in out.get("forest", []):
		if int(tr[1]) == 0:
			for t in tr[0].xforms:
				pl.append(["forest", t.origin.x, t.origin.z])
	for tr in out.get("trees", []):
		for t in (tr[0] if tr is Array else tr).xforms:
			pl.append(["yard tree", t.origin.x, t.origin.z])
	if out.has("sep_plants"):
		for t in out["sep_plants"].xforms:
			pl.append(["separator shrub", t.origin.x, t.origin.z])
	if out.has("median_plants"):
		for t in out["median_plants"].xforms:
			pl.append(["median shrub", t.origin.x, t.origin.z])
	for rec in life:
		var nm: String = life_names[rec[0]] if rec[0] < life_names.size() else ""
		if nm.begins_with("veg_") or nm.begins_with("city_palm"):
			if not _on_road(rec[1][0], rec[1][2], out.get("road_segs", []), 0.6):
				pl.append(["street tree", rec[1][0], rec[1][2]])
	var js: Array = out["junc_tris"]
	_ra_mx.lock()
	var gs: HeightMapShape3D = out["ground_shape"]
	_ra[k] = [out.get("road_segs", []), pl, js, [k, gs.map_width, gs.map_data, float(index["hstep"]), tile]]
	_ra_mx.unlock()


func _ra_ground(k: Vector2i, at: Vector3) -> bool:       # (is what's seen there the land, not asphalt laid lower)
	return absf(_ground_at(_ra[k][3], at.x, at.z) - at.y) < 0.004


func _road_audit() -> void:
	var all := []
	for k in _ra:
		all.append_array(_ra[k][0])
	var alljs := []
	for k in _ra:
		alljs.append_array(_ra[k][2])
	var n := {}
	var on := {}
	var inj := {}
	for k in _ra:
		var rect := Rect2(k.x * tile - 12.0, k.y * tile - 12.0, tile + 24.0, tile + 24.0)
		var near := []
		for sg in all:
			if Rect2(minf(sg[0].x, sg[1].x), minf(sg[0].z, sg[1].z), absf(sg[0].x - sg[1].x), absf(sg[0].z - sg[1].z)).grow(0.1).intersects(rect):
				near.append(sg)
		for q in _ra[k][1]:
			n[q[0]] = int(n.get(q[0], 0)) + 1
			if _on_road(q[1], q[2], near, -1.0 if str(q[0]).contains("shrub") else 0.0):
				on[q[0]] = on.get(q[0], []) + ["%.0f,%.0f" % [q[1], q[2]]]
			for jp in _ra[k][2]:
				if Geometry2D.point_is_inside_triangle(Vector2(q[1], q[2]), jp[0], jp[1], jp[2]) \
						and absf((jp[1] - jp[0]).cross(jp[2] - jp[0])) > 0.01:     # (a sliver of no size holds nothing)
					inj[q[0]] = inj.get(q[0], []) + ["%.0f,%.0f" % [q[1], q[2]]]
					break
	for kd in n:
		print("ROADAUDIT %s: %d, on a road %d %s, in a junction %d %s" % [kd, n[kd], on.get(kd, []).size(), str(on.get(kd, []).slice(0, 7)), inj.get(kd, []).size(), str(inj.get(kd, []).slice(0, 7))])
	var space := get_world_3d().direct_space_state
	var bad := {}
	var tot := 0
	var holes := 0
	for k in _ra:
		if not loaded.has(k):
			continue
		for sg in _ra[k][0]:
			var a: Vector3 = sg[0]
			var b: Vector3 = sg[1]
			var L := Vector2(b.x - a.x, b.z - a.z).length()
			if L < 0.1:
				continue
			var side := Vector3((b.z - a.z) / L, 0, -(b.x - a.x) / L)
			for i in ceili(L / 2.0):
				var c := a.lerp(b, minf((i + 0.5) * 2.0 / L, 1.0))
				for f in [-0.88, -0.5, 0.0, 0.5, 0.88]:
					var q: Vector3 = c + side * (float(sg[2]) * float(f))
					var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3.UP * 1.2, q + Vector3.DOWN * 3.0))
					tot += 1
					if hit.is_empty() or hit["position"].y < q.y + 0.045 and not hit["collider"] is AnimatableBody3D and _ra_ground(k, hit["position"]):
						holes += 1
						var key := Vector2i(roundi(q.x / 6.0), roundi(q.z / 6.0))
						if not bad.has(key):
							bad[key] = [0, q, -9.0 if hit.is_empty() else hit["position"].y - q.y, f]
						bad[key][0] += 1
	var l := bad.values()
	l.sort_custom(func(x, y): return x[0] > y[0])
	print("ROADAUDIT land where road should be: %d of %d points (%.2f%%), %d places" % [holes, tot, 100.0 * holes / maxf(tot, 1), l.size()])
	for e in l.slice(0, 25):
		print("ROADAUDIT   %d at %.1f,%.1f  %.2f under the line, across %.2f" % [e[0], e[1].x, e[1].z, e[2], e[3]])


func _far_ground_follow() -> void:
	if "--nofarground" in OS.get_cmdline_user_args() or ground_mat == null:
		return
	if far_ground == null:
		var pm := PlaneMesh.new()
		pm.size = Vector2(26000, 26000)
		far_ground = MeshInstance3D.new()
		far_ground.name = "FarGround"
		far_ground.mesh = pm
		far_ground.material_override = ground_mat
		if not "--nofarforest" in OS.get_cmdline_user_args() and ground_mat is ShaderMaterial:
			var fm := (ground_mat as ShaderMaterial).duplicate() as ShaderMaterial
			fm.set_shader_parameter("far_forest", 1.0)
			far_ground.material_override = fm
		far_ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(far_ground)
	var lo := INF
	for k in tile_hmin:
		if loaded.has(k):
			lo = minf(lo, float(tile_hmin[k]))
	if lo == INF:
		far_ground.visible = false
		return
	far_ground.visible = true
	far_ground.global_position = Vector3(target.global_position.x, lo - 2.5, target.global_position.z)
	_far_cards_follow(lo - 2.5)


func _far_cards_follow(y: float) -> void:
	if "--nofarforest" in OS.get_cmdline_user_args():
		return
	var at := Vector2(target.global_position.x, target.global_position.z)
	if at.distance_to(_far_cards_at) < 96.0 and loaded.size() == _far_cards_n:
		return                                    # (rebuilt when you've moved on, or tiles came and went)
	_far_cards_at = at
	_far_cards_n = loaded.size()
	if far_cards.is_empty():
		for i in 3:
			var m := _scene_mesh("res://assets/models/veg_far_canopy_%d.gltf" % i)
			if m == null:
				continue
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "FarForest%d" % i
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = m
			mmi.multimesh = mm
			add_child(mmi)
			far_cards.append(mmi)
		if far_cards.is_empty():
			return
	var lists: Array = []
	for i in far_cards.size():
		lists.append([])
	var r0 := (radius + 0.6) * tile
	var c := FAR_CARD_CELL
	var n := int(FAR_FOREST_R / c)
	var cx := floori(at.x / c)
	var cz := floori(at.y / c)
	for gi in range(cx - n, cx + n + 1):
		for gj in range(cz - n, cz + n + 1):
			var px := (gi + 0.2 + 0.6 * _hash2(gi, gj, 11.0)) * c
			var pz := (gj + 0.2 + 0.6 * _hash2(gi, gj, 12.0)) * c
			var dd := Vector2(px, pz).distance_to(at)
			if dd < r0 or dd > FAR_FOREST_R:
				continue
			if loaded.has(Vector2i(floori(px / tile), floori(pz / tile))):
				continue                                 # (the city's own tile there: its own ground and buildings)
			if _hash2(gi, gj, 13.0) < 0.12:
				continue                                 # (a clearing)
			var k := int(_hash2(gi, gj, 14.0) * lists.size()) % lists.size()
			var s := 1.2 + 0.9 * _hash2(gi, gj, 15.0)
			lists[k].append(Transform3D(Basis(Vector3.UP, _hash2(gi, gj, 16.0) * TAU).scaled(Vector3(s * 1.4, s, s * 1.4)), Vector3(px, y, pz)))
	for i in far_cards.size():
		var mm: MultiMesh = far_cards[i].multimesh
		mm.instance_count = lists[i].size()
		for j in lists[i].size():
			mm.set_instance_transform(j, lists[i][j])


## A model's baked copy if there is one (tools/bake/bake_ao.py: NAME_ao.glb beside it, its corners' and eaves'
## contact shading baked in as ambient occlusion), else the model itself. --noao: the originals (to compare; and the
## rollback is only deleting the _ao copies).
static func baked(path: String) -> String:
	var ao := path.get_basename() + "_ao.glb"
	if not "--noao" in OS.get_cmdline_user_args() and ResourceLoader.exists(ao):
		return ao
	return path


## A baked copy's occlusion is on its second UV set (glTF texCoord 1), which Godot's importer doesn't carry over:
## set it here, and to the ambient light only (the sun and the lamps light it as before).
static func use_baked_ao(root: Node) -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for s in m.mesh.get_surface_count():
			var mat := m.get_active_material(s) as BaseMaterial3D
			if mat and mat.ao_enabled and mat.ao_texture != null:
				mat.ao_on_uv2 = true
				mat.ao_light_affect = 0.0


## The landmarks standing in tile k (godot/assets/landmarks/landmarks.json), solid like the rest of the city.
## A landmark's model and its collision, made once on a tile's worker thread and kept (2026-12-04): loading one and
## building its triangle collision on the main thread was a 420-570 ms frame each time its tile loaded (the central
## bus stand: 89,316 triangles; --spikelog). path → {"scene": PackedScene, "shapes": [[Shape3D, transform in the
## model], ...]}; shared by the workers (_lm_mutex), read by the main thread once its tile is in.
var _lm_cache := {}
var _lm_mutex := Mutex.new()
## --oldstreaming: today's tile-loading changes off (landmarks made on the worker, the pauses in the forest), to
## compare like with like on the same machine and settings.
var old_streaming := "--oldstreaming" in OS.get_cmdline_user_args()
## Each of them on its own, to test one at a time: --nolmprep (landmarks made on the main thread, as before),
## --noforestpause (the forest in one go).
var lm_prep := not old_streaming and not "--nolmprep" in OS.get_cmdline_user_args()
var forest_pause := not old_streaming and not "--noforestpause" in OS.get_cmdline_user_args()


func _prepare_landmarks(k: Vector2i) -> void:
	for lm in landmarks:
		if floori(float(lm["x"]) / tile) != k.x or floori(float(lm["z"]) / tile) != k.y or not ResourceLoader.exists(lm["glb"]):
			continue
		var lp := baked(lm["glb"])
		_lm_mutex.lock()
		var have := _lm_cache.has(lp)
		_lm_mutex.unlock()
		if have:
			continue
		var ps := load(lp) as PackedScene
		if ps == null:
			continue
		var tmp := ps.instantiate() as Node3D           # (not in the tree: only read, then freed)
		var shapes: Array = []
		for mi in tmp.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			if m.mesh == null:
				continue
			var xf := Transform3D()
			var cur: Node = m
			while cur != null and cur != tmp:
				if cur is Node3D:
					xf = (cur as Node3D).transform * xf
				cur = cur.get_parent()
			shapes.append([m.mesh.create_trimesh_shape(), xf])
		tmp.free()
		_lm_mutex.lock()
		_lm_cache[lp] = {"scene": ps, "shapes": shapes}
		_lm_mutex.unlock()


func _landmarks(k: Vector2i, node: Node3D) -> void:
	for lm in landmarks:
		if floori(float(lm["x"]) / tile) != k.x or floori(float(lm["z"]) / tile) != k.y or not ResourceLoader.exists(lm["glb"]):
			continue
		var lp := baked(lm["glb"])
		_lm_mutex.lock()
		var pre: Dictionary = _lm_cache.get(lp, {})
		_lm_mutex.unlock()
		var _l0 := Time.get_ticks_usec()
		var ps: PackedScene = pre.get("scene", null) if not pre.is_empty() else load(lp) as PackedScene
		Prof.add("lm_load", _l0)
		_l0 = Time.get_ticks_usec()
		var sc := ps.instantiate() as Node3D
		if lp.ends_with("_ao.glb"):
			use_baked_ao(sc)
		node.add_child(sc)
		sc.global_position = Vector3(lm["x"], lm["y"], lm["z"])
		sc.rotation.y = float(lm["yaw"])
		Prof.add("lm_instance", _l0)
		_l0 = Time.get_ticks_usec()
		if not pre.is_empty():                           # (made on the worker: only placed)
			for sp in pre["shapes"]:
				var cs := CollisionShape3D.new()
				cs.shape = sp[0]
				cs.transform = sc.global_transform * (sp[1] as Transform3D)
				_shape(node, cs)
		else:                                            # (not ready: made here, as before)
			for mi in sc.find_children("*", "MeshInstance3D", true, false):
				var cs := CollisionShape3D.new()
				cs.shape = (mi as MeshInstance3D).mesh.create_trimesh_shape()
				cs.transform = (mi as MeshInstance3D).global_transform
				_shape(node, cs)
		Prof.add("lm_collision", _l0)
		if "--spikelog" in OS.get_cmdline_user_args():
			print("LANDMARK %s: %s" % [String(lm.get("name", lp)), "from the worker" if not pre.is_empty() else "made on the main thread"])
		for lb in lm.get("labels", []):                  # at [x, y, z] of the design (Blender: z up, front -y)
			var l := Label3D.new()
			l.text = lb["text"]
			l.font_size = 96
			l.outline_size = 0
			l.pixel_size = float(lb["h"]) / 96.0
			l.modulate = Color.html(lb.get("color", "#000000"))
			l.position = Vector3(lb["at"][0], lb["at"][2], -float(lb["at"][1]))
			l.shaded = not bool(lb.get("lit", false))      # ("lit": a lit board's letters, read at night)
			l.double_sided = false
			sc.add_child(l)
		if lm.has("flag"):
			_flag(sc, lm["flag"])
		if lm.has("door") and lm.has("room") and not _old_doors and bool(lm.get("door_glass", true)):
			_landmark_door(sc, Vector3(float(lm["door"][0]), 0.0, -float(lm["door"][1])), "ENTRANCE")
			for d2 in lm.get("doors", []):               # (more ways in: [x, d, sign], as "door"; the Kongu
				_landmark_door(sc, Vector3(float(d2[0]), 0.0, -float(d2[1])), str(d2[2]))   #  hospital's emergency porch)


## The national flag on a landmark's pole ("flag": [x, y, top] of the design: Blender metres, the pole's own in the
## model): flown from 6 AM and lowered at 6 PM (the user, 2027-01-02: "after 6pm there should be no indian flag"),
## by the game's clock (set_flags, from city_test.gd's daylight). The tricolour flies towards the design's +X.
var flags: Array[Node3D] = []
var _flag_up := true
static var _flag_mats: Array = []
func _flag(sc: Node3D, f: Array) -> void:
	if _flag_mats.is_empty():
		for c in [Color(1.0, 0.6, 0.2), Color(0.97, 0.97, 0.95), Color(0.07, 0.53, 0.03), Color(0.0, 0.0, 0.5)]:
			var m := StandardMaterial3D.new()
			m.albedo_color = c
			m.roughness = 0.85
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			_flag_mats.append(m)
	var root := Node3D.new()
	root.name = "Flag"
	root.position = Vector3(float(f[0]), float(f[2]), -float(f[1]))
	sc.add_child(root)
	var fw := 1.8
	var fh := 1.2
	for k in 3:                                          # saffron, white, green: top to bottom
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(fw, fh / 3.0, 0.015)
		mi.mesh = bm
		mi.material_override = _flag_mats[k]
		mi.position = Vector3(0.06 + fw * 0.5, -0.15 - fh / 6.0 - k * fh / 3.0, 0)
		root.add_child(mi)
	var wheel := MeshInstance3D.new()                    # the chakra, navy, on the white on both sides
	var cm := CylinderMesh.new()
	cm.top_radius = 0.17
	cm.bottom_radius = 0.17
	cm.height = 0.02
	cm.radial_segments = 24
	wheel.mesh = cm
	wheel.material_override = _flag_mats[3]
	wheel.rotation.x = PI / 2
	wheel.position = Vector3(0.06 + fw * 0.5, -0.15 - fh / 2.0, 0)
	root.add_child(wheel)
	root.visible = _flag_up
	flags.append(root)


## The flags up by day, down from 6 PM to 6 AM (minute: the game clock's minutes, any day).
func set_flags(minute: float) -> void:
	var m := fposmod(minute, 1440.0)
	var up := m >= 360.0 and m < 1080.0
	if up == _flag_up:                                   # (a flag made later takes it as it's made)
		return
	_flag_up = up
	flags = flags.filter(func(n) -> bool: return is_instance_valid(n))
	for n in flags:
		n.visible = up


## The way in at a landmark's door (the user, 2026-12-30: "give opening to the door, opening to the hospital": its
## wall was blank where he goes in): glass double doors in an aluminium frame, set a little into the wall, with
## a lit panel over them and the doors' handles; on the landmark's front (+Z of its own frame). (--olddoors: none;
## "door_glass": false on a landmark whose design has its own doorway: the police station's wooden doors, up its steps)
var _old_doors := "--olddoors" in OS.get_cmdline_user_args()
static var _door_mats: Array = []
func _landmark_door(sc: Node3D, at: Vector3, text: String) -> void:
	if _door_mats.is_empty():
		var glass := StandardMaterial3D.new()
		glass.albedo_color = Color(0.1, 0.16, 0.2)
		glass.metallic = 0.6
		glass.roughness = 0.08
		var frame := StandardMaterial3D.new()
		frame.albedo_color = Color(0.62, 0.64, 0.66)
		frame.metallic = 0.8
		frame.roughness = 0.35
		var lit := StandardMaterial3D.new()
		lit.albedo_color = Color(1.0, 0.97, 0.9)
		lit.emission_enabled = true
		lit.emission = Color(1.0, 0.95, 0.85)
		lit.emission_energy_multiplier = 2.5
		var inside := StandardMaterial3D.new()          # (the lobby seen through the glass: warm light)
		inside.albedo_color = Color(0.85, 0.78, 0.6)
		inside.emission_enabled = true
		inside.emission = Color(0.9, 0.8, 0.6)
		inside.emission_energy_multiplier = 0.6
		_door_mats = [glass, frame, lit, inside]
	var root := Node3D.new()
	root.name = "Door"
	root.position = at
	sc.add_child(root)
	var box := func(size: Vector3, pos: Vector3, mat: Material) -> void:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = mat
		mi.position = pos
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	var W := 4.0
	var H := 3.0
	box.call(Vector3(W + 0.2, H + 0.1, 0.05), Vector3(0, (H + 0.1) * 0.5, -0.12), _door_mats[3])   # the lobby behind
	box.call(Vector3(W, H, 0.04), Vector3(0, H * 0.5, 0.06), _door_mats[0])                         # the glass
	for x in [-W * 0.5, -W * 0.25, 0.0, W * 0.25, W * 0.5]:                                       # the frame's uprights
		box.call(Vector3(0.09 if x != 0.0 else 0.06, H, 0.12), Vector3(x, H * 0.5, 0.08), _door_mats[1])
	box.call(Vector3(W + 0.09, 0.1, 0.12), Vector3(0, H, 0.08), _door_mats[1])                      # its head
	box.call(Vector3(W + 0.09, 0.06, 0.12), Vector3(0, 0.03, 0.08), _door_mats[1])                  # its sill
	for x in [-0.18, 0.18]:                                                                       # the push bars
		box.call(Vector3(0.04, 0.9, 0.05), Vector3(x, 1.1, 0.14), _door_mats[1])
	box.call(Vector3(W + 0.4, 0.45, 0.1), Vector3(0, H + 0.4, 0.1), _door_mats[2])                  # the lit panel
	var sign := Label3D.new()                                                                     # and on it
	sign.text = text                                          # (the 3D font has no Tamil letters)
	sign.font_size = 64
	sign.pixel_size = 0.0045
	sign.outline_size = 0
	sign.modulate = Color(0.08, 0.25, 0.45)
	sign.position = Vector3(0, H + 0.4, 0.16)
	sign.double_sided = false
	root.add_child(sign)


## Collision shapes live under one StaticBody3D, and are freed with their tile. Each says what it is to drive on
## (its "surface" meta: asphalt, concrete, ground): jeep.gd feels it under its wheels.
func _shape(node: Node3D, cs: CollisionShape3D, surface := "concrete") -> void:
	cs.set_meta("surface", surface)
	var _s0 := Time.get_ticks_usec()
	body.add_child(cs)
	Prof.add("shape_add", _s0)
	node.tree_exiting.connect(func() -> void:
		if is_instance_valid(cs):
			cs.queue_free())


## Ground height under (x, z) from loaded tiles, or NAN: what the city is built of there (the ground, a road, a
## footpath, a flyover, a roof), never a vehicle: a parked one's box, a car going by, anything that moves (a person
## stood "on the ground" beside a parked car had been put on its roof, one crossing on a passing car's bonnet).
func height_at(x: float, z: float) -> float:
	var k := Vector2i(floori(x / tile), floori(z / tile))
	if not loaded.has(k):
		return NAN
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 3000, z), Vector3(x, -500, z))
	var skip: Array[RID] = []
	for i in 6:
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return NAN
		var o = hit["collider"]
		if not (o == parked_body or o == street_body or o is AnimatableBody3D or o is PhysicsBody3D and not o is StaticBody3D):
			return hit["position"].y
		skip.append(hit["rid"])                        # (a vehicle or a body that moves: through it, to what's under)
		q.exclude = skip
	return NAN


## The ground to stand on at (x, z) near height `y` (a person's feet there now, a footpath's line): the surface
## from `up` m above it down to `down` m below, vehicles not counted; an awning, a balcony, a stall's roof over
## the footpath is higher than `up` and isn't ground. NAN if nothing's there (then the line's own height).
func ground_near(x: float, y: float, z: float, up := 1.0, down := 1.5) -> float:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, y + up, z), Vector3(x, y - down, z))
	var skip: Array[RID] = []
	for i in 4:
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return NAN
		var o = hit["collider"]
		if not (o == parked_body or o == street_body or o is AnimatableBody3D or o is PhysicsBody3D and not o is StaticBody3D):
			return hit["position"].y
		skip.append(hit["rid"])
		q.exclude = skip
	return NAN


## Is a person's body (a 0.35 m ball at the knees and the chest) at `p` inside a vehicle (parked, in the traffic,
## yours: anything that isn't the city)?
var _ped_q: PhysicsShapeQueryParameters3D

## vehicle_at, or the street's furniture (a tree, a pole, a stall, a bench): somewhere a person can't be.
func solid_at(p: Vector3) -> bool:
	return vehicle_at(p, not "--oldsight" in OS.get_cmdline_user_args())


func vehicle_at(p: Vector3, furniture := false) -> bool:
	var space := get_world_3d().direct_space_state
	if _ped_q == null:                                   # (one ball, one query, kept: asked many times a second)
		var ball := SphereShape3D.new()
		ball.radius = 0.35
		_ped_q = PhysicsShapeQueryParameters3D.new()
		_ped_q.shape = ball
	_ped_q.collision_mask = 0xFFFFFFFF                   # (the furniture's layer too)
	for h in [0.5, 1.1]:
		_ped_q.transform = Transform3D(Basis(), p + Vector3.UP * h)
		for r in space.intersect_shape(_ped_q, 6):
			var o = r["collider"]
			if o == parked_body or o is AnimatableBody3D or o is VehicleBody3D or o is RigidBody3D or (furniture and o == street_body):
				return true
	return false
