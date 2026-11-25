"""Voices for the story's dialogue from Fish Audio (the user: "use fish audio", "pick voices from the library, go ahead").

    python3 tools/voice/fish_voices.py lines             every spoken line (story/*.json) with its id → voice/lines.json
    python3 tools/voice/fish_voices.py cast              pick a library voice per character and language → voice/cast.json
    python3 tools/voice/fish_voices.py samples           a few lines per main character, both languages →
                                                         docs/voice_samples/<who>_<lang>_<n>.mp3 (for the user's approval)
    python3 tools/voice/fish_voices.py generate [--only who,who] [--lang en|ta]
                                                         every line not yet made (or whose text changed) →
                                                         godot/assets/voice/<lang>/<id>.mp3
    python3 tools/voice/fish_voices.py cost              what a full run would send (UTF-8 bytes, the API's measure)

The key is read from ~/.config/fish_audio/api_key (or FISH_AUDIO_API_KEY): never written anywhere else, never printed.
A line's id is the first 16 hex digits of sha1("<who>|<the line's text in that language>"): story.gd computes the same
from the line it shows, so a changed line simply has no clip until it's generated again (no stale voice).
Only the standard library (urllib), no downloads beyond the API's own audio replies.
"""
import hashlib
import json
import os
import pathlib
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[2]
STORY = ROOT / "godot" / "story"
OUT_AUDIO = ROOT / "godot" / "assets" / "voice"
DATA = ROOT / "tools" / "voice"
SAMPLES = ROOT / "docs" / "voice_samples"
API = "https://api.fish.audio"
MODEL = os.environ.get("FISH_AUDIO_MODEL", "s1")
LANGS = ["en", "ta"]

# who each speaker is (from their model in the story's people: story_* the main cast, crowd_m*/crowd_w* men and
# women), for choosing a voice: [sex, age]
PROFILE = {
    "karthik": ["male", "young"], "amma": ["female", "old"], "divya": ["female", "young"],
    "raghavan": ["male", "old"], "suresh": ["male", "middle"], "clerk": ["male", "middle"],
    "cook": ["male", "middle"], "ashwin": ["male", "young"], "muniyandi": ["male", "old"],
    "murugesan": ["male", "middle"], "selvi": ["female", "middle"], "sundaram": ["male", "old"],
    "kathir": ["male", "young"], "lakshmi": ["female", "old"], "meenakshi": ["female", "old"],
    "priya": ["female", "young"], "ponnusamy": ["male", "old"], "finance": ["female", "middle"],
}
MAIN = ["karthik", "amma", "divya", "raghavan"]           # (their samples first: they speak the most)


def key() -> str:
    k = os.environ.get("FISH_AUDIO_API_KEY", "")
    f = pathlib.Path.home() / ".config" / "fish_audio" / "api_key"
    if not k and f.exists():
        k = f.read_text().strip()
    if not k:
        sys.exit("No Fish Audio key: put it in ~/.config/fish_audio/api_key (chmod 600).")
    return k


def line_id(who: str, text: str) -> str:
    return hashlib.sha1(("%s|%s" % (who, text)).encode("utf-8")).hexdigest()[:16]


def people() -> dict:
    out = {}
    for f in sorted(STORY.glob("*.json")):
        d = json.loads(f.read_text(encoding="utf-8"))
        if isinstance(d, dict) and isinstance(d.get("people"), dict):
            for k, v in d["people"].items():
                if isinstance(v, dict) and k not in out:
                    out[k] = v
    return out


def profile(who: str, ppl: dict) -> list:
    if who in PROFILE:
        return PROFILE[who]
    m = str(ppl.get(who, {}).get("model", ""))
    return ["female" if "_w" in m else "male", "middle"]


def all_lines() -> list:
    seen = {}
    for f in sorted(STORY.glob("*.json")):
        d = json.loads(f.read_text(encoding="utf-8"))

        def walk(o):
            if isinstance(o, dict):
                if o.get("who") and isinstance(o.get("en"), str) and isinstance(o.get("ta"), str):
                    for lang in LANGS:
                        t = o[lang].strip()
                        if t:
                            i = line_id(o["who"], t)
                            seen.setdefault((lang, i), {"id": i, "lang": lang, "who": o["who"], "text": t, "file": f.name})
                for v in o.values():
                    walk(v)
            elif isinstance(o, list):
                for v in o:
                    walk(v)
        walk(d)
    return list(seen.values())


def request(path: str, params=None, body=None, model=None) -> bytes:
    url = API + path + ("?" + urllib.parse.urlencode(params) if params else "")
    data = json.dumps(body).encode("utf-8") if body is not None else None
    req = urllib.request.Request(url, data=data, method="POST" if data else "GET")
    req.add_header("Authorization", "Bearer " + key())
    req.add_header("User-Agent", "mist-village-voice-tool")
    if data:
        req.add_header("Content-Type", "application/json")
    if model:
        req.add_header("model", model)
    for attempt in range(4):
        try:
            with urllib.request.urlopen(req, timeout=120) as r:
                return r.read()
        except urllib.error.HTTPError as e:
            msg = e.read()[:300].decode("utf-8", "replace")
            if e.code in (429, 500, 502, 503) and attempt < 3:
                time.sleep(4 * (attempt + 1))
                continue
            sys.exit("Fish Audio %s %s: %s" % (e.code, path, msg))
    return b""


