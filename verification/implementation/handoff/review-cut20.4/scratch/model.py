from fractions import Fraction as F
import math

def up(fr):
    # smallest double >= fr
    d = float(fr)
    if F(d) < fr: d = math.nextafter(d, math.inf)
    return d
def down(fr):
    d = float(fr)
    if F(d) > fr: d = math.nextafter(d, -math.inf)
    return d
def sumUp(x, y): return up(F(x) + F(y))
def qUp(x, y): return up(F(x) / F(y))
def qDown(x, y): return down(F(x) / F(y))

def mirRow(a, uppers, w, rhs, delta):
    if not (delta > 0): return None
    beta = qUp(rhs, delta)
    k = math.floor(beta)
    f = sumUp(beta, -k)
    if not (0.05 <= f <= 0.95): return None
    restUp = sumUp(1, -f)
    restDown = -sumUp(f, -1)
    G = []
    for c in a:
        ratio = qDown(c, delta)
        n = math.floor(ratio)
        g = -sumUp(n, -ratio)
        coef = float(n)
        if g > f:
            excess = -sumUp(f, -g)
            share = qDown(excess, restUp)
            coef = -sumUp(-n, -share)
        G.append(coef)
    W = [qUp(qUp(x, delta), restDown) for x in w]
    return (G, W, float(k))

def violation(row, xi, ts):
    G, W, k = row
    act = 0.0
    for g, x in zip(G, xi): act += g * x
    for o, t in zip(W, ts): act -= o * t
    return act - k

def efficacy(row, xi, ts):
    G, W, k = row
    sq = 0.0
    for g in G: sq += g * g
    for o in W: sq += o * o
    norm = math.sqrt(sq)
    if norm == 0 or not math.isfinite(norm): return None
    e = violation(row, xi, ts) / norm
    return e if math.isfinite(e) else None

def divisors(a, uppers, xi):
    el = [p for p in range(len(a)) if xi[p] > 0 and xi[p] < uppers[p] and a[p] != 0 and math.isfinite(a[p])]
    el.sort(key=lambda p: (-xi[p], p))
    found = []
    for p in el:
        c = abs(a[p])
        if any(abs(c - d) <= 1e-9 * max(c, d) for d in found): continue
        found.append(c)
        if len(found) == 6: break
    return found

def best(a, uppers, w, rhs, xi, ts, mutant=None):
    def rounding(d):
        r = mirRow(a, uppers, w, rhs, d)
        if r is None: return None
        e = efficacy(r, xi, ts)
        if e is None: return None
        return (r, d, e)
    b = None
    for d in divisors(a, uppers, xi):
        t = rounding(d)
        if t is None: continue
        if b is not None:
            if mutant == 'notie':
                if not (t[2] > b[2]): continue
            elif not (t[2] > b[2] or (t[2] == b[2] and t[1] > b[1])): continue
        b = t
    if b is None:
        return None
    first = b; win = first
    for part in [2.0, 4.0, 8.0]:
        base = win[1] if mutant == 'compound' else first[1]
        t = rounding(base / part)
        if t is None: continue
        if mutant == 'ge':
            if not (t[2] >= win[2]): continue
        elif not (t[2] > win[2]): continue
        win = t
    if mutant == 'nonpos':
        return win
    return win if win[2] > 0 else None

def show(name, a, uppers, w, rhs, xi, ts=()):
    print('==', name, 'divisors', divisors(a, uppers, xi))
    for d in divisors(a, uppers, xi):
        for p in [1, 2, 4, 8]:
            r = mirRow(a, uppers, w, rhs, d / p)
            if r: print('  delta', d / p, r, 'viol', violation(r, xi, ts), 'eff', efficacy(r, xi, ts))
            else: print('  delta', d / p, None)
    for m in [None, 'notie', 'compound', 'ge', 'nonpos']:
        res = best(a, uppers, w, rhs, xi, ts, m)
        print('  best', m, None if res is None else (res[1], res[0], res[2]))
