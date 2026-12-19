#!/usr/bin/env python3
"""Exact arithmetic for the repair of the critical finding of PRE-13's closing review.

The rule's test (PresolveRules+DuplicateRows.swift, ratio(from:to:)) compares the normalized
values of two rows, p = fl(a_j / a_1) and q = fl(b_j / b_1), in doubles:

    as built:   |p - q| <= fl(eps * min(|p|, |q|))
    repaired:   |p - q| + lost <= fl(eps * min(|p|, |q|)),
                lost = 0 when p and q are both normal doubles, else 2 * h   (h = 2^-1074)

A quotient below the normal range is a whole number of h and carries an absolute error of
up to h/2, which is not small beside eps times itself. This script runs both tests in
IEEE doubles (Python floats, round to nearest even, gradual underflow) and judges every
answer in exact rationals:

    C1:  |P - Q| <= eps * min(|P|, |Q|)      with P = a_j/a_1, Q = b_j/b_1 exactly
    R :  |b_j - lam*a_j| / (eps*|b_j|)       with lam = fl(b_1/a_1), the ratio returned;
         R <= 1 is the hypothesis of DuplicateRows.lean, dot_tolerance.

Two-entry rows are enough: the test is entry by entry and the first entry normalizes to 1.
"""
import random
import sys
from fractions import Fraction as F

EPS = 1e-10
H = 5e-324
MIN_NORMAL = 2.2250738585072014e-308
assert H > 0 and H / 2 == 0.0 and MIN_NORMAL / 2 < MIN_NORMAL
FE = F(EPS)

def is_normal(x):
    return abs(x) >= MIN_NORMAL and abs(x) != float("inf")

def finite_nonzero(x):
    return x == x and abs(x) != float("inf") and x != 0

def answer(a, b, repaired):
    """ratio(from: a, to: b) for two-entry rows, or None. Mirrors the Swift code."""
    try:
        ratio = b[0] / a[0]
        inverse = a[0] / b[0]
        p = a[1] / a[0]
        q = b[1] / b[0]
    except (ZeroDivisionError, OverflowError):
        return None
    if not (finite_nonzero(ratio) and finite_nonzero(inverse)):
        return None
    if not (finite_nonzero(p) and finite_nonzero(q)):
        return None
    allowed = EPS * min(abs(p), abs(q))
    lost = 0.0
    if repaired and not (is_normal(p) and is_normal(q)):
        lost = 2 * H
    if abs(p - q) + lost <= allowed:
        return ratio
    return None

def exact(a, b, lam):
    P = F(a[1]) / F(a[0])
    Q = F(b[1]) / F(b[0])
    c1 = abs(P - Q) <= FE * min(abs(P), abs(Q))
    breach = abs(P - Q) / (FE * min(abs(P), abs(Q)))
    r_b = abs(F(b[1]) - F(lam) * F(a[1])) / (FE * abs(F(b[1])))
    return c1, breach, r_b

rng = random.Random(20261213)

def mant():
    return 1.0 + rng.random()

def row_with_quotient(lo_exp, hi_exp, first=(100.0, 300.0)):
    """A row (a1, a2) with a2/a1 of magnitude 10^lo_exp .. 10^hi_exp; a1 of 10^first."""
    e = rng.uniform(lo_exp, hi_exp)
    e1 = rng.uniform(*first)
    a1 = mant() * 10.0 ** e1 * rng.choice([1, -1])
    a2 = mant() * 10.0 ** (e1 + e) * rng.choice([1, -1])
    return (a1, a2)

FACTORS = [1.0, 2.0, 0.5, 3.0, -7.0]

def multiple(a, lam, delta):
    return (lam * a[0], lam * a[1] * (1.0 + delta))

def sweep(name, lo_exp, hi_exp, tries, deltas, first=(100.0, 300.0)):
    out = {"tries": 0, "old": 0, "new": 0, "old_wrong": 0, "new_wrong": 0,
           "old_breach": F(0), "new_breach": F(0), "new_r": F(0), "new_not_old": 0,
           "old_r": F(0)}
    first_wrong = None
    for _ in range(tries):
        a = row_with_quotient(lo_exp, hi_exp, first)
        lam = rng.choice(FACTORS)
        delta = deltas()
        b = multiple(a, lam, delta)
        if not all(finite_nonzero(v) for v in a + b):
            continue
        out["tries"] += 1
        o = answer(a, b, False)
        n = answer(a, b, True)
        if n is not None and o is None:
            out["new_not_old"] += 1
        if o is not None:
            out["old"] += 1
            c1, breach, r = exact(a, b, o)
            out["old_r"] = max(out["old_r"], r)
            if not c1:
                out["old_wrong"] += 1
                if breach > out["old_breach"]:
                    out["old_breach"] = breach
                if first_wrong is None:
                    first_wrong = (a, b, o, float(breach))
        if n is not None:
            out["new"] += 1
            c1, breach, r = exact(a, b, n)
            out["new_r"] = max(out["new_r"], r)
            if not c1:
                out["new_wrong"] += 1
                out["new_breach"] = max(out["new_breach"], breach)
    print(f"{name}: {out['tries']} pairs")
    print(f"   as built: {out['old']} accepted, {out['old_wrong']} of them out of ratio by the exact test C1"
          f" (worst |P-Q| / (eps*min) = {float(out['old_breach']):.4g}); worst R = {float(out['old_r']):.9g}")
    print(f"   repaired: {out['new']} accepted, {out['new_wrong']} of them out of ratio by C1"
          f" (worst {float(out['new_breach']):.4g}); worst R = {float(out['new_r']):.9g};"
          f" accepted by the repaired test and not by the old one: {out['new_not_old']}")
    if first_wrong:
        a, b, o, br = first_wrong
        print(f"   first wrong pair as built: a = ({a[0]!r}, {a[1]!r}), b = ({b[0]!r}, {b[1]!r}), ratio {o!r}, breach {br:.4g}")
    return out

