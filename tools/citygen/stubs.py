"""
Asphalt that runs out into a main road's middle and stops there (the user, 2026-12-26: "connection road are not good
it is overlapping"). A side street that meets one carriageway of a divided road has its junction's surface laid right
across that carriageway and on into the median, a square of road ending in the grass, the kerb broken round it. This
finds every one that reaches one carriageway and not the other, and writes godot/assets/city/stubs.json, read by
city_streamer.gd, which leaves that much of the junction out:

    .venv/bin/python tools/citygen/stubs.py [--list]     # after chunk.py and divided.py; under a minute

    {"cx,cz": [[x, z, ...], ...]}, each stub's outline
"""
import collections
import glob
import json
import math
import os
import struct
import sys
import time

import numpy as np
from shapely.geometry import LineString, Polygon, box
from shapely.ops import unary_union
from shapely.strtree import STRtree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib.tiles import read_tile  # noqa: E402

CITY = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../godot/assets/city")
T0 = time.time()
idx = json.load(open(CITY + "/index.json"))
T, CLASSES = float(idx["tile"]), idx["classes"]
MAIN = ("motorway", "trunk", "primary", "secondary", "tertiary")
ACROSS = 45.0          # the other carriageway's line, at most this far from this one's
LEAST = 1.5            # m2: anything smaller isn't seen



def has_main(f):
    """quickly, by the roads alone: has this tile a one-way main road on the ground"""
    b = open(f, "rb").read()
    k = struct.unpack_from("<iii", b, 4)
    o = 16 + k[2] * k[2] * 4
    n, = struct.unpack_from("<i", b, o)
    o += 4
    for _ in range(n):
        cid, fl, cnt = struct.unpack_from("<BBH", b, o)
        if fl & 1 and CLASSES[cid] in MAIN:
            return k[:2], True
        o += 24 + 12 * cnt
    return k[:2], False


files = {}
want = set()
for f in glob.glob(CITY + "/chunks/*.bin"):
    k, main = has_main(f)
    files[k] = f
    if main:
        want |= {(k[0] + x, k[1] + z) for x in (-1, 0, 1) for z in (-1, 0, 1)}
tiles = {k: read_tile(files[k]) for k in want if k in files}
print("%d of %d tiles near a divided road (%.0f s)" % (len(tiles), len(files), time.time() - T0), flush=True)

segs = []                          # (a, b, direction, half width, tile, road) of every one-way main road on the ground
minor = []                         # the other roads' ribbons
for k, t in tiles.items():
    for ri, r in enumerate(t["roads"]):
        if r["fl"] & 2 and r["len"] >= 250.0:
            continue               # (a flyover, up over it)
        p = r["p"][:, [0, 2]].astype(float)
        if len(p) < 2:
            continue
        if r["fl"] & 1 and CLASSES[r["cid"]] in MAIN:
            for a, b in zip(p[:-1], p[1:]):
                d = b - a
                n = math.hypot(*d)
                if n > 0.05:
                    segs.append((a, b, d / n, r["w"] / 2, k, ri))
        elif np.hypot(*(p[-1] - p[0])) > 0.05 or len(p) > 2:
            minor.append(LineString(p).buffer(r["w"] / 2, cap_style=2))
lines = [LineString([s[0], s[1]]) for s in segs]
tree = STRtree(lines)
ribs = [LineString([s[0] - s[2] * 0.2, s[1] + s[2] * 0.2]).buffer(s[3], cap_style=2) for s in segs]
ribtree = STRtree(ribs)
minortree = STRtree(minor)

# the strips between a carriageway and the one coming the other way, on the driver's right
bands = []
for a, b, d, h, k, ri in segs:
    right = np.array([-d[1], d[0]])
    m = (a + b) / 2
    ray = LineString([m + right * (h * 0.5), m + right * ACROSS])
    best = None
    for j in tree.query(ray):
        s = segs[j]
        if float(np.dot(s[2], d)) > -0.8:
            continue
        x = ray.intersection(lines[j])
        if x.is_empty:
            continue
        g = math.hypot(x.centroid.x - m[0], x.centroid.y - m[1])
        if best is None or g < best[0]:
            best = (g, s[3])
    if best and best[0] - h - best[1] > 1.0:
        far = best[0] - best[1]
        bands.append(Polygon([a - d * 0.1 + right * h, b + d * 0.1 + right * h, b + d * 0.1 + right * far, a - d * 0.1 + right * far]))
bandtree = STRtree(bands)
print("%d one-way pieces, %d with a median beside them (%.0f s)" % (len(segs), len(bands), time.time() - T0), flush=True)

# all the asphalt that isn't a carriageway, in those strips: the junctions' and the side streets'. A piece of it that
# comes to both carriageways is an opening (a crossing, a U-turn); one that comes to a single one is a stub
band = unary_union(bands)
juncs = []                         # (its tile, its surface)
for k, t in tiles.items():
    for v in t["junc"]:
        if len(bandtree.query(box(v[:, 0].min(), v[:, 2].min(), v[:, 0].max(), v[:, 2].max()))) == 0:
            continue
        J = unary_union([p.buffer(0.01) for p in (Polygon(v[i:i + 3][:, [0, 2]]) for i in range(0, len(v) - 2, 3)) if p.area > 1e-4])
        if not J.is_empty:
            juncs.append((k, J))
print("%d junctions by a median (%.0f s)" % (len(juncs), time.time() - T0), flush=True)
side = [m for m in minor if len(bandtree.query(m))]
both = unary_union([j[1] for j in juncs] + side)
rest = both.intersection(band).difference(unary_union([ribs[i] for i in sorted({int(q) for m in side + [j[1] for j in juncs] for q in ribtree.query(m.buffer(2.0))})]).buffer(0.02))
out = collections.defaultdict(list)
found, through = [], 0
for g in getattr(rest, "geoms", [rest]):
    if g.geom_type != "Polygon" or g.area < LEAST:
        continue
    e = g.buffer(0.6)
    ways = []
    for i in ribtree.query(e):
        if ribs[i].intersection(e).area > 0.3 and not any(float(np.dot(w, segs[i][2])) > 0.3 for w in ways):
            ways.append(segs[i][2])
    if len(ways) > 1:
        through += 1
        continue
    street = sum(m.intersection(g).area for m in side if m.intersects(g))
    c = g.representative_point()
    if len(ways) == 1 and g.area > 10.0 and street < 0.2 * g.area and g.area < 100.0:   # (looked at, 2026-12-26: the ones a side street's own ribbon
        #  fills, (-1480, 183) and (-528, 1862), are wide open crossings, and the great one at (1978, 2251) is a
        #  crossing under a flyover that joins the roads on both sides: all left)
        cut = g.buffer(0.05, join_style=2).simplify(0.05)
        for k, J in juncs:
            if J.intersects(cut):
                out["%d,%d" % k].append([round(float(n), 2) for q in list(cut.exterior.coords)[:-1] for n in q])
    found.append((g.area, c.x, c.y, street, len(ways)))
print("%d stubs, %d openings that go through (%.0f s)" % (len(found), through, time.time() - T0))
for f in sorted(found, reverse=True):
    print("  %.0f m2 at (%.0f, %.0f), %.0f m2 of it a side street's own, by %d carriageway" % f)
json.dump(out, open(CITY + "/stubs.json", "w"), separators=(",", ":"))
