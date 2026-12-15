# Sound effects and visual effects: plan (2026-12-15, the user: "mainly i need vfx for everything", meaning both)

## What exists (quick audit)
- **Sound, all synthesized in code** (no files): street ambience (`city/street_sound.gd`), rooms (`city/room_sound.gd`),
  fights (`combat/combat_fx.gd`), things hitting things (`physics/impacts.gd`), his car (`drive/jeep.gd`),
  traffic (`city/city_traffic.gd`), footsteps (`gait.gd`), and the phone, news, tasks and table in `story/`.
- **Visual effects, a few particles made in code:** rain (`city/city_weather.gd`), splashes (`physics/splash.gd`), wet
  footsteps (`gait.gd`), the jeep's smoke, wind. The **Effekseer** addon is installed but has **no effects**.
- Gaps found by search (to confirm by playing): no thunder or lightning, no sirens beyond one, no phone ringtone,
  no exhaust smoke on traffic, little dust (dirt roads, braking, fights), no hit sparks or dust in fights, no muzzle or
  glass-break visuals, no headlight glow or flare, no mist volumes for the hills.

## Approach
- **Sound:** keep the code-made sounds, and add real recordings where code sounds thin (doors, engines, sirens, horns,
  phone, crowd, thunder). Sources: free for a sold game, ask before each download. Kenney (CC0), Freesound (CC0 filter),
  Pixabay sound effects (Pixabay licence), and the Sonniss GDC bundles (royalty-free, commercial, no credit).
- **Visual:** Godot particles and shaders made in code (like rain and splash), one small file per effect:
  dust, exhaust, hit sparks, glass, smoke, headlight glow, mist, lightning. Effekseer only if a CC0 effect beats ours.
- Everything is quiet and small enough that it never pulls attention from the play (the same rule as the music).

## Groups, to do one at a time (the user picks the order)
1. **Driving:** exhaust, dust and tyre smoke on braking, rain on the car, headlight glow, horns, sirens, engine starts.
2. **Fights:** hit dust and sparks, a camera shake on heavy hits, better impact sounds, a cloth swish.
3. **Weather and world:** thunder and lightning, mist in the hills, temple bells, birds and crowd near markets.
4. **Story moments:** phone ring and notification, door open and close, papers, keys, the court gavel, jail doors.
5. **UI:** soft clicks and confirms for the phone and the menus.
