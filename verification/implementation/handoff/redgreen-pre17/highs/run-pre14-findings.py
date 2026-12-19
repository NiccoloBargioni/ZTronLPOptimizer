#!/usr/bin/env python3 -I
"""The models of the two findings that hold step PRE-14.6 back (duplicate rows, rule P7),
through HiGHS with and without its presolve. Usage: python3 -I run-pre14-findings.py <folder>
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
                values = [l.split()[1] for l in lines[i + 1:i + 1 + int(line.split()[2])]]
                break
    return f"{s} (from {where})" + (" x = " + " ".join(values) if values else "")

MODELS = {
 "move_gap_0.09": ("-1e6 <= x + y <= 0 and x + y >= 0.09, x, y in [-1, 1]: no common point",
  "Minimize\n obj: x + y\nSubject To\n r0: x + y >= -1000000\n r0u: x + y <= 0\n r1: x + y >= 0.09\nBounds\n -1 <= x <= 1\n -1 <= y <= 1\nEnd\n"),
 "move_ratio_1000": ("x + y <= 0 and 1000x + 1000y >= 9e-5, x, y in [-1, 1]: common points within 1e-7 of each row",
  "Minimize\n obj: x + y\nSubject To\n r0: x + y <= 0\n r1: 1000 x + 1000 y >= 9e-05\nBounds\n -1 <= x <= 1\n -1 <= y <= 1\nEnd\n"),
 "chain": ("1e6x + 1e6y in [-1, 1], x + (1 - 5e-11)y <= 5e-7, 2e6x + 2e6y >= 1.000002, x in [-1, 1], y in [0, 1]: y = 1, x = 5.0003e-7 - 1 holds all three",
  f"Minimize\n obj: 0 x + 0 y\nSubject To\n r0: 1000000 x + 1000000 y >= -1\n r0u: 1000000 x + 1000000 y <= 1\n r1: x + {1 - 5e-11!r} y <= 5e-07\n r2: 2000000 x + 2000000 y >= 1.000002\nBounds\n -1 <= x <= 1\n 0 <= y <= 1\nEnd\n"),
}
lines = []
for name, (what, text) in MODELS.items():
    path = os.path.join(OUT, name + ".lp")
    open(path, "w").write(text)
    line = f"{name}: with presolve {run(path, 'on')} | without {run(path, 'off')}    [{what}]"
    print(line); lines.append(line)
open(os.path.join(OUT, "pre14-findings.txt"), "w").write("\n".join(lines) + "\n")
