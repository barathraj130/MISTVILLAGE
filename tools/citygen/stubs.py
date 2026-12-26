"""
Asphalt that runs out into a main road's middle and stops there (the user, 2026-12-26: "connection road are not good
it is overlapping"). A side street that meets one carriageway of a divided road has its junction's surface laid right
across that carriageway and on into the median, a square of road ending in the grass, the kerb broken round it. This
finds every one that reaches one carriageway and not the other, and writes godot/assets/city/stubs.json, read by
city_streamer.gd, which leaves that much of the junction out:

    .venv/bin/python tools/citygen/stubs.py [--list]     # after chunk.py and divided.py; under a minute

    {"cx,cz": [[x, z, ...], ...],                         what is left out of the tile's junctions
     "ends": {"cx,cz": [[road, 0 start / 1 end, metres], ...]}}   side streets drawn that much shorter there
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
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import substring, unary_union
from shapely.strtree import STRtree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib.tiles import read_tile  # noqa: E402

CITY = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../godot/assets/city")
T0 = time.time()
idx = json.load(open(CITY + "/index.json"))
T, CLASSES = float(idx["tile"]), idx["classes"]
MAIN = ("motorway", "trunk", "primary", "secondary", "tertiary")
ACROSS = 45.0          # the other carriageway's line, at most this far from this one's
EDGE = 2.0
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
minor_of = []                      # (tile, road, its line, half its width) of each of `minor`
minor = []                         # the other roads' ribbons
for k, t in tiles.items():
    for ri, r in enumerate(t["roads"]):
        if r["fl"] & 2 and r["len"] >= 250.0:
            continue               # (a flyover, up over it)
        p = r["p"][:, [0, 2]].astype(float)
        if len(p) < 2:
            continue
        if r["fl"] & 1 and CLASSES[r["cid"]] in MAIN:
            for q, (a, b) in enumerate(zip(p[:-1], p[1:])):
                d = b - a
                n = math.hypot(*d)
                if n > 0.05:
                    segs.append((a, b, d / n, r["w"] / 2, k, ri, q))
        elif np.hypot(*(p[-1] - p[0])) > 0.05 or len(p) > 2:
            minor.append(LineString(p).buffer(r["w"] / 2, cap_style=2))
            minor_of.append((k, ri, p, r["w"] / 2))
lines = [LineString([s[0], s[1]]) for s in segs]
tree = STRtree(lines)
ribs = [LineString([s[0] - s[2] * 0.2, s[1] + s[2] * 0.2]).buffer(s[3], cap_style=2) for s in segs]
ribtree = STRtree(ribs)
minortree = STRtree(minor)

# the strips between a carriageway and the one coming the other way, on the driver's right
bands = []
edge_of = []                       # (its ends, the way to the median, half its width)
edges = []                         # each such carriageway's own last EDGE metres beside the median: its white line
for a, b, d, h, k, ri, _q in segs:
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
        edge_of.append((a - d * 0.1, b + d * 0.1, right, h))
        edges.append(Polygon([a - d * 0.1 + right * (h - EDGE), b + d * 0.1 + right * (h - EDGE), b + d * 0.1 + right * (h + 0.05), a - d * 0.1 + right * (h + 0.05)]))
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
found, through, open_ = [], 0, []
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
        open_.append(g.buffer(1.0))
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
    elif g.area > 3.0:
        open_.append(g.buffer(1.0))
    found.append((g.area, c.x, c.y, street, len(ways)))
print("%d stubs, %d openings that go through (%.0f s)" % (len(found), through, time.time() - T0))
for f in sorted(found, reverse=True):
    print("  %.0f m2 at (%.0f, %.0f), %.0f m2 of it a side street's own, by %d carriageway" % f)
# and the junctions that lay their asphalt over the carriageway's line and kerb beside a median that doesn't open there
# (the same day, the second of the two: the piece in the grass was gone, 25 m of the line and kerb still under it)
opentree, edgetree = STRtree(open_), STRtree(edges)
LIP = 0.05                        # m: a step in the asphalt that would show, and be felt
LIFT = 0.09                        # a road's surface over its data (city_streamer.gd RANK + 0.06)


def step_at(x, z, k, J):
    """how far the junction's surface is from the carriageway's own under it (None: not both there)"""
    pt = Point(x, z)
    yj = None
    for v in tiles[k]["junc"]:
        if not (v[:, 0].min() <= x <= v[:, 0].max() and v[:, 2].min() <= z <= v[:, 2].max()):
            continue
        for i in range(0, len(v) - 2, 3):
            A, B, C = v[i].astype(float), v[i + 1].astype(float), v[i + 2].astype(float)
            det = (B[2] - C[2]) * (A[0] - C[0]) + (C[0] - B[0]) * (A[2] - C[2])
            if abs(det) < 1e-6:
                continue
            u = ((B[2] - C[2]) * (x - C[0]) + (C[0] - B[0]) * (z - C[2])) / det
            w = ((C[2] - A[2]) * (x - C[0]) + (A[0] - C[0]) * (z - C[2])) / det
            if u > -0.01 and w > -0.01 and u + w < 1.01:
                yj = u * A[1] + w * B[1] + (1 - u - w) * C[1]
    if yj is None:
        return None
    for i in ribtree.query(pt):
        if ribs[i].contains(pt):
            a, b, d, h, sk, ri, qi = segs[i]
            y = tiles[sk]["roads"][ri]["p"][:, 1]
            f = min(max(float(np.dot(np.array([x, z]) - a, d)) / math.hypot(*(b - a)), 0.0), 1.0)
            return abs(yj - (float(y[qi]) * (1 - f) + float(y[qi + 1]) * f + LIFT))
    return None


lined, uneven, busy = [], 0, 0
cuts = []                          # (tile, the junction, what's cut from it)
for k, J in juncs:
    if any(J.intersects(open_[i]) for i in opentree.query(J)):
        continue                   # (the median opens there)
    near = [int(i) for i in edgetree.query(J)]
    if not near or unary_union([edges[i] for i in near]).intersection(J).area < 1.0:
        continue
    # (only a side street meeting one carriageway that runs straight by: at a crossroads or a roundabout the junction
    #  covers odd ends of line and dirt that would show in the middle of it)
    through_ways = [segs[i][2] for i in ribtree.query(J) if ribs[i].intersection(J).area > 1.0]
    streets = {minor_of[i][:2] for i in minortree.query(J) if minor[i].intersection(J).area > 1.0}
    if J.area > 500.0 or len(streets) > 2 or any(float(np.dot(w, through_ways[0])) < 0.95 for w in through_ways):
        busy += 1
        continue
    # as far in from the median as it takes for the junction to be level with the carriageway (some climb a foot over
    # it on their way to the other side), short of the street's own mouth
    wide = min(2.0 * edge_of[i][3] for i in near)
    for deep in np.arange(EDGE, wide - 1.4, 1.0):
        e = unary_union([Polygon([A + R * (h - deep), B + R * (h - deep), B + R * (h + 0.05), A + R * (h + 0.05)])
                         for A, B, R, h in (edge_of[i] for i in near)]).buffer(0.02).intersection(J)
        parts = [g for g in getattr(e, "geoms", [e]) if g.geom_type == "Polygon" and g.area >= 1.0]
        # (along the edge the cut leaves standing, not the piece that goes)
        steps = []
        for g in parts:
            rim = g.boundary.intersection(J.buffer(-0.15))
            if rim.length > 0.1:
                steps += [step_at(q.x, q.y, k, J) for q in (rim.interpolate(m) for m in np.arange(0.0, rim.length + 0.01, 0.7))]
        worst = max([q for q in steps if q is not None], default=0.0)
        if worst <= LIP:
            break
    if worst > LIP:
        uneven += 1                # (level nowhere: cut, it would leave a step along the lane)
        if "--list" in sys.argv:
            print("  uneven %.3f m at (%.0f, %.0f)" % (worst, J.centroid.x, J.centroid.y))
        continue
    for g in parts:
        c = g.buffer(0.05, join_style=2).simplify(0.03)
        cuts.append((k, J, c))
        r = g.representative_point()
        lined.append((g.area, r.x, r.y))
# the side street's own square end, till now under the junction there: how far back it goes to be under what's left
ends = collections.defaultdict(list)
pulled, stay = {}, set()
for ci, (k, J, c) in enumerate(cuts):
    left = J.difference(c).buffer(0.1)
    for i in minortree.query(c):
        mk, ri, p, h = minor_of[i]
        if minor[i].intersection(c).area < 0.02:
            continue
        for at in (0, 1):
            line = LineString(p if at == 0 else p[::-1])
            if not substring(line, 0.0, min(3.0, line.length)).buffer(h, cap_style=2).intersects(c):
                continue
            for m in np.arange(0.5, min(line.length - 1.0, 16.0), 0.5):
                if substring(line, m, line.length).buffer(h, cap_style=2, join_style=2).intersection(c).area < 0.01:
                    bare = substring(line, 0.0, m).buffer(h, cap_style=2).difference(left)
                    bare = bare.difference(unary_union([ribs[j] for j in ribtree.query(bare)]).buffer(0.1)) if not bare.is_empty else bare
                    if bare.area < 0.3:
                        pulled[(mk, ri, at)] = max(pulled.get((mk, ri, at), 0.0), float(m))
                    else:
                        stay.add(ci)
                    break
            else:
                stay.add(ci)
        if not any((mk, ri, at) in pulled for at in (0, 1)):
            stay.add(ci)           # (a street that runs on over it: left as it was)
for ci, (k, J, c) in enumerate(cuts):
    if ci not in stay:
        out["%d,%d" % k].append([round(float(n), 2) for q in list(c.exterior.coords)[:-1] for n in q])
for (mk, ri, at), m in pulled.items():
    ends["%d,%d" % mk].append([ri, at, m])
print("%d crossroads left; %d places where a junction covered the line beside an unbroken median: %d put right, %d not level, %d with a street over them; %d streets' ends drawn back (%.0f s)"
      % (busy, len(cuts) + uneven, len(cuts) - len(stay), uneven, len(stay), len(pulled), time.time() - T0))
if "--list" in sys.argv:
    for f in sorted(lined, reverse=True)[:40]:
        print("  %.0f m2 at (%.0f, %.0f)" % f)
out["ends"] = ends
json.dump(out, open(CITY + "/stubs.json", "w"), separators=(",", ":"))
