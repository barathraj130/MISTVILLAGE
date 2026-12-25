"""
Roads that touch, at one height (the user, 2026-12-24: "in many joints roads are overlapping"). chunk.py gives every
road its own smoothed profile, so where two run side by side, cross or meet at a junction their asphalt stood 5-25 cm
apart: a step in the road, one slab over the other. Here every road point may move a little up or down, all of them
solved together (least squares): the same height wherever two roads' asphalt touches, the change spread along each road
so that no grade is made, and no further than it needs. Footpaths, corners, yards, signals and the street's things
beside a road go with it; the junctions' surfaces are laid again over the roads that meet there; and a footpath that
ran on over a road or a junction stops at it.

    .venv/bin/python tools/citygen/levelroads.py [OUT_DIR] [--src=DIR] [--box=x0,z0,x1,z1]     # after overlaps.py and fitground.py, then fitground.py once more

Heights and the footpaths are written, in place (or to OUT_DIR). It needs the tiles as
fitground.py first left them (--src=DIR, a copy), not its own output.
"""
import math
import multiprocessing
import os
import re
import struct
import sys
import time

import numpy as np
import shapely
from scipy.sparse import coo_matrix, diags
from scipy.sparse.linalg import cg
from shapely.strtree import STRtree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib.common import path  # noqa: E402
import json  # noqa: E402

TILE, HN, HSTEP = 256.0, 33, 8.0
KERB = 0.17                    # paving beside a road stands no higher over it than this
SURF = 0.09                    # a road's surface over its line (city_streamer.gd RANK + 0.06)
OVER = 0.018                   # a junction's surface over the roads' (chunk.py: 0.008, too near: they flickered)
CLEAR = 0.010                  # ... and nowhere nearer them than this
UNDER = 0.012                  # the lesser of two roads that touch lies this far under the other: level, they'd flicker
TOUCH = 0.4                    # roads this near each other's asphalt are made level with it
APART = 0.6                    # ... unless one is this much over the other (a bridge)
STIFF = 5.0                    # how unwilling a road is to change its grade (m)
STAY = 0.05                    # ... and to move at all
FLY_H, FLY_RAMP = 8.6, 140.0   # = city_streamer.gd


def scan(buf):
    """Where each height in a tile file is: roads [(offset, n, w, class, flags, a0, len)] and the other things."""
    f = bytes(buf)
    hn, = struct.unpack_from("<i", f, 12)
    o = 16 + hn * hn * 4
    out = {"roads": [], "walks": [], "junc": [], "props": [], "yards": [], "life": [], "wires": []}

    def count():
        nonlocal o
        n, = struct.unpack_from("<i", f, o)
        o += 4
        return n
    for _ in range(count()):
        cid, fl, n, w, a0, ln = struct.unpack_from("<BBHfff", f, o)
        o += 24
        out["roads"].append((o, n, w, cid, fl, a0, ln))
        o += 12 * n
    for _ in range(count()):
        nv, = struct.unpack_from("<H", f, o + 6)
        o += 16 + 28 + 8 * nv
    out["walks_at"] = o
    for _ in range(count()):
        n, = struct.unpack_from("<H", f, o + 2)
        o += 8
        out["walks"].append((o, n))
        o += 12 * n
    out["walks_end"] = o
    for _ in range(count()):
        n, = struct.unpack_from("<H", f, o)
        o += 2
        out["junc"].append((o, n))
        o += 12 * n
    n = count()
    out["props"] = [(o + 21 * i + 1, 1) for i in range(n)]
    o += 21 * n
    for kind in ("yards", "life", "wires"):
        if o >= len(f):
            break
        n = count()
        if kind == "life":
            out["life"] = [(o + 21 * i + 1, 1) for i in range(n)]
            o += 21 * n
            continue
        for _ in range(n):
            m, = struct.unpack_from("<H", f, o + 1)
            o += 3
            out[kind].append((o, m))
            o += 12 * m
    assert o == len(f), "a tile's end isn't where it should be"
    return out


