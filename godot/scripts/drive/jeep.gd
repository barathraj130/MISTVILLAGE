extends VehicleBody3D
## Your car: a premium mid-size SUV in the style of the Mahindra XUV700 (no badges or logos):
## long sleek body, black roof with rails, big black grille with chrome slats, C-shaped LED
## daytime running lights, split tail lamps, flush door handles, 18" alloys. Right-hand drive,
## keeps left. Inside: a dual-screen dashboard with a digital speed/RPM readout, a steering
## wheel that turns, and a live rear-view mirror.
##
## Driving is tuned like Euro Truck Simulator: steering ramps in gently, is speed-sensitive and
## self-centres; throttle and brakes ramp too; a calm, heavy body with soft suspension.
## (The file keeps its old name, jeep.gd, so the rest of the game needs no changes.)

const Dents := preload("res://scripts/drive/dents.gd")
const DamageStages := preload("res://scripts/drive/damage_stages.gd")
const Surfaces := preload("res://scripts/surfaces.gd")
const WaterPhysics := preload("res://scripts/physics/water_physics.gd")
const Splash := preload("res://scripts/physics/splash.gd")
const Prof := preload("res://scripts/drive/prof.gd")
const MB := preload("res://scripts/drive/mesh_builder.gd")
const RiderPose := preload("res://scripts/drive/rider_pose.gd")
const Fleet := preload("res://scripts/drive/fleet.gd")
const CockpitKit := preload("res://scripts/drive/cockpit.gd")
const CarScreens := preload("res://scripts/drive/car_screens.gd")
## where the wipers park (centre of their pivots) and how long they are, per vehicle
const WIPERS := {"luxury_suv": [Vector3(0, 1.12, 1.06), 0.62], "coupe": [Vector3(0, 0.84, 0.74), 0.5],
	"xuv": [Vector3(0, 1.2, 1.22), 0.6], "hatchback": [Vector3(0, 0.9, 0.9), 0.52], "sedan": [Vector3(0, 0.9, 0.96), 0.52],
	"taxi": [Vector3(0, 0.9, 0.96), 0.52], "bus": [Vector3(0, 1.62, 5.18), 1.0], "lorry": [Vector3(0, 1.98, 4.42), 0.9]}
const FWD := 1.0                   # VehicleBody3D drives along +Z with positive engine force
const BRAKE := 55.0
const MAX_STEER := 0.6             # at a crawl; shrinks with speed
const HIGH_SPEED_STEER := 0.045    # at ~110 km/h
const CAR_STEER_IN := 0.95         # a car's wheel from straight to full, per second (about 1 s at 0.7), at town speeds
const CAR_STEER_BACK := 3.2        # and back to straight, or across to the other side
const CAR_LAT := 0.88              # how much of the tyres' grip the full key asks for: a margin is kept for braking
const CAR_YAW := 5.0               # how firmly a car is held to the line its front wheels ask for (1/s)
## Steering sensitivity, 0.4 (very calm) … 1.5 (quick). [ and ] change it in the game; it's saved.
static var steer_sens := 0.7
const TOP_SPEED := 44.0            # m/s ≈ 160 km/h, governed
const DRIVER_SEAT := Vector3(-0.42, 1.5, -0.08)    # right-hand seat (+X is the car's left)
## The player's sports coupe, built in Blender by tools/coupe.py → tools/export_coupe.py.
## Without it (or with --xuv) the procedural XUV-style SUV below is used instead.
const COUPE := "res://assets/vehicles/coupe.glb"
const COUPE_CABIN := Vector3(0, -0.12, -0.15)       # cockpit parts sit lower and further back
# 6-speed diesel automatic: 450 N·m from 1,600–2,800 rpm
const RATIOS := [4.46, 2.61, 1.66, 1.24, 1.0, 0.83]
const REVERSE := 4.0
const FINAL := 3.6
const WHEEL_R := 0.36
const IDLE := 780.0
const REDLINE := 4500.0

## What drives each kind of vehicle (tunable, measured in tests/vehicle_lab.gd, not claims about real models):
##   torque   the engine's curve, [rpm, N·m] points (straight lines between)
##   ratios   the gears (overall with "final"); "cvt": [low, high] overall ratios, the engine held near its best
##   idle, redline, up   rpm; up: the upshift point at light and at full throttle
##   brake_g  full braking, in g (scaled to the mass: a bus and a hatchback stop as they weigh)
##   cda      drag area (Cd × frontal m²): air drag ½ρ·CdA·v²;  crr: rolling resistance × weight
##   grip     tyre friction (VehicleWheel3D's friction slip)
##   lat_g    the most a corner asks of it, g, dry tarmac (less wet and off the road): the steering asks no more turn
##            than this holds (as the two-wheelers' bars): cars 0.85, SUVs 0.78, the auto-rickshaw 0.55 (three wheels,
##            light and high: past that it would lift a wheel), buses 0.4. Godot's wheels hold far more sideways than
##            any tyre, so without it a car's corner was set only by its steering (docs/VEHICLE_LAB.md); wet and off-road scale it
##   wet_k    how much of the wet's loss these tyres feel (1 a car's; a scooter's narrow small tyres more)
const DRIVE := {
	"diesel_suv": {"torque": [[780.0, 220.0], [1600.0, 450.0], [2800.0, 450.0], [4500.0, 300.0]], "ratios": [4.46, 2.61, 1.66, 1.24, 1.0, 0.83],
		"final": 3.6, "reverse": 4.0, "idle": 780.0, "redline": 4500.0, "up": [2000.0, 3600.0], "brake_g": 0.85, "cda": 0.95, "crr": 0.015, "grip": 4.6, "lat_g": 0.78},
	"petrol_car": {"torque": [[800.0, 70.0], [2000.0, 100.0], [4200.0, 113.0], [6200.0, 95.0]], "ratios": [3.55, 1.95, 1.29, 0.97, 0.78],
		"final": 4.1, "reverse": 3.5, "idle": 800.0, "redline": 6200.0, "up": [2600.0, 5600.0], "brake_g": 0.85, "cda": 0.65, "crr": 0.013, "grip": 4.6, "lat_g": 0.85,
		"rear_grip": 1.08},
	"sport": {"torque": [[800.0, 250.0], [1800.0, 420.0], [5000.0, 420.0], [6800.0, 330.0]], "ratios": [3.8, 2.3, 1.6, 1.25, 1.0, 0.82],
		"final": 3.5, "reverse": 3.5, "idle": 850.0, "redline": 6800.0, "up": [2800.0, 6200.0], "brake_g": 0.95, "cda": 0.6, "crr": 0.012, "grip": 5.0, "lat_g": 0.95,
		"rear_grip": 0.94},
	"auto": {"torque": [[1200.0, 8.0], [3000.0, 12.5], [5000.0, 12.0], [6500.0, 9.0]], "ratios": [3.9, 2.4, 1.6, 1.15],
		"final": 8.5, "reverse": 3.9, "idle": 1200.0, "redline": 6500.0, "up": [3500.0, 5800.0], "brake_g": 0.6, "cda": 1.2, "crr": 0.02, "grip": 4.0, "lat_g": 0.55},
	"scooter": {"torque": [[1500.0, 6.0], [5000.0, 8.8], [7500.0, 8.0], [9000.0, 6.0]], "cvt": [22.0, 8.0], "rpm_band": [3200.0, 7000.0],
		"final": 1.0, "reverse": 0.0, "idle": 1500.0, "redline": 9000.0, "up": [0.0, 0.0], "brake_g": 0.7, "cda": 0.6, "crr": 0.015, "grip": 4.0,
		"wet_k": 1.55},
	"bike": {"torque": [[1500.0, 6.0], [4000.0, 11.0], [7000.0, 13.0], [9500.0, 11.0]], "ratios": [27.0, 18.0, 13.5, 11.5, 10.3],
		"final": 1.0, "reverse": 0.0, "idle": 1400.0, "redline": 9500.0, "up": [4000.0, 8500.0], "brake_g": 0.8, "cda": 0.5, "crr": 0.015, "grip": 4.4,
		"wet_k": 1.3},
	"heavy": {"torque": [[600.0, 400.0], [1200.0, 800.0], [1800.0, 800.0], [2600.0, 600.0]], "ratios": [4.5, 2.8, 1.8, 1.3, 1.0],
		"final": 4.0, "reverse": 4.5, "idle": 600.0, "redline": 2600.0, "up": [1400.0, 2300.0], "brake_g": 0.55, "cda": 6.5, "crr": 0.008, "grip": 4.2, "lat_g": 0.4},
	"light_truck": {"torque": [[700.0, 120.0], [1500.0, 250.0], [2800.0, 250.0], [3800.0, 190.0]], "ratios": [5.0, 2.9, 1.8, 1.25, 1.0],
		"final": 4.3, "reverse": 4.5, "idle": 700.0, "redline": 3800.0, "up": [1800.0, 3200.0], "brake_g": 0.65, "cda": 2.6, "crr": 0.01, "grip": 4.4, "lat_g": 0.5},
	"tractor": {"torque": [[800.0, 120.0], [1400.0, 180.0], [2200.0, 170.0]], "ratios": [9.0, 6.0, 4.0, 2.6], "final": 6.0, "reverse": 9.0,
		"idle": 800.0, "redline": 2200.0, "up": [1300.0, 2000.0], "brake_g": 0.4, "cda": 3.0, "crr": 0.03, "grip": 5.0, "lat_g": 0.4},
}
## Which profile each vehicle has, and its own scale of the engine ("tq") where it differs from its kind's.
const DRIVE_OF := {"luxury_suv": ["diesel_suv", 1.0], "xuv": ["diesel_suv", 1.0], "suv": ["diesel_suv", 0.75], "van": ["diesel_suv", 0.6],
	"coupe": ["sport", 1.0], "hatchback": ["petrol_car", 1.0], "sedan": ["petrol_car", 1.15], "kovira_sereno": ["petrol_car", 1.0], "zyren_meridian": ["petrol_car", 1.15],
	"zyren_solenne": ["petrol_car", 1.2], "kovira_heritage": ["petrol_car", 0.85], "zyren_vanta": ["sport", 1.0], "taxi": ["petrol_car", 1.15],
	"auto": ["auto", 1.0], "bus": ["heavy", 1.0], "lorry": ["heavy", 1.1], "delivery": ["light_truck", 1.0], "tractor": ["tractor", 1.0],
	"bike": ["bike", 1.0], "karthik_scooter": ["scooter", 1.0], "scooter": ["scooter", 1.0]}
## How each kind of engine sounds (synthesised, _fill_engine): "fires" a revolution (a single-cylinder four-stroke
## 0.5, a four-cylinder 2, a six 3), the harmonics' weights and a sub-octave, how sharp each firing is ("pulse") and
## how much clatter rides on it (idle, full load), a turbo's whistle, a CVT belt's whine, a rattle, and the overall level.
const ENGINE_SOUND := {
	"diesel_suv": {"fires": 2.0, "harm": [0.6, 0.35, 0.2, 0.0], "sub": 0.12, "pulse": 6.0, "noise": [0.2, 0.4], "turbo": 0.035, "whine": 0.0, "rattle": 0.0, "level": 1.0},
	"petrol_car": {"fires": 2.0, "harm": [0.5, 0.4, 0.25, 0.12], "sub": 0.04, "pulse": 3.0, "noise": [0.04, 0.12], "turbo": 0.0, "whine": 0.0, "rattle": 0.0, "level": 0.85},
	"sport": {"fires": 3.0, "harm": [0.55, 0.45, 0.35, 0.2], "sub": 0.1, "pulse": 4.0, "noise": [0.06, 0.2], "turbo": 0.02, "whine": 0.0, "rattle": 0.0, "level": 1.1},
	"auto": {"fires": 0.5, "harm": [0.4, 0.3, 0.3, 0.25], "sub": 0.15, "pulse": 10.0, "noise": [0.3, 0.5], "turbo": 0.0, "whine": 0.0, "rattle": 0.25, "level": 0.9},
	"scooter": {"fires": 0.5, "harm": [0.5, 0.35, 0.3, 0.2], "sub": 0.05, "pulse": 8.0, "noise": [0.1, 0.2], "turbo": 0.0, "whine": 0.03, "rattle": 0.0, "level": 0.7},
	"bike": {"fires": 0.5, "harm": [0.6, 0.4, 0.25, 0.1], "sub": 0.25, "pulse": 7.0, "noise": [0.15, 0.3], "turbo": 0.0, "whine": 0.0, "rattle": 0.0, "level": 0.95},
	"heavy": {"fires": 3.0, "harm": [0.7, 0.4, 0.2, 0.1], "sub": 0.2, "pulse": 5.0, "noise": [0.3, 0.5], "turbo": 0.02, "whine": 0.0, "rattle": 0.05, "level": 1.25},
	"light_truck": {"fires": 2.0, "harm": [0.6, 0.35, 0.2, 0.05], "sub": 0.15, "pulse": 6.0, "noise": [0.3, 0.5], "turbo": 0.02, "whine": 0.0, "rattle": 0.05, "level": 1.05},
	"tractor": {"fires": 1.5, "harm": [0.6, 0.4, 0.3, 0.1], "sub": 0.3, "pulse": 7.0, "noise": [0.4, 0.6], "turbo": 0.0, "whine": 0.0, "rattle": 0.15, "level": 1.1},
}

## Godot's VehicleBody3D brake is a force-like number per wheel: this many N of stopping per unit (measured).
const BRAKE_K := 236.0

const PAINT := Color(0.035, 0.12, 0.36)      # electric blue
const BLACK := Color(0.015, 0.015, 0.017)
const CHROME := Color(0.55, 0.56, 0.58)
const CLADDING := Color(0.03, 0.03, 0.032)

## A crash: which side took it (front, rear, left, right), how hard (0..1), and what it hit (city_test.gd fines it,
## the police hear of it).
signal impacted(zone: String, severity: float, other: Object)

## Driver inputs. The keyboard fills these unless `autopilot` is on.
var autopilot := false
var doze := false                     # (his eyes shut a moment, city/drowsy.gd: the wheel drifts, the throttle stays)
var doze_steer := 0.0
var cap_kmh := 0.0                    # (shaken after a crash, drowsy.gd: no faster than this; 0 none)
var throttle_cap := 1.0
var in_throttle := 0.0
var in_brake := 0.0
var in_steer := 0.0
var in_handbrake := false
var speed := 0.0                   # forward speed, m/s
var lights_on := false
var honked := false
var last_honk_ms := -1                  # (when he last sounded the horn: the traffic and the people ahead make way)
var gear := 1                      # 0 = reverse, 1..6
var rpm := IDLE
var drive_kind := "diesel_suv"     # this vehicle's DRIVE profile, and what it reads from it:
var ratios: Array = RATIOS
var final_drive := FINAL
var reverse_ratio := REVERSE
# the key turned off: he's off it, walking (city_test.gd toggle_on_foot) — no engine heard; and its lamps out with
# the key (parked at night it had stood with its headlights on the wall, the user, 2026-12-31 "turn off the vehicle")
var engine_off := false:
	set(v):
		engine_off = v
		if is_inside_tree():
			_beams()
var _paddle_t := 0.0                # a two-wheeler walked back by his feet: how long the brake's been held at a stop
var idle_rpm := IDLE
var redline := REDLINE
var _curve: Array = []
var _up := [2000.0, 3600.0]
var _cvt: Array = []               # [low, high] overall ratios of a CVT (a scooter's), else empty
var _band := [3200.0, 7000.0]      # a CVT holds the engine here, from light to full throttle
var brake_full := BRAKE            # full braking for this mass
var cda := 0.95
var crr := 0.015
var tyre_grip := 4.6
var wet_k := 1.0
var rear_grip := 1.0               # the rear tyres' grip against the front's: over 1 a car understeers, under 1 its tail steps out
var _feel_t := 0.0                 # (the road under it, looked at ten times a second)
var _hb_on := false                # (the handbrake's hold on the rear tyres, to let go of)
## Damage, from crashes: each side 0..1, and what it does (readable, never the end of it: repair() mends it all):
## the front past 0.45 breaks the headlights, past 0.65 cracks the windscreen; a bent front pulls the steering;
## past 2.5 in all, the engine limps at 60%.
var damage := {"front": 0.0, "rear": 0.0, "left": 0.0, "right": 0.0}
var _v_prev := Vector3.ZERO
var hit_velocity := Vector3.ZERO   # the last crash: its velocity just before, and the way the other pushed it (world)
var hit_normal := Vector3.ZERO
var hit_point := Vector3.ZERO      # (world)
var hit_collider: Object = null     # (what it hit, and which of its shapes: testing, --kerbtest)
var hit_shape := -1
var _dents := {}                   # the meshes a crash has dented → their originals (dents.gd)
var _stage_keep := {}              # damage_stages.gd's originals for this vehicle
var damage_stage := 0              # 0 pristine … 5 burnt-out (damage_stages.gd)
var burnt := false
var _fire_t := -1.0                # (a wreck hit hard again: the fire, then burnt-out)
var _smoke: CPUParticles3D
var _glass_mat: Material           # the windscreen before it cracked
var _glass_tint: StandardMaterial3D  # the car's glass: dark from outside, nearly clear from inside (set_cockpit)
const GLASS_IN := 0.12
var _share := Vector4.ZERO         # a crash with something kinematic: (normal, speed along it) to set next step
var _crash := 0.0                  # (the crunch, sounding)
var _crash_phase := 0.0
var _wb := 0.0                        # (_wheelbase(), once worked out)
var _hb_t := 0.0                      # (s the rear tyres still take to grip again, the handbrake let go)
var _hit_ms := -10000               # (when it was last hit, ms)
var two_wheeler := false           # a scooter or a motorbike: two wheels in line, balanced and leaning (_balance)
var lean := 0.0                    # its lean now (rad, + to its left) and the lean the turn asks for
var lean_target := 0.0
var _lean_i := 0.0                 # (the balance's memory of a lean it hasn't reached: a turn's steady push outward)
var manual := false
var cockpit := false
var is_coupe := false
var seat := DRIVER_SEAT            # eye position for the cockpit camera
var _coupe_wheels: Array = []      # [[wheel parts Node3D, Transform3D in car space, is_front]]
var out_of_fuel := false
var surface := "asphalt"           # asphalt | shoulder | ground (from the road graph)
var _weather_grip := 1.0
var _surface_grip := 1.0
var _surface_drag := 0.0           # extra rolling resistance off the tarmac, N per (m/s)           # engine starves: no drive, just idle coasting
var _wheels: Array = []

var _shift_timer := 0.0
const REVERSE_HOLD := 0.8                # s stopped on the brake before the box goes into reverse
var _rev_hold := 0.0
var _steer_in := 0.0               # smoothed steering input
var _thr := 0.0                    # smoothed pedals
var _brk := 0.0
var _driver: MeshInstance3D
var delivery_bag := false          # a rider's thermal delivery bag on his back: only on a delivery shift
var _bag: Node3D
var _glass: MeshInstance3D
var _steering_wheel: Node3D
var _screen_speed: Label3D
var _screen_info: Label3D
## The inside mirror is a second picture of the city: drawn every frame, out to 800 m, it doubled the draws and took
## the driver's seat from 80 to 120 ms a frame (2026-12-26). The street behind him, twelve times a second.
const MIRROR_FAR := 160.0
const MIRROR_EVERY := 0.08
var _mirror_t := 0.0
var _mirror_vp: SubViewport
var _mirror_cam: Camera3D
var _headlights: Array = []
var _lamp_mat: StandardMaterial3D
var _tail_mat: StandardMaterial3D
var _rev_mat: StandardMaterial3D
var _ind_mats: Array = []          # [left, right]
var _ind_boxes: Array = []         # the stand-in indicator lamps _corner_lamps makes (hidden when the model has its own)
var indicator := 0                 # 0 off, 1 left, -1 right, 2 hazards
var _ind_yaw := 0.0
var _blink := 0.0
var last_dv := 0.0                 # the last hit's change of speed, m/s (unclamped, unlike its severity)
var jolt := 0.0                    # vertical shock this frame (m/s² change): camera shake, suspension thud
var slip := 0.0                    # how much the tyres are sliding (0 grip .. 1 skidding): squeal
var _vy_prev := 0.0
var _abs_t := 0.0
var _road: AudioStreamPlayer
var _road_lp := [0.0, 0.0, 0.0]    # filter states: wind, rumble, squeal noise
var _squeal_phase := 0.0
var _thud := 0.0
var _turbo_phase := 0.0
var _engine: AudioStreamPlayer
var _horn: AudioStreamPlayer
var _engine_phase := 0.0
var _horn_phase := 0.0
var _horn_time := 0.0


