#!/usr/bin/env python3
"""Writes content/road_tunnel_ramp/auto_length.lua, the lengths the Ramp
length slider's "Auto" option builds, from the measured shortest lengths.

Why a table and not the grade formula alone: the game refuses a ramp whose
street is too steep, and for most streets and curvatures the shortest
length it takes follows 1.5 x depth / length = 0.40 (the street templates'
maxSlope), but not for all: curvature 1 on the wide streets, and the
shallow end of curvatures 2-4 on streets 3, 4, 6 and 7, need more, for a
reason not known [measured 2026-12-10, E-20261210-rtr-gradient: tf3ctl
build --dry-run --engine-check on a flat map, build 40456; the rows are
tools/data/rtr_gradient_20261210.jsonl, a copy of
tf3_research/mod_keeper/rtr_gradient_20261210/results_full.jsonl]. The user
wanted the shortest length a depth can be laid with, found for them
(2026-12-10: 「結局「ほしい深さに対して最短で引ける長さ」が欲しいだけ」).

The rows: street (rtr_street 1-8), C (rtr_curvature 1-5), D (13-25 m, whole
metres), Lmin (the shortest length 40-100 m in 2 m steps the game took, or
null when even 100 m was refused). Every measured length is used as it is.
The refused ones (null) are extrapolated, and marked so (EXTRAPOLATED):

- A, the grade line: peakSlope[C] x max(D, 12.55) / 0.40, up to a whole
  2 m (grade.lua's formula at the 0.40 limit).
- When the series' last measured length is on that line (no more than 2 m
  past its A), A: the series was held by the 0.40 limit and goes on so.
- Otherwise (street 4, curvature 1), the larger of A and B, B going on
  from the last measured length by the mean step of the last four, up to
  a whole 2 m.

Each series is then made non-decreasing with depth, so a deeper ramp is
never offered a shorter Auto length than a shallower one.

Then the edge check: a length whose built edges reach a grade of EDGE_LIMIT
(0.3999) or more is lengthened, 2 m at a time, to the shortest that stays
under it (and the series is made non-decreasing again). The grade is that of
the edges the mod builds (tools/edge_slopes.lua runs ramp.script.lua's
updateFn under luajit): their nodes are the segment splits and the portal,
so a length on the 0.40 line can build an edge at exactly 0.400000 or one a
little under it. Why: the rows were measured at one heading only; at exactly
0.400000 the game refused 19 of 72 headings (5 degree steps) with "grade too
steep", while 0.39975 and under was taken at every heading measured
[measured 2026-12-11, tf3_research/mod_keeper/rta140s_e2e_20261211]. The
threshold sits between the two: under 0.3999 no length in the table is
refused, so the fix moves only the 7 lengths at 0.400000.

Usage (from anywhere):
  python3 tools/auto_length.py           # write the Lua file
  python3 tools/auto_length.py --check   # exit 1 when it is out of date
"""
import argparse
import json
import math
import os
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join("tools", "data", "rtr_gradient_20261210.jsonl")
OUT = os.path.join("content", "road_tunnel_ramp", "auto_length.lua")

STREETS = range(1, 9)
CURVATURES = range(1, 6)
DEPTHS = range(13, 26)
# grade.lua M.peakSlope: the steepest grade of each curvature in D / L
PEAK = {1: 1.25, 2: 1.375, 3: 1.5, 4: 1.6875, 5: 1.875}
LIMIT = 0.40  # the street templates' maxSlope [measured, the same]
MIN_DEPTH = 12.55  # ramp_geometry: tunnelHeight + 2
ON_LINE = 2  # m past A that still counts as on the line
TAIL = 4  # steps the extension's mean is taken over
# An edge grade at or over this is lengthened (the docstring: refused at
# 0.400000, taken at 0.39975 at every heading).
EDGE_LIMIT = 0.3999
SLOPES = os.path.join("tools", "edge_slopes.lua")
MAX_LENGTH = 400  # ramp_geometry's clamp on the length


def up2(x):
    """x up to a whole 2 m (a hair under is not rounded up)."""
    return int(2 * math.ceil(x / 2 - 1e-9))


def grade_line(c, d):
    return up2(PEAK[c] * max(d, MIN_DEPTH) / LIMIT)