def pts(buf, o, n):
    return np.frombuffer(buf, "<f4", 3 * n, o).reshape(n, 3)


def load_roads(job):
    key, fn = job
    buf = open(fn, "rb").read()
    out = []
    for i, (o, n, w, cid, fl, a0, ln) in enumerate(scan(buf)["roads"]):
        p = pts(buf, o, n).astype(np.float64)
        lift = np.zeros(n)
        if fl & 2 and ln >= 250.0:
            s = a0 + np.concatenate([[0], np.cumsum(np.hypot(*np.diff(p[:, [0, 2]], axis=0).T))])
            sm = [np.clip(v / FLY_RAMP, 0, 1) for v in (s, ln - s)]
            lift = FLY_H * np.prod([v * v * (3 - 2 * v) for v in sm], axis=0)
        out.append((key, i, p, w, cid, lift, ln, bool(fl & 2 and ln >= 250.0)))
    return out


def load_juncs(job):
    buf = open(job[1], "rb").read()
    v = [pts(buf, o, n)[:n // 3 * 3] for o, n in scan(buf)["junc"]]
    return np.concatenate(v) if v else np.zeros((0, 3), np.float32)


def contacts(rng):
    """For samples across the roads' points in rng: the other roads' asphalt there. Rows of (seg a, f, seg b, g)."""
    a, b = rng
    X, D = A[a:b], B[a:b] - A[a:b]
    L = np.maximum(np.hypot(D[:, 0], D[:, 1]), 1e-6)
    nx = np.stack([D[:, 1], -D[:, 0]], 1) / L[:, None]
    rows = []
    for f in (0.02, 0.5, 0.98):
        for s in (-1.0, 0.0, 1.0):
            q = X + D * f + nx * (s * (W[a:b, None] * 0.5 - 0.1))
            i, j = TREE.query(shapely.points(q), predicate="dwithin", distance=WMAX * 0.5 + TOUCH)
            i = i + a
            k = R[i] != R[j]
            i, j = i[k], j[k]
            e = B[j] - A[j]
            g = ((q[i - a] - A[j]) * e).sum(1) / np.maximum((e ** 2).sum(1), 1e-9)
            on = (g > -0.02) & (g < 1.02)                  # (beside this piece, not off its end: the next one has it)
            g = np.clip(g, 0, 1)
            d = np.where(on, np.hypot(*(A[j] + e * g[:, None] - q[i - a]).T), np.inf)
            ya = YA[i] + (YB[i] - YA[i]) * f
            yb = YA[j] + (YB[j] - YA[j]) * g
            k = (np.abs(ya - yb) < APART) & (d < W[j] * 0.5 + TOUCH)
            rows.append(np.stack([i[k], np.full(k.sum(), f), j[k], g[k]], 1))
            del i, j, e, d
    return np.concatenate(rows)


def at_roads(q, reach):
    """The road pieces near each point: (point, piece, how far along it, distance from its asphalt's edge)."""
    i, j = TREE.query(shapely.points(q), predicate="dwithin", distance=reach + WMAX * 0.5)
    e = B[j] - A[j]
    ln = np.maximum(np.hypot(e[:, 0], e[:, 1]), 1e-6)
    r = q[i] - A[j]
    along = (r * e).sum(1) / ln
    off = np.maximum(np.maximum(-along, along - ln), 0.0)  # (past its end: its ribbon stops square)
    side = np.abs(r[:, 0] * e[:, 1] - r[:, 1] * e[:, 0]) / ln - W[j] * 0.5
    d = np.where((off > 0) | (side > 0), np.hypot(off, np.maximum(side, 0.0)), side)
    g = np.clip(along / ln, 0, 1)
    return i, j, g, d


def cut_walks(buf, s):
    """The footpaths of a tile again, less what lies over asphalt (separators in the middle of a road stay)."""
    rec, cut = [], 0
    for o, n in s["walks"]:
        fl, _, _, w = struct.unpack_from("<BBHf", buf, o - 8)
        v = pts(buf, o, n).astype(np.float64)
        raw = bytes(buf[o - 8:o + 12 * n])
        if fl & 8 or n < 2:
            rec.append(raw)
            continue
        line = shapely.linestrings(v[:, [0, 2]])
        d = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(v[:, [0, 2]], axis=0).T))])
        near = []
        for tree, ys in ((TREE, (YA + YB) / 2 + SURF), (JTREE, JY)):
            h = tree.query(line, predicate="dwithin", distance=w * 0.5 + (WMAX * 0.5 if tree is TREE else 0.0))
            h = h[np.abs(ys[h] - v[:, 1].mean()) < 1.0 + np.ptp(v[:, 1])]
            near += [shapely.buffer(LINES[h], np.maximum(W[h] * 0.5 + w * 0.5 - 0.15, 0.1), cap_style="flat")] if tree is TREE else [shapely.buffer(JPOLY[h], w * 0.5 - 0.15)]
        over = shapely.union_all(np.concatenate(near))
        if over.is_empty or line.intersection(over).length < 0.3:
            rec.append(raw)
            continue
        rest = line.difference(over)
        cut += line.length - rest.length
        for g in getattr(rest, "geoms", [rest]):
            if g.length < 1.0:
                continue
            c = np.asarray(g.coords)
            at = np.array([line.project(shapely.Point(q)) for q in c])
            c3 = np.column_stack([c[:, 0], np.interp(at, d, v[:, 1]), c[:, 1]]).astype("<f4")
            rec.append(raw[:2] + struct.pack("<Hf", len(c3), w) + c3.tobytes())
    return struct.pack("<i", len(rec)) + b"".join(rec), cut


