#!/usr/bin/env python3
"""The session's own check of a node LP's optimum, 2026-12-24. The certificate (a point x and row multipliers y) is
taken from the agent's exact simplex; nothing of that solver is trusted: the model file is read again here, x is
checked against every bound and row, and y gives a lower bound by weak duality, all in fractions (every number of
the file is the double it parses to). Where the two values are equal, that value is the optimum."""
import sys
from fractions import Fraction as F
AG = sys.argv[1]
sys.path.insert(0, AG)
import exactlp

def read(path):
    sec = None; kinds = {}; rows = []; obj = None; cols = []; A = {}; c = {}; rhs = {}; rng = {}; lo = {}; up = {}
    for line in open(path):
        if not line.strip() or line[0] == '*': continue
        if line[0] not in ' \t':
            sec = line.split()[0]
            assert sec in ('NAME', 'ROWS', 'COLUMNS', 'RHS', 'RANGES', 'BOUNDS', 'ENDATA'), sec
            continue
        t = line.split()
        if sec == 'ROWS':
            if t[0] == 'N' and obj is None: obj = t[1]
            else: kinds[t[1]] = t[0]; rows.append(t[1])
        elif sec == 'COLUMNS':
            assert 'MARKER' not in line
            j = t[0]
            if j not in A: A[j] = {}; cols.append(j); lo[j] = F(0); up[j] = None
            for r, v in zip(t[1::2], t[2::2]):
                if r == obj: c[j] = F(float(v))
                else: A[j][r] = F(float(v))
        elif sec == 'RHS':
            for r, v in zip(t[1::2], t[2::2]): rhs[r] = float(v)
        elif sec == 'RANGES':
            for r, v in zip(t[1::2], t[2::2]): rng[r] = float(v)
        elif sec == 'BOUNDS':
            k, j = t[0], t[2]; v = float(t[3]) if len(t) > 3 else None
            if k == 'UP':
                assert not (v < 0 and lo[j] == 0), 'UP below zero'
                up[j] = F(v)
            elif k == 'LO': lo[j] = F(v)
            elif k == 'FX': lo[j] = up[j] = F(v)
            elif k == 'FR': lo[j] = up[j] = None
            elif k == 'MI': lo[j] = None
            elif k == 'PL': up[j] = None
            else: raise SystemExit('bound kind ' + k)
    rl = {}; ru = {}
    for r in rows:
        b = rhs.get(r, 0.0); k = kinds[r]
        if k == 'N': rl[r] = ru[r] = None
        elif k == 'G': rl[r] = F(b); ru[r] = F(b + abs(rng[r])) if r in rng else None
        elif k == 'L': ru[r] = F(b); rl[r] = F(b - abs(rng[r])) if r in rng else None
        elif k == 'E':
            R = rng.get(r, 0.0)
            rl[r], ru[r] = (F(b), F(b + R)) if R >= 0 else (F(b + R), F(b))
        else: raise SystemExit('row kind ' + k)
    return rows, cols, A, c, F(-rhs.get(obj, 0.0)), lo, up, rl, ru

for path in sys.argv[2:]:
    handed = float(path.rsplit('_', 1)[1][:-4])
    rows, cols, A, c, c0, lo, up, rl, ru = read(path)
    lp = exactlp.read_mps(path)
    t = exactlp.optimum(lp, None)
    assert t.flip_to_dual(), 'no dual feasible start'
    status = t.dual(log=lambda *a: None)
    assert status == 'optimal', status
    x = t.point(); y = t.duals()
    # the point, against the file as read here
    for j in cols:
        assert (lo[j] is None or x[j] >= lo[j]) and (up[j] is None or x[j] <= up[j]), ('bound', j)
    for r in rows:
        a = sum(A[j].get(r, 0) * x[j] for j in cols)
        assert (rl[r] is None or a >= rl[r]) and (ru[r] is None or a <= ru[r]), ('row', r)
    value = c0 + sum(c.get(j, 0) * x[j] for j in cols)
    # the multipliers: a lower bound of every point of the file as read here
    bound = c0
    for r in rows:
        if y[r] > 0: assert rl[r] is not None, ('free below', r); bound += y[r] * rl[r]
        elif y[r] < 0: assert ru[r] is not None, ('free above', r); bound += y[r] * ru[r]
    for j in cols:
        d = c.get(j, 0) - sum(A[j][r] * y[r] for r in A[j])
        if d > 0: assert lo[j] is not None, ('no lower', j); bound += d * lo[j]
        elif d < 0: assert up[j] is not None, ('no upper', j); bound += d * up[j]
    assert bound == value, 'the certificate does not close'
    below = value - F(handed)
    print(f'{path.rsplit("/", 1)[1][:44]}: {len(rows)} rows, {len(cols)} columns; exact optimum {float(value):.17g} (point and multipliers agree exactly); '
          f'handed over {handed!r}: {"BELOW by" if below >= 0 else "ABOVE BY"} {float(abs(below)):.3g}; largest |y| {float(max(abs(v) for v in y.values())):.3g}')
