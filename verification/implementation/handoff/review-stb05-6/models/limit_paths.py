# min x + y, x + 2y - s = 0, s in [1,1], x free, y >= 0. Exact arithmetic.
from fractions import Fraction as F
c = {'x': F(1), 'y': F(1)}
# The LP: x = 1 - 2y, objective 1 - y: unbounded below as y grows.
print("objective along x=1-2y:", [1 - y for y in (0, 1, 10)])

def ratio_step(gap, cands, feas=F(1, 10**7)):
    # cands: (name, entry, d, range) sorted by ratio d/entry; bound-flipping pass then entering
    cands = sorted(cands, key=lambda t: t[2] / t[1])
    flips, k = [], 0
    while k < len(cands) - 1:
        name, e, d, rng = cands[k]
        if gap - e * rng <= feas: break
        gap -= e * rng; flips.append(name); k += 1
    return flips, cands[k][0]

# Path 1: no hook, cap 1. Phase-1 boxes: x [-1000,1000] at lower (d=1), y [0,1] at lower, s [0,0].
s = F(-1000)  # x + 2y
flips, q = ratio_step(F(0) - s, [('x', F(1), F(1), F(2000)), ('y', F(2), F(1), F(1))])
print("phase 1 pivot: flips", flips, "enters", q)
# after: y at 1, s at 0 nonbasic, x basic: x = 0 - 2*1
x_box = 0 - 2 * 1
ydual = c['x'] / 1; d_y = c['y'] - 2 * ydual
print("x in boxes", x_box, "row dual", ydual, "d_y", d_y)
# removal: y -> 0 (lower-only), s -> 1 (fixed), x recomputed
x, y = F(1) - 2 * 0, F(0)
print("spent cap answer: x=(%s,%s) objective %s violation %s" % (x, y, x + y, abs(x + 2 * y - 1)))

# Path 2: hook 0, cap 1: phase 1 makes no pivot; fallback boxes +-1e6; x at -1e6, y at 0.
big = F(10**6)
s = -big
flips, q = ratio_step(F(1) - s, [('x', F(1), F(1), 2 * big), ('y', F(2), F(1), big)])
print("boxed pivot: flips", flips, "enters", q)
y_box = (1 + big) / 2
print("y in boxes", y_box)
# removal: x free -> 0. Stale (no recompute) vs repaired (recompute y from row).
stale = (F(0), y_box)
fixed = (F(0), F(1, 2))
for name, (xx, yy) in (("stale", stale), ("repaired", fixed)):
    print(name, "point", (xx, yy), "objective", xx + yy, "violation", abs(xx + 2 * yy - 1))