## Every drivable vehicle. "glb": the user's Blender cars (tools/*.py → assets/vehicles/), with
## separate wheels and (luxury SUV) a modelled interior. Others reuse the traffic / parked models.
## len/w/h in metres; torque multiplies the 450 N·m curve; top in m/s; seat = driver's eyes.
const BASE_SPECS := {
	## Karthik's own SUV: a full-size luxury SUV of our own (tools/cars/build_car.py --kind luxury; the user's premium
	## SUV brief, 17 Nov): 5.05 m, 22-inch wheels, its own cabin; its weight and drive as before.
	"luxury_suv": {"name": "Luxury SUV", "glb": "res://assets/vehicles/car_luxury.glb", "mass": 2350.0,
		"com": Vector3(0, 0.62, 0.05), "radius": 0.415, "rest": 0.2, "travel": 0.22, "stiff": 34.0, "torque": 1.15,
		"top": 50.0, "seat": Vector3(-0.37, 1.62, -0.2), "own_cabin": true, "glass": "Glass",
		"head": ["Headlight", "DRL"], "tail": ["Taillight"], "lamp": Vector3(0.75, 1.03, 2.47),
		"boxes": [[Vector3(2.02, 0.9, 4.94), Vector3(0, 0.8, 0)], [Vector3(1.66, 0.56, 3.3), Vector3(0, 1.5, -0.5)]],
		"ind": [Vector3(0.92, 1.03, 2.46), Vector3(0.89, 1.1, -2.47), Vector3(0.6, 0.58, -2.48)]},
	"coupe": {"name": "Sports Coupe", "glb": "res://assets/vehicles/coupe.glb", "mass": 1450.0,
		"com": Vector3(0, 0.32, 0.05), "radius": 0.34, "rest": 0.16, "travel": 0.14, "stiff": 48.0, "torque": 1.0,
		"top": 52.0, "seat": Vector3(-0.4, 1.17, -0.36), "cabin": Vector3(0, -0.12, -0.15), "glass": "Canopy",
		"head": ["Headlight"], "tail": ["TailBar"], "lamp": Vector3(0.6, 0.6, 2.12),
		"boxes": [[Vector3(1.9, 0.72, 4.5), Vector3(0, 0.55, 0)], [Vector3(1.25, 0.45, 2.1), Vector3(0, 1.02, -0.4)]],
		"ind": [Vector3(0.74, 0.42, 2.12), Vector3(0.62, 0.62, -2.25), Vector3(0.45, 0.5, -2.27)]},
	"xuv": {"name": "SUV", "procedural": true, "mass": 2000.0, "com": Vector3(0, 0.42, 0.05), "radius": 0.36,
		"torque": 1.0, "top": 44.0, "seat": DRIVER_SEAT, "lamp": Vector3(0.72, 0.98, 2.3)},
	## our own hatchback, SUV and MPV (tools/cars/build_car.py: each its own body, cabin and physics)
	"hatchback": {"name": "Hatchback", "glb": "res://assets/vehicles/car_hatchback.glb", "mass": 950.0,
		"com": Vector3(0, 0.42, 0.08), "radius": 0.305, "rest": 0.16, "travel": 0.16, "stiff": 40.0, "torque": 0.55,
		"top": 42.0, "seat": Vector3(-0.37, 1.32, -0.2), "own_cabin": true, "glass": "Glass",
		"head": ["Headlight", "DRL"], "tail": ["Taillight"], "lamp": Vector3(0.62, 0.7, 1.88),
		"boxes": [[Vector3(1.72, 0.66, 3.84), Vector3(0, 0.56, 0)], [Vector3(1.3, 0.55, 2.6), Vector3(0, 1.17, -0.4)]],
		"ind": [Vector3(0.75, 0.7, 1.86), Vector3(0.78, 1.0, -1.9), Vector3(0.5, 0.45, -1.92)]},
	"mpv": {"name": "MPV", "glb": "res://assets/vehicles/car_mpv.glb", "mass": 1250.0,
		"com": Vector3(0, 0.5, 0.0), "radius": 0.315, "rest": 0.17, "travel": 0.18, "stiff": 38.0, "torque": 0.66,
		"top": 44.0, "seat": Vector3(-0.37, 1.36, 0.02), "own_cabin": true, "glass": "Glass",
		"head": ["Headlight", "DRL"], "tail": ["Taillight"], "lamp": Vector3(0.62, 0.7, 2.18),
		"boxes": [[Vector3(1.76, 0.7, 4.43), Vector3(0, 0.6, 0)], [Vector3(1.4, 0.62, 3.3), Vector3(0, 1.3, -0.4)]],
		"ind": [Vector3(0.76, 0.7, 2.16), Vector3(0.8, 1.0, -2.2), Vector3(0.5, 0.45, -2.2)]},
	## the reference sedan (tools/cars/sedan_ref.py: our own, 3.995 m, right-hand drive, its own cabin)
	"sedan": {"name": "Sedan", "glb": "res://assets/vehicles/car_sedan.glb", "mass": 1080.0,
		"com": Vector3(0, 0.42, 0.05), "radius": 0.31, "rest": 0.16, "travel": 0.17, "stiff": 38.0, "torque": 0.62,
		"top": 46.0, "seat": Vector3(-0.37, 1.31, -0.24), "own_cabin": true, "glass": "Glass",
		"head": ["Headlight", "DRL"], "tail": ["Taillight"], "lamp": Vector3(0.62, 0.7, 1.95),
		"boxes": [[Vector3(1.72, 0.66, 3.98), Vector3(0, 0.56, 0)], [Vector3(1.3, 0.52, 2.2), Vector3(0, 1.16, -0.3)]],
		"ind": [Vector3(0.75, 0.7, 1.93), Vector3(0.75, 0.92, -1.98), Vector3(0.5, 0.45, -2.0)]},
	"kovira_sereno": {"name": "Kovira Sereno", "glb": "res://assets/vehicles/car_kovira_sereno.glb", "mass": 1080.0,   # (tools/cars/build_car.py --kind kovira_sereno)
		"com": Vector3(0.000, 0.416, 0.050), "radius": 0.31, "rest": 0.16, "travel": 0.17, "stiff": 38.0, "torque": 0.62,
		"top": 46.0, "seat": Vector3(-0.371, 1.297, -0.240), "own_cabin": true, "glass": "Glass",
		"head": ["Headlight", "DRL"], "tail": ["Taillight"], "lamp": Vector3(0.622, 0.693, 1.952),
		"boxes": [[Vector3(1.725, 0.653, 3.985), Vector3(0.000, 0.554, 0.000)], [Vector3(1.304, 0.515, 2.203), Vector3(0.000, 1.149, -0.300)]],
		"ind": [Vector3(0.752, 0.693, 1.932), Vector3(0.752, 0.911, -1.982), Vector3(0.501, 0.446, -2.003)]},
	"zyren_meridian": {"name": "Zyren Meridian", "glb": "res://assets/vehicles/car_zyren_meridian.glb", "mass": 1350.0,   # (tools/cars/build_car.py --kind zyren_meridian)
		"com": Vector3(0.000, 0.408, 0.050), "radius": 0.32, "rest": 0.16, "travel": 0.17, "stiff": 38.0, "torque": 0.85,
		"top": 52.0, "seat": Vector3(-0.384, 1.271, -0.276), "own_cabin": true, "glass": "Glass",
		"head": ["Headlight", "DRL"], "tail": ["Taillight"], "lamp": Vector3(0.643, 0.679, 2.245),
		"boxes": [[Vector3(1.784, 0.640, 4.583), Vector3(0.000, 0.543, 0.000)], [Vector3(1.349, 0.505, 2.533), Vector3(0.000, 1.126, -0.345)]],
		"ind": [Vector3(0.778, 0.679, 2.222), Vector3(0.778, 0.893, -2.280), Vector3(0.519, 0.437, -2.303)]},
	"zyren_solenne": {"name": "Zyren Solenne", "glb": "res://assets/vehicles/car_zyren_solenne.glb", "mass": 1600.0,   # (tools/cars/build_car.py --kind zyren_solenne)
		"com": Vector3(0.000, 0.402, 0.050), "radius": 0.33, "rest": 0.16, "travel": 0.17, "stiff": 38.0, "torque": 1.00,
		"top": 58.0, "seat": Vector3(-0.395, 1.254, -0.294), "own_cabin": true, "glass": "Glass",
		"head": ["Headlight", "DRL"], "tail": ["Taillight"], "lamp": Vector3(0.661, 0.670, 2.392),
		"boxes": [[Vector3(1.834, 0.632, 4.882), Vector3(0.000, 0.536, 0.000)], [Vector3(1.386, 0.498, 2.698), Vector3(0.000, 1.110, -0.368)]],
		"ind": [Vector3(0.800, 0.670, 2.367), Vector3(0.800, 0.881, -2.429), Vector3(0.533, 0.431, -2.453)]},
	"kovira_heritage": {"name": "Kovira Heritage", "glb": "res://assets/vehicles/car_kovira_heritage.glb", "mass": 1050.0,   # (tools/cars/build_car.py --kind kovira_heritage)
		"com": Vector3(0.000, 0.438, 0.050), "radius": 0.30, "rest": 0.16, "travel": 0.17, "stiff": 38.0, "torque": 0.50,
		"top": 36.0, "seat": Vector3(-0.358, 1.366, -0.249), "own_cabin": true, "glass": "Glass",
		"head": ["Headlight", "DRL"], "tail": ["Taillight"], "lamp": Vector3(0.600, 0.730, 2.026),
		"boxes": [[Vector3(1.665, 0.688, 4.134), Vector3(0.000, 0.584, 0.000)], [Vector3(1.259, 0.542, 2.285), Vector3(0.000, 1.210, -0.312)]],
		"ind": [Vector3(0.726, 0.730, 2.005), Vector3(0.726, 0.959, -2.057), Vector3(0.484, 0.469, -2.078)]},
	"zyren_vanta": {"name": "Zyren Vanta GT", "glb": "res://assets/vehicles/car_zyren_vanta.glb", "mass": 1280.0,   # (tools/cars/build_car.py --kind zyren_vanta)
		"com": Vector3(0.000, 0.383, 0.050), "radius": 0.32, "rest": 0.16, "travel": 0.17, "stiff": 38.0, "torque": 1.10,
		"top": 62.0, "seat": Vector3(-0.388, 1.193, -0.264), "own_cabin": true, "glass": "Glass",
		"head": ["Headlight", "DRL"], "tail": ["Taillight"], "lamp": Vector3(0.650, 0.638, 2.148),
		"boxes": [[Vector3(1.804, 0.601, 4.383), Vector3(0.000, 0.510, 0.000)], [Vector3(1.364, 0.474, 2.423), Vector3(0.000, 1.057, -0.330)]],
		"ind": [Vector3(0.787, 0.638, 2.126), Vector3(0.787, 0.838, -2.181), Vector3(0.524, 0.410, -2.203)]},
	"taxi": {"name": "Taxi", "glb": "res://assets/vehicles/fleet_sedan.glb", "mass": 1150.0,
		"com": Vector3(0, 0.45, 0), "radius": 0.30, "rest": 0.16, "travel": 0.16, "stiff": 40.0, "torque": 0.6,
		"top": 42.0, "seat": Vector3(-0.36, 1.26, 0.0), "cabin": Vector3(0, -0.22, 0.1), "cab_scale": 0.78, "glass": "Glass",
		"head": ["Headlight"], "tail": ["TailBar"], "lamp": Vector3(0.6, 0.64, 2.24),
		"boxes": [[Vector3(1.74, 0.72, 4.35), Vector3(0, 0.6, 0)], [Vector3(1.4, 0.55, 2.4), Vector3(0, 1.15, -0.2)]],
		"ind": [Vector3(0.7, 0.5, 2.18), Vector3(0.62, 0.78, -2.2), Vector3(0.4, 0.45, -2.21)]},
	"auto": {"name": "Auto-rickshaw", "glb": "res://assets/vehicles/car_auto.glb", "mass": 450.0,
		"com": Vector3(0, 0.55, -0.2), "radius": 0.215, "rest": 0.14, "travel": 0.12, "stiff": 30.0, "torque": 0.2,
		"top": 15.0, "seat": Vector3(0, 1.5, 0.36), "own_cabin": true, "glass": "Glass",
		"steer_ratio": 1.0, "dial_kmh": 60.0,
		"head": ["Headlight"], "tail": ["Taillight"], "lamp": Vector3(0.0, 0.8, 1.38),
		"boxes": [[Vector3(1.3, 0.75, 2.64), Vector3(0, 0.72, 0)], [Vector3(1.3, 0.62, 2.3), Vector3(0, 1.4, -0.15)]],
		"ind": [Vector3(0.3, 0.9, 1.3), Vector3(0.47, 0.59, -1.34), Vector3(0.3, 0.44, -1.34)]},
	"bus": {"name": "Bus", "glb": "res://assets/vehicles/fleet_bus.glb", "mass": 11000.0,
		"com": Vector3(0, 1.1, 0), "radius": 0.5, "rest": 0.25, "travel": 0.2, "stiff": 30.0, "torque": 4.5,
		"top": 22.0, "seat": Vector3(-0.75, 2.25, 2.92), "cabin": Vector3(-0.33, 0.75, 3.0), "glass": "Glass",
		"head": ["Headlight"], "tail": ["TailBar"], "lamp": Vector3(0.95, 0.95, 5.35),
		"boxes": [[Vector3(2.5, 2.7, 10.5), Vector3(0, 1.75, 0)]],
		"ind": [Vector3(1.15, 0.95, 5.3), Vector3(1.1, 1.5, -5.3), Vector3(0.6, 0.7, -5.31)]},
	"lorry": {"name": "Lorry", "glb": "res://assets/vehicles/fleet_lorry.glb", "mass": 12000.0,
		"com": Vector3(0, 1.0, 0.5), "radius": 0.52, "rest": 0.25, "travel": 0.2, "stiff": 30.0, "torque": 5.0,
		"top": 20.0, "seat": Vector3(-0.6, 2.35, 3.52), "cabin": Vector3(-0.2, 0.9, 3.0), "glass": "Glass",
		"head": ["Headlight"], "tail": ["TailBar"], "lamp": Vector3(0.85, 1.25, 4.65),
		"boxes": [[Vector3(2.5, 1.0, 9.2), Vector3(0, 1.0, 0)], [Vector3(2.5, 2.2, 2.0), Vector3(0, 2.0, 3.6)],
			[Vector3(2.5, 1.8, 6.9), Vector3(0, 1.9, -1.0)]],
		"ind": [Vector3(1.15, 1.25, 4.6), Vector3(1.1, 0.95, -4.52), Vector3(0.6, 0.8, -4.52)]},
	"suv": {"name": "Compact SUV", "glb": "res://assets/vehicles/car_suv.glb", "mass": 1450.0,
		"com": Vector3(0, 0.6, 0.0), "radius": 0.345, "rest": 0.19, "travel": 0.22, "stiff": 34.0, "torque": 0.85,
		"top": 46.0, "seat": Vector3(-0.37, 1.47, -0.22), "own_cabin": true, "glass": "Glass",
		"head": ["Headlight", "DRL"], "tail": ["Taillight"], "lamp": Vector3(0.65, 0.86, 2.1),
		"boxes": [[Vector3(1.8, 0.8, 4.28), Vector3(0, 0.68, 0)], [Vector3(1.45, 0.6, 2.9), Vector3(0, 1.38, -0.4)]],
		"ind": [Vector3(0.78, 0.86, 2.08), Vector3(0.82, 1.1, -2.12), Vector3(0.5, 0.55, -2.13)]},
	"van": {"name": "Van", "kenney": "van", "len": 4.6, "w": 1.85, "h": 2.0, "mass": 1800.0, "radius": 0.34, "torque": 0.7, "top": 36.0},
	"delivery": {"name": "Delivery truck", "kenney": "delivery", "len": 5.2, "w": 1.95, "h": 2.3, "mass": 2400.0, "radius": 0.36, "torque": 0.8, "top": 32.0},
	"tractor": {"name": "Tractor", "kenney": "tractor", "len": 3.9, "w": 1.9, "h": 2.4, "mass": 2500.0, "radius": 0.5, "torque": 1.0, "top": 9.0},
	## A commuter motorcycle and a step-through scooter (tools/cars/build_bikes.py, the rider scenes' detailed models):
	## you ride them as on Karthik's scooter. "bar_mid" / "bar_axle" give the steering axis (the model's frame: x ahead, y
	## up, z to his right), "grip" each grip from the bar's middle (±z), "peg" where each foot rests (±z).
	## Our own 125 cc commuter (tools/cars/build_moto.py): its own indicators blink ("own_ind"), its speedometer's
	## needle reads to 120 km/h.
	"bike": {"name": "Motorbike", "glb": "res://assets/vehicles/moto_commuter.glb", "mass": 235.0,
		"com": Vector3(0, 0.55, -0.05), "radius": 0.3, "rest": 0.12, "travel": 0.1, "sag": 0.0, "stiff": 42.0, "torque": 0.16,
		"top": 26.0, "seat": Vector3(0, 1.62, -0.17), "glass": "NoGlass", "head": ["Headlamp"], "tail": ["TailLamp"],
		"lamp": Vector3(0.0, 0.88, 0.5), "boxes": [[Vector3(0.6, 0.8, 2.0), Vector3(0, 0.66, -0.1)]],
		"ind": [Vector3(0.185, 0.91, 0.43), Vector3(0.175, 0.73, -0.81), Vector3(0.1, 0.6, -0.85)], "rider": true,
		"two_wheeler": true, "rider_model": "story_karthik", "helmet": "res://assets/vehicles/helmet.glb", "own_ind": true,
		"hip": Vector3(0, 0.93, -0.17), "bar_mid": Vector3(0.271, 1.04, 0.0), "bar_axle": Vector3(0.634, 0.295, 0.0),
		"grip": Vector3(-0.095, -0.005, 0.345), "peg": Vector3(-0.03, 0.39, 0.2), "dial_kmh": 120.0,
		"rider_eye": Vector3(0, 1.52, 0.0), "eye_pitch": 27.0, "bonnet": Vector3(0, 1.2, 0.08)},
	## Karthik's own scooter (tools/story_scooter.py) with him riding it in his helmet (the story's night delivery)
	"karthik_scooter": {"name": "Karthik's scooter", "glb": "res://assets/vehicles/karthik_scooter.glb", "mass": 190.0,
		"com": Vector3(0, 0.5, -0.1), "radius": 0.24, "rest": 0.12, "travel": 0.1, "sag": 0.0, "stiff": 40.0, "torque": 0.11,
		"top": 21.0, "seat": Vector3(0, 1.62, -0.2), "glass": "NoGlass", "head": ["Headlamp"], "tail": ["TailLamp"],
		"lamp": Vector3(0.0, 1.02, 0.5), "boxes": [[Vector3(0.6, 0.8, 1.85), Vector3(0, 0.62, -0.15)]],
		"ind": [Vector3(0.2, 0.9, 0.49), Vector3(0.135, 0.6, -0.9), Vector3(0.1, 0.5, -0.92)], "rider": true,
		"two_wheeler": true, "rider_model": "story_karthik", "helmet": "res://assets/vehicles/helmet.glb",
		"hip": Vector3(0, 0.945, -0.17)},
	## Our own 110 cc step-through (tools/cars/build_scooter.py): its own handling (a lower seat and centre of mass, a
	## wider lock, small tyres that hold less), feet on the floorboard, the apron's lamps fixed, the bar cowl turning.
	"scooter": {"name": "Scooter", "glb": "res://assets/vehicles/scooter_commuter.glb", "mass": 185.0,
		"com": Vector3(0, 0.45, -0.12), "radius": 0.226, "rest": 0.11, "travel": 0.09, "sag": 0.0, "stiff": 38.0, "torque": 0.11,
		"top": 23.0, "seat": Vector3(0, 1.55, -0.1), "glass": "NoGlass", "head": ["HeadlampApron"], "tail": ["TailLamp"],
		"lamp": Vector3(0.0, 0.84, 0.5), "boxes": [[Vector3(0.6, 0.75, 1.85), Vector3(0, 0.6, -0.15)]],
		"ind": [Vector3(0.2, 0.79, 0.47), Vector3(0.12, 0.66, -0.93), Vector3(0.1, 0.5, -0.94)], "rider": true,
		"two_wheeler": true, "rider_model": "story_karthik", "helmet": "res://assets/vehicles/helmet.glb", "own_ind": true,
		"hip": Vector3(0, 0.88, -0.2), "bar_mid": Vector3(0.195, 1.03, 0.0), "bar_axle": Vector3(0.6, 0.235, 0.0),
		"grip": Vector3(-0.078, -0.01, 0.325), "peg": Vector3(0.19, 0.38, 0.11), "dial_kmh": 100.0,
		"rider_eye": Vector3(0, 1.55, -0.08), "eye_pitch": 31.0, "bonnet": Vector3(0, 1.15, 0.04), "steer_max": 40.0, "grip_g": 0.85},
}
## Every vehicle (the ones above).
static var SPECS: Dictionary = BASE_SPECS


const START_VEHICLE := "luxury_suv"

var vehicle := ""                  # SPECS key of what you're driving now
var top_speed := TOP_SPEED
var torque_mul := 1.0
var wheel_r := WHEEL_R
var _steer_base := Basis(Vector3.RIGHT, deg_to_rad(-65.0))
var _cab_parts: Array = []         # procedural dash/wheel/labels/mirror
var _rider: Node3D                 # you, astride a two-wheeler
const RiderIK := preload("res://scripts/drive/rider_ik.gd")
## A two-wheeler's handlebar that turns (the bar, grips, levers, mirrors, switches, its cowl, the fork: jeep.gd
## _make_bars), the rider's hands and feet on it (rider_ik.gd), and his left foot down when he stops.
const BAR_PARTS := ["Bar", "BarEnd", "Grip", "Lever", "Mirror", "MirrorStem", "MirrorGlass", "Switches", "Cowl", "Speedo",
	"Stanchion", "ForkSlider", "FrontGuard", "Handlebar", "Headlamp", "Bezel", "Visor", "Cluster", "Dial", "TopClamp", "Cable"]
## Parts of these names turn with the bar only at the front (a motorcycle's indicators: the rear ones stay put).
const BAR_FRONT_PARTS := ["Indicator", "IndicatorStalk", "Indicator_L_F", "Indicator_R_F", "NeedleSpeed"]
var _bars: Node3D
var _bar_axis := Vector3.UP
var _grips: Array = []             # [left, right] markers on the bar
var _pegs: Array = []              # [left, right] where his feet rest (the floorboard)
var _rik                           # rider_ik.gd on his skeleton
var _foot_down := 0.0
var _rider_seat := Vector3.ZERO     # where his model sits on the seat (in the vehicle's frame)
var mounting := false              # getting on or off: the rider's pose is the sequence's, not the ride's
var _paint := Color(0, 0, 0, 0)    # body colour of the car you took (alpha 0: the model's own)
var kit: CockpitKit                # analog cluster, live door mirrors, wipers
var night := 0.0                   # set by the game: dial backlighting
var fuel_frac := 1.0
var wiping := false
var screens: Array = []            # SubViewports of the dash screens (drawn only in the cockpit view)
var map_tex: Texture2D               # set by the city: its minimap's picture, for the dash's screen
var map_ui                         # set by the game: the nav screen draws from it
var clock_text := ""
var _nav: Control


func _init() -> void:
	angular_damp = 1.2                # settles yaw and roll: no twitching
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	_build_audio()
	var want := START_VEHICLE
	if "--xuv" in OS.get_cmdline_user_args():
		want = "xuv"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--vehicle="):
			want = a.get_slice("=", 1)
	if not _available(want):
		want = "coupe" if _available("coupe") else "xuv"
	configure(want)


static func _available(kind: String) -> bool:
	if not SPECS.has(kind):
		return false
	var sp: Dictionary = SPECS[kind]
	return not sp.has("glb") or ResourceLoader.exists(sp["glb"])


## Rebuild this car as another vehicle (GTA-style: you just got into it).
func configure(kind: String, paint := Color(0, 0, 0, 0)) -> void:
	_own_layer.call_deferred()                  # (once it's built: its lamps leave its own body out)
	water_stalled = false                       # (another vehicle: whatever water the last one met isn't its)
	water_depth = 0.0
	_paint = paint
	for c in get_children():
		if c == _engine or c == _horn:
			continue
		remove_child(c)
		c.queue_free()
	_wheels.clear()
	_ind_mats.clear()
	_ind_boxes.clear()
	_headlights.clear()
	_coupe_wheels.clear()
	_cab_parts.clear()
	eye_top = INF
	_steer_axis = Vector3.UP
	_needles.clear()
	screens.clear()
	_cluster_ui = null
	_nav = null
	_glass = null
	_rider = null
	_rik = null
	_steer_base = Basis(Vector3.RIGHT, deg_to_rad(-65.0))
	vehicle = kind
	var sp: Dictionary = SPECS[kind]
	is_coupe = kind == "coupe"
	mass = sp["mass"]
	center_of_mass = sp.get("com", Vector3(0, float(sp.get("h", 1.5)) * 0.32, 0.05))
	top_speed = sp["top"]
	torque_mul = sp["torque"]
	wheel_r = sp["radius"]
	two_wheeler = bool(sp.get("two_wheeler", false)) or (bool(sp.get("rider", false)) and kind != "auto")
	contact_monitor = true                      # (crashes: _integrate_forces reads the contacts)
	max_contacts_reported = 8
	repair()
	_set_drive(kind)
	seat = sp.get("seat", Vector3.ZERO)
	gear = 1
	if sp.has("glb"):
		_build_glb(sp)
		_build_glb_wheels(sp)
	elif sp.get("procedural", false):
		_build_body()
		_build_wheels()
	else:
		_build_generic(sp)
	_track_cab(func(): _build_cockpit())
	if not sp.get("interior", false) and _steering_wheel:
		for ch in _steering_wheel.get_children():
			(ch as Node3D).visible = false
		var mw := MeshInstance3D.new()
		mw.mesh = modern_wheel(0.18)
		mw.material_override = MB.vertex_color_material(0.55)
		mw.rotation.y = PI                      # third spoke down
		_steering_wheel.add_child(mw)
	if sp.get("rider", false):
		for c in _cab_parts:
			c.visible = false
		# a person on it: seated, feet on the pegs, hands on the bars
		if sp.has("rider_model"):
			_rider = _story_rider(sp)
		else:
			_rider = RiderPose.make(randi() % 7, 0.6 if kind == "bike" else 0.5)
			_rider.position = RiderPose.seat_offset(kind)
		_rider.name = "Rider"
		add_child(_rider)
		seat = sp.get("rider_eye", Vector3(0, 1.62, -0.2))   # (the camera from his eyes)
	elif sp.get("own_cabin", false):
		_fit_own_cabin(sp)
	elif sp.get("interior", false):
		_fit_model_interior(sp)
	elif ResourceLoader.exists(CABINS % _cabin_name(kind)):
		_fit_cabin(kind)
	elif sp.get("nocab", false):
		for c in _cab_parts:
			c.visible = false
	else:
		var shift: Vector3 = sp.get("cabin", _generic_cabin(sp))
		var cs: float = sp.get("cab_scale", 1.0)          # narrower cars: a narrower dash
		for c in _cab_parts:
			var n3 := c as Node3D
			n3.position = Vector3(n3.position.x * cs, n3.position.y, n3.position.z) + shift
			n3.scale.x *= cs
		if not sp.has("seat"):
			seat = DRIVER_SEAT + shift
	if not sp.get("rider", false) and not sp.get("nocab", false) and not sp.get("own_cabin", false):
		_build_kit(sp)
	else:
		kit = null
	if _rider and _driver:
		_driver.visible = false
	_bag = null
	if delivery_bag:
		set_delivery_bag(true)
	_camera_rig(sp)
	_build_lights()
	set_lights(lights_on)
	preload("res://scripts/drive/drive_fx.gd").attach(self)   # (smoke, dust, spray, exhaust, lamp glow, rain on it)
	_apply_grip()
	cockpit = false                                          # (its new parts are set for outside: city_test.gd _seat_view)
	if sp.has("glb") and not two_wheeler and not "--nomerge" in OS.get_cmdline_user_args():
		_merge_model()


