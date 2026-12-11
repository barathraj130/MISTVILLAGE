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
	# (heavier things: a full LPG cylinder, a rice sack in a godown: a man leaning in can shift the cylinder, not the sack)
	"gas_cylinder": {"mass": 30.0, "friction": 0.4, "damp": 0.1, "adamp": 4.0, "push": true, "material": "metal"},   # 14.2 kg gas + 15.5 kg steel
	"sack":        {"mass": 50.0, "friction": 0.75, "damp": 0.1, "adamp": 6.0, "push": true, "material": "card"},     # 50 kg of rice in jute
}
## How much a thing bounces off a hard floor, by what it's made of (the coefficient of restitution, roughly: a plastic
## bottle or bucket comes off a tiled floor a little, steel rings and hops, wood and stone barely, card and jute not at
## all). Before, every material landed dead (0).
const BOUNCE := {"plastic": 0.3, "metal": 0.22, "wood": 0.12, "stone": 0.06, "card": 0.03}
## A person pushing (player.gd, and anyone walking into a movable): how hard, how fast. A bump is ~90 N; leaning in for
## half a second it's ~240 N (a man's steady push). It is MOMENTUM, not a fixed shove: never more than it takes to
## bring the thing up to his own pace (a light thing is carried or nudged along at his walk, a touch ahead if it's
## under 2 kg: kicked), and the floor's friction (the engine's) decides what the force can move at all: a crate
## slides, a drum moves with effort, a full rice sack (μ·m·g ≈ 370 N) stays where it is.
const PUSH_BUMP := 90.0
const PUSH_LEAN := 240.0
const PUSH_POWER := 220.0                # W: a man's steady pushing power (F x v): a heavy load slows him (a drum at a
                                         # stroll, a crate a little under his walk), a light one doesn't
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
		m.bounce = float(BOUNCE.get(str(p.get("material", "wood")), 0.1))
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


## A push from someone walking at `pace` (m/s) along `dir` (flat), leaning in for `lean` seconds, at world point `at`;
## for this physics tick (dt). Returns the impulse given (N·s).
static func push(rb: RigidBody3D, dir: Vector3, pace: float, lean: float, dt: float, at: Vector3) -> float:
	dir.y = 0.0
	if dir.length() < 1e-4 or rb == null:
		return 0.0
	dir = dir.normalized()
	var force := lerpf(PUSH_BUMP, PUSH_LEAN, clampf(lean / 0.5, 0.0, 1.0))
	force = minf(force, PUSH_POWER / maxf(rb.linear_velocity.dot(dir), 0.3))   # (his power: the faster it goes, the less he can add)
	var target := maxf(pace, 0.5) * (1.25 if rb.mass < 2.0 else 1.0)   # (a kick sends a light thing a little ahead)
	var need := rb.mass * (target - rb.linear_velocity.dot(dir))         # (the momentum it lacks, to move with him)
	if need <= 0.0:
		return 0.0
	var j := minf(force * dt, need)
	rb.sleeping = false                                  # (asleep at rest: wake it, or the push is lost)
	rb.apply_impulse(dir * j, at - rb.global_position)
	return j
