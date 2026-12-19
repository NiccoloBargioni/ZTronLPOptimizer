"""The MIR row as the code will compute it in doubles (each operation rounded to its safe
side), checked against the hypotheses of D5 in exact fractions. Python floats are doubles."""
from fractions import Fraction as F
import math, random, struct

def next_up(x): return math.nextafter(x, math.inf)
def next_down(x): return math.nextafter(x, -math.inf)
SMALL = 2.0 ** -968
INEXACT = []

def sum_up(x, y):
    s = x + y
    return next_up(s) if F(x) + F(y) > F(s) else s      # sumRemainder > 0, exactly
def quot_up(x, y):          # x >= 0, y > 0
    q = x / y
    if x == 0: return q
    uncertain = q * y < SMALL or (q != 0 and abs(q) < 2.2250738585072014e-308)
    return next_up(q) if (F(x) - F(q) * F(y) > 0 or uncertain) else q
def quot_down(x, y):        # x >= 0, y > 0
    q = x / y
    if x == 0 or math.isinf(q): return q
    uncertain = q * y < SMALL or (q != 0 and abs(q) < 2.2250738585072014e-308)
    return next_down(q) if (F(x) - F(q) * F(y) < 0 or uncertain) else q
def q_down(a, d): return quot_down(a, d) if a >= 0 else -quot_up(-a, d)
def q_up(a, d): return quot_up(a, d) if a >= 0 else -quot_down(-a, d)

def mir_row(ints, slacks, rhs, delta, lo=0.05, hi=0.95):
    beta = q_up(rhs, delta)
    if not math.isfinite(beta): return None
    k = math.floor(beta); f = sum_up(beta, -float(k))      # the fraction, not below the exact one
    assert F(beta) - F(k) <= F(f)
    if not (lo <= f <= hi): return None
    omf_up = sum_up(1.0, -f); omf_down = -sum_up(f, -1.0)
    G, parts = [], []
    for a in ints:
        r = q_down(a, delta)
        if not math.isfinite(r): return None
        n = math.floor(r); g = -sum_up(float(n), -r)        # the fraction, not above the exact one
        assert 0 <= F(g) <= F(r) - F(n) < 1
        if F(g) != F(r) - F(n): INEXACT.append((a, delta, r))
        if g > f:
            d = -sum_up(f, -g)
            share = quot_down(d, omf_up)
            coef = -sum_up(-float(n), -share)
        else:
            coef = float(n)
        G.append(coef); parts.append((n, g))
    W = [quot_up(quot_up(w, delta), omf_down) for w in slacks]
    return G, W, float(k), f, parts

def exact_G(n, g, f): return F(n) + (F(0) if g <= f else (F(g) - F(f)) / (1 - F(f)))

def check(ints, slacks, rhs, delta):
    row = mir_row(ints, slacks, rhs, delta)
    if row is None: return None
    G, W, k, f, parts = row
    assert F(rhs) / F(delta) <= F(k) + F(f)
    worst = F(0)
    for a, coef, (n, g) in zip(ints, G, parts):
        assert F(n) + F(g) <= F(a) / F(delta), (a, delta)
        assert 0 <= g < 1
        e = exact_G(n, g, f)
        assert F(coef) <= e, (a, delta, coef, float(e))
        worst = max(worst, (e - F(coef)) / max(F(1), abs(e)))
    for w, om in zip(slacks, W):
        assert (F(w) / F(delta)) / (1 - F(f)) <= F(om)
        e = (F(w) / F(delta)) / (1 - F(f))
        worst = max(worst, (F(om) - e) / max(F(1), e))
    return float(worst)

random.seed(20)
rows = tried = 0; worst = 0.0
for trial in range(40000):
    n = random.randint(1, 6)
    scale = 10.0 ** random.randint(-6, 6)
    ints = [random.uniform(-9.5, 9.5) * scale for _ in range(n)]
    slacks = [random.uniform(0.01, 9.5) * scale for _ in range(random.randint(0, 3))]
    rhs = random.uniform(-30, 30) * scale
    for delta in [abs(a) for a in ints[:2]] + [abs(ints[0]) / 2, abs(ints[0]) / 8]:
        tried += 1
        w = check(ints, slacks, rhs, delta)
        if w is not None:
            rows += 1; worst = max(worst, w)
print(f"{rows} rows of {tried} tried: every number on its safe side; the most given away, relative: {worst:.3e}")
print(f"fractions of a ratio that are no double: {len(INEXACT)}; e.g. {INEXACT[:2]}")
# a ratio just below 0: its fraction 1 - 1e-20 is no double
print("tiny negative:", mir_row([-1e-20, 1.0], [], 2.5, 1.0)[:3], "exact fraction would be", float(F(1) - F(1e-20)))
# the worked example
print(mir_row([1.9, 2.25], [1.0], 3.75, 1.0)[:3])