def read_rows(root=ROOT):
    rows = {}
    with open(os.path.join(root, DATA), encoding="utf-8") as f:
        for line in f:
            if not line.strip():
                continue
            r = json.loads(line)
            key = (int(r["street"]), int(r["C"]), int(round(float(r["D"]))))
            if key in rows:
                raise ValueError("two rows for street %d C %d D %d" % key)
            rows[key] = r["Lmin"]
    for s in STREETS:
        for c in CURVATURES:
            for d in DEPTHS:
                if (s, c, d) not in rows:
                    raise ValueError("no row for street %d C %d D %d" % (s, c, d))
    return rows


def series(rows, s, c):
    """(lengths by depth 13..25, the depths extrapolated)."""
    measured = [(d, rows[(s, c, d)]) for d in DEPTHS if rows[(s, c, d)] is not None]
    if len(measured) < TAIL + 1:
        raise ValueError("street %d C %d: too few measured depths to go on from" % (s, c))
    last_d, last_l = measured[-1]
    on_line = last_l <= grade_line(c, last_d) + ON_LINE
    tail = [l for _, l in measured[-(TAIL + 1):]]
    step = (tail[-1] - tail[0]) / TAIL
    out, extra, top = [], [], 0
    for d in DEPTHS:
        v = rows[(s, c, d)]
        if v is None:
            if d < last_d:
                raise ValueError("street %d C %d: refused at D %d below a measured depth" % (s, c, d))
            a = grade_line(c, d)
            v = a if on_line else max(a, up2(last_l + step * (d - last_d)))
            extra.append(d)
        top = max(top, int(v))
        out.append(top)
    return out, extra


def edge_slopes(cells, root=ROOT):
    """{(street, C, D, L): the steepest built edge's grade} for the cells,
    from tools/edge_slopes.lua (the mod's updateFn; needs luajit)."""
    cells = sorted(set(cells))
    if not cells:
        return {}
    exe = shutil.which("luajit")
    if not exe:
        raise RuntimeError("luajit not found: the edge check runs the mod's updateFn")
    text = "".join("%d %d %d %d\n" % cell for cell in cells)
    out = subprocess.run([exe, os.path.join(root, SLOPES), root], input=text,
                         capture_output=True, text=True, check=True).stdout
    got = {}
    for line in out.splitlines():
        s, c, d, l, g = line.split()
        got[(int(s), int(c), int(d), int(l))] = float(g)
    missing = [cell for cell in cells if cell not in got]
    if missing:
        raise RuntimeError("no grade for %r" % (missing[0],))
    return got


def monotone(col):
    out, top = [], 0
    for v in col:
        top = max(top, v)
        out.append(top)
    return out


def edge_check(table, slopes=None, root=ROOT):
    """The table with each length whose edges reach EDGE_LIMIT lengthened,
    2 m at a time, to the shortest under it; and {(street, C, D): (old
    length, its grade, new length, its grade)} for the ones moved.
    slopes(cells) -> {cell: grade}; edge_slopes by default."""
    if slopes is None:
        slopes = lambda cells: edge_slopes(cells, root)
    table = {k: list(v) for k, v in table.items()}
    moved = {}
    first = {}
    while True:
        cells = [(s, c, d, table[(s, c)][i]) for (s, c) in table
                 for i, d in enumerate(DEPTHS)]
        g = slopes(cells)
        steep = [cell for cell in cells if g[cell] >= EDGE_LIMIT]
        for cell in cells:
            first.setdefault(cell[:3], (cell[3], g[cell]))
        if not steep:
            break
        for s, c, d, l in steep:
            if l + 2 > MAX_LENGTH:
                raise ValueError("street %d C %d D %d: no length up to %d m under %.4f" % (s, c, d, MAX_LENGTH, EDGE_LIMIT))
            table[(s, c)][d - DEPTHS[0]] = l + 2
        for key in table:
            table[key] = monotone(table[key])
    for (s, c), col in table.items():
        for i, d in enumerate(DEPTHS):
            old_l, old_g = first[(s, c, d)]
            if col[i] != old_l:
                moved[(s, c, d)] = (old_l, old_g, col[i], g[(s, c, d, col[i])])
    return table, moved


def build(rows, slopes=None, root=ROOT, moved=None):
    """moved, when given a dict, gets edge_check's lengthened cells."""
    table, extra = {}, {}
    for s in STREETS:
        for c in CURVATURES:
            table[(s, c)], extra[(s, c)] = series(rows, s, c)
    table, bumped = edge_check(table, slopes, root)
    if moved is not None:
        moved.update(bumped)
    return table, extra


