# A correctly rounded inverse, an integer nonbasic column whose true tableau entry is the integer -1:
# the term gomoryRow emits for it, and what Cut.clean (CUT-03.4, unchanged) does with such a term.
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from fractions import Fraction as F
from lib import *
third = 1.0 / 3.0
# Healthy model of the Lean file plus x5 = (0, 3), integer, in [0, inf), at lower. True row 0 of B^-1 = (1, -1/3):
# true entry of x5 = -1 exactly (an integer: no term in the exact cut).
h = dict(m=2, n=6, xl=[0, -1e9, 0, 0, 0, 0], xu=[10, 1e9, 10, 1e9, 10, INF], rl=[2.5, 0], ru=[2.5, 0], integer=[1, 0, 1, 0, 0, 1],
         status=[BASIC, BASIC, AT_LOWER, AT_LOWER, AT_LOWER, AT_LOWER, FIXED, FIXED], x=[2.5, 0, 0, 0, 0, 0],
         A=[[1, 1, 0.25, 0, 1, 0], [0, 3, 0, -1, 0, 3]], rho=[[1, -third], [0, third]], j=0)
r = run([h])[0]
print("entries:", [(e["column"], e["coefficient"], e["isInteger"], e["error"]) for e in r["shift"]["entries"]])
print("terms:", r["cut"]["terms"])
g = dict((c, v) for c, v, _ in r["cut"]["terms"])
largest = max(g.values())
print("gamma on x5 = %.3e ; largest gamma = %g ; ratio = %.3e (Cut.dropRatio = 1e-12, Cut.maxDynamism = 1e6)" % (g[5], largest, g[5] / largest))
print("exact coefficient of x5 for this rho: -1 + %.3e ; its exact gamma = %.3e" % (float(1 - 3 * F(third)), float((1 - 3 * F(third)) / F(1, 2))))

# ---- the same cut, in the structural columns, through the real Cut.clean (new/Cut.swift) ----
import subprocess
def clean(xl, xu, x, terms, lower):
    n = len(xl)
    parts = [str(n)] + [str(d2b(v)) for v in xl + xu + x] + [str(len(terms))]
    for c, g in terms:
        parts += [str(c), str(d2b(g))]
    parts.append(str(d2b(lower)))
    out = subprocess.run([os.path.join(HERE, "swift", "clean")], input=" ".join(parts) + "\n", capture_output=True, text=True, check=True)
    return out.stdout.strip()
# all columns of the cut are at lower 0 (x2, x3, x4, x5), so the cut in x is sum gamma_j x_j >= 1 (before CUT-06.4's relaxation)
terms = [(c, v) for c, v, _ in r["cut"]["terms"]]
print("x5 in [0, inf):", clean(h["xl"], h["xu"], h["x"], terms, 1.0))
xu2 = list(h["xu"]); xu2[5] = 1e6
print("x5 in [0, 1e6]:", clean(h["xl"], xu2, h["x"], terms, 1.0))
print("without the x5 term:", clean(h["xl"], h["xu"], h["x"], terms[:-1], 1.0))

# A continuous column whose true entry is 0 by cancellation: x5 = (1, 3), continuous, [0, inf), at lower.
h2 = dict(h, integer=[1, 0, 1, 0, 0, 0], A=[[1, 1, 0.25, 0, 1, 1], [0, 3, 0, -1, 0, 3]])
r2 = run([h2])[0]
print("continuous, true entry 0: entries", [(e["column"], e["coefficient"], e["error"]) for e in r2["shift"]["entries"]])
print("terms", r2["cut"]["terms"])
terms2 = [(c, v) for c, v, _ in r2["cut"]["terms"]]
print("x5 in [0, inf):", clean(h2["xl"], h2["xu"], h2["x"], terms2, 1.0))
print("x5 in [0, 1e6]:", clean(h2["xl"], xu2, h2["x"], terms2, 1.0))
