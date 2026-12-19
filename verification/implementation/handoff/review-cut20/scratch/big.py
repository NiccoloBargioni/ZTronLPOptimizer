import sys, random
sys.path.insert(0, '/private/tmp/claude-501/s/600476338267/scratchpad/review/group/scratch')
from mir import *
from fractions import Fraction as F
rng = random.Random(3)
cuts = bad = turned = 0
for it in range(20000):
    L, U = rng.choice([(0.0, 2.0**53 - 1), (-1.0, 2.0**53), (-2.0**52, 2.0**52 - 1), (2.0**53 - 4, 2.0**53 + 4), (-3.0, 2.0**53 - 5), (1e15, 1e15 + 7)])
    lp = dict(xl=[L, 0.0, 0.0], xu=[U, 1.0, 5.0], int=[True, True, False])
    a = rng.choice([0.1, 0.3, 1.0, 1.5, 2.25, 1e-9, 7.0]) * rng.choice([1, -1]); c = rng.choice([0.5, 1.9, -0.7, 3.0, 1e6]); d = rng.choice([-1.0, 1.0, 0.25, -3.5])
    near = rng.choice([L, U])
    off = rng.choice([0.5, 1.5, 2.25, 0.0, 3.75]) * (1 if near == L else -1)
    xs = near + off; ys = rng.random(); ts = rng.choice([0.0, 5.0, 2.0])
    x = [xs, ys, ts]
    rhs = a * xs + c * ys + d * ts + rng.choice([0.0, 0.0, 0.3, -0.2])
    base = ([0, 1, 2], [a, c, d], rhs)
    tr = {}
    cut = mir_cut(base, x, lp, {}, tr)
    if cut is None: continue
    cuts += 1
    if any(t[0] == 0 and t[2] != tr['relaxed'][0][i][2] for i, t in enumerate(tr['passed'][0][0])): turned += 1
    A = {j: F(v) for j, v in zip(*base[:2])}; C = {j: F(v) for j, v in zip(cut[0], cut[1])}
    Li, Ui = int(L), int(U)
    for xv in list(range(Li, Li + 6)) + list(range(Ui - 5, Ui + 1)):
        for yv in (0, 1):
            # the continuous column at its bounds and where the base is tight
            cand = [F(0), F(5)]
            tt = (F(rhs) - A[0] * xv - A[1] * yv) / A[2]
            if 0 <= tt <= 5: cand.append(tt)
            for tv in cand:
                p = {0: F(xv), 1: F(yv), 2: tv}
                if sum(A[j] * p[j] for j in p) > F(rhs): continue
                if sum(C.get(j, 0) * p[j] for j in p) > F(cut[2]):
                    bad += 1; print('INVALID', lp, base, x, cut, p)
print('cuts', cuts, 'with the wide column turned by the pass', turned, 'invalid', bad)
