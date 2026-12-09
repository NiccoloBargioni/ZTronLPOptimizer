# Line-by-line port of after/DualBound.swift, with exact rational checks.
import math
from fractions import Fraction as F

INF = math.inf
TINY = 5e-324
FLOOR = 2.0**-968

def rnd(q):
    """Fraction -> nearest double (ties to even); overflow -> inf."""
    try:
        return float(q)
    except OverflowError:
        return INF if q > 0 else -INF

def fma(a, b, c):
    """a*b + c rounded once."""
    if all(math.isfinite(v) for v in (a, b, c)):
        r = F(a) * F(b) + F(c)
        if r == 0:
            # sign of an exact zero: like IEEE, +0 unless both a*b and c are -0-ish; enough here
            return 0.0
        return rnd(r)
    if math.isfinite(a) and math.isfinite(b):
        return c  # finite + ±inf/nan
    return a * b + c

def nextUp(x):
    return math.nextafter(x, INF)

class NS:
    def __init__(self, trace=False):
        self.sum = 0.0; self.lost = 0.0; self.slack = 0.0
        self.trace = trace
        self.terms = []          # exact terms added (Fractions), when finite
    def add(self, x, _record=True):
        if _record and math.isfinite(x): self.terms.append(F(x))
        total = self.sum + x
        err = (self.sum - total) + x if abs(self.sum) >= abs(x) else (x - total) + self.sum
        self.carry(err)
        self.sum = total
    def addp(self, a, b):
        if math.isfinite(a) and math.isfinite(b): self.terms.append(F(a) * F(b))
        product = a * b
        self.carry(fma(a, b, -product))
        if abs(product) < FLOOR and a != 0 and b != 0:
            self.widen(TINY)
        self.add(product, _record=False)
    def carry(self, error):
        kept = self.lost + error
        shadow = kept - self.lost
        rounded = abs((self.lost - (kept - shadow)) + (error - shadow))
        if rounded > 0: self.widen(rounded)
        if self.trace: print(f"   carry err={error!r} lost {self.lost!r} -> {kept!r} rounded={rounded!r}")
        self.lost = kept
    def widen(self, amount):
        self.slack = nextUp(self.slack + amount)
    @property
    def value(self): return self.sum + self.lost
    def exact(self): return sum(self.terms, F(0))

class LP:
    def __init__(self, c, xl, xu, rows=(), rl=(), ru=(), c0=0.0):
        self.c = list(map(float, c)); self.c0 = float(c0)
        self.xl = list(map(float, xl)); self.xu = list(map(float, xu))
        self.rl = list(map(float, rl)); self.ru = list(map(float, ru))
        self.m = len(rows); self.n = len(c)
        # CSC with entries v != 0 as fromTriplets in tests
        self.cols = [[(i, float(rows[i][j])) for i in range(self.m) if rows[i][j] != 0] for j in range(self.n)]

def dualBound(lp, y, trace=False, info=None):
    if len(y) != lp.m: return None
    total = NS()
    total.add(lp.c0)
    for i in range(lp.m):
        mult = y[i]
        if mult == 0: continue
        bound = lp.rl[i] if mult > 0 else lp.ru[i]
        if not math.isfinite(bound): return None
        total.addp(mult, bound)
    for j in range(lp.n):
        d = NS(trace)
        d.add(lp.c[j])
        for (i, v) in lp.cols[j]:
            d.addp(-v, y[i])
        rc = d.value
        if info is not None: info.append((j, d.sum, d.lost, d.slack, rc, d.exact() if all(math.isfinite(t) for t in [d.sum,d.lost]) else None))
        if trace: print(f" col {j}: sum={d.sum!r} lost={d.lost!r} slack={d.slack!r} rc={rc!r}")
        if d.slack > 0 and not (abs(rc) > d.slack):
            if not (math.isfinite(lp.xl[j]) and math.isfinite(lp.xu[j])): return None
        if rc == 0: continue
        bound = lp.xl[j] if rc > 0 else lp.xu[j]
        if not math.isfinite(bound): return None
        total.addp(d.sum, bound)
        total.addp(d.lost, bound)
    b = total.value
    if not math.isfinite(b): return None
    return (b, 0.0)

def exact_bound(lp, y):
    """The §4.4 formula over the rationals; None where a needed bound is missing."""
    if len(y) != lp.m or not all(math.isfinite(v) for v in y): return None
    tot = F(lp.c0)
    for i in range(lp.m):
        if y[i] > 0:
            if not math.isfinite(lp.rl[i]): return None
            tot += F(y[i]) * F(lp.rl[i])
        elif y[i] < 0:
            if not math.isfinite(lp.ru[i]): return None
            tot += F(y[i]) * F(lp.ru[i])
    for j in range(lp.n):
        d = F(lp.c[j]) - sum((F(v) * F(y[i]) for i, v in lp.cols[j]), F(0))
        if d > 0:
            if not math.isfinite(lp.xl[j]): return None
            tot += d * F(lp.xl[j])
        elif d < 0:
            if not math.isfinite(lp.xu[j]): return None
            tot += d * F(lp.xu[j])
    return tot