## The model's parts that never move, merged into one mesh a material (2026-12-04): the Luxury SUV came as 270 mesh
## nodes, 615 draw calls of the city's ~3,500 a frame (the graphics audit's --gfxsplit). What the car moves or finds
## by name stays as it was (wheels, the steering, needles, indicators, the cluster and screens, mirrors, the glass,
## the driver's marks), and so do hidden and skinned parts. The lamps keep their materials, so they still switch.
## --nomerge: as before, to compare.
const MERGE_MAX_TRIS := 1500                             # (parts bigger than this stay whole: their own LODs)
const KEEP_PARTS := ["Wheel_", "Steering", "INT_SteeringRim", "Needle", "Indicator_", "Grip", "Bars", "Eye", "Driver",
	"Foot", "INT_Cluster", "INT_CenterScreen", "Mirror", "Cluster"]


func _merge_model() -> void:
	var model := get_node_or_null("Model") as Node3D
	if model == null:
		return
	var inside := model.find_child("Interior", true, false)   # (the cabin's parts apart: damage never marks them)
	var by_mat := {}                                       # material → SurfaceTool
	var merged: Array = []
	var kept_under := {}                                   # node → true: something kept hangs under it
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var keep := m == _glass or m.mesh == null or m.skin != null or not m.visible
		var xf := Transform3D()
		var cur: Node = m
		while cur != null and cur != model:
			var nm := String(cur.name)
			for k in KEEP_PARTS:
				if nm.begins_with(k):
					keep = true
			if cur is Node3D:
				if not (cur as Node3D).visible:
					keep = true
				xf = (cur as Node3D).transform * xf
			cur = cur.get_parent()
		if not keep:
			var tris := 0
			for si in m.mesh.get_surface_count():
				if m.mesh.surface_get_primitive_type(si) != Mesh.PRIMITIVE_TRIANGLES:
					keep = true
				var ix: int = m.mesh.surface_get_array_index_len(si)
				tris += (ix if ix > 0 else m.mesh.surface_get_array_len(si)) / 3
			if tris > MERGE_MAX_TRIS:                      # (a big part keeps its own distance LODs, Godot's: merged,
				keep = true                                #  it would be drawn at full detail at any distance)
		if keep:
			var up: Node = m.get_parent()
			while up != null and up != model:
				kept_under[up] = true
				up = up.get_parent()
			continue
		for si in m.mesh.get_surface_count():
			var mat: Material = m.material_override
			if mat == null:
				mat = m.get_surface_override_material(si)
			if mat == null:
				mat = m.mesh.surface_get_material(si)
			var mk = [[m.cast_shadow, inside != null and inside.is_ancestor_of(m)], _mat_key(mat)]        # (copies alike in every setting: one surface; and a part
			if not by_mat.has(mk):                         #  that casts no shadow, the cabin's, stays so: merged in
				var st := SurfaceTool.new()                 #  with the rest it put the whole interior into the shadow
				st.begin(Mesh.PRIMITIVE_TRIANGLES)          #  maps, +0.5-0.7 M triangles a frame)
				by_mat[mk] = [st, mat]
			(by_mat[mk][0] as SurfaceTool).append_from(m.mesh, si, xf)
		merged.append(m)
	if merged.size() < 8:
		return
	var meshes := {}                                       # [shadow setting, in the cabin] → its merged mesh
	for mk in by_mat:
		var am: ArrayMesh = meshes.get(mk[0], ArrayMesh.new())
		am = (by_mat[mk][0] as SurfaceTool).commit(am)
		am.surface_set_material(am.get_surface_count() - 1, by_mat[mk][1])
		meshes[mk[0]] = am
	var surfaces := 0
	for sh in meshes:
		var one := MeshInstance3D.new()
		one.name = "MergedInside" if sh[1] else "Merged"
		one.mesh = meshes[sh]
		one.cast_shadow = sh[0]
		model.add_child(one)
		surfaces += (meshes[sh] as ArrayMesh).get_surface_count()
	for m in merged:                                       # (a part with something kept under it stays, empty)
		if kept_under.has(m):
			(m as MeshInstance3D).mesh = null
		else:
			m.get_parent().remove_child(m)
			m.queue_free()
	if "--mergelog" in OS.get_cmdline_user_args():
		print("JEEP merged %d parts into %d surfaces in %d meshes (%s)" % [merged.size(), surfaces, meshes.size(), vehicle])


## What makes two materials look the same: a StandardMaterial3D by its settings and textures (the import and the paint
## pass give each part its own copy); our lamp and glass materials, and any other kind, by the object itself.
const MAT_PROPS := ["albedo_color", "albedo_texture", "metallic", "metallic_texture", "roughness", "roughness_texture",
	"normal_enabled", "normal_texture", "transparency", "cull_mode", "emission_enabled", "emission", "emission_energy_multiplier",
	"emission_texture", "shading_mode", "vertex_color_use_as_albedo", "uv1_scale", "uv1_offset", "clearcoat_enabled",
	"ao_enabled", "ao_texture", "specular_mode", "metallic_specular", "texture_filter", "depth_draw_mode", "no_depth_test",
	"alpha_scissor_threshold", "billboard_mode"]


func _mat_key(mat: Material):
	if mat == null or not mat is StandardMaterial3D or mat == _lamp_mat or mat == _tail_mat or mat == _rev_mat:
		return mat
	var parts := PackedStringArray()
	for pr in MAT_PROPS:
		var v = mat.get(pr)
		parts.append(str(v.get_rid().get_id()) if v is Texture2D else str(v))
	return "|".join(parts)


const CABINS := "res://assets/vehicles/interior_%s.glb"

func _cabin_name(kind: String) -> String:
	return str(SPECS.get(kind, {}).get("cab_kind", kind))


## Each vehicle's own cabin from tools/interiors.py: the stand-in dash goes, the driver's eyes come
## from the cabin's "Eye" marker and its own steering wheel (or handlebar) turns with you.
func _fit_cabin(kind: String) -> void:
	for c in _cab_parts:
		c.visible = false
	var cab := (load(CABINS % _cabin_name(kind)) as PackedScene).instantiate() as Node3D
	cab.name = "Cabin"
	cab.rotation.y = -PI * 0.5                  # Blender +X nose → +Z
	add_child(cab)
	for mi in cab.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sp: Dictionary = SPECS.get(kind, {})
	if sp.has("cab_w"):                                  # (fitted to this body: as wide as it is, the eyes at its seat)
		cab.scale = Vector3(1.0, 1.0, float(sp["w"]) * 0.9 / float(sp["cab_w"]))
		var e0 := cab.find_child("Eye", true, false) as Node3D
		if e0:
			cab.force_update_transform()
			var have := _rel(e0, self).origin
			cab.position += (sp["seat"] as Vector3) - have
		cab.visible = cockpit
	var eye := cab.find_child("Eye", true, false) as Node3D
	if eye:
		seat = _rel(eye, self).origin
	var piv := cab.find_child("SteeringPivot", true, false) as Node3D
	if piv:
		_steering_wheel = piv
		_steer_base = piv.basis
	if _driver:
		_driver.visible = false
	_screen_speed.visible = false
	_screen_info.visible = false


## Camera framing for this vehicle: a bike close behind, a bus or lorry far back and high.
var chase_back := 8.6
var chase_up := 2.9
var bonnet := Vector3(0, 1.32, 1.6)

func _camera_rig(sp: Dictionary) -> void:
	var L := 4.5
	var H := 1.6
	if sp.has("len"):
		L = float(sp["len"])
		H = float(sp.get("h", 1.6))
	elif sp.has("boxes"):
		for b in sp["boxes"]:
			L = maxf(L if L != 4.5 else 0.0, float(b[0].z))
			H = maxf(H if H != 1.6 else 0.0, float(b[1].y) + float(b[0].y) * 0.5)
	chase_back = clampf(0.9 + L * 0.95, 3.0, 13.5)       # (as the big driving games sit: a car's length and a bit behind,
	chase_up = clampf(0.55 + H * 0.85, 1.6, 5.5)         #  a little over the roof, looking along the road, not down at it)
	if not "--oldchase" in OS.get_cmdline_user_args():   # (higher, looking further on: the one ahead seen over the roof,
		var top := maxf(H, 1.85) if sp.get("rider", false) else H   #  over his helmet and the delivery box; the
		chase_back = clampf(1.3 + L * 0.95, 3.7, 14.0)   #  user 2026-12-29 "i can't see front vechile")
		chase_up = clampf(0.75 + top * 0.95, 2.45, 6.2)
	bonnet = Vector3(0, H * 0.72 + 0.1, L * 0.5 - 0.5)
	if sp.get("rider", false):
		bonnet = sp.get("bonnet", Vector3(0, 1.45, 0.3))   # (a two-wheeler's: a camera on the bars)


func _build_kit(sp: Dictionary) -> void:
	kit = CockpitKit.new()
	kit.name = "CockpitKit"
	add_child(kit)
	var half_w := 0.92
	if sp.has("w"):
		half_w = float(sp["w"]) * 0.5
	elif sp.has("boxes"):
		half_w = float(sp["boxes"][0][0].x) * 0.5
	var wp: Array = WIPERS.get(vehicle, [seat + Vector3(0, -0.33, 1.0), 0.5])
	var cluster_at = null
	if has_node("Cabin"):
		var ce := get_node("Cabin").find_child("Cluster", true, false) as Node3D
		if ce:
			cluster_at = _rel(ce, self).origin + Vector3(0, 0, -0.02)
			_screen_speed.visible = false
			_screen_info.visible = false
	if cluster_at == null and has_node("Model"):
		var cl := get_node("Model").find_child("INT_Cluster", true, false) as Node3D
		if cl:
			cluster_at = _rel(cl, self).origin + Vector3(0.0, 0.04, -0.11)
	if cluster_at == null and _steering_wheel and _steering_wheel.visible:
		cluster_at = _steering_wheel.position + Vector3(0, 0.16, 0.2)
		# the analog cluster replaces the stand-in digital screens in these cars
		_screen_speed.visible = false
		_screen_info.visible = false
	# a model with its own door mirrors gets the live glass on their backs instead of stand-ins
	var mirrors: Array = []
	if has_node("Model"):
		for n in get_node("Model").find_children("Mirror*", "MeshInstance3D", true, false):
			if String(n.name).begins_with("MirrorArm"):
				continue
			var mi := n as MeshInstance3D
			var bb := mi.get_aabb()
			var xf := _rel(mi, self)
			var c := xf * bb.get_center()
			var lo := INF
			for k in 8:
				lo = minf(lo, (xf * bb.get_endpoint(k)).z)
			mirrors.append([Vector3(c.x, c.y, lo - 0.004), signf(c.x)])
	kit.build(self, seat, half_w, wp[0], wp[1], cluster_at, not sp.get("interior", false), mirrors)


## Runs a builder and remembers the 3D nodes it added (the procedural cabin parts).
func _track_cab(build: Callable) -> void:
	var before := get_child_count()
	build.call()
	for i in range(before, get_child_count()):
		if get_child(i) is Node3D:
			_cab_parts.append(get_child(i))


func _generic_cabin(sp: Dictionary) -> Vector3:
	if not sp.has("len"):
		return Vector3.ZERO
	return Vector3(0, (float(sp["h"]) - 1.75) * 0.85, float(sp["len"]) * 0.5 - 2.33)


# ----------------------------------------------------------------------------- the user's Blender cars
func _build_glb(sp: Dictionary) -> void:
	_add_boxes(sp["boxes"])
	var model := (load(sp["glb"]) as PackedScene).instantiate() as Node3D
	model.name = "Model"
	model.rotation.y = -PI * 0.5                  # Blender +X (the nose) → the car's +Z
	add_child(model)
	_lamp_mat = _emitter(Color(0.9, 0.9, 0.95), Color(1.0, 0.97, 0.9), 0.6)
	_tail_mat = _emitter(Color(0.5, 0.0, 0.0), Color(1.0, 0.03, 0.01), 0.3)
	_rev_mat = _emitter(Color(0.8, 0.8, 0.8), Color(1, 1, 0.95), 0.0)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.015, 0.02, 0.025, 0.86 if not cockpit else GLASS_IN)   # dark privacy tint, mirror-like
	_glass_tint = glass                                          # (clear from the driver's seat: set_cockpit)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.metallic = 0.55
	glass.roughness = 0.04
	glass.metallic_specular = 0.9
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED                # (some panes' faces point in: seen from both sides)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var top: Node = m
		while top.get_parent() != model:
			top = top.get_parent()
		var nm := String(top.name)
		if nm.begins_with(sp["glass"]):
			m.material_override = glass
			_glass = m
		elif _starts(nm, sp["head"]):
			m.material_override = _lamp_mat
		elif _starts(nm, sp["tail"]):
			m.material_override = _tail_mat
	# glTF from Blender is double-sided; from the driver's seat that walls you in. One-sided surfaces
	# let you see out (shells face outward), like any car interior made of panels.
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var gi := mi as MeshInstance3D
		if _under_wheel(gi, model):
			continue                                     # (a wheel stays two-sided: some packs' wheels come mirrored)
		for si in gi.mesh.get_surface_count():
			var bm := gi.get_surface_override_material(si) as BaseMaterial3D
			if bm == null:
				bm = gi.mesh.surface_get_material(si) as BaseMaterial3D
			if bm and bm.cull_mode != BaseMaterial3D.CULL_BACK and not String(sp["glb"]).contains("luxury_suv"):
				var one := bm.duplicate() as BaseMaterial3D
				one.cull_mode = BaseMaterial3D.CULL_BACK
				gi.set_surface_override_material(si, one)
	if _paint.a > 0.0:
		for mi in model.find_children("*", "MeshInstance3D", true, false):
			var inst := mi as MeshInstance3D
			for si in inst.mesh.get_surface_count():
				var mat := inst.mesh.surface_get_material(si) as BaseMaterial3D
				if mat and mat.resource_name == "Paint":
					var v := mat.duplicate() as BaseMaterial3D
					v.albedo_color = _paint
					v.cull_mode = BaseMaterial3D.CULL_BACK
					inst.set_surface_override_material(si, v)
	var wheel_nodes: Array = []
	for n in model.find_children("Wheel_*", "Node3D", true, false):
		wheel_nodes.append(n)
	for w in wheel_nodes:
		var wn := String(w.name)
		var xf: Transform3D = model.transform * _rel(w, model)   # (its place in the model, however deep it hangs)
		w.owner = null
		for d in w.find_children("*", "", true, false):
			d.owner = null
		w.get_parent().remove_child(w)
		w.transform = Transform3D(xf.basis, Vector3.ZERO)
		_coupe_wheels.append([w, xf, wn.substr(6, 1) == "F"])
	_corner_lamps(sp["ind"][0], sp["ind"][1], sp["ind"][2])
	if sp.get("own_ind", false):
		_own_indicators(model)
	_add_driver(sp["seat"])
	if sp.get("two_wheeler", false):
		_make_bars(model)


## The handlebar turns with the steering, about the steering head (from the front axle up through the bar's middle,
## raked back ~17°: the model's own geometry, karthik_scooter.glb), carrying the grips, levers, switches, mirrors,
## its cowl and the fork; markers on the grips for his hands, on the floorboard for his feet.
func _make_bars(model: Node3D) -> void:
	var grip := model.find_child("Grip", true, false) as Node3D
	if grip == null:
		return
	var root := grip.get_parent() as Node3D
	var sp: Dictionary = SPECS[vehicle]
	var bar_mid: Vector3 = sp.get("bar_mid", Vector3(0.35, 1.05, 0.0))   # (in the model's frame: x ahead, y up, z to his right)
	var axle: Vector3 = sp.get("bar_axle", Vector3(0.6, 0.24, 0.0))
	_bar_axis = (bar_mid - axle).normalized()
	_bars = Node3D.new()
	_bars.name = "Bars"
	root.add_child(_bars)
	_bars.position = bar_mid
	for c in root.get_children():
		var nm := String(c.name).get_slice(".", 0)
		if c != _bars and (nm in BAR_PARTS or (nm in BAR_FRONT_PARTS and _front_of(c as Node3D, bar_mid.x - 0.3))):
			(c as Node3D).reparent(_bars, true)
	var nd := _bars.find_child("NeedleSpeed", true, false) as Node3D
	if nd:
		_needles["NeedleSpeed"] = [nd, nd.basis]
	_grips = []
	var gp: Vector3 = sp.get("grip", Vector3(-0.01, 0.0, 0.345))
	for z in [-gp.z, gp.z]:                               # (left, right: his right is the model's +z)
		var g := Node3D.new()
		_bars.add_child(g)
		g.position = Vector3(gp.x, gp.y, z)
		_grips.append(g)
	_pegs = []
	var pg: Vector3 = sp.get("peg", Vector3(0.12, 0.41, 0.11))   # (ankles 8 cm over the floorboard's top, 0.33)
	for z in [-pg.z, pg.z]:
		var f := Node3D.new()
		root.add_child(f)
		f.position = Vector3(pg.x, pg.y, z)
		_pegs.append(f)


## Whether a part's middle (its mesh's box, in its parent's frame) is ahead of x.
func _front_of(n: Node3D, x: float) -> bool:
	var mi := n as MeshInstance3D
	if mi == null or mi.mesh == null:
		return n.position.x > x
	return (n.transform * mi.mesh.get_aabb().get_center()).x > x


## His hands to the grips, his feet to the floorboard (rider_ik.gd), once he's settled on the seat.
func _rider_hands(rider: Node3D) -> void:
	if _grips.is_empty() or not is_instance_valid(rider):
		return
	var sks := rider.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return
	_rik = RiderIK.new()
	_rik.name = "RiderIK"
	_rik.grip_l = _grips[0]
	_rik.grip_r = _grips[1]
	_rik.foot_l = _pegs[0]
	_rik.foot_r = _pegs[1]
	(sks[0] as Skeleton3D).add_child(_rik)
	if "--ridetest" in OS.get_cmdline_user_args():
		_ride_test.call_deferred()


## Where he stands beside a two-wheeler to get on or off (its left, by the seat), on the ground, in the world.
func beside_point() -> Vector3:
	var p := to_global(_rider_seat + Vector3(0.62, 0.0, 0.05))
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.5, p + Vector3.DOWN * 2.5)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return (hit["position"] as Vector3) if not hit.is_empty() else Vector3(p.x, global_position.y - 0.3, p.z)


func _rider_ap() -> AnimationPlayer:
	var aps := _rider.find_children("*", "AnimationPlayer", true, false)
	return aps[0] as AnimationPlayer if not aps.is_empty() else null


## Off: the right hand leaves the bar, he rises out of the seat as the right leg swings back over it, both feet on the
## ground beside it, the left hand off last; standing (his model hidden then: the walker takes his place there).
func dismount() -> void:
	await _mount_seq(false)


## On: standing beside it, the left hand to the bar, the right leg up and over the seat, he sits, the right hand to
## its grip, the feet up on the floorboard; the ride's pose his again.
func mount() -> void:
	await _mount_seq(true)


func _mount_seq(on: bool) -> void:
	if _rider == null or _rik == null:
		return
	mounting = true
	var ap := _rider_ap()
	var stand_w := beside_point()
	var stand := to_local(stand_w)                       # (his feet on the ground beside, in the vehicle's frame)
	var origin_stand := Vector3(stand.x, stand.y, _rider_seat.z)
	var seat_top := _rider_seat + RIDE_HIP + Vector3(0, 0.05, 0)
	var over_seat := Vector3(0.0, seat_top.y + 0.28, _rider_seat.z - 0.45)   # (the right foot's highest point, over the seat's back)
	var right_ground := Vector3(origin_stand.x - 0.22, stand.y + 0.08, origin_stand.z + 0.05)
	var left_ground := Vector3(origin_stand.x + 0.05, stand.y + 0.08, origin_stand.z + 0.05)
	_rider.visible = true
	if ap and ap.has_animation("Idle"):
		ap.play("Idle" if on else "Ride", 0.0)
	var dur := 1.4
	var t := 0.0
	while t < dur:
		var u := t / dur
		var k := u if on else 1.0 - u                    # (0 standing beside .. 1 seated: off runs it backwards)
		var lift := smoothstep(0.2, 0.75, k)             # his body from beside to the seat
		_rider.position = origin_stand.lerp(_rider_seat, lift) + Vector3.UP * 0.12 * sin(PI * lift)
		if ap:
			var want := "Ride" if k > 0.45 else "Idle"
			if ap.current_animation != want and ap.has_animation(want):
				ap.play(want, 0.45)
		_rik.limbs["body"] = smoothstep(0.6, 1.0, k)
		_rik.limbs["arm_l"] = smoothstep(0.0, 0.2, k)    # the left hand to the bar first
		_rik.limbs["arm_r"] = smoothstep(0.65, 0.9, k)   # the right one once he's sitting
		_rik.limbs["leg_l"] = 1.0
		_rik.limbs["leg_r"] = 1.0
		var rf: Vector3                                  # the right foot: on the ground, up over the seat's back, down to its place
		if k < 0.25:
			rf = right_ground
		elif k < 0.55:
			rf = right_ground.lerp(over_seat, smoothstep(0.25, 0.55, k))
		else:
			rf = over_seat.lerp(to_local((_pegs[1] as Node3D).global_position), smoothstep(0.55, 0.9, k))
		_rik.over["leg_r"] = [to_global(rf), 1.0 - smoothstep(0.88, 1.0, k)]
		_rik.over["leg_l"] = [to_global(left_ground), 1.0 - smoothstep(0.8, 1.0, k)]   # (the left foot on the ground till he's up)
		await get_tree().process_frame
		t += get_process_delta_time()
	_rik.over.clear()
	for l in _rik.limbs:
		_rik.limbs[l] = 1.0
	if on:
		_rider.position = _rider_seat
		if ap and ap.has_animation("Ride"):
			ap.play("Ride", 0.2)
	else:
		_rider.visible = false
		_rider.position = _rider_seat
		if ap and ap.has_animation("Ride"):
			ap.play("Ride", 0.0)
	mounting = false


## (testing) --ridetest: standing (his foot down), pulling away, a left turn at speed, a right one, braking to a
## stop; a picture from beside him at each (user://ride_<n>.jpg), the hands and feet printed.
func _ride_test() -> void:
	await get_tree().create_timer(3.0).timeout
	autopilot = true
	var cam := Camera3D.new()
	cam.fov = 45.0
	get_tree().root.add_child(cam)
	var stages := [["stand", 0.0, 0.0, 0.0, 2.5], ["away", 0.6, 0.0, 0.0, 2.0], ["left", 0.4, 0.0, 0.18, 1.0],
		["right", 0.4, 0.0, -0.18, 1.2], ["brake", 0.0, 0.8, 0.0, 2.0], ["stopped", 0.0, 0.0, 0.0, 1.5]]
	for i in stages.size():
		var st: Array = stages[i]
		in_throttle = float(st[1])
		in_brake = float(st[2])
		in_steer = float(st[3])
		await get_tree().create_timer(float(st[4])).timeout
		var side := global_basis.x.normalized()
		cam.global_position = global_position + side * 2.4 + global_basis.z * 0.4 + Vector3.UP * 1.1
		if str(st[0]) in ["left", "right"]:              # (a turn: from behind him, where the lean shows)
			cam.global_position = global_position - global_basis.z.normalized() * 3.2 + Vector3.UP * 1.3
		cam.look_at(global_position + Vector3.UP * 0.8, Vector3.UP)
		cam.make_current()
		for f in 3:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("user://ride_%d_%s.jpg" % [i, st[0]]), 0.85)
		print("RIDE %s: %.1f m/s, lean %.1f deg, steering %.2f, foot down %.2f" % [st[0], speed, rad_to_deg(_rik.lean), steering, _foot_down])
	get_tree().quit()


