# Reviewer: numbers for a test that kills `total.add(d.lost * bound)` (the low part's product rounded).
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from port import LP, dual_bound, exact_formula, fma, INF
from fractions import Fraction as F
a, y, b = 0.1, 0.7, 3.0
p = a * y                      # the double the cost is set to
e = float(F(p) - F(a) * F(y))  # d = c - a*y = p - a*y exactly (a double: the product's error)
print("a*y ->", p.hex(), " e =", e.hex(), " e*b ->", (e * b).hex(), " rounding of e*b =", fma(e, b, -(e * b)).hex())
if e < 0:
    # d < 0 leans on xu: put b there
    lp = LP([p, 1.0], [0.0, -(e * b)], [b, 1.0], cols=[[(0, a)], []], rl=[0.0], ru=[10.0])
else:
    lp = LP([p, 1.0], [b, -(e * b)], [b + 1, 0.0], cols=[[(0, a)], []], rl=[0.0], ru=[10.0])
print("xl", [v.hex() for v in lp.xl], "xu", [v.hex() for v in lp.xu])
print("as built:", dual_bound(lp, [y]).hex() if dual_bound(lp, [y]) is not None else None,
      " mutant:", dual_bound(lp, [y], ("lost_rounded",)), " exact formula:", float(exact_formula(lp, [y])).hex(),
      exact_formula(lp, [y]) == F(fma(e, b, -(e * b))))

print("--- search")
for b in [0.1, 0.3, 1/3, 0.7, 1.1]:
    e = float(F(a * y) - F(a) * F(y))
    r = fma(e, b, -(e * b))
    if r == 0: continue
    if e < 0:
        lp = LP([a * y, 1.0], [0.0, -(e * b)], [b, 1.0], cols=[[(0, a)], []], rl=[0.0], ru=[10.0])
    else:
        lp = LP([a * y, 1.0], [b, -(e * b)], [b + 1, 0.0], cols=[[(0, a)], []], rl=[0.0], ru=[10.0])
    got = dual_bound(lp, [y]); mut = dual_bound(lp, [y], ("lost_rounded",)); ex = exact_formula(lp, [y])
    print("b", b.hex(), "e*b", (e*b).hex(), "as built", got.hex(), "mutant", mut, "exact", ex == F(got), float(ex).hex())
    break
