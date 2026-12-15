# Music prompts for ACE-Step 1.5 (free)

The soundtrack: Tamil cinematic, made with ACE-Step 1.5 (MIT licence, free to use in a sold game).
Decided 2026-12-09: street sound is made in code (street_sound.gd); the music comes from here.

## How to make each piece

1. Open https://huggingface.co/spaces/ACE-Music/Ace-Step-v1.5 in Chrome, signed in to Hugging Face
   (a free account gets a daily GPU allowance; signed out it runs out after a try or two).
2. For each piece below:
   - **Caption / tags:** paste the caption.
   - **Lyrics:** `[instrumental]`.
   - **Duration:** as given. **BPM** and **key** if the page has those boxes.
3. Generate. Make 2 or 3 tries of each and keep the best one.
4. Download it and save it as `godot/assets/music/<file name>.mp3` (or .wav), using the file name given.
   Then tell Claude; it adds the music to the game (where each piece plays, fades, loops).

Keep each caption the same apart from its mood, so the pieces sound like one score.

## The ten pieces

### 1. Menu theme: `menu_theme`
- **Caption:** `Tamil film score, instrumental, cinematic, veena melody with soft string orchestra, gentle mridangam, tanpura drone, misty hills at dawn, mysterious and warm, slow build, no vocals`
- **Duration:** 120 s · **BPM:** 72 · **Key:** D minor

### 2. Mornings at home: `home_morning`
- **Caption:** `Tamil film score, instrumental, soft veena and bansuri flute duet, tanpura drone, light ghatam, warm family morning, peaceful, homely, gentle, no drums, no vocals`
- **Duration:** 90 s · **BPM:** 80 · **Key:** G major

### 3. Driving in the city: `city_drive`
- **Caption:** `Tamil film score, instrumental, driving mridangam and kanjira groove, nadaswaram riff, electric bass, modern Coimbatore city, upbeat, energetic, cinematic, no vocals`
- **Duration:** 120 s · **BPM:** 108 · **Key:** A minor

### 4. Investigation: `investigation`
- **Caption:** `Tamil thriller film score, instrumental, low tanpura drone, sparse veena plucks, soft pulsing mridangam, dark strings, tense, suspenseful, quiet, investigation, no vocals`
- **Duration:** 120 s · **BPM:** 70 · **Key:** C minor

### 5. Police and gatekeepers: `tension`
- **Caption:** `Tamil thriller film score, instrumental, low cello ostinato, thavil hits, tanpura drone, rising tension, pressure, anxious, cinematic, no vocals`
- **Duration:** 90 s · **BPM:** 90 · **Key:** E minor

### 6. Court: `court`
- **Caption:** `Tamil courtroom drama film score, instrumental, solemn string orchestra, slow veena theme, deep tanpura, timpani, serious, grand, dramatic, no vocals`
- **Duration:** 120 s · **BPM:** 66 · **Key:** D minor

### 7. Verdict won: `verdict_won`
- **Caption:** `Tamil film score, instrumental, triumphant nadaswaram and thavil, full string orchestra, uplifting, joyful relief, celebration, cinematic swell, no vocals`
- **Duration:** 90 s · **BPM:** 96 · **Key:** D major

### 8. Jail, if he loses: `jail`
- **Caption:** `Tamil film score, instrumental, lonely bansuri flute solo, soft tanpura drone, distant strings, grief, loss, slow, melancholic, sparse, no drums, no vocals`
- **Duration:** 90 s · **BPM:** 60 · **Key:** B minor

### 9. North to the hills: `finale_hills`
- **Caption:** `Tamil film score, instrumental, soaring bansuri flute theme, veena, full string orchestra, mridangam, hopeful journey north into misty mountains, new beginning, cinematic, no vocals`
- **Duration:** 150 s · **BPM:** 84 · **Key:** G major

### 10. Chased, the black sedan behind him: `chase`
- **Caption:** `Tamil thriller film score, instrumental, fast thavil and mridangam rhythm, urgent cello and string ostinato, tanpura drone, pursuit through city streets, racing pulse, tense, cinematic, no vocals`
- **Duration:** 90 s · **BPM:** 132 · **Key:** E minor

## Notes

- **Licence:** ACE-Step 1.5 is MIT-licensed, so the music can go in the sold game. Steam asks for AI-generated
  content to be declared on the store page.
- **If it sounds off:** add `traditional Carnatic` or `South Indian classical instruments`, or raise the
  "guidance" value if the page has one. Don't name a real composer or film: nothing copied.
