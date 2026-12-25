"""
Every road and junction on the whole map, checked as the game itself builds them (godot/tests/road_test.gd): runs it in
parts side by side, then counts the faults, as places (a cell 8 m across), and prints the worst of each kind.

    .venv/bin/python tools/citygen/road_test.py NAME [--box x0,z0,x1,z1] [--procs 3] [--read] [-- game flags]
    .venv/bin/python tools/citygen/road_test.py --compare BEFORE AFTER

NAME: the results go to build/test_logs/road_NAME.csv (--read: only count them again). About 10 minutes for the whole map.
"""
import collections
import math
import os
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
LOGS = os.path.join(ROOT, "build", "test_logs")
KINDS = [("hole", 0.0, "land, or nothing, where the road should be"),
         ("slab", 0.03, "a footpath or kerb standing on the asphalt"),
         ("lip", 0.05, "a step in the asphalt where pieces meet"),
         ("double", 0.0, "two pieces of asphalt in the same plane"),
         ("slot", 0.0, "a narrow open gap between the asphalt and the paving"),
         ("edge", 0.12, "a hard step up from the land to the road"),
         ("ditch", 0.35, "a drop beside the road over 0.35 m"),
         ("kerb", 0.25, "a kerb too high to ride up (over 0.25 m)")]


def read(name):
    out = collections.defaultdict(list)
    head = ""
    for ln in open(os.path.join(LOGS, "road_%s.csv" % name)):
        if ln.startswith("#"):
            head += ln[1:].strip() + "; "
            continue
        c = ln.strip().split(",")
        if len(c) >= 5:
            out[c[0]].append((float(c[3]), float(c[1]), float(c[2]), c[4]))
    return head, out


def places(rows, least):
    p = {}
    for s, x, z, c in rows:
        if s >= least:
            k = (math.floor(x / 8.0), math.floor(z / 8.0))
            if k not in p or s > p[k][0]:
                p[k] = (s, x, z, c)
    return sorted(p.values(), reverse=True)


def main():
    a = sys.argv[1:]
    if a[0] == "--compare":
        (_, b), (_, c) = read(a[1]), read(a[2])
        for k, least, what in KINDS:
            print("%-7s %8d -> %-8d %s" % (k, len(places(b[k], least)), len(places(c[k], least)), what))
        return
    name = a[0]
    if "--read" not in a:
        extra = a[a.index("--") + 1:] if "--" in a else []
        n = int(a[a.index("--procs") + 1]) if "--procs" in a else 3
        if "--box" in a:
            extra.append("--box=" + a[a.index("--box") + 1])
        os.makedirs(LOGS, exist_ok=True)
        godot = shutil.which("godot") or "/Applications/Godot.app/Contents/MacOS/Godot"
        run = []
        for i in range(n):
            f = os.path.join(LOGS, "road_%s_%d.csv" % (name, i))
            if os.path.exists(f):
                os.remove(f)
            run.append((f, subprocess.Popen([godot, "--headless", "--audio-driver", "Dummy", "--path", os.path.join(ROOT, "godot"), "--script",
                "res://tests/road_test.gd", "--", "--out=" + f, "--part=%d/%d" % (i, n)] + extra, stdout=open(f[:-4] + ".log", "w"), stderr=subprocess.STDOUT)))
        with open(os.path.join(LOGS, "road_%s.csv" % name), "w") as o:
            for f, p in run:
                p.wait()
                if not os.path.exists(f):
                    sys.exit("a part of the test didn't finish: see " + f[:-4] + ".log")
                o.write(open(f).read())
                os.remove(f)
    head, rows = read(name)
    print(head)
    for k, least, what in KINDS:
        p = places(rows[k], least)
        print("%-7s %7d places  %s" % (k, len(p), what))
        if k != "double":
            print("          " + "  ".join("%.2f at %.0f,%.0f" % q[:3] for q in p[:6]))


main()
