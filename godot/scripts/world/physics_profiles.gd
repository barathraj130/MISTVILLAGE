extends RefCounted
## One place for how the world's movable things behave (docs/PHYSICS_AND_BIKE_PLAN_2026-11-16.md A1): every builder
## names a thing by its kind (tools/story_rooms.py Move_<kind>_<n>; city rooms the same) and this says what it is:
## its mass, how it slides on a floor, how quickly it settles; static things (walls, counters, almirahs, desks) are
## never here. New kinds of object get a line here, not new physics code.
##   kind      mass kg   friction (on tile)   damping (linear, angular)   what he can do
## (stage 4: linear damping is the air's, nearly nothing: a dropped thing falls at g, a shoved one slides till the
##  floor's friction stops it. It was 1.2–2.5, which made falls slow-motion: a crate from 1.2 m landed at 1.5 m/s,
##  not 4.8. Angular damping stays: things on a floor don't spin on.)
const PROFILES := {
	"chair":       {"mass": 7.0,  "friction": 0.3,  "damp": 0.1, "adamp": 4.0, "push": true, "material": "plastic"},   # office chair on castors, plastic chair
	"stool":       {"mass": 3.0,  "friction": 0.45, "damp": 0.1, "adamp": 4.0, "push": true, "material": "wood"},
	"bin":         {"mass": 2.0,  "friction": 0.5,  "damp": 0.1, "adamp": 3.0, "push": true, "material": "plastic"},   # a plastic dustbin
	"box":         {"mass": 4.0,  "friction": 0.55, "damp": 0.1, "adamp": 4.0, "push": true, "material": "card"},      # a carton
	"crate":       {"mass": 18.0, "friction": 0.6,  "damp": 0.1, "adamp": 5.0, "push": true, "material": "wood"},      # a wooden crate
	"table_small": {"mass": 12.0, "friction": 0.5,  "damp": 0.1, "adamp": 5.0, "push": true, "material": "wood"},
	"drum":        {"mass": 25.0, "friction": 0.6,  "damp": 0.1, "adamp": 5.0, "push": true, "material": "plastic"},   # a plastic drum, part full
	# (stage 4: more of what's about a house, a shop, a godown)
	"bucket":      {"mass": 1.2,  "friction": 0.5,  "damp": 0.1, "adamp": 2.0, "push": true, "material": "plastic"},
	"pot":         {"mass": 1.8,  "friction": 0.35, "damp": 0.1, "adamp": 1.5, "push": true, "material": "metal"},     # a steel vessel
	"bottle":      {"mass": 0.5,  "friction": 0.4,  "damp": 0.1, "adamp": 1.0, "push": true, "material": "plastic"},
	"plank":       {"mass": 6.0,  "friction": 0.55, "damp": 0.1, "adamp": 3.0, "push": true, "material": "wood"},
	"brick":       {"mass": 3.2,  "friction": 0.7,  "damp": 0.1, "adamp": 3.0, "push": true, "material": "stone"},
}
const DEFAULT := "box"


static func of(kind: String) -> Dictionary:
	return PROFILES.get(kind, PROFILES[DEFAULT])


## A rigid body set up as its kind (mass, a shared physics material per kind, damping, sleeping when at rest).
static var _mats := {}


static func apply(rb: RigidBody3D, kind: String) -> void:
	var p := of(kind)
	rb.mass = float(p["mass"])
	if not _mats.has(kind):
		var m := PhysicsMaterial.new()
		m.friction = float(p["friction"])
		m.bounce = 0.0
		_mats[kind] = m
	rb.physics_material_override = _mats[kind]
	rb.linear_damp = float(p["damp"])
	rb.angular_damp = float(p["adamp"])
	rb.can_sleep = true
	rb.set_meta("movable", kind)
	if rb.mass < 4.0:                                  # (stage 6: light enough for the wind to move, wind.gd)
		rb.add_to_group("light_movable")
	if not rb.has_node("Impacts"):                     # (stage 4: what it sounds like when it hits something)
		var im = load("res://scripts/physics/impacts.gd").new()
		im.name = "Impacts"
		im.material = str(p.get("material", "wood"))
		rb.add_child(im)
