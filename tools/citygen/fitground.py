"""
The land brought up to its roads (the user, 2026-12-23: "in many places road are overlapping and above the land
surface"). chunk.py sinks the ground 0.3 m under every road so that it never pokes through; with the road's own
0.09 m that left every edge without a footpath standing 0.4-0.7 m over the land, and the yards, walls and trees beside
it (placed on the true ground) in the air. Here each sunk ground point goes back up to the smoothed surface the roads
ride on (chunk.py ground_h, road_height), then only as far down again as keeps the drawn ground just under every road,
junction, footpath and yard over it. The ground along a tile's edge is made the same in both tiles (they were up to
0.7 m apart: a crack).

    .venv/bin/python tools/citygen/fitground.py [OUT_DIR]     # after chunk.py (or rewater.py); about a minute

Only the height block of each tile is written; run again, it only brings the ground down where something has been put
under it since (levelroads.py). With OUT_DIR the tiles go there
and the game's are left as they are.
"""
import math
import multiprocessing
import os
import re
import struct
import sys
import time

import numpy as np
from pyproj import Transformer
from scipy.interpolate import RegularGridInterpolator
from scipy.ndimage import gaussian_filter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib.common import area_utm, load, path  # noqa: E402
from lib.tiles import read_tile  # noqa: E402
import chunk as C  # noqa: E402

TILE, HN, HSTEP = C.TILE, C.HN, C.HSTEP
SURF = 0.09                    # a road's surface over its line (city_streamer.gd RANK + 0.06)
UNDER = {"road": 0.06, "junc": 0.07, "walk": 0.10, "yard": 0.03}     # the ground at least this far under each


def road_surface(cfg):
    """chunk.py road_height: the satellite heights smoothed, the surface every road rides on."""
    to_utm = Transformer.from_crs("EPSG:4326", cfg["crs"], always_xy=True)
    to_ll = Transformer.from_crs(cfg["crs"], "EPSG:4326", always_xy=True)
    e0, n0 = to_utm.transform(cfg["origin"]["lon"], cfg["origin"]["lat"])
    dem = C.Dem()
    pad = float(cfg.get("margin_m", 1500)) + 600.0
    ux0, uy0, ux1, uy1 = area_utm(cfg).bounds
    axx = np.arange(ux0 - e0 - pad, ux1 - e0 + pad + 10.0, 10.0)
    axz = np.arange(-(uy1 - n0) - pad, -(uy0 - n0) + pad + 10.0, 10.0)
    gx, gz = np.meshgrid(axx, axz)
    lon, lat = to_ll.transform(gx.ravel() + e0, -gz.ravel() + n0)
    rg = gaussian_filter(dem.sample(lat, lon).reshape(gx.shape).astype(np.float32), sigma=7.0, mode="nearest")
    return RegularGridInterpolator((axx, axz), rg.T, bounds_error=False, fill_value=None)


def across(p, w):
    """points over a road's or a strip's whole width, every 2 m or so along and across: (x, z, its line's height)"""
    k = 3
    f = np.arange(k) / k
    a, b = p[:-1], p[1:]
    q = np.concatenate([(a[:, None] + (b - a)[:, None] * f[None, :, None]).reshape(-1, 3), p[-1:]])
    d = np.gradient(p[:, [0, 2]], axis=0)
    d = np.concatenate([np.repeat(d[:-1], k, axis=0), d[-1:]])
    d = d / np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-9)
    n = max(3, int(math.ceil(w / 2.0)) + 1)
    o = np.linspace(-w / 2, w / 2, n)
    return np.stack([(q[:, 0:1] + d[:, 1:2] * o).ravel(), (q[:, 2:3] - d[:, 0:1] * o).ravel(), np.repeat(q[:, 1], n)], 1)


