"""
Roads lying over each other (the user, 2026-12-23: "in many places road are overlapping"): a slip road running into
its main road, a service lane against it, two streets drawn closer than they are wide (config/roads.yaml widens them
all). Both surfaces were drawn at one height, each with its own lines and edges, flickering through each other. For
every point of the lesser road of two running side by side this finds how much of its width the other already covers,
and writes godot/assets/city/overlaps.json, read by city_streamer.gd, which lays only the rest of it:

    .venv/bin/python tools/citygen/overlaps.py       # after chunk.py and divided.py; about a minute

    {"cx,cz": {"road index in the chunk": [right, left, sink, open, ...]}}, in cm, four per point
    (as 16-bit numbers, base64) of the road: how far it is
    laid to the driver's right and left of its line; negative: only from that far on the other side; both together
    0: not at all there (it is wholly inside the other); sink: this much under the other, where they still touch.
    open: 1 its right edge has asphalt beyond it, 2 its left, 3 both: no edge line or dirt drawn there (the user,
    2026-12-23: the brown strips "in some area middle of the road also").

The wider road of two keeps its whole width (then the greater class, then the longer). Where they cross at an angle
the junction surfaces cover them (chunk.py); those are left alone.
"""
import base64
import json
import multiprocessing
import os
import re
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib.common import path  # noqa: E402
from lib.tiles import read_tile  # noqa: E402

ROOT = path("godot", "assets", "city")
ORDER = ["motorway", "trunk", "primary", "secondary", "tertiary", "unclassified", "residential", "living_street",
         "service", "track", "footway"]
ALONG = 0.7                    # side by side: their directions at least this near (45 degrees)
UNDER = 0.2                    # the lesser road goes on this far under the other's edge (no slit between them)
SINK = 2                       # cm the lesser road lies under the other where they still meet (a trim's end, a taper)
FILL = 1.0                     # a strip of land narrower than this between two roads is paved over
LEAST = 0.6                    # a sliver narrower than this isn't laid


def roads_of(cx, cz):
    fn = os.path.join(ROOT, "chunks", "CBE_%d_%d.bin" % (cx, cz))
    if not os.path.exists(fn):
        return []
    dv = DIV.get("%d,%d" % (cx, cz), {})
    out = []
    for i, r in enumerate(read_tile(fn)["roads"]):
        p = r["p"][:, [0, 2]].astype(np.float64)
        if len(p) < 2 or (r["fl"] & 2 and r["len"] >= 250.0):          # (a flyover passes over)
            continue
        e = dv.get(str(i))
        med = np.array(e, float).reshape(-1, 3)[:, 2] if e else np.zeros(len(p))
        side = np.array(e, float).reshape(-1, 3)[:, :2] / 100 if e else np.full((len(p), 2), r["w"] / 2)
        d = np.empty_like(p)
        d[1:-1], d[0], d[-1] = p[2:] - p[:-2], p[1] - p[0], p[-1] - p[-2]
        d /= np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-9)
        out.append({"i": i, "p": p, "d": d, "side": side, "med": med, "lo": p.min(0) - r["w"] / 2, "hi": p.max(0) + r["w"] / 2,
                    "key": (round(r["w"], 2), -ORDER.index(CLS[r["cid"]]), round(float(r["len"]), 2), r["fl"] & 1)})
    return out


def cover(q, n, o):
    """What of the lines through q (one a row, along n: the driver's right) road o covers: from, to (nan: none)."""
    a, b = o["p"][:-1], o["p"][1:]
    s = b - a
    L = np.linalg.norm(s, axis=1)
    ok = L > 0.05
    a, s, L = a[ok], s[ok], L[ok]
    sr, sl = o["side"][:-1][ok], o["side"][1:][ok]
    if not len(a):
        return None
    det = n[:, 0:1] * -s[None, :, 1] + s[None, :, 0] * n[:, 1:2]                  # q + n * k = a + s * t
    along = np.abs(det) / L                                                       # (how nearly the two run together)
    qa = a[None] - q[:, None]
    with np.errstate(divide="ignore", invalid="ignore"):
        k = (qa[..., 0] * -s[None, :, 1] + s[None, :, 0] * qa[..., 1]) / det
        t = (n[:, 0:1] * qa[..., 1] - n[:, 1:2] * qa[..., 0]) / det
    good = (along > ALONG) & (t > -1e-6) & (t < 1 + 1e-6)
    k = np.where(good, k, np.inf)
    best = np.argmin(np.abs(k), axis=1)
    row = np.arange(len(q))
    hit = good[row, best]
    tt = np.clip(np.where(hit, t[row, best], 0.0), 0, 1)[:, None]
    side = (sr[best] * (1 - tt) + sl[best] * tt) / np.maximum(along[row, best], ALONG)[:, None]
    same = (n[:, 0] * -s[best, 1] + n[:, 1] * s[best, 0]) > 0                      # (running the same way as this one)
    c = np.where(hit, k[row, best], np.nan)
    right, left = np.where(same, side[:, 0], side[:, 1]), np.where(same, side[:, 1], side[:, 0])
    return c - left, c + right


