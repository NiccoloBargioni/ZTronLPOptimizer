#!/usr/bin/env python3
"""Exact check of the finished cuts of the closing review of CUT-06 (own program, not the
session's check_final.py).  For every cut `sum a_j x_j >= lower`:
  1. rays: min a.d over the recession cone of the LP relaxation within the bounds handed in,
     cut to the box [-1, 1]^n, by an exact simplex in Fractions: must be 0;
  2. points: for sampled integer assignments, min a.x over the continuous columns, exactly,
     subject to the rows and the bounds handed in: must be >= lower (an unbounded LP is a
     violation).
Usage: check06.py dump.jsonl [processes]"""
import json, random, struct, sys
from fractions import Fraction as F
from itertools import product
from math import floor, ceil, isinf, lcm
from multiprocessing import Pool
from collections import Counter

import os
SELFTEST = os.environ.get('C6_SELFTEST', '')

def dbl(h):
    return struct.unpack('>d', bytes.fromhex(h.zfill(16)))[0]

def fr(v):
    return None if isinf(v) else F(v)

class Simplex:
    """min c.y s.t. A y = b, y >= 0, exact, Bland's rule.  After __init__ `feasible` says
    whether a point exists; minimize(c) returns ('opt', value, y) or ('unb', ray)."""
    def __init__(self, A, b, n):
        m = len(A)
        self.n = n
        T = []
        for i in range(m):
            row = list(A[i]) + [F(0)] * m + [b[i]]
            if row[-1] < 0:
                row = [-v for v in row]
            row[n + i] = F(1)
            T.append(row)
        self.T = T
        self.basis = [n + i for i in range(m)]
        cost = [F(0)] * n + [F(1)] * m
        status = self._run(self.T, self.basis, cost, n + m)
        value = sum((self.T[i][-1] for i in range(m) if self.basis[i] >= n), F(0))
        self.feasible = status == 'opt' and value == 0
        if not self.feasible:
            return
        # Artificials out of the basis; a row that cannot lose its artificial is redundant.
        keep = []
        for i in range(m):
            if self.basis[i] >= n:
                col = next((j for j in range(n) if self.T[i][j] != 0), None)
                if col is None:
                    continue
                self._pivot(self.T, self.basis, i, col)
            keep.append(i)
        self.T = [self.T[i][:n] + [self.T[i][-1]] for i in keep]
        self.basis = [self.basis[i] for i in keep]

    @staticmethod
    def _pivot(T, basis, r, c):
        p = T[r][c]
        if p != 1:
            T[r] = [v / p for v in T[r]]
        pr = T[r]
        for i in range(len(T)):
            if i != r:
                f = T[i][c]
                if f != 0:
                    ti = T[i]
                    T[i] = [a - f * b for a, b in zip(ti, pr)]
        basis[r] = c

    def _run(self, T, basis, cost, ncols):
        m = len(T)
        while True:
            inb = set(basis)
            enter = None
            for j in range(ncols):
                if j in inb:
                    continue
                r = cost[j] - sum((cost[basis[i]] * T[i][j] for i in range(m) if T[i][j] != 0 and cost[basis[i]] != 0), F(0))
                if r < 0:
                    enter = j
                    break
            if enter is None:
                return 'opt'
            best = None
            for i in range(m):
                if T[i][enter] > 0:
                    ratio = T[i][-1] / T[i][enter]
                    if best is None or ratio < best[0] or (ratio == best[0] and basis[i] < basis[best[1]]):
                        best = (ratio, i)
            if best is None:
                self.ray_column = enter
                return 'unb'
            self._pivot(T, basis, best[1], enter)

    def minimize(self, c):
        T = [row[:] for row in self.T]
        basis = self.basis[:]
        status = self._run(T, basis, c, self.n)
        if status == 'unb':
            ray = [F(0)] * self.n
            ray[self.ray_column] = F(1)
            for i in range(len(T)):
                ray[basis[i]] = -T[i][self.ray_column]
            y = [F(0)] * self.n
            for i in range(len(T)):
                y[basis[i]] = T[i][-1]
            return ('unb', ray, y)
        y = [F(0)] * self.n
        for i in range(len(T)):
            y[basis[i]] = T[i][-1]
        return ('opt', sum((c[j] * y[j] for j in range(self.n) if c[j] != 0), F(0)), y)

