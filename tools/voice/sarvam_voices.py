"""Voices for the story's dialogue from Sarvam AI (Bulbul v4 Flash's Tamil voices, v3's general ones; the user, 2026-12-26: "Use Sarvam", in place of the local
Parler-TTS). Its commercial-licensing page allows the audio in sold games when it is made on the user's own account with
credits, the free ones included (docs.sarvam.ai/api/getting-started/commercial-licensing).

    python3 tools/voice/sarvam_voices.py cost                          characters and rupees, nothing sent
    python3 tools/voice/sarvam_voices.py audition [--only who,who]     one Tamil line a character → docs/voice_samples/sarvam/
    python3 tools/voice/sarvam_voices.py generate [--only who,who] [--lang en|ta] [--file prologue.json]
                                                                       every line not made yet → godot/assets/voice/<lang>/<id>.mp3

The key: ~/.config/sarvam/api_key, put there by the user; never written, printed or sent anywhere but Sarvam.
One voice per character: sarvam_cast.json. Lines, ids, brackets and thoughts as in parler_voices.py.
"""
import base64
import json
import pathlib
import sys
import tempfile
import time
import urllib.error
import urllib.request

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from fish_voices import OUT_AUDIO, SAMPLES, line_id  # noqa: E402
from parler_voices import args, is_thought, lines_with_meta, pick, spoken  # noqa: E402

URL = "https://api.sarvam.ai/text-to-speech"
KEY = pathlib.Path.home() / ".config/sarvam/api_key"
CAST = pathlib.Path(__file__).resolve().parent / "sarvam_cast.json"
RUPEES_PER_1000 = 3.0                       # (Bulbul v3, pay as you go, 2026-12-26; the _ta_ voices, v4 Flash, are 2.0)
CODE = {"ta": "ta-IN", "en": "en-IN"}
AUDITION = {"karthik": "நான் வீட்லதான் இருந்தேன் சார். ராத்திரி முழுக்க. அம்மாவ கேளுங்க.",
            "divya": "அண்ணா... அது உங்க சார். அண்ணா, அது உங்க ஃபோட்டோ!",
            "raghavan": "என் பிரவுன் பேக்ல வை தம்பி. இன்னைக்கு ராத்திரி என்கூட வீட்டுக்கு வருது.",
            "murugesan": "ஆப். ஃபோன். ஃபோன யார் வேணும்னாலும் தூக்கிட்டு போகலாம் தம்பி.",
            "muniyandi": "நில்லு அங்கயே! ...அய்யோ. நீயா. அந்த டிரைவர்.",
            "amma": "என்ன சொல்றீங்க? அவன் ராத்திரி முழுக்க வீட்லதான் இருந்தான்!"}


def say(key: str, text: str, lang: str, c: dict) -> bytes:
    body = {"text": text, "language_code": CODE[lang], "model": c.get("model", "bulbul:v4-flash" if "_ta_" in c["speaker"] or "_en_" in c["speaker"] else "bulbul:v3")}
    body.update({k: c[k] for k in ("speaker", "pitch", "pace", "temperature") if k in c})
    req = urllib.request.Request(URL, json.dumps(body).encode(), {"api-subscription-key": key, "Content-Type": "application/json"})
    for wait in (5, 20, 60, 0):
        try:
            return base64.b64decode(json.load(urllib.request.urlopen(req, timeout=60))["audios"][0])
        except urllib.error.HTTPError as e:
            if e.code == 429 and wait:                # (too many a minute: wait, then again)
                time.sleep(wait)
                continue
            sys.exit("SARVAM %d: %s" % (e.code, e.read().decode(errors="replace")[:400]))


def to_mp3(wav: bytes, out: pathlib.Path, thought: bool):
    import subprocess
    out.parent.mkdir(parents=True, exist_ok=True)
    trim = "silenceremove=start_periods=1:start_threshold=-50dB,areverse,"
    af = trim * 2 + "loudnorm=I=-18:TP=-2" + (",aecho=0.8:0.6:35|60:0.25|0.15,volume=-5dB" if thought else "")
    with tempfile.NamedTemporaryFile(suffix=".wav") as w:
        w.write(wav)
        w.flush()
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", w.name, "-af", af, "-ac", "1", "-ar", "44100",
                        "-b:a", "96k", str(out)], check=True)


def run(lines: list, out_of):
    todo = [l for l in lines if spoken(l["text"]).strip(" .") and not (out_of(l).exists() and out_of(l).stat().st_size)]
    if not KEY.exists() or not KEY.read_text().strip():
        sys.exit("No Sarvam key in %s" % KEY)
    key = KEY.read_text().strip()
    cast = json.loads(CAST.read_text(encoding="utf-8"))
    for l in todo:
        c = cast.get(l["who"]) or cast["_default_" + ("female" if l["who"] in cast["_women"] else "male")]
        to_mp3(say(key, spoken(l["text"]), l["lang"], c), out_of(l), is_thought(l["text"]))
        print("VOICE %s %s %s (%s)" % (out_of(l).name, l["lang"], l["who"], c["speaker"]), flush=True)
    print("DONE %d made, %d already there" % (len(todo), len(lines) - len(todo)))


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "cost"
    o = args(sys.argv[2:])
    if cmd == "audition":
        run([{"who": w, "lang": "ta", "text": t, "id": line_id(w, t)} for w, t in AUDITION.items() if not o["only"] or w in o["only"]],
            lambda l: SAMPLES / "sarvam" / (l["who"] + ".mp3"))
    elif cmd == "generate":
        run(pick(o, lines_with_meta()), lambda l: OUT_AUDIO / l["lang"] / (l["id"] + ".mp3"))
    else:
        for lang in ("ta", "en"):
            L = [l for l in pick(o, lines_with_meta()) if l["lang"] == lang]
            n = sum(len(spoken(l["text"])) for l in L)
            print("%s: %d lines, %d characters, about ₹%.0f" % (lang, len(L), n, n * RUPEES_PER_1000 / 1000))
