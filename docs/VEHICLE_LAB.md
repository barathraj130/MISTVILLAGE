# Vehicle lab (godot/tests/vehicle_lab.gd)

The autopilot drives each vehicle through measured runs on a flat test ground, through the real physics (no teleporting). Run:

```bash
Godot --headless --fixed-fps 60 --path godot scenes/vehicle_lab.tscn -- --vehicles=karthik_scooter,sedan
```

Numbers are for comparing before/after a change, not claims about real vehicles. `--labtrace` prints speed, gear, rpm each second of the acceleration run.

## Baseline, 2026-11-07

Before = the driving as it was. After = with the gearbox's kickdown fixed (it no longer hunts between two gears at full throttle).

### Full throttle: 0–60 km/h (s), speed after 30 s

| vehicle | before | after |
|---|---|---|
| karthik_scooter | t0_60 -1.0, top_kmh 17.7 | t0_60 -1.0, top_kmh 29.4 |
| bike | t0_60 -1.0, top_kmh 43.2 | t0_60 4.97, top_kmh 68.1 |
| auto | t0_60 -1.0, top_kmh 31.9 | t0_60 -1.0, top_kmh 54.0 |
| hatchback | t0_60 -1.0, top_kmh 42.3 | t0_60 4.1, top_kmh 81.0 |
| sedan | t0_60 -1.0, top_kmh 43.4 | t0_60 3.95, top_kmh 83.4 |
| luxury_suv | t0_60 -1.0, top_kmh 57.4 | t0_60 4.55, top_kmh 86.1 |
| bus | t0_60 -1.0, top_kmh 42.4 | t0_60 6.43, top_kmh 68.0 |

### Braking from 60 km/h

| vehicle | before | after |
|---|---|---|
| karthik_scooter | never reached 60 km/h | never reached 60 km/h |
| bike | never reached 60 km/h | dist_m 3.3, time_s 0.43, nose_dip_deg 61.7 |
| auto | never reached 60 km/h | never reached 60 km/h |
| hatchback | never reached 60 km/h | dist_m 9.6, time_s 1.18, nose_dip_deg 1.7 |
| sedan | never reached 60 km/h | dist_m 11.0, time_s 1.35, nose_dip_deg 1.2 |
| luxury_suv | never reached 60 km/h | dist_m 19.0, time_s 2.35, nose_dip_deg 0.6 |
| bus | never reached 60 km/h | dist_m 61.5, time_s 8.33, nose_dip_deg 0.0 |

### Braking from 60 km/h, wet (grip 0.7)

| vehicle | before | after |
|---|---|---|
| karthik_scooter | never reached 60 km/h | never reached 60 km/h |
| bike | never reached 60 km/h | dist_m 3.1 |
| auto | never reached 60 km/h | never reached 60 km/h |
| hatchback | never reached 60 km/h | dist_m 9.6 |
| sedan | never reached 60 km/h | dist_m 11.0 |
| luxury_suv | never reached 60 km/h | dist_m 19.0 |
| bus | never reached 60 km/h | dist_m 61.5 |

### Turning circle at 10 km/h

| vehicle | before | after |
|---|---|---|
| karthik_scooter | radius_m 2.4 | radius_m 2.4 |
| bike | radius_m 0.0 | radius_m 0.0 |
| auto | radius_m 3.9 | radius_m 3.9 |
| hatchback | radius_m 5.3 | radius_m 5.3 |
| sedan | radius_m 5.6 | radius_m 5.6 |
| luxury_suv | radius_m 6.4 | radius_m 6.4 |
| bus | radius_m 12.0 | radius_m 12.0 |

### Cornering at 40 km/h

