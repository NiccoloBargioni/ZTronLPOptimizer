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

print("== halving, family A: x1 eligible, x2 and x3 at their upper bounds (1), the point on the row")
found = 0
vals = [F(n, 4) for n in range(-12, 13) if n != 0]
for a1 in [F(1), F(2), F(3), F(4), F(6)]:
    for a2, a3 in itertools.product(vals, repeat=2):
        for bn in range(1, 48):
            b = F(bn, 4)
            x1 = (b - a2 - a3) / a1
            if not (0 < x1 < 5) or x1.denominator == 1: continue
            ints = [(a1, F(5)), (a2, F(1)), (a3, F(1))]
            xbar = [x1, F(1), F(1)]
            e = effs(ints, [], b, xbar, [], [a1, a1 / 2, a1 / 4, a1 / 8])
            pos = [x is not None and x > 0 for x in e]
            if pos == [False, True, False, False] and e[0] is not None:
                print(f"  {a1}*x1 + {a2}*x2 + {a3}*x3 <= {b}, x1* = {x1}: {e}")
                found += 1
                break
        if found >= 8: break
    if found >= 8: break

print("== halving, family B: x1 eligible, x2 at its upper bound 1, the point strictly inside the row")
found = 0
for a1 in [F(1), F(2), F(3), F(4)]:
    for a2 in vals:
        for bn in range(1, 48):
            b = F(bn, 4)
            for x1n in range(1, 40):
                x1 = F(x1n, 8)
                if a1 * x1 + a2 > b or x1 >= 5: continue
                ints = [(a1, F(5)), (a2, F(1))]
                xbar = [x1, F(1)]
                e = effs(ints, [], b, xbar, [], [a1, a1 / 2, a1 / 4, a1 / 8])
                pos = [x is not None and x > 0 for x in e]
                if pos == [False, True, False, False] and e[0] is not None:
                    print(f"  {a1}*x1 + {a2}*x2 <= {b}, x1* = {x1}: {e}")
                    found += 1
                    break
            if found >= 8: break
        if found >= 8: break
    if found >= 8: break

print("== halving, family C: two eligible terms, the point on or inside the row")
found = 0
for a1, a2 in itertools.product([F(1), F(2), F(3), F(4), F(3, 2), F(5, 2)], repeat=2):
    if a1 == a2: continue
    for bn in range(1, 60):
        b = F(bn, 4)
        for x1n, x2n in itertools.product(range(1, 16), repeat=2):
            xbar = [F(x1n, 4), F(x2n, 4)]
            if a1 * xbar[0] + a2 * xbar[1] > b: continue
            ints = [(a1, F(4)), (a2, F(4))]
            ds = divisors(ints, xbar)
            first = effs(ints, [], b, xbar, [], ds)
            if any(x is not None and x > 0 for x in first) or all(x is None for x in first): continue
            w = best(ints, [], b, xbar, [])
            if w is not None:
                print(f"  {a1}*x1 + {a2}*x2 <= {b} at {xbar}: divisors {ds} give {first}; best delta {w[1]} eff {round(w[2],4)} row {w[0]}")
                found += 1
                break
        if found >= 8: break
    if found >= 8: break