## The rider each frame: the bike's lean and the way it's going for his body and head; his left foot down on the road
## when he's all but stopped (no throttle, under ~1.2 m/s), back up on the floorboard as he pulls away (~0.4 s).
func _ride_pose(delta: float) -> void:
	var fwd := global_basis.z.normalized()
	_rik.forward = Vector3(fwd.x, 0.0, fwd.z).normalized()
	_rik.up = Vector3.UP
	_rik.lean = asin(clampf(global_basis.x.y, -1.0, 1.0))
	_rik.look = clampf(steering * 1.5, -0.5, 0.5)
	var stopping := absf(speed) < 1.2 and in_throttle < 0.1
	_foot_down = move_toward(_foot_down, 1.0 if stopping else 0.0, delta * 2.5)
	_rik.foot_down = _foot_down * _foot_down * (3.0 - 2.0 * _foot_down)
	if _foot_down > 0.0:                                 # (the road beside his left foot: a ray finds it)
		var side := global_basis.x.normalized()          # (the car's +x is its left)
		var p := global_position + side * 0.36 + fwd * 0.05
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.0, p + Vector3.DOWN * 1.5)
		q.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			_rik.ground_l = (hit["position"] as Vector3) + Vector3.UP * 0.08


static func _starts(nm: String, prefixes: Array) -> bool:
	for p in prefixes:
		if nm.begins_with(p):
			return true
	return false


func _under_wheel(n: Node, root: Node) -> bool:
	var cur := n
	while cur and cur != root:
		if String(cur.name).begins_with("Wheel_"):
			return true
		cur = cur.get_parent()
	return false


func _build_glb_wheels(sp: Dictionary) -> void:
	for cw in _coupe_wheels:
		var xf: Transform3D = cw[1]
		# (the mounts moved by "ride" so that, the springs settled under the weight, the body rides at the model's own
		#  height: measured, -0.06 for the scooter, which otherwise sat 6 cm low)
		var w := _wheel(Vector3(xf.origin.x, xf.origin.y + sp["rest"] + float(sp.get("ride", 0.0)), xf.origin.z), cw[2], sp)
		w.add_child(cw[0])
		if sp.get("two_wheeler", false) and cw[2]:
			w.use_as_traction = false                  # (a scooter drives its rear wheel)
	# (a two-wheeler stands on its own two wheels: _balance keeps it up and leans it into a turn; it used to have a
	#  pair of unseen outrigger wheels, which carried its weight and braked: slow away, short stops, no lean)


## The story's own person riding (scripts/story people, the cast's "Ride" clip, tools/humans/story_cast.py): the
## hips on the seat, and the helmet (tools/story_scooter.py) put on once the pose has settled.
const HELMET_OFFSET := Vector3(0.0, 0.0385, -0.0112)      # from the head bone (tools/story_scooter.py prints it)
const RIDE_HIP := Vector3(0.0, 0.9963, -0.0049)           # the person's hip point in the Ride pose

func _story_rider(sp: Dictionary) -> Node3D:
	var path := "res://assets/people/%s.glb" % sp["rider_model"]
	var node := (load(path) as PackedScene).instantiate() as Node3D
	var aps := node.find_children("*", "AnimationPlayer", true, false)
	if not aps.is_empty():
		var ap := aps[0] as AnimationPlayer
		if ap.has_animation("Ride"):
			ap.get_animation("Ride").loop_mode = Animation.LOOP_LINEAR
			node.ready.connect(func() -> void: ap.play("Ride"))
	var hip: Vector3 = sp["hip"]
	node.position = hip - RIDE_HIP
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		for i in m3.mesh.get_surface_count():                # his hair dark (the export's hair texture is light)
			var mat := m3.get_active_material(i)
			if mat and mat.resource_name.to_lower().contains("short") and mat is BaseMaterial3D:
				var dup := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
				dup.albedo_color = Color(0.06, 0.05, 0.04)
				m3.set_surface_override_material(i, dup)
	node.ready.connect(func() -> void: get_tree().create_timer(0.15).timeout.connect(
		_settle_rider.bind(node, hip, String(sp.get("helmet", "")))))
	return node


## Once the Ride pose is on: his hips exactly on the seat (measured from his own skeleton), then the helmet on.
func _settle_rider(rider_v, hip: Vector3, helmet: String) -> void:
	if not is_instance_valid(rider_v):                 # (untyped: a rider freed in the 0.15 s wait would fail the call
		return                                         #  itself, "Cannot convert argument 1", before this check)
	var rider := rider_v as Node3D
	var sks := rider.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return
	var sk := sks[0] as Skeleton3D
	var l := sk.find_bone("thigh_l")
	var r := sk.find_bone("thigh_r")
	if l >= 0 and r >= 0:
		var mid := (sk.get_bone_global_pose(l).origin + sk.get_bone_global_pose(r).origin) * 0.5
		var at := global_transform.affine_inverse() * (sk.global_transform * mid)     # his hips, in the scooter's frame
		rider.position += hip - at
		rider.force_update_transform()
	_rider_seat = rider.position
	if helmet != "" and ResourceLoader.exists(helmet):
		_put_on_helmet(rider, helmet)
	_rider_hands(rider)


func _put_on_helmet(rider: Node3D, path: String) -> void:
	if not is_instance_valid(rider):
		return
	var sks := rider.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return
	var sk := sks[0] as Skeleton3D
	var bi := sk.find_bone("head")
	if bi < 0:
		return
	var att := BoneAttachment3D.new()                      # the helmet moves with his head
	att.bone_name = "head"
	sk.add_child(att)
	var hel := (load(path) as PackedScene).instantiate() as Node3D
	att.add_child(hel)
	for mi in hel.find_children("*", "MeshInstance3D", true, false):    # the shell's gloss paint (its Blender
		var m3 := mi as MeshInstance3D                                   # colour is a shader the export can't carry)
		for i in m3.mesh.get_surface_count():
			var mat := m3.mesh.surface_get_material(i) as BaseMaterial3D
			if mat and mat.resource_name.begins_with("Helmet Paint"):
				var paint := mat.duplicate() as BaseMaterial3D
				paint.albedo_color = Color(0.72, 0.73, 0.74)   # (black was lost against the night: he looked headless, 2026-12-26)
				paint.roughness = 0.2
				paint.clearcoat_enabled = true
				paint.clearcoat = 1.0
				m3.set_surface_override_material(i, paint)
	var bone := sk.get_bone_global_pose(bi)                 # (the attachment follows the bone from the next frame)
	var head := sk.global_transform * bone
	var want := Transform3D(rider.global_basis, head.origin + rider.global_basis * HELMET_OFFSET)
	hel.transform = bone.affine_inverse() * (sk.global_transform.affine_inverse() * want)


func _wheel(pos: Vector3, front: bool, sp: Dictionary) -> VehicleWheel3D:
	var w := VehicleWheel3D.new()
	w.position = pos
	w.use_as_traction = true
	w.use_as_steering = front
	w.wheel_radius = sp["radius"]
	w.wheel_rest_length = sp.get("rest", 0.2)
	w.suspension_travel = sp.get("travel", 0.2)
	w.suspension_stiffness = float(sp.get("stiff", 36.0)) * (1.0 + float(sp["mass"]) / 6000.0) * (3.0 if sp.get("rider", false) else 1.0)
	#  (a two-wheeler's two springs carry it all: twice as stiff, or the body sits on the road)
	w.suspension_max_force = float(sp["mass"]) * 18.0
	w.damping_compression = 3.0
	w.damping_relaxation = 3.6
	w.wheel_friction_slip = tyre_grip * _wet_grip() * _surface_grip
	w.wheel_roll_influence = 0.05 if sp.get("rider", false) else 0.12
	_wheels.append(w)
	add_child(w)
	return w


var feet_push := 2.0                   # how hard the rider pushes with his feet, pulling away (m/s²)
const BELLY := 0.36                    # a two-wheeler's body starts this high: its wheels meet what's lower


func _add_boxes(boxes: Array) -> void:
	for b in boxes:
		var shape := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = b[0]
		shape.position = b[1]
		if two_wheeler:                                     # (its belly was a flat plate 17 cm over the ground: it sat
			var top: float = b[1].y + b[0].y * 0.5          #  down on a road's edge or a kerb between the wheels and
			bx.size.y = top - BELLY                         #  held him there, the engine pulling — the user, 2026-12-24:
			shape.position.y = (top + BELLY) * 0.5          #  "can't able to ride to road from land")
		shape.shape = bx
		add_child(shape)


## Amber indicators (front corner, rear corner) and reverse lamps; positions given on the car's
## left (+X) and mirrored to the right.
func _corner_lamps(front: Vector3, rear: Vector3, rev_at: Vector3) -> void:
	var rev := MB.new()
	for sx in [-1.0, 1.0]:
		rev.box(Transform3D(Basis(), Vector3(rev_at.x * sx, rev_at.y, rev_at.z)), Vector3(0.13, 0.05, 0.03), Color.WHITE)
	var rev_mi := MeshInstance3D.new()
	rev_mi.mesh = rev.commit()
	rev_mi.material_override = _rev_mat
	add_child(rev_mi)
	for side in [1.0, -1.0]:
		var m := _emitter(Color(0.6, 0.35, 0.02), Color(1.0, 0.55, 0.05), 0.0)
		var ind := MB.new()
		ind.box(Transform3D(Basis(), Vector3(front.x * side, front.y, front.z)), Vector3(0.1, 0.04, 0.05), Color.WHITE)
		ind.box(Transform3D(Basis(), Vector3(rear.x * side, rear.y, rear.z)), Vector3(0.12, 0.04, 0.03), Color.WHITE)
		var ind_mi := MeshInstance3D.new()
		ind_mi.mesh = ind.commit()
		ind_mi.material_override = m
		add_child(ind_mi)
		_ind_mats.append(m)
		_ind_boxes.append(ind_mi)


## The model's own indicator lenses (Indicator_L_* / Indicator_R_*, tools/cars/build_moto.py) blink, not stand-ins.
func _own_indicators(model: Node3D) -> void:
	var found := 0
	for n in model.find_children("Indicator_*", "", true, false):
		var side := 0 if String(n.name).begins_with("Indicator_L") else 1
		for mi in ([n] if n is MeshInstance3D else []) + n.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_override = _ind_mats[side]
			found += 1
	if found > 0:
		for b in _ind_boxes:
			(b as Node3D).visible = false


func _add_driver(eye: Vector3) -> void:
	var drv := MB.new()
	drv.box(Transform3D(Basis(), eye + Vector3(0, -0.42, -0.08)), Vector3(0.42, 0.42, 0.26), Color(0.85, 0.85, 0.82))
	drv.box(Transform3D(Basis(), eye + Vector3(0, -0.02, -0.06)), Vector3(0.18, 0.22, 0.2), Color(0.30, 0.17, 0.10))
	drv.box(Transform3D(Basis(), eye + Vector3(0, 0.1, -0.08)), Vector3(0.2, 0.05, 0.22), Color(0.02, 0.02, 0.02))
	_driver = MeshInstance3D.new()
	_driver.mesh = drv.commit()
	_driver.material_override = MB.vertex_color_material(0.8)
	add_child(_driver)


## The luxury SUV brings its own cabin: hide the stand-in dash, turn the modelled steering wheel
## with the car's steering, and put the live speed / gear readouts on its screens.
## Our own cars' cabins (tools/cars/*.py, docs/VEHICLE_AUDIT_2026-11-17.md): the model brings its whole interior;
## its SteeringPivot turns the wheel (about its column, the pivot's own X), its Eye is the driver's eyes, and its
## dials' needles (NeedleSpeed, NeedleRPM, NeedleFuel) are turned to the real speed, revs and fuel.
var _steer_axis := Vector3.UP
var _needles := {}                   # name → [Node3D, its rest basis]

func _fit_own_cabin(_sp: Dictionary) -> void:
	var model := get_node("Model") as Node3D
	for c in _cab_parts:
		if c is Node3D:
			(c as Node3D).visible = false
	var piv := model.find_child("SteeringPivot", true, false) as Node3D
	if piv:
		_steering_wheel = piv
		_steer_base = piv.basis
		_steer_axis = Vector3.RIGHT
		if not two_wheeler and drive_kind != "auto":          # (set higher and a little nearer: from the seat it was under the view)
			piv.position += _rel(piv.get_parent(), self).basis.inverse() * Vector3(0, 0.075, -0.03)
	var eye := model.find_child("Eye", true, false) as Node3D
	if eye:
		seat = _rel(eye, self).origin
	_needles.clear()
	for nm in ["NeedleSpeed", "NeedleRPM", "NeedleFuel"]:
		var nd := model.find_child(nm, true, false) as Node3D
		if nd:
			_needles[nm] = [nd, nd.basis]
	if _driver:
		_driver.visible = false
	_seat_driver(model)
	if not two_wheeler and drive_kind != "auto":
		_live_cabin(model)


## The cabin's screens alive, seen from the driver's seat: the map on the centre one, the digital dials where the car
## has them (they were dead blue panels), and the road behind in the inside mirror.
func _live_cabin(model: Node3D) -> void:
	# the dash as dark as a real one's (in the sun its plastic had come out a pale grey that glared at him), the wheel
	# in black leather with satin spokes standing out against it
	for row in [["Dash", 0.21, 0.92], ["DashLeather", 0.17, 0.75], ["ClusterHood", 0.14, 0.9], ["DashInsert", 0.36, 0.5],
			["WheelRim", 0.115, 0.55], ["WheelHub", 0.17, 0.6], ["WheelSpoke", 0.5, 0.35], ["WheelSpoke.001", 0.5, 0.35], ["WheelSpoke.002", 0.5, 0.35]]:
		var dm := model.find_child(String(row[0]).replace(".", "_"), true, false) as MeshInstance3D
		if dm and dm.mesh:
			dm.material_override = _cabin_mat(float(row[1]), float(row[2]))
	var col := model.find_child("Column", true, false) as Node3D
	if col:
		col.visible = false                                 # (it came up through the dash's top)
	_line_cabin(model)
	var tilt := deg_to_rad(12.0)
	var info := model.find_child("Infotainment", true, false) as Node3D
	var plain := model.find_child("Screen", true, false) as Node3D
	if plain and info:
		plain.visible = false                               # (the luxury cabin's bigger one is over it)
	var centre := info if info else plain
	if centre:
		var n := Vector3(0, -sin(tilt), -cos(tilt)) if info else Vector3(0, 0, -1)
		var at := _rel(centre, self).origin + n * 0.012
		_nav = CarScreens.Nav.new()
		_nav.map_ui = map_ui
		_nav.car = self
		screens.append(CarScreens.screen(self, _nav, Vector2i(560, 312) if info else Vector2i(480, 288),
			Transform3D(Basis.looking_at(-n, Vector3.UP), at), 0.35 if info else 0.195, 0.193 if info else 0.115))
	var digital := model.find_child("DigitalCluster", true, false) as Node3D
	if digital:
		var n2 := Vector3(0, -sin(tilt), -cos(tilt))
		var cl := CarScreens.Cluster.new()
		cl.car = self
		_cluster_ui = cl
		for nm in ["DialSpeed", "DialRPM", "DialFuel", "NeedleSpeed", "NeedleRPM", "NeedleFuel", "ClusterHood"]:   # (the plain cars' dials, in front of it)
			for part in [nm, nm + "Ring"]:
				var dn := model.find_child(part, true, false) as Node3D
				if dn:
					dn.visible = false
		screens.append(CarScreens.screen(self, cl, Vector2i(640, 256), Transform3D(Basis.looking_at(-n2, Vector3.UP), _rel(digital, self).origin + n2 * 0.006), 0.3, 0.12))
	var stem := model.find_child("RearMirrorGlass", true, false) as Node3D
	var mirror := _cab_parts[_cab_parts.size() - 1] as MeshInstance3D
	if stem and mirror:
		for nm in ["RearMirror", "RearMirrorGlass", "RearMirrorStem"]:
			var mn := model.find_child(nm, true, false) as Node3D
			if mn:
				mn.visible = false
		var own := _rel(stem, self).origin
		var hm := model.find_child("DriverHip", true, false) as Node3D
		var hip_z: float = _rel(hm, self).origin.z if hm else seat.z   # (no nearer than an arm from where he sits)
		var at2 := Vector3(seat.x + 0.3, minf(own.y + 0.05, seat.y + 0.075), maxf(seat.z + 0.6, hip_z + 0.53))
		var face := (seat - at2).normalized().lerp(Vector3(0, 0, -1), 0.5).normalized()   # (turned half to him)
		mirror.transform = Transform3D(Basis.looking_at(-face, Vector3.UP), at2)
		mirror.visible = true
		var rim := MeshInstance3D.new()
		var bx := BoxMesh.new()
		bx.size = Vector3(0.24, 0.078, 0.018)
		rim.mesh = bx
		var rm := StandardMaterial3D.new()
		rm.albedo_color = Color(0.02, 0.02, 0.022)
		rm.roughness = 0.5
		rim.material_override = rm
		rim.position.z = -0.011
		rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mirror.add_child(rim)


