# Humans: animation, locomotion, physics and faces, audit and plan (27 November 2026)

This answers two briefs: the human animation, locomotion and character physics overhaul, and the 150+ unique faces
system. Nothing in the game was changed to write this. Each statement is marked **measured** (a run, with the date),
**read** (from the code), or **not checked**. It builds on `KARTHIK_GAIT_2026-11-16.md`, `MOVEMENT_LAB.md`,
`PEDESTRIAN_FIX_2026-11-16.md`, `COMBAT_ANIMATION_REPORT.md` and `MASTER_AUDIT_2026-11-18.md`, and doesn't repeat them.

## 1. What already exists (the foundation is mostly there)

| Brief item | Exists | Where |
|---|---|---|
| Rig | MPFB2's 53-bone game rig on Karthik, the story cast and the crowd people (pelvis, spine_01–03, neck, head, arms, fingers, thigh/calf/foot/ball) with MakeHuman's own weights (read) | `tools/humans/story_cast.py`, `crowd_cast.py` |
| Idle | Idle (breathing, weight shift), Tired, IdlePocket after 8 s still, relaxed asymmetric hands, head looking about / at people (read) | `gait.gd`, `story_cast.py HANDS`, `story/head_look.gd` |
| Blinking, expressions | MakeHuman expression units as blend shapes on Karthik (skin, brows, lashes, teeth, tongue together); blinks every 2–6 s; poses eased (read) | `story/face.gd`, `story_cast.py face_rig`, `story/acting.gd` |
| Walking | five paces (slow 0.9, walk 1.4, fast 1.9, jog 3.6, sprint 5.6 m/s), each its own hand-keyed clip on clinical gait curves, BlendSpace1D synced, TimeScale so a cycle covers the ground (read); planted-foot slide −0.04 m/s at walk, feet 16–18 cm apart (measured 16 Nov) | `gait.gd`, `KARTHIK_GAIT_2026-11-16.md` |
| Running | jog and sprint are their own clips (lean, knee lift, flight), stamina (read) | `gait.gd` |
| Crouch | Z: Crouch / CrouchWalk clips, capsule shortened to 1.15 m, stands only with headroom (read; `--gaittest` crouch phases) | `player.gd set_crouch` |
| Foot IK | foot locking while a foot bears weight, stairs, ground plant (read) | `foot_ik.gd` |
| Hand IK, reach | two-bone arm IK, `reach(point)` (read) | `arm_ik.gd`, `reach.gd`, `player.gd reach` |
| Collision | CharacterBody3D, capsule r 0.25 m, step-up probe, slopes slower; 10 stairs up in 4.7 s, down 6.3 s, 15 cm kerb, 10°/20° ramps, 0.9 m corridor (**measured today**, movement lab) | `player.gd`, `tests/movement_lab.gd` |
| Sitting | walk to the seat, SitDown, Sit, StandUp (read; `--sittest` pictures) | `player.gd sit_down_at` |
| Falls | knock / downed (animated, no physics) and get-up in the combat set (read) | `player.gd knock`, `COMBAT_ANIMATION_REPORT.md` |
| Scooter | rider IK and pose, getting on/off walked to the seat (read) | `drive/rider_ik.gd`, `city_test.gd _get_on_bike` |
| Gestures, tasks | crowd clips: Phone, PhoneLook, WalkPhone, WalkCarry, Namaste, Wave, Nod, Wobble, Shake, Point, Shrug, Argue, Laugh, Fold, sweeping, pouring tea, typing, writing, eating, combat set (read) | `crowd_clips.py`, `crowd_clips.gd`, `crowd.gd` |
| Eating, brushing | full systems with props (read) | `eater.gd`, `brush3d.gd`, `dine3d.gd` |
| NPC steering | rays at knee and chest, round parked vehicles, keep left, personal gap; 0 on / in / floating vehicles at 18:00 (measured 16 Nov) | `ped_steer.gd`, `city_walkers.gd`, `citizens.gd` |
| NPC LOD | far walkers moved a quarter as often; citizens' bodies put away past 100 m (read) | `city_walkers.gd`, `citizens.gd` |
| Faces | MakeHuman face targets per person (`quality.face_shape`), GNM statistical head (5 000 scans, identity + expression decoders) used for the heroine, hero close-up faces, CC0 skins, strand hair, stubble (read) | `quality.py`, `gnm_head.py`, `hero_face.py` |

## 2. Problems found

### Animation and locomotion
1. **No real state machine.** `gait.gd` is a BlendSpace1D plus hand-mixed weights (`_turn_w`, `_crouch_w`, `_tired_w`,
   `held` flags); sitting, eating, the hospital, scenes each take the AnimationPlayer over and the tree "goes quiet"
   (read). Transitions between those owners are cuts or tweens, not blends. This is the main foundation gap.
