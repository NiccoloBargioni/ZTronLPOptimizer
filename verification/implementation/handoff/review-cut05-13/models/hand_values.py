"""Exact recomputation of the hand values of CUT-05.13's "Done when" (Fraction over the doubles)."""
from fractions import Fraction as F
import math
tf = F(2 / 1e6)

# CUT-05.8 model: rho = (1, -fl(1e-12)) from the factor of [[1, 1e-12], [0, 1]].
e12 = F(1e-12)
f0 = F(2.5) - F(1e-12) * F(1e6) - 2        # beta = 2.5 - (1e-12 * 1e6); fraction
f0d = float(f0)
print("CUT-05.8: f0 exact", float(f0), " as a double", f0d.hex())
g1 = e12 / (1 - F(f0d))                    # gamma of x1, continuous, a' = -1e-12
g3 = (1 - F(1e-12) * F(1e6)) / F(f0d)      # x3: a = 1 - 1e-12*1e6
g2 = F(0.25) / F(f0d)
print("  gamma x1 %.10e  x2 %.10e  x3 %.10e" % (g1, g2, g3))
floor = tf * g3
print("  floor %.10e   drop cost %.6e   raise cost %.6e" % (floor, g1 * F(10**6), (floor - g1) * F(10**6)))
dropped = g1 * F(2 * 10**6)
print("  dropped %.10e   rel. dev. from 3.999992e-6: %.2e" % (dropped, abs(dropped / F(3999992, 10**12) - 1)))

# CUT-05.10 model: entry 2^-54 on x1 in [-W, W], measured from -W.
for W, claim, tol in [(10**9, F(22204, 10**11), 1e-4), (10**15, F(199856, 10**6), 1e-5)]:
    f0 = F(1, 2) + F(W, 2**54)
    g = F(1, 2**54) / f0
    dr = g * 2 * W
    print("CUT-05.10 W=%g: f0 %.16f  gamma %.6e  dropped %.10e  rel. dev. %.2e (tol %g)" % (W, f0, g, dr, abs(dr / claim - 1), tol))

# The step's model: x0 + 2^-54 x1 + 0.25 x2 + x3 = 2.5 + 2^-54 * v (x1 basic at v, measured from 0).
third = F(1 / 3)
print("1 - 3*fl(1/3) =", 1 - 3 * third, "= 2^-54:", 1 - 3 * third == F(1, 2**54))
for v in [0, 30, 10**6]:
    f0 = F(1, 2) + F(v, 2**54)              # exact; the code's f0 is a double near it
    gmax = 1 / f0                           # x3, continuous, a = 1
    g1 = F(1, 2**54) / f0
    fl = tf * gmax
    print("v=%g: f0 %.17f gmax %.17f floor %.12e  raised left side floor*v %.10e  unraised %.4e" % (v, f0, gmax, fl, fl * v, g1 * v))
print("termFloor*2 = %.20e, |-4e-6| = %.2e" % (tf * 2, abs(tf * 2 - F(4, 10**6))))
print("left side at 30 rel. dev. from 1.2e-4: %.2e" % abs(tf * (1 / (F(1, 2) + F(30, 2**54))) * 30 / F(12, 10**5) - 1))
