# World physics: audit, architecture, stage 1 (water) — 25 November 2026

The world-physics brief, taken in stages as it asks: the architecture and water first, validated, before the rest.

## 1. Audit: what the game already has (kept, not duplicated)

| Brief's system | In the game | Notes |
|---|---|---|
| PhysicsMaterialLibrary / SurfaceTypeManager | `scripts/surfaces.gd` | one table for tyres (grip, drag) and feet (pace, accel, stop) per surface; every city collision shape is tagged with its surface (`city_streamer.gd _shape`) |
| VehiclePhysicsManager | `scripts/drive/jeep.gd` (one VehicleBody3D for every vehicle) | per-vehicle engine, gears, brakes, grip, lateral g, wet grip, rolling and air drag, anti-roll, yaw stability, ABS, traction control, two-wheeler balance, suspension, speed breakers, potholes, damage and dents; measured in `docs/VEHICLE_LAB.md` |
| EnvironmentalForceManager (weather) | `scripts/city/city_weather.gd` | rain, roads soaking and drying, wet grip ×0.72, traffic slower |
| ObjectPhysicsManager | `story.gd _movables`, `interactable.gd`; plan in `docs/PHYSICS_AND_BIKE_PLAN_2026-11-16.md` | movable chairs, drawers, switches, inspect |
| CollisionLayerManager | layer 1 (world and vehicles), layer 4 `FOOT_LAYER` (street furniture, people standing) | since 24 Nov the furniture is solid to vehicles too |
| Characters | `player.gd` (CharacterBody3D), `gait.gd`, `foot_ik.gd` | slopes, steps, pushing movables, flinch and stumble at walls |
| **WaterPhysicsManager** | **none** | `city_water.gd` drew the tanks and lakes only: no collision, no depth, no buoyancy; Karthik walked the lake bed under the surface, cars drove through |

## 2. Stage 1: water (built and measured)

| File | What it is |
|---|---|
| `scripts/physics/water_physics.gd` | the water as physics: `surface_at`, `depth_at`, `submerged`; the city's 103 tanks and lakes registered by `city_water.gd`, the bed's height from the streamed tiles; small travelling waves following the wind (`wave_height`) |
| `scripts/physics/buoyancy.gd` | buoyancy for any RigidBody3D: eight points over its volume, each pushing up with the weight of the water its share displaces (ρ·g·V), per-axis and heave drag as rates × mass, angular damping in the water; slice heights along the true vertical as it tilts |
| `scripts/physics/splash.gd` | splashes (droplet bursts) and rings spreading on the surface, shared by wading, tyres and floating things |
| `scripts/player.gd` `_wade` | Karthik in water: slower with depth (to a third at his waist), stops where the water ahead is deeper than his chest (no swimming in this game), a splash stepping in, rings as he wades |
| `scripts/drive/jeep.gd` `_through_water` | vehicles in water: ½·ρ·Cd·A·v² of water pushed aside plus a deep-body drag; the engine drowns over the vehicle's wading depth (scooter 0.22 m, car 0.3, SUV 0.45, bus or lorry 0.6) and turns over again 4 s after it's out; spray from the wheels |
| `tests/physics_water_test.gd` | the pool: Archimedes checked |
| `city_water.gd --wadetest`, `--drivewadetest` | Karthik and vehicles in a real pond |

### Measured

Pool (calm water): wood (600 kg/m³) floats 60 % under (Archimedes 60 %), lift 441.0 N against its weight 441.5 N;
an ice-like block (900) 90 % (90 %); steel (7850) on the bottom; a sealed bottle floats on its side (29 % of its
thickness under, against ~3 % real: see approximations); a crate lifted out leaves the water and re-enters it; in
0.1 m waves the crate rides them (148 mm top to bottom, the surface 200 mm).

A real pond (a kuttai near the city's middle): Karthik walks off the bank, slows 1.34 → 0.98 → 0.65 → 0.45 m/s as the
water goes 0.24 → 0.65 → 0.91 m, and stops at about 1 m (the water ahead over his chest); rings round him as he wades.
A crate and a bottle dropped in float at the surface, a steel bar sank 2 m. The SUV driven in at 31 km/h: its engine
drowned at 0.47 m (wading depth 0.45) and the water slowed it to 8 km/h within a second; the scooter at 17 km/h
drowned at 0.24 m (0.22) and stopped within a second. No saves touched (all runs are self-tests).

### Approximations (said plainly)

- A body is its eight points, not its true shape; the surface's waves are three sines, not the drawn shader's.
- Very light things are capped in stiffness so a physics tick can't throw them out of the water: a 30 g sealed
  bottle floats deeper than it really would. Anything over a few hundred grams is unaffected.
- Road vehicles have no buoyancy (the brief: no unrealistic floating); with the engine dead on a sloping bed they
  still settle slowly deeper at a walking pace or less. No water fills a cabin; no currents.
- Karthik doesn't swim (the game has none): deep water is the edge he stops at, so no underwater camera or audio yet.

## 3. Stages 2–7 (27 November)

### Stage 2: puddles and flooded roads — `scripts/physics/floods.gd`, `city_potholes.gd`, `jeep.gd`

- **Dips**: each loaded tile's road centrelines are walked for sag points (lower than the road 25–60 m either side by
  over 0.45 m, the lowest of their stretch; never a flyover). In the rain they fill (about 1 cm a game minute, to
  0.4 m), and drain after (about 1 cm in four minutes). Their water is the city's water (water_physics.gd): wading,
  vehicles' drag and drowned engines, floating, all as stage 1. Drawn as a sheet of brown rainwater.