class Region:
    """The points of the problem within bounds (bl, bu) with the columns of `fixed` fixed."""
    def __init__(self, A, rl, ru, bl, bu, fixed):
        n = len(bl)
        self.n = n
        self.fixed = fixed
        self.expr = {}          # column -> (constant, {y: coefficient})
        ny = 0
        extra = []              # rows y + s = range
        for j in range(n):
            if j in fixed:
                continue
            lo, up = bl[j], bu[j]
            if lo is not None:
                self.expr[j] = (lo, {ny: F(1)})
                if up is not None:
                    extra.append((ny, up - lo))
                ny += 1
            elif up is not None:
                self.expr[j] = (up, {ny: F(-1)})
                ny += 1
            else:
                self.expr[j] = (F(0), {ny: F(1), ny + 1: F(-1)})
                ny += 2
        rows = []               # (coefficients over y, sense, rhs)
        self.ok = True
        for i in range(len(A)):
            const = F(0)
            coef = {}
            for j in range(n):
                a = A[i][j]
                if a == 0:
                    continue
                if j in fixed:
                    const += a * fixed[j]
                else:
                    c0, terms = self.expr[j]
                    const += a * c0
                    for y, v in terms.items():
                        coef[y] = coef.get(y, F(0)) + a * v
            lo, up = rl[i], ru[i]
            if not coef:
                if (lo is not None and const < lo) or (up is not None and const > up):
                    self.ok = False
                continue
            if lo is not None and up is not None and lo == up:
                rows.append((coef, 0, lo - const))
            else:
                if lo is not None:
                    rows.append((coef, -1, lo - const))
                if up is not None:
                    rows.append((coef, 1, up - const))
        for y, rng in extra:
            if rng < 0:
                self.ok = False
            rows.append(({y: F(1)}, 1, rng))
        for j, v in fixed.items():
            if (bl[j] is not None and v < bl[j]) or (bu[j] is not None and v > bu[j]):
                self.ok = False
        if not self.ok:
            return
        nslack = sum(1 for r in rows if r[1] != 0)
        total = ny + nslack
        Am, b = [], []
        s = ny
        for coef, sense, rhs in rows:
            row = [F(0)] * total
            for y, v in coef.items():
                row[y] = v
            if sense != 0:
                row[s] = F(sense)
                s += 1
            Am.append(row)
            b.append(rhs)
        self.total = total
        self.lp = Simplex(Am, b, total)
        self.ok = self.lp.feasible

    def point(self, y):
        x = [F(0)] * self.n
        for j in range(self.n):
            if j in self.fixed:
                x[j] = self.fixed[j]
            else:
                c0, terms = self.expr[j]
                x[j] = c0 + sum((v * y[k] for k, v in terms.items()), F(0))
        return x

    def minimum(self, cut):
        """min of the cut's left side over the region: ('opt', value, x) or ('unb', x, d)."""
        const = F(0)
        c = [F(0)] * self.total
        for j, a in cut.items():
            if j in self.fixed:
                const += a * self.fixed[j]
            else:
                c0, terms = self.expr[j]
                const += a * c0
                for y, v in terms.items():
                    c[y] += a * v
        res = self.lp.minimize(c)
        if res[0] == 'opt':
            return ('opt', res[1] + const, self.point(res[2]))
        base = self.point(res[2])
        zero = Region.__new__(Region)
        d = [F(0)] * self.n
        for j in range(self.n):
            if j not in self.fixed:
                _, terms = self.expr[j]
                d[j] = sum((v * res[1][k] for k, v in terms.items()), F(0))
        return ('unb', base, d)

