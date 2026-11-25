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

## 3. Next stages (not started)

2. Puddles and flooded roads: rain pools in road dips, tyre spray and grip in them, the wet-road traction already
   there extended (surfaces.gd "wet_road" for tyres too).
3. Surfaces completed: sand, rock, forest path in `surfaces.gd` and tagged in the tiles; mud at the ghat.
4. Objects: the 16 Nov plan's physics profiles for every room's movables; doors on hinges with limits; falling and
   stacking tested; impact sounds by speed and material.
5. Characters and NPCs: stairs and slopes tests; NPCs and vehicles colliding (the walkers are kinematic today);
   ragdoll only where it serves (falls).
6. Wind: vegetation sway already in shaders; light objects pushed by wind; falling leaves.
7. Debug and quality: a `--physdebug` overlay (collision shapes, contacts, buoyancy points, wheel contact), low /
   medium / high physics quality, the per-stage performance measured on the M1.