2. **No jump, fall or land clips.** Space sets `velocity.y = 4.2` and the walk clip keeps playing in the air (read).
3. **No ragdoll anywhere** (no PhysicalBone3D) (read). Falls are keyed clips only.
4. **NPCs have no foot IK** (only the player and the person_custom test use `foot_ik.gd`) (read): crowd feet on kerbs,
   stairs and slopes are not placed. Their Walk has one stride per model (`crowd.gd STRIDE`), not the five paces.
5. **No turn-before-moving for NPCs, no NPC stopping clip** (read: walkers turn as they go).
6. **Missing actions** from the brief: opening doors, jump/land, looking behind, surprise/fear/pain/injured locomotion,
   handshake, sleeping, getting into and out of a car (the scooter exists), climbing (read).
7. **Movement lab is stale**: it reads the clip as `""` (the lab's model isn't resolved by `gait.gd`), so it no longer
   measures slide; the run test asks 4.2 m/s, but the jog is now 3.6 and sprint 5.6 (`t_to_90 = −1`) (**measured
   today**). 20 Godot warnings a run from unnamed BlendSpace1D points (`gait.gd:118`).
8. **Not checked yet**: slide at jog and sprint (too few samples at the old frame rate), slide while turning on stairs,
   hand penetration on reach, crouch walk into low geometry, every NPC model's rest pose / bone roll / wrist twist.

### Rig
9. MPFB's rig has **no twist bones** (upperarm/forearm twist), so forearm rotation candy-wraps the wrist (read: the
   53-bone game rig). The rest pose stands splayed (hips 23 cm, ankles 42 cm), handled in each clip by `legs_under`
   rather than in the rest (read). **Not checked per model**: elbows/knees under bending, shoulder deformation with
   arms raised, finger directions on all 71 people models.
10. **Three rig families**: the MPFB game rig (cast, crowd), an 18-bone rig without fingers (`person_*.glb`,
    `street_*.glb`, statues), and the Sketchfab people (`sf_*`, `sfa_*`, their own rigs) (read). The brief's "same
    framework for all NPCs" needs either retargeting or retiring the older two.

### Faces
11. **About 40 distinct faces exist, not 150**: 13 story cast, 12 crowd (`crowd_m1–6`, `w1–6`), ~15 street and
    Sketchfab people (read). A busy room shows the same 12 crowd faces again and again: the clones the brief objects to.
12. **Each person is a whole model** (~8 MB a glb, 590 MB for 71) (read). 150 more done that way would be ~1.2 GB and
    far too much memory for an 8 GB M1. Faces need to be data on a shared mesh, not more models.
13. **Expressions only on Karthik** (and whoever `face_rig` was run on): crowd people have no blend shapes and so no
    blink or talking mouth (read).
14. **No saved identity per NPC**: crowd and walkers pick a model by position (the same each visit) but there's no
    FaceProfile record (read).

## 3. Plan

### Animation (in the brief's order; each stage tested in the game, pictures front/back/side/close, committed)
| Stage | What | Files |
|---|---|---|
| A0 | Fix the movement lab (resolve the clip, test at 3.6 / 5.6, name the blend points) so every later stage is measured | `tests/movement_lab.gd`, `gait.gd` |
| A1 Rig | Audit script over all three rig families: bone axes, rolls, rest pose, limb lengths, per-joint bend test with deformation pictures. Add forearm/upper-arm twist (corrective, driven in Godot from the hand's twist, so the glbs aren't rebuilt unless a weight fix needs it) | new `tests/rig_audit.gd`, `tools/humans/` |
| A2 Stand/walk | Replace the ad-hoc mixing with one `AnimationNodeStateMachine` (locomotion BlendSpace inside), as a reusable `locomotion.gd` both player and NPCs use; walking-while-carrying/phone/talking as upper-body layers (Blend2 on a bone filter) | `gait.gd` → `locomotion.gd` |
| A3 Run | acceleration curves into the blend, start/stop clips, lean into turns; measure slide at 3.6 / 5.6 | `story_cast.py` clips, `locomotion.gd` |
| A4 Crouch | stand↔crouch transition clips, crouch turn, inspect and pick-up from crouch, cover against cars/walls | clips, `player.gd` |
| A5 IK/physics | Jump/Fall/Land states; hand IK with contact (no penetration); look-at; ragdoll only for falls and hits, blended back to the get-up | `foot_ik.gd`, `arm_ik.gd`, new `ragdoll.gd` |
| A6 Actions | doors, car enter/exit, look behind, handshake, surprise/fear/pain, sleep, desk/counter, stairs carry | clips + interaction hooks |
| A7 NPCs | the same `locomotion.gd` on crowd/citizens: five paces, turn-then-go, stop clip, foot IK near the camera only; retire or retarget the 18-bone people | `city_walkers.gd`, `citizens.gd`, `crowd.gd` |
| A8 Perf | animation LOD (near: full + IK; middle: tree at 15 Hz, no IK; far: one clip at 5 Hz or a baked impostor), measured with `--cpusplit` at the six places | all of the above |

