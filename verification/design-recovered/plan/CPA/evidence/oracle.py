#!/usr/bin/env python3
"""Exact oracle for the CP-SAT data conversion (issues CP-01, CP-02, CP-04).

Everything is decided with fractions.Fraction on the exact value of each Double, so no
floating-point rounding takes part in a decision. `float(Fraction)` is correctly rounded.

  decimal_integer(v, k)   the integer N the Double v stands for at scale 10^k, or None
  integral_scale(values)  the smallest k in 0...6 at which every value has such an N, or None
  upper_integer(v, k)     the integer bound of  activity·10^k <= v·10^k
  lower_integer(v, k)     the integer bound of  activity·10^k >= v·10^k

Run with no argument for the self-checks and the table the Swift tests quote.
"""

import math
import random
import sys
from fractions import Fraction

LIMIT = 2 ** 53            # integers of smaller magnitude are Doubles
DECIMAL_LIMIT = 2.0 ** 33  # below it a Double is the nearest one of at most one 6-place decimal
NOISE_ULPS = 4             # computed data may be this many ulps off the decimal's Double ...
TOLERANCE = Fraction(1e-7) # ... as long as it stays within the feasibility tolerance of the decimal
BOUND_NOISE = Fraction(1e-9)


def ulp(x):
    return Fraction(math.ulp(x))


def decimal_integer(v, k):
    """N with v == N / 10^k in the sense of the design, or None.

    (E) v·10^k is the integer N exactly, |N| < 2^53; or
    (D) q = the Double nearest to N / 10^k, |v| < 2^33, and
        q == v, or |q - v| <= 4 ulp(v) and |q - v| + ulp(q)/2 <= 1e-7.
    """
    if math.isnan(v) or math.isinf(v):
        return None
    s = 10 ** k
    if not abs(v * float(s)) < LIMIT:      # the guard of the implementation: |fl(v·s)| < 2^53
        return None
    p = Fraction(v) * s
    if p.denominator == 1:
        return int(p)
    if not abs(v) < DECIMAL_LIMIT:
        return None
    hits = []
    base = math.floor(p)
    for n in range(base - 3, base + 5):
        q = float(Fraction(n, s))
        gap = abs(Fraction(q) - Fraction(v))
        if gap == 0 or (gap <= NOISE_ULPS * ulp(v) and gap + ulp(q) / 2 <= TOLERANCE):
            hits.append(n)
    assert len(hits) <= 1, (v, k, hits)
    return hits[0] if hits else None


def integral_scale(values):
    for k in range(7):
        ok = True
        for v in values:
            if not abs(v * float(10 ** k)) < LIMIT:
                return None
            if decimal_integer(v, k) is None:
                ok = False
                break
        if ok:
            return k
    return None


def upper_integer(v, k):
    """The integer n with: activity·10^k <= n  <=>  activity <= v, as the design reads v."""
    n = decimal_integer(v, k)
    if n is not None:
        return n
    p = Fraction(v) * 10 ** k
    low = math.floor(p)
    if p != low and (low + 1) - p <= BOUND_NOISE:
        return low + 1
    return low


def lower_integer(v, k):
    n = decimal_integer(v, k)
    if n is not None:
        return n
    p = Fraction(v) * 10 ** k
    high = math.ceil(p)
    if p != high and p - (high - 1) <= BOUND_NOISE:
        return high - 1
    return high


# ---- the implementation's arithmetic, mirrored step by step with correctly rounded operations

def fl(x):
    return float(x)


def implementation_decimal_integer(v, k):
    """What the Swift function computes: a rounded product, one fused residual, one division."""
    s = float(10 ** k)
    product = v * s
    if not abs(product) < LIMIT:
        return None
    nearest = float(round(Fraction(product)))            # .rounded(): to nearest, ties away
    if Fraction(product).denominator == 2:               # exact tie: away from zero
        nearest = float(math.floor(abs(Fraction(product)) + Fraction(1, 2))) * (1 if product >= 0 else -1)
    residual = fl(Fraction(v) * Fraction(s) - Fraction(nearest))   # (-nearest).addingProduct(v, s)
    if residual == 0:
        return int(nearest)
    if not abs(v) < DECIMAL_LIMIT:
        return None
    for candidate in (nearest, nearest - 1, nearest + 1):
        q = candidate / s
        gap = abs(q - v)                                  # exact when q and v are close
        if gap == 0:
            return int(candidate)
        if gap <= NOISE_ULPS * math.ulp(v) and gap + math.ulp(q) / 2 <= 1e-7:
            return int(candidate)
    return None


def old_integral(v, k):
    """Today's test (CPModel.swift:127-131): max(1e-9, 4 ulp) on the rounded product."""
    s = float(10 ** k)
    scaled = v * s
    if not abs(scaled) < LIMIT:
        return None
    nearest = math.floor(abs(scaled) + 0.5) * (1 if scaled >= 0 else -1)
    if abs(scaled - nearest) > max(1e-9, 4 * math.ulp(scaled)):
        return None
    return int(nearest)


def old_scale(values):
    for k in range(7):
        ok = True
        for v in values:
            s = float(10 ** k)
            if not abs(v * s) < LIMIT:
                return None
            if old_integral(v, k) is None:
                ok = False
                break
        if ok:
            return k
    return None


def old_upper(v):
    """Today's column bound: floor(xu + max(1e-9, 4 ulp))."""
    return math.floor(v + max(1e-9, 4 * math.ulp(v)))


def old_lower(v):
    return math.ceil(v - max(1e-9, 4 * math.ulp(v)))


