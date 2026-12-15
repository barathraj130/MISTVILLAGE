# Voices and music: plan (2026-12-15)

**Decided by the user (2026-12-15):** voices from Indic Parler-TTS, run locally; music from ACE-Step, made by the user on the
free Hugging Face page; Karthik's thoughts voiced as a quiet inner voice; a new `chase` piece.
**Done:** the `chase` cue (music.gd, story.gd `_score`, prompt 10 in MUSIC_PROMPTS.md), `--voicelog`,
`tools/voice/parler_voices.py` and `parler_cast.json`. Tested headless: lines find their clip ids, and the ids match Python's.
**Waiting on the user:** about 8 GB of free disk; accepting the model's terms at huggingface.co/ai4bharat/indic-parler-tts and running
`hf auth login`; approval for the downloads (torch and parler-tts, about 1.5 GB; the model, 3.75 GB); the music files.
**Watch:** Tamil has only two trained speakers, both women (Kavitha, Jaya). Tamil men borrow Malayalam, Kannada and Telugu speakers
(Harish, Prakash, Suresh), so the samples have to be judged by ear.

## What exists already (audit)
- **Music player, built:** `godot/scripts/audio/music.gd`. It plays nine pieces (menu_theme, home_morning, city_drive,
  investigation, tension, court, verdict_won, jail, finale_hills) and crossfades between them.
  `story.gd _score()` picks the piece for each step, and the start menu asks for `menu_theme`. The game has **no music files**:
  `godot/assets/music/` does not exist. `docs/MUSIC_PROMPTS.md` has ACE-Step prompts for all nine pieces.
- **Voice player, built:** `story.gd _voice_line()` plays `res://assets/voice/<lang>/<sha1(who|text)[:16]>.mp3` when a
  line is shown. A line whose text changed has no clip, so it stays silent and never plays an old recording.
  `tools/voice/fish_voices.py` (Fish Audio, which the user chose on 2026-11-25) is written, but there is **no API key** and **no clips**.
- **Lines:** 591 spoken lines in slice/prologue/fluxora/jail, each in English and Tamil, so about 1 180 clips. 133 of them are
  Karthik's thoughts in brackets, e.g. "(I should have a picture of that.)". The most lines belong to karthik (210),
  raghavan (47), amma (35), divya (35), murugesan (25), sundaram (23) and muniyandi (21). There are about 45 speakers in all.
  Lines built in code with amounts (₹%d) cannot have clips; they stay silent.
- **No audio files at all** in `godot/assets`. Every sound in the game is synthesized in code.
- **Disk: 3.3 GB free.** That is too little for any local AI model (each is about 4–8 GB).

## Voice tool: choices
| | Tamil | Commercial use | Local | Cost |
|---|---|---|---|---|
| Fish Audio (pipeline ready) | yes (S1, multilingual) | paid plan | no, online API | paid, per character |
| AI4Bharat Indic Parler-TTS | yes, made for Indian languages and Indian English, with emotion prompts | open licence (check the model card: Apache-2.0 / MIT) | yes, on CPU or M1 | free, but needs about 4 GB on disk |
| ElevenLabs | yes | paid plan | no | paid |

Recommendation: **Indic Parler-TTS, run locally.** It is free and was made for Tamil and Indian English. Every character gets a fixed
speaker and voice description in `tools/voice/cast.json`, so the same voice speaks every one of their lines in both languages. This needs
about 5 GB freed first. If freeing that space isn't possible, use Fish Audio with a key the user adds.

## Mapping
- Clip id = sha1("<who>|<line as shown>")[:16], already in the game. The same id is used in Python and GDScript.
- Stage directions like "(smiling)" are taken out only from the text sent to the voice tool. The id still uses the text as shown.
- Lines made entirely of bracketed thoughts: voiced quietly, as Karthik's inner voice (user to confirm).
- Output: mp3 at `godot/assets/voice/<lang>/<id>.mp3`, converted with ffmpeg.
- The Tamil lines still need a native speaker's review. Only a small slice gets voiced now. Fixed lines fall silent until they are made again.

## Music cues
menu → menu_theme · home → home_morning · tension → tension · court → court · end → finale_hills (lose → jail,
win → verdict_won) · **chase → a new `chase` piece** (to be added to music.gd for the tail/chase steps), or reuse tension.
Source: ACE-Step 1.5 (open, prompts ready) or CC0 tracks. Memory (2026-12-09) says CC0, and MUSIC_PROMPTS.md says ACE-Step. **User to pick.**

## First slice
Prologue morning (Divya, Karthik, Amma) and Fluxora's opening (Raghavan, Karthik) in both languages, plus `menu_theme` and
`home_morning`. Tested headless with `--audio-driver Dummy` and a `--voicelog` print. Samples to listen to go in `docs/voice_samples/`.