GRID = np.array([(u, v, 6 - u - v) for u in range(7) for v in range(7 - u)]) / 6.0


def lay_over(q, juncs):
    """A junction's corners lifted until its flat triangles clear every road under them, not at the corners alone."""
    n3 = np.concatenate([np.arange(a, a + n // 3 * 3) for a, n in zip(np.cumsum([0] + [n for _, n in juncs[:-1]]), [n for _, n in juncs])]).reshape(-1, 3)
    _, at = np.unique(np.round(q / [0.02, 0.5, 0.02]).astype(np.int64), axis=0, return_inverse=True)
    at = at.ravel()
    t = q[n3]
    p = np.einsum("gc,tcx->tgx", GRID, t).reshape(-1, 3)
    i, j, g, d = at_roads(p[:, [0, 2]], 0.0)
    k = (d <= 0.0) & ~RAMP[j]                              # (a flyover's ramp comes down onto it: its paint stays on top)
    i, j, g = i[k], j[k], g[k]
    y = YA[j] + MA[j] + (YB[j] + MB[j] - YA[j] - MA[j]) * g + SURF + CLEAR
    k = np.abs(y - p[i, 1]) < 0.5
    need = np.full(len(p), -np.inf)
    np.maximum.at(need, i[k], y[k])
    h = np.zeros(at.max() + 1)
    h[at] = q[:, 1]
    first = h.copy()
    w = np.tile(GRID, (len(t), 1))
    c = np.repeat(at[n3], len(GRID), axis=0)
    for _ in range(12):
        low = need - (w * h[c]).sum(1)
        k = low > 0.001
        if not k.any():
            break
        up = np.zeros_like(h)
        for v in range(3):
            np.maximum.at(up, c[k, v], low[k] * w[k, v] / (w[k] ** 2).sum(1))
        h = np.minimum(h + up, first + 0.12)
    q[:, 1] = h[at]


def write(job):
    key, fn, dst = job
    buf = bytearray(open(fn, "rb").read())
    was = bytes(buf)
    s = scan(buf)
    for i, (o, n, *_rest) in enumerate(s["roads"]):
        if (key, i) in FIRST:
            v = np.frombuffer(buf, "<f4", 3 * n, o).reshape(n, 3)
            v[:, 1] += MOVE[NODE[FIRST[key, i]:FIRST[key, i] + n]].astype(np.float32)
    H = np.frombuffer(buf, "<f4", HN * HN, 16)
    gz, gx = np.divmod(np.arange(HN * HN), HN)
    ground = np.column_stack([key[0] * TILE + gx * HSTEP, H, key[1] * TILE + gz * HSTEP])
    spans = [x for k in ("walks", "props", "yards", "life", "wires") for x in s[k]]
    if s["roads"] or spans:                                # what's beside a road goes with the nearest one, the land too
        q = np.concatenate([pts(was, o, n) for o, n in spans] + [ground]).astype(np.float64)
        y, q = q[:, 1], q[:, [0, 2]]
        i, j, g, d = at_roads(q, 10.0)
        k = d < 10.0
        i, j, g, d = i[k], j[k], g[k], d[k]
        yr = YA[j] + (YB[j] - YA[j]) * g
        k = np.abs(yr - y[i]) < 3.0                        # (not a flyover overhead's)
        i, j, g, d = i[k], j[k], g[k], d[k]
        dy = np.zeros(len(q))
        order = np.lexsort((-d, i))         # the nearest last
        i, j, g, d = i[order], j[order], g[order], d[order]
        near = np.full(len(q), np.inf)
        np.minimum.at(near, i, np.maximum(d, 0.0))
        kerb = np.full(len(q), np.inf)                     # how high paving may stand here: a kerb over the road beside it
        k = (np.maximum(d, 0.0) <= near[i] + 1.0) & (near[i] < 4.0)
        top = np.full(len(q), -np.inf)
        np.maximum.at(top, i[k], (YA[j] + MA[j] + (YB[j] + MB[j] - YA[j] - MA[j]) * g)[k])
        kerb[np.isfinite(top)] = top[np.isfinite(top)] + SURF + KERB
        paved = {o for o, _ in s["walks"]} | {o for o, _ in s["yards"] if was[o - 3] == 6 or was[o - 3] > 100}
        dy[i] = (MA[j] + (MB[j] - MA[j]) * g) * np.clip((10.0 - d) / 6.0, 0, 1)
        at = 0
        for o, n in spans:
            v = np.frombuffer(buf, "<f4", 3 * n, o).reshape(n, 3)
            v[:, 1] += dy[at:at + n].astype(np.float32)
            if o in paved:
                v[:, 1] = np.minimum(v[:, 1], np.maximum(kerb[at:at + n], y[at:at + n] - 1.0))
            at += n
        H += dy[at:].astype(np.float32)
    if s["junc"]:                                          # the junctions: just over every road that's under them
        q = np.concatenate([pts(was, o, n) for o, n in s["junc"]]).astype(np.float64)
        i, j, g, d = at_roads(q[:, [0, 2]], 12.0)
        y = YA[j] + MA[j] + (YB[j] + MB[j] - YA[j] - MA[j]) * g
        k = np.abs(YA[j] + (YB[j] - YA[j]) * g + SURF - q[i, 1]) < 1.0
        i, y, d, ramp = i[k], y[k], d[k], RAMP[j[k]]
        own = np.zeros(len(q), bool)                       # (a ramp's height only where there's no other road)
        own[i[~ramp & (d < 4.0)]] = True
        k = ~(ramp & own[i])
        i, y, d = i[k], y[k], d[k]
        near = np.full(len(q), np.inf)
        np.minimum.at(near, i, np.maximum(d, 0.0))
        k = d <= near[i] + 0.3
        top = np.full(len(q), -np.inf)
        np.maximum.at(top, i[k], y[k])
        ok = np.isfinite(top)
        q[ok, 1] = top[ok] + SURF + OVER
        lay_over(q, s["junc"])
        at = 0
        for o, n in s["junc"]:
            v = np.frombuffer(buf, "<f4", 3 * n, o).reshape(n, 3)
            v[:, 1] = q[at:at + n, 1]
            at += n
    walks, cut = cut_walks(buf, s)
    now = bytes(buf)
    now = now[:s["walks_at"]] + walks + now[s["walks_end"]:]
    if dst == fn and now == was:
        return 0, cut
    with open(dst + ".tmp", "wb") as f:
        f.write(now)
    os.replace(dst + ".tmp", dst)
    return 1, cut


def main():
    global A, B, YA, YB, W, R, TREE, NODE, FIRST, MOVE, MA, MB, LINES, JTREE, JPOLY, JY, WMAX, RAMP
    t0 = time.time()
    city = path("godot", "assets", "city")
    src = next((s[6:] for s in sys.argv if s.startswith("--src=")), os.path.join(city, "chunks"))
    box = [[int(v) for v in s[6:].split(",")] for s in sys.argv if s.startswith("--box=")]   # (a trial: only these tiles written)
    args = [s for s in sys.argv[1:] if not s.startswith("--")]
    out = args[0] if args else src
    os.makedirs(out, exist_ok=True)
    skip = json.load(open(os.path.join(city, "index.json")))["classes"].index("footway")
    jobs = [((int(m[1]), int(m[2])), os.path.join(src, m[0])) for m in
            (re.match(r"CBE_(-?\d+)_(-?\d+)\.bin$", f) for f in sorted(os.listdir(src))) if m]
    mp = multiprocessing.get_context("fork")
    with mp.Pool(4) as pool:
        roads = [r for t in pool.imap(load_roads, jobs, chunksize=32) for r in t if r[4] != skip and len(r[2]) > 1]
    FIRST, n = {}, 0
    for key, i, p, *_ in roads:
        FIRST[key, i] = n
        n += len(p)
    P = np.concatenate([r[2] for r in roads])
    lift = np.concatenate([r[5] for r in roads])
    # one unknown per place: a road cut at a tile's edge, or roads that share a point, keep sharing it
    _, NODE = np.unique(np.round(np.column_stack([P[:, 0] / 0.05, P[:, 2] / 0.05, P[:, 1] / 0.25])).astype(np.int64), axis=0, return_inverse=True)
    NODE = NODE.ravel()
    m = NODE.max() + 1
    ends = np.cumsum([len(r[2]) for r in roads])
    a = np.setdiff1d(np.arange(n), ends - 1)               # each road's pieces, from point a to a + 1
    R = np.searchsorted(ends, a, side="right")
    A, B, YA, YB = P[a][:, [0, 2]], P[a + 1][:, [0, 2]], P[a, 1] + lift[a], P[a + 1, 1] + lift[a + 1]
    W = np.array([r[3] for r in roads])[R]
    WMAX = W.max()
    RAMP = np.array([r[7] for r in roads])[R]
    _, RANKS = np.unique(np.array([(r[3], -r[4], r[6]) for r in roads]).round(2), axis=0, return_inverse=True)
    RANKS = RANKS.ravel()                                  # (the greater the wider, then by class, then the longer)
    LINES = shapely.linestrings(np.stack([A, B], 1))
    TREE = STRtree(LINES)                                  # (the lines, not their ribbons: those took 1 GB, on an 8 GB Mac)
    XZ = P[:, [0, 2]].copy()
    del P, lift
    with mp.Pool(2) as pool:
        t3 = np.concatenate(pool.map(load_juncs, jobs, chunksize=64)).reshape(-1, 3, 3).astype(np.float64)
    JPOLY, JY = shapely.polygons(t3[:, :, [0, 2]]), t3[:, :, 1].mean(axis=1)
    k = shapely.area(JPOLY) > 0.01
    JPOLY, JY = JPOLY[k], JY[k]
    JTREE = STRtree(JPOLY)
    step = len(a) // 64 + 1
    with mp.Pool(2) as pool:
        C = np.concatenate(pool.map(contacts, [(q, min(q + step, len(a))) for q in range(0, len(a), step)]))
    i, f, j, g = C[:, 0].astype(int), C[:, 1], C[:, 2].astype(int), C[:, 3]
    miss = (YA[j] + (YB[j] - YA[j]) * g) - (YA[i] + (YB[i] - YA[i]) * f)
    miss += UNDER * np.sign(RANKS[R[i]] - RANKS[R[j]])     # (yi - yj is to come out at that, the lesser lower)
    print("  %d roads, %d points, %d places where they touch: %.3f m apart on average, %d over 5 cm (%ds)" % (
        len(roads), m, len(i), np.abs(miss).mean(), (np.abs(miss) > 0.05).sum(), time.time() - t0), flush=True)
    rows = np.arange(len(i))
    J = coo_matrix((np.concatenate([1 - f, f, g - 1, -g]), (np.tile(rows, 4), np.concatenate([NODE[a[i]], NODE[a[i] + 1], NODE[a[j]], NODE[a[j] + 1]]))),
                   shape=(len(i), m)).tocsr()
    L = np.maximum(np.hypot(*(B - A).T), 0.5)
    rows = np.arange(len(a))
    G = coo_matrix((np.concatenate([STIFF / np.sqrt(L), -STIFF / np.sqrt(L)]), (np.tile(rows, 2), np.concatenate([NODE[a], NODE[a + 1]]))), shape=(len(a), m)).tocsr()
    w = 1.0 / (1.0 + (miss / 0.3) ** 2)
    x = np.zeros(m)
    for it in range(3):                                    # (twice more, a real difference in height left as one: it
        M = J.T @ diags(w) @ J + G.T @ G + diags(np.full(m, STAY ** 2))   # doesn't drag the roads round it)
        x, bad = cg(M, J.T @ (w * miss), x0=x, rtol=1e-6, maxiter=4000)
        left = miss - J @ x
        w = 1.0 / (1.0 + (left / 0.15) ** 2)
    MOVE = x
    print("  most moved: " + "  ".join("%.2f at %.0f,%.0f" % (x[NODE[q]], XZ[q, 0], XZ[q, 1]) for q in np.argsort(-np.abs(x[NODE]))[:400:40]))
    print("  after: %.3f m apart, %d over 5 cm; roads moved %.3f m on average, %.2f at most, %d points over 10 cm (%ds)" % (
        np.abs(left).mean(), (np.abs(left) > 0.05).sum(), np.abs(x).mean(), np.abs(x).max(), (np.abs(x) > 0.1).sum(), time.time() - t0), flush=True)
    grade = np.abs((x[NODE[a + 1]] - x[NODE[a]]) / L)
    print("  grades changed by %.2f%% (99 of 100 pieces under %.1f%%)" % (100 * grade.mean(), 100 * np.quantile(grade, 0.99)))
    if box:
        x0, z0, x1, z1 = box[0]
        jobs = [(k, f) for k, f in jobs if x0 <= k[0] <= x1 and z0 <= k[1] <= z1]
    MA, MB = x[NODE[a]], x[NODE[a + 1]]
    del J, G, M, C, i, f, j, g, miss, left, w
    with mp.Pool(4) as pool:
        got = list(pool.imap_unordered(write, [(k, f, os.path.join(out, os.path.basename(f))) for k, f in jobs], chunksize=32))
    print("LEVELROADS %d tiles written, %.0f m of footpath taken off the asphalt (%ds)" % (sum(g[0] for g in got), sum(g[1] for g in got), time.time() - t0), flush=True)


if __name__ == "__main__":
    main()
