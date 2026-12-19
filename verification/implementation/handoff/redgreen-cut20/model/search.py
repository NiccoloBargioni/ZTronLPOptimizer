from fractions import Fraction as F
import itertools, sys
sys.path.insert(0, ".")
from mir import *

def effs(ints, slacks, rhs, xbar, t, deltas):
    out = []
    for d in deltas:
        r = mir_row(ints, slacks, rhs, d)
        out.append(None if r is None else round(efficacy(r, xbar, t), 6))
    return out

print("== halving: one eligible term x1 (range 5), a binary x2 at its upper bound 1, optional slack")
found = 0
for a1n, a2n, bn in itertools.product(range(1, 9), range(-8, 9), range(1, 40)):
    a1, a2, b = F(a1n), F(a2n, 2), F(bn, 4)
    if a2 == 0: continue
    x1 = (b - a2) / a1          # the point is on the row with x2 = 1
    if not (0 < x1 < 5) or x1.denominator == 1: continue
    ints = [(a1, F(5)), (a2, F(1))]
    xbar = [x1, F(1)]
    e = effs(ints, [], b, xbar, [], [a1, a1 / 2, a1 / 4, a1 / 8])
    pos = [x is not None and x > 0 for x in e]
    if pos == [False, True, False, False] and e[0] is not None:
        print(f"  {a1}*x1 + {a2}*x2 <= {b}, x1* = {x1}: efficacies {e}")
        found += 1
        if found >= 12: break

print("== complementation: three terms, flipping one raises the efficacy")
found = 0
for a in itertools.product([F(1), F(2), F(3), F(5, 2), F(7, 2)], repeat=2):
    for bn in range(1, 60):
        b = F(bn, 4)
        for x1n, x2n in itertools.product(range(1, 12), repeat=2):
            xbar = [F(x1n, 4), F(x2n, 4)]
            ups = [F(3), F(3)]
            if any(x >= u for x, u in zip(xbar, ups)): continue
            ints = [(a[0], ups[0]), (a[1], ups[1])]
            if sum(c * x for (c, _), x in zip(ints, xbar)) > b: continue   # the point satisfies the row
            base = best(ints, [], b, xbar, [])
            i2, r2, x2, cur, kept = complementation(ints, [], b, xbar, [])
            if kept and base is not None and cur[2] > base[2] + 0.05 and len(kept) == 1:
                print(f"  {a[0]}*x1 + {a[1]}*x2 <= {b} at {xbar}: {round(base[2],4)} (delta {base[1]}) -> {round(cur[2],4)} (delta {cur[1]}), kept {kept}, row {cur[0]}")
                found += 1
                break
        if found >= 10: break
    if found >= 10: break