| vehicle | before | after |
|---|---|---|
| karthik_scooter | never reached 40 km/h | never reached 40 km/h |
| bike | max_lat_g 1.18, roll_deg 90.0, spun True | max_lat_g 1.18, roll_deg 90.0, spun True |
| auto | never reached 40 km/h | max_lat_g 0.55, roll_deg 22.2, spun False |
| hatchback | max_lat_g 0.72, roll_deg 3.2, spun False | max_lat_g 0.72, roll_deg 3.2, spun False |
| sedan | max_lat_g 0.67, roll_deg 2.9, spun False | max_lat_g 0.67, roll_deg 2.9, spun False |
| luxury_suv | max_lat_g 0.58, roll_deg 2.1, spun False | max_lat_g 0.58, roll_deg 2.1, spun False |
| bus | max_lat_g 0.31, roll_deg 1.0, spun False | max_lat_g 0.31, roll_deg 1.0, spun False |

### Speed breaker at 40 km/h

| vehicle | before | after |
|---|---|---|
| karthik_scooter | airborne_s 0.0, peak_jolt 12.3, pitch_deg 5.4, speed_kmh 17.9 | airborne_s 0.0, peak_jolt 17.9, pitch_deg 5.1, speed_kmh 25.7 |
| bike | airborne_s 0.0, peak_jolt 10.0, pitch_deg 3.9, speed_kmh 36.9 | airborne_s 0.0, peak_jolt 9.8, pitch_deg 4.0, speed_kmh 36.9 |
| auto | airborne_s 0.0, peak_jolt 5.3, pitch_deg 2.8, speed_kmh 31.4 | airborne_s 0.0, peak_jolt 6.5, pitch_deg 2.5, speed_kmh 36.7 |
| hatchback | airborne_s 0.0, peak_jolt 6.5, pitch_deg 2.6, speed_kmh 37.9 | airborne_s 0.0, peak_jolt 6.5, pitch_deg 2.7, speed_kmh 37.9 |
| sedan | airborne_s 0.0, peak_jolt 6.6, pitch_deg 2.5, speed_kmh 38.0 | airborne_s 0.0, peak_jolt 7.0, pitch_deg 2.5, speed_kmh 38.0 |
| luxury_suv | airborne_s 0.0, peak_jolt 6.5, pitch_deg 2.1, speed_kmh 38.4 | airborne_s 0.0, peak_jolt 7.1, pitch_deg 2.1, speed_kmh 38.4 |
| bus | airborne_s 0.0, peak_jolt 7.7, pitch_deg 1.4, speed_kmh 37.5 | airborne_s 0.0, peak_jolt 7.7, pitch_deg 1.4, speed_kmh 37.5 |

## What the baseline shows (to fix in the next steps)

1. **Hidden damping.** Every vehicle carries Godot's default linear damping, a drag proportional to mass × speed (about 2,650 N on the sedan at 83 km/h, three times its air drag): no car reaches 100 km/h, lifting off the throttle slows hard, heavy vehicles feel sluggish.
2. **One brake force for every mass.** The sedan stops from 60 km/h in 11 m (about 1.3 g, too short), the bus in 61 m (too long).
3. **Wet roads don't change braking.** Brakes never reach the tyres' limit, so grip 0.7 gives the same distance.
4. **Karthik's scooter tops out at about 29 km/h** (18 before the gearbox fix): it borrows the SUV's diesel gearbox, shrunk.
5. **The motorbike falls over:** it tips onto its side when cornering at 40 km/h, and its front flips it in a hard stop (a 62° nose dive).
6. **The auto-rickshaw rolls 22°** when cornering at 40 km/h.
7. **The chase (Day 13):** the black sedan follows at up to 19 m/s (68 km/h) on straights and 7 m/s in sharp bends; with the scooter at 29 km/h, it can only be lost in a run of tight lanes. Not changed here; see the next step's report.

## Step 2, 2026-11-07: a drive profile per kind of vehicle

Each vehicle now has its own engine curve, gearbox (a CVT on the scooter), brakes scaled to its mass, air drag and rolling resistance, and tyres (jeep.gd DRIVE / DRIVE_OF). Godot's default linear damping (a hidden brake) is off; drag is the profile's. The road's grip caps braking and drive (about 1 g dry, 0.7 wet, less off the road): past it the brakes are lost as ABS loses them, the tyres squeal, the drive spins. Engine force is split between the driven wheels (two on a scooter).