def tri_points(v):
    """points over triangles (three vertices each)"""
    v = v[:len(v) // 3 * 3].reshape(-1, 3, 3)
    bc = np.array([(i / 4, j / 4, 1 - i / 4 - j / 4) for i in range(5) for j in range(5 - i)])
    return np.einsum("bk,tkc->tbc", bc, v).reshape(-1, 3)[:, [0, 2, 1]]


def sunk_points(job):
    """a tile's ground, and which of its points chunk.py tile_ground sank under a road"""
    (cx, cz), fn = job
    t = read_tile(fn)
    B = np.full((HN, HN), np.inf, np.float32)
    for r in t["roads"]:
        p, reach = r["p"].astype(np.float64), r["w"] * 0.5 + 3.0
        i0 = np.maximum(0, np.floor((p[:, 2] - cz * TILE - reach) / HSTEP)).astype(int).tolist()
        i1 = np.minimum(HN - 1, np.ceil((p[:, 2] - cz * TILE + reach) / HSTEP)).astype(int).tolist()
        j0 = np.maximum(0, np.floor((p[:, 0] - cx * TILE - reach) / HSTEP)).astype(int).tolist()
        j1 = np.minimum(HN - 1, np.ceil((p[:, 0] - cx * TILE + reach) / HSTEP)).astype(int).tolist()
        for q, y in enumerate((p[:, 1] - 0.3).tolist()):
            s = B[i0[q]:i1[q] + 1, j0[q]:j1[q] + 1]
            np.minimum(s, y, out=s)
    return (cx, cz), np.array(t["H"]), np.abs(t["H"] - B) < 0.002, np.isfinite(B)


def too_high(job):
    """The places in a tile where the raised ground (G) would stand over what's built on it: per place its three
    ground points, their weights and the height it may have."""
    _, fn = job
    t = read_tile(fn)
    lim = []

    def add(s, d):
        s[:, 2] += d
        lim.append(s)
    for r in t["roads"]:
        if len(r["p"]) > 1:
            add(across(r["p"].astype(np.float64), r["w"]), SURF - UNDER["road"])
    for v in t["junc"]:
        add(tri_points(v.astype(np.float64)), -UNDER["junc"])
    for wk in t["walks"]:
        if len(wk["p"]) > 1:
            add(across(wk["p"].astype(np.float64), wk["w"] + 0.4), -UNDER["walk"])
    for kind, v in t["yards"]:
        if kind in (1, 2, 6):
            add(tri_points(v.astype(np.float64)), -UNDER["yard"])
    if not lim:
        return None
    s = np.concatenate(lim)
    fx, fz = (s[:, 0] - X0) / HSTEP, (s[:, 1] - Z0) / HSTEP
    W = G.shape[1]
    j, i = np.clip(np.floor(fx).astype(np.int64), 0, W - 2), np.clip(np.floor(fz).astype(np.int64), 0, G.shape[0] - 2)
    u, v = fx - j, fz - i
    up = u + v <= 1.0                                   # (the same two triangles a cell as city_streamer.gd _ground)
    k = np.stack([np.where(up, i * W + j, (i + 1) * W + j + 1), np.where(up, i * W + j + 1, (i + 1) * W + j),
                  np.where(up, (i + 1) * W + j, i * W + j + 1)], 1)
    w = np.stack([np.where(up, 1 - u - v, u + v - 1), np.where(up, u, 1 - u), np.where(up, v, 1 - v)], 1)
    h = G.ravel()[k]
    ok = np.isfinite(h).all(1)
    ok[ok] = (w[ok] * h[ok]).sum(1) > s[ok, 2]
    return k[ok], w[ok], s[ok, 2], len(s)


def main():
    global G, X0, Z0
    t0 = time.time()
    src = path("godot", "assets", "city", "chunks")
    out = sys.argv[1] if len(sys.argv) > 1 else src
    os.makedirs(out, exist_ok=True)
    jobs = []
    for f in sorted(os.listdir(src)):
        m = re.match(r"CBE_(-?\d+)_(-?\d+)\.bin$", f)
        if m:
            jobs.append(((int(m[1]), int(m[2])), os.path.join(src, f)))
    n = HN - 1
    kx, kz = min(k[0] for k, _ in jobs), min(k[1] for k, _ in jobs)
    X0, Z0 = kx * TILE, kz * TILE
    shape = ((max(k[1] for k, _ in jobs) - kz + 1) * n + 1, (max(k[0] for k, _ in jobs) - kx + 1) * n + 1)
    G = np.full(shape, np.inf, np.float32)              # the whole city's ground, a point shared by the tiles meeting there
    sunk, near = np.zeros(shape, bool), np.zeros(shape, bool)
    mp = multiprocessing.get_context("fork")
    with mp.Pool(4) as pool:
        for (cx, cz), H, S, N in pool.imap_unordered(sunk_points, jobs, chunksize=32):
            zi, xi = (cz - kz) * n, (cx - kx) * n
            s = G[zi:zi + HN, xi:xi + HN]
            np.minimum(s, H, out=s)
            sunk[zi:zi + HN, xi:xi + HN] |= S
            near[zi:zi + HN, xi:xi + HN] |= N
    print("  %d tiles read, %d ground points sunk under roads (%ds)" % (len(jobs), sunk.sum(), time.time() - t0), flush=True)
    again = sunk.sum() < 0.05 * near.sum()              # (raised already: only brought under what's been moved, levelroads.py)
    at = np.flatnonzero(near if again else sunk)
    iz, ix = np.divmod(at, shape[1])
    low = G.ravel()[at]                                 # (never lower than it was)
    if again:
        low = low - 0.3
    else:
        G.ravel()[at] = np.maximum(low, road_surface(load("city.yaml"))(np.column_stack([X0 + ix * HSTEP, Z0 + iz * HSTEP])))
    with mp.Pool(4) as pool:                            # (forked now: the workers see the raised ground)
        got = [r for r in pool.imap_unordered(too_high, jobs, chunksize=32) if r]
    total = sum(r[3] for r in got)
    k, w, y = (np.concatenate([r[c] for r in got]) for c in range(3))
    pts, k = np.unique(k, return_inverse=True)
    k = k.reshape(-1, 3)
    h = G.ravel()[pts].astype(np.float64)
    lo = h.copy()                                       # (only the points that were raised come down again)
    pos = np.searchsorted(at, pts)
    mine = (pos < len(at)) & (at[np.minimum(pos, len(at) - 1)] == pts)
    lo[mine] = low[pos[mine]]
    s2 = (w ** 2).sum(1)
    was = int(((w * lo[k]).sum(1) - y > 0.01).sum())
    for it in range(80):
        over = (w * h[k]).sum(1) - y
        q = np.flatnonzero(over > 0.003)
        if not len(q):
            break
        d = np.zeros_like(h)
        for c in range(3):
            np.maximum.at(d, k[q, c], over[q] * (w[q, c] / s2[q] if it < 60 else 1.0))   # (the last few: all three, outright)
        h2 = np.maximum(h - d, lo)
        if np.abs(h2 - h).max() < 1e-4:
            break
        h = h2
    G.ravel()[pts] = h
    over = (w * h[k]).sum(1) - y
    by = G.ravel()[at] - low
    print("  fitted in %d rounds: raised %.2f m (median), %.2f most; %d of %d places over what's built there by over 1 cm (%d before) (%ds)" % (
        it + 1, np.median(by), by.max(), (over > 0.01).sum(), total, was, time.time() - t0), flush=True)
    wrote = 0
    for (cx, cz), f in jobs:
        zi, xi = (cz - kz) * n, (cx - kx) * n
        buf = bytearray(open(f, "rb").read())
        new = G[zi:zi + HN, xi:xi + HN].astype("<f4").tobytes()
        if out == src and bytes(buf[16:16 + len(new)]) == new:
            continue
        buf[16:16 + len(new)] = new
        fn = os.path.join(out, os.path.basename(f))
        with open(fn + ".tmp", "wb") as o:
            o.write(bytes(buf))
        os.replace(fn + ".tmp", fn)
        wrote += 1
    print("FITGROUND %d tiles written (%ds)" % (wrote, time.time() - t0), flush=True)


if __name__ == "__main__":
    main()
