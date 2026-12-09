# Redo of the ratio test of runDual (SimplexEngine+Dual.swift 381-436) on one-row LPs with the
# all-logical basis under the boxes of installPhaseOneBounds. Doubles and exact fractions.
from fractions import Fraction as F
pivot_tol, feas, dual_tol, fragile = 1e-7, 1e-7, 1e-7, 1e-3

def one_row(name, a, c, kinds, ru):
    # kinds: per column 'boxed','lower','free'; row: rl=-inf, ru finite -> logical upper-only box [-1,0]
    box = {'boxed': (0.0, 0.0), 'lower': (0.0, 1.0), 'free': (-1000.0, 1000.0)}
    d = list(c)                     # slack basis: d = c
    xs = []
    for j, k in enumerate(kinds):
        lo, up = box[k]
        xs.append(lo if (lo == up or d[j] >= 0) else up)
    s = sum(a[j] * xs[j] for j in range(len(a)))      # logical value (row activity)
    lo_s, up_s = -1.0, 0.0
    below = s < lo_s
    viol = max(lo_s - s, s - up_s)
    print(name, "x_N =", xs, "s =", s, "violation =", viol, "> feas:", viol > feas)
    sgn = -1.0 if below else 1.0
    rho = -1.0                                           # B = [-1]
    entries, rowmax = [], 0.0
    for j, k in enumerate(kinds):
        e = sgn * rho * a[j]
        rowmax = max(rowmax, abs(e))
        lo, up = box[k]
        st = 'fixed' if lo == up else ('atLower' if xs[j] == lo else 'atUpper')
        if (st == 'atLower' and e > 0) or (st == 'atUpper' and e < 0):
            entries.append((j, e))
    ptol = max(pivot_tol * rowmax, 1e-12)
    floor = max(fragile * ptol, 1e-12)
    usable = [c for c in entries if abs(c[1]) > ptol]
    kept = [c for c in entries if abs(c[1]) > floor]
    print("  candidates", entries, "rowMax", rowmax, "pivotTol", ptol, "floor", floor,
          "usable", usable, "after floor", kept, "->", "infeasible" if not usable and not kept else "pivot")

# The step's test: min -y, 1e4 x + 5e-7 y <= 1, 0<=x<=1, y>=0
one_row("anInfeasibleSubproblemIsNotAVerdict:", [1e4, 5e-7], [0.0, -1.0], ['boxed', 'lower'], 1.0)
# Exact: optimum of the true LP and the exact pivot the run refuses
y_opt = F(1) / F(5, 10**7); print("  true optimum -y at x=0:", -y_opt)
yrow = F(-1) / F(5, 10**7)
print("  exact pivot y<->s: row dual", yrow, "d_x =", 0 - F(10**4) * yrow, "d_s =", yrow,
      "-> x boxed atLower ok (d>=0), s upper-only atUpper ok (d<=0): exact verdict dualFeasible")

# Proposed test: an infeasible end on a basis that is dual feasible for the true bounds.
# min 0, 1e8 b + 2e-3 f <= 1, 0<=b<=1, f free
one_row("proposed anInfeasibleEndOnADualFeasibleBasis:", [1e8, 2e-3], [0.0, 0.0], ['boxed', 'free'], 1.0)
print("  after removal: b boxed d=0 -> atLower 0, f free -> 0, s basic = 0: flips leave 0 -> .dualFeasible")
