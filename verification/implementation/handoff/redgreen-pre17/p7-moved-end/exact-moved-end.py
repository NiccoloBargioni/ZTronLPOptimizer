#!/usr/bin/env python3
"""Rule P7, the end a duplicate row gives after a move: exact arithmetic (fractions).

Two rows (1, 1) and (lam, lam). The removed row's end, in the kept row's units, is the
quotient q = fl(b / lam); it lies beyond the kept row's other end u by a gap g > 0, and the
rule moves it onto u. The end then carries a rounding number rho, and a later rule (a
singleton row, the activity test) reads the end as "u moved outward by rho".

  as it was:  rho = mergedEndRounding(b, lam, record: 0, moved: g)   (the move is added)
  repaired:   rho = mergedEndRounding(b, lam, record: 0, moved: 0)   (the end's own rounding)

Checked for each sampled pair, over the rationals:
  1. implied:   the end read with the repaired rho is implied by the exact removed row;
  2. needed:    how often rho = 0 would not be (the move is smaller than the rounding);
  3. near:      the farthest point the end allows misses the removed row by at most
                g + 2 rho in the kept row's units, and by how much in removal tolerances
                of the removed row, as it was and repaired.
"""
import math, random, sys
from fractions import Fraction as F

FEAS = 1e-7
LEAST = 5e-324
FLOOR = 2.0 ** -969          # exactRemainderFloor of the rule: below it the remainder may round

def up(x): return math.nextafter(x, math.inf)

def merged_end_rounding(bound, ratio, record, moved):
    q = bound / ratio
    remainder = float(abs(F(q) * F(ratio) - F(bound)))       # the fused product gives it exactly
    if abs(bound) < FLOOR and bound != 0: remainder += LEAST
    total = 0.0
    for part in (remainder / abs(ratio), record / abs(ratio), moved):
        if part != 0: total = up(total + up(part))
    return total

random.seed(20261214)
ratios = [1.0, 2.0, 3.0, -1.0, -3.0, 0.1, -0.1, 7.0, 1e3, -1e3, 1e-3, 0.3, 1.0 / 3.0, 123.456, -0.7]
ends = [0.0, 1.0, -1.0, 0.1, 0.3, 1e3, -1e3, 123.456, 1e-3, 5.0, 1e6]
N = 200000
moved = not_implied = needed = 0
worst_new = worst_old = F(0)
beyond_new = beyond_old = 0
worst_new_case = worst_old_case = None
near_violations = 0
for _ in range(N):
    lam = random.choice(ratios)
    u = random.choice(ends)
    lower_from_removed = random.random() < 0.5
    g_target = 10 ** random.uniform(-17, -6.7)
    q_target = u + g_target if lower_from_removed else u - g_target
    b = q_target * lam
    q = b / lam
    if not math.isfinite(q): continue
    g = (q - u) if lower_from_removed else (u - q)           # in doubles, as the rule has it
    if not g > 0: continue
    tau_kept = FEAS * min(1.0, 1.0)
    tau_removed = FEAS * min(1.0, abs(lam))
    if not (g <= tau_kept and abs(lam) * g <= tau_removed): continue    # the move's own test
    moved += 1
    exact_end = F(b) / F(lam)                                 # the removed row's exact end, kept units
    rho_new = merged_end_rounding(b, lam, 0.0, 0.0)
    rho_old = merged_end_rounding(b, lam, 0.0, g)
    sign = 1 if lower_from_removed else -1
    # 1. implied: the end read outward by rho_new is not inside the exact end.
    read_new = F(u) - sign * F(rho_new)
    if sign * (exact_end - read_new) < 0: not_implied += 1
    # 2. needed: with rho = 0 the end u itself is inside the exact end.
    if sign * (exact_end - F(u)) < 0: needed += 1
    # 3. near: the farthest allowed point, in removal tolerances of the removed row.
    miss_new = sign * (exact_end - read_new)
    miss_old = sign * (exact_end - (F(u) - sign * F(rho_old)))
    if miss_new > F(g) + 2 * F(rho_new) + F(up(g) - g): near_violations += 1
    rel_new = abs(F(lam)) * miss_new / F(tau_removed)
    rel_old = abs(F(lam)) * miss_old / F(tau_removed)
    if rel_new > worst_new: worst_new, worst_new_case = rel_new, (lam, u, g)
    if rel_old > worst_old: worst_old, worst_old_case = rel_old, (lam, u, g)
    if rel_new > 1: beyond_new += 1
    if rel_old > 1: beyond_old += 1

print(f"pairs sampled {N}, with a crossing that the rule moves: {moved}")
print(f"1. the end read with its own rounding number is not implied by the removed row: {not_implied}")
print(f"2. the end read with no rounding number at all would not be implied: {needed}")
print(f"3. a point the end allows farther than g + 2 rho from the removed row: {near_violations}")
print(f"   farthest allowed point, in removal tolerances of the removed row:")
print(f"     as it was (the move added to the rounding number): {float(worst_old):.6f}  at (lam, u, g) = {worst_old_case}")
print(f"     repaired (the end's own rounding):                 {float(worst_new):.6f}  at (lam, u, g) = {worst_new_case}")
print(f"   pairs whose farthest allowed point is beyond the removed row's tolerance: as it was {beyond_old}, repaired {beyond_new}")
# The model of the rehearsal: x + y = 1, x + y = 1 + delta.
for delta in (5e-8, 9e-8):
    b = 1 + delta
    g = b - 1.0
    old = merged_end_rounding(b, 1.0, 0.0, g)
    new = merged_end_rounding(b, 1.0, 0.0, 0.0)
    print(f"x + y = 1, x + y = 1 + {delta}: g = {g!r}; as it was the column may go down to {1.0 - old!r}, "
          f"missing the second row by {float(F(b) - F(1.0 - old)):.17g}; repaired down to {1.0 - new!r}, missing it by {float(F(b) - F(1.0 - new)):.17g}")
sys.exit(1 if (not_implied or near_violations or beyond_new) else 0)
