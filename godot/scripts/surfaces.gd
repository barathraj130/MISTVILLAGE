extends RefCounted
## What the ground is, for tyres and for feet alike (OPEN_WORLD_PLAN phase 6: one surface table). The city's
## collision shapes say what they are (city_streamer.gd _shape: "surface" meta: asphalt, concrete, gravel, earth,
## mud, shoulder, ground); jeep.gd reads the tyres' grip and drag here, gait.gd what it is underfoot (with the
## weather's wet: earth and open ground turn to mud, a road to a wet road) and how that changes his pace.
## (Wet roads take grip from tyres in jeep.gd's own weather term, as before: this table is the dry ground.)

## The node (a CollisionShape3D) a ray hit, or null: guarded for a body whose shapes were just removed (a tile
## unloading: its shapes gone from the node while the physics server still had them, "p_shape_index out of bounds").
static func shape_node(hit: Dictionary) -> Node:
	if hit.is_empty() or not hit.get("collider") is CollisionObject3D:
		return null
	var co := hit["collider"] as CollisionObject3D
	if not is_instance_valid(co) or co.is_queued_for_deletion() or co.get_shape_owners().is_empty():
		return null
	var idx := int(hit.get("shape", -1))
	var n := 0
	for oid in co.get_shape_owners():
		n += co.shape_owner_get_shape_count(oid)
	if idx < 0 or idx >= n:
		return null
	var oid := co.shape_find_owner(idx)
	return co.shape_owner_get_owner(oid) as Node if oid >= 0 else null


## Tyres: grip (× the tyre's own), drag (N per tonne at speed: sinking, rolling through it).
const TYRE := {
	"asphalt": [1.0, 0.0],
	"concrete": [1.0, 0.0],
	"gravel": [0.65, 40.0],
	"earth": [0.85, 25.0],         # a village road's packed earth: nearly a road's grip
	"mud": [0.4, 100.0],
	"shoulder": [0.85, 160.0],
	# (world physics stage 3: the ground off the road, each its own)
	"grass": [0.7, 260.0],          # a field, a verge: soft, a little slippery
	"forest": [0.6, 340.0],         # leaf litter and roots over earth
	"sand": [0.5, 600.0],           # a riverbed, a building site's heap: the tyres dig in
	"rock": [0.9, 30.0],            # bare rock, a cutting: firm, hard on the tyres
	"silt": [0.3, 900.0],           # a lake or a flooded dip's bed: under water, deep and soft
}
const TYRE_ELSE := [0.62, 420.0]   # open ground, a field

## Feet: his pace (× what he means to go), how quickly he gets going and stops (×), the step's sound.
const FOOT := {
	"asphalt": {"pace": 1.0, "accel": 1.0, "stop": 1.0},
	"concrete": {"pace": 1.0, "accel": 1.0, "stop": 1.0},
	"wet_road": {"pace": 1.0, "accel": 1.0, "stop": 0.85},    # careful stopping; no slipping
	"grass": {"pace": 0.96, "accel": 1.0, "stop": 1.0},
	"earth": {"pace": 0.95, "accel": 1.0, "stop": 1.0},
	"sand": {"pace": 0.88, "accel": 0.7, "stop": 1.0},        # gravel and sand: slow to push off
	"mud": {"pace": 0.8, "accel": 0.65, "stop": 0.8},
	"rock": {"pace": 0.93, "accel": 0.9, "stop": 1.0},        # (stage 3: careful footing on rock)
	"forest": {"pace": 0.9, "accel": 0.9, "stop": 0.95},      # leaf litter, roots underfoot
	"silt": {"pace": 0.75, "accel": 0.6, "stop": 0.7},        # a pond's or a flood's soft bed
}

## (stage 3) What a surface's kind becomes where it is: a "ground" inside a forest pocket is forest floor; anything
## under standing water (a lake, a flooded dip) is its soft bed. The city registers `where` (city_streamer.gd:
## (x, z) → "forest" or ""); water_physics.gd says where the water is.
static var where: Callable = Callable()
const WaterPhysics := preload("res://scripts/physics/water_physics.gd")


static func at(kind: String, p: Vector3) -> String:
	if WaterPhysics.submerged(p + Vector3.UP * 0.05) > 0.05 and kind in ["ground", "earth", "gravel", "shoulder", "mud", "sand"]:
		return "silt"
	if kind == "ground" and where.is_valid() and str(where.call(p.x, p.z)) == "forest":
		return "forest"
	return kind


## The tyres' surface, with the weather's wet (0..1): open ground and earth turn to mud in the rain, as underfoot.
static func tyre_kind(kind: String, wet: float) -> String:
	if wet > 0.5 and kind in ["ground", "earth", "shoulder", "grass", "forest"]:
		return "mud"
	return kind


static func tyre(kind: String) -> Array:
	return TYRE.get(kind, TYRE_ELSE)


## The ground under his feet, from the collision's kind and how wet it is (0..1).
static func foot(kind: String, wet: float) -> String:
	match kind:
		"ground", "grass":
			return "mud" if wet > 0.5 else "grass"
		"forest":
			return "mud" if wet > 0.7 else "forest"
		"rock", "sand", "silt":
			return kind
		"earth", "shoulder":
			return "mud" if wet > 0.5 else "earth"
		"gravel":
			return "sand"
		"mud":
			return "mud"
		"asphalt", "concrete":
			return "wet_road" if wet > 0.35 else kind
	return "concrete"


static func foot_of(kind: String) -> Dictionary:
	return FOOT.get(kind, FOOT["concrete"])
