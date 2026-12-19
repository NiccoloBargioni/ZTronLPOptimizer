"""An exact model of §6.10 steps 2 to 4 (rows CUT-20.1 to CUT-20.5), in fractions.
A relaxed row is (ints, slacks, rhs): ints = [(a, upper)], slacks = [w]; a point is (xbar, t)."""
from fractions import Fraction as F
import math, itertools

LO, HI = F(5, 100), F(95, 100)

def mir_row(ints, slacks, rhs, delta):
    beta = rhs / delta
    k = math.floor(beta)
    f = beta - k
    if not (LO <= f <= HI):
        return None
    G = []
    for a, _ in ints:
        ab = a / delta
        n = math.floor(ab)
        fj = ab - n
        G.append(n + max(F(0), fj - f) / (1 - f))
    W = [w / (delta * (1 - f)) for w in slacks]
    return G, W, F(k)

def violation(row, xbar, t):
    G, W, k = row
    return sum(g * x for g, x in zip(G, xbar)) - sum(w * tt for w, tt in zip(W, t)) - k

def efficacy(row, xbar, t):
    G, W, k = row
    norm2 = sum(g * g for g in G) + sum(w * w for w in W)
    if norm2 == 0:
        return 0.0
    return float(violation(row, xbar, t)) / math.sqrt(float(norm2))

def divisors(ints, xbar, limit=6, tol=F(1, 10**9)):
    eligible = [(x, p) for p, ((a, u), x) in enumerate(zip(ints, xbar)) if 0 < x and (u is None or x < u) and a != 0]
    eligible.sort(key=lambda e: (-e[0], e[1]))
    out = []
    for x, p in eligible:
        d = abs(ints[p][0])
        if any(abs(d - o) <= tol * max(d, o) for o in out):
            continue
        out.append(d)
        if len(out) == limit:
            break
    return out

def best(ints, slacks, rhs, xbar, t):
    base = None
    for d in divisors(ints, xbar):
        row = mir_row(ints, slacks, rhs, d)
        if row is None:
            continue
        e = efficacy(row, xbar, t)
        if base is None or e > base[2] or (e == base[2] and d > base[1]):
            base = (row, d, e)
    if base is None:
        return None
    win = base
    for k in (2, 4, 8):
        d = base[1] / k
        row = mir_row(ints, slacks, rhs, d)
        if row is None:
            continue
        e = efficacy(row, xbar, t)
        if e > win[2]:
            win = (row, d, e)
    return win if win[2] > 0 else None

def flip(ints, rhs, xbar, p):
    a, u = ints[p]
    ints2 = list(ints); ints2[p] = (-a, u)
    x2 = list(xbar); x2[p] = u - xbar[p]
    return ints2, rhs - a * u, x2

def complementation(ints, slacks, rhs, xbar, t, gain=1e-9):
    cur = best(ints, slacks, rhs, xbar, t)
    kept = []
    for p in range(len(ints)):
        a, u = ints[p]
        if u is None or not (0 < xbar[p] < u):
            continue
        i2, r2, x2 = flip(ints, rhs, xbar, p)
        b2 = best(i2, slacks, r2, x2, t)
        e1 = cur[2] if cur else 0.0
        e2 = b2[2] if b2 else 0.0
        if e2 > e1 + gain:
            ints, rhs, xbar, cur = i2, r2, x2, b2
            kept.append(p)
    return ints, rhs, xbar, cur, kept

if __name__ == "__main__":
    # the row's worked example
    r = mir_row([(F(19, 10), None), (F(9, 4), None)], [F(1)], F(15, 4), F(1))
    print("worked example:", r)
    print("3.99:", mir_row([(F(19, 10), None)], [F(1)], F(399, 100), F(1)))
    # the fixed-charge row in the substituted space
    ints = [(F(2), F(1))] * 3
    b = best(ints, [], F(1), [F(1, 6)] * 3, [])
    print("fixed charge:", b)
    print("pass:", complementation(ints, [], F(1), [F(1, 6)] * 3, []))
