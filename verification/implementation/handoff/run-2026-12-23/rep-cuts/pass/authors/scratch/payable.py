"""For every refused row: can ANY combination of sides of the rows make its free columns exact (and bring to 0 those
below the floor)?  Exact: a linear program for the largest support, then a rank test."""
import json, math, struct, sys, importlib.util
from fractions import Fraction as Fr
from collections import Counter
spec = importlib.util.spec_from_file_location('check06', sys.argv[2]); ck = importlib.util.module_from_spec(spec); spec.loader.exec_module(ck)
dbl = ck.dbl
def solve_range(vectors, targets):
    """whether every target is in the span of the vectors"""
    basis = []
    def reduce(v):
        v = v[:]
        for piv, b in basis:
            if v[piv] != 0:
                f = v[piv] / b[piv]; v = [a - f * c for a, c in zip(v, b)]
        return v
    for v in vectors:
        r = reduce(v)
        piv = next((i for i, a in enumerate(r) if a != 0), None)
        if piv is not None: basis.append((piv, r))
    return all(all(a == 0 for a in reduce(t)) for t in targets)
def payable(c, E, A, lb, ub, free, n, m, floor, allowed):
    F = [k for k in range(n) if free[k] and any(A[i][k] != 0 for i in allowed)]
    if any(free[k] and E[k] != 0 and k not in F for k in range(n)): return False
    Z = [k for k in F if abs(c[k]) + E[k] < floor]
    rows = [i for i in allowed if (math.isfinite(lb[i]) or math.isfinite(ub[i])) and any(A[i][k] != 0 for k in F)]
    two = [i for i in rows if math.isfinite(lb[i]) and math.isfinite(ub[i])]
    one = [i for i in rows if i not in two]
    # max sum u_i: T_Z lam = 0, lam = p - q for two-sided, lam = s (u + v) for one-sided, u <= 1
    cols = []
    for i in two:
        cols.append(([Fr(A[i][k]) for k in Z], None, 0)); cols.append(([-Fr(A[i][k]) for k in Z], None, 0))
    for r, i in enumerate(one):
        s = 1 if math.isfinite(lb[i]) else -1
        cols.append(([s * Fr(A[i][k]) for k in Z], r, -1)); cols.append(([s * Fr(A[i][k]) for k in Z], None, 0))
    for r in range(len(one)): cols.append(([Fr(0)] * len(Z), r, 0))
    if one:
        M = [[cc[0][z] for cc in cols] for z in range(len(Z))] + [[Fr(1) if cc[1] == r else Fr(0) for cc in cols] for r in range(len(one))]
        b = [Fr(0)] * len(Z) + [Fr(1)] * len(one)
        lp = ck.Simplex(M, b, len(cols)); res = lp.minimize([Fr(cc[2]) for cc in cols]); assert res[0] == 'opt'
        y = res[2]; support = [i for r, i in enumerate(one) if y[2 * len(two) + 2 * r] + y[2 * len(two) + 2 * r + 1] > 0]
    else: support = []
    use = two + support
    vec = [[Fr(A[i][k]) for k in F] for i in use]
    return solve_range(vec, [[Fr(1) if q == k else Fr(0) for q in F] for k in F if E[k] != 0])
tot, pay, payt = Counter(), Counter(), Counter(); res = {}
for line in open(sys.argv[1]):
    p = json.loads(line); n, m = p['n'], p['m']; A = None
    for ci, case in enumerate(p['cases']):
        for cut in case['cuts']:
            if cut['row'] != 'ok' or 'refusal' not in cut: continue
            kind = cut['refusal'].split('(')[0]; tag = f"{case['kind']}|{'exact' if case['off'] == 0 else 'off'}|{kind}"
            if A is None: A = [[dbl(h) for h in r] for r in p['A']]
            xl, xu = [dbl(h) for h in case['bl']], [dbl(h) for h in case['bu']]
            lb, ub = [dbl(h) for h in case['lb']], [dbl(h) for h in case['ub']]
            free = [a == -math.inf and b == math.inf for a, b in zip(xl, xu)]
            c, E = [dbl(h) for h in cut['raw']['c']], [dbl(h) for h in cut['raw']['e']]
            if not any(free[k] and E[k] != 0 for k in range(n)): continue
            floor = 2e-6 * max(abs(v) for v in c)
            tot[tag] += 1
            a = payable(c, E, A, lb, ub, free, n, m, floor, list(range(m)))
            t = payable(c, E, A, lb, ub, free, n, m, floor, [i for i in range(m) if case['status'][n + i] != 0])
            pay[tag] += a; payt[tag] += t; res[f"{p['id']}|{ci}|{cut['col']}"] = (tag, a, t)
for t in sorted(tot): print(t, 'with an error on a free column', tot[t], 'payable by some combination of all sides', pay[t], 'of tight rows', payt[t])
json.dump(res, open(sys.argv[1] + '.payable.json', 'w'))
