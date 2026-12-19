import sys, random
sys.path.insert(0, '/private/tmp/claude-501/s/600476338267/scratchpad/review/group/scratch')
from mir import *
from fractions import Fraction as F
rng = random.Random(7)
def rd(lo=-300, hi=300):
    m = rng.choice([rng.random() + 0.5, rng.randint(1, 99) / 10, 1.0, 1 / 3, 0.1])
    return m * 2.0 ** rng.randint(lo, hi) if rng.random() < 0.3 else m * 10.0 ** rng.uniform(-6, 6)
def Gex(n, g, f): return F(n) + (0 if g <= f else (g - f) / (1 - f))
bad = rows = 0
for it in range(60000):
    delta = abs(rd()); b = rd() * rng.choice([1, -1])
    if rng.random() < 0.5:
        # make the fraction land in the window often
        delta = rng.choice([1.0, 0.1, 0.3, 2.0, 7.0, 1e-3, 1 / 3]); b = (rng.randint(-50, 50) + rng.random()) * delta
    its = [[i, rd(-40, 40) * rng.choice([1, -1]) if rng.random() < 0.5 else (rng.randint(-30, 30) + rng.choice([0.0, 0.5, rng.random()])) * delta, False, inf] for i in range(3)]
    sts = [[5, abs(rd(-40, 40)), ('L',)]]
    r = (its, sts, b)
    m = mir_row(r, delta)
    if m is None: continue
    rows += 1
    D = F(delta)
    beta = qup_signed(b, delta); k = fl(beta); f = F(sum_upward(beta, -k))
    ok = F(b) / D <= F(k) + f and 0 <= f < 1 and m[2] == k
    for p, t in enumerate(its):
        ratio = qdown_signed(t[1], delta); n = fl(ratio); g = F(-sum_upward(n, -ratio))
        ok = ok and F(n) + g <= F(t[1]) / D and 0 <= g < 1 and F(m[0][p][1]) <= Gex(n, g, f)
        # and against the formula on the exact numbers of the row: the stored coefficient is not above it
        a = F(t[1]) / D; fb = F(b) / D - (F(b) / D).__floor__(); fa = a - a.__floor__()
        if (F(b) / D).__floor__() == k:
            ok = ok and F(m[0][p][1]) <= a.__floor__() + (max(0, fa - fb) / (1 - fb))
    for q, t in enumerate(sts):
        ok = ok and F(m[1][q][1]) >= F(t[1]) / D / (1 - f)
    if not ok:
        bad += 1; print('BAD', r, delta, m)
print('mirRow: rows', rows, 'bad', bad)
# the accounting: stored upward not below, stored downward not above
bad = n = 0
for it in range(40000):
    start = rd(-60, 60) * rng.choice([1, -1, 0])
    acc = Acc(start); ex = F(start)
    for _ in range(rng.randint(1, 5)):
        x = rd(-60, 60) * rng.choice([1, -1]); y = rd(-60, 60) * rng.choice([1, -1])
        if rng.random() < 0.3 and ex != 0:
            y = rng.choice([1.0, 3.0, 0.1]); x = -float(ex / F(y))   # cancel
        acc.add_product(x, y); ex += F(x) * F(y)
    u = acc.stored_upward()
    acc2 = Acc(acc.h); acc2.l, acc2.e = acc.l, acc.e
    d = acc2.stored_downward()
    if u is None or d is None: continue
    n += 1
    if F(u) < ex or F(d) > ex: bad += 1; print('BAD acc', u, d, float(ex))
print('accounting: sums', n, 'bad', bad)
# the test's number
ex = F(-0.1) * F(0.1) + F(-0.4) * F(0.6)
print('binary test: exact sum + 0.25 =', float(ex + F(1, 4)), ' nextDown(-0.25)+0.25 =', down(-0.25) + 0.25)
# a binary reached by one product only
lp = dict(xl=[0, 0, 0], xu=[inf, inf, 1], int=[False, False, True])
c = cut_of(([], [[0, 0.1, ('V', 2, 0.1)]], 1.0), lp)
print('one product on the binary:', c, 'exact -0.1*0.1 =', float(F(-0.1) * F(0.1)), 'equal:', F(c[1][1]) == F(-0.1) * F(0.1), 'fl(-0.1*0.1) =', -0.1 * 0.1)
lp2 = dict(xl=[0, 0, -1], xu=[inf, inf, 1], int=[False, False, True])
print('same with the binary column at xl = -1:', cut_of(([], [[0, 0.1, ('V', 2, 0.1)]], 1.0), lp2))
# the pass's doc example
r = ([[0, 1.0, False, 3.0], [1, 2.0, False, 3.0]], [], 4.5)
pt = ([2.25, 1.0], [])
for d in (1.0, 2.0):
    m = mir_row(r, d); print(' as it is, delta', d, m, efficacy(m, pt) if m else None)
t = complemented(r, 0, pt)
for d in (1.0, 2.0):
    m = mir_row(t[0], d); print(' x1 turned, delta', d, m, efficacy(m, t[1]) if m else None)
print(' pass:', complementation_pass(r, pt)[2])
