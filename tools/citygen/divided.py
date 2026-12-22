"""
Divided main roads (the user, 2026-12-22: "give center median and correct the lines in the road", "correct the road
in bridge"). The map has each direction of a main road as its own one-way line; widened (config/roads.yaml), the two
carriageways lie over each other, each painting its lines on the other. This finds, for every point of those lines,
how far each carriageway really reaches, and writes godot/assets/city/divided.json, read by city_streamer.gd:

    python3 tools/citygen/divided.py          # after the chunks are (re)made; a few seconds, needs only Python

    {"cx,cz": {"road index in the chunk": [right, left, median, ...]}}, in cm, one triple per point of the road:
      right   from the line to the carriageway's edge on the driver's right (the middle of the road)
      left    to its left edge (the kerb): its half width, less on a flyover beside a road on the ground
      median  its half of the raised median beyond the right edge; negative: open there (a junction), plain asphalt
"""
import collections
import heapq
import json
import math
import os
import re
import struct

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "godot", "assets", "city")
MAIN = ("motorway", "trunk", "primary", "secondary")
MED, MED_FLY = 0.6, 0.4        # half the median: planted on the ground, two crash barriers back to back on a flyover
WIDE = 1.6                     # a gap wider than this (each side) keeps the city data's own separator strip
MIN_LEFT = 4.0                 # a flyover's carriageway at least this far left of its line
SLOPE = 1.0 / 8.0              # an edge moves in or out at most this much a metre
CELL = 32.0


def read_tile(path, classes):
    b = open(path, "rb").read()
    hn = struct.unpack_from("<i", b, 12)[0]
    o = 16 + hn * hn * 4
    n, = struct.unpack_from("<i", b, o)
    o += 4
    out = []
    for i in range(n):
        cid, fl, cnt, w, a0, ln, c0, c1 = struct.unpack_from("<BBHfffff", b, o)
        o += 24
        v = struct.unpack_from("<%df" % (cnt * 3), b, o)
        o += 12 * cnt
        c = classes[cid]
        out.append({"i": i, "c": c, "one": fl & 1, "fly": bool(fl & 2) and ln >= 250.0, "half": w / 2, "a0": a0, "len": ln,
                    "c0": c0, "c1": c1, "p": [(v[q * 3], v[q * 3 + 2]) for q in range(cnt)]})
    return out


