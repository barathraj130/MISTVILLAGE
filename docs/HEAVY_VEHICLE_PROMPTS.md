# Heavy vehicles by AI: concept prompts and 3D settings

Decided 2026-12-10/11: the heavy vehicles (lorry, buses, small trucks, ambulance) are made with AI, to look
world class: a concept picture first, then a 3D model from it, then cleaned in Blender for the game.

- **Concept pictures:** FLUX.1-schnell (Apache-2.0 licence: fine in a sold game),
  https://huggingface.co/spaces/black-forest-labs/FLUX.1-schnell
- **3D models:** TRELLIS.2 (Microsoft, MIT licence: fine in a sold game, sold everywhere),
  https://huggingface.co/spaces/microsoft/TRELLIS.2
  Not Hunyuan3D: its free licence excludes the EU, the UK and South Korea, where Steam sells.
- **Cleanup:** tools/heavy/ (Blender): real size, +X the nose, about 30k triangles, our own lamps
  (Indicator_L/R, Brake_, Headlight, TailBar) and blank plates, then godot/assets/vehicles/fleet_<name>.glb.

No real makers' names or badges (made-up makers and operators: the naming policy).

## How to prompt for image-to-3D

TRELLIS works best from one object, whole, three-quarter front view, plain light background, even light, no
people, nothing cut off at the edges. Every prompt below ends with the same framing line:

> `, single vehicle isolated on a plain light grey studio background, three-quarter front view from slightly
> above, whole vehicle in frame, soft even studio lighting, no people, no text watermark, highly detailed,
> photorealistic product render`

## The vehicles

### 1. Goods lorry: `lorry`
`A Tamil Nadu goods lorry, 6-wheeler truck, forward-control cab painted bright orange with red and green
hand-painted stripes, a tall decorated crown panel above the cab painted red with flower medallions and
small marker lamps, high wooden cargo body painted blue with yellow and red bands and big painted flower
roundels, blue tarpaulin roped over the load, chrome grille bars, round headlamps, black and yellow striped
steel bumper with black tassels, yellow number plate, dual rear wheels, mudflaps, slightly dusty and worn`

### 2. Town bus: `bus_town`
`A Coimbatore government town bus, 11 metre single-deck city bus, painted deep maroon and cream with an
orange stripe, big split windscreen, LED destination board above the windscreen, rows of open sliding
passenger windows with black pillars, two passenger doors on the left side, long rabbit-ear mirrors on
stalks, twin round headlamps, roof hatches, slightly dusty and worn`

### 3. Private bus: `bus_private`
`A colourful South Indian private town bus, 11 metre single-deck, glossy white body covered in bright
red, blue and gold swoosh graphics and decorative stickers, chrome trims, tinted windscreen with a
lit LED route board, rows of passenger windows with curtains, roof mounted air horns, decorative lights
along the roof edge, polished alloy wheels`

### 4. Mini goods carrier: `minitruck`
`A small Indian mini goods carrier truck, compact single-cab like a tiny pickup, white cab with a short
open cargo bed with low steel sides, small wheels, a few jute sacks in the bed, chrome bumper, yellow
number plate, slightly dusty`

### 5. Water tanker: `tanker`
`An Indian water tanker lorry, forward-control cab painted blue with white stripes, a large cylindrical
steel water tank on the back painted white with a blue band and the words DRINKING WATER, ladder at the
rear, valves and hoses, dual rear wheels, yellow number plate, slightly dusty`

### 6. Ambulance: `ambulance`
`An Indian emergency ambulance van, tall-roof white van with red and yellow reflective chevron stripes
on the sides and rear, a red cross symbol and the word AMBULANCE in reverse lettering on the bonnet,
blue and red light bar on the roof, high roof, sliding side door, big rear doors`

## 3D settings (TRELLIS.2)

Resolution 1024. Decimation target about 100,000 faces (Blender brings it down further). Texture size 2048.
Seed: try 2 or 3, keep the cleanest. Download the GLB as `build/heavy/ai/<name>.glb`.
