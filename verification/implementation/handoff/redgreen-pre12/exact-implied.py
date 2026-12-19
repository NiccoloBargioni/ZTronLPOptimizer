# Exact arithmetic for group PRE-12 (implied free columns), run before the Lean proof and
# before any code (2026-12-13). Python fractions; doubles through float().
#
# Part 1 (rationals). Row  rl <= a*x + R <= ru,  R the sum of the other columns' terms,
# each other column in its box, L <= R <= U the exact residual range, L' <= L and U' >= U
# any outward values. Claims:
#   C1  every x that satisfies the row has  lo' <= x <= up', the bounds from L', U';
#   C2  the bounds from L', U' are never inside the bounds from L, U (outward is weaker);
#   C3  the test of PRE-12.1 ("each finite bound of x lies at or beyond the implied bound,
#       within tau") implies: for an equation row, the value (b - R)/a the postsolve gives
#       the column lies in [l - tau, u + tau] for every point of the box.
# Part 2 (doubles). With the residual rounded outward to a double and the difference and
# the quotient rounded to nearest (the row's reading: "the plain quotients"), how often
# the computed bound lies inside the exact implied bound, and whether a double is cut off.
import random, math, sys
from fractions import Fraction as F

random.seed(20261213)
def rnd_rat(scale=10):
    return F(random.randint(-scale * 8, scale * 8), random.choice([1, 2, 3, 4, 5, 8, 16]))

def residual_range(coefs, boxes):
    lo = sum(c * (b[0] if c > 0 else b[1]) for c, b in zip(coefs, boxes))
    hi = sum(c * (b[1] if c > 0 else b[0]) for c, b in zip(coefs, boxes))
    return lo, hi

def implied(a, rl, ru, L, U):
    # the two sides of the row as bounds on a*x:  rl - U <= a*x <= ru - L
    least, most = (rl - U) / a, (ru - L) / a
    return (least, most) if a > 0 else (most, least)

bad1 = bad2 = bad3 = n1 = n3 = passes = 0
for _ in range(60000):
    k = random.randint(0, 4)
    coefs = [rnd_rat() or F(1) for _ in range(k)]
    boxes = []
    for _ in range(k):
        p, q = rnd_rat(), rnd_rat()
        boxes.append((min(p, q), max(p, q)))
    a = rnd_rat() or F(-3, 2)
    L, U = residual_range(coefs, boxes)
    equation = random.random() < 0.6
    if equation:
        rl = ru = rnd_rat(30)
    else:
        p, q = rnd_rat(30), rnd_rat(30)
        rl, ru = min(p, q), max(p, q)
    Lp, Up = L - abs(rnd_rat(1)) * random.choice([0, 1]), U + abs(rnd_rat(1)) * random.choice([0, 1])
    lo, up = implied(a, rl, ru, L, U)
    lop, upp = implied(a, rl, ru, Lp, Up)
    # C2
    if not (lop <= lo and up <= upp): bad2 += 1
    # C1: random points of the box, x chosen to satisfy the row
    for _ in range(4):
        pt = [b[0] + (b[1] - b[0]) * F(random.randint(0, 8), 8) for b in boxes]
        R = sum(c * v for c, v in zip(coefs, pt))
        ax = rl - R + (ru - rl) * F(random.randint(0, 8), 8)   # a*x in [rl - R, ru - R]
        x = ax / a
        n1 += 1
        if not (lop <= x <= upp and lo <= x <= up): bad1 += 1
    # C3: an equation row and bounds of x placed around the implied range
    if equation:
        tau = F(random.choice([0, 1, 1, 5]), 10**6)
        l = lop - rnd_rat(1) * F(1, 4) if random.random() < 0.8 else None
        u = upp + rnd_rat(1) * F(1, 4) if random.random() < 0.8 else None
        test = (l is None or l - tau <= lop) and (u is None or upp <= u + tau)
        if test:
            passes += 1
            for _ in range(4):
                pt = [b[0] + (b[1] - b[0]) * F(random.randint(0, 8), 8) for b in boxes]
                x = (rl - sum(c * v for c, v in zip(coefs, pt))) / a
                n3 += 1
                if (l is not None and x < l - tau) or (u is not None and x > u + tau): bad3 += 1
print(f"part 1: C1 {n1} points, {bad1} outside the implied bounds; C2 {bad2} of 60000 with the "
      f"outward bound inside the exact one; C3 {passes} tests passed, {n3} expanded values, {bad3} outside [l - tau, u + tau]")

# Part 2
def down(v):   # the largest double <= the rational v
    d = float(v)
    return d if F(d) <= v else math.nextafter(d, -math.inf)
def up_(v):
    d = float(v)
    return d if F(d) >= v else math.nextafter(d, math.inf)

inside = cut = total = 0
worst = 0.0
for _ in range(200000):
    a = random.choice([1, -1]) * random.uniform(0.01, 100)
    ru = random.uniform(-1e3, 1e3) * random.choice([1, 1, 1e6, 1e12])
    Lexact = F(random.uniform(-1e3, 1e3) * random.choice([1, 1, 1e6, 1e12])) + F(random.randint(-9, 9), 10**9)
    Ld = down(Lexact)                                   # the outward residual, a double
    computed = (ru - Ld) / a                            # nearest, twice
    exact = (F(ru) - Lexact) / F(a)                     # the exact implied bound on that side
    total += 1
    # a > 0: an upper bound, inside when computed < exact; a < 0: a lower bound, inside when computed > exact
    if (a > 0 and F(computed) < exact) or (a < 0 and F(computed) > exact):
        inside += 1
        nxt = math.nextafter(computed, math.inf if a > 0 else -math.inf)
        if (a > 0 and F(nxt) <= exact) or (a < 0 and F(nxt) >= exact):
            cut += 1
            ulps = abs(float(exact) - computed) / abs(nxt - computed)
            worst = max(worst, ulps)
print(f"part 2: {total} cases; computed bound inside the exact one in {inside}; a double cut off in {cut}; "
      f"worst distance {worst:.2f} units in the last place")
sys.exit(1 if (bad1 or bad2 or bad3) else 0)