def render(table, extra):
    lines = [
        "-- Generated by tools/auto_length.py from " + DATA.replace(os.sep, "/") + ";",
        "-- do not edit (change the tool or the data and run it). Why a table, and",
        "-- how the refused depths are extrapolated: the tool's docstring.",
        "--",
        "-- The Ramp length slider's Auto option (its last number, AUTO) builds",
        "-- LENGTH[street][curvature][depth - DEPTH_MIN + 1]: the shortest length",
        "-- the game took on a flat map [measured 2026-12-10, build 40456], or an",
        "-- extrapolated one (EXTRAPOLATED[street][curvature][depth]) where even",
        "-- 100m was refused. A length whose built edges reach a grade of",
        "-- %.4f is lengthened to the shortest under it (the tool's docstring)." % EDGE_LIMIT,
        "local M = {}",
        "",
        "-- 0: no length the slider offers (40..100), so a value of 0 is Auto.",
        "M.AUTO = 0",
        "M.DEPTH_MIN, M.DEPTH_MAX = %d, %d" % (DEPTHS[0], DEPTHS[-1]),
        "M.STREETS, M.CURVATURES = %d, %d" % (STREETS[-1], CURVATURES[-1]),
        "",
        "M.LENGTH = {",
    ]
    for s in STREETS:
        lines.append("\t[%d] = {" % s)
        for c in CURVATURES:
            lines.append("\t\t{ %s },  -- curvature %d" % (", ".join(str(v) for v in table[(s, c)]), c))
        lines.append("\t},")
    lines.append("}")
    lines.append("")
    lines.append("M.EXTRAPOLATED = {")
    for s in STREETS:
        cells = []
        for c in CURVATURES:
            ds = extra[(s, c)]
            if ds:
                cells.append("[%d] = { %s }" % (c, ", ".join("[%d] = true" % d for d in ds)))
        lines.append("\t[%d] = { %s }," % (s, ", ".join(cells)))
    lines.append("}")
    lines += [
        "",
        "local function whole(v, lo, hi)",
        "\tlocal n = tonumber(v)",
        "\tif not n or n ~= n then return nil end",
        "\treturn math.max(lo, math.min(hi, math.floor(n + 0.5)))",
        "end",
        "",
        "-- The row of a depth: a depth between two (a half metre placed before",
        "-- 1.4, or one under 13m) takes the deeper one, so Auto never builds",
        "-- shorter than measured for it.",
        "local function depthRow(depth)",
        "\tlocal n = tonumber(depth)",
        "\tif not n or n ~= n then return nil end",
        "\tlocal d = math.ceil(n - 1e-9)",
        "\treturn math.max(M.DEPTH_MIN, math.min(M.DEPTH_MAX, d))",
        "end",
        "",
        "-- The Auto length (m) for a street (rtr_street number), curvature and",
        "-- depth (m); nil when one of them is not a number.",
        "function M.lengthFor(street, curvature, depth)",
        "\tlocal s, c, d = whole(street, 1, M.STREETS), whole(curvature, 1, M.CURVATURES), depthRow(depth)",
        "\tif not (s and c and d) then return nil end",
        "\treturn M.LENGTH[s][c][d - M.DEPTH_MIN + 1]",
        "end",
        "",
        "-- Whether that length is extrapolated (the game refused 100m there).",
        "function M.extrapolated(street, curvature, depth)",
        "\tlocal s, c, d = whole(street, 1, M.STREETS), whole(curvature, 1, M.CURVATURES), depthRow(depth)",
        "\tif not (s and c and d) then return false end",
        "\treturn M.EXTRAPOLATED[s][c] ~= nil and M.EXTRAPOLATED[s][c][d] == true",
        "end",
        "",
        "return M",
        "",
    ]
    return "\n".join(lines)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--check", action="store_true", help="write nothing; exit 1 when the file is out of date")
    ap.add_argument("--root", default=ROOT, help=argparse.SUPPRESS)
    args = ap.parse_args(argv)
    moved = {}
    text = render(*build(read_rows(args.root), moved=moved))
    # the cells the edge check lengthened, so a regeneration shows them
    for (s, c, d), (l0, g0, l1, g1) in sorted(moved.items()):
        print("edge: %d/%d/%dm %dm (%.6f) -> %dm (%.6f)" % (s, c, d, l0, g0, l1, g1))
    path = os.path.join(args.root, OUT)
    old = None
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            old = f.read()
    if args.check:
        if old != text:
            print("out of date: " + OUT)
            return 1
        return 0
    if old != text:
        with open(path, "w", encoding="utf-8", newline="") as f:
            f.write(text)
        print("wrote: " + OUT)
    return 0


if __name__ == "__main__":
    sys.exit(main())
