"""A parking box by the road for each place the story has him drive to that stands off the road (behind a building, in
a yard): place["park"] = [x, z, fx, fz] (story.gd _park_mark), on the kerb side nearest the place, the way traffic goes
there (left), clear of junctions, flyovers and other roads. Run from the project root: python tools/park_spots.py [--write]"""
import sys, math, json, os, re
sys.path.insert(0, "tools/citygen")
from lib.tiles import read_tile
from shapely.geometry import Point, Polygon, LineString
from shapely.ops import unary_union

CL = json.load(open("godot/assets/city/index.json"))["classes"]
SKIP = {"raghavan_house"}                         # (its own parking already)
AIM = {"codissia": (6256, -2582), "kongu_hospital": (7857, -2842)}   # (where his people stand: the fair, the gate)
FOOT = {"footway", "path", "steps", "pedestrian", "cycleway", "track"}


def around(x, z):
    R, B, J = [], [], []
    for i in range(-1, 2):
        for j in range(-1, 2):
            fn = f"godot/assets/city/chunks/CBE_{int(x // 256) + i}_{int(z // 256) + j}.bin"
            if os.path.exists(fn):
                t = read_tile(fn)
                R += [r for r in t["roads"] if len(r["p"]) > 1 and CL[r["cid"]] not in FOOT]
                B += [Polygon(b["xz"]).buffer(0) for b in t["blds"] if len(b["xz"]) > 2]
                J += [Polygon([(q[0], q[2]) for q in p]).buffer(0) for p in t["junc"] if len(p) > 2]
    return R, B, J


def spot(x, z, people):
    R, B, J = around(x, z)
    L = [LineString([(q[0], q[2]) for q in r["p"]]) for r in R]
    P = Point(x, z)
    jn = unary_union(J) if J else None
    best = None
    for r, l in zip(R, L):
        if r["fl"] & 2 or l.distance(P) > 130:
            continue
        s = 2.0
        while s < l.length - 2.0:
            a, b = l.interpolate(s - 1), l.interpolate(s + 1)
            fx, fz = b.x - a.x, b.y - a.y
            n = math.hypot(fx, fz)
            fx, fz = fx / n, fz / n
            m = l.interpolate(s)
            s += 3.0
            for d in ((1,) if r["fl"] & 1 else (1, -1)):
                hx, hz = fx * d, fz * d
                lx, lz = hz, -hx                      # (his left: the kerb)
                o = r["w"] / 2 - 1.5
                q = Point(m.x + lx * o, m.y + lz * o)
                if any(q.distance(w) < 5.0 for w in people):   # (not on top of those waiting for him there)
                    continue
                if jn is not None and jn.distance(q) < 9:
                    continue
                if any(k is not r and kl.distance(q) < k["w"] / 2 + 0.8 and (kl.distance(m) > 4 or k["fl"] & 2)
                       for k, kl in zip(R, L)):
                    continue
                cost = q.distance(P) + (0 if (x - m.x) * lx + (z - m.y) * lz > 0 else 18) + (6 if CL[r["cid"]] == "service" else 0)
                if best is None or cost < best[0]:
                    best = (cost, [round(v, 2) for v in (q.x, q.y, hx, hz)], CL[r["cid"]], round(q.distance(P)))
    return best


for f in ("prologue", "slice"):
    path = f"godot/story/{f}.json"
    text = open(path).read()
    d = json.loads(text)
    people = [Point(m) for m in ((float(a), float(b)) for a, b in re.findall(r'"world": \[\s*(-?[\d.]+),\s*(-?[\d.]+)\s*\]', text))]
    keys = {s.get("to") for s in d["steps"] if s.get("do") == "drive"}
    for s in d["steps"]:                              # (the delivery rounds: where he picks up and drops)
        if s.get("do") == "gigs":
            keys |= set(s["pickups"]) | set(s["drops"])
    for k in sorted(keys - {None}):
        p = d["places"].get(k)
        if not p or k in SKIP or p.get("park"):
            continue
        R, B, _ = around(p["x"], p["z"])
        off = min((LineString([(q[0], q[2]) for q in r["p"]]).distance(Point(p["x"], p["z"])) - r["w"] / 2 for r in R if not r["fl"] & 2), default=0)
        if off < 1.0:
            continue                                  # (on a road already)
        b = spot(*AIM.get(k, (p["x"], p["z"])), people)
        print(f, k, "off the road by %.0f m ->" % off, b)
        if b and "--write" in sys.argv:
            m = re.search(r'\n  "%s": \{\n' % re.escape(k), text[text.index('"places"'):])
            at = text.index('"places"') + m.end()
            text = text[:at] + '   "park": %s,\n   "park_near": 9,\n' % json.dumps(b[1]) + text[at:]
    json.loads(text)
    if "--write" in sys.argv:
        open(path, "w").write(text)