| vehicle | 0–60 / 0–100 / top (after step 1 → step 2) | braking 60–0 dry → wet (step 2) |
|---|---|---|
| karthik_scooter | t0_60 -1.0, top_kmh 29.4 → t0_60 18.95, t0_100 -1.0, top_kmh 63.1 | dist_m 12.7 → dist_m 12.7 |
| bike | t0_60 4.97, top_kmh 68.1 → t0_60 11.43, t0_100 -1.0, top_kmh 93.6 | dist_m 16.9 → dist_m 19.2 |
| auto | t0_60 -1.0, top_kmh 54.0 → t0_60 -1.0, t0_100 -1.0, top_kmh 54.0 | never reached 60 km/h → never reached 60 km/h |
| hatchback | t0_60 4.1, top_kmh 81.0 → t0_60 5.0, t0_100 11.83, top_kmh 147.8 | dist_m 16.4 → dist_m 19.8 |
| sedan | t0_60 3.95, top_kmh 83.4 → t0_60 5.1, t0_100 11.87, top_kmh 150.2 | dist_m 16.4 → dist_m 19.8 |
| luxury_suv | t0_60 4.55, top_kmh 86.1 → t0_60 3.77, t0_100 9.15, top_kmh 167.8 | dist_m 16.4 → dist_m 19.8 |
| bus | t0_60 6.43, top_kmh 68.0 → t0_60 14.97, t0_100 -1.0, top_kmh 79.2 | dist_m 25.0 → dist_m 25.0 |

Still to do: the scooter's and the motorbike's outrigger wheels carry weight and brake (slow pull-away, too-short stops, the bike tipping over): step 4 replaces them with a leaning two-wheeler. The auto's 14° roll and the bus braking the same wet and dry (its brakes are below wet grip) are left as they are for now.

## Step 4, 2026-11-07: two-wheelers that stand, lean and stop

Two wheels in line (front steers, rear drives); the outrigger wheels are gone. jeep.gd `_balance`:
- **Lean:** a critically damped spring on the roll rate, with a little integral, holds the lean a turn needs (tan = v·yaw rate / g), upright at a crawl, never past 45°. It works through an inertia-scaled torque impulse; setting the velocity directly froze the body's turning under Jolt.
- **Line keeping:** the turn rate is held to what the bars and wheelbase ask, capped at the tyres' grip. Without it they wandered 60–100 m off a straight road.
- **Brakes:** two wheels carry the whole braking, not half of it.
- **Springs:** twice as stiff, mounted ("ride") so the body sits at the model's own height. The scooter sat 6 cm low and its belly dragged.

| vehicle | upright | 0–60 / top | 60–0 dry / wet | turning circle | 40 km/h corner (lat g, lean) | speed breaker 40 |
|---|---|---|---|---|---|---|
| karthik_scooter | yes | 7.53 s / 75.6 | 19.0 / 19.0 m | 2.5 m | 0.79 g, 38.9° | wheels off 0.02 s |
| scooter | yes | 7.65 s / 75.5 | 20.0 / 20.1 m | 1.9 m | 1.57 g, 45.3° | wheels off 0.05 s |
| bike | yes | 11.43 s / 93.6 | 17.5 / 19.5 m | 2.3 m | 1.57 g, 45.7° | wheels off 0.03 s |

Before step 4 (outriggers): Karthik's scooter 0–60 in 19 s, top 63, stopping in 12.7 m (the outriggers braked); the motorbike fell over cornering and flipped over its front in a hard stop.

Still to do: the generic motorbike and scooter reach 1.6 g at full lock at 40 km/h (lateral grip, step 3).

## The Day 13 chase after step 4

With the old scooter (29 km/h top) the black sedan (19 m/s on the straight, 7 in sharp bends) could only be lost in a
run of tight lanes. With the new one (76 km/h, 0.8 g cornering) it outran the sedan on the straight too, so the
chase was too easy. The sedan's straight-road pace is now 23.5 m/s (85 km/h). Its bends (7 m/s) and the rule
(100 m clear for 4 s) are unchanged.
- **On a straight:** the sedan keeps up.
- **Through each tight bend:** the scooter, near its grip (about 10 m/s round a 10 m bend, 14 m/s round a 20 m one), gains 3–7 m/s on it.

