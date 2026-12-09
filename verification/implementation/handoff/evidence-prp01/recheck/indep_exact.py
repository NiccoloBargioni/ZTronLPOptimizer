# Independent exact values of the amended formula (spec 8.2 / PRP-01.4), written from the spec text only.
from fractions import Fraction as F
import math, struct
TINY = F(1, 2**1074)
r = F(10**4, 2**52)
def ru(q):
    q = F(q)
    d = float(q)  # nearest
    if F(d) < q: d = math.nextafter(d, math.inf)
    return d
def rd(q):
    q = F(q)
    d = float(q)
    if F(d) > q: d = math.nextafter(d, -math.inf)
    return d
def gamma(n):
    s = F(n + 3, 2**53)
    return F(ru(s / (1 - s)))
def unit(a):
    big = max(abs(x) for x in a) if a else 0
    return F(min(1, big)) if big > 0 else F(1)
def E(a, integer, lo, up, tau, at_min, without=None):
    n = len(a)
    g = gamma(n)
    S = unit(a)
    mag = F(0)
    for e in range(n):
        if e == without: continue
        if a[e] == 0: continue
        b = lo[e] if (a[e] > 0) == at_min else up[e]
        if not math.isfinite(b): return math.inf
        if tau >= 0 and not integer[e]: S += abs(F(a[e]))
        mag += abs(F(a[e]) * F(b))
    t = F(tau)
    taupart = (1 + 3*r + g) * t * S if tau >= 0 else (1 - 3*r - g) * t * S
    return taupart + (3*r + g) * mag + (n + 3) * TINY
k = 16; s = 1.5 * 2.0**-54
print("I1", ru(E([1.0]+[s]*k, [True]+[False]*k, [1.0]*17, [2.0]*17, 0.0, True)).hex())
print("I2", ru(E([1.0]+[s]*k, [True]+[False]*k, [0.0]*17, [2.0]*17, 1e-7, True)).hex())
print("I3", E([1.0]*3, [False]*3, [5e-324]*3, [1.0]*3, 0.0, True) / TINY * 1.0)
z = 358
print("I4", ru(E([1.0]+[0.0]*z, [True]+[False]*z, [2.0**37]+[0.0]*z, [2.0**38]+[1.0]*z, -0.909, True)).hex())
print("I6", ru(E([0.6]+[0.0]*z, [True]+[False]*z, [9575460000.0]+[0.0]*z, [19150920000.0]+[1.0]*z, -0.0536, True)).hex())
n7 = 136605
print("I7", ru(E([1.0]+[0.0]*(n7-1), [True]+[False]*(n7-1), [2.0**30]+[0.0]*(n7-1), [2.0**31]+[1.0]*(n7-1), -3*2.0**-7, True)).hex())
print("Z1", ru(E([1.0]+[0.0]*999, [False]*1000, [0.0]*1000, [2e6]+[1.0]*999, 1e-7, False)).hex())
print("Z2", E([0.5, 0.0], [False]*2, [0.0]*2, [1.0]*2, 0.0, True) / TINY)
print("D1", E([0.2], [False], [0.0], [math.inf], 0.0, True, 0) / TINY)
print("D2", E([0.2, 0.3], [False]*2, [0.0]*2, [math.inf, 1.0], 0.0, True, 0) / TINY)
# implied upper (a>0): (ru + E'min - L')(1 + w)/a, w = 2r + gamma
def implied(a, integer, lo, up, rl, ru_, tau, k):
    n = len(a); w = 2*r + gamma(n)
    Em = E(a, integer, lo, up, tau, True, k); EM = E(a, integer, lo, up, tau, False, k)
    L = sum((F(a[e]) * F(lo[e] if a[e] > 0 else up[e]) for e in range(n) if e != k and a[e] != 0), F(0))
    U = sum((F(a[e]) * F(up[e] if a[e] > 0 else lo[e]) for e in range(n) if e != k and a[e] != 0), F(0))
    most = F(ru_) + Em - L if ru_ != math.inf else None
    least = F(rl) - EM - U if rl != -math.inf else None
    if most is not None: most += w * abs(most)
    if least is not None: least -= w * abs(least)
    x = F(a[k])
    if x > 0: return (least / x if least is not None else None, most / x if most is not None else None)
    return (most / x if most is not None else None, least / x if least is not None else None)
lo_, up_ = implied([3.0, 1.0], [False]*2, [-math.inf, 0.3], [math.inf, 0.6], -1.3, 0.0, 1e-7, 0)
print("A+", rd(lo_).hex(), ru(up_).hex())
lo_, up_ = implied([-3.0, -1.0], [False]*2, [-math.inf, 0.3], [math.inf, 0.6], 0.0, 1.3, 1e-7, 0)
print("A-", rd(lo_).hex(), ru(up_).hex())
lo_, up_ = implied([0.2], [False], [-math.inf], [math.inf], 0.0, math.inf, 0.0, 0)
print("L0", lo_ / TINY * 1.0, rd(lo_) / 5e-324)
lo_, up_ = implied([0.2], [False], [0.0], [math.inf], -math.inf, 0.0, 0.0, 0)
print("D1 upper", up_ / TINY * 1.0, ru(up_) / 5e-324)
for k in (0, 1):
    print("DC E'", k, ru(E([1.0, 5.0], [False]*2, [1.0]*2, [10.0]*2, 1e-7, True, k)).hex(), "upper", ru(implied([1.0, 5.0], [False]*2, [1.0]*2, [10.0]*2, -math.inf, 5.9999993, 1e-7, k)[1]).hex())
print("DT", ru(implied([1.0, 1.0], [False]*2, [0.0]*2, [10.0]*2, -math.inf, 2.5, -0.5, 0)[1]).hex())
