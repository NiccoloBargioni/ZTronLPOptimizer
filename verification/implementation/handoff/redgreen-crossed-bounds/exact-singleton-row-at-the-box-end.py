"""Exact arithmetic for a row with one column that asks for a value outside the column's box
(2026-12-14), before the proof and the code. Run: python3 -I exact-singleton-row-at-the-box-end.py

The rule: put the column at the end of its box nearest to the row and judge the row there, in its
own units: missed by at most t, the column is fixed at that end; by more, there is no point.
"""
from fractions import Fraction as F
import random
rng = random.Random(20261214)
tau = F(1, 10**7)

def miss(a, rl, ru, x):            # what the row rl <= a*x <= ru misses by at x (0 where it holds)
    return max(rl - a * x, a * x - ru, F(0))

print("Part 1. The nearest end of the box is the best point of the box for the row (20,000 random cases)")
worse = 0; cases = 0
for _ in range(20000):
    a = F(rng.choice([-1, 1]) * rng.randint(1, 10**6), rng.randint(1, 10**6))
    xl = F(rng.randint(-10**6, 10**6), rng.randint(1, 1000)); xu = xl + F(rng.randint(0, 10**6), rng.randint(1, 1000))
    lo = xu + F(rng.randint(1, 10**6), 10**rng.randint(0, 12)) if rng.random() < 0.5 else None
    if lo is not None:   # the row asks for x >= lo > xu (in the column's units)
        width = F(rng.randint(0, 10), 1)
        rl, ru = (a * lo, a * (lo + width)) if a > 0 else (a * (lo + width), a * lo)
        end = xu
    else:                # the row asks for x <= hi < xl
        hi = xl - F(rng.randint(1, 10**6), 10**rng.randint(0, 12)); width = F(rng.randint(0, 10), 1)
        rl, ru = (a * (hi - width), a * hi) if a > 0 else (a * hi, a * (hi - width))
        end = xl
    cases += 1
    at_end = miss(a, rl, ru, end)
    assert at_end > 0
    for k in range(11):
        x = xl + (xu - xl) * F(k, 10)
        if miss(a, rl, ru, x) < at_end: worse += 1
print(f"  {cases} cases, 11 points of the box each: a point of the box that misses the row by less than the end does: {worse}")
assert worse == 0

print("Part 2. The models run on HiGHS 1.16.1: the second row at the first row's value, in exact arithmetic on the doubles")
models = [("z = 1e8, z = 1e8 + 1", [(1, 1e8), (1, 1e8 + 1)], "infeasible"),
          ("z = 1, z = 1 + 5e-8", [(1, 1.0), (1, 1.0 + 5e-8)], "optimal"),
          ("z = 1, z = 1 + 1.5e-7", [(1, 1.0), (1, 1.00000015)], "infeasible"),
          ("1e6 z = 1e6, 1e6 z = 1e6 + 0.05", [(1e6, 1e6), (1e6, 1e6 + 0.05)], "infeasible"),
          ("0.001 z = 1, 0.001 z = 1 + 5e-8", [(0.001, 1.0), (0.001, 1.00000005)], "optimal"),
          ("0.001 z = 1, 0.001 z = 1 + 2e-7", [(0.001, 1.0), (0.001, 1.0000002)], "infeasible"),
          ("3 z = 3, 7 z = 7 + 7e-8", [(3, 3.0), (7, 7.00000007)], "optimal"),
          ("3 z = 3, 7 z = 7 + 7e-7", [(3, 3.0), (7, 7.0000007)], "infeasible"),
          ("0.1 z = 1e8, 0.7 z = 7e8", [(0.1, 1e8), (0.7, 7e8)], "optimal"),
          ("0.7 z = 7e8, 0.1 z = 1e8", [(0.7, 7e8), (0.1, 1e8)], "optimal"),
          ("z = 1e12, z = 1e12 + one unit", [(1, 1e12), (1, 1e12 + 0.0001220703125)], "infeasible"),
          ("0.1 z = 1e11, 0.7 z = 7e11", [(0.1, 1e11), (0.7, 7e11)], "optimal with presolve, infeasible without"),
          ("0.7 z = 7e11, 0.1 z = 1e11", [(0.7, 7e11), (0.1, 1e11)], "infeasible")]
agree = 0
for name, rows, highs in models:
    (a1, b1), (a2, b2) = rows
    z = b1 / a1                                    # the double the first row gives
    exact_miss = abs(F(b2) - F(a2) * F(z))         # the second row there, exactly
    double_miss = abs(b2 - a2 * z)                 # and as doubles compute it
    verdict = "one value" if exact_miss <= tau else "infeasible"
    same = (verdict == "one value") == highs.startswith("optimal")
    agree += same
    print(f"  {name:34} second row missed by {float(exact_miss):.3e} (in doubles {double_miss:.3e}): at 1e-7 {verdict:10} HiGHS: {highs}{'' if same else '   <-- differs'}")
print(f"  the plain tolerance agrees with HiGHS on {agree} of {len(models)}")

print("Part 3. The same in the column's units (the rule built first, crossed-edits.py): the two values against 1e-7")
for name, rows, highs in models:
    (a1, b1), (a2, b2) = rows
    gap = abs(F(b2 / a2) - F(b1 / a1))
    verdict = "one value" if gap <= tau else "infeasible"
    same = (verdict == "one value") == highs.startswith("optimal")
    print(f"  {name:34} values {float(gap):.3e} apart: {verdict:10} HiGHS: {highs}{'' if same else '   <-- differs'}")
