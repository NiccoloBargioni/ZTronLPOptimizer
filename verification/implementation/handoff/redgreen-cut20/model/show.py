import sys; sys.path.insert(0, '.')
from fractions import Fraction as F
from mir import *
import itertools, random

def show(name, ints, slacks, rhs, xbar, t):
    print("==", name, [(str(a), u if u is None else str(u)) for a, u in ints], [str(w) for w in slacks], "<=", rhs, "at", [str(x) for x in xbar], [str(x) for x in t])
    ds = divisors(ints, xbar)
    print("  divisors", [str(d) for d in ds])
    cands = list(ds)
    for d in cands:
        r = mir_row(ints, slacks, rhs, d)
        print("   d", d, None if r is None else ([str(g) for g in r[0]], [str(w) for w in r[1]], str(r[2]), "viol", str(violation(r, xbar, t)), "eff", round(efficacy(r, xbar, t), 6)))
    b = best(ints, slacks, rhs, xbar, t)
    if b:
        for k in (2, 4, 8):
            # halvings of the best among the list
            pass
    print("  best", None if b is None else ([str(g) for g in b[0][0]], [str(w) for w in b[0][1]], str(b[0][2]), "delta", str(b[1]), "eff", b[2]))
    return b

# search: two divisors, second one strictly better, both positive
random.seed(4)
vals = [F(n, 4) for n in range(-12, 13) if n != 0]
hits = 0
for _ in range(200000):
    a1, a2 = random.choice(vals), random.choice(vals)
    if abs(a1) == abs(a2): continue
    u1, u2 = random.choice([2, 3, 5]), random.choice([2, 3, 5])
    rhs = F(random.randint(-20, 40), 8)
    x1, x2 = F(random.randint(1, 8 * u1 - 1), 8), F(random.randint(1, 8 * u2 - 1), 8)
    if not x1 > x2: continue
    ints = [(a1, F(u1)), (a2, F(u2))]
    r1 = mir_row(ints, [], rhs, abs(a1)); r2 = mir_row(ints, [], rhs, abs(a2))
    if r1 is None or r2 is None: continue
    e1, e2 = efficacy(r1, [x1, x2], []), efficacy(r2, [x1, x2], [])
    if e2 > e1 > 0.02 and a1 > 0 and a2 > 0 and a1 * x1 + a2 * x2 <= rhs:
        b = best(ints, [], rhs, [x1, x2], [])
        if b[1] == abs(a2):
            hits += 1
            show("second wins", ints, [], rhs, [x1, x2], [])
            if hits == 3: break
