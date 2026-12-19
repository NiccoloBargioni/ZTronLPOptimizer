"""Witnesses for CUT-20.2: rows on which the formula evaluated to nearest gives a number on the
wrong side of the exact cut (exact fractions of the doubles), and what the directed code gives."""
from fractions import Fraction as F
import math, random, sys, io, contextlib
with contextlib.redirect_stdout(io.StringIO()):
    sys.path.insert(0, '.'); import doubles as D

def exact(ints, slacks, rhs, delta):
    beta = F(rhs) / F(delta); k = math.floor(beta); f = beta - k
    G = []
    for a in ints:
        r = F(a) / F(delta); n = math.floor(r); g = r - n
        G.append(n + max(F(0), g - f) / (1 - f))
    W = [F(w) / (F(delta) * (1 - f)) for w in slacks]
    return G, W, k, f

def nearest(ints, slacks, rhs, delta):
    beta = rhs / delta; k = math.floor(beta); f = beta - k
    G = []
    for a in ints:
        r = a / delta; n = math.floor(r); g = r - n
        G.append(n + max(0.0, g - f) / (1 - f))
    W = [w / (delta * (1 - f)) for w in slacks]
    return G, W, float(k), f

def down(q):   # the largest double not above the fraction q
    x = float(q)
    return x if F(x) <= q else math.nextafter(x, -math.inf)
def up(q):
    x = float(q)
    return x if F(x) >= q else math.nextafter(x, math.inf)

random.seed(2002)
found = []
cands_a = [1.0, 2.0, 3.0, 5.0, 7.0, 0.7, 1.1, 2.3, -1.0, -2.0, -0.3, 4.1, 10.0]
cands_d = [3.0, 7.0, 0.3, 0.7, 1.1, 0.9, 6.0, 0.1]
cands_b = [1.0, 2.0, 2.5, 3.7, 0.5, -1.3, 4.4, 10.0, 5.0]
for _ in range(200000):
    a = random.choice(cands_a); d = random.choice(cands_d); b = random.choice(cands_b); w = random.choice([1.0, 2.0, 0.7])
    Ge, We, k, f = exact([a], [w], b, d)
    if not (F(6, 100) <= f <= F(94, 100)): continue
    Gn, Wn, kn, fn = nearest([a], [w], b, d)
    row = D.mir_row([a], [w], b, d)
    if row is None: continue
    Gd, Wd, kd, fd, _ = row
    assert F(Gd[0]) <= Ge[0] and F(Wd[0]) >= We[0] and kd == k
    badG = F(Gn[0]) > Ge[0]; badW = F(Wn[0]) < We[0]
    if badG or badW:
        key = (a, d, b, w)
        if key not in [x[0] for x in found]:
            found.append((key, badG, badW, down(Ge[0]), up(We[0]), Gn[0], Wn[0], Gd[0], Wd[0], k))
print(len(found))
shownG = [x for x in found if x[1]][:5]; shownW = [x for x in found if x[2] and not x[1]][:4]
for x in shownG + shownW:
    (a, d, b, w), badG, badW, Gdn, Wup, Gn, Wn, Gd, Wd, k = x
    print(f"a={a!r} d={d!r} b={b!r} w={w!r} k={k} | G exact↓ {Gdn!r} nearest {Gn!r} directed {Gd!r} | W exact↑ {Wup!r} nearest {Wn!r} directed {Wd!r} | badG {badG} badW {badW}")
# the tiny negative ratio
r = D.mir_row([-1e-20, 1.0], [], 2.5, 1.0); e = exact([-1e-20, 1.0], [], 2.5, 1.0); n_ = nearest([-1e-20, 1.0], [], 2.5, 1.0)
print("tiny:", r[:3], "exact↓", down(e[0][0]), down(e[0][1]), "nearest", n_[0])
r = D.mir_row([1.9, 2.25], [1.0], 3.75, 1.0); print("worked:", r[:3])
