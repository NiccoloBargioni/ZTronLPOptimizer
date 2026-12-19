#!/usr/bin/env python3
"""Exact arithmetic for the merge of duplicate rows (group PRE-14), before any code.

Rows i (kept) and k (removed), entries a_j and b_j on one pattern, ratio lam as the
detection returns it: lam = fl(b_1 / a_1). The merge replaces "rl_k <= b.x <= ru_k" by
"rl_k/lam <= a.x <= ru_k/lam" (ends swapped for lam < 0). What is checked here, with
fractions beside the doubles:

  1. the residual of an entry, r_j = lam*a_j - b_j: how large it is when b is the rounded
     product of a by a factor (the planted rows), in units of the rounding u = 2^-53 of
     |b_j|; and whether the fused product fl(lam*a_j - b_j) is 0 exactly when r_j is 0;
  2. the deviation |b.x - lam*a.x| over a box against E = sum |r_j| * max(|xl_j|, |xu_j|),
     E computed in doubles from the fused residuals;
  3. the reviewer's pair (1, 1), (1, 1 + 9e-11) on two boxes;
  4. infeasibility: when the rule says "empty beyond tau + E/|lam|", no point of the box
     satisfies both rows (sampled), and what happens when E is not counted;
  5. the duals: with y_k = y/lam and y_i = 0 the reduced cost of column j moves by
     y_k * r_j, and the dual objective term is kept;
  6. the ends of the merged range in doubles: fl(rl_k/lam) against the exact quotient;
  7. the limit of "a rounded multiple is merged whatever the bounds": a point far out.
"""
import math
import random
import struct
from fractions import Fraction as F

U = F(1, 2**53)
TAU = 1e-7
random.seed(20261213)


def fma(a, b, c):
    """fl(a*b + c) with one rounding (Python 3.13 has math.fma; this is exact)."""
    return float(F(a) * F(b) + F(c))


def rnd(lo=-3, hi=3):
    m = random.uniform(1, 10)
    e = random.randint(lo, hi)
    return random.choice((-1, 1)) * m * 10.0**e


print("== 1. residuals of rounded multiples, in units of u*|b_j|")
for lam in (2.0, 0.5, 3.0, -7.0, 1 / 3, math.pi, -1e-3, 1e5 + 0.1):
    worst = F(0)
    worst_fused = F(0)
    zero_mismatch = 0
    exact_rows = 0
    rows = 0
    for _ in range(20000):
        n = random.randint(2, 6)
        a = [rnd() for _ in range(n)]
        b = [lam * x for x in a]                      # fl(lam * a_j)
        ratio = b[0] / a[0]                           # the detection's lam
        all_zero = True
        for x, y in zip(a, b):
            r = F(ratio) * F(x) - F(y)
            rf = fma(ratio, x, -y)
            if (r == 0) != (rf == 0):
                zero_mismatch += 1
            if r != 0:
                all_zero = False
            worst = max(worst, abs(r) / (U * abs(F(y))))
            worst_fused = max(worst_fused, abs(F(rf)) / (U * abs(F(y))))
        rows += 1
        exact_rows += all_zero
    print(f"lam = {lam!r:22}: worst exact |r_j| = {float(worst):.4f} u|b_j|, worst fused {float(worst_fused):.4f} u|b_j|; "
          f"{exact_rows} of {rows} rows exact in every entry; fused 0 where r != 0 (or the reverse): {zero_mismatch}")

print()
print("== 1b. the same with a factor applied twice (b = fl(mu * fl(lam * a))): not a rounded multiple of a by one factor")
worst = F(0)
for _ in range(20000):
    n = random.randint(2, 6)
    a = [rnd() for _ in range(n)]
    b = [(-7.0) * (3.0 * x) for x in a]
    ratio = b[0] / a[0]
    for x, y in zip(a, b):
        worst = max(worst, abs(F(ratio) * F(x) - F(y)) / (U * abs(F(y))))
print(f"lam = 3 then -7: worst exact |r_j| = {float(worst):.4f} u|b_j|")