Lanes win, highways lose, as designed. This is still to be confirmed by driving it at the keyboard (auto-tests teleport).

## Step 3, 2026-11-08: handling

- **Anti-roll:** the bars pushed the wrong way (into the lean). Corrected, roll in the 40 km/h corner falls: auto 14.5° → 12.2°, sedan 2.9° → 2.4°, SUV 2.1° → 1.8°, bus 1.0° → 0.9°.
- **The road under the wheels:** the city's collision shapes say what they are (city_streamer.gd `_shape`: road, junction and speed humps asphalt; pavements, medians, flyovers, buildings concrete; terrain and yards ground). The car looks ten times a second. Before, in Coimbatore the surface was never set: driving off the road felt like the road. New surfaces: concrete (as asphalt), gravel (grip 0.65), mud (grip 0.4). Surface drag scales with mass: the same drag had held a scooter to a crawl.
- **Handbrake:** it holds the rear wheels only, and locked they slide (a fixed low grip; Godot's ray wheels don't lose side grip when locked).
- **Understeer and oversteer:** front-drive petrol cars have a little more grip at the rear (understeer), the rear-drive sports car a little less (oversteer).

| vehicle | 60–0 dry / gravel (m) | 40–0 mud (m) | handbrake turn at 40 km/h |
|---|---|---|---|
| hatchback | 16.4 / 20.4 | 13.7 | 105.4° |
| sedan | 16.4 / 20.4 | 13.7 | 58.2° |
| luxury_suv | 16.4 / 20.4 | 13.7 | 44.5° |
| bus | 25.0 / 23.8 | 13.6 | 21.8° |
| karthik_scooter | 19.0 / 19.6 | 13.2 | rear brake (two-wheeler) |
| bike | 17.5 / 19.9 | 13.3 | rear brake (two-wheeler) |

Still to do then: the generic motorbike and scooter's 1.6 g at full lock; wet roads in the city; potholes; damage; engine sounds per vehicle. All but potholes are done below.

## Crashes, struck traffic and wet city roads, 2026-11-08

**Crash damage** (jeep.gd `_integrate_forces`, `_hit`, `_apply_damage`). A crash is a speed change of more than 3 m/s
in one physics step while touching something that isn't the ground.
- **Where:** front, rear, left or right, from the contact's direction.
- **How hard:** severity 0 to 1, for a speed change of 3 to 15 m/s.
- **What it does:**
  - a crunch (a thump, grit and a metal ring) and a camera jolt
  - damage to that side builds up
  - front 0.45 or more: the headlights go out
  - front 0.65 or more: the windscreen cracks
  - a front over 0.5 pulls the steering a little
  - all sides over 2.5 in total: the engine limps (60% torque)
- `repair()` clears it; a new vehicle starts clean.

| lab run (wall, from rest) | first hit | front damage | lamps / glass | pull |
|---|---|---|---|---|
| sedan at 30 km/h | 0.44 | 0.26 | fine | none |
| sedan at 50 km/h (on top) | 0.90 | 0.80 | broken / cracked | 0.018 |
| Karthik's scooter at 50 km/h (on top) | 0.86 | 0.77 | broken | 0.015 |

**What a crash costs in the city** (city_test.gd `_on_impact`):

| You hit... | What happens |
|---|---|
| another vehicle | its driver has words (EN/TA) |
| another vehicle, hard (severity 0.25+) | a rash-driving e-challan, ₹1,000 (fines.gd `RASH`, MV Act s.184), by SMS; while on bail, the inspector's suspicion +4 |
| a police check's barricades | ₹2,000 on the spot (`BARRICADE`); on bail, suspicion +6 |
| walls, kerbs, poles | only the car pays |

The same vehicle within 6 s counts as one crash.

