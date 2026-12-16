# Every sound effect and visual effect the game needs (2026-12-15, for the user's approval before anything is downloaded)

How to read it. **Have** = already in the game, sound made in code or particles. **Need** = missing.
**Source**: *code* (made in code, no download), *file* (a free recording to download: CC0 or Pixabay, asked first), or
*both* (a recording, varied in code). **A** = must have, **B** = nice to have.
The rule for all of it: small and quiet, never pulling the eye or ear from the play.
Built from the game itself: the story steps (235 talks, 162 home, 97 drives, 26 meets…), the rooms (home, police
station, prison, Raghavan's office, court, co-op bank, CCTV shop, godown, showroom), and the systems already there.

---
## 1. Driving and the road
| Effect | Kind | Status | Source | Pri |
|---|---|---|---|---|
| His car: engine, gears, road noise by surface, tyre squeal, horn, crash crunch | SFX | Have | code | |
| Tyre smoke, dust, spray, exhaust puff, headlamp glow, rain on the car | VFX | Have (5267533) | code | |
| Door open / shut when he gets in or out | SFX | Have (city_test.gd) | file | A |
| Engine start (car key, scooter self-start, motorbike kick) | SFX | Have (car, scooter, the motorbike's kick) | file | A |
| Indicator tick inside the car | SFX | Have (drive_fx.gd) | code | B |
| Wipers' swish in the rain | SFX | Have (drive_fx.gd) | code | B |
| Seat-belt click, handbrake ratchet | SFX | Need | file | B |
| Traffic: engines going past, other drivers' horns | SFX | Have (horns), engines thin | both | A |
| Auto-rickshaw's two-stroke putter, bus air brakes, lorry's horn | SFX | Have (street_sound.gd: the nearest autos putter, buses and lorries hiss as they pull up, their own horns; cars passing close) | file | A |
| Police whistle at the barricade, siren of the 108 | SFX | Have (whistle: city_police.gd) | file | A |
| Exhaust from buses and lorries, dust behind traffic on dirt | VFX | Exhaust Have (city_ambient_fx.gd); dust not yet | code | B |
| Brake lights' glow on the cars ahead at night | VFX | Have (city_traffic.gd already lights them) | code | B |
| Pothole thump and splash | SFX+VFX | Have (city_potholes.gd already) | code + Vfx "splash" | B |
| Crash: glass, sparks, debris | VFX | Need (presets ready) | code | A |
| Fuel bunk: the pump's whirr, the meter's beep | SFX | Need | file | B |

## 2. On foot and the city
| Effect | Kind | Status | Source | Pri |
|---|---|---|---|---|
| Footsteps by ground (tiles, road, mud, stairs), wet-step splash | SFX+VFX | Have (gait.gd) | code | |
| Street: traffic rumble, horns, crows and mynahs, crickets, dogs, far temple bell | SFX | Have (street_sound.gd) | code | |
| Market crowd murmur, vendors calling out | SFX | Have (recorded, on the busiest roads by day) | file | A |
| Tea stall: glass tumblers, milk pouring, the kettle | SFX | Need | file | B |
| Smoke and steam from tea stalls and food carts | VFX | Have (tea and bajji stalls: city_ambient_fx.gd) | code | B |
| Shop shutters rolling up and down | SFX | Need | file | B |
| A wedding's nadaswaram far off, a temple's loudspeaker (no words) | SFX | Need | file | B |
| Insects round the street lights at night | VFX | Have (city_ambient_fx.gd) | code | B |
| Leaves and dust blowing in the wind | VFX | Have (city_ambient_fx.gd) | code | B |

## 3. Weather and the hills
| Effect | Kind | Status | Source | Pri |
|---|---|---|---|---|
| Rain hiss, streaks, wet roads | SFX+VFX | Have | code | |
| Thunder (far and near) | SFX | Have (three recordings) | file | A |
| Lightning flash over the sky | VFX | Have (lightning.gd, with code-made thunder) | code | A |
| Rain drumming on a roof or a car roof from inside | SFX | Need | both | B |
| Puddle ripples, drips from roofs | VFX | Ripples Have (city_ambient_fx.gd); roof drips not yet | code | B |
| Mist banks in the hills (the finale), fog in the forest | VFX | Left out: the finale drive (drive.tscn) is not in the game; the city's fog is the weather's | code | A |
| Wind in the trees on the ghat | SFX | Left out: the ghat drive is not in the game | file | B |

## 4. Home (162 home steps)
| Effect | Kind | Status | Source | Pri |
|---|---|---|---|---|
| Room tone: fans, the AC, the kitchen | SFX | Have (room_sound.gd) | code | |
| Brushing, bathing (scrub, bucket and mug) | SFX | Have (groom.gd, brush3d.gd) | code | |
| Pressure cooker's whistle, mixie, gas stove's click | SFX | Have (home_life.gd, while Amma cooks) | file | A |
| Steel vessels and tumblers, a ladle on the kadai | SFX | Need | file | B |
| Tap water, the bucket filling | SFX | Need | file | B |
| Steam off the cooker, the tea, the idli plate | VFX | Have: off the stove while Amma cooks (home_life.gd); tea and idli plates later | code | A |
| Incense and lamp smoke at the pooja shelf | VFX | Have (city_ambient_fx.gd) | code | B |
| A TV in the next room (no words), the radio news | SFX | Have (neighbours' TV in the evening: synth.gd tv_babble) | code | B |
| Doors, the gate's latch, slippers on the floor | SFX | Need | file | A |
| Dust from the broom when Amma or Divya sweeps | VFX | Have (home_life.gd) | code | B |

## 5. The story's places
| Effect | Kind | Status | Source | Pri |
|---|---|---|---|---|
| Police station: rubber stamp, papers, a ceiling fan, a wireless crackle | SFX | Have (room_sound.gd) | file | A |
| Questioning table: the taps on the table | SFX | Have (table.gd) | code | |
| Court: the bench clerk's call, the hall's murmur, papers (no gavel: Indian courts don't use one) | SFX | Have, but the clerk's call (a voice line) | file | A |
| Prison: iron gate clang, keys, the count bell, the barrack's echo | SFX | Have, but the echo | file | A |
| Prison: dust in the light from the high window | VFX | Have (city_ambient_fx.gd) | code | B |
| Raghavan's office (Fluxora): keyboard, mouse, printer, AC | SFX | Need | file | B |
| Co-op bank: the token bell, a note counter's whirr | SFX | Need | file | B |
| CCTV shop / DVR: the drive's hum, the screen's flicker and scan lines | SFX+VFX | VFX Have (dvr.gd's picture already has grain, scan lines, a rolling bar); hum Need | code | A |
| Godown: echo, a pigeon's flutter, dust motes | SFX+VFX | Have (echo, motes; pigeons: room_sound.gd) |
| Showroom: a bell at the door, the bike starting for him | SFX | Need | file | B |

## 6. Fights and danger
| Effect | Kind | Status | Source | Pri |
|---|---|---|---|---|
| Blows by where they land, a block, a fall | SFX | Have (combat_fx.gd), mocap fights new | code | |
| A small dust burst where a blow lands or a man falls | VFX | Have (combat_fx.gd: "hit", "dust") | code | A |
| A short camera shake on a heavy blow | VFX | Have (vfx.gd shake, from combat_fx.gd) | code | A |
| Cloth swish on a swing and a miss | SFX | Have (fighter.gd, combat_fx swish) | both | B |
| Breath and grunts (no words) | SFX | Need | file | B |
| Things knocked over (a chair, a stall) | SFX+VFX | Have (impacts.gd, with dust and debris) | code | B |
| Glass breaking (a window, a bottle) | SFX+VFX | Need | file + Vfx "glass" | B |

## 7. Phone, papers and the screen
| Effect | Kind | Status | Source | Pri |
|---|---|---|---|---|
| Phone buzz on a message | SFX | Have (phone.gd) | code | |
| Ringtone for a call, the dial tone, a call ending | SFX | Need (our own tune: no real brand's sound) | code | A |
| Payment done chime (our own, not a real app's), payment failed | SFX | Need | code | A |
| Phone camera shutter and a white flash for a photo | SFX+VFX | Need | code | A |
| Papers: picking up, turning a page, putting down | SFX | Have (the newspaper, the evidence wall) | file | A |
| Evidence pinned to the wall: the pin, the string | SFX | Have (wall.gd thump) / Need (pin) | file | B |
| Keypad beeps, the safe's dial clicks, the lock opening | SFX | Need | code | A |
| A clue found: a soft glow on the thing, a quiet chime | VFX+SFX | Chime Have; no glow, by the 2026-12-06 decision (investigation_clues.json: no glow, no prompt) | code | A |
| Menu and phone UI: tap, back, confirm (soft) | SFX | Need | code | A |
| A chapter card coming up | SFX | Have (synth.gd chapter) | code | B |

---
## What would be downloaded (each asked about first, sources written beside them)
- **Kenney audio packs (CC0)**: UI, impacts, footsteps and doors. Small (about 10 MB).
- **Freesound (CC0 filter)**: Indian sounds no pack has: pressure cooker, mixie, steel vessels, auto-rickshaw,
  temple bell, nadaswaram far off, tea stall, police whistle, prison gate. Each one picked and asked about.
- **Sonniss GDC bundles (royalty-free, commercial, no credit)**: thunder, cars, doors, crowds. Large, so we take only what's needed.
- **Pixabay sound effects (Pixabay licence)**: gaps in the above.

## Order (after the list is approved)
1. **A** items made in code: phone and UI sounds, keypad, clue glow, camera flash, lightning, mist, steam, fight dust
   and shake, CCTV flicker. No downloads.
2. **A** items from files: doors, engine starts, thunder, cooker and mixie, crowd, police station, court, prison,
   papers, autos and buses. One download list, approved once.
3. **B** items, a group at a time.


## B recordings wired (2026-12-16)
Downloaded on approval (docs/SFX_DOWNLOAD_LIST_B_2026-12-16.md) and in play: seat belt and handbrake (city_test.gd), the
fuel pump and the meter's beep (fuel_bunks.gd), rain on the car roof and glass breaking in a front crash (drive_fx.gd),
the tea stall's tumblers, milk, kettle, shop shutters morning and night, a far nadaswaram, rain on the roof indoors, the
bathroom bucket in the morning (city_ambient_fx.gd), Amma's ladle, lids, steel vessels and the tap (home_life.gd), the
office's typing, mouse, printer and AC, the bank's token bell and note counter, the godown's pigeons, the showroom's
door bell (room_sound.gd; story rooms now get their room sound too), grunts and effort in fights (combat_fx.gd), his
breath after a fight (story.gd), a pin into the evidence wall (wall.gd).