print()
print("== 2. the deviation over a box against E (doubles), pairs within 1e-10 that are not rounded multiples")
bad = 0
worst_ratio = F(0)
cases = 0
for _ in range(20000):
    n = random.randint(2, 6)
    a = [rnd() for _ in range(n)]
    lam0 = random.choice((1.0, 2.0, 3.0, -7.0, 0.37))
    b = [lam0 * x * (1 + random.uniform(-1, 1) * 9e-11) for x in a]
    b[0] = lam0 * a[0]
    ratio = b[0] / a[0]
    lo = [random.uniform(-50, 50) for _ in range(n)]
    hi = [l + random.uniform(0, 100) for l in lo]
    big = [max(abs(l), abs(h)) for l, h in zip(lo, hi)]
    e = 0.0
    for x, y, m in zip(a, b, big):
        e += abs(fma(ratio, x, -y)) * m
    # the largest deviation over the box, exactly: each term at the end of the box it likes
    dev = F(0)
    for x, y, l, h in zip(a, b, lo, hi):
        r = F(ratio) * F(x) - F(y)
        dev += max(abs(r * F(l)), abs(r * F(h)))
    exact_e = sum(abs(F(ratio) * F(x) - F(y)) * F(m) for x, y, m in zip(a, b, big))
    cases += 1
    if dev > F(e) * (1 + 16 * U):
        bad += 1
    if exact_e > 0:
        worst_ratio = max(worst_ratio, exact_e / F(e))
print(f"{cases} pairs: the largest deviation over the box above E(doubles)*(1+16u): {bad}; "
      f"largest exact sum over E(doubles): 1 + {float(worst_ratio - 1):.3e}")

print()
print("== 3. the reviewer's pair: x1 + x2 and x1 + (1 + 9e-11) x2, lam = 1")
a = [1.0, 1.0]
b = [1.0, 1.0 + 9e-11]
for top in (2000.0, 1000.0):
    e = sum(abs(fma(1.0, x, -y)) * top for x, y in zip(a, b))
    print(f"box [0, {top:g}]^2: E = {e:.6e}; merged when E <= tau: {e <= TAU}; "
          f"deviation at (0, {top:g}) = {float(abs(F(b[1]) - 1) * F(top)):.6e}")

print()
print("== 4. infeasibility: rows disjoint by more than tau + E/|lam| in the kept row's units")
wrong_with_e = 0
wrong_without_e = 0
declared = 0
declared_without = 0
trials = 0
for _ in range(4000):
    n = 2
    a = [rnd(0, 1) for _ in range(n)]
    lam0 = random.choice((2.0, 0.5, 3.0, -7.0))
    spread = random.choice((0.0, 9e-11))
    b = [lam0 * x * (1 + random.uniform(-1, 1) * spread) for x in a]
    b[0] = lam0 * a[0]
    ratio = b[0] / a[0]
    lo = [random.uniform(-2000, 0) for _ in range(n)]
    hi = [random.uniform(0, 2000) for _ in range(n)]
    big = [max(abs(l), abs(h)) for l, h in zip(lo, hi)]
    e = sum(abs(fma(ratio, x, -y)) * m for x, y, m in zip(a, b, big))
    # kept row: a.x <= ui ; removed row, written for the kept row: a.x >= lower_k
    ui = random.uniform(-100, 100)
    gap = random.choice((2e-7, 5e-7, 1e-6, 1e-3)) * random.uniform(0.5, 1.5)
    lower_k = ui + gap                       # in the kept row's units
    # the removed row's own bound that gives this end
    if ratio > 0:
        bound_k = lower_k * ratio            # b.x >= bound_k
        def removed_ok(x):
            return sum(F(y) * xj for y, xj in zip(b, x)) >= F(bound_k)
    else:
        bound_k = lower_k * ratio            # b.x <= bound_k
        def removed_ok(x):
            return sum(F(y) * xj for y, xj in zip(b, x)) <= F(bound_k)
    says = gap > TAU + e / abs(ratio)
    says_without = gap > TAU
    trials += 1
    declared += says
    declared_without += says_without
    # look for a point of the box that satisfies both rows exactly: on the kept row's
    # boundary a.x = ui (the best place for the removed row), walking the box's edges
    found = False
    for fixed in range(n):
        other = 1 - fixed
        for v in (lo[fixed], hi[fixed]):
            # a_fixed * v + a_other * t = ui
            t = (F(ui) - F(a[fixed]) * F(v)) / F(a[other])
            if F(lo[other]) <= t <= F(hi[other]):
                x = [None, None]
                x[fixed] = F(v)
                x[other] = t
                if removed_ok(x):
                    found = True
    if found and says:
        wrong_with_e += 1
    if found and says_without:
        wrong_without_e += 1