def near():
    # relative difference of the second entry: 0 (an exact multiple), or 1e-12 .. 1
    if rng.random() < 0.25:
        return 0.0
    return 10.0 ** rng.uniform(-12.0, 0.0) * rng.choice([1, -1])

print("== 1. The reviewer's three examples")
for a, b in [((1e308, 1e-15), (1e308, 1.2e-15)),
             ((1e290, 1e-30), (1e290, 1e-30 * (1 + 2e-10))),
             ((1e10, 1e-310), (1e10, 1.0002e-310))]:
    o, n = answer(a, b, False), answer(a, b, True)
    c1, breach, r = exact(a, b, o if o is not None else 1.0)
    print(f"   a = {a}, b = {b}: as built {o!r}, repaired {n!r}; exact: in ratio {c1}, |P-Q|/(eps*min) = {float(breach):.4g}, R = {float(r):.4g}")

print()
print("== 2. Rows whose second normalized value is subnormal (1e-323 .. 2e-308)")
s2 = sweep("subnormal quotients", -323.0, -307.7, 400000, near)
print()
print("== 3. Around the smallest normal double (1e-309 .. 1e-306): one quotient subnormal, one normal")
s3 = sweep("around the boundary", -309.0, -306.0, 400000, near)
print()
print("== 4. Normal quotients (1e-90 .. 1e90), second entries 0.5e-10 .. 1.5e-10 apart in ratio")
def near_edge():
    if rng.random() < 0.2:
        return 0.0
    return rng.uniform(0.5, 1.5) * 1e-10 * rng.choice([1, -1])
s4 = sweep("normal quotients at the edge of the tolerance", -90.0, 90.0, 400000, near_edge, first=(-100.0, 100.0))

print()
print("== 5. The cost: exact multiples (factor 2, 0.5, 3, -7) by the size of the normalized value")
print("   decade of |p|        pairs   found as built   found repaired")
for e in range(-323, -306):
    cnt = old = new = 0
    for _ in range(4000):
        a = row_with_quotient(float(e), float(e + 1))
        lam = rng.choice(FACTORS[1:])
        b = multiple(a, lam, 0.0)
        if not all(finite_nonzero(v) for v in a + b):
            continue
        p = a[1] / a[0]
        if not finite_nonzero(p):
            continue
        cnt += 1
        old += answer(a, b, False) is not None
        new += answer(a, b, True) is not None
    print(f"   1e{e:+d} .. 1e{e + 1:+d}   {cnt:6d}   {old:6d}           {new:6d}")

print()
print("== 6. The bound of the cost: with p = q (an exact multiple whose quotients round alike)")
# the repaired test accepts p = q exactly when 2h <= fl(eps*|p|)
k = 1
lo = None
while lo is None:
    p = k * H
    if 2 * H <= EPS * p:
        lo = p
    k = int(k * 1.0001) + 1
# refine downward by ulps
p = lo
while 2 * H <= EPS * (p - H):
    p -= H
print(f"   smallest |p| the repaired test accepts with q = p: {p!r} = {int(F(p) / F(H))} h")
print(f"   3h/(2 eps) = {float(F(3, 2) * F(H) / FE)!r};   5h/(2 eps) = {float(F(5, 2) * F(H) / FE)!r}")

bad = s2["new_wrong"] + s3["new_wrong"]
print()
print("== Verdict")
print(f"   as built, wrong pairs accepted: {s2['old_wrong']} (subnormal), {s3['old_wrong']} (boundary), {s4['old_wrong']} (normal, by C1 without the rounding)")
print(f"   repaired, wrong pairs accepted where a quotient is below the normal range: {bad}")
print(f"   repaired and as built agree on every normal pair: {s4['new'] == s4['old'] and s4['new_not_old'] == 0}")
sys.exit(1 if bad else 0)