def recession_minimum(A, rl, ru, bl, bu, cut):
    """min cut.d over the recession cone within the box: (value, d)."""
    n = len(bl)
    expr = {}
    ny = 0
    for j in range(n):
        lo, up = bl[j], bu[j]
        if lo is not None and up is not None:
            continue
        if lo is not None:
            expr[j] = {ny: F(1)}; ny += 1
        elif up is not None:
            expr[j] = {ny: F(-1)}; ny += 1
        else:
            expr[j] = {ny: F(1), ny + 1: F(-1)}; ny += 2
    if ny == 0:
        return F(0), [F(0)] * n
    rows = []
    for i in range(len(A)):
        coef = {}
        for j in range(n):
            if A[i][j] != 0 and j in expr:
                for y, v in expr[j].items():
                    coef[y] = coef.get(y, F(0)) + A[i][j] * v
        if not coef:
            continue
        lo, up = rl[i], ru[i]
        if lo is not None and up is not None:
            rows.append((coef, 0))
        elif lo is not None:
            rows.append((coef, -1))
        elif up is not None:
            rows.append((coef, 1))
    for y in range(ny):
        rows.append(({y: F(1)}, 2))
    nslack = sum(1 for r in rows if r[1] != 0)
    total = ny + nslack
    Am, b = [], []
    s = ny
    for coef, sense in rows:
        row = [F(0)] * total
        for y, v in coef.items():
            row[y] = v
        if sense != 0:
            row[s] = F(1 if sense == 2 else sense)
            s += 1
        Am.append(row)
        b.append(F(1) if sense == 2 else F(0))
    lp = Simplex(Am, b, total)
    c = [F(0)] * total
    for j, a in cut.items():
        if j in expr:
            for y, v in expr[j].items():
                c[y] += a * v
    res = lp.minimize(c)
    assert res[0] == 'opt'
    d = [F(0)] * n
    for j in expr:
        d[j] = sum((v * res[2][k] for k, v in expr[j].items()), F(0))
    return res[1], d

def check_problem(line):
    p = json.loads(line)
    n, m = p['n'], p['m']
    rnd = random.Random(p['id'] * 7919 + 13)
    A = [[F(dbl(h)) for h in row] for row in p['A']]
    rl = [fr(dbl(h)) for h in p['rl']]
    ru = [fr(dbl(h)) for h in p['ru']]
    isint = [v == '1' or v == 1 for v in p['int']]
    ints = [j for j in range(n) if isint[j]]
    z = [dbl(h) for h in p['z']]
    out = {'id': p['id'], 'shape': p['shape'], 'cuts': 0, 'pairs': 0, 'rays': 0, 'violations': [], 'stats': Counter(),
           'viol': [], 'refused': []}
    regions = {}
    for case in p['cases']:
        blf = [dbl(h) for h in case['bl']]
        buf = [dbl(h) for h in case['bu']]
        bl = [fr(v) for v in blf]
        bu = [fr(v) for v in buf]
        x = [dbl(h) for h in case['x']]
        key = (tuple(case['bl']), tuple(case['bu']))
        cuts = []
        for c in case['cuts']:
            tag = f"{case['kind']}|off={'0' if case['off'] == 0 else 'yes'}"
            if c['row'] != 'ok':
                out['stats'][f"row refused|{c['row'].split('(')[0]}"] += 1
                continue
            out['stats'][f"row accepted|{tag}"] += 1
            if 'refusal' in c:
                out['stats'][f"cut refused|{tag}|{c['refusal'].split('(')[0]}"] += 1
                out['refused'].append((p['id'], p['shape'], case['kind'], case['off'], c['col'], c['refusal']))
                continue
            out['stats'][f"cut|{tag}"] += 1
            cut = {j: F(dbl(h)) for j, h in zip(c['cols'], c['coef'])}
            lower = F(dbl(c['lower']))
            if SELFTEST == 'rhs':
                lower += F(1, 10**6) * (1 + abs(lower))
            elif SELFTEST == 'free':
                for j in cut:
                    if bl[j] is None and bu[j] is None:
                        cut[j] *= 1 + F(1, int(os.environ.get("C6_EPS_INV", "1000000000000")))
            cuts.append((c['col'], cut, lower))
            if case['off'] == 0:
                out['viol'].append((case['kind'], dbl(c['viol'])))
        if not cuts:
            continue
        # Integer assignments.
        def clip(j, v):
            if bl[j] is not None and v < bl[j]: v = ceil(bl[j])
            if bu[j] is not None and v > bu[j]: v = floor(bu[j])
            return int(v)
        assignments = set()
        if ints:
            assignments.add(tuple(clip(j, int(z[j])) for j in ints))
            fc = [sorted({floor(x[j]), ceil(x[j])}) for j in ints]
            combos = list(product(*fc))
            rnd.shuffle(combos)
            for combo in combos[:6]:
                assignments.add(tuple(clip(j, v) for j, v in zip(ints, combo)))
            for _ in range(24):
                assignments.add(tuple(clip(j, int(z[j]) + rnd.randint(-2, 2)) for j in ints))
            for _ in range(16):
                assignments.add(tuple(clip(j, round(x[j]) + rnd.randint(-1, 1)) for j in ints))
            for _ in range(8):
                assignments.add(tuple(clip(j, round(x[j]) + rnd.randint(-4, 4)) for j in ints))
            for _ in range(6):
                assignments.add(tuple(clip(j, int(z[j]) + rnd.choice([0, 0, 1, -1]) * 10 ** rnd.randint(1, 12)) for j in ints))
        else:
            assignments.add(())
        feasible_base = None
        for assignment in sorted(assignments):
            rk = (key, assignment)
            if rk not in regions:
                regions[rk] = Region(A, rl, ru, bl, bu, dict(zip(ints, (F(v) for v in assignment))))
            region = regions[rk]
            if not region.ok:
                continue
            for col, cut, lower in cuts:
                res = region.minimum(cut)
                out['pairs'] += 1
                if res[0] == 'unb':
                    out['violations'].append({'id': p['id'], 'kind': case['kind'], 'off': case['off'], 'col': col,
                                              'what': 'unbounded below with the integers fixed', 'point': [str(v) for v in res[1]],
                                              'ray': [str(v) for v in res[2]]})
                elif res[1] < lower:
                    out['violations'].append({'id': p['id'], 'kind': case['kind'], 'off': case['off'], 'col': col,
                                              'what': 'point', 'point': [str(v) for v in res[2]], 'left': str(res[1]),
                                              'lower': str(lower), 'by': float(lower - res[1])})
                if feasible_base is None and res[0] == 'opt':
                    feasible_base = res[2]
        for col, cut, lower in cuts:
            out['cuts'] += 1
            value, d = recession_minimum(A, rl, ru, bl, bu, cut)
            out['rays'] += 1
            if value < 0:
                v = {'id': p['id'], 'kind': case['kind'], 'off': case['off'], 'col': col, 'what': 'ray',
                     'ray': [str(t) for t in d], 'slope': float(value)}
                if feasible_base is not None:
                    den = 1
                    for j in ints:
                        den = lcm(den, d[j].denominator)
                    left0 = sum((cut[j] * feasible_base[j] for j in cut), F(0))
                    slope = value * den
                    t = int((left0 - lower) / (-slope)) + 2
                    far = [feasible_base[j] + t * den * d[j] for j in range(n)]
                    v['point'] = [str(q) for q in far]
                    v['by'] = float(lower - sum((cut[j] * far[j] for j in cut), F(0)))
                else:
                    v['point'] = None
                out['violations'].append(v)
    return out

