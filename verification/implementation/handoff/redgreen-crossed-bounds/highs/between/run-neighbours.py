#!/usr/bin/env python3 -I
"""A row with one column against a bound, where the column also stands in another row.

The models of four older tests that the reading "the column takes the row's value" turns red
(`ReviewPRE16Step2FindingTests`, `PRE16NoteTests`, two of `PresolveTests`): each has a point
that misses one row by eps and nothing else; with the column at the row's value another row
moves a second column outside its bounds by a large multiple of eps.
Usage: python3 -I run-neighbours.py <folder for the models>
"""
import os, subprocess, sys
HIGHS = "/opt/homebrew/bin/highs"
OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)

def run(path, presolve):
    sol = path[:-3] + f".{presolve}.sol"
    if os.path.exists(sol): os.remove(sol)
    out = subprocess.run([HIGHS, "--presolve", presolve, "--solution_file", sol, path], capture_output=True, text=True, cwd=OUT).stdout
    s, where = "?", "its simplex"
    for line in out.splitlines():
        if line.startswith("Model status"): s = line.split(":", 1)[1].strip()
        if "detected on presolve" in line: where = "its presolve"
    values = []
    if os.path.exists(sol):
        lines = open(sol).read().splitlines()
        for i, line in enumerate(lines):
            if line.startswith("# Columns"):
                n = int(line.split()[2])
                values = [l.split()[1] for l in lines[i + 1:i + 1 + n]]
                break
    return s, where, values

def model(name, text):
    path = os.path.join(OUT, name + ".lp")
    open(path, "w").write(text)
    return path

r = 1e6
lines = []
for eps in (1e-9, 1e-8, 5e-8, 9e-8, 2e-7):
    cases = [
        (f"same_pass_eps{eps:g}", "min x0 + 2r x1; x0 + r x1 = r; x1 >= 1 + eps; x0 in [0, r], x1 in [0, 1]; r = 1e6",
         f"Minimize\n obj: x0 + {2 * r!r} x1\nSubject To\n r0: x0 + {r!r} x1 = {r!r}\n r1: x1 >= {1 + eps!r}\nBounds\n 0 <= x0 <= {r!r}\n 0 <= x1 <= 1\nEnd\n"),
        (f"later_pass_eps{eps:g}", "the same with x1 + x2 >= 6 + eps, x2 = 5",
         f"Minimize\n obj: x0 + {2 * r!r} x1\nSubject To\n r0: x0 + {r!r} x1 = {r!r}\n r1: x1 + x2 >= {6 + eps!r}\n r2: x2 = 5\nBounds\n 0 <= x0 <= {r!r}\n 0 <= x1 <= 1\n 0 <= x2 <= 10\nEnd\n"),
        (f"third_column_eps{eps:g}", "min x0 + 2r x1 + x3/2; x0 + r x1 + x3 = r + 1; x1 + x2 >= 6 + eps; x2 = 5; x3 in [0, 1]",
         f"Minimize\n obj: x0 + {2 * r!r} x1 + 0.5 x3\nSubject To\n r0: x0 + {r!r} x1 + x3 = {r + 1!r}\n r1: x1 + x2 >= {6 + eps!r}\n r2: x2 = 5\nBounds\n 0 <= x0 <= {r + 1!r}\n 0 <= x1 <= 1\n 0 <= x2 <= 10\n 0 <= x3 <= 1\nEnd\n"),
        (f"merge_eps{eps:g}", "min x0 + x1 + x3; x0 + x1 >= 1; 3x0 + 3x1 <= 20; x1 + 1e-4 x2 = 1; x1 - x3 >= 1 + eps; x0, x1 in [0, 1], x2 in [0, 1e4], x3 >= 0",
         f"Minimize\n obj: x0 + x1 + x3\nSubject To\n r0: x0 + x1 >= 1\n r1: 3 x0 + 3 x1 <= 20\n r2: x1 + 0.0001 x2 = 1\n r3: x1 - x3 >= {1 + eps!r}\nBounds\n 0 <= x0 <= 1\n 0 <= x1 <= 1\n 0 <= x2 <= 10000\n x3 >= 0\nEnd\n"),
    ]
    for name, what, text in cases:
        path = model(name, text)
        on, off = run(path, "on"), run(path, "off")
        line = f"{name}: with presolve {on[0]} (from {on[1]}) {' '.join(on[2])} | without {off[0]} {' '.join(off[2])}"
        print(line); lines.append(line + "    [" + what + "]")
open(os.path.join(OUT, "neighbours.txt"), "w").write("\n".join(lines) + "\n")