def self_check(samples=200000, seed=7):
    rng = random.Random(seed)
    mismatches = 0
    def check(v, k):
        nonlocal mismatches
        a = decimal_integer(v, k)
        b = implementation_decimal_integer(v, k)
        if a != b:
            mismatches += 1
            if mismatches < 10:
                print("MISMATCH", repr(v), k, a, b)
    for _ in range(samples):
        k = rng.randrange(7)
        s = 10 ** k
        kind = rng.randrange(8)
        if kind == 0:      # a decimal's nearest Double
            n = rng.randrange(-10 ** rng.randrange(1, 16), 10 ** rng.randrange(1, 16))
            v = float(Fraction(n, s))
        elif kind == 1:    # a decimal's Double, a few ulps away
            n = rng.randrange(-10 ** rng.randrange(1, 16), 10 ** rng.randrange(1, 16))
            v = float(Fraction(n, s))
            for _ in range(rng.randrange(1, 7)):
                v = math.nextafter(v, math.inf if rng.random() < 0.5 else -math.inf)
        elif kind == 2:    # near the top of the decimal range, 2^29 ... 2^34
            v = rng.uniform(2.0 ** 29, 2.0 ** 34)
            v = float(Fraction(round(v * s), s))
            if rng.random() < 0.3:
                v = math.nextafter(v, math.inf)
        elif kind == 3:    # scaled magnitude 2^50 ... 2^53
            n = rng.randrange(2 ** 50, 2 ** 53)
            v = float(Fraction(n, s))
        elif kind == 4:    # dyadic fractions of every size
            v = rng.randrange(-2 ** 53, 2 ** 53) / 2.0 ** rng.randrange(0, 60)
        elif kind == 5:    # arbitrary doubles
            v = rng.uniform(-1, 1) * 10.0 ** rng.randrange(-12, 17)
        elif kind == 6:    # tiny
            v = rng.uniform(-1, 1) * 10.0 ** rng.randrange(-320, -6)
        else:              # integers up to 2^54
            v = float(rng.randrange(-2 ** 54, 2 ** 54))
        check(v, k)
    print(f"self-check: {samples} samples, {mismatches} mismatch(es) between the oracle and the implementation's arithmetic")
    return mismatches


def fmt(v):
    return repr(v)


def table():
    two = lambda e: 2.0 ** e
    rows = [
        ("1", 1.0), ("-3", -3.0), ("0.1", 0.1), ("0.2", 0.2), ("0.3", 0.3), ("0.07", 0.07), ("0.25", 0.25),
        ("1.5", 1.5), ("0.125", 0.125), ("0.000001", 0.000001), ("0.0000001", 0.0000001), ("1/3", 1.0 / 3.0),
        ("0.1234567", 0.1234567), ("123456789012.5", 123456789012.5),
        ("1e-10", 1e-10), ("1.0000000009", 1.0000000009), ("1.000000002", 1.000000002),
        ("0.1+0.2", 0.1 + 0.2), ("0.7-0.4", 0.7 - 0.4), ("sum(100x0.01)", sum([0.01] * 100)),
        ("12+345678e-6 computed", 12.0 + 345678.0 * 1e-6),
        ("2^49+0.5", two(49) + 0.5), ("2^49+0.375", two(49) + 0.375), ("2^50+0.75", two(50) + 0.75),
        ("2^48+0.1875", two(48) + 0.1875), ("1e15+0.5", 1e15 + 0.5), ("7e14+0.5", 7e14 + 0.5),
        ("2^52+1", two(52) + 1), ("2^53-1", two(53) - 1), ("2^53", two(53)),
        ("1073741823.3 (<2^30)", 1073741823.3), ("2000000000.3", 2000000000.3), ("8589934591.3 (<2^33)", 8589934591.3),
        ("8589934592.3 (>=2^33)", 8589934592.3), ("12345678901.3", 12345678901.3), ("12345678901.5", 12345678901.5),
        ("4000000000.000001", 4000000000.000001),
    ]
    print("value | Double | new scale | N at that scale | old scale")
    for label, v in rows:
        k = integral_scale([v])
        n = decimal_integer(v, k) if k is not None else None
        ko = old_scale([v])
        print(f"{label} | {fmt(v)} | {'nil' if k is None else 10 ** k} | {n} | {'nil' if ko is None else 10 ** ko}")


def bounds_table():
    two = lambda e: 2.0 ** e
    rows = [
        ("3.7", 3.7), ("-2.5", -2.5), ("2.9999999999", 2.9999999999), ("0.3/0.1", 0.3 / 0.1),
        ("21000000/0.7", 21000000 / 0.7), ("2^48+5.75", two(48) + 5.75), ("2^48+5.25", two(48) + 5.25),
        ("2^49+0.5", two(49) + 0.5), ("2^50+1", two(50) + 1), ("2^52+1", two(52) + 1), ("2^53-1", two(53) - 1),
        ("-(2^52+1)", -(two(52) + 1)), ("268435456.99999994", 268435456.99999994), ("536870912.9999999", 536870912.9999999),
    ]
    print("bound | Double | new upper | old upper | new lower | old lower")
    for label, v in rows:
        print(f"{label} | {fmt(v)} | {upper_integer(v, 0)} | {old_upper(v)} | {lower_integer(v, 0)} | {old_lower(v)}")


if __name__ == "__main__":
    bad = self_check(int(sys.argv[1]) if len(sys.argv) > 1 else 200000)
    table()
    bounds_table()
    sys.exit(1 if bad else 0)