def main():
    path = sys.argv[1]
    procs = int(sys.argv[2]) if len(sys.argv) > 2 else 8
    lines = open(path).read().splitlines()
    total = Counter()
    stats = Counter()
    violations, viol, refused = [], [], []
    shapes = Counter()
    with Pool(procs) as pool:
        for out in pool.imap_unordered(check_problem, lines, chunksize=8):
            total['problems'] += 1
            total['cuts'] += out['cuts']
            total['pairs'] += out['pairs']
            total['rays'] += out['rays']
            stats.update(out['stats'])
            violations.extend(out['violations'])
            viol.extend(out['viol'])
            refused.extend(out['refused'])
    print('TOTAL', dict(total))
    for k in sorted(stats):
        print('  ', k, stats[k])
    for kind in ('simplex', 'random', 'node'):
        vs = sorted(v for k, v in viol if k == kind)
        if vs:
            print(f'violation at the LP point, {kind}, exact solve: n={len(vs)} >0.99: {sum(v > 0.99 for v in vs)} >0.5: {sum(v > 0.5 for v in vs)} >0: {sum(v > 0 for v in vs)} <=0: {sum(v <= 0 for v in vs)} median {vs[len(vs) // 2]:.6g} min {vs[0]:.6g}')
    print('VIOLATIONS', len(violations))
    for v in violations[:40]:
        print('  ', json.dumps(v)[:900])
    with open(path + '.refused.json', 'w') as f:
        json.dump(refused, f)
    with open(path + '.violations.json', 'w') as f:
        json.dump(violations, f)

if __name__ == '__main__':
    main()