print(f"{trials} pairs: declared infeasible with E counted: {declared}, of these with a point that satisfies both rows: {wrong_with_e}; "
      f"declared with tau alone: {declared_without}, of these with such a point: {wrong_without_e}")

print()
print("== 5. duals: y_k = y / lam, y_i = 0")
worst = F(0)
worst_obj = F(0)
for _ in range(20000):
    n = random.randint(2, 6)
    a = [rnd() for _ in range(n)]
    lam0 = random.choice((2.0, 0.5, 3.0, -7.0))
    b = [lam0 * x for x in a]
    ratio = b[0] / a[0]
    y = rnd()
    yk = y / ratio
    bound_k = rnd()
    end = bound_k / ratio
    for x, bj in zip(a, b):
        r = F(ratio) * F(x) - F(bj)
        # reduced problem: y * a_j ; original: yk * b_j ; difference against yk * r_j
        diff = F(y) * F(x) - F(yk) * F(bj)
        # exact identity when yk = y/lam exactly: diff = yk * r ; in doubles yk is rounded
        worst = max(worst, abs(diff - F(yk) * r) / (U * abs(F(y) * F(x))))
    worst_obj = max(worst_obj, abs(F(y) * F(end) - F(yk) * F(bound_k)) / (U * abs(F(y) * F(end))))
print(f"|(y a_j - y_k b_j) - y_k r_j| at most {float(worst):.4f} u |y a_j| (the rounding of y/lam); "
      f"|y*end - y_k*bound_k| at most {float(worst_obj):.4f} u |y*end|")

print()
print("== 6. the end fl(bound_k / lam) against the exact quotient")
looser = tighter = same = 0
worst = F(0)
for _ in range(40000):
    lam0 = random.choice((2.0, 0.5, 3.0, -7.0, 1 / 3))
    bound_k = rnd()
    end = bound_k / lam0
    exact = F(bound_k) / F(lam0)
    if F(end) == exact:
        same += 1
    elif F(end) < exact:
        looser += 1      # as a lower end
    else:
        tighter += 1
    worst = max(worst, abs(F(end) - exact) / (U * abs(exact)))
print(f"40000 ends: {same} exact, {looser} below the exact quotient, {tighter} above; at most {float(worst):.4f} u of the end")
eq = 0
for _ in range(40000):
    lam0 = random.choice((3.0, -7.0))
    v = rnd()
    # an equality of the source row, planted as an equality lam*v of the duplicate
    eq += ((lam0 * v) / lam0 != v)
print(f"an equality v of the kept row and fl(lam*v) of the removed one: fl(fl(lam*v)/lam) != v in {eq} of 40000")

print()
print("== 7. a rounded multiple far out: a = (0.1, 1), b = fl(3a), a.x = 0 at x = (1e10, -fl(0.1)*1e10)")
a = [0.1, 1.0]
b = [3 * 0.1, 3.0]
ratio = b[0] / a[0]
x = [F(10**10), -F(0.1) * 10**10]
keep = sum(F(v) * xj for v, xj in zip(a, x))
rem = sum(F(v) * xj for v, xj in zip(b, x))
res = [abs(F(ratio) * F(p) - F(q)) / (U * abs(F(q))) for p, q in zip(a, b)]
print(f"lam = {ratio!r}; residuals {[float(v) for v in res]} u|b_j|; kept row at x: {float(keep)}; removed row at x: {float(rem):.6e} "
      f"(tau = {TAU:g}); 4u * sum|b_j x_j| = {float(4 * U * sum(abs(F(v) * xj) for v, xj in zip(b, x))):.6e}; "
      f"one ulp of the term b_1*x_1: {math.ulp(b[0] * 1e10):.6e}")