### Faces
The design that fits 150+ on 8 GB: **one head mesh per sex with an identity basis as blend shapes**, the way GNM
itself works (a template plus identity offsets). Each NPC is a small FaceProfile (about 30 weights, skin, hair,
facial hair, age), not a model.

| Stage | What |
|---|---|
| F1 | Decide the head: GNM (best realism, scanned; its own topology, must be fitted onto the MPFB neck as the heroine was) or MPFB/MakeHuman (already on every body; its face targets as the basis). Prototype both on 12 faces each, pictures side by side, your choice |
| F2 | Bake the chosen basis (~30 identity shapes + the expression units) into one shared head per sex, LOD0/1/2 |
| F3 | Modular hair and facial hair (separate meshes, shared materials), skin set by tone/age (atlas) |
| F4 | `FaceProfile` resource + `faces.json`: 75+ men, 65+ women, 10+ elderly/distinctive; story cast keep their own hand-made faces; persistent by NPC id in the save |
| F5 | Gallery scene: each face front, three-quarter, side, neutral and smiling; an automatic duplicate check (distance between faces in landmark space, flagging pairs too close) plus my own look at every sheet |
| F6 | Distribution by area (Gandhipuram, Race Course, Kotagiri...) and by occupation; expressions/blink only within ~15 m |

## 4. Decisions needed from you

1. **Order.** Your directive ranks gameplay above character quality. Both briefs are weeks of work. I suggest the
   animation foundation first (A0–A2, the state machine), then faces F1, alternating.
2. **The head for the faces** (F1): GNM or MakeHuman: I'd prototype both and show you.
3. **The older people models** (18-bone `person_*`, `street_*`, and the Sketchfab `sf_*`): retarget them to the
   shared framework, or replace them with MPFB people over time.
4. **Uncommitted work in the tree** from another session: `tools/humans/story_cast.py`, `quality.py`, several people
   glbs and the `karthik_pocket_*` pictures. The animation stages edit `story_cast.py`; I'd like to know whether that
   work is still in progress before touching it.

---

# Stages A0–A2: results (27 November 2026)

Everything here was measured in the running game (`tests/movement_lab.gd` headless at 60 fps, and the city with
`--gaittest`, `--sittest`, `--falltest`, `--story --storyfrom=138 --stairtest`, and the Day 4 story stretch).

## A0: the movement lab measures what you see

- **Foot slide** is now measured on the *drawn* pose (after the foot IK), on the point of the foot that's down: the
  heel or the ball, whichever is within 2.5 cm of where it rests standing (`player.gd _measure_slide`). The old
  measure followed the lower ankle, which rolls forward over the ball at every push-off; it read −0.04 m/s while the
  toe really dragged back ~25 cm a step.
- Walk, jog and sprint are tested at the game's paces (1.4, 3.6, 5.6 m/s); the run test asked for 4.2, a speed that
  no longer exists.
- New lab tests: **snapping** (the most any bone turns in one drawn frame), **sitting down and getting up**,
  **jumping**, **walking off a 1.2 m ledge**. The blend space's points are named (20 warnings a run gone).

## A1: the rig audit (`tests/rig_audit.gd`, all 71 people models)

| Family | Models | Finding |
|---|---|---|
| MPFB game rig, 53 bones | Karthik, the 12 other story characters, the 12 crowd people, the clip files | **Sound.** Left and right limbs identical (0.0 cm), every vertex weighted, weights sum to 1, no weight far from its bone, bone axes point at their children. 15 finger bones a hand, 13 face blend shapes on the cast. No twist bones (see below). The rest pose stands splayed (ankles 32–43 cm), which the clips handle. |
| Sketchfab rigs (`sfa_*`, 22–89 bones) | 12 | Their own rigs. Some have twist bones; some have 0–3 finger bones; `sfa_man_office` has 2.9 cm left/right limb difference. The saree models carry cloth weighted to the legs (flagged "far from bone" by design). |
| 18-bone simple rig (`person_*`) | 7 | No fingers or toes; the older resort/statue figures. |
| No skeleton (`sf_*`, `street_*`) | 25 | Baked statues (poses frozen in the mesh). |

