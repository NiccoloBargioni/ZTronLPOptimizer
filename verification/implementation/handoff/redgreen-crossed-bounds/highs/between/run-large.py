#!/usr/bin/env python3 -I
"""Large magnitudes: a row with one column against a bound that is not a fixed value.

Part A: data that is feasible in intent (`a z >= fl(a U)` with `z <= U`).
Part B: a crossing of k units in the last place (`z >= U + k ulp` with `z <= U`, and the mirror).
Usage: python3 -I run-large.py <folder for the models>
"""
import math, os, subprocess, sys
from fractions import Fraction as F
HIGHS = "/opt/homebrew/bin/highs"
OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)

def status(path, presolve):
    out = subprocess.run([HIGHS, "--presolve", presolve, path], capture_output=True, text=True, cwd=OUT).stdout
    s, where = "?", "engine"
    for line in out.splitlines():
        if line.startswith("Model status"): s = line.split(":", 1)[1].strip()
        if "detected on presolve" in line: where = "presolve"
    return s + ("/" + where if presolve == "on" else "")

def write(name, rows, bounds):
    path = os.path.join(OUT, name + ".lp")
    with open(path, "w") as f:
        f.write("Minimize\n obj: z\nSubject To\n" + rows + " r2: z + w >= 0\nBounds\n" + bounds + " w >= 0\nEnd\n")
    return path

lines = []
print("Part A. feasible in intent: a z >= fl(a U), 0 <= z <= U")
for U in (1e8, 1e9, 1e10, 1e12):
    for a in (0.7, 0.1, 0.3, 3.0, 7.0, 1e-3):
        rhs = a * U
        q = rhs / a
        exact = F(rhs) / F(a) - F(U)
        p = write(f"intent_U{U:g}_a{a:g}", f" r1: {a!r} z >= {rhs!r}\n", f" 0 <= z <= {U!r}\n")
        line = (f"  U={U:g} a={a:g}: exact gap {float(exact):+.3e}, in doubles {q - U:+.3e} ({(q - U) / math.ulp(U):+.0f} ulp);"
                f" HiGHS on {status(p, 'on')}, off {status(p, 'off')}")
        print(line); lines.append(line)
print("Part B. k units in the last place: z >= U + k ulp with z <= U (above); z <= U - k ulp with z >= U (below)")
for U in (1e6, 1e8, 1e9, 1e12):
    for k in (1, 2, 4, 5, 8):
        up = U + k * math.ulp(U)
        down = U - k * math.ulp(U) if U - k * math.ulp(U) < U else U
        pa = write(f"ulps_above_U{U:g}_k{k}", f" r1: z >= {up!r}\n", f" 0 <= z <= {U!r}\n")
        pb = write(f"ulps_below_U{U:g}_k{k}", f" r1: z <= {down!r}\n", f" {U!r} <= z <= {2 * U!r}\n")
        line = (f"  U={U:g} k={k}: gap {up - U:.3e}; above: on {status(pa, 'on')}, off {status(pa, 'off')};"
                f" below (gap {U - down:.3e}): on {status(pb, 'on')}, off {status(pb, 'off')}")
        print(line); lines.append(line)
with open(os.path.join(OUT, "large.txt"), "w") as f:
    f.write("\n".join(lines) + "\n")