static func _cabin_mat(grey: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(grey, grey, grey * 1.02)
	m.roughness = rough
	m.metallic_specular = 0.25
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## The box round a named part, in the car's frame (x left, y up, z ahead).
func _part_box(model: Node3D, nm: String) -> AABB:
	var n := model.find_child(nm, true, false) as MeshInstance3D
	return _rel(n, self) * n.get_aabb() if n and n.mesh else AABB()


## What the body's bare paint showed round him, lined as a real cabin is: the dash's top up to the windscreen, the
## doors' tops up to the glass, and the roof's lining on to the windscreen's head.
var eye_top := INF                   # (the cockpit camera no higher than this: under the roof's lining, however tall he sits)

func _line_cabin(model: Node3D) -> void:
	var into := model.find_child("Interior", true, false) as Node3D   # (under it, as the seats are: never scratched)
	if into == null:
		into = model
	var dash := _part_box(model, "Dash")
	var wiper := _part_box(model, "Wiper0")
	var head := _part_box(model, "Headliner")
	var visor := _part_box(model, "Visor")
	var card := _part_box(model, "DoorCard")
	eye_top = head.position.y - 0.09 if head.size.z > 0.1 else INF
	for nm in ["Visor", "Visor_001"]:                       # (folded away: in a low car they hung before his eyes)
		var vn := model.find_child(nm, true, false) as Node3D
		if vn:
			vn.visible = false
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(p: Array) -> void:
		var n: Vector3 = (p[1] - p[0]).cross(p[2] - p[0]).normalized()
		if n.dot(seat + Vector3(0, 1.0, 0) - (p[0] + p[2]) * 0.5) < 0.0:   # (lit on the side he sees)
			n = -n
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_normal(n)
			st.add_vertex(p[i])
	if dash.size.x > 0.1 and wiper.size.x > 0.01:
		var hw := dash.size.x * 0.5
		var y0 := dash.end.y - 0.012
		var y1 := wiper.position.y - 0.008
		var z0 := dash.end.z - 0.2
		var z1 := wiper.position.z - 0.012
		quad.call([Vector3(-hw, y0, z0), Vector3(hw, y0, z0), Vector3(hw, y1, z1), Vector3(-hw, y1, z1)])
	if card.size.z > 0.1 and dash.size.x > 0.1 and wiper.size.x > 0.01:
		var x := maxf(absf(card.position.x), absf(card.end.x)) - 0.01
		var sill := wiper.position.y - 0.0
		for sx in [-1.0, 1.0]:
			quad.call([Vector3(sx * x, card.end.y - 0.02, card.position.z - 0.9), Vector3(sx * x, card.end.y - 0.02, dash.end.z),
				Vector3(sx * (x + 0.05), sill, dash.end.z), Vector3(sx * (x + 0.05), sill, card.position.z - 0.9)])
	var made := st.commit()
	if made.get_surface_count() > 0:
		var mi := MeshInstance3D.new()
		mi.name = "CabinLining"
		mi.mesh = made
		mi.material_override = _cabin_mat(0.23, 0.92)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		into.add_child(mi)
		mi.transform = _rel(into, self).affine_inverse()
	if head.size.z > 0.1 and visor.size.x > 0.01:
		var roof := MeshInstance3D.new()
		var from := Vector3(0, head.position.y, head.end.z - 0.05)
		var to := Vector3(0, maxf(visor.end.y - 0.005, head.position.y - 0.035), visor.end.z + (0.1 if visor.end.y > head.position.y - 0.08 else 0.0))
		var hx := head.size.x * 0.5
		var rt := SurfaceTool.new()                          # (a plain sheet facing down, over his head)
		rt.begin(Mesh.PRIMITIVE_TRIANGLES)
		for v: Vector3 in [from + Vector3(-hx, 0, 0), from + Vector3(hx, 0, 0), to + Vector3(hx, 0, 0), from + Vector3(-hx, 0, 0), to + Vector3(hx, 0, 0), to + Vector3(-hx, 0, 0)]:
			rt.set_normal(Vector3.DOWN)
			rt.add_vertex(v)
		roof.mesh = rt.commit()
		roof.material_override = _cabin_mat(0.5, 0.95)
		roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		into.add_child(roof)
		roof.transform = _rel(into, self).affine_inverse()


## Karthik in the driver's seat of a car with its own cabin: the sitting clip, his hips on the cushion (DriverHip),
## his hands to the rim (GripL / GripR, on the steering pivot: they turn with it) and his feet to the pedals (FootL /
## FootR), by rider_ik.gd, as on his scooter.
func _seat_driver(model: Node3D) -> void:
	var hip := model.find_child("DriverHip", true, false) as Node3D
	var gl := model.find_child("GripL", true, false) as Node3D
	var gr := model.find_child("GripR", true, false) as Node3D
	var fl := model.find_child("FootL", true, false) as Node3D
	var fr := model.find_child("FootR", true, false) as Node3D
	var path := "res://assets/people/story_karthik.glb"
	if hip == null or gl == null or fl == null or not ResourceLoader.exists(path):
		return
	var node := (load(path) as PackedScene).instantiate() as Node3D
	node.name = "Rider"
	var aps := node.find_children("*", "AnimationPlayer", true, false)
	if not aps.is_empty():
		var ap := aps[0] as AnimationPlayer
		if ap.has_animation("Sit"):
			ap.get_animation("Sit").loop_mode = Animation.LOOP_LINEAR
			node.ready.connect(func() -> void: ap.play("Sit"))
	var at := _rel(hip, self).origin
	_rider = node
	_grips = [gl, gr]
	_pegs = [fl, fr]
	node.ready.connect(func() -> void: get_tree().create_timer(0.15).timeout.connect(_settle_rider.bind(node, at, "")))
	add_child(node)
	node.position = at - Vector3(0, 0.5, 0)


## Where the driver's eyes are now (the vehicle's frame): his head bone's, a little ahead of it and above, when he's
## sitting in it (our own cars); else the spec's seat. The cockpit camera goes there: his head, hidden, never in the
## way, wherever the clip and the IK have put it.
var _eye_sk: Skeleton3D
var _eye_bone := -1

func eye_point() -> Vector3:
	if _rider == null or not is_instance_valid(_rider) or not SPECS.get(vehicle, {}).get("own_cabin", false):
		return seat
	if _eye_sk == null or not is_instance_valid(_eye_sk):
		var sks := _rider.find_children("*", "Skeleton3D", true, false)
		if sks.is_empty():
			return seat
		_eye_sk = sks[0] as Skeleton3D
		_eye_bone = _eye_sk.find_bone("head")
	if _eye_bone < 0:
		return seat
	var head_now := _eye_sk.global_transform * _eye_sk.get_bone_global_pose(_eye_bone).origin
	return to_local(head_now) + Vector3(0, 0.01, 0.1)


func _turn_needles() -> void:
	if _needles.is_empty():
		return
	var kmh := absf(speed) * 3.6
	var vals := {"NeedleSpeed": clampf(kmh / float(SPECS[vehicle].get("dial_kmh", 180.0)), 0.0, 1.0), "NeedleRPM": clampf(rpm / 7000.0, 0.0, 1.0),
		"NeedleFuel": clampf(fuel_frac, 0.0, 1.0)}
	for nm in _needles:
		var e: Array = _needles[nm]
		var sweep := 4.2 if nm != "NeedleFuel" else 1.6     # (radians across the dial: 240°, the fuel gauge's 90°)
		(e[0] as Node3D).basis = (e[1] as Basis) * Basis(Vector3.RIGHT, sweep * 0.5 - float(vals[nm]) * sweep)


func _fit_model_interior(_sp: Dictionary) -> void:
	var model := get_node("Model") as Node3D
	for c in _cab_parts:
		if c is MeshInstance3D:
			c.visible = false
	_steering_wheel.visible = false
	var rim := model.find_child("INT_SteeringRim", true, false) as Node3D
	if rim:
		var pivot := Node3D.new()
		pivot.name = "SteeringPivot"
		var pxf := _rel(rim, self)
		pivot.transform = pxf
		add_child(pivot)
		for part_name in ["INT_SteeringRim", "INT_SteeringHub", "INT_SteeringSpoke", "INT_SteeringSpokeLow", "INT_SteeringBadge"]:
			var part := model.find_child(part_name, true, false) as Node3D
			if part == null:
				continue
			var rel := pxf.affine_inverse() * _rel(part, self)
			part.owner = null
			part.get_parent().remove_child(part)
			part.transform = rel
			pivot.add_child(part)
		_steering_wheel = pivot
		_steer_base = pxf.basis
		# a modern three-spoke wheel with button pads in place of the plain one
		for part in pivot.get_children():
			(part as Node3D).visible = false
		var mw := MeshInstance3D.new()
		mw.mesh = modern_wheel(0.19)
		mw.rotation.y = -PI * 0.5                  # spokes at 9 and 3 o'clock, the third one down
		mw.material_override = MB.vertex_color_material(0.55)
		pivot.add_child(mw)
	_dark_cabin(model)
	_screen_speed.visible = false
	_screen_info.visible = false
	for old in ["INT_Cluster", "INT_CenterScreen", "INT_ScreenFrame"]:
		var o := model.find_child(old, true, false) as Node3D
		if o:
			o.visible = false
	var cluster := model.find_child("INT_Cluster", true, false) as Node3D
	if cluster:
		# the digital driver display, a little wider than the panel it sits on
		var cp := _rel(cluster, self).origin + Vector3(0.0, 0.03, -0.035)
		var face := (seat - cp)
		var xf := Transform3D(Basis.looking_at(-face.normalized(), Vector3.UP), cp)
		var cl := CarScreens.Cluster.new()
		cl.car = self
		screens.append(CarScreens.screen(self, cl, Vector2i(640, 240), xf, 0.4, 0.15))
		_cluster_ui = cl
	var centre := model.find_child("INT_CenterScreen", true, false) as Node3D
	if centre:
		var sp2 := _rel(centre, self)
		var cpos := sp2.origin + Vector3(0, 0, -0.012)
		var face2 := seat + Vector3(0.3, 0, 0) - cpos
		var xf2 := Transform3D(Basis.looking_at(-face2.normalized(), Vector3.UP), cpos)
		_nav = CarScreens.Nav.new()
		_nav.map_ui = map_ui
		screens.append(CarScreens.screen(self, _nav, Vector2i(560, 300), xf2, 0.42, 0.22))
	var mirror := _cab_parts[_cab_parts.size() - 1] as Node3D
	mirror.position = Vector3(0.0, 1.66, 0.62)
	mirror.visible = true


var _cluster_ui: Control

## Dark leather and trim, like a modern cab, instead of the light grey upholstery.
func _dark_cabin(model: Node3D) -> void:
	var colors := {"INT_Leather": Color(0.15, 0.1, 0.075), "INT_DarkLeather": Color(0.03, 0.03, 0.032),
		"INT_Headliner": Color(0.14, 0.14, 0.15), "INT_Carpet": Color(0.03, 0.03, 0.03),
		"INT_Wood": Color(0.11, 0.055, 0.03)}         # Blender's procedural grain doesn't export: dark walnut
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		for si in inst.mesh.get_surface_count():
			var mat := inst.mesh.surface_get_material(si) as BaseMaterial3D
			if mat and mat.resource_name == "INT_Ambient":
				var amb := mat.duplicate() as BaseMaterial3D
				amb.emission_energy_multiplier = 0.12            # a thin glow, not a light bar
				inst.set_surface_override_material(si, amb)
				continue
			if mat and colors.has(mat.resource_name):
				var v := mat.duplicate() as BaseMaterial3D
				v.albedo_color = colors[mat.resource_name] if not "--redcab" in OS.get_cmdline_user_args() else Color(1, 0, 0)
				v.roughness = 0.62
				inst.set_surface_override_material(si, v)


## A modern three-spoke steering wheel (ring in the local XZ plane, driver on +Y): thick leather
## rim, silver-trimmed spokes with button pads, and a padded centre.
static func modern_wheel(r: float) -> Mesh:
	var mb := MB.new()
	var leather := Color(0.05, 0.045, 0.04)
	var segs := 36
	for k in segs:
		var a0 := TAU * k / segs
		var a1 := TAU * (k + 1) / segs
		var p0 := Vector3(cos(a0), 0, sin(a0)) * r
		var p1 := Vector3(cos(a1), 0, sin(a1)) * r
		var grip := 0.019 if absf(sin((a0 + a1) * 0.5)) < 0.75 else 0.016   # fatter at 9 and 3 o'clock
		mb.box(Transform3D(Basis.looking_at(p1 - p0, Vector3.UP), (p0 + p1) * 0.5), Vector3(grip * 2.0, grip * 2.0, p0.distance_to(p1) * 1.08), leather)
	# spokes at 9, 3 and 6 o'clock (+X is the car's left)
	for ang in [0.0, PI, PI * 0.5]:
		var d := Vector3(cos(ang), 0, sin(ang))
		var mid := d * r * 0.55
		var long := r * 0.78 if ang != PI * 0.5 else r * 0.7
		var bas := Basis.looking_at(d, Vector3.UP)
		mb.box(Transform3D(bas, mid + Vector3(0, 0.004, 0)), Vector3(0.05 if ang != PI * 0.5 else 0.035, 0.016, long), Color(0.05, 0.05, 0.055))
		for edge in [-1.0, 1.0]:                      # thin satin-silver edges
			var w := 0.025 if ang != PI * 0.5 else 0.0175
			mb.box(Transform3D(bas, mid + bas * Vector3(edge * w, 0.012, 0)), Vector3(0.004, 0.004, long * 0.85), Color(0.42, 0.43, 0.45))
		mb.box(Transform3D(bas, mid + Vector3(0, 0.013, 0)), Vector3(0.008, 0.004, long * 0.9), Color(0.42, 0.43, 0.45))
		if ang != PI * 0.5:
			# button pad: a dark panel with a ring of small keys
			var pad := d * r * 0.5 + Vector3(0, 0.017, 0)
			mb.box(Transform3D(bas, pad), Vector3(0.05, 0.004, 0.06), Color(0.03, 0.03, 0.035))
			for bx in [-0.014, 0.014]:
				for bz in [-0.016, 0.0, 0.016]:
					mb.box(Transform3D(bas, pad + bas * Vector3(bx, 0.003, bz)), Vector3(0.011, 0.003, 0.01), Color(0.2, 0.2, 0.22))
	mb.ellipsoid(Transform3D(Basis(), Vector3(0, 0.01, 0.0)), Vector3(0.065, 0.025, 0.055), Color(0.045, 0.045, 0.05), 5, 12)
	mb.box(Transform3D(Basis(), Vector3(0, 0.035, 0)), Vector3(0.05, 0.003, 0.012), Color(0.55, 0.56, 0.58))   # a plain trim strip (no badge)
	return mb.commit()


func _rel(n: Node, root: Node) -> Transform3D:
	var xf := Transform3D()
	var cur: Node = n
	while cur and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


# ----------------------------------------------------------------------------- everything else you can drive
func _build_generic(sp: Dictionary) -> void:
	var L: float = sp["len"]
	var W: float = sp["w"]
	var H: float = sp["h"]
	var bottom := float(sp["radius"]) + 0.14
	var bh := maxf(H - bottom - 0.1, 0.4)
	_add_boxes([[Vector3(W, bh, L * 0.92), Vector3(0, bottom + bh * 0.5, 0)]])
	add_child(visual_for(vehicle))
	_lamp_mat = _emitter(Color(0.9, 0.9, 0.95), Color(1.0, 0.97, 0.9), 0.0)
	_tail_mat = _emitter(Color(0.5, 0.0, 0.0), Color(1.0, 0.03, 0.01), 0.0)
	_rev_mat = _emitter(Color(0.8, 0.8, 0.8), Color(1, 1, 0.95), 0.0)
	var lamps := MB.new()
	var tails := MB.new()
	for sx in [-1.0, 1.0]:
		lamps.box(Transform3D(Basis(), Vector3(sx * W * 0.33, H * 0.42, L * 0.5 + 0.01)), Vector3(0.18, 0.08, 0.02), Color.WHITE)
		tails.box(Transform3D(Basis(), Vector3(sx * W * 0.36, H * 0.45, -L * 0.5 - 0.01)), Vector3(0.16, 0.08, 0.02), Color.WHITE)
	for pair in [[lamps, _lamp_mat], [tails, _tail_mat]]:
		var mi := MeshInstance3D.new()
		mi.mesh = pair[0].commit()
		mi.material_override = pair[1]
		add_child(mi)
	_corner_lamps(Vector3(W * 0.45, H * 0.42, L * 0.5), Vector3(W * 0.45, H * 0.52, -L * 0.5 - 0.01),
		Vector3(W * 0.2, H * 0.36, -L * 0.5 - 0.01))
	# physics wheels (the model draws its own)
	var half_t := maxf(W * 0.5 - 0.18, 0.28)
	var ax := L * 0.5 - maxf(L * 0.17, 0.45)
	if sp.get("rider", false):                    # a two-wheeler: two wheels in line, the front steering, the rear driving
		var fw := _wheel(Vector3(0, float(sp["radius"]) + 0.18, ax), true, sp)
		fw.use_as_traction = false
		_wheel(Vector3(0, float(sp["radius"]) + 0.18, -ax), false, sp)
	else:
		for spec in [[half_t, ax, true], [-half_t, ax, true], [half_t, -ax, false], [-half_t, -ax, false]]:
			_wheel(Vector3(spec[0], float(sp["radius"]) + 0.18, spec[1]), spec[2], sp)
	if not sp.get("rider", false):
		_add_driver(DRIVER_SEAT + _generic_cabin(sp))


var _helpers := {}

## A standalone model of any vehicle kind (also used for the cars you leave parked).
func visual_for(kind: String, paint := Color(0, 0, 0, 0)) -> Node3D:
	var sp: Dictionary = SPECS[kind]
	var root := Node3D.new()
	root.name = "Visual"
	if Fleet.has(kind) and String(sp.get("glb", "")).contains("fleet_"):
		var p: Color = paint if paint.a > 0.0 else Fleet.paint_for(kind, RandomNumberGenerator.new())
		root.add_child(Fleet.model(kind, p))
	elif sp.has("glb"):
		var model := (load(sp["glb"]) as PackedScene).instantiate() as Node3D
		model.rotation.y = -PI * 0.5
		root.add_child(model)
	elif sp.has("kenney"):
		var path := "res://assets/drive/models/kenney/%s.glb" % sp["kenney"]
		if ResourceLoader.exists(path):
			var node := (load(path) as PackedScene).instantiate() as Node3D
			var aabb := AABB()
			var first := true
			for mi in node.find_children("*", "MeshInstance3D", true, false):
				var box: AABB = (mi as MeshInstance3D).transform * (mi as MeshInstance3D).get_aabb()
				aabb = box if first else aabb.merge(box)
				first = false
			var sc: float = float(sp["len"]) / maxf(aabb.size.z, 0.01)
			node.scale = Vector3.ONE * sc
			node.position = Vector3(-aabb.get_center().x * sc, -aabb.position.y * sc, -aabb.get_center().z * sc)
			root.add_child(node)
	elif sp.has("built"):
		if not _helpers.has("life"):
			_helpers["life"] = load("res://scripts/drive/street_life.gd").new()
		var mi := MeshInstance3D.new()
		mi.mesh = _helpers["life"]._built(sp["built"])
		root.add_child(mi)
	elif sp.has("traffic"):
		if not _helpers.has("traffic"):
			_helpers["traffic"] = load("res://scripts/drive/traffic.gd").new()
		var mi := MeshInstance3D.new()
		mi.mesh = _helpers["traffic"]._mesh_bus() if sp["traffic"] == "bus" else _helpers["traffic"]._truck_mesh(randi() % 4)
		mi.material_override = MB.vertex_color_material(0.6)
		root.add_child(mi)
	elif sp.get("procedural", false):
		var mi := MeshInstance3D.new()             # the SUV parked: a simple stand-in body
		var mb := MB.new()
		mb.box(Transform3D(Basis(), Vector3(0, 0.95, 0)), Vector3(1.88, 1.1, 4.6), PAINT)
		mi.mesh = mb.commit()
		mi.material_override = MB.vertex_color_material(0.5)
		root.add_child(mi)
	return root


func _ready() -> void:
	var body_mat := PhysicsMaterial.new()                   # (the body against a wall or a car: paint on concrete
	body_mat.friction = 0.15                                #  slides; at full friction a glancing hit stopped it
	physics_material_override = body_mat                    #  dead. The tyres' grip is the wheels' own, unchanged)
	continuous_cd = true                                    # (fast at a wall's thin skin: a corner sank in a step and
	                                                        #  snagged, a 90 km/h glance stopped dead; swept, it slides)
	_engine.play()
	_horn.play()


func forward() -> Vector3:
	return global_basis.z * FWD


# ----------------------------------------------------------------------------- body
func _build_body() -> void:
	var shape := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(1.88, 1.2, 4.66)
	shape.shape = bx
	shape.position = Vector3(0, 1.0, 0)
	add_child(shape)

	var mb := MB.new()
	var at := func(p: Vector3) -> Transform3D: return Transform3D(Basis(), p)
	# main body: lower half, then the shoulder that runs into a long flat bonnet
	mb.box(at.call(Vector3(0, 0.78, 0)), Vector3(1.88, 0.62, 4.5), PAINT)
	var hood := [Vector3(-0.9, 1.09, 0.95), Vector3(0.9, 1.09, 0.95), Vector3(0.88, 1.02, 2.22), Vector3(-0.88, 1.02, 2.22)]
	mb.quad(hood[0], hood[1], hood[2], hood[3], PAINT, Vector3.UP)
	mb.quad(Vector3(-0.94, 0.47, 2.25), Vector3(0.94, 0.47, 2.25), Vector3(0.88, 1.02, 2.22), Vector3(-0.88, 1.02, 2.22),
		PAINT, Vector3.BACK)                                    # nose
	for sx in [-1.0, 1.0]:
		mb.quad(Vector3(sx * 0.94, 1.09, 0.95), Vector3(sx * 0.94, 1.09, 2.2), Vector3(sx * 0.94, 0.47, 2.25),
			Vector3(sx * 0.94, 0.47, 0.95), PAINT, Vector3(sx, 0, 0))    # front wings
	mb.box(at.call(Vector3(0, 1.08, -0.5)), Vector3(1.88, 0.06, 2.9), PAINT)   # beltline
	mb.box(at.call(Vector3(0, 0.78, -2.28)), Vector3(1.84, 0.62, 0.12), PAINT)  # tailgate lower
	# black cladding: bumpers, sills, wheel arches
	mb.box(at.call(Vector3(0, 0.42, 2.28)), Vector3(1.9, 0.26, 0.14), CLADDING)
	mb.box(at.call(Vector3(0, 0.42, -2.3)), Vector3(1.9, 0.28, 0.14), CLADDING)
	for sx in [-1.0, 1.0]:
		mb.box(at.call(Vector3(sx * 0.95, 0.42, 0.0)), Vector3(0.05, 0.16, 1.7), CLADDING)
		for sz in [-1.38, 1.38]:
			for a in 5:                                         # arch as a short arc of blocks
				var ang := PI * (a + 0.5) / 5.0
				var p := Vector3(sx * 0.955, 0.55 + sin(ang) * 0.44, sz + cos(ang) * 0.44)
				mb.box(Transform3D(Basis(Vector3.RIGHT, -ang + PI * 0.5), p), Vector3(0.05, 0.1, 0.3), CLADDING)
		# door shut lines and flush handles
		for dz in [0.15, -1.05]:
			mb.box(at.call(Vector3(sx * 0.943, 0.8, dz)), Vector3(0.01, 0.55, 0.015), BLACK)
		for hz in [-0.2, -1.35]:
			mb.box(at.call(Vector3(sx * 0.945, 0.98, hz)), Vector3(0.012, 0.03, 0.2), CHROME)
		# door mirrors in body colour with black arms
		mb.box(at.call(Vector3(sx * 1.02, 1.18, 0.75)), Vector3(0.14, 0.03, 0.05), BLACK)
		mb.box(at.call(Vector3(sx * 1.1, 1.22, 0.72)), Vector3(0.07, 0.15, 0.22), PAINT)
	# grille: a big black shield with vertical chrome slats
	mb.box(at.call(Vector3(0, 0.78, 2.262)), Vector3(1.2, 0.42, 0.02), BLACK)
	for k in 11:
		mb.box(at.call(Vector3(-0.55 + k * 0.11, 0.78, 2.275)), Vector3(0.018, 0.38, 0.01), CHROME)
	mb.box(at.call(Vector3(0, 1.0, 2.27)), Vector3(1.24, 0.03, 0.02), CHROME)
	mb.box(at.call(Vector3(0, 0.55, 2.3)), Vector3(0.75, 0.1, 0.04), BLACK)    # lower intake
	# roof, pillars and rails (the black floating roof)
	mb.box(at.call(Vector3(0, 1.74, -0.72)), Vector3(1.62, 0.05, 2.15), BLACK)
	for sx in [-1.0, 1.0]:
		mb.box(at.call(Vector3(sx * 0.72, 1.79, -0.72)), Vector3(0.04, 0.04, 1.9), CHROME)
		for rz in [-1.55, 0.1]:
			mb.box(at.call(Vector3(sx * 0.72, 1.77, rz)), Vector3(0.05, 0.04, 0.06), BLACK)
		# A, B, C pillars
		mb.quad(Vector3(sx * 0.9, 1.1, 0.95), Vector3(sx * 0.9, 1.1, 0.88), Vector3(sx * 0.8, 1.72, 0.3),
			Vector3(sx * 0.8, 1.72, 0.37), BLACK, Vector3(sx, 0.3, 0.3))
		mb.box(at.call(Vector3(sx * 0.86, 1.4, -0.45)), Vector3(0.06, 0.62, 0.1), BLACK)
		mb.quad(Vector3(sx * 0.9, 1.1, -2.2), Vector3(sx * 0.9, 1.1, -1.75), Vector3(sx * 0.8, 1.72, -1.7),
			Vector3(sx * 0.8, 1.72, -1.8), BLACK, Vector3(sx, 0.2, -0.2))
	mb.box(at.call(Vector3(0, 1.66, -1.84)), Vector3(1.5, 0.06, 0.18), BLACK)   # rear spoiler
	# number plates
	mb.box(at.call(Vector3(0, 0.5, 2.32)), Vector3(0.52, 0.13, 0.02), Color(0.95, 0.95, 0.92))
	mb.box(at.call(Vector3(0, 0.78, -2.35)), Vector3(0.52, 0.13, 0.02), Color(0.95, 0.95, 0.92))
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = mb.commit()
	var paint := MB.vertex_color_material(0.25)
	paint.metallic = 0.55
	paint.clearcoat_enabled = true
	paint.clearcoat = 0.8
	body.material_override = paint
	add_child(body)
	for zp in [[Vector3(0, 0.5, 2.335), 0.0], [Vector3(0, 0.78, -2.365), PI]]:
		var plate := Label3D.new()
		plate.text = "TN 43 AB 1947"
		plate.font_size = 22
		plate.pixel_size = 0.0035
		plate.modulate = Color(0.02, 0.02, 0.02)
		plate.double_sided = false
		plate.position = zp[0]
		plate.rotation.y = zp[1]
		add_child(plate)

	# the glasshouse: windscreen, side windows, rear glass (tinted, see-through)
	var gl := MB.new()
	var tint := Color(0.06, 0.08, 0.1)
	var w0 := 0.9
	var w1 := 0.79
	gl.quad(Vector3(-w0, 1.1, 0.93), Vector3(w0, 1.1, 0.93), Vector3(w1, 1.72, 0.34), Vector3(-w1, 1.72, 0.34), tint, Vector3(0, 0.6, 1))
	gl.quad(Vector3(-w0, 1.1, -2.18), Vector3(w0, 1.1, -2.18), Vector3(w1, 1.72, -1.78), Vector3(-w1, 1.72, -1.78), tint, Vector3(0, 0.3, -1))
	for sx in [-1.0, 1.0]:
		gl.quad(Vector3(sx * w0, 1.1, 0.92), Vector3(sx * w0, 1.1, -2.17), Vector3(sx * w1, 1.72, -1.77),
			Vector3(sx * w1, 1.72, 0.33), tint, Vector3(sx, 0.2, 0))
	_glass = MeshInstance3D.new()
	var glass := _glass
	glass.mesh = gl.commit()
	var gm := StandardMaterial3D.new()
	gm.vertex_color_use_as_albedo = true
	gm.albedo_color = Color(0.6, 0.65, 0.7, 0.78)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.roughness = 0.08
	gm.metallic_specular = 0.35
	gm.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass.material_override = gm
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glass)

	# lamps: C-shaped LED daytime running lights, headlamp lenses, split tail lamps
	_lamp_mat = StandardMaterial3D.new()
	_lamp_mat.albedo_color = Color(0.9, 0.95, 1.0)
	_lamp_mat.emission_enabled = true
	_lamp_mat.emission = Color(0.85, 0.93, 1.0)
	_lamp_mat.emission_energy_multiplier = 2.5
	var drl := MB.new()
	for sx in [-1.0, 1.0]:
		var cx: float = sx * 0.72
		drl.box(at.call(Vector3(cx + sx * 0.12, 0.8, 2.27)), Vector3(0.025, 0.36, 0.02), Color.WHITE)   # C spine
		drl.box(at.call(Vector3(cx + sx * 0.06, 0.97, 2.268)), Vector3(0.14, 0.025, 0.02), Color.WHITE)
		drl.box(at.call(Vector3(cx + sx * 0.06, 0.63, 2.268)), Vector3(0.14, 0.025, 0.02), Color.WHITE)
		drl.box(at.call(Vector3(cx - sx * 0.02, 1.0, 2.2)), Vector3(0.24, 0.05, 0.05), Color.WHITE)  # headlamp strip
	var drl_mi := MeshInstance3D.new()
	drl_mi.mesh = drl.commit()
	drl_mi.material_override = _lamp_mat
	add_child(drl_mi)
	var tail_mat := _emitter(Color(0.5, 0.02, 0.02), Color(1.0, 0.04, 0.02), 0.3)
	_tail_mat = tail_mat
	# reverse lamps and amber indicators (front corners, mirrors' line, rear)
	_rev_mat = _emitter(Color(0.8, 0.8, 0.8), Color(1, 1, 0.95), 0.0)
	var rev := MB.new()
	for sx in [-1.0, 1.0]:
		rev.box(at.call(Vector3(sx * 0.62, 0.62, -2.31)), Vector3(0.12, 0.06, 0.02), Color.WHITE)
	var rev_mi := MeshInstance3D.new()
	rev_mi.mesh = rev.commit()
	rev_mi.material_override = _rev_mat
	add_child(rev_mi)
	for side in [1.0, -1.0]:                       # +X is the car's left
		var m := _emitter(Color(0.6, 0.35, 0.02), Color(1.0, 0.55, 0.05), 0.0)
		var ind := MB.new()
		ind.box(at.call(Vector3(side * 0.88, 0.78, 2.22)), Vector3(0.1, 0.05, 0.05), Color.WHITE)
		ind.box(at.call(Vector3(side * 0.86, 1.06, -2.29)), Vector3(0.12, 0.04, 0.02), Color.WHITE)
		ind.box(at.call(Vector3(side * 1.0, 1.12, 0.62)), Vector3(0.03, 0.03, 0.12), Color.WHITE)
		var ind_mi := MeshInstance3D.new()
		ind_mi.mesh = ind.commit()
		ind_mi.material_override = m
		add_child(ind_mi)
		_ind_mats.append(m)
		_ind_boxes.append(ind_mi)
	var tail := MB.new()
	for sx in [-1.0, 1.0]:
		tail.box(at.call(Vector3(sx * 0.78, 1.0, -2.3)), Vector3(0.3, 0.08, 0.03), Color.WHITE)
		tail.box(at.call(Vector3(sx * 0.9, 0.9, -2.2)), Vector3(0.04, 0.2, 0.2), Color.WHITE)
	var tail_mi := MeshInstance3D.new()
	tail_mi.mesh = tail.commit()
	tail_mi.material_override = tail_mat
	add_child(tail_mi)

	# the driver, seen through the glass in chase view
	var drv := MB.new()
	drv.box(at.call(Vector3(-0.42, 1.18, -0.2)), Vector3(0.44, 0.5, 0.28), Color(0.85, 0.85, 0.82))  # white shirt
	drv.box(at.call(Vector3(-0.42, 1.55, -0.18)), Vector3(0.19, 0.24, 0.21), Color(0.30, 0.17, 0.10))
	drv.box(at.call(Vector3(-0.42, 1.68, -0.2)), Vector3(0.21, 0.06, 0.23), Color(0.02, 0.02, 0.02))
	_driver = MeshInstance3D.new()
	_driver.mesh = drv.commit()
	_driver.material_override = MB.vertex_color_material(0.8)
	add_child(_driver)