**The rig was not the cause of the bad movement; the clips were.** Nothing in the MPFB rig needed repair. Missing
twist bones remain a limit for wrist turns (a forearm turned far will pinch); that's for stage A6 (reaching,
phones), where wrists turn.

## A2: the foundation fixed

### 1. The walk and run clips: each foot on a path over the ground
**Root cause of the sliding:** the Loco clips were built from joint-angle curves (hip, knee, ankle over the gait
cycle). Angle curves don't keep the foot that's down still: it moved under him at an uneven speed, and the toe
dragged back ~25 cm as he pushed off. Foot locking hid part of it at a walk and none of it at a run (it's off over
2.6 m/s). No stride number could match it.

**Fix** (`tools/humans/story_cast.py` `FOOT_PATH`, `legs_path`): each foot's path is laid out over the ground and the
leg reaches it with two-bone IK, the knee forward. While a foot is down its point of contact moves back at exactly
his speed: heel strike with the toes up, flat, then up onto the ball with the toes flat. Once the shoe has bent its
25°, the foot rolls over the toe tip. Then the foot swings forward on a smooth curve. The hips come down only as far
as the legs need, held to a 4 cm rise and fall at a walk; in a run the knee gives on landing and he flies between
steps. Each pace sets its stride itself: slow 1.12, walk 1.45, fast 1.80, jog 2.62, sprint 3.63 m a cycle. Cadence at
a walk is now 116 steps a minute (it was 132).

`tools/humans/karthik_loco.py` makes only these clips, plus Jump, Fall and Land, from a cached Karthik
(`build/karthik_rig.blend`, built once in ~15 min). It exports them alone as `story_karthik_loco.glb` (0.36 MB);
his model, face and clothes are untouched. `gait.gd` uses them in place of his own (`--oldloco`: the old ones).

| In the clip (Blender, `LOCOPATH`) | before | after |
|---|---|---|
| planted foot's motion, walk (m a cycle, median) | 0.862 | **0.000** |
| slow / fast / jog / sprint | 0.62 / 0.78 / 1.47 / – | 0.000 / 0.001 / 0.013 / 0.064 |
| hips' rise and fall, walk | 14.7 cm | **4.6 cm** (people: ~4–5) |
| toe under the ground, walk / jog / sprint | 0 / 1.0 cm / – | 0 / 0.3 / 3.1 cm |

| In the game (movement lab, planted foot, m/s) | before | after |
|---|---|---|
| walk 1.4 m/s | 0.40 (−0.39 along his way) | **0.00** |
| jog 3.6 m/s | 0.90 (−0.73) | 0.18 (+0.14) |
| sprint 5.6 m/s | 1.32 (−1.12) | 0.37 (+0.28) |

On the street (`--gaittest`; the city runs at ~15–20 fps, so few samples), along his way: slow −0.56 → +0.04, walk
−0.13 → −0.02, fast −0.42 → +0.08, jog −1.08 → +0.03, turning 180° +0.92 → +0.09.

### 2. Every exported loop stuttered once a cycle
The exporter writes the clip's first frame at 1/24 s, so in Godot every loop held one pose for 1/24 s (a hitch every
step) and ran 4 % long. The new clips are exported from 0 (`export_anim_slide_to_zero`). For the older clips Karthik
plays (Idle, Crouch, Tired...), `gait.gd seamless()` shifts them on load when the held frame is there. **The crowd and
cast clips from the same tools have the same hitch** (not changed yet: stage A7).

### 3. Clips depended on what was built before them
`story_cast.clip` posed each frame with the clip's own action still assigned, so every update re-applied the keys
already made. A pose came out differently depending on the clips built before it: forearms twisted up to 160° in the
first air clips, 27° in the walk. The poses are now built with no action and keyed afterwards (fixed in
`story_cast.clip` too, for the next cast rebuild).

### 4. The state machine
`gait.gd` is now one `AnimationNodeStateMachine` under the hand layers:
- **Locomotion** (the speed blend: idle, slow, walk, fast walk, jog, sprint, turning on the spot, tired, hands in
  pockets)
- **Crouch** (still and crouch walk)
- **Jump, Fall, Land** (new clips)

The states cross-fade (0.1–0.3 s). Jump goes to Fall when it ends; a landing plays out and goes back to Locomotion by
itself. Walking off an edge goes straight to Fall, and a kerb's step down doesn't count. Tested: a jump goes Jump →
Fall → Land → Locomotion; the ledge goes Locomotion → Fall → Land → Locomotion. With the old clips the state machine
gives the same numbers as the old tree, so nothing regressed.

