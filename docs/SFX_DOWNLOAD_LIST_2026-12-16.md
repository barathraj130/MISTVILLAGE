# Download list: the must-have (A) sounds that need recordings (2026-12-16, for one approval)

**Done 2026-12-16** (approved): the 32 Pixabay picks are in `godot/assets/sfx/` (sources in its SOURCES.md), cut,
levelled and wired in. The Kenney packs were skipped: kenney.nl refuses downloads from outside a browser, and
Pixabay already covered the doors, latch and page turns. All of them now play: the handcuffs and the prison gate on the Coimbatore Central Jail card.

Everything here is free for a sold game with no credit needed. Nothing is downloaded until you approve this list.
- **Kenney** (kenney.nl): CC0.
- **Pixabay** sound effects: Pixabay Content License, games allowed. Each file is checked on its own page before
  download, and any marked "Content ID Registered" is skipped.

Each sound is saved as `godot/assets/sfx/<name>.ogg` (or a folder of takes), levelled, trimmed short, and written
in `assets/sfx/SOURCES.md` with its page. About 35 files, roughly 10 MB after conversion.
If a pick sounds wrong when heard in the game, the next result for the same search is used instead.

## Two small packs (Kenney, CC0)
| Pack | What we take from it | Size |
|---|---|---|
| RPG Audio | doors opening and shutting, a metal latch, page turns, a book put down, cloth | ~3 MB |
| Impact Sounds | footsteps on tile and concrete (slippers at home), knocks | ~6 MB |

## Pixabay picks
| Sound name | Plays when | Pixabay page (first pick) |
|---|---|---|
| **Driving and the road** | | |
| car_door_open, car_door_shut | he gets in or out of a car | `film-special-effects-open-car-door-372469`, `film-special-effects-car-door-shut-297266` |
| engine_start_car | a car's key turned | `technology-car-engine-start-44357` |
| engine_start_scooter | the scooter's self-start | `city-indian-dio-scooter-start-amp-ride-pass-by-soundque-field-recording-447204` (the start cut out) |
| engine_start_kick | a motorbike kick-started | `city-motorcycle-kick-starts-idles-for-warm-up-and-rides-away-59713` (the kicks cut out) |
| auto_putter | an auto-rickshaw going by | `city-indian-auto-rickshaw-start-leave-and-approach-23448`, `city-auto-rickshaw-sound-effects-163343` |
| air_brake | a bus or lorry stopping | `city-diesel-truck-jake-brake-and-air-brake-63219` (the air hiss cut out) |
| lorry_horn | a lorry's horn | `city-truck-horn-153263` |
| bus_horn | a town bus's horn | `city-motorbus-horn-307489` |
| traffic_pass | cars going past (fills the thin engines) | `city-car-passing-sound-soundque-field-recording-442774` |
| police_whistle | the constable at the barricade | `film-special-effects-police-whistle-fx-1-566726` (and 2) |
| **The city** | | |
| market_crowd | the market's murmur and vendors | `city-kolkata-fish-market-ambience-bustling-sounds-of-vendors-amp-buyers-339954` |
| street_india | a busy road's bed, under the code-made street sound | `city-indian-traffic-1-135829` |
| **Weather** | | |
| thunder | lightning (replaces the code-made roll) | `nature-thunder-sound-375727`, `film-special-effects-thunder-clap-521194` (near and far) |
| **Home** | | |
| cooker_whistle | the pressure cooker in the mornings | `household-pressure-cooker-whistle-27119` |
| mixie | the mixie grinding chutney | `household-inside-the-mixer-63238` |
| stove_click | the gas stove lit | `household-igniting-gas-stove-304948` |
| gate_latch | the house's front gate | `film-special-effects-gate-latch-90988` |
| **The story's places** | | |
| stamp | the police station's rubber stamp | `film-special-effects-traditional-stamp-44189` |
| ceiling_fan | the station, the office, the court hall | `household-ceiling-fan-72370` |
| wireless | the station's wireless set (static only, no voices) | `film-special-effects-radio-static-323621` |
| paper_shuffle | files on a desk, the court's papers | `film-special-effects-papershuffling-77494` |
| hall_murmur | the court hall before the bench sits | `people-indoor-adult-murmur-small-groupwav-14573` |
| prison_gate | the iron gate shut and locked | `film-special-effects-jail-door-closing-heavy-door-370000` |
| keys | the warder's keys | `film-special-effects-keys-jingling-199749` |
| handcuffs | the arrest | `film-special-effects-handcuffs-94692` |
| count_bell | the prison's count bell | `film-special-effects-school-bell-199584` (the bell only) |
| **Phone and papers** | | |
| page_turn | turning a page of a file or the diary | `household-paper-turn-40077`, `film-special-effects-turn-a-page-336933` |

## Left out on purpose
- **A gavel**: Indian courts don't use one. The court's sounds are its murmur, the fan and papers.
- **The bench clerk's call**: that is a voice line, so it comes from the voice tool, not a download.
- **Police radio chatter**: the ones found have foreign speech. We use static only.

## After the download
1. Each file trimmed, levelled and converted to OGG; any that clip or carry hiss are dropped.
2. They're wired where they play, each test run muted, and committed in batches. `jeep.gd` (doors, engine starts)
   is being edited by another session, so those calls wait until that session is done or go in through `drive_fx.gd`.
3. You listen to them in `docs/sfx_samples/` before they're committed.
