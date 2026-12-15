"""Voices for the story's dialogue, made on this Mac with AI4Bharat Indic Parler-TTS (Apache-2.0, free for a sold game;
the user chose it 2026-12-15: "Indic Parler-TTS", thoughts "yes, quiet inner voice").

    <venv>/bin/python tools/voice/parler_voices.py samples [--only who,who]     a few lines per character, both languages
                                                                              → docs/voice_samples/<who>_<lang>_<n>.mp3
    <venv>/bin/python tools/voice/parler_voices.py generate [--only who,who] [--lang en|ta] [--file prologue.json]
                                                                              every line not made yet → godot/assets/voice/<lang>/<id>.mp3
    <venv>/bin/python tools/voice/parler_voices.py slice                       the first slice: Day 1's morning talk, the prologue's, Fluxora's opening

The venv (outside the repo, ~/.cache/mist-voice-venv): torch, parler-tts (git), soundfile. The model (≈3.75 GB) is
gated on Hugging Face ("auto": accept its terms once, then `hf auth login`): the user does both, Claude never sees the token.

One voice per character, the same for every line: cast.json gives each speaker and language a named Parler speaker
(the model was trained on them: "Jaya's voice ...") and a fixed seed, plus a short description of how they sound.
Tamil has only two trained speakers (Kavitha, Jaya, both women), so the men borrow neighbouring languages' speakers
(Malayalam, Kannada, Telugu): the samples are for the user to judge before a full run.

A line's id is sha1("<who>|<the line as shown>")[:16] (fish_voices.line_id, the same as story.gd's _voice_line).
Stage directions in brackets inside a line ("(smiling) Drive.") are taken out of what is spoken, not out of the id.
A line all in brackets is Karthik thinking: spoken softer, a little roomier (ffmpeg), the "quiet inner voice".
"""
import json
import pathlib
import re
import subprocess
import sys
import tempfile

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from fish_voices import LANGS, OUT_AUDIO, SAMPLES, STORY, all_lines, line_id  # noqa: E402  (same lines, same ids)

DATA = pathlib.Path(__file__).resolve().parent
MODEL = "ai4bharat/indic-parler-tts"
CAST = DATA / "parler_cast.json"
QUALITY = "The recording is of very high quality, with the speaker's voice sounding clear and very close up."
# the first slice (the plan, docs/VOICE_AND_MUSIC_PLAN_2026-12-15.md): (file, step index) whose lines are voiced first
SLICE = [("slice.json", 1), ("prologue.json", 1), ("fluxora.json", 3)]
EMOTION = {"happy": "happy", "nervous": "anxious", "frustrated": "frustrated", "angry": "angry", "sad": "sad",
           "relaxed": "calm", "curious": "curious", "scared": "fearful", "tense": "tense"}


def spoken(text: str) -> str:
    """What is said: brackets' stage directions out, the thought's own brackets off."""
    t = text.strip()
    if is_thought(t):
        t = t[1:-1]
    t = re.sub(r"\([^)]*\)", " ", t)
    t = re.sub(r"\s+", " ", t).strip()
    return t + ("." if t and not re.search(r"[.!?…]$", t) else "")


def is_thought(text: str) -> bool:
    t = text.strip()
    return t.startswith("(") and t.endswith(")") and t.count("(") == 1


def description(c: dict, emotion: str = "") -> str:
    mood = EMOTION.get(emotion, "")
    how = c.get("how", "speaks with a moderate speed and pitch")
    lead = "%s's voice %s" % (c["speaker"], how) if c.get("speaker") else "A %s %s" % (c.get("plain", "man"), how)
    feel = (", sounding %s" % mood) if mood else ""
    return "%s%s. %s" % (lead, feel, QUALITY)


class Voice:
    def __init__(self):
        import torch
        from parler_tts import ParlerTTSForConditionalGeneration
        from transformers import AutoTokenizer
        self.torch = torch
        self.dev = "mps" if torch.backends.mps.is_available() else "cpu"
        self.model = ParlerTTSForConditionalGeneration.from_pretrained(MODEL).to(self.dev)
        self.tok = AutoTokenizer.from_pretrained(MODEL)
        self.dtok = AutoTokenizer.from_pretrained(self.model.config.text_encoder._name_or_path)
        self.rate = self.model.config.sampling_rate

    def say(self, text: str, desc: str, seed: int):
        self.torch.manual_seed(seed)
        d = self.dtok(desc, return_tensors="pt").to(self.dev)
        p = self.tok(text, return_tensors="pt").to(self.dev)
        g = self.model.generate(input_ids=d.input_ids, attention_mask=d.attention_mask,
                                prompt_input_ids=p.input_ids, prompt_attention_mask=p.attention_mask)
        return g.cpu().numpy().squeeze()