### 5. No snap when the owner changes
Sitting, eating, the hospital, scenes and fights play clips on the AnimationPlayer while the tree steps aside, and
each change of owner cut from one pose to the next. Godot's pose capture only blends value tracks, not bones, so it
can't help. `scripts/pose_fade.gd` sits first under his skeleton: when the owner changes (tree on/off, the player's
clip changed) it fades from the pose that was showing over 0.3 s, and the foot IK then works on the blended pose.

| Biggest turn of any bone in one drawn frame | before | after |
|---|---|---|
| sitting down | 39.3° | **7.7°** |
| getting up | 61.9° | **7.7°** |
| jump / ledge (air clips) | – | 15.1° / 14.6° |
| walking (for comparison) | 13–15° (the swinging leg) | 13° |

### Regression checks (the game)
Sitting and getting up, the push/fall/get-up, the stair climb in the story (`--storyfrom=138`), stairs, kerb,
slopes, corridor and reverse in the lab (all unchanged), and the Day 4 story stretch (`--storyfrom=91 --storyskip`:
bail signed, on to step 99). No script errors in any run.

**Not checked yet:** after the sitting and fall tests print "done", Godot aborts on quit with a mutex error. I haven't
checked whether this happens without these changes.

### Pictures
`docs/shots/loco/`:
- `game_{walk,jog}_{side,front,rear}_before_after.jpg`: the game, the same street; top row before, bottom row after.
- `sheet_walk_side.jpg`, `sheet_walk_front_back.jpg`, `sheet_jog_side.jpg` (jog, then sprint), `sheet_air.jpg`:
  the new clips in Blender, eight moments a cycle.
- `game_sit_fall.jpg`: sitting, getting up, the push and fall, in the game.

### Still to do in these stages
- **Crouch walk slides** (+0.56 m/s on the street): it's still the old angle-curve clip. Stage A4 remakes the crouch
  on foot paths.
- **Sprint:** the forefoot strike lets the toe 3 cm into the ground, and the foot creeps forward +0.28 m/s.
- **Shoes** look a little long and pointed when the swinging foot is fully pointed in a run.
- **Air clips** are a first pass (the arms are simple).
- **The NPCs** (crowd, citizens, cast actors) still play their old Walk with the held frame (stage A7).

---

# Stages A3–A4: starts, stops, running, crouching (28–30 November 2026)

Measured as before: the movement lab (headless, 60 fps) and the game. New lab windows (`LABONLY=starts,crouch`) cover
starting, cruising and stopping at each pace, and the crouch from start to finish. In each window the lab records
three things: the planted foot's slide, the most any bone turns in one drawn frame, and how low the ball of the foot is
drawn under the floor (it rests at +0.8 cm standing).

## What was wrong, and the fix

### 1. Every Blender clip depended on the clips built before it
**This was the root cause.** `story_cast.rest()` reset each bone's rotation and location but not its scale, while
every pose is set by matrix, so rounding left a scale behind that leaked from one pose into the next. The sprint's
3 cm toe dip and 0.064 m-a-cycle slide, and the crouch walk's 2.9 cm, came from the clips posed before them. Measured
alone, they were clean. Now `rest()` resets the scale too (`tools/humans/story_cast.py`). Every clip measures 0.000–
0.002 m a cycle and 0.0 cm of toe in the ground. **This affects every clip story_cast has ever built** (the cast, the
crowd); they'll be clean from their next rebuild.

### 2. The foot IK popped at every start and stop
Starting and stopping turned a knee or thigh 29–39° in one frame. There were three causes, all in `scripts/foot_ik.gd`:
- **Switched on with no blend:** its influence jumped from 0 to full the moment the first foot locked. It's now
  eased.
- **A held foot let go snapped back:** it jumped up to 30 cm to where the clip had it. It now blends back from where
  it was held.
- **A foot let go for over-stretching was grabbed again the next frame** at the new spot, which is a jump. It now
  isn't held again until it has lifted.

### 3. Feet went into the ground while two poses blended
Blending joint by joint, from standing into a walk, from a walk into a jog, or between standing and crouching, put
the ball of a foot 5–8 cm under the floor. The foot IK now works at every pace while he's on the ground and the walk
tree has his clips (it stays out of sitting, scenes and fights). It lifts a heel or ball that's below its standing
height. The two-bone IK let the foot roll with the shin, so a new `scripts/foot_align.gd` runs after it and lays each
foot back the way the clip had it. The standing ball height is learned as a smoothed value; the first version learned
the lowest, which caught the low frames just after a stop.

### 4. The crouch on foot paths
The old crouch clips turned the joints by angle. The new Crouch and CrouchWalk (`tools/humans/karthik_loco.py`) use
the same foot paths as the walk:
- a 0.70 m step and a long double support
- feet 24 cm apart and turned out 12°, the knees over the toes
- hips 30 cm down, the chest over the knees, the head up, the hands by the knees, a breath and a weight shift standing

