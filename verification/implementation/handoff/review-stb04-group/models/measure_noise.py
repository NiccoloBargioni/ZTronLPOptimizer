# The record's row measure (CompiledLP.maxViolation -> rowActivity -> SparseCSC.multiply) is a
# plain column-ordered sum of rounded products. Redone here in doubles and in exact fractions.
from fractions import Fraction as F
import math

def plain_activity(a, x):
    y = 0.0
    for aj, xj in zip(a, x):
        if xj == 0: continue
        y += aj * xj            # product rounded, then the addition rounded (no contraction)
    return y

def exact_activity(a, x):
    return sum(F(aj) * F(xj) for aj, xj in zip(a, x))

def term_magnitudes(a, x):      # CompiledLP.rowTermMagnitudes
    s = 0.0
    for aj, xj in zip(a, x):
        s += abs(aj * xj)
    return s

def ulp(v): return math.ulp(v)

K = 45
a = [1e12] + [0.1] * K + [-1e12]
x = [1.0] * (K + 2)
act = plain_activity(a, x)
ex = exact_activity(a, x)
S = term_magnitudes(a, x)
floor = 4 * ulp(S)
print("K =", K)
print("plain activity      :", repr(act))
print("exact activity      :", float(ex), " (exact - 4.5 =", float(ex - F(4.5)), ")")
print("sum of magnitudes   :", repr(S), " floor 4*ulp =", repr(floor))

# (a) row  a.x >= 4.5 : met exactly (exact activity is above 4.5), reported as missed
rl = 4.5
reported = max(0.0, rl - act)
true = max(F(0), F(rl) - ex)
print("(a) rl = 4.5: reported violation.rows =", repr(reported), "; exact violation =", float(true))
print("    reported > floor:", reported > floor, "; reported > 1e-6:", reported > 1e-6,
      "; inside the relative rule (<= 1e-7*max(1,S)):", reported <= 1e-7 * max(1.0, S))

# (b) row  a.x <= 4.499 : missed by about 1e-3 exactly, reported as met
ru = 4.499
reported_b = max(0.0, act - ru)
true_b = max(F(0), ex - F(ru))
print("(b) ru = 4.499: reported violation.rows =", repr(reported_b), "; exact violation =", float(true_b))

# how the error grows with the number of terms, against the floor
for K in (8, 16, 32, 41, 45, 64, 128, 512):
    a = [1e12] + [0.1] * K + [-1e12]; x = [1.0] * (K + 2)
    err = abs(F(plain_activity(a, x)) - exact_activity(a, x))
    fl = 4 * ulp(term_magnitudes(a, x))
    print(f"K={K:4d} error of the plain sum {float(err):.6e}  floor {fl:.6e}  error/floor {float(err)/fl:.2f}")