## Dashboard with twin screens, seats, steering wheel and a rear-view mirror (cockpit view).
func _build_cockpit() -> void:
	var mat := MB.vertex_color_material(0.6)
	var mb := MB.new()
	var at := func(p: Vector3) -> Transform3D: return Transform3D(Basis(), p)
	mb.box(at.call(Vector3(0, 1.05, 0.72)), Vector3(1.72, 0.16, 0.42), Color(0.08, 0.07, 0.065))   # dash top
	mb.box(at.call(Vector3(0, 0.85, 0.7)), Vector3(1.6, 0.3, 0.3), Color(0.12, 0.1, 0.09))          # dash face
	mb.box(at.call(Vector3(0, 0.75, 0.25)), Vector3(0.25, 0.25, 0.7), Color(0.1, 0.09, 0.08))       # centre console
	for seat_x in [-0.42, 0.42]:
		mb.box(at.call(Vector3(seat_x, 0.72, -0.25)), Vector3(0.52, 0.14, 0.52), Color(0.16, 0.13, 0.11))
		mb.box(at.call(Vector3(seat_x, 1.08, -0.52)), Vector3(0.52, 0.66, 0.12), Color(0.16, 0.13, 0.11))
	# a centre infotainment screen (the analog cluster sits in front of the driver)
	mb.box(Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-18.0)), Vector3(0.18, 1.16, 0.7)), Vector3(0.36, 0.17, 0.03),
		Color(0.01, 0.015, 0.03))
	var dash := MeshInstance3D.new()
	dash.mesh = mb.commit()
	dash.material_override = mat
	add_child(dash)
	_screen_speed = Label3D.new()
	_screen_speed.font_size = 48
	_screen_speed.pixel_size = 0.0011
	_screen_speed.modulate = Color(0.75, 0.9, 1.0)
	_screen_speed.position = Vector3(-0.5, 1.17, 0.672)
	_screen_speed.rotation = Vector3(deg_to_rad(-18.0), PI, 0.0)
	_screen_speed.double_sided = false
	add_child(_screen_speed)
	_screen_info = Label3D.new()
	_screen_info.font_size = 24
	_screen_info.pixel_size = 0.0011
	_screen_info.modulate = Color(0.55, 0.85, 1.0)
	_screen_info.position = Vector3(-0.2, 1.17, 0.672)
	_screen_info.rotation = Vector3(deg_to_rad(-18.0), PI, 0.0)
	_screen_info.double_sided = false
	add_child(_screen_info)

	_steering_wheel = Node3D.new()
	_steering_wheel.position = Vector3(-0.42, 1.05, 0.42)
	_steering_wheel.rotation.x = deg_to_rad(-65.0)
	add_child(_steering_wheel)
	var sw := MB.new()
	for k in 18:
		var a0 := TAU * k / 18.0
		var a1 := TAU * (k + 1) / 18.0
		var p0 := Vector3(cos(a0), 0, sin(a0)) * 0.18
		var p1 := Vector3(cos(a1), 0, sin(a1)) * 0.18
		sw.box(Transform3D(Basis.looking_at(p1 - p0, Vector3.UP), (p0 + p1) * 0.5), Vector3(0.03, 0.03, p0.distance_to(p1)), BLACK)
	sw.box(Transform3D(Basis(), Vector3.ZERO), Vector3(0.34, 0.02, 0.05), Color(0.08, 0.08, 0.08))
	sw.cylinder(Transform3D(Basis(), Vector3(0, -0.03, 0)), 0.06, 0.06, 0.05, Color(0.1, 0.1, 0.1), 12)
	var swi := MeshInstance3D.new()
	swi.mesh = sw.commit()
	swi.material_override = mat
	_steering_wheel.add_child(swi)

	_mirror_vp = SubViewport.new()
	_mirror_vp.size = Vector2i(320, 96)
	_mirror_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_mirror_vp)
	_mirror_cam = Camera3D.new()
	_mirror_cam.fov = 38.0
	_mirror_cam.far = MIRROR_FAR
	_mirror_vp.add_child(_mirror_cam)
	var mirror := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.22, 0.065)
	mirror.mesh = q
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.albedo_texture = _mirror_vp.get_texture()
	mm.uv1_scale = Vector3(-1, 1, 1)
	mm.uv1_offset = Vector3(1, 0, 0)
	mirror.material_override = mm
	mirror.position = Vector3(-0.02, 1.66, 0.5)
	mirror.rotation.y = PI
	add_child(mirror)


## The delivery rider's bag: a square thermal bag on his back, plain (no brand), dark red with a grey lid seam and
## two straps over his shoulders. Shown on a delivery shift only (city_test.ask_shift, story "delivery" steps).
func set_delivery_bag(on: bool) -> void:
	delivery_bag = on
	if not two_wheeler or _rider == null:
		return
	if _bag == null and on:
		var sp: Dictionary = SPECS[vehicle]
		var hip: Vector3 = sp.get("hip", Vector3(0, 0.9, -0.15))
		var mb := MB.new()
		var c := Vector3.ZERO                                     # (placed by _bag_place: his back, or the seat)
		mb.box(Transform3D(Basis(), c), Vector3(0.4, 0.42, 0.24), Color(0.55, 0.07, 0.06))
		mb.box(Transform3D(Basis(), c + Vector3(0, 0.15, 0)), Vector3(0.41, 0.015, 0.245), Color(0.35, 0.35, 0.36))
		for x in [-0.12, 0.12]:
			mb.box(Transform3D(Basis(), c + Vector3(x, 0.08, 0.15)), Vector3(0.035, 0.36, 0.02), Color(0.08, 0.08, 0.09))
		var mi := MeshInstance3D.new()
		mi.mesh = mb.commit()
		mi.material_override = MB.vertex_color_material(0.75)
		mi.name = "DeliveryBag"
		add_child(mi)
		_bag = mi
	if _bag:
		_bag.visible = on
		_bag_place()


## The bag on his back while he rides; off the scooter, set down on the seat behind where he sat, strapped to it
## (the user, 2026-12-30: "bag standing in air": it stayed where his back had been).
func _bag_place() -> void:
	if _bag == null or not _bag.visible:
		return
	var hip: Vector3 = SPECS[vehicle].get("hip", Vector3(0, 0.9, -0.15))
	var on_him: bool = _rider != null and is_instance_valid(_rider) and _rider.visible
	_bag.position = Vector3(0, hip.y + 0.42, hip.z - 0.27) if on_him else Vector3(0, hip.y + 0.17, hip.z - 0.12)


func set_cockpit(on: bool) -> void:
	cockpit = on
	if on:
		_own_layer()                                     # (him seated since it was built: his hands in the dark cabin too)
	_cabin_glow_on()

	if _glass_tint:                                          # (the tint's for outside: from his seat he sees the street)
		_glass_tint.albedo_color.a = GLASS_IN if on else 0.86
	if _driver:
		_driver.visible = not on and _rider == null      # (a two-wheeler has its real rider: the dummy had shown on his back)
	if _rider and not SPECS.get(vehicle, {}).get("own_cabin", false):
		_rider.visible = not on
	if kit:
		kit.set_active(on)
	for vp in screens:
		(vp as SubViewport).render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if _engine:
		_engine.volume_db = -7.0 if on else 0.0        # muffled inside the cabin
	if _glass:
		_glass.visible = not on          # from inside, the tinted glass would veil the view
	_mirror_vp.render_target_update_mode = SubViewport.UPDATE_ONCE if on else SubViewport.UPDATE_DISABLED


## At night, from his seat: the instruments' faint glow on the wheel, his hands and the dash, and on nothing outside
## (the cabin's layer only). Without it the dark cabin was black, the wheel lost in it.
var _glow: OmniLight3D

func _cabin_glow_on() -> void:
	var want := cockpit and lights_on and not two_wheeler and not "--oldownlight" in OS.get_cmdline_user_args()
	if want and _glow == null:
		_glow = OmniLight3D.new()
		_glow.name = "CabinGlow"
		_glow.light_color = Color(0.62, 0.72, 0.95)
		_glow.light_energy = 0.32
		_glow.omni_range = 1.3
		_glow.omni_attenuation = 1.4
		_glow.light_specular = 0.15
		_glow.shadow_enabled = false
		_glow.light_cull_mask = CABIN_LAYER
		add_child(_glow)
	if _glow:
		_glow.position = seat + Vector3(0, -0.3, 0.42)   # (between his eyes and the cluster, low)
		_glow.visible = want


## Throttle actually applied (0..1), for fuel burn.
func pedal() -> float:
	return 0.0 if out_of_fuel else _thr


## Weather grip: 1 dry, ~0.7 on wet tarmac.
func set_grip(mult: float) -> void:
	if absf(mult - _weather_grip) < 0.002:             # (called every step by the city's weather)
		return
	_weather_grip = mult
	_apply_grip()


## The weather's grip as these tyres feel it: a scooter's lose more of it in the wet than a car's.
func _wet_grip() -> float:
	return clampf(1.0 - (1.0 - _weather_grip) * wet_k, 0.2, 1.0) * (1.0 - 0.6 * aqua)


## Aquaplaning (world physics stage 2): standing water under the tyres at speed lifts them off the road a moment:
## 0 none .. 1 riding on the water (grip down to 40 %). From a flooded dip (_through_water) or a pothole full of
## rain (city_potholes.gd); it fades in a second once they're through.
var aqua := 0.0
var _aqua_applied := 0.0


func aquaplane(k: float) -> void:
	aqua = maxf(aqua, clampf(k, 0.0, 1.0))
	_aqua_grip()


func _aqua_grip() -> void:
	if absf(aqua - _aqua_applied) > 0.03 or (aqua == 0.0 and _aqua_applied != 0.0):
		_aqua_applied = aqua
		_apply_grip()


## Off the road the tyres find less grip and much more rolling resistance: grass and dirt
## slow you down and slide, so the road is where you want to be (no invisible walls).
func set_surface(kind: String) -> void:
	if kind == surface:
		return
	surface = kind
	var t: Array = Surfaces.tyre(kind)                 # (scripts/surfaces.gd: one table for tyres and feet)
	_surface_grip = float(t[0])
	_surface_drag = float(t[1])
	_apply_grip()


func _apply_grip() -> void:
	for w in _wheels:
		var vw := w as VehicleWheel3D
		vw.wheel_friction_slip = tyre_grip * _wet_grip() * _surface_grip * (rear_grip if vw.position.z < 0.0 else 1.0)


func gear_name() -> String:
	return "R" if gear == 0 else str(gear)


func _build_wheels() -> void:
	var tyre := MB.new()
	tyre.cylinder(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0.13, 0, 0)), WHEEL_R, WHEEL_R, 0.26, Color(0.02, 0.02, 0.02), 18)
	# diamond-cut alloy: rim disc plus five spokes
	tyre.cylinder(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0.14, 0, 0)), 0.24, 0.24, 0.02, Color(0.12, 0.12, 0.13), 16)
	for k in 5:
		var a := TAU * k / 5.0
		tyre.box(Transform3D(Basis(Vector3.RIGHT, a), Vector3(0.15, 0, 0) + Vector3(0, cos(a), sin(a)) * 0.12),
			Vector3(0.02, 0.2, 0.05), CHROME)
	tyre.cylinder(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0.155, 0, 0)), 0.05, 0.05, 0.02, CHROME, 10)
	var tyre_mesh := tyre.commit()
	var mat := MB.vertex_color_material(0.4)
	mat.metallic = 0.5
	for spec in [[0.8, 1.38, true], [-0.8, 1.38, true], [0.8, -1.38, false], [-0.8, -1.38, false]]:
		var w := VehicleWheel3D.new()
		w.position = Vector3(spec[0], 0.55, spec[1])
		w.use_as_traction = true                              # AWD
		w.use_as_steering = spec[2]
		w.wheel_radius = WHEEL_R
		w.wheel_rest_length = 0.2
		w.suspension_travel = 0.22
		w.suspension_stiffness = 30.0                          # soft, comfortable
		w.suspension_max_force = 32000.0
		w.damping_compression = 2.8
		w.damping_relaxation = 3.4
		w.wheel_friction_slip = 4.6
		w.wheel_roll_influence = 0.15                          # less body roll
		_wheels.append(w)
		var mi := MeshInstance3D.new()
		mi.mesh = tyre_mesh
		mi.material_override = mat
		if spec[0] < 0:
			mi.rotation.y = PI
		w.add_child(mi)
		add_child(w)


func _build_lights() -> void:
	for sx in [-0.72, 0.72]:
		var s := SpotLight3D.new()
		var lp: Vector3 = SPECS[vehicle].get("lamp", Vector3(0.72, 0.98, 2.3))
		if SPECS[vehicle].has("len"):
			lp = Vector3(float(SPECS[vehicle]["w"]) * 0.33, float(SPECS[vehicle]["h"]) * 0.42, float(SPECS[vehicle]["len"]) * 0.5 + 0.05)
		s.position = Vector3(signf(sx) * lp.x, lp.y, lp.z + 0.35)   # just ahead of the lens, clear of the bonnet
		s.rotation = Vector3(deg_to_rad(-4.0), PI, 0.0)
		s.light_color = Color(0.95, 0.97, 1.0)                 # LED projectors
		s.light_energy = 34.0                              # (18 hardly showed on dark asphalt: the user, 2026-12-26)
		s.spot_range = 110.0
		s.spot_angle = 30.0 if "--oldnight" in OS.get_cmdline_user_args() else 36.0   # (wide enough to light a bend's edges)
		s.spot_attenuation = 1.1
		s.spot_angle_attenuation = 1.6                     # bright centre, soft edge to the beam
		s.light_volumetric_fog_energy = 3.0                # the beam shows in night mist
		s.shadow_enabled = sx > 0.0                        # one shadowed lamp: trees, posts, walls throw shadows
		s.visible = false
		add_child(s)
		_headlights.append(s)
	# the low beam's spread: a short, wide fill under the main beams, lighting the road's edges, the kerb stones and the
	# inside of a bend close ahead (no shadow: cheap)
	var fill := SpotLight3D.new()
	var fp: Vector3 = SPECS[vehicle].get("lamp", Vector3(0.72, 0.98, 2.3))
	fill.position = Vector3(0.0, fp.y + 1.9, fp.z + 0.35)   # (cast from above the lamps: from their own height it only skims the road)
	fill.rotation = Vector3(deg_to_rad(-13.0), PI, 0.0)
	fill.light_color = Color(0.95, 0.97, 1.0)
	fill.light_energy = 26.0 if two_wheeler else 60.0
	fill.light_volumetric_fog_energy = 0.0             # (no glowing ball of mist in the air where it hangs)
	fill.spot_range = 58.0                             # (under 60: drive_fx.gd hangs a halo on the longer ones)
	fill.spot_angle = 48.0 if two_wheeler else 58.0
	fill.spot_attenuation = 1.0
	fill.spot_angle_attenuation = 1.4
	fill.shadow_enabled = false
	fill.visible = false
	if not "--oldnight" in OS.get_cmdline_user_args():
		add_child(fill)
		_headlights.append(fill)


func _build_audio() -> void:
	_road = AudioStreamPlayer.new()
	var rg := AudioStreamGenerator.new()
	rg.mix_rate = 22050.0
	rg.buffer_length = 0.12
	_road.stream = rg
	_road.volume_db = -14.0
	add_child(_road)
	for i in 2:
		var p := AudioStreamPlayer.new()
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = 22050.0
		gen.buffer_length = 0.12
		p.stream = gen
		p.volume_db = -19.0 if i == 0 else -10.0
		add_child(p)
		if i == 0:
			_engine = p
		else:
			_horn = p