The foot is also rolled to put its toe tip where the path wants it (`_leg_to(..., tip)`); aiming by the ball alone
let the shoe twist under a steep shin. The game plays them at 0.70 m a cycle (`gait.gd crouch_cycle`).

A bug from this stage was caught too: `use_path_clips` counted the swapped crouch clips as paces, so it returned
false and the walk fell back to the old stride lengths.

## Results (movement lab)

| | before | after |
|---|---|---|
| start walking / jogging / sprinting: worst bone turn in a frame | 29° / 35° / 18° | 7° / 16° / 17° (a run's stride: 15–17°) |
| stop from a jog / a sprint | 35° / 39° | 15° / 16° |
| ball of the foot under the floor (worst, all windows) | 5–8 cm | ≤ 0.7 cm under its standing height |
| crouch walk, planted foot slide | 0.69 m/s | **0.04** |
| crouch turn | 0.49 m/s | 0.14 |
| crouching down / getting up, slide | 0.22 / 0.17 m/s | 0.01 / 0.03 |
| crouch down / up, foot under the floor | 4.9 / 6.1 cm | 0.1 / 0.2 cm |
| walking, worst bone turn in a frame | 13° | 7.6° |
| sitting down / getting up | 7.7° / 7.7° | 7.7° / 7.7° (unchanged) |

**Under a 1.3 m bar** (new lab test): crouched, he walks under it; standing there is refused (no headroom); he
crouch-walks out the far side and stands.

Unchanged and passing: stairs up and down, kerb, 10° and 20° slopes, 0.9 m corridor, reversing, a jump (Jump → Fall
→ Land → Locomotion), walking off a ledge (Locomotion → Fall → Land → Locomotion).

## In the game
- `--gaittest` on the street, along his way: crouch walk +0.02 m/s (was +0.56), walk +0.04, fast +0.02, slow +0.01.
  The jog and sprint phases ran into something on the street, so they aren't comparable.
- `--sittest`, `--falltest` and `--story --storyfrom=138 --stairtest` all complete.
- The Day 4 story stretch (`--storyfrom=91 --storyskip --storystop=99`): bail signed, on to step 99.
- No script errors in any run.

Pictures (`docs/shots/loco/`): `sheet_crouch.jpg` (Blender, the crouch still and the crouch walk) and
`game_walk_side_a4.jpg` (the walk on the street). The game test's crouch pictures were blocked by a wall where it left
him, so none is included.

## Still open
- **Jog and sprint creep +0.15–0.29 m/s along his way in Godot only.** The Blender clips hold the foot to 0.002 m a
  cycle, the loops are exactly one cycle long, and the walk shows no creep with locking off. The cause isn't found
  yet; it isn't the clip length, the toe tip, or the foot locking.
- **No dedicated run-stop or run-start clips.** Starts and stops are the speed blend with the foot IK, so they're
  smooth now but generic.
- **Crouch interactions** (inspecting evidence low, picking up from a crouch, cover against cars and walls) are
  stage A6.
- **The cast and crowd clips** need a rebuild to pick up the `rest()` fix and the held-frame fix (stage A7).

---

# Stages A5–A6: results (30 November 2026)

Measured in the movement lab (`tests/movement_lab.gd`, headless at 60 fps; `LABONLY=fall,reach,look,acts,pick`) and in
the game (`--falltest`, `--story --storyfrom=9 --interacttest`, `--story --storyfrom=582 --fighttest --fight1v1`,
`--sittest`, the Day 4 story stretch).

## A5: IK and physics

| | before | after |
|---|---|---|
| **A hard knock** (a car, a shove, a fall of 2.5 m or more) | the whole model tipped over stiff, as one plank | **a ragdoll** (`scripts/ragdoll.gd`, Jolt): 11 physics bones, about 65 kg in all, cone joints at the hips, shoulders, waist and neck, one-way hinges at the knees and elbows. He goes limp and lies still within 1.4–3.4 s (no bone faster than 6 m/s, no body more than 1.8 cm into the floor), then gets up from the pose he lies in with GetUp or GetUpF (on his back or front), the pose faded into the clip, his capsule back on |
| **A hand on a door, wall or switch** | the wrist went to the point, so the fingers went 10.6 cm into the wall | the hand rests on the surface (`reach.gd` + `arm_ik.gd`): the wrist stops a hand short, the fingers lie along the surface, the palm faces it. Deepest finger 0.3 cm (right hand) and 0.0 cm (left). People aren't surfaces: a hand held out to a seller stays held out |
| **Looking** | the head alone, 60° each way | shared down the spine (chest 15%, neck 30%, head 55%); `gait.look_back()` turns his face 107° over his shoulder, smoothly (at most 2.5° a frame), and back to 2° from straight ahead |

Bugs found while making the ragdoll:
- Godot's `body_offset` takes the body in the bone's frame. With it inverted, the capsules sat off the limbs and his shins
  sank 40–50 cm into the floor.
- Bone poses read outside the modifier pass are the animation's, not the simulation's. So the get-up first started from
  his standing pose; it now uses the drawn pose, captured on `skeleton_updated`.
- Re-rooting the lying pose under his new position puts a turn into the Root bone, which moves no mesh. The lab measures
  falls in world space so that doesn't read as a jump.

## A6: actions

- **`player.pick_up(point)`:** a new PickUp clip (`karthik_loco.py`). Feet planted, a deep squat folding at the hips, the
  right hand down to the ground and the left on the knee. The hand IK lays the hand on the object at the low point. In
  the lab the palm ends 12 cm from the object (the clip alone stopped 56 cm short), no finger goes into the floor, and he
  stands again. Objects more than 0.75 m away are refused.
- **`player.reach()` low down:** under 0.75 m he crouches first; under 0.35 m he uses the pick-up. Low desk drawers now
  get a real reach (in the office the hand gets within 3 cm of the pull); before, they opened with no reach at all.
- **`player.act(kind)`:** wave, point, handshake, namaste, nod, wobble, shake, shrug, nervous (fear), hit (pain), stagger
  (four ways), relief, laugh, comfort, give, and a new Surprise clip (a start: shoulders up, hands to the chest, leaning
  back). Each is handed over and back without a snap. One-time reactions end after one pass, and walking off ends any of
  them. The most any bone turns in a frame is at most 11° in every one (after the crowd rebuild below).

## The crowd's clips rebuilt
The same two `story_cast` bugs (poses built with the clip's action assigned; `rest()` not clearing scale) had corrupted
the men's crowd clips (`crowd_clips_m.glb`, used by every crowd man and by fights). In 31 of 76 clips a bone turned up to
72° from one key to the next, among them GetUp, GetUpF, KnockDown, HitReact, the staggers and the dodges. Rebuilt with
the fixed tools (`crowd_clips.py --manonly`; the women's file, which another session is changing, was not touched):
**7 of 76** left, all fast strikes (uppercut, haymaker, kicks, hooks) plus one foot in GetUp. In the reactions: hit 135°
→ 11°, stagger-left 175° → 10°, stagger-right 139° → 10°, relief 116° → 5°. The godown fight (one man) plays through:
hits, staggers, a knock-down, the ledger kept.

## Regression checks
Lab: walk, jog, sprint, stairs, slopes, kerb, corridor, sitting (7.7°), jump, ledge, crouch walk and the low bar, all
unchanged. Game: the office interaction test (all 11 things), the street fall test (light push → stumble; hard push →
ragdoll → up; a 4 m drop → limp), the fight, sitting, and the story stretch (bail signed, step 99). No script errors.

## Still to do
- **GetUp clip:** its right foot turns 58–70° in a frame at about 0.5 s and dips 13–18 cm into the floor partway through.
  That's in its hand-made keyframes (`crowd_clips.py` floor_move).
- **Pick-up:** a 25° one-frame jump in the forearm as he rises, while the hand IK lets go.
- **Not started:** getting into and out of a car (the scooter exists), sleeping, desk work for Karthik, an injured walk,
  climbing.

---

# Stages A7–A8: everyone's walk, and animation by distance (30 November 2026)

## A7: the NPCs walk on the foot paths

**What was wrong.** Every NPC system (street walkers, named citizens, indoor walkers, room crowds, the story's actors)
played each model's own `Walk`. Those clips were built by joint angles with the two `story_cast` bugs, they held a
frame every cycle, and each system sped them up by a guessed stride: 1.25 m (walkers, citizens), 1.18 (the cast), 0.85
(sarees). Measured on all 24 crowd and cast models walking at 1.3 m/s (`tests/npc_walk_test.gd`):
- the planted foot slid **0.64 m/s on average, 1.11 at worst** (Karthik's old Walk under the actors' 1.18)
- the lowest foot floated or sank **up to 7.3 cm**

**The fix:**
- **One set of foot-path clips per sex.** `tools/humans/karthik_loco.py --who m1|w1 --npc` builds a crowd man and a
  crowd woman (any crowd or cast person can now be built from a cached rig) and exports `Walk`, `WalkShort` and `Run`
  alone: Karthik's paths, with `WalkShort` at 0.72 of the stride for a saree or a veshti.
  `npc_loco_m.glb`/`npc_loco_w.glb` are 0.17 MB each.
- **`scripts/people/npc_loco.gd`** maps them onto any person of the crowd's 53-bone rig as the library `npc`:
  - only the bones' rotations carry over, plus the hips' position, scaled by the leg-length ratio. The shorter
    person's hips sit lower by the same proportion, which is what keeps the feet on the ground.
  - one library per model, shared by everyone made from it (memory)
  - `stride(person, clip)`: the source stride × the leg ratio × the person's size, which the walkers vary by ±5%
  - who has short steps (a saree or veshti) and who is a woman comes from the cast and crowd lists
  - the Sketchfab people (other bones, other axes) and the old 18-bone `person_*` keep their own clips
- **Wired into every NPC system:** `city_walkers.gd` (the clip, and its speed from the walker's real pace each frame),
  `citizens.gd`, `room_walkers.gd`, `crowd.gd` and `actor.gd` (the story's people). Walkers on the phone or carrying a
  bag still play those clips.

| 24 crowd and cast models at 1.3 m/s | old clip, old stride | foot-path clip, own stride |
|---|---|---|
| planted foot slide, mean | 0.64 m/s | **0.02 m/s** |
| planted foot slide, worst person | 1.11 m/s | **0.04 m/s** |
| lowest foot off the ground, worst | 7.3 cm | **1.5 cm** |

Strides come out between 0.98 m (Raghavan in his veshti) and 1.51 m (Ashwin).

## A8: animation by distance

**`scripts/people/anim_lod.gd`.** Every city person who gets the shared walk or the crowd clips is registered. Their
AnimationPlayer is switched to manual and advanced by one runner:
- every frame under 20 m
- 30 times a second at 20–45 m
- 10 times a second at 45–90 m
- 5 times a second beyond that
- 4 times a second when the camera can't see them; not at all when they're hidden

Updates are staggered across frames, and the time owed is carried, so a walk keeps its step. The player, the story's
actors and Karthik's fight clips are left out. `--noanimlod` turns it off to compare.

**Measured** (`scenes/anim_lod_bench.tscn`: 150 crowd people walking, 120 from 5 to 150 m in front of the camera and 30
behind):

| | off | on |
|---|---|---|
| players advanced a frame | 150 | 18–30 |
| headless, process time (median of three pairs) | 3.8–3.9 ms | 3.4–3.8 ms |
| windowed, frames a second (three pairs) | 45 / 15 / 56 | **88 / 60 / 145** |
| windowed, render CPU time | 5.1 / 7.5 / 3.5 ms | 2.9 / 4.1 / 0.35 ms |

The animation sampling itself is cheap native code (the headless saving is only ~0.3 ms). The saving comes from not
re-posing and re-skinning far and unseen people every frame. Windowed runs on the M1 are noisy: one earlier run with it
off reached 145 fps, so these are three paired runs, not a precise figure. They all point the same way. Metal reports
no GPU time.

In the city, at the default street spot, there are only 31 animation players, and pausing all of them saves ~1 ms of
an 81 ms frame (`--cpusplit`). Animation isn't the city's bottleneck; traffic and scripts are (see
`MASTER_AUDIT_2026-11-18.md`).

## Tested
- **The NPC walk test** (above), all 24 models.
- **`--walkertest`:** walking, pausing, crossing and kerbs as before, 0 off the ground. One "stuck" walker, which is
  the walkers' movement (not changed here).
- **`--citizentest=09:00 --pedcheck`:** 2,000 checks, 0 floating, 0 sunk, 0 on a vehicle; 1 in a parked vehicle, 1 in
  street furniture, 9 walk-throughs. That's the NPCs' steering, not their animation (open below).
- **The Day 4 story stretch:** the actors walk on the new clips; bail signed, on to step 99.
- **No script errors.**

Picture: `docs/shots/loco/game_npc_walk_a7.jpg` (crowd men and women walking on the foot-path clips, near and far, in
the benchmark scene; the walker test's own picture came out inside a wall).

## Still open
- **Old clips still in use:** walkers on the phone or carrying a bag (`crowd/WalkPhone`, `crowd/WalkCarry`), the
  Sketchfab people (12 models, their own rigs) and the drive scene's 18-bone `person_*` pedestrians.
- **NPC steering:** the occasional walk-through, or a person standing in a parked vehicle or street furniture
  (`--pedcheck`). That's movement, a separate fix.
- **No turn-in-place or stop clip for NPCs.** They slow over ~0.6 s and turn as they walk.
- **No foot IK for NPCs** on stairs or kerbs (the paths assume flat ground).
- **The level-of-detail tiers are fixed** (20 / 45 / 90 m), not tuned per place, and the windowed gains above are from
  noisy runs.
