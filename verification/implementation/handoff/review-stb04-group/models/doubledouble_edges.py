# The edge sentences of DoubleDouble.swift's doc comments, redone in doubles.
import math, sys
from fractions import Fraction as F
def two_sum(a, b):
    s = a + b; shadow = s - a
    return s, (a - (s - shadow)) + (b - shadow)
def fma(a, b, c):
    try: return float(F(a) * F(b) + F(c))
    except (OverflowError, ValueError): return math.nan
big = sys.float_info.max
print("twoSum(-3*2^970, max):", two_sum(-3 * 2.0**970, big))
print("twoSum(max, -3*2^970):", two_sum(big, -3 * 2.0**970))
p = 2.0**-500 * 2.0**-500
print("2^-500 * 2^-500 =", p, "error", fma(2.0**-500, 2.0**-500, -p))
x = 1 + 2.0**-52
a, b = x * 2.0**-485, x * 2.0**-484
p = a * b
print("product", p.hex(), "error", fma(a, b, -p), " 2^-1073 =", 2.0**-1073)
# the loop's comparison at its edges
prev = math.inf
print("inf <= inf/4:", math.inf <= prev / 4, "; nan <= inf:", math.nan <= prev, "; 0 <= 0/4:", 0.0 <= 0.0 / 4)
# rounding floor literals
print("4*ulp(2e12) =", 4 * math.ulp(2e12), "; 4*ulp(0) =", 4 * math.ulp(0.0))