# ----------------------------------------------------------------------------- driving
func _emitter(albedo: Color, glow: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.emission_enabled = true
	m.emission = glow
	m.emission_energy_multiplier = energy
	return m


## Brake, tail, reverse and indicator lamps, every frame. Indicators blink at 1.5 Hz and cancel
## themselves once a turn is done (the wheel back near centre after ~35° of heading change).
func _update_lamps(delta: float) -> void:
	var braking := _brk > 0.1 and gear != 0 or (gear == 0 and not manual and _thr > 0.1 and speed > 0.3)
	_tail_mat.emission_energy_multiplier = 6.0 if braking else (1.4 if lights_on and not engine_off else 0.3)
	_rev_mat.emission_energy_multiplier = 4.0 if gear == 0 and absf(speed) < 12.0 and (_brk > 0.05 or speed < -0.2) else 0.0
	if not autopilot:
		if Input.is_action_just_pressed("indicate_left"):
			indicator = 0 if indicator == 1 else 1
			_ind_yaw = global_rotation.y
		if Input.is_action_just_pressed("indicate_right"):
			indicator = 0 if indicator == -1 else -1
			_ind_yaw = global_rotation.y
		if Input.is_action_just_pressed("hazards"):
			indicator = 0 if indicator == 2 else 2
	if indicator == 1 or indicator == -1:
		var turned := absf(wrapf(global_rotation.y - _ind_yaw, -PI, PI))
		if turned > 0.6 and absf(_steer_in) < 0.12:
			indicator = 0
	_blink += delta
	var on := fmod(_blink, 0.66) < 0.36
	_ind_mats[0].emission_energy_multiplier = 5.0 if on and (indicator == 1 or indicator == 2) else 0.0
	_ind_mats[1].emission_energy_multiplier = 5.0 if on and (indicator == -1 or indicator == 2) else 0.0


func set_lights(on: bool) -> void:
	lights_on = on
	_beams()
	_cabin_glow_on()


## What the lamps throw: both of them; one broken in a crash (the front past 0.45), the other and the low beam's spread
## still lighting the road, weaker; none on a burnt-out one. (Both went out at 0.45 and he drove on in the dark with
## LIGHTS lit on the cluster: the user, 2026-12-26.)
func one_lamp() -> bool:
	return float(damage.get("front", 0.0)) >= 0.45


## His own vehicle on a render layer of its own (20), which its lamps leave out: they light the road ahead, never their
## own bonnet. The low beam's fill, hung above the lamps, had lit the bonnet and the dash as if a lamp stood over the
## car, a pale glare from his seat at night (the user, 2026-12-27, a driver's view "at least like this": the cabin
## dark, the road lit ahead). Everything else's lights reach it as before.
## Its cabin (and him in it) on another, 19, which the street lamps leave out too: they have no shadows, so their light
## came down through the roof and lit the dash tan under every lamp. Under a roof it's dark, as a real one is.
const OWN_LAYER := 1 << 19
const CABIN_LAYER := 1 << 18

func _own_layer() -> void:
	if "--oldownlight" in OS.get_cmdline_user_args():
		return
	for g in find_children("*", "GeometryInstance3D", true, false):
		if g is GPUParticles3D or g is CPUParticles3D:
			continue
		var inside := false
		var n: Node = g
		while n != null and n != self:
			var nm := String(n.name)
			if nm in ["Interior", "Cabin", "Rider", "CabinLining", "CabinRoof"] or nm.begins_with("MergedInside") or n == _rider:
				inside = true
				break
			n = n.get_parent()
		(g as VisualInstance3D).layers = CABIN_LAYER if inside and not two_wheeler else OWN_LAYER
	for l in _headlights:
		(l as Light3D).light_cull_mask = 0xFFFFF & ~(OWN_LAYER | CABIN_LAYER)


func _beams() -> void:
	var on := lights_on and not burnt and not engine_off
	if on and not _headlights.is_empty() and (_headlights[0] as Light3D).light_cull_mask & OWN_LAYER:
		_own_layer()
	for i in _headlights.size():
		var s := _headlights[i] as SpotLight3D
		s.visible = on and not (one_lamp() and i == 0)
	if _lamp_mat:
		_lamp_mat.emission_energy_multiplier = 0.0 if burnt else ((2.0 if one_lamp() else 5.0) if on else (0.6 if is_coupe else 2.5))


func honk() -> void:
	_horn_time = 0.45
	honked = true
	if not autopilot:
		last_honk_ms = Time.get_ticks_msec()


## 2.2 L diesel: 450 N·m across 1,600–2,800 rpm.
## This vehicle's engine, gearbox, brakes, drag and tyres, from its DRIVE profile. The vehicle body's own damping
## is switched off: the drag is the profile's (Godot's default damping had acted as a hidden brake).
func _set_drive(kind: String) -> void:
	var of: Array = DRIVE_OF.get(kind, ["diesel_suv", 1.0])
	drive_kind = of[0]
	var d: Dictionary = DRIVE[drive_kind]
	torque_mul = float(of[1])
	_curve = d["torque"]
	_cvt = d.get("cvt", [])
	_band = d.get("rpm_band", [3200.0, 7000.0])
	ratios = d.get("ratios", [1.0])
	final_drive = float(d["final"])
	reverse_ratio = float(d["reverse"])
	idle_rpm = float(d["idle"])
	redline = float(d["redline"])
	_up = d["up"]
	brake_full = float(d["brake_g"]) * 9.81 * mass / BRAKE_K * (2.0 if two_wheeler else 1.0)   # (two wheels share it, not four)
	cda = float(d["cda"])
	crr = float(d["crr"])
	tyre_grip = float(d["grip"])
	rear_grip = float(d.get("rear_grip", 1.0))
	wet_k = float(d.get("wet_k", 1.0))
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	rpm = idle_rpm
	_apply_grip()


func _torque(r: float) -> float:
	if _curve.is_empty():
		return 0.0
	if r <= _curve[0][0]:
		return _curve[0][1]
	for i in range(1, _curve.size()):
		if r <= _curve[i][0]:
			return lerpf(_curve[i - 1][1], _curve[i][1], (r - _curve[i - 1][0]) / (_curve[i][0] - _curve[i - 1][0]))
	return _curve[-1][1]


func _physics_process(delta: float) -> void:
	var _p0 := Time.get_ticks_usec()
	_physics_process_body(delta)
	if _fire_t >= 0.0 and not burnt:
		_fire_step(delta)
	Prof.add("car_physics", _p0)


## Pressed down into the road: the road (or land) is a skin, and a car whose floor has been forced through it stays
## under. Traffic can't be pushed back, so one pinned between it and a wall went down there (the user, 2026-12-26: "car
## gone inside"; tests/sink_test.gd). Fifteen times a second: is there ground inside the car, between its floor and its
## roof, at three or more of five places? Then up onto it, at once. --oldsink: as before.
var _oldsink := "--oldsink" in OS.get_cmdline_user_args()
var _rise_n := 0
func _rise() -> void:
	_rise_n += 1
	if _rise_n % 4 != 0 or freeze or global_basis.y.y < 0.6 or _oldsink:
		return
	var up := sunk_by()
	if up > 0.1:
		global_position.y += up + 0.04
		linear_velocity.y = maxf(linear_velocity.y, 0.0)
		angular_velocity *= 0.3
		print("RISE %.2f m, back up onto the road at %s" % [up, str(global_position.snapped(Vector3.ONE * 0.1))])


## How far the ground stands over the car's floor, inside its body (0: it's on it, as it should be).
func sunk_by() -> float:
	var box := AABB()
	for c in get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
			var sz: Vector3 = ((c as CollisionShape3D).shape as BoxShape3D).size
			var one := AABB((c as CollisionShape3D).position - sz * 0.5, sz)
			box = one if box.size == Vector3.ZERO else box.merge(one)
	if box.size == Vector3.ZERO:
		return 0.0
	var space := get_world_3d().direct_space_state
	var mid := box.get_center()
	var found := 0
	var most := 0.0
	for at in [Vector2.ZERO, Vector2(0.35, 0.35), Vector2(-0.35, 0.35), Vector2(0.35, -0.35), Vector2(-0.35, -0.35)]:
		var x: float = mid.x + at.x * box.size.x
		var z: float = mid.z + at.y * box.size.z
		var floor_at := to_global(Vector3(x, box.position.y, z))
		var q := PhysicsRayQueryParameters3D.create(to_global(Vector3(x, box.end.y - 0.05, z)), floor_at, collision_mask, [get_rid()])
		var hit := space.intersect_ray(q)
		if hit.is_empty() or (hit["normal"] as Vector3).y < 0.7:
			continue
		var o = hit["collider"]
		if o is AnimatableBody3D or o is RigidBody3D or o is CollisionObject3D and (o as CollisionObject3D).get_shape_owners().is_empty():
			continue                                          # (a vehicle's bonnet, moving or parked, isn't ground)
		found += 1
		most = maxf(most, float((hit["position"] as Vector3).y) - floor_at.y)
	return most if found >= 3 else 0.0


func _physics_process_body(delta: float) -> void:
	speed = linear_velocity.dot(forward())
	if not two_wheeler:
		_rise()
	_feel_t -= delta
	if _feel_t <= 0.0:                                  # the road under it: the city's collision says what it is
		_feel_t = 0.1
		var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.6, global_position + Vector3.DOWN * 1.2)
		q.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty() and hit["collider"] is CollisionObject3D and not (hit["collider"] as CollisionObject3D).get_shape_owners().is_empty():
			var co := hit["collider"] as CollisionObject3D          # (a server-made body, parked vehicles: no owners to ask)
			var owner_id := co.shape_find_owner(int(hit["shape"]))
			var sn = co.shape_owner_get_owner(owner_id) if owner_id >= 0 else null
			if sn is Node and (sn as Node).has_meta("surface"):
				# (stage 3: where it is, forest or a water bed; and wet ground is mud to tyres too)
				var wet01 := clampf((1.0 - _weather_grip) / 0.28, 0.0, 1.0)
				set_surface(Surfaces.tyre_kind(Surfaces.at(str((sn as Node).get_meta("surface")), hit["position"]), wet01))
	var target_steer := in_steer
	if not autopilot:
		in_throttle = Input.get_action_strength("accelerate")
		in_brake = Input.get_action_strength("brake")
		target_steer = Input.get_axis("steer_right", "steer_left")
		in_handbrake = Input.is_action_pressed("handbrake")
		if doze:                                    # (asleep a moment: his hands do nothing, the foot stays down)
			target_steer = doze_steer
			in_throttle = _thr
			in_brake = 0.0
			in_handbrake = false
		in_throttle = minf(in_throttle, throttle_cap)
		if cap_kmh > 0.0 and absf(speed) * 3.6 > cap_kmh:
			in_throttle = 0.0
		# Euro Truck-style: pedals and steering ramp instead of snapping
		_thr = move_toward(_thr, in_throttle, delta * (1.0 if in_throttle > _thr else 3.0))
		_brk = move_toward(_brk, in_brake, delta * (2.2 if in_brake > _brk else 5.0))
		var turning_in := absf(target_steer) > absf(_steer_in) and signf(target_steer) == signf(_steer_in)
		# gentle in (slower still at speed), quicker back to centre
		var calm := lerpf(1.0, 0.55, smoothstep(5.0, 25.0, absf(speed)))
		var rate := (0.6 * steer_sens * calm) if (turning_in or _steer_in == 0.0) else 1.8
		if not two_wheeler:
			# a car's wheel turns as fast as hands turn it: at 60 km/h the two-wheelers' gentle ramp took over three
			# seconds to full, and a car in traffic went straight on into what it was steered round (the user,
			# 2026-12-25). Quicker still back to straight and across to the other side.
			# (the slider scales it by its square root: at 1.0 the wheel had gone to full lock in a third of a second,
			#  twitchy in town, the user 2026-12-27; now about 0.55 s, and slower still as the speed comes up)
			rate = CAR_STEER_IN * sqrt(steer_sens / 0.7) * lerpf(1.0, 0.55, smoothstep(6.0, 28.0, absf(speed))) if turning_in or _steer_in == 0.0 else CAR_STEER_BACK
		_steer_in = move_toward(_steer_in, target_steer, rate * delta)
	else:
		_thr = in_throttle
		_brk = in_brake
		_steer_in = target_steer
	_shift_timer -= delta
	if not manual:
		if _brk > 0.05 and speed < 0.4 and gear != 0 and reverse_ratio > 0.0:   # (a two-wheeler has no reverse)
			_rev_hold += delta                          # stopped, the brake held a moment, and then into reverse: it
			if _rev_hold >= REVERSE_HOLD or autopilot:  #  came on the instant he stopped and rolled him back (the user,
				gear = 0                                #  2026-12-26: "i need little more time to take reverse")
		elif _thr > 0.05 and gear == 0 and speed > -0.4:
			gear = 1
		if _brk <= 0.05 or speed >= 0.4 or gear == 0:
			_rev_hold = 0.0
	var wheel_rpm := absf(speed) / (TAU * wheel_r) * 60.0
	var pedal := _brk if (gear == 0 and not manual) else _thr
	var ratio: float
	if not _cvt.is_empty():                             # a CVT: the engine held in its band, the ratio sliding
		gear = 0 if gear == 0 else 1
		var want := lerpf(float(_band[0]), float(_band[1]), pedal)
		ratio = clampf(want / maxf(wheel_rpm, 1.0), float(_cvt[1]), float(_cvt[0])) if gear != 0 else float(_cvt[0])
		rpm = maxf(wheel_rpm * ratio, lerpf(idle_rpm, want, pedal))   # (below the band the clutch slips)
	else:
		ratio = reverse_ratio if gear == 0 else ratios[gear - 1]
		rpm = maxf(wheel_rpm * ratio * final_drive, lerpf(idle_rpm, idle_rpm * 2.0, pedal) if absf(speed) < 2.5 else idle_rpm)
	rpm = minf(rpm, redline + 150.0)
	if not manual and _cvt.is_empty() and gear >= 1 and _shift_timer <= 0.0:
		var up_at := lerpf(float(_up[0]), float(_up[1]), _thr)
		if rpm > up_at and gear < ratios.size():
			gear += 1
			_shift_timer = 0.25
		elif rpm < maxf(idle_rpm * 1.45, float(_up[0]) * 0.55) and gear > 1:
			gear -= 1
			_shift_timer = 0.25
		elif _thr > 0.9 and gear > 1 and rpm < up_at * 0.64 and ratios[gear - 2] / ratios[gear - 1] * rpm < up_at - 500.0:
			gear -= 1                                   # kickdown: floor it and it drops a gear (only to a gear it
			_shift_timer = 0.2                          #  won't leave again at once: no hunting between two)
	if out_of_fuel:
		pedal = 0.0
	elif _shift_timer > 0.0:
		pedal *= 0.25                                   # a torque dip while the box shifts, not a dead stop
	var dir := -1.0 if gear == 0 else 1.0
	var drive_force := 0.0
	if rpm < redline and absf(speed) < top_speed:
		drive_force = _torque(rpm) * torque_mul * ratio * (1.0 if not _cvt.is_empty() else final_drive) / wheel_r * 0.88 * pedal * dir
	var br := 0.0
	if gear != 0 and _brk > 0.05 and not (manual and gear == 0):
		br = _brk * brake_full
	if gear == 0 and not manual and _thr > 0.05:
		br = _thr * brake_full
	if pedal < 0.05:                                    # engine braking, off the throttle
		br = maxf(br, (0.5 + rpm / redline * 2.4) * mass / 1500.0)
	if in_handbrake:
		br = brake_full * 1.2
	# a two-wheeler has no reverse gear: held on the brake at a stop, he walks it back with his feet, slowly (the
	# user, 2026-12-19: it wouldn't reverse)
	if two_wheeler and not manual and _brk > 0.3 and _thr < 0.05 and speed < 0.3 and not in_handbrake:
		_paddle_t += delta
		if _paddle_t > 0.35:
			br = 0.0
			drive_force = -mass * 1.6 if speed > -1.0 else 0.0
	else:
		_paddle_t = 0.0
		if two_wheeler and pedal > 0.3 and gear != 0 and not engine_off and torque_mul > 0.001 and not out_of_fuel:
			drive_force += mass * feet_push * (1.0 - smoothstep(0.6, 1.6, absf(speed)))   # (pulling away: his feet push too, up
			                                                                      #  a road's edge an old engine can't alone)
	# the road's grip caps what the tyres can do (VehicleWheel3D's friction doesn't limit the brakes or the drive by
	# itself): about 1 g on dry tarmac, 0.7 wet, less off the road. Braking past it is lost, as ABS loses it (he
	# keeps steering), and the tyres squeal; the drive past it spins them.
	var mu := _wet_grip() * _surface_grip
	var cap := mu * 9.81 * mass / BRAKE_K * (2.0 if two_wheeler else 1.0)
	var over := 0.0
	if br > cap and not in_handbrake:
		over = (br - cap) / maxf(br, 0.001)
		br = cap
	var drive_cap := mu * 9.81 * mass
	if absf(drive_force) > drive_cap:
		over = maxf(over, (absf(drive_force) - drive_cap) / absf(drive_force))
		drive_force = signf(drive_force) * drive_cap
	# tyre slip (VehicleWheel3D skid info: 1 = gripping, 0 = sliding)
	var grip := 1.0
	var on_ground := false
	for w in _wheels:
		if (w as VehicleWheel3D).is_in_contact():
			on_ground = true
			grip = minf(grip, (w as VehicleWheel3D).get_skidinfo())
	slip = move_toward(slip, maxf(clampf((0.75 - grip) / 0.6, 0.0, 1.0), over * 2.0) if on_ground and absf(speed) > 2.0 else 0.0, delta * 6.0)
	# ABS: when the wheels lock under braking, pulse the brakes (about 12 times a second)
	_abs_t += delta
	if br > brake_full * 0.3 and grip < 0.45 and absf(speed) > 3.0 and not in_handbrake:
		br *= 0.35 if fmod(_abs_t, 0.083) < 0.04 else 1.0
	# traction control: wheelspin from a standstill eases the throttle
	if pedal > 0.3 and grip < 0.5 and absf(speed) < 14.0:
		drive_force *= 0.55
	var driven := 0                                     # (split between the driven wheels: two on a scooter)
	for w in _wheels:
		if (w as VehicleWheel3D).use_as_traction:
			driven += 1
	engine_force = drive_force / float(maxi(driven, 1)) * FWD
	brake = br
	if in_handbrake and not two_wheeler:                # the handbrake holds the rear wheels only, and locked they
		for w in _wheels:                               #  slide sideways too: the tail can come round
			var vw := w as VehicleWheel3D
			vw.brake = brake_full * 1.6 if vw.position.z < 0.0 else _brk * brake_full
			if vw.position.z < 0.0 and absf(speed) > 3.0:
				vw.wheel_friction_slip = 0.35 * _wet_grip() * _surface_grip     # (locked: a fixed low grip, not a share of a grippy tyre)
		_hb_on = true
	elif _hb_on:                                         # (let go: the rear tyres find their grip again over 0.7 s: all
		_hb_t -= delta                                   #  at once, sideways, it threw the car round and up on two wheels)
		_hb_on = _hb_t > 0.0
		_apply_grip()
		if _hb_on:
			for w in _wheels:
				var rw := w as VehicleWheel3D
				if rw.position.z < 0.0:
					rw.wheel_friction_slip = lerpf(rw.wheel_friction_slip, 0.35 * _wet_grip() * _surface_grip, sqrt(clampf(_hb_t / 0.7, 0.0, 1.0)))
	if two_wheeler:
		_balance(delta, on_ground)
	elif on_ground:
		# anti-roll bars: the body leans into a corner but settles, it doesn't wallow
		var fwd_axis := forward()
		var roll := asin(clampf(global_transform.basis.x.y, -1.0, 1.0))
		var roll_rate := angular_velocity.dot(fwd_axis)
		apply_torque(-fwd_axis * (roll * mass * 5.5 + roll_rate * mass * 0.8))
		# held to the line its front wheels ask for, as stability control does it: this car's own wheelbase, no more
		# turn than the tyres hold, its real inertia; off with the handbrake
		var up_axis := global_transform.basis.y
		var yaw_rate := angular_velocity.dot(up_axis)
		if in_handbrake:                                # (the tail comes round, but as a slide, not a top's spin)
			_hb_t = 0.7
			if absf(yaw_rate) > 1.0:
				_turn_by(up_axis * (signf(yaw_rate) - yaw_rate) * minf(9.0 * delta, 1.0))
		elif absf(speed) > 3.0:
			var hold := float(DRIVE.get(drive_kind, {}).get("lat_g", 0.8)) * mu * 9.81 / absf(speed)
			var expect := clampf(speed * tan(steering) / _wheelbase(), -hold, hold)
			_turn_by(up_axis * (expect - yaw_rate) * minf(CAR_YAW * smoothstep(3.0, 9.0, absf(speed)) * delta, 1.0))
	# bumps: vertical shock, for the camera and the suspension thud
	var vy := linear_velocity.y
	jolt = absf(vy - _vy_prev) / maxf(delta, 0.001)
	_vy_prev = vy
	if jolt > 18.0:
		_thud = minf(1.0, _thud + jolt / 80.0)
	var v := linear_velocity.length()
	if v > 0.3:
		# rolling resistance and air drag, this vehicle's own (and more of it off the tarmac)
		apply_central_force(-linear_velocity / v * (crr * mass * 9.81 + 0.6 * cda * v * v + _surface_drag * mass / 1500.0 * minf(v, 12.0)))
	_through_water(delta, v)
	# speed-sensitive steering: full lock at a crawl, a few degrees at highway speed
	# full lock only at a crawl (hairpins, parking); it falls away quickly once you're moving
	var s := smoothstep(0.0, 18.0, absf(speed))
	# (s^0.75: at 40 km/h about 10.5° of lock, enough for a car to use its ~0.8 g; sqrt(s) had held it to 8°, 0.67 g,
	#  under what the tyres hold; the highway end is unchanged)
	var lock := deg_to_rad(float(SPECS[vehicle]["steer_max"])) if SPECS[vehicle].has("steer_max") else MAX_STEER
	var max_s := lerpf(lock, HIGH_SPEED_STEER, pow(s, 0.75)) * (lerpf(1.0, steer_sens, s) if not autopilot else 1.0)
	var lat_g := float(DRIVE.get(drive_kind, {}).get("lat_g", 0.0)) if not two_wheeler else 0.0
	if lat_g > 0.0 and _wheels.size() >= 2:              # (a car: its full lock, but no further than the tyres hold)
		max_s = minf(lock, atan(_wheelbase() * lat_g * CAR_LAT * _wet_grip() * _surface_grip * 9.81 / maxf(speed * speed, 1.0)))
	if two_wheeler and _wheels.size() >= 2:              # (a rider's bars ask no more turn than the tyres hold: ~0.95 g)
		var wb := maxf(absf((_wheels[0] as Node3D).position.z - (_wheels[_wheels.size() - 1] as Node3D).position.z), 0.8)
		var gg := float(SPECS[vehicle].get("grip_g", 0.95))   # (small scooter tyres hold less than a motorcycle's)
		max_s = minf(max_s, atan(wb * gg * _wet_grip() * _surface_grip * 9.81 / maxf(speed * speed, 1.0)))
	steering = move_toward(steering, _steer_in * max_s, delta * (1.0 if not autopilot else 2.5))


## A nudge of exactly that much turning (rad/s), whatever the body's inertia.
func _turn_by(dw: Vector3) -> void:
	var body := PhysicsServer3D.body_get_direct_state(get_rid())
	if body:
		apply_torque_impulse(body.inverse_inertia_tensor.inverse() * dw)


func _wheelbase() -> float:
	if _wheels.size() < 2:
		return 2.6
	if _wb <= 0.0:                                       # (furthest front to furthest back: a bus's wheels are in no order)
		var lo := INF
		var hi := -INF
		for w in _wheels:
			lo = minf(lo, (w as Node3D).position.z)
			hi = maxf(hi, (w as Node3D).position.z)
		_wb = maxf(hi - lo, 1.0)
	return _wb


## A crash is a change of velocity no brake makes (over 3 m/s in one step) while touching something that isn't the
## road: the hardest contact says which side took it.
## After a crash into something that can't take momentum itself (the traffic, moved by script): this body keeps
## its share, `along` m/s in the direction `n`, as if the two had moved off together.
func share_momentum(n: Vector3, along: float) -> void:
	_share = Vector4(n.x, n.y, n.z, along)


## Through water (the world-physics brief, stage 1; scripts/physics/water_physics.gd): the depth over each wheel's
## contact; the water pushing back on what's under it, ½·ρ·Cd·(width × depth)·v² (water is heavy: half a metre of it at
## a walk stops a car within a few lengths); over the vehicle's wading depth (a scooter's 0.22 m, a car's 0.3, the SUV's
## 0.45, a bus's or lorry's 0.6) the engine takes in water and stops, and turns over again a few seconds after it's
## out; spray thrown from the wheels moving through it. Not afloat: a road vehicle doesn't swim (the brief), so deep
## water is a wall of drag and a dead engine, not a boat. Approximations: no water filling the cabin, no current.
var water_depth := 0.0                  # (deepest over a wheel's contact, m)
var water_stalled := false
var _dry_t := 0.0
var _spray_t := 0.0
var _mud_held := false
var _dry_pos := Vector3.INF                         # (the last place it stood out of the water: pushed back to it)
var _push_to := Vector3.INF
var push_hold := false                              # (testing: pushing without the keys)
var _push_clear := 0.0
var _bank_held := false
var _held_wheels: Array = []
var _bank_brake := false


func wading_depth() -> float:
	if two_wheeler:
		return 0.22
	if mass > 4000.0:
		return 0.6
	return 0.45 if vehicle == "luxury_suv" else 0.3


func _through_water(delta: float, v: float) -> void:
	if _bank_brake:
		if in_throttle > 0.15 or in_brake > 0.15:
			_bank_brake = false
		else:
			brake = maxf(brake, brake_full * 1.5)
	var deepest := 0.0
	var width := 0.0
	for wi in _wheels.size():
		var vw := _wheels[wi] as VehicleWheel3D
		# (frozen, pushed: the physics keeps setting the wheels where they were; where they sat on it when it stopped)
		var wp := (global_transform * (_held_wheels[wi] as Vector3)) if freeze and wi < _held_wheels.size() else vw.global_position
		var d := WaterPhysics.submerged(wp - Vector3.UP * vw.wheel_radius)
		if d > 0.0:
			deepest = maxf(deepest, d)
			width += 0.5 if two_wheeler else 0.45                 # (each wheel's share of what meets the water)
	water_depth = deepest
	# (a film of water and speed: the tyres can't push it out of the way fast enough; deeper than a tyre's tread
	#  can clear, at over ~45 km/h; a deep flood drags the car down instead of floating its tyres)
	var aq_t := 0.0
	if deepest > 0.008 and deepest < 0.3 and v > 12.5:
		aq_t = clampf((v - 12.5) / 9.0, 0.0, 1.0) * clampf(deepest / 0.04, 0.0, 1.0)
	aqua = maxf(aq_t, move_toward(aqua, 0.0, delta * 2.5))
	_aqua_grip()
	if _mud_held:                                        # (drowned and stuck: W or S and he pushes it back out the
		if _push_out(delta):                             #  way it came, at a walking pace)
			return
	if deepest <= 0.01:
		if _mud_held:                                    # (out of it: towed, or put elsewhere by the story)
			_mud_held = false
			_bank_held = true
		if not _bank_held:
			_dry_pos = global_position
		if water_stalled:
			_dry_t += delta
			if _dry_t > 4.0:                                     # (out, dried a little: it turns over again)
				water_stalled = false
				print("VEHICLE %s: the engine turns over again" % vehicle)
		if _bank_held and not water_stalled:
			_bank_held = false
			_bank_brake = true                           # (on the brake, not rolling back in, till he rides off)
			freeze = false
			linear_velocity = Vector3.ZERO
		return
	_dry_t = 0.0
	var wet_front := width * minf(deepest, 0.9)                  # (m²: the wheels and the underside in the water)
	if v > 0.2:
		# (quadratic: the water pushed aside; linear: a body deep in it, its weight half carried, barely rolling: a
		#  car run into a pond stops in the shallows, it doesn't creep on down the bed)
		apply_central_force(-linear_velocity / v * (0.5 * WaterPhysics.WATER_DENSITY * 0.8 * wet_front * v * v + mass * 1.4 * minf(deepest, 1.5) * v))
	if deepest > wading_depth() and not water_stalled:
		water_stalled = true
		print("VEHICLE %s: water in the engine at %.2f m: stalled" % [vehicle, deepest])
	if water_stalled:
		engine_force = 0.0
		if deepest > wading_depth() and not "--oldwade" in OS.get_cmdline_user_args():
			brake = maxf(brake, brake_full * 1.3)     # (drowned in the mud of the bed: it stays where it stopped, not
			if v < 1.5 and not _mud_held:                # (stopped: held, sunk in the mud; out of the water, it's free)
				_mud_held = true
				_held_wheels = []
				for w2 in _wheels:
					_held_wheels.append(to_local((w2 as Node3D).global_position))
				linear_velocity = Vector3.ZERO
				angular_velocity = Vector3.ZERO
				set_deferred("freeze", true)
				var sc := get_tree().current_scene if is_inside_tree() else null
				if sc and "hud" in sc and sc.hud and sc.hud.has_method("warn") and not autopilot:
					sc.hud.warn("Engine's drowned · hold W or S to push it out of the water", 6.0)
	_spray_t -= delta                                #  rolling on down the slope till it's two metres under)
	if v > 2.0 and _spray_t <= 0.0 and is_inside_tree():         # (spray from the wheels, more the faster)
		_spray_t = 0.22
		for w in _wheels:
			var vw2 := w as VehicleWheel3D
			var top := WaterPhysics.surface_at(vw2.global_position)
			if not is_nan(top):
				Splash.burst(get_parent(), Vector3(vw2.global_position.x, top, vw2.global_position.z), clampf(v / 12.0, 0.2, 1.0))