**Traffic that reacts** (city_traffic.gd `struck`, `_knocked`). Traffic is moved by script, so to physics it is a
wall. A crash into it is worked out as two bodies that crumple and move off together, sharing momentum by mass:
- **The struck vehicle** is shoved: along its road it is carried on, across its road it is pushed aside, and an off-centre hit spins it.
- It slides to a stop (about 0.7 g), waits 3–7 s, then eases back into its lane.
- **Your vehicle** keeps its share (`jeep.share_momentum`) instead of bouncing off as from a wall.
- Masses: auto 400 kg, hatchback 1,050, sedan and taxi 1,250, lorry 9,000, bus 11,000.

`--crashtest` (city_test.gd) puts the car 22 m behind a hatchback, an auto and a bus in live traffic and drives into each:

| struck | you / they before (km/h) | contacts | you just after | challan |
|---|---|---|---|---|
| hatchback | 65.6 / 27.0 | 1 | 43.2 km/h | yes |
| auto | 60.7 / 20.3 | 1 | 44.2 km/h | yes |
| bus | none came by in that run | | | |

Barricade: ₹2,000 paid.

Before the momentum share, one crash registered as 12–18 hits: the car bounced off as from a wall and the shoved
vehicle kept running into it.

**Wet roads in the city** (city_weather.gd, using the mountain drive's weather table and save):
- **Rain:** streaks round the camera (none indoors), a hiss, a grey sky, less sun, more haze.
- **The roads** soak in over a minute or so of rain and dry slowly after:
  - the asphalt darkens and shines (road_surface.gdshader `wet`)
  - pavements, kerbs and open ground darken (city_ground.gdshader `wet`)
- **Driving:** tyre grip falls to ×0.72 when soaked, the wipers run, and traffic drives 20% slower.
- **In the story** the weather is clear unless a step says `"weather": "rain"` (or `"cloudy"`), so no scene meets rain it wasn't written for. No step uses it yet.
- **In free play** it changes by itself, as on the plains.
- `--weather=rain` starts with the roads already soaked.
- `set_grip` now acts only on a change: called every step, it had been undoing the handbrake's locked-wheel grip.

Still to do then: potholes; dents you can see; pedestrians; the scooter's wet stopping. All but potholes are done below.

## Dents, pedestrians, two-wheelers in the wet, the test driver, 2026-11-08

**Dents you can see** (dents.gd).
- **Where and how big:** a crash pushes the panels in round where it hit. The dent is wider and deeper the harder the hit, up to 35 cm in. A square-on hit dents towards the middle of the nose or tail.
- **How it looks:** the dent is crumpled a little, the same way across every part, so the grille and lamps go with the panel. The light shows the crease.
- **Low-poly panels** are split finer inside the dent first, so they have points to move. The split points are shared with neighbouring triangles, so nothing tears.
- **Measured in metres:** imported parts can be scaled very unevenly (the SUV's body is about 1.5 × 105 × 100 units). Before this, the SUV wouldn't dent.
- **Traffic you hit is dented too**, and `repair()` puts your vehicle back.
- `--labshots=DIR` in the lab, not headless, takes a picture of each crash.

**Pedestrians** (city_bystanders.gd). The people standing about the streets are the streamer's street-life instances, tagged "people".
- **When someone notices:** each person notices a vehicle coming at them 0.7–1.7 s before it arrives. This is fixed per person: some are on their phones.
- **Getting clear:** they need half a second to react, then move at about 3 m/s.
- **Time enough:** they jump clear and shout (EN/TA).
- **It passes close:** a startled step back.
- **Not time enough:** knocked down. They are thrown along the hit, fall, lie about 4 s and get up slowly. Nothing gory.
- **The cost of a knock-down:**
  - a bump in the car and the crowd's voice
  - ₹3,000 paid on the spot for the hospital (what the wallet holds)
  - a ₹1,000 rash-driving e-challan
  - on bail, the inspector's suspicion +10
- **Under 11 km/h:** they step aside.

`--peopletest` drives at a person on the street (a clear line, 9–32 m back):

| speed | that person's attention | what happened |
|---|---|---|
| 8 km/h | 0.69 | stepped aside 1.3 m |
| 30 km/h | 0.76 | the car never got there (stuck on the way): no result |
| 50 km/h | 0.94 | jumped clear 2.3 m, shouted |
| 60 km/h | 0.06 | knocked down, thrown 4.1 m, ₹3,000 paid, 1 challan, up again |

**Two-wheelers in the wet** (DRIVE `wet_k`). A scooter's narrow small tyres lose more of their grip in the wet than a car's: scooter ×1.55, motorbike ×1.3 of the loss. Before, the scooter's brakes (0.7 g) stopped it inside even the wet grip, so rain changed nothing.

| from 60 km/h | dry | wet (lab, grip 0.7) |
|---|---|---|
| Karthik's scooter | 19.0 m | 24.4 m (was 19.0) |
| scooter | 20.0 m | 24.7 m |
| motorbike | 17.5 m | 22.0 m (was 19.5) |
| hatchback | 16.4 m | 19.8 m (unchanged) |

**The test driver** (`--testdrive`) ran off the road into a wall in every run. Its first road ran east and the car stood facing west, so it tried a U-turn in a lane. It now sets off pointing along its road: 50 km/h along it, no crashes. This was the test, not the physics.

Still to do then: potholes, and solid parked vehicles. Parked vehicles are done below.

## Parked vehicles are solid, 2026-11-08

The street life's parked cars, autos, lorries and two-wheelers (city_streamer.gd `_life`) each get a collision box:
the vehicle's own mesh size, a little inside the body so nothing snags, where it stands. Before, the car drove
straight through them. The boxes sit on their own body, `ParkedVehicles`, so a crash knows what it hit.

**Hitting one** (city_test.gd `_on_impact`):
- **A light knock:** the owner has words (EN/TA).
- **A real hit (severity 0.3 or more):** the owner wants the dent paid for there and then, ₹1,500 + ₹4,000 × severity, rounded to ₹500, out of the wallet. No police and no bail effect: it's settled on the street.

`--parkedtest` drives at the nearest parked vehicle with a clear run-up:

| Shapes loaded | Result |
|---|---|
| 7,179 | Hit at about 32 km/h (severity 0.50) and stopped against it; front damage 0.30; ₹3,500 paid |

Still to do then: potholes. The two-wheelers parked in rows on the pavements (the `bikes` layer) have no collision yet.

## Potholes, 2026-11-08

**Where** (city_streamer.gd `_potholes`):
- **How many:** along each road piece, every 20 m a chance by its class: residential 35%, unclassified and service 40%, tertiary 20%, secondary 12%, primary 6%, trunk 3%. None on flyovers.
- **Spacing:** sometimes two or three together.
- **Size and place:** 0.5–1.3 m across, anywhere across the carriageway but its very edge.
- **Always the same:** seeded by the road's own points, so each one is always where it was.

**Look** (shaders/pothole.gdshader):
- a ragged hole, shaped by its own seed
- walls that slope in (a normal map) and a lighter broken rim
- dark grit at the bottom
- after rain, standing water that holds the grey sky at a slant

**Feel** (city_potholes.gd). A wheel that drops into one:
- the far edge kicks that corner up, harder with speed and size
- the body jolts, a thud plays, a little speed is lost
- on a two-wheeler the bars twitch
- fast and hard (over about 45 km/h), the front takes a little damage

`--potholetest` lines the car up along the road so its left wheels run through the nearest pothole at 40 km/h:

| Hole radius | Front wheel | Rear wheel | Speed lost |
|---|---|---|---|
| 0.51 m | 39 km/h, kick 0.87 | 37 km/h, kick 0.84 | about 2 km/h per hit |

Bugs found on the way:
- **Holes far from their tile's centre were never drawn:** a visibility range counts from the middle of the whole MultiMesh, so it was removed.
- **A hole 4 mm over the road lost the depth test:** they now sit 2 cm up.
- **The new self-tests (crash, people, parked, pothole) wrote to the real save file:** wallet payments, test challans, the rain. Every self-test mode now leaves the save alone (checked: the file is unchanged after a test). The save was repaired: the 20 test challans removed, the weather clear, ₹18,500 (the payments that can be proven) put back. A backup of the file as it was is in the same folder.

The two-wheelers parked in rows on the pavements are solid too now (`parked_bikes`).

**What it costs** (`--testdrive --long`, 40 s on the M1, mean fps from 10 to 40 s):

| Version | fps | physics ms a frame | scene nodes |
|---|---|---|---|
| a CollisionShape3D node for each parked vehicle, under one body | 11.1 | 26–56 | 37,800 |
| one physics-server body a tile, no nodes (now) | 14.2 | 16–22 | 23,000 |
| without parked collision or potholes | 14.3–14.7 | 20–66 (noisy) | 23,000 |

One body holding thousands of shapes was rebuilt whenever a tile came or went. Each tile now has its own body made
straight on the physics server; crashes still see it as `ParkedVehicles`, so the owner's claim works as before.

Test note (2026-11-09): two-wheelers lose their balance when a test runs the engine faster than real time
(`--timescale=4`: the balance controller's steps get too big and the scooter falls). Test them at `--timescale=1`.

## Phase 6, 2026-11-14: a raycast-wheel car measured against VehicleBody3D

The physics brief asks whether our own raycast wheels would drive better than Godot's VehicleBody3D (jeep.gd).
`scripts/drive/raycast_car.gd` is that car, built only for this lab: a rigid body on four rays, a spring and damper on
each (8 cm of sag, 0.35 of critical damping), anti-roll bars, a simplified Pacejka tyre (B 8, C 1.6) on each wheel's
slip angle, scaled by its load, with the drive and brakes inside the friction circle. It uses the same engine,
gearbox, drag and brakes as jeep.gd's sedan (`petrol_car`). Run it with `--rc=sedan`:

| | VehicleBody3D sedan | raycast sedan |
|---|---|---|
| 0–60 km/h / top | 5.1 s / 150 km/h | 6.5 s / 138 km/h |
| 60–0 dry / wet | 16.4 / 19.8 m | 18.2 / 21.0 m |
| 60–0 on gravel, 40–0 in mud | 20.4 / 13.7 m | 18.2 / 8.5 m* |
| turning circle at 10 km/h | 5.6 m | 5.0 m |
| 40 km/h, steering wound in | 0.67 g, roll 2.4° | 0.89 g, roll 2.3° |
| speed breaker at 40 km/h | jolt 7.4, pitch 2.3° | jolt 4.4, pitch 2.8° |

\* the prototype doesn't read the city's surface tags, so its gravel and mud runs are on tarmac grip.

**Decision: keep VehicleBody3D.** On the lab's runs the two are within a few tenths of each other. The raycast car
holds more grip in a corner (0.89 g, nearer a real sedan's ~0.8) and rides a breaker more softly, but jeep.gd already
carries everything the game leans on: crash damage and the pull it leaves, the two-wheelers' balance and lean, the
gearbox and engine sounds, every vehicle's own profile, the surfaces, the traffic and the chase. Rebuilding all that
on new wheels would cost weeks and change little you can feel. What the prototype is good for: a reference to tune
against (more lateral grip on the cars is the one difference worth taking).

**A lab bug, fixed.** Every vehicle seemed to ignore the speed breaker (jolt 0.0). It wasn't the cars: the wall-crash
run left the car damaged, and the damage's 1° pull curved every later run out of its lane, past the breaker. The lab
now repairs the car (and straightens its wheels) before each run. After the fix: scooter jolt 9.8, pitch 5.6°; cars
jolt 7–8, pitch 2–2.5°; bus jolt 8.0, pitch 1.4°.

**One surface table.** `scripts/surfaces.gd` now holds what the ground is for tyres (grip, drag) and for feet (pace,
getting going, stopping), read by jeep.gd and by gait.gd, Karthik on foot. Same numbers as before (gravel 20.4 m, mud
13.7 m).

Still to look at: the auto-rickshaw holds 0.8 g at 12° of roll (a real one would be near tipping well before that); a
bus brakes the same wet and dry (its brakes, 0.55 g, are below wet grip, as a bus's are).

## Cornering limits (2026-11-15)
The cars' corner was set by their steering, not their tyres: at 40 km/h the speed-sensitive lock allowed 8°, so a
sedan could only ask 0.67 g however good its tyres; and Godot's wheels hold far more sideways than any tyre, so the
auto-rickshaw held 0.8 g at 12° of roll (a real one is near lifting a wheel at about half that). Two changes
(jeep.gd): the lock falls away as s^0.75 instead of sqrt(s) (10.5° at 40 km/h, the highway end unchanged), and every
four- and three-wheeler has a `lat_g` (DRIVE): the steering asks no more turn than that holds, less in the wet and
off the road (as the two-wheelers' bars already did).

| vehicle | 40 km/h corner before | after | 60–0 dry / wet |
|---|---|---|---|
| sedan | 0.67 g, 2.4° | 0.82 g, 2.9° | 16.4 / 19.8 m (as before) |
| hatchback | 0.72 g, 2.7° | 0.81 g, 3.0° | 16.4 / 19.8 m |
| luxury SUV | 0.58 g, 1.8° | 0.74 g, 2.3° | 16.4 / 19.8 m |
| auto-rickshaw | 0.80 g, 12.2° | 0.52 g, 11.4° | (top 54 km/h) |
| bus | 0.31 g, 1.0° | 0.39 g, 1.2° | 25.0 / 25.0 m |

A handbrake pulled at 40 km/h with the wheel half turned now swings a car's tail out (sedan 123°), as it does; the
turning circle at a crawl is a little tighter (sedan 4.8 m radius, was 5.6).

## In the player's hands, 2026-12-25 (godot/tests/car_handling.gd, key_drive.gd)

The lab drives by autopilot, so it never showed what the keys felt like. `scenes/car_handling.tscn` presses the real
keys on flat ground; `--keydrive=kind,x,z,to_x,to_z,kmh` on `scenes/city_test.tscn` drives the city's streets with them.

| | SUV before | SUV now | sedan before | sedan now | Karthik's scooter (unchanged) |
|---|---|---|---|---|---|
| key held 3 s at 60 km/h: turned | 15° | 48° | 18° | 50° | 50° |
| first degree of turn at 60 km/h | 0.82 s | 0.28 s | 0.75 s | 0.28 s | 0.47 s |
| 20 s of throttle, no steering, front and right side damaged: off its line | 122 m, 104° | 0 m, 0° | 47 m, 65° | 0 m, 0° | 0 m, 0° |

- A bent front used to pull the steering, more than full opposite lock could hold at speed. Gone.
- A car's steering has its own ramp (`CAR_STEER_IN`, `CAR_STEER_BACK`) and turns as far as its tyres hold (`CAR_LAT`),
  not by the highway curve the two-wheelers share.
- Stability control holds a car to the line its front wheels ask for (`CAR_YAW`), by its own wheelbase and inertia.
- The handbrake's slide is capped at about 60°/s, and the rear tyres grip again over 0.7 s.
- A car on fire or burnt out stays dead; a second contact in the same crash doesn't set it on fire.

## People in the traffic, and the driver's view (2026-12-26)

- `godot/scripts/drive/occupants.gd` seats a driver in every traffic vehicle and passengers in most: still figures
  made from the crowd by `tools/cars/seated_people.py`, one shared material, two draws a vehicle, drawn within 75 m.
- `tools/cars/cut_windows.py` cut the painted windows of the AI-made models into real panes ("Glass"). On the road they
  are see-through; parked vehicles keep dark glass and are empty.
- Checks: `scenes/fleet_studio.tscn -- --out=DIR [--near] [--parked] [--models=…]` (pictures of every model),
  `scenes/city_test.tscn -- --trafficpeople` (counts, frame cost, a driver getting out and back in),
  `-- --cockpitshots=luxury_suv,sedan` (the driver's view).
