#!/usr/bin/env python3
"""Exact judge of a node LP: reads the MPS file with every number as the fraction its decimals
say, takes the basis HiGHS ended with, solves the basis system in fractions, and decides in exact
arithmetic whether that basis is primal and dual feasible. If it is, its value is the optimum of
the LP as written, and no number below it is a bound. Usage: certify.py model.mps basis.bas"""
import sys
from fractions import Fraction as F

def read_mps(path):
    sec = None; rows = []; kind = {}; obj = None; cols = []; A = {}; c = {}; rhs = {}; rng = {}; lo = {}; up = {}
    for line in open(path):
        if not line.strip() or line.startswith('*'): continue
        if not line[0].isspace():
            sec = line.split()[0]; continue
        t = line.split()
        if sec == 'ROWS':
            if t[0] == 'N': obj = t[1]
            else: rows.append(t[1]); kind[t[1]] = t[0]
        elif sec == 'COLUMNS':
            j = t[0]
            if j not in A: A[j] = {}; cols.append(j)
            for r, v in zip(t[1::2], t[2::2]):
                if r == obj: c[j] = F(v)
                else: A[j][r] = F(v)
        elif sec == 'RHS':
            for r, v in zip(t[1::2], t[2::2]): rhs[r] = F(v)
        elif sec == 'RANGES':
            for r, v in zip(t[1::2], t[2::2]): rng[r] = F(v)
        elif sec == 'BOUNDS':
            b, j = t[0], t[2]
            v = F(t[3]) if len(t) > 3 else None
            if b == 'UP': up[j] = v
            elif b == 'LO': lo[j] = v
            elif b == 'FX': lo[j] = v; up[j] = v
            elif b == 'FR': lo[j] = None; up[j] = None; lo[j + '#free'] = 1
            elif b == 'MI': lo[j + '#free'] = 1
            elif b == 'PL': up[j] = None
            else: raise SystemExit('bound kind ' + b)
    xl = {}; xu = {}
    for j in cols:
        xl[j] = None if (j + '#free') in lo else lo.get(j, F(0))
        xu[j] = up.get(j, None)
        if j in up and up[j] is not None and up[j] < 0 and j not in lo: raise SystemExit('negative upper bound without a lower one')
    rl = {}; ru = {}
    for r in rows:
        b = rhs.get(r, F(0)); k = kind[r]
        if k == 'G': rl[r], ru[r] = b, (b + abs(rng[r]) if r in rng else None)
        elif k == 'L': rl[r], ru[r] = (b - abs(rng[r]) if r in rng else None), b
        else:
            R = rng.get(r, F(0))
            rl[r], ru[r] = (b, b + R) if R >= 0 else (b + R, b)
    return rows, cols, A, c, xl, xu, rl, ru, -rhs.get(obj, F(0))

def read_basis(path):
    st = {}; lines = [l.split() for l in open(path) if l.strip()]
    for t in lines:
        if len(t) == 2 and t[1].lstrip('-').isdigit() and not t[0].startswith('#'): st[t[0]] = int(t[1])
    return st

def solve(M, b):
    n = len(M); M = [row[:] + [bb] for row, bb in zip(M, b)]
    for i in range(n):
        p = next((r for r in range(i, n) if M[r][i] != 0), None)
        if p is None: return None
        M[i], M[p] = M[p], M[i]
        inv = 1 / M[i][i]
        M[i] = [v * inv for v in M[i]]
        for r in range(n):
            if r != i and M[r][i] != 0:
                f = M[r][i]
                M[r] = [a - f * bb for a, bb in zip(M[r], M[i])]
    return [M[i][n] for i in range(n)]

rows, cols, A, c, xl, xu, rl, ru, c0 = read_mps(sys.argv[1])
st = read_basis(sys.argv[2])
# HiGHS: 0 at lower, 1 basic, 2 at upper, 3 zero (free nonbasic), 4 nonbasic
x = {}
basic_cols = [j for j in cols if st[j] == 1]
for j in cols:
    if st[j] == 0: x[j] = xl[j]
    elif st[j] == 2: x[j] = xu[j]
    elif st[j] == 3: x[j] = F(0)
    elif st[j] == 4: x[j] = xl[j] if xl[j] is not None else xu[j]
tight = [(r, rl[r] if st[r] == 0 else ru[r] if st[r] == 2 else (rl[r] if rl[r] is not None else ru[r])) for r in rows if st[r] != 1]
print(f'{len(rows)} rows, {len(cols)} columns; basic columns {len(basic_cols)}, rows at a side {len(tight)}')
if len(basic_cols) != len(tight): raise SystemExit('the basis is not square')
M = [[A[j].get(r, F(0)) for j in basic_cols] for r, _ in tight]
b = [side - sum(A[j].get(r, F(0)) * x[j] for j in cols if st[j] != 1) for r, side in tight]
xb = solve(M, b)
if xb is None: raise SystemExit('the basis matrix is singular in exact arithmetic')
for j, v in zip(basic_cols, xb): x[j] = v
worst_p = F(0); where = ''
for j in cols:
    for miss in ((xl[j] - x[j]) if xl[j] is not None else None, (x[j] - xu[j]) if xu[j] is not None else None):
        if miss is not None and miss > worst_p: worst_p, where = miss, 'column ' + j
act = {r: sum(A[j].get(r, F(0)) * x[j] for j in cols) for r in rows}
for r in rows:
    for miss in ((rl[r] - act[r]) if rl[r] is not None else None, (act[r] - ru[r]) if ru[r] is not None else None):
        if miss is not None and miss > worst_p: worst_p, where = miss, 'row ' + r
value = c0 + sum(c.get(j, F(0)) * x[j] for j in cols)
print(f'exact value of the basis HiGHS ended with: {float(value):.15g}')
print(f'exact primal miss: {float(worst_p):.3e} {where}' if worst_p > 0 else 'exactly primal feasible')
# duals: transpose system
Mt = [[A[j].get(r, F(0)) for r, _ in tight] for j in basic_cols]
y = solve(Mt, [c.get(j, F(0)) for j in basic_cols])
yd = {r: v for (r, _), v in zip(tight, y)}
worst_d = F(0); wd = ''
for j in cols:
    if st[j] == 1: continue
    d = c.get(j, F(0)) - sum(A[j].get(r, F(0)) * yd.get(r, F(0)) for r in A[j])
    fixed = xl[j] is not None and xu[j] is not None and xl[j] == xu[j]
    if fixed: continue
    at_lower = st[j] == 0 or (st[j] == 4 and xl[j] is not None)
    bad = (-d if at_lower else d) if st[j] != 3 else abs(d)
    if xl[j] is None and xu[j] is None: bad = abs(d)
    if bad > worst_d: worst_d, wd = bad, 'column ' + j
for r, side in tight:
    if rl[r] is not None and ru[r] is not None and rl[r] == ru[r]: continue
    at_lower = st[r] == 0 or (st[r] != 2 and rl[r] is not None)
    bad = -yd[r] if at_lower else yd[r]
    if bad > worst_d: worst_d, wd = bad, 'row ' + r
print(f'exact dual miss: {float(worst_d):.3e} {wd}' if worst_d > 0 else 'exactly dual feasible')
print('largest multiplier:', f'{float(max(abs(v) for v in y)):.3e}')
if worst_p == 0 and worst_d == 0: print(f'PROVED: the optimum of the LP as written is {float(value):.15g} exactly ({value.numerator.bit_length()} bits over {value.denominator.bit_length()})')
elif worst_p == 0: print(f'PROVED: a point of the LP as written is worth {float(value):.15g}; no bound above it is a bound')
