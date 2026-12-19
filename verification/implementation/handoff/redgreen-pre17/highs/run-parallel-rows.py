#!/usr/bin/env python3 -I
"""Two parallel rows whose ends cross, through HiGHS 1.16.1 with and without its presolve.

Family A: a·(p·x) <= a·U and b·(p·x) >= b·(U + g), p·x = p0·x + p1·y, x, y in [-10, 10];
          both orders of the two rows, minimize and maximize p·x.
Family C: x + y <= U and b·(x + (1 - d)·y) >= b·(U + g): a near multiple.
The table has the gap in exact arithmetic on the doubles of the model, in four units.
Usage: python3 -I run-parallel-rows.py <folder for the models>
"""
import os, subprocess, sys
from fractions import Fraction as F
HIGHS = "/opt/homebrew/bin/highs"
OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)

def run(path, presolve):
    sol = path[:-3] + f".{presolve}.sol"
    if os.path.exists(sol): os.remove(sol)
    out = subprocess.run([HIGHS, "--presolve", presolve, "--solution_file", sol, path], capture_output=True, text=True, cwd=OUT).stdout
    s, where = "?", "simplex"
    for line in out.splitlines():
        if line.startswith("Model status"): s = line.split(":", 1)[1].strip()
        if "detected on presolve" in line: where = "presolve"
    values = []
    if os.path.exists(sol):
        lines = open(sol).read().splitlines()
        for i, line in enumerate(lines):
            if line.startswith("# Columns"):
                values = [float(l.split()[1]) for l in lines[i + 1:i + 1 + int(line.split()[2])]]
                break
        os.remove(sol)
    return s, where, values

rows = []
header = ["family", "pattern", "a", "b", "U", "g", "order", "sense", "gap in p·x units (exact)", "gap/max|p| (normalized)",
          "gap·a·max|p|... kept row units", "removed row units", "with presolve", "verdict from", "p·x with presolve", "without presolve", "p·x without"]
scales = [(1e-3, 1e-3), (1e-3, 1.0), (1e-3, 1e3), (1.0, 1e-3), (1.0, 1.0), (1.0, 1e3), (1e3, 1e-3), (1e3, 1.0), (1e3, 1e3), (1e6, 1.0), (1.0, 1e6)]
gaps = [1e-9, 5e-8, 9e-8, 1.2e-7, 1.5e-7, 1.9e-7, 2.2e-7, 1e-6]
count = 0
for p in [(1.0, 1.0), (2.0, 1.0), (10.0, 1.0)]:
    for a, b in scales:
        for U in (0.0, 1e6):
            for g in gaps:
                up_rhs = a * U
                lo_rhs = b * (U + g)
                exact = F(lo_rhs) / F(b) - F(up_rhs) / F(a)          # in the units of p·x
                upper = f" up: {a * p[0]!r} x + {a * p[1]!r} y <= {up_rhs!r}\n"
                lower = f" lo: {b * p[0]!r} x + {b * p[1]!r} y >= {lo_rhs!r}\n"
                for order in ("upper first", "lower first"):
                    for sense in ("Minimize", "Maximize"):
                        count += 1
                        name = f"A{count:05d}"
                        path = os.path.join(OUT, name + ".lp")
                        body = (upper + lower) if order == "upper first" else (lower + upper)
                        open(path, "w").write(f"{sense}\n obj: {p[0]!r} x + {p[1]!r} y\nSubject To\n{body}Bounds\n -10 <= x <= 10\n -10 <= y <= 10\nEnd\n")
                        on, off = run(path, "on"), run(path, "off")
                        val = lambda r: (p[0] * r[2][0] + p[1] * r[2][1]) if len(r[2]) == 2 else ""
                        m = max(abs(p[0]), abs(p[1]))
                        rows.append(["A", f"{p[0]:g},{p[1]:g}", a, b, U, g, order, sense, float(exact), float(exact) / m,
                                     float(exact) * a, float(exact) * b, on[0], on[1], val(on), off[0], val(off)])
for d in (1e-12, 5e-11, 1e-9, 1e-7):
    for b in (1e-3, 1.0, 1e3):
        for g in (5e-8, 2e-7, 1e-6, 1e-5):
            for U in (0.0,):
                count += 1
                name = f"C{count:05d}"
                path = os.path.join(OUT, name + ".lp")
                lo_rhs = b * (U + g)
                open(path, "w").write(f"Minimize\n obj: x + y\nSubject To\n up: x + y <= {U!r}\n lo: {b!r} x + {b * (1 - d)!r} y >= {lo_rhs!r}\nBounds\n -10 <= x <= 10\n -10 <= y <= 10\nEnd\n")
                on, off = run(path, "on"), run(path, "off")
                val = lambda r: (r[2][0] + r[2][1]) if len(r[2]) == 2 else ""
                # feasible in exact terms when y can pay: -d·y >= g for some y in [-10, 10], that is g <= 10 d
                rows.append(["C", f"d={d:g}", 1.0, b, U, g, "upper first", "Minimize", g, g, g, g * b, on[0], on[1], val(on), off[0], val(off),
                             "exactly feasible" if g <= 10 * d else "no exact point"])
with open(os.path.join(OUT, "table.tsv"), "w") as f:
    f.write("\t".join(header) + "\n")
    for r in rows:
        f.write("\t".join(str(v) for v in r) + "\n")
print(len(rows), "models")