def cells(a, b):
    for gx in range(int(min(a[0], b[0]) // CELL), int(max(a[0], b[0]) // CELL) + 1):
        for gz in range(int(min(a[1], b[1]) // CELL), int(max(a[1], b[1]) // CELL) + 1):
            yield gx, gz


def around(grid, x, z):
    seen = set()
    for gx in range(int(x // CELL) - 1, int(x // CELL) + 2):
        for gz in range(int(z // CELL) - 1, int(z // CELL) + 2):
            for s in grid.get((gx, gz), ()):
                if id(s) not in seen:
                    seen.add(id(s))
                    yield s


def crossing(a, b, c, d):
    r, s = (b[0] - a[0], b[1] - a[1]), (d[0] - c[0], d[1] - c[1])
    k = r[0] * s[1] - r[1] * s[0]
    if abs(k) < 1e-9:
        return None
    q = (c[0] - a[0], c[1] - a[1])
    t, u = (q[0] * s[1] - q[1] * s[0]) / k, (q[0] * r[1] - q[1] * r[0]) / k
    return (a[0] + r[0] * t, a[1] + r[1] * t) if 0 <= t <= 1 and 0 <= u <= 1 else None


def main():
    classes = json.load(open(os.path.join(ROOT, "index.json")))["classes"]
    tiles = {}
    for f in sorted(os.listdir(os.path.join(ROOT, "chunks"))):
        m = re.match(r"CBE_(-?\d+)_(-?\d+)\.bin$", f)
        if m:
            tiles[int(m[1]), int(m[2])] = read_tile(os.path.join(ROOT, "chunks", f), classes)
    main_, other = collections.defaultdict(list), collections.defaultdict(list)
    for rs in tiles.values():
        for r in rs:
            r["main"] = r["one"] and r["c"] in MAIN and len(r["p"]) > 1
            for a, b in zip(r["p"], r["p"][1:]):
                L = math.hypot(b[0] - a[0], b[1] - a[1])
                if L < 0.05:
                    continue
                s = (a, b, (b[0] - a[0]) / L, (b[1] - a[1]) / L, L, r)
                for g in cells(a, b):
                    if r["main"]:
                        main_[g].append(s)
                    if r["c"] not in ("footway", "track"):
                        other[g].append(s)
    # where other roads meet the main ones on the ground: the median stays open there [point, how far round]
    meets = collections.defaultdict(list)

    def meet(q, reach):
        meets[int(q[0] // CELL), int(q[1] // CELL)].append((q, reach))
    for rs in tiles.values():
        for r in rs:
            if r["fly"] or r["c"] in ("footway", "track") or len(r["p"]) < 2:
                continue
            if not r["main"]:
                run = sum(math.dist(a, b) for a, b in zip(r["p"], r["p"][1:]))
                if r["c0"] > 0 and r["a0"] < 0.05:
                    meet(r["p"][0], r["half"] + 4.0)
                if r["c1"] > 0 and r["a0"] + run > r["len"] - 0.05:
                    meet(r["p"][-1], r["half"] + 4.0)
            for a, b in zip(r["p"], r["p"][1:]):
                done = set()
                for g in cells(a, b):
                    for s in main_.get(g, ()):
                        o = s[5]
                        if o is r or o["fly"] or id(s) in done:
                            continue
                        done.add(id(s))
                        L = math.dist(a, b)
                        if L < 0.05 or abs((b[0] - a[0]) / L * s[2] + (b[1] - a[1]) / L * s[3]) > 0.7:
                            continue
                        x = crossing(a, b, s[0], s[1])
                        if x:
                            meet(x, r["half"] + 4.0)
    # each point: how far to the opposite carriageway's line, on the driver's right
    nodes = {}                                 # (x, z, fly) → [right, left] wanted; the same point in the next piece is one
    edges = collections.defaultdict(list)
    gap = {}
    for rs in tiles.values():
        for r in rs:
            if not r["main"]:
                continue
            p, n = r["p"], len(r["p"])
            r["keys"] = []
            for i, (x, z) in enumerate(p):
                a, b = p[max(i - 1, 0)], p[min(i + 1, n - 1)]
                L = math.dist(a, b) or 1.0
                dx, dz = (b[0] - a[0]) / L, (b[1] - a[1]) / L
                D = None
                for slack in (1.0, 12.0):          # (its line ending a little short, where a flyover begins: carried on)
                    if D is not None:
                        break
                    for s in around(main_, x, z):
                        if s[5]["fly"] != r["fly"] or s[2] * dx + s[3] * dz > -0.85:
                            continue
                        t = (x - s[0][0]) * s[2] + (z - s[0][1]) * s[3]
                        if t < -slack or t > s[4] + slack:
                            continue
                        o = (s[0][0] + s[2] * t - x) * -dz + (s[0][1] + s[3] * t - z) * dx
                        if 0.8 < o < 30.0 and (D is None or o < D):
                            D = o
                half, left = r["half"], r["half"]
                right, m = half, MED_FLY if r["fly"] else MED
                if D is not None:
                    right = min(half, D / 2 - min(m, max(0.0, (D - 3.0) / 2)))
                if r["fly"]:                       # clear of a road alongside on the ground, on the kerb side
                    for s in around(other, x, z):
                        if s[5]["fly"] or abs(s[2] * dx + s[3] * dz) < 0.9:
                            continue
                        t = (x - s[0][0]) * s[2] + (z - s[0][1]) * s[3]
                        if t < -1.0 or t > s[4] + 1.0:
                            continue
                        o = (s[0][0] + s[2] * t - x) * dz - (s[0][1] + s[3] * t - z) * dx
                        if 3.0 < o < 25.0:
                            left = min(left, max(MIN_LEFT, o - s[5]["half"] - 1.0))
                k = (round(x, 1), round(z, 1), r["fly"], round(dx), round(dz))
                r["keys"].append(k)
                gap[id(r), i] = D
                w = nodes.setdefault(k, [right, left])
                w[0], w[1] = min(w[0], right), min(w[1], left)
            for i in range(n - 1):
                d = math.dist(p[i], p[i + 1])
                edges[r["keys"][i]].append((r["keys"][i + 1], d))
                edges[r["keys"][i + 1]].append((r["keys"][i], d))
    for e in (0, 1):                               # eased along the road: no steps in the edge
        heap = [(w[e], k) for k, w in nodes.items()]
        heapq.heapify(heap)
        while heap:
            v, k = heapq.heappop(heap)
            if v > nodes[k][e]:
                continue
            for k2, d in edges[k]:
                if v + d * SLOPE < nodes[k2][e] - 1e-6:
                    nodes[k2][e] = v + d * SLOPE
                    heapq.heappush(heap, (nodes[k2][e], k2))
    out, stat = {}, collections.Counter()
    for (cx, cz), rs in tiles.items():
        for r in rs:
            if not r["main"]:
                continue
            row, any_ = [], False
            p, n = r["p"], len(r["p"])
            for i, k in enumerate(r["keys"]):
                right, left = nodes[k]
                D, m = gap[id(r), i], 0.0
                if D is not None and D / 2 - r["half"] < WIDE:
                    m = max(0.0, D / 2 - right)
                    a, b = p[max(i - 1, 0)], p[min(i + 1, n - 1)]
                    L = math.dist(a, b) or 1.0
                    dx, dz = (b[0] - a[0]) / L, (b[1] - a[1]) / L
                    x, z = p[i]
                    if not r["fly"]:
                        for gx in range(int(x // CELL) - 1, int(x // CELL) + 2):
                            for gz in range(int(z // CELL) - 1, int(z // CELL) + 2):
                                for q, reach in meets.get((gx, gz), ()):
                                    al = (q[0] - x) * dx + (q[1] - z) * dz
                                    la = (q[0] - x) * -dz + (q[1] - z) * dx
                                    if abs(al) < reach and -r["half"] - 2 < la < D + r["half"] + 2:
                                        m = -abs(m)
                any_ = any_ or m != 0.0 or right < r["half"] - 0.01 or left < r["half"] - 0.01
                row += [round(right * 100), round(left * 100), round(m * 100)]
                if i:
                    stat["fly" if r["fly"] else "ground", "median" if m > 0.3 else "open" if m < 0 else "none"] += math.dist(p[i - 1], p[i]) / 1000
            if any_:
                out.setdefault("%d,%d" % (cx, cz), {})[str(r["i"])] = row
    with open(os.path.join(ROOT, "divided.json"), "w") as f:
        json.dump(out, f, separators=(",", ":"))
    for k, v in sorted(stat.items()):
        print(*k, "%.1f km" % v)
    print("%d tiles, %d roads, %.0f kB" % (len(out), sum(map(len, out.values())), os.path.getsize(f.name) / 1000))


if __name__ == "__main__":
    main()