def to_mp3(audio, rate: int, out: pathlib.Path, thought: bool):
    import soundfile as sf
    out.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(suffix=".wav") as w:
        sf.write(w.name, audio, rate)
        # trim the silence the model leaves, level it (EBU loudness), and for a thought: softer, a short room on it
        af = "silenceremove=start_periods=1:start_threshold=-50dB,areverse,silenceremove=start_periods=1:start_threshold=-50dB,areverse,loudnorm=I=-18:TP=-2"
        if thought:
            af += ",aecho=0.8:0.6:35|60:0.25|0.15,volume=-5dB"
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", w.name, "-af", af, "-ac", "1", "-ar", "44100",
                        "-b:a", "96k", str(out)], check=True)


def lines_with_meta() -> list:
    """all_lines(), each with its emotion and the file/step it is in (for --file and the slice)."""
    meta = {}
    for f in sorted(STORY.glob("*.json")):
        d = json.loads(f.read_text(encoding="utf-8"))
        for si, st in enumerate(d.get("steps", []) if isinstance(d, dict) else []):
            def walk(o):
                if isinstance(o, dict):
                    if o.get("who") and isinstance(o.get("en"), str) and isinstance(o.get("ta"), str):
                        for lang in LANGS:
                            meta.setdefault((lang, line_id(o["who"], o[lang].strip())), (f.name, si, str(o.get("emotion", ""))))
                    for v in o.values():
                        walk(v)
                elif isinstance(o, list):
                    for v in o:
                        walk(v)
            walk(st)
    out = []
    for l in all_lines():
        f, si, em = meta.get((l["lang"], l["id"]), (l["file"], -1, ""))
        out.append(dict(l, step=si, emotion=em))
    return out


def run(lines: list, out_of, voice=None):
    cast = json.loads(CAST.read_text(encoding="utf-8"))
    voice = voice or Voice()
    made = 0
    for l in lines:
        c = cast.get(l["who"], cast["_default_" + ("female" if l["who"] in cast.get("_women", []) else "male")])
        c = c.get(l["lang"], c)
        out = out_of(l)
        if out.exists() and out.stat().st_size > 0:
            continue
        text = spoken(l["text"])
        if not text.strip(" ."):
            continue
        a = voice.say(text, description(c, l["emotion"]), int(c.get("seed", 7)))
        to_mp3(a, voice.rate, out, is_thought(l["text"]))
        made += 1
        print("VOICE %s %s %-10s %s" % (out.name, l["lang"], l["who"], l["text"][:60]), flush=True)
    return made


def args(argv):
    o = {"only": None, "lang": LANGS, "file": None}
    for i, a in enumerate(argv):
        if a == "--only":
            o["only"] = set(argv[i + 1].split(","))
        elif a == "--lang":
            o["lang"] = [argv[i + 1]]
        elif a == "--file":
            o["file"] = argv[i + 1]
    return o


def pick(o, L):
    return [l for l in L if l["lang"] in o["lang"] and (not o["only"] or l["who"] in o["only"])
            and (not o["file"] or l["file"] == o["file"])]


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "slice"
    o = args(sys.argv[2:])
    L = lines_with_meta()
    to_game = lambda l: OUT_AUDIO / l["lang"] / (l["id"] + ".mp3")
    if cmd == "slice":
        sel = [l for l in L if (l["file"], l["step"]) in SLICE and l["lang"] in o["lang"]]
        print("SLICE %d clips made" % run(sel, to_game))
    elif cmd == "samples":
        sel, n = [], {}
        for l in sorted(pick(o, L), key=lambda l: abs(len(l["text"]) - 70)):
            k = (l["who"], l["lang"])
            if n.get(k, 0) < 2 and (o["only"] or l["who"] in ["karthik", "amma", "divya", "raghavan"]):
                n[k] = n.get(k, 0) + 1
                sel.append(dict(l, n=n[k]))
        print("SAMPLES %d made" % run(sel, lambda l: SAMPLES / ("%s_%s_%d.mp3" % (l["who"], l["lang"], l["n"]))))
    else:
        print("GENERATE %d made" % run(pick(o, L), to_game))
