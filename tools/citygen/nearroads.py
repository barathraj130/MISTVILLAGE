"""
For each tile, the roads of the tiles beside it that reach over its edge (or to 2 m of it): godot/assets/city/nearroads.bin
("CNRD", tiles, then for each: cx, cz, n, and n x (x0, z0, x1, z1, half width) as floats). A tile's plants are set out knowing its own roads only
(city_streamer.gd _forest), so a tree at the edge could stand in the next tile's road (the user, 2026-12-24: "in some
area plants and trees are in middle").

    .venv/bin/python tools/citygen/nearroads.py        # after chunk.py; a few seconds
"""
import glob
import json
import os
import struct
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib.tiles import read_tile  # noqa: E402

CITY = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../godot/assets/city")
T = float(json.load(open(CITY + "/index.json"))["tile"])
NEAR = 1.9
out = {}


def crosses(a, b, x0, z0, x1, z1):
    """does the line a-b pass through the box"""
    t0, t1 = 0.0, 1.0
    for p, q, lo, hi in ((a[0], b[0], x0, x1), (a[2], b[2], z0, z1)):
        d = q - p
        if abs(d) < 1e-6:
            if p < lo or p > hi:
                return False
            continue
        u, v = (lo - p) / d, (hi - p) / d
        t0, t1 = max(t0, min(u, v)), min(t1, max(u, v))
    return t0 <= t1


n = 0
for f in glob.glob(CITY + "/chunks/*.bin"):
    t = read_tile(f)
    cx, cz = t["cx"], t["cz"]
    for r in t["roads"]:
        h = r["w"] / 2
        p = r["p"]
        for a, b in zip(p[:-1], p[1:]):
            lo = (min(a[0], b[0]) - h - NEAR, min(a[2], b[2]) - h - NEAR)
            hi = (max(a[0], b[0]) + h + NEAR, max(a[2], b[2]) + h + NEAR)
            for i in range(int(lo[0] // T), int(hi[0] // T) + 1):
                for j in range(int(lo[1] // T), int(hi[1] // T) + 1):
                    g = h + NEAR
                    if (i, j) != (cx, cz) and crosses(a, b, i * T - g, j * T - g, (i + 1) * T + g, (j + 1) * T + g):
                        out.setdefault((i, j), []).append([float(v) for v in (a[0], a[2], b[0], b[2], h)])
                        n += 1
with open(CITY + "/nearroads.bin", "wb") as f:
    f.write(b"CNRD" + struct.pack("<i", len(out)))
    for (i, j), q in sorted(out.items()):
        f.write(struct.pack("<iii", i, j, len(q)))
        f.write(np.array(q, "<f4").tobytes())
print("%d pieces for %d tiles, %.2f MB" % (n, len(out), os.path.getsize(CITY + "/nearroads.bin") / 1e6))