def tile(key):
    cx, cz = key
    mine = roads_of(cx, cz)
    if not mine:
        return key, {}
    near = [r for dx in (-1, 0, 1) for dz in (-1, 0, 1) for r in (mine if dx == dz == 0 else roads_of(cx + dx, cz + dz))]
    out = {}
    for r in mine:
        p, d, N = r["p"], r["d"], len(r["p"])
        rt = np.stack([-d[:, 1], d[:, 0]], 1)
        at = np.repeat(np.arange(N), 5)                   # each point, half way and all the way to the next on each side
        off = np.tile([-1.0, -0.5, 0.0, 0.5, 1.0], N)
        f = np.clip(at + off, 0, N - 1)
        lo = np.minimum(f.astype(int), N - 2)
        q = p[lo] + (p[lo + 1] - p[lo]) * (f - lo)[:, None]
        n = rt[at]
        sink = np.zeros(N)
        hi, le = r["side"][:, 0].copy(), -r["side"][:, 1].copy()
        cut = (r["med"] < 0).any()
        full = np.stack([hi, -le], 1)
        beyond = np.zeros((N, 2), bool)
        beyond[:, 0] = r["med"] < 0                       # (a main road's median left open)
        grow = np.zeros((N, 2))
        for o in sorted(near, key=lambda o: o["key"], reverse=True):
            if o is r or (o["lo"] > r["hi"] + 1).any() or (o["hi"] < r["lo"] - 1).any():
                continue
            lesser = o["key"] > r["key"]
            got = cover(q, n, o)
            if got is None:
                continue
            a, b = got[0].reshape(N, 5), got[1].reshape(N, 5)
            with np.errstate(invalid="ignore"):
                for c, (near_, far) in enumerate(((a[:, 2], b[:, 2]), (-b[:, 2], -a[:, 2]))):
                    g = near_ - full[:, c]                # (from this edge to where the other road begins)
                    on = (g < FILL) & (far > full[:, c] + 0.3)
                    if c == 0:
                        on &= r["med"] <= 0
                    beyond[:, c] |= on
                    if lesser:
                        grow[:, c] = np.maximum(grow[:, c], np.where(on & (g > 0), g + 0.1, 0.0))
            if not lesser:
                continue
            with np.errstate(invalid="ignore"):
                meets = ((a < hi[:, None]) & (b > le[:, None])).any(1)
            meets[[0, -1]] = False                        # (its ends level with the next piece of it)
            if not meets.any() and np.isnan(a[[0, -1], 2]).all():
                continue
            cut = cut or meets.any()
            sink[meets] = SINK
            a, b = a.max(1) + UNDER, b.min(1) - UNDER      # (covered all the way to the points either side; nan: isn't)
            with np.errstate(invalid="ignore"):
                some = (b - a > 0.3) & (hi - le > 0)
                left, right = some & (a <= le) & (b > le), some & (b >= hi) & (a < hi)
            if not (left | right).any():
                continue
            cut = True
            both = left & right
            le = np.where(left, np.minimum(np.nan_to_num(b), hi), le)
            hi = np.where(right & ~both, np.maximum(np.nan_to_num(a), le), hi)
            thin = (left | right) & (hi - le < LEAST)
            mid = np.where(left, le, hi)                  # (a sliver: nothing, at the other road's edge)
            le, hi = np.where(thin, mid, le), np.where(thin, mid, hi)
        for _ in range(2):                                # (a point or two missed between others: the same edge)
            beyond[1:-1] |= beyond[:-2] & beyond[2:]
        beyond[1:-2] |= beyond[:-3] & beyond[3:]
        whole = np.abs(np.stack([hi, -le], 1) - full) < 0.01
        now = np.stack([hi, -le], 1) + np.where(whole, grow, 0.0)
        if cut or beyond.any():
            out[str(r["i"])] = base64.b64encode(np.rint(np.column_stack([now * 100, sink, beyond @ [1, 2]])).astype("<i2").tobytes()).decode()
    return key, out


def main():
    global DIV, CLS
    CLS = json.load(open(os.path.join(ROOT, "index.json")))["classes"]
    DIV = json.load(open(os.path.join(ROOT, "divided.json")))
    keys = sorted((int(m[1]), int(m[2])) for m in
                  (re.match(r"CBE_(-?\d+)_(-?\d+)\.bin$", f) for f in os.listdir(os.path.join(ROOT, "chunks"))) if m)
    out = {}
    with multiprocessing.get_context("fork").Pool(4) as pool:
        for (cx, cz), row in pool.imap_unordered(tile, keys, chunksize=32):
            if row:
                out["%d,%d" % (cx, cz)] = row
    out = {k: out[k] for k in sorted(out)}
    fn = os.path.join(ROOT, "overlaps.json")
    with open(fn, "w") as f:
        json.dump(out, f, separators=(",", ":"))
    print("OVERLAPS %d tiles, %d roads trimmed, %.0f kB" % (len(out), sum(map(len, out.values())), os.path.getsize(fn) / 1000))


if __name__ == "__main__":
    main()