## Drowned in a pond: with W or S held, it goes back to the last dry place it stood, at a walking pace (he's
## pushing it), along the ground; true while it's on its way, then it's let go and the engine dries out.
func _push_out(delta: float) -> bool:
	if _dry_pos == Vector3.INF or (absf(in_throttle) < 0.3 and in_brake < 0.3 and not push_hold):
		return false
	var sc := get_tree().current_scene
	var st = sc.get("streamer") if sc else null
	if _push_to == Vector3.INF:                          # (to the last dry place and 2.5 m on, up the bank)
		var back := _dry_pos - global_position
		back.y = 0.0
		_push_to = _dry_pos + (back.normalized() * 2.5 if back.length() > 0.05 else Vector3.ZERO)
		var g0: float = st.height_at(global_position.x, global_position.z) if st else NAN
		_push_clear = 0.0 if is_nan(g0) else global_position.y - g0
	var to := _push_to - global_position
	to.y = 0.0
	if to.length() < 0.3:
		_push_to = Vector3.INF                           # (on the bank: it stands there, held, till the engine's dried
		_mud_held = false                                #  out and turns over; let go now it rolled straight back in)
		_bank_held = true
		return false
	var p := global_position + to.normalized() * minf(1.1 * delta, to.length())
	var g: float = st.height_at(p.x, p.z) if st else NAN
	if not is_nan(g):
		p.y = g + _push_clear
	var f := forward()                                   # (he turns it round as he pushes: nose up the bank)
	f.y = 0.0
	if f.length() > 0.1:
		var turn := clampf(f.normalized().signed_angle_to(to.normalized(), Vector3.UP), -1.6 * delta, 1.6 * delta)
		global_basis = Basis(Vector3.UP, turn) * global_basis
	global_position = p
	return true


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _share != Vector4.ZERO:
		var n := Vector3(_share.x, _share.y, _share.z)
		state.linear_velocity += n * (_share.w - state.linear_velocity.dot(n))
		_share = Vector4.ZERO
		_v_prev = state.linear_velocity
		return
	var dv := state.linear_velocity - _v_prev
	var before := _v_prev
	_v_prev = state.linear_velocity
	if dv.length() < 3.0:
		_thing_hit(state, before)
		return
	var best := -1
	var most := 0.0
	for i in state.get_contact_count():
		var n := state.get_contact_local_normal(i)
		if n.y > 0.6:                                    # (the ground under it)
			continue
		var imp := state.get_contact_impulse(i).length()
		if imp > most:
			most = imp
			best = i
	if best < 0:
		return
	var ln := global_basis.inverse() * state.get_contact_local_normal(best)   # (pushed this way: the hit came from the other)
	var zone := "front" if ln.z < -0.5 else ("rear" if ln.z > 0.5 else ("left" if ln.x < 0.0 else "right"))
	var severity := clampf((dv.length() - 3.0) / 12.0, 0.05, 1.0)
	last_dv = dv.length()                                 # (the hit itself, m/s: hospital.gd asks if it could kill)
	hit_velocity = before
	hit_normal = state.get_contact_local_normal(best)
	hit_point = state.get_contact_local_position(best)
	hit_collider = state.get_contact_collider_object(best)
	hit_shape = state.get_contact_collider_shape(best)
	_hit(zone, severity, state.get_contact_collider_object(best))


## A loose thing struck (a movable: physics_profiles.gd's crate, drum, gas cylinder, rice sack): what marks a panel is
## the blow on it, not the whole car's change of speed (a 50 kg sack at 30 km/h barely slows a sedan, ~9 %, but its
## ~450 N·s on the bumper would crack it; a bottle's ~5 N·s wouldn't). Over ~120 N·s on one contact: a light hit,
## scaled by the impulse; each thing once in half a second (its contact lasts a few ticks).
var _thing_hit_at := {}                 # collider id → the time it last marked us (ms)
func _thing_hit(state: PhysicsDirectBodyState3D, before: Vector3) -> void:
	for i in state.get_contact_count():
		var o := state.get_contact_collider_object(i)
		if not (o is RigidBody3D) or o is VehicleBody3D or not (o as Node).has_meta("movable"):
			continue
		var n := state.get_contact_local_normal(i)
		if n.y > 0.6:
			continue
		var imp := state.get_contact_impulse(i).length()
		if imp < 120.0:
			continue
		var now := Time.get_ticks_msec()
		var id := (o as Object).get_instance_id()
		if now - int(_thing_hit_at.get(id, -1000)) < 500:
			continue
		_thing_hit_at[id] = now
		var ln := global_basis.inverse() * n
		var zone := "front" if ln.z < -0.5 else ("rear" if ln.z > 0.5 else ("left" if ln.x < 0.0 else "right"))
		hit_velocity = before
		hit_normal = n
		hit_point = state.get_contact_local_position(i)
		hit_collider = o
		hit_shape = state.get_contact_collider_shape(i)
		_hit(zone, clampf((imp - 120.0) / 1800.0, 0.05, 0.35), o)   # (a thing, however heavy, isn't a wall)
		return


## The wheels: burnt-out takes their tyres too (the rest of the time they're left as they are).
func _wheels_keep_for(st: int) -> Array:
	return [] if st == 5 else _wheels


func _hit(zone: String, severity: float, other: Object) -> void:
	var again := Time.get_ticks_msec() - _hit_ms > 2500      # (not the same crash's next contact)
	_hit_ms = Time.get_ticks_msec()
	if damage_stage >= 4 and severity > 0.45 and again and _fire_t < 0.0 and not burnt and not two_wheeler:
		_fire_t = 0.0                                      # (a wreck hit hard again: it catches fire)
		print("DAMAGE fire")
	damage[zone] = minf(1.0, float(damage[zone]) + severity * 0.6)
	_crash = maxf(_crash, 0.4 + severity * 0.6)
	jolt = maxf(jolt, 30.0 + severity * 90.0)          # (the camera feels it)
	_apply_damage()
	print("CRASH %s %.2f (front %.2f rear %.2f left %.2f right %.2f) into %s" % [zone, severity, damage["front"], damage["rear"], damage["left"], damage["right"],
		str((other as Node).name) if other is Node else "?"])
	if hit_point != Vector3.ZERO:
		# the dent: centred where the panels are (a wall's contact can be at the floor's edge), as wide and deep
		# as the hit was hard: a 50 km/h crash crumples the whole nose by a hand's width or more
		var lp := to_local(hit_point)
		var sp: Dictionary = SPECS.get(vehicle, {})
		lp.y = clampf(lp.y, 0.45, float(sp.get("h", 1.5)) * 0.45)
		if zone == "front" or zone == "rear":                   # (square on: towards the middle of the nose)
			lp.x *= 0.5
		else:
			lp.z *= 0.6
		var skip: Array = _wheels + _cab_parts + [_rider]
		var n := Dents.dent(self, to_global(lp), hit_normal, (0.45 + severity * 0.75) * (0.4 if two_wheeler else 1.0),
			(0.04 + severity * 0.26) * (0.4 if two_wheeler else 1.0), _dents, skip)   # (a bike's parts are small)
		print("DENT %d vertices, %d meshes, at %s local" % [n, _dents.size(), str(lp.snapped(Vector3.ONE * 0.01))])
	impacted.emit(zone, severity, other)


## What the damage shows and does: broken headlights, a cracked windscreen, a pull, a limping engine.
func _apply_damage() -> void:
	var front: float = damage["front"]
	if front >= 0.45 or burnt:
		_beams()
	var st := DamageStages.stage_of(damage, burnt)          # (scuffed … wrecked, burnt-out: damage_stages.gd)
	if st != damage_stage:
		damage_stage = st
		if _glass and st >= 3 and _glass.material_override != null:   # (the stages' own glass shows: not an override)
			_glass_mat = _glass.material_override
			_glass.material_override = null
		DamageStages.apply(self, st, _stage_keep, _wheels_keep_for(st) + _cab_parts + [_rider, find_child("Cabin", false, false),
				find_child("Interior", true, false)] + find_children("MergedInside*", "MeshInstance3D", true, false))   # (never the cabin: scratches are for the outside)
		print("DAMAGE stage %d (%s)" % [st, DamageStages.STAGE_NAMES[st]])
	# (no pull on the steering from a bent front: at speed it was more than full opposite lock could hold, 120 m off
	#  his line in 20 s with nothing pressed; the user, 2026-12-19 and 2026-12-25: "the car goes out of control")
	var total: float = damage["front"] + damage["rear"] + damage["left"] + damage["right"]
	torque_mul = float(DRIVE_OF.get(vehicle, ["", 1.0])[1]) * (0.6 if total > 2.5 else 1.0) * (0.0 if burnt or _fire_t >= 0.0 else 1.0)   # (on fire or burnt out: dead, another knock doesn't start it again)


## Mended (a garage, a new day's car): no damage, the lamps and the glass as they were.
func repair() -> void:
	for k in damage:
		damage[k] = 0.0
	torque_mul = float(DRIVE_OF.get(vehicle, ["", 1.0])[1])
	Dents.mend(_dents)
	burnt = false
	_fire_t = -1.0
	damage_stage = 0
	DamageStages.apply(self, 0, _stage_keep)
	if _smoke:
		_smoke.emitting = false
	if _glass_mat and _glass:
		_glass.material_override = _glass_mat
	_glass_mat = null
	if _lamp_mat:
		set_lights(lights_on)


## A two-wheeler kept up and leaned as a rider does it: the lean a turn needs (tan = v·yaw-rate / g, into the turn),
## held by a torque about its length (a spring to the target, a damper on the rate); at a crawl it is held upright
## (his feet), and never past 45°. The rider is part of the body, so he leans with it.
func _balance(delta: float, on_ground: bool) -> void:
	var fwd_axis := forward()
	lean = asin(clampf(global_basis.x.y, -1.0, 1.0))
	var rate := angular_velocity.dot(fwd_axis)
	var yaw_rate := angular_velocity.dot(Vector3.UP)
	var v := absf(speed)
	var want := -atan(v * yaw_rate / 9.81) * smoothstep(1.0, 4.0, v)
	lean_target = lerp_angle(lean_target, clampf(want, -0.78, 0.78), 1.0 - exp(-delta * 8.0))
	# (a critically damped spring on the roll rate: a plain torque, against these light bodies' tiny shape-made
	#  inertia, overshot and threw them over)
	var w0 := lerpf(22.0, 16.0, smoothstep(1.0, 6.0, v))          # (stiffer at a crawl: his feet)
	if not on_ground:
		w0 *= 0.3
		_lean_i = 0.0
	var err := lean - lean_target
	_lean_i = clampf(_lean_i + err * delta, -0.3, 0.3)
	var accel := -(w0 * w0 * err + 2.0 * w0 * rate + w0 * w0 * 2.0 * _lean_i)
	# its line: a bike's steering geometry (trail) keeps it on the line the bars ask for (yaw rate = v·tan(steer) /
	# wheelbase); without it, it wandered off a straight road and weaved
	var wb := 1.25
	if _wheels.size() >= 2:
		wb = maxf(absf((_wheels[0] as Node3D).position.z - (_wheels[_wheels.size() - 1] as Node3D).position.z), 0.8)
	var yaw_want := speed * tan(steering) / wb
	var grip_turn := _wet_grip() * _surface_grip * 9.81 / maxf(v, 1.0)   # (no more turn than the tyres hold: ~1 g dry)
	yaw_want = clampf(yaw_want, -grip_turn, grip_turn)
	var yaw_acc := (yaw_want - yaw_rate) * 8.0 * smoothstep(0.5, 2.5, v) if on_ground else 0.0
	var st := PhysicsServer3D.body_get_direct_state(get_rid())   # (a nudge of exactly that much roll and yaw rate,
	if st:                                                        #  whatever the body's inertia; setting the velocity
		var inertia := st.inverse_inertia_tensor.inverse()        #  itself froze the body's turning under Jolt)
		apply_torque_impulse(inertia * ((fwd_axis * accel + Vector3.UP * yaw_acc) * delta))


func _process(delta: float) -> void:
	var _p0 := Time.get_ticks_usec()
	_process_body(delta)
	Prof.add("car_process", _p0)


func _process_body(delta: float) -> void:
	honked = false
	_bag_place()
	if not autopilot and Input.is_action_just_pressed("horn"):
		honk()
	if not autopilot and Input.is_action_just_pressed("headlights"):
		set_lights(not lights_on)
	if not autopilot and Input.is_action_just_pressed("toggle_manual"):
		manual = not manual
		if gear == 0:
			gear = 1
	if manual and not autopilot and _shift_timer <= 0.0:
		if Input.is_action_just_pressed("shift_up") and gear < ratios.size():
			gear += 1
			_shift_timer = 0.3
		elif Input.is_action_just_pressed("shift_down") and (gear > 1 or absf(speed) < 1.0):
			gear -= 1
			_shift_timer = 0.3
	_steering_wheel.basis = _steer_base * Basis(_steer_axis, -steering * float(SPECS[vehicle].get("steer_ratio", 7.5)))
	_turn_needles()
	if _bars:                                            # the handlebar turns as the front wheel does
		_bars.basis = Basis(_bar_axis, steering)
	if _rik and is_instance_valid(_rik):
		if two_wheeler:
			_ride_pose(delta)
		else:                                            # (in a car's seat: his hands on the rim, feet on the pedals)
			var fwd := global_basis.z.normalized()
			_rik.forward = fwd
			_rik.up = global_basis.y.normalized()
			_rik.lean = 0.0
			_rik.foot_down = 0.0
			_rik.look = clampf(steering * 1.2, -0.4, 0.4)
			_rik.recline = 0.2
			_rik.wheel = _steering_wheel                   # (the hands on its rim, closed round it: rider_ik.gd _hand)
			_rik.wheel_turn = -steering * float(SPECS[vehicle].get("steer_ratio", 7.5))
	_screen_speed.text = "%d" % roundi(absf(speed) * 3.6)
	_screen_info.text = "km/h\n%s   %s rpm" % [("M" + gear_name()) if manual else ("D" + gear_name() if gear > 0 else "R"),
		str(roundi(rpm / 50.0) * 50)]
	if cockpit:
		_mirror_cam.global_transform = Transform3D(Basis.looking_at(-forward(), Vector3.UP),
			global_transform * Vector3(-0.02, 1.62, 0.2))
		_mirror_t -= delta
		if _mirror_t <= 0.0:
			_mirror_t = MIRROR_EVERY
			_mirror_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_update_lamps(delta)
	if kit:
		kit.wiping = wiping
		kit.update(delta, night, fuel_frac)
	if _cluster_ui:
		_cluster_ui.fuel = fuel_frac
		_cluster_ui.clock = clock_text
	if _nav and _nav.map_ui == null:
		_nav.map_ui = map_ui
	_fill_engine()
	_fill_horn(delta)
	_fill_road()


## Four-cylinder diesel note: firing pulses at 2 × rpm / 60 Hz, harmonics and a load-dependent clatter.
## (The CPU's: this kind's values are read once a buffer, not once a sample, and the buffer goes in one push.)
func _fill_engine() -> void:
	var pb := _engine.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb == null:
		return
	var nf := pb.get_frames_available()
	if nf <= 0:
		return
	if engine_off or torque_mul <= 0.001:               # (switched off, he's walked away; or died: the story's breakdown)
		_push_silence(pb, nf)
		return
	var load := clampf(_thr if gear != 0 else _brk, 0.0, 1.0)
	var es: Dictionary = ENGINE_SOUND.get(drive_kind, ENGINE_SOUND["diesel_suv"])
	var h: Array = es["harm"]
	var h0 := float(h[0])
	var h1 := float(h[1])
	var h2 := float(h[2])
	var h3 := float(h[3])
	var sub := float(es["sub"])
	var pw := float(es["pulse"])
	var nz: Array = es["noise"]
	var noise := lerpf(float(nz[0]), float(nz[1]), load)
	var turbo := float(es["turbo"]) * load * clampf((rpm - idle_rpm * 2.0) / (redline * 0.45), 0.0, 1.0)
	var has_turbo := float(es["turbo"]) > 0.0
	var whine := float(es["whine"]) * (0.4 + 0.6 * load)
	var has_whine := float(es["whine"]) > 0.0
	var rattle := float(es["rattle"])
	var gain := (0.12 + 0.14 * load + 0.05 * rpm / redline) * float(es["level"])
	var step := rpm / 60.0 * float(es["fires"]) / 22050.0
	var t_step := (900.0 + rpm * 0.6) / 22050.0
	var w_step := (300.0 + absf(speed) * 45.0) / 22050.0
	var buf := PackedVector2Array()
	buf.resize(nf)
	for i in nf:
		_engine_phase = fmod(_engine_phase + step, 1.0)
		var p := _engine_phase * TAU
		var smp := (h0 * sin(p) + h1 * sin(2.0 * p + 0.3) + h2 * sin(3.0 * p + 1.1) + h3 * sin(4.0 * p + 0.7)
			+ sub * sin(0.5 * p)) * 0.5
		var pulse := pow(maxf(sin(p), 0.0), pw)
		smp += (randf() * 2.0 - 1.0) * pulse * noise
		if has_turbo:                                     # a faint whistle climbing with revs, only under load
			_turbo_phase = fmod(_turbo_phase + t_step, 1.0)
			smp += sin(_turbo_phase * TAU) * turbo
		if has_whine:                                     # the belt of a CVT, rising with the road speed
			_turbo_phase = fmod(_turbo_phase + w_step, 1.0)
			smp += sin(_turbo_phase * TAU) * whine
		if rattle > 0.0:                                  # loose panels shaken by each firing
			smp += (randf() * 2.0 - 1.0) * rattle * pulse * pulse
		smp *= gain
		buf[i] = Vector2(smp, smp)
	pb.push_buffer(buf)


## Silence for a generator: a buffer of zeros in one push.
static func _push_silence(pb: AudioStreamGeneratorPlayback, nf: int) -> void:
	var buf := PackedVector2Array()
	buf.resize(nf)                                      # (resize fills with zeros)
	pb.push_buffer(buf)


## Road noise: wind (rising with the square of speed), tyre rumble on the surface (rougher off the tarmac),
## tyre squeal when sliding, and a thud when the suspension hits a bump or a speed breaker.
func _fill_road() -> void:
	if _road == null or not _road.is_inside_tree():      # (leaving the scene: nothing to play into)
		return
	if not _road.playing:
		_road.play()
	var pb := _road.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb == null:
		return
	var nf := pb.get_frames_available()
	if nf <= 0:
		return
	var v := absf(speed)
	var wind_amp := clampf(v * v / 1600.0, 0.0, 0.6)
	var rough := 1.0 if surface in ["asphalt", "concrete"] else (1.6 if surface in ["gravel", "earth"] else 2.2)
	var rumble_amp := clampf(v / 30.0, 0.0, 0.5) * rough
	var sq := slip * clampf(v / 6.0, 0.0, 1.0)
	if v < 0.01 and sq <= 0.0 and _thud <= 0.0 and _crash <= 0.0:   # standing still, nothing happening: silence
		_push_silence(pb, nf)
		return
	var buf := PackedVector2Array()
	buf.resize(nf)
	for i in nf:
		var n := randf() * 2.0 - 1.0
		_road_lp[0] += (n - _road_lp[0]) * 0.08                      # wind: soft hiss
		_road_lp[1] += (n - _road_lp[1]) * 0.015                     # rumble: low roar
		_road_lp[2] += (n - _road_lp[2]) * 0.35
		_squeal_phase = fmod(_squeal_phase + (780.0 + 140.0 * _road_lp[2]) / 22050.0, 1.0)
		var smp: float = _road_lp[0] * wind_amp * 0.9 + _road_lp[1] * rumble_amp * 2.2
		smp += sin(_squeal_phase * TAU) * sq * 0.18 * (0.7 + 0.3 * _road_lp[2])
		if _thud > 0.0:
			smp += sin(_thud * 140.0) * _thud * 0.5
			_thud = maxf(0.0, _thud - 1.0 / 22050.0 * 9.0)
		if _crash > 0.0:                                  # a crash: a thump, a crunch, metal ringing
			_crash_phase += 1.0 / 22050.0
			smp += (sin(_crash_phase * TAU * 55.0) * 0.6 + n * 0.8 + sin(_crash_phase * TAU * 870.0) * 0.25 * _crash) * _crash * 0.9
			_crash = maxf(0.0, _crash - 1.0 / 22050.0 * 2.2)
			if _crash <= 0.0:
				_crash_phase = 0.0
		buf[i] = Vector2(smp, smp)
	pb.push_buffer(buf)


func _fill_horn(delta: float) -> void:
	var pb := _horn.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb == null:
		return
	var nf := pb.get_frames_available()
	if nf > 0 and _horn_time <= 0.0:                     # (most of the time: no horn, silence in one push)
		_push_silence(pb, nf)
	elif nf > 0:
		var buf := PackedVector2Array()
		buf.resize(nf)
		for i in nf:
			_horn_phase += 1.0 / 22050.0
			var smp := (signf(sin(_horn_phase * TAU * 415.0)) + signf(sin(_horn_phase * TAU * 523.0))) * 0.12
			buf[i] = Vector2(smp, smp)
		pb.push_buffer(buf)
	_horn_time -= delta


## A wreck on fire: smoke from the bonnet for a while, then it's burnt out (no engine, charred: damage_stages.gd).
func _fire_step(dt: float) -> void:
	if _fire_t < 0.0 or burnt:
		return
	if _smoke == null:
		_smoke = CPUParticles3D.new()
		_smoke.amount = 60
		_smoke.lifetime = 3.0
		_smoke.direction = Vector3.UP
		_smoke.spread = 18.0
		_smoke.initial_velocity_min = 0.8
		_smoke.initial_velocity_max = 1.6
		_smoke.gravity = Vector3(0, 0.4, 0)
		_smoke.scale_amount_min = 0.7
		_smoke.scale_amount_max = 1.3
		_smoke.local_coords = false                  # (left in the air as it rises, not dragged with the car)
		_smoke.damping_min = 0.4
		_smoke.damping_max = 0.9
		_smoke.angle_min = -180.0                    # (each puff turned its own way: no rows of the same shape)
		_smoke.angle_max = 180.0
		# soft round puffs (vfx.gd's, as the tyre smoke), growing as they climb and fading in and out (the user,
		# 2026-12-27: the plain squares read as boxes in the sky)
		_smoke.mesh = preload("res://scripts/fx/vfx.gd").quad(1.1, Color(0.16, 0.15, 0.14, 0.5))
		var grow := Curve.new()
		grow.add_point(Vector2(0, 0.4))
		grow.add_point(Vector2(1, 3.2))
		_smoke.scale_amount_curve = grow
		var fade := Gradient.new()
		fade.set_color(0, Color(1, 1, 1, 0))
		fade.add_point(0.15, Color(1, 1, 1, 0.9))
		fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0))
		_smoke.color_ramp = fade
		_smoke.position = Vector3(0, 1.0, float(SPECS.get(vehicle, {}).get("l", 4.0)) * 0.3) * (1.0 if FWD > 0 else -1.0)
		add_child(_smoke)
	_smoke.emitting = true
	_fire_t += dt
	torque_mul = 0.0
	if _fire_t > 8.0:
		burnt = true
		_apply_damage()
		torque_mul = 0.0