- **Puddles**: the potholes after rain: a wheel throws spray, a tyre at speed aquaplanes an instant; on foot, a splash.
- **Aquaplaning** (`jeep.gd aqua`): standing water 1–30 cm deep under the tyres over ~45 km/h lifts them: grip down to
  40 % at worst, back within a second of leaving it.

### Stage 3: the ground — `scripts/surfaces.gd`, `gait.gd`, `jeep.gd`, `city_streamer.gd forest_at`

New kinds for tyres and feet: grass, forest floor (the forest pockets), sand, rock, silt (the bed under any water: a
pond's, a flood's). Open ground, earth and forest floor turn to mud for tyres in the rain as they did underfoot.

### Stage 4: objects — `scripts/world/physics_profiles.gd`, `scripts/physics/impacts.gd`, `buoyancy.gd`

- Every movable is heard when it hits something: its material's knock made in code (wood, plastic, steel, card,
  stone; no recordings), louder the harder, lower the heavier (contact impulses and the velocity's change).
- New kinds: bucket, steel pot, bottle, plank, brick.
- The profiles' linear damping was 1.2–2.5, which made falls slow-motion (a crate from 1.2 m landed at 1.5 m/s);
  now 0.1, the air's, and friction stops a sliding thing (it lands at ~4 m/s, as √(2gh) says).
- Something falling into water splashes, by its speed and weight.
- Hinged doors: not done. The rooms' doors are part of each room's one mesh (tools/story_rooms.py); they need
  splitting out in Blender first.

### Stage 5: people and vehicles — `city_walkers.gd _struck`

His vehicle meeting someone walking: at a crawl they're pushed aside (and argue); faster, knocked down along its way,
on the ground a few seconds, then up and on (no one dies in this game). The vehicle loses the momentum it gave them
and jolts; a hard hit dents its front; people gather; it's a rash-driving challan; his stress goes up. The existing
stairs, slopes and falls tests (`--stairtest`, `--falltest`, `--sittest`) cover the rest of the characters.

### Stage 6: wind — `scripts/physics/wind.gd`

One wind for the city by the weather (clear 2 m/s, cloudy 4, mist 1, rain 7), in gusts, its direction turning
slowly. The tanks' waves follow it; light movables outdoors (under 4 kg) feel its drag (½ρCdA|w−v|(w−v));
leaves drift down and along in a breeze (none in the rain).

### Stage 7: debug and quality — `scripts/physics/phys_debug.gd`, `graphics.gd`

F7 (or `--physdebug`) draws the water outlines and flooded dips, floating things' points, the wheels' contacts, the
wind, and a readout (wind, wet, the ground under feet and tyres, water depth, aquaplaning, the engine, the physics
frame's cost). Presets: Low floats things on 4 points (one layer) instead of 8, and fewer leaves. `--nophysx` runs
the city without stages 2–7 (for measuring).

### Measured

STAGE_RESULTS

### Approximations (stages 2–7)

- A dip's water is flat and fills evenly (no flow along the road, no drains, nothing rising from a nala); its outline
  is a box round the stretch of road under its level.
- The wind is the same everywhere (no shelter behind buildings); a thing's area is its box's largest side.
- Impact sounds are made-up timbres pitched by mass, not the true object's ring.
- The vehicle's footprint for people is a box by kind; people are points at their feet; a person knocked down is
  moved, not simulated as a ragdoll.
- On Low, a sealed bottle floats upright rather than on its side (4 points can't tip it).

## 4. Not done

- Hinged doors (the rooms' doors must be split from their meshes in Blender first).
- Ragdolls; city traffic (the AI vehicles) meeting walkers (they already keep clear of them).
- Sand and rock tagged in the city's tiles (the city has neither as its own ground yet; the mountain drive uses its
  road graph's surfaces).
