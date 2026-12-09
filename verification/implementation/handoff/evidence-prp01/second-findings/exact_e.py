"""Exact E of the D-U defect test (PropagationTests+SecondFindings.swift, the rowAllowance test).

Row 1e308*x + 1e308*y (rl = -inf, ru = 1e8), x and y continuous in [0, 1e-300], tau = +0 and -0.
E = (1 + 3r + gamma_i)*tau*S + (3r + gamma_i)*sum|a_ij*b_j| + (n_i + 3)*2^-1074 in rational
arithmetic (Fraction), with gamma_i = (n_i + 3)*2^-53 / (1 - (n_i + 3)*2^-53) exact, r = 1e4*2^-52,
b_j the bound the activity uses (the minimum: the lower bound for a > 0; the maximum: the upper).
At tau = +-0 the tau part is exactly 0 (S is a sum of finite coefficients; only the double S
overflows). Prints, per side and per entry left out, the exact E and the smallest double at or
above it (a double E is at least the exact value exactly when it is at least that double).

Run: python3 -I -B exact_e.py
"""
import math
from fractions import Fraction as F

TINY = F(2) ** -1074
R = F(10 ** 4) * F(2) ** -52


def gamma(n):
    share = F(n + 3) * F(2) ** -53
    return share / (1 - share)


def ceil_double(q):
    """The smallest double >= q (q a positive Fraction below DBL_MAX)."""
    d = float(q)                      # round to nearest
    if F(d) < q:
        d = math.nextafter(d, math.inf)
    while d > 0 and F(math.nextafter(d, -math.inf)) >= q:
        d = math.nextafter(d, -math.inf)
    return d


coefficients = [1e308, 1e308]
lower = [0.0, 0.0]
upper = [1e-300, 1e-300]
n = len(coefficients)
for tau in (0.0, -0.0):
    for at_minimum in (True, False):
        for without in (None, 0, 1):
            g = gamma(n)
            mag = F(0)
            cont = F(1)                   # u_i = min(1, 1e308) = 1
            for j, a in enumerate(coefficients):
                if j == without:
                    continue
                b = lower[j] if (a > 0) == at_minimum else upper[j]
                mag += abs(F(a) * F(b))
                cont += abs(F(a))
            tau_part = (1 + 3 * R + g) * F(tau) * cont   # exactly 0 at tau = +-0
            e = tau_part + (3 * R + g) * mag + (n + 3) * TINY
            print(f"tau={tau!r:5} atMinimum={at_minimum!s:5} without={without!s:4} "
                  f"S={'> DBL_MAX: the double S overflows' if cont > F(1.7976931348623157e308) else repr(float(cont))} "
                  f"E={float(e)!r} ceil={ceil_double(e)!r} ({ceil_double(e).hex()})")
