from fractions import Fraction as F
import math, random, sys

def quotient_upward(x, y):
    q = x / y
    if x == 0: return q
    # remainder x - q*y exactly (the fused multiply-add is exact in sign here)
    rem = F(x) - F(q)*F(y)
    return math.nextafter(q, math.inf) if rem > 0 else q

# (d) the VUB's own row a_x*x - |a_y|*y <= 0, tight: y gets -|a_y| + fl(a_x * u')
random.seed(19)
n=0; noise=0; worst=0.0; ex=None
for _ in range(20000):
    ax = round(random.uniform(0.1, 9.9), 2)   # decimal data, as a model file has it
    ay = round(random.uniform(0.1, 99.9), 2)
    u = quotient_upward(ay, ax)
    gain = ax * u
    c = -ay + gain
    n += 1
    if c != 0:
        noise += 1
        if ex is None: ex = (ax, ay, u, gain, c)
        worst = max(worst, abs(c)/ay)
    assert c >= 0
print("(d) rows a_x*x - a_y*y <= 0 with 2-decimal data: %d of %d leave a coefficient on y that is not 0" % (noise, n))
print("    first example (a_x, a_y, u', fl(a_x*u'), coefficient):", ex)
print("    largest |coefficient| / a_y:", worst)
# the test's own example 0.1x - 0.7y <= 0
u = quotient_upward(0.7, 0.1); print("    0.1x - 0.7y: u' =", u, " fl(0.1*u') =", repr(0.1*u), " y's coefficient:", -0.7 + 0.1*u)
u = quotient_upward(1.0, 3.0); print("    3x - y: u' =", repr(u), " fl(3*u') =", repr(3*u), " y's coefficient:", -1 + 3*u)

# what CUT-20 would make of it: row c*ybar - a_x*t <= 0 (shift) ; delta = c
ax, ay, u, gain, c = ex
for comp in (False, True):
    if not comp:
        ap, rhs = c, 0.0
    else:
        ap, rhs = -c, 0.0 - c*1.0
    for d in (abs(ap), abs(ap)/2, abs(ap)/4, abs(ap)/8):
        beta = rhs/d; f = beta - math.floor(beta)
        print("    complemented=%s delta=%g: beta=%r f=%r -> %s" % (comp, d, beta, f, "tried" if 0.05 <= f <= 0.95 else "not tried"))
