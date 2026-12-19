# Reproduces the two rows of PRE-08.6 with a port of RowActivity.add (doubles) and exact rationals.
from fractions import Fraction as F
import math
def nextup(x): return math.nextafter(x, math.inf)
def fl(q):
    f = float(q); assert F(f) == q, "not a double"; return f
def add(a, b, state, negated=False):
    high, low, allowance = state
    product = a * b
    remainder = fl(F(a) * F(b) - F(product))           # the FMA remainder, exact
    if negated: product, remainder = -product, -remainder
    s = high + product; shifted = s - high
    error = (high - (s - shifted)) + (product - shifted)
    gathered = error + remainder
    tail = low + gathered
    gs = gathered - error
    glost = (error - (gathered - gs)) + (remainder - gs)
    ts = tail - low
    tlost = (low - (tail - ts)) + (gathered - ts)
    lost = abs(glost) + abs(tlost)
    if lost != 0: allowance = nextup(allowance + nextup(lost))
    total = s + tail; moved = total - s
    low = (s - (total - moved)) + (tail - moved)
    return (total, low, allowance)
def row(name, a, xl, xu, ru):
    st = (0.0, 0.0, 0.0); exact = F(0)
    for c, lo, hi in zip(a, xl, xu):
        b = lo if c > 0 else hi
        st = add(c, b, st); exact += F(c) * F(b)
    rho = 1e-10 * min(abs(c) * max(1.0, abs(lo if c > 0 else hi)) for c, lo, hi in zip(a, xl, xu))
    d = (st[0] - ru) + st[1]
    print(name, "sum reads", (st[0].hex(), st[1].hex()), "allowance", st[2].hex(), "=%.4g" % st[2])
    print("   exact L - ru =", exact - F(ru), "= %.4g" % float(exact - F(ru)), " |exact L - read| =", "%.4g" % float(abs(exact - F(st[0]) - F(st[1]))),
          " d computed =", d, " rho = %.3g (%s)" % (rho, rho.hex()), " allowance <= rho:", st[2] <= rho)
p = lambda k: 2.0 ** k
row("(a)", [p(49), p(-5), -p(-60), -p(-5)], [1, 1, -5, 0], [2, 2, 1, 1], p(49))
row("(b)", [p(49), float.fromhex("0x1.0000000000001p-10"), float.fromhex("0x1.0000000000001p-5"), -(p(-5) + p(-10))], [1, 1, 1, 0], [2, 2, 2, 1], p(49))
# z = 0 with x = y = w = 1 in (a):
print("(a) at x=y=w=1, z=0:", F(p(49)) + F(p(-5)) - F(p(-5)), "<= 2^49:", F(p(49)) + F(p(-5)) - F(p(-5)) <= F(p(49)))
