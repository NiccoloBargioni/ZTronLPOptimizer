#!/usr/bin/env python3
# Exact arithmetic before group PRE-13 (duplicate rows, detection; rule P7 of §7.2).
# Doubles are Python floats (IEEE 754 binary64, round to nearest even); exact values are
# fractions.Fraction. Run with: python3 -I exact-duplicate-rows.py
#
# The rows' claims:
#   13.1  a row, a permutation of its entries and its multiples by 2, 3 and -7 normalize to
#         the same columns and to values equal to 1e-12 (values divided by the first one).
#   13.2  rowKey: the column indices and each normalized value rounded to 30 significant
#         bits; "equal keys for the four rows of PRE-13.1".
#   13.3  rowsAreProportional: a ratio constant to 1e-10 relative; returns lambda.
#   13.4  the planted factor (2, 0.5, 3, -7) comes back to 1e-10.
import math, random, sys
from fractions import Fraction as F

random.seed(20261213)
FACTORS = [2.0, 0.5, 3.0, -7.0]

def draw(kind):
    if kind == "small integers":
        v = float(random.randint(1, 20)) * random.choice([1, -1])
    elif kind == "decimals":
        v = random.randint(1, 9999) / 100.0 * random.choice([1, -1])
    elif kind == "wide":
        v = random.uniform(1, 10) * 10.0 ** random.randint(-6, 6) * random.choice([1, -1])
    else:  # full mantissas in [1, 2)
        v = (1.0 + random.random()) * random.choice([1, -1])
    return v

def normalize(row):            # in doubles, as the row of the specification says
    return [v / row[0] for v in row]

def round30(v):                # 30 significant bits, ties to even
    if v == 0.0: return 0.0
    m, e = math.frexp(v)       # v = m * 2**e, 0.5 <= |m| < 1
    return math.ldexp(round(m * 2.0 ** 30), e - 30)

def rel(a, b):
    return abs(F(a) - F(b)) / abs(F(b))

print("Part 1 and 2: normalization and the key of a row and its multiples")
for kind in ["small integers", "decimals", "wide", "full mantissas"]:
    rows = 20000
    worst = F(0)
    not_bitwise = 0
    key_differs = {f: 0 for f in FACTORS}
    entries = 0
    over = 0
    for _ in range(rows):
        k = random.randint(2, 8)
        row = [draw(kind) for _ in range(k)]
        base = normalize(row)
        exact = [F(v) / F(row[0]) for v in row]
        for f in FACTORS:
            multiple = [f * v for v in row]               # the planted row, in doubles
            norm = normalize(multiple)
            differs = False
            for j in range(k):
                entries += 1
                d = rel(norm[j], base[j]) if base[j] != 0 else F(0)
                worst = max(worst, d)
                if d > F(1, 10 ** 12): over += 1
                if norm[j] != base[j]: not_bitwise += 1
                if round30(norm[j]) != round30(base[j]): differs = True
                # the exact normalized values of a row and of its exact multiple are equal:
                assert F(f) * F(row[j]) / (F(f) * F(row[0])) == exact[j]
            if differs: key_differs[f] += 1
    print(f"  {kind:15s}: {rows} rows x 4 factors, {entries} entries; worst relative difference of "
          f"the normalized values {float(worst):.3e}; above 1e-12: {over}; not the same double: {not_bitwise}; "
          f"rows whose key differs from the source's: " + ", ".join(f"x{f:g}: {key_differs[f]}" for f in FACTORS))

print()
print("Part 2b: a pair built to straddle a boundary of the rounding to 30 bits")
# Search: second entry v with v/a0 just at a midpoint of the 30-bit grid, factor 3 or -7.
found = None
tries = 0
straddles = 0
while tries < 200_000:
    tries += 1
    a0 = 1.0 + random.random()
    # a normalized value at a midpoint of the 30-bit grid in [0.5, 1): an odd multiple of
    # 2**-31 (31 significant bits; the grid of 30 bits has the even multiples)
    q = random.randint(2 ** 29, 2 ** 30 - 1)
    target = (2 * q + 1) / 2.0 ** 31
    v = target * a0
    for f in (3.0, -7.0):
        n0 = v / a0
        n1 = (f * v) / (f * a0)
        if round30(n0) != round30(n1):
            straddles += 1
            if found is None: found = (a0, v, f, n0, n1, tries)
if found:
    a0, v, f, n0, n1, first = found
    print(f"  {straddles} of {2 * tries} pairs (a row aimed at a midpoint, its multiple by 3 or -7) have different keys")
    print(f"  the first, at try {first}: row ({a0!r}, {v!r}), factor {f:g}")
    print(f"    hex: ({a0.hex()}, {v.hex()})")
    print(f"    normalized second value of the row:      {n0!r} = {n0.hex()}  -> 30 bits {round30(n0).hex()}")
    print(f"    normalized second value of the multiple: {n1!r} = {n1.hex()}  -> 30 bits {round30(n1).hex()}")
    print(f"    relative difference of the two normalized values: {float(rel(n1, n0)):.3e}")
else:
    print(f"  none found in {tries} tries")

print()
print("Part 3: the ratio that comes back, and the tolerance 1e-10")
worst = F(0)
for kind in ["small integers", "decimals", "wide", "full mantissas"]:
    for _ in range(20000):
        a0 = draw(kind)
        for f in FACTORS:
            lam = (f * a0) / a0
            worst = max(worst, rel(lam, f))
print(f"  worst relative distance of fl(fl(lambda*a)/a) from the planted lambda: {float(worst):.3e} (the test asks 1e-10)")

# The tolerant relation is not transitive: rows A, B, C that differ in one coefficient.
A = [F(1), F(1)]
B = [F(1), F(1) + F(9, 10 ** 11)]
C = [F(1), F(1) + F(18, 10 ** 11)]
def proportional(x, y, tol=F(1, 10 ** 10)):     # ratio constant to tol relative
    lam = y[0] / x[0]
    return all(abs(y[j] - lam * x[j]) <= tol * abs(y[j]) for j in range(len(x)))
print(f"  A=(1,1), B=(1,1+9e-11), C=(1,1+1.8e-10): A~B {proportional(A,B)}, B~C {proportional(B,C)}, A~C {proportional(A,C)}")
# One coefficient off by 1e-6 is not proportional, either way round:
D = [F(1), F(1) + F(1, 10 ** 6)]
print(f"  A=(1,1), D=(1,1+1e-6): A~D {proportional(A,D)}, D~A {proportional(D,A)}")