def search(lang: str, sex: str, age: str, page_size=20) -> list:
    words = {"young": ["young", ""], "middle": ["", "adult"], "old": ["old", "elderly", "mature", ""]}[age]
    found = []
    for w in words:
        q = {"page_size": page_size, "page_number": 1, "language": lang, "sort_by": "score",
             "title": " ".join(x for x in [w, sex] if x)}
        res = json.loads(request("/model", q) or b"{}")
        for it in res.get("items", []):
            if lang in (it.get("languages") or [lang]) and it.get("_id") not in [f["_id"] for f in found]:
                found.append({"_id": it["_id"], "title": it.get("title", ""), "tags": it.get("tags", []),
                              "languages": it.get("languages", []), "author": (it.get("author") or {}).get("nickname", "")})
        if len(found) >= 6:
            break
    return found


def cmd_lines():
    L = all_lines()
    DATA.mkdir(parents=True, exist_ok=True)
    (DATA / "lines.json").write_text(json.dumps(L, ensure_ascii=False, indent=1), encoding="utf-8")
    by = {}
    for l in L:
        by[l["who"]] = by.get(l["who"], 0) + 1
    print("LINES %d (both languages) from %d speakers: %s" % (len(L), len(by), sorted(by.items(), key=lambda x: -x[1])[:12]))


def cmd_cost():
    L = all_lines()
    b = {lang: sum(len(l["text"].encode("utf-8")) for l in L if l["lang"] == lang) for lang in LANGS}
    print("COST bytes sent for a full run: en %d, ta %d, total %d (%.3f million)" % (b["en"], b["ta"], sum(b.values()), sum(b.values()) / 1e6))


def cmd_cast():
    ppl = people()
    L = all_lines()
    speakers = sorted({l["who"] for l in L}, key=lambda w: -sum(1 for l in L if l["who"] == w))
    cast = json.loads((DATA / "cast.json").read_text()) if (DATA / "cast.json").exists() else {}
    used = {lang: set() for lang in LANGS}
    for who in speakers:
        sex, age = profile(who, ppl)
        cast.setdefault(who, {})
        for lang in LANGS:
            if cast[who].get(lang):
                used[lang].add(cast[who][lang]["_id"])
                continue
            cands = search(lang, sex, age)
            if not cands:
                print("CAST %s %s: no library voice found for %s %s" % (who, lang, age, sex))
                continue
            # (the main cast each their own voice; the rest may share among the minor speakers)
            pick = next((c for c in cands if c["_id"] not in used[lang]), cands[0]) if who in PROFILE else cands[len(used[lang]) % len(cands)]
            used[lang].add(pick["_id"])
            cast[who][lang] = pick
            print("CAST %-12s %s  %-6s %-6s → %s (%s)" % (who, lang, sex, age, pick["title"], pick["_id"]))
    (DATA / "cast.json").write_text(json.dumps(cast, ensure_ascii=False, indent=1), encoding="utf-8")


def tts(text: str, ref: str) -> bytes:
    return request("/v1/tts", body={"text": text, "reference_id": ref, "format": "mp3", "mp3_bitrate": 128,
                                    "normalize": True, "latency": "normal"}, model=MODEL)


def cmd_samples():
    cast = json.loads((DATA / "cast.json").read_text())
    L = all_lines()
    SAMPLES.mkdir(parents=True, exist_ok=True)
    for who in MAIN:
        for lang in LANGS:
            ref = cast.get(who, {}).get(lang, {}).get("_id")
            if not ref:
                print("SAMPLE %s %s: no voice cast" % (who, lang))
                continue
            mine = [l for l in L if l["who"] == who and l["lang"] == lang]
            mine.sort(key=lambda l: abs(len(l["text"]) - 70))     # (sentences of a usual length)
            for n, l in enumerate(mine[:3]):
                p = SAMPLES / ("%s_%s_%d.mp3" % (who, lang, n + 1))
                p.write_bytes(tts(l["text"], ref))
                print("SAMPLE %s (%d bytes): %s" % (p.name, p.stat().st_size, l["text"][:70]))


def cmd_generate(argv):
    only = None
    langs = LANGS
    for i, a in enumerate(argv):
        if a == "--only":
            only = set(argv[i + 1].split(","))
        if a == "--lang":
            langs = [argv[i + 1]]
    cast = json.loads((DATA / "cast.json").read_text())
    made = skipped = 0
    for l in all_lines():
        if l["lang"] not in langs or (only and l["who"] not in only):
            continue
        p = OUT_AUDIO / l["lang"] / (l["id"] + ".mp3")
        if p.exists() and p.stat().st_size > 0:
            skipped += 1
            continue
        ref = cast.get(l["who"], {}).get(l["lang"], {}).get("_id")
        if not ref:
            continue
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_bytes(tts(l["text"], ref))
        made += 1
        if made % 20 == 0:
            print("GENERATE %d made" % made)
    print("GENERATE done: %d made, %d already there" % (made, skipped))


if __name__ == "__main__":
    c = sys.argv[1] if len(sys.argv) > 1 else "lines"
    {"lines": cmd_lines, "cost": cmd_cost, "cast": cmd_cast, "samples": cmd_samples}.get(c, lambda: cmd_generate(sys.argv[2:]))()
