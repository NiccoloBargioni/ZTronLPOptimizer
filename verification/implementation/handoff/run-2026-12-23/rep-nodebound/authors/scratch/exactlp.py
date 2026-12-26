#!/usr/bin/env python3
"""Exact LP judge. Every number of the MPS file is read as the DOUBLE it parses to (what the
package holds) and then taken as the exact fraction that double is; no tolerance anywhere.

A bounded dual simplex in fractions, from a given exactly dual feasible basis (or a primal one from
a big-M free start), ends on a basis that is exactly primal and dual feasible: its value is
the optimum. The result is verified afterwards from the numbers alone (weak duality)."""
import sys
from fractions import Fraction as F

def read_mps(path, as_double=True):
    num = (lambda s: F(float(s))) if as_double else F
    sec = None; rows = []; kind = {}; obj = None; cols = []; A = {}; c = {}; rhs = {}; rng = {}; bounds = []
    maximize = False
    for line in open(path):
        if not line.strip() or line.startswith('*'): continue
        if not line[0].isspace():
            sec = line.split()[0]; continue
        t = line.split()
        if sec == 'OBJSENSE': maximize = t[0].upper().startswith('MAX')
        elif sec == 'ROWS':
            # The first N row is the objective; a later one is a row with no side at all.
            if t[0] == 'N' and obj is None: obj = t[1]
            else: rows.append(t[1]); kind[t[1]] = t[0]
        elif sec == 'COLUMNS':
            if "'MARKER'" in t: continue
            j = t[0]
            if j not in A: A[j] = {}; cols.append(j)
            for r, v in zip(t[1::2], t[2::2]):
                if r == obj: c[j] = num(v)
                else: A[j][r] = num(v)
        elif sec == 'RHS':
            for r, v in zip(t[1::2], t[2::2]): rhs[r] = num(v)
        elif sec == 'RANGES':
            for r, v in zip(t[1::2], t[2::2]): rng[r] = float(v)
        elif sec == 'BOUNDS':
            bounds.append((t[0], t[2], t[3] if len(t) > 3 else None))
    xl = {j: F(0) for j in cols}; xu = {j: None for j in cols}
    for b, j, v in bounds:
        if b == 'UP': xu[j] = num(v)
        elif b == 'LO': xl[j] = num(v)
        elif b == 'FX': xl[j] = xu[j] = num(v)
        elif b == 'FR': xl[j] = None; xu[j] = None
        elif b == 'MI': xl[j] = None
        elif b == 'PL': xu[j] = None
        elif b == 'BV': xl[j] = F(0); xu[j] = F(1)
        else: raise SystemExit('bound kind ' + b)
    rl = {}; ru = {}
    for r in rows:
        b = rhs.get(r, F(0)); k = kind[r]
        # the sum of the side and the range is taken in doubles, as a reader does
        if k == 'N': rl[r], ru[r] = None, None
        elif k == 'G': rl[r], ru[r] = b, (F(float(b) + abs(rng[r])) if r in rng else None)
        elif k == 'L': rl[r], ru[r] = (F(float(b) - abs(rng[r])) if r in rng else None), b
        else:
            R = rng.get(r, 0.0)
            rl[r], ru[r] = (b, F(float(b) + R)) if R >= 0 else (F(float(b) + R), b)
    c0 = -rhs.get(obj, F(0))
    # The package's minimization form: a model that maximizes is read with its costs negated.
    if maximize: c = {j: -v for j, v in c.items()}; c0 = -c0
    return rows, cols, A, c, xl, xu, rl, ru, c0

def weak_bound(lp, y):
    """The weak-duality bound of any multipliers, exactly; None where one leans on nothing."""
    rows, cols, A, c, xl, xu, rl, ru, c0 = lp
    z = c0
    for r in rows:
        v = y.get(r, F(0))
        if v == 0: continue
        b = rl[r] if v > 0 else ru[r]
        if b is None: return None
        z += v * b
    for j in cols:
        d = c.get(j, F(0)) - sum(a * y.get(r, F(0)) for r, a in A[j].items())
        if d == 0: continue
        b = xl[j] if d > 0 else xu[j]
        if b is None: return None
        z += d * b
    return z

def point_miss(lp, x):
    rows, cols, A, c, xl, xu, rl, ru, c0 = lp
    worst = F(0); where = ''
    act = {r: F(0) for r in rows}
    for j in cols:
        v = x[j]
        if xl[j] is not None and xl[j] - v > worst: worst, where = xl[j] - v, 'col ' + j
        if xu[j] is not None and v - xu[j] > worst: worst, where = v - xu[j], 'col ' + j
        for r, a in A[j].items(): act[r] += a * v
    for r in rows:
        if rl[r] is not None and rl[r] - act[r] > worst: worst, where = rl[r] - act[r], 'row ' + r
        if ru[r] is not None and act[r] - ru[r] > worst: worst, where = act[r] - ru[r], 'row ' + r
    return worst, where

def value(lp, x):
    rows, cols, A, c, xl, xu, rl, ru, c0 = lp
    return c0 + sum(c.get(j, F(0)) * x[j] for j in cols)

class Tableau:
    """Columns: the n structurals, then one logical s_r = (A x)_r for each row r (A x - s = 0)."""
    def __init__(self, lp, basic, at_upper=()):
        rows, cols, A, c, xl, xu, rl, ru, c0 = lp
        self.lp = lp; self.rows = rows; self.cols = cols
        self.names = list(cols) + ['#' + r for r in rows]
        self.lo = [xl[j] for j in cols] + [rl[r] for r in rows]
        self.up = [xu[j] for j in cols] + [ru[r] for r in rows]
        self.cost = [c.get(j, F(0)) for j in cols] + [F(0)] * len(rows)
        n, m = len(cols), len(rows); self.n, self.m = n, m
        ri = {r: i for i, r in enumerate(rows)}
        # start: all logicals basic: s = A x  ->  row i: s_i - sum a_ij x_j = 0
        self.T = [[F(0)] * (n + m) for _ in range(m)]
        for k, j in enumerate(cols):
            for r, a in A[j].items(): self.T[ri[r]][k] = -a
        for i in range(m): self.T[i][n + i] = F(1)
        self.head = [n + i for i in range(m)]
        self.d = self.cost[:]
        index = {nm: k for k, nm in enumerate(self.names)}
        want = [index[b] for b in basic]
        wantset = set(want)
        for q in want:
            if q in self.head: continue
            # leave: a basic one that is not wanted, with a nonzero entry (largest)
            best = None
            for i in range(m):
                if self.head[i] not in wantset and self.T[i][q] != 0:
                    if best is None or abs(self.T[i][q]) > abs(self.T[best][q]): best = i
            if best is None: raise SystemExit('the basis is singular')
            self.pivot(best, q)
        self.x = [None] * (n + m)
        up = {index[u] for u in at_upper}
        for k in range(n + m):
            if k in self.head: continue
            if k in up or self.lo[k] is None: self.x[k] = self.up[k] if self.up[k] is not None else F(0)
            else: self.x[k] = self.lo[k]
        self.recompute()

    def pivot(self, p, q):
        T = self.T; row = T[p]; inv = 1 / row[q]
        row = [v * inv if v else v for v in row]; T[p] = row
        nz = [k for k, v in enumerate(row) if v]
        for i in range(self.m):
            if i == p: continue
            f = T[i][q]
            if f:
                Ti = T[i]
                for k in nz: Ti[k] -= f * row[k]
        f = self.d[q]
        if f:
            for k in nz: self.d[k] -= f * row[k]
        self.head[p] = q

    def recompute(self):
        basic = set(self.head)
        for i in range(self.m):
            self.x[self.head[i]] = -sum(self.T[i][k] * self.x[k] for k in range(self.n + self.m)
                                         if k not in basic and self.T[i][k] and self.x[k])

    def flip_to_dual(self):
        """Put every nonbasic column on the bound its reduced cost asks for. False when it is not there."""
        basic = set(self.head); ok = True
        for k in range(self.n + self.m):
            if k in basic: continue
            d = self.d[k]
            if d > 0:
                if self.lo[k] is None: ok = False
                else: self.x[k] = self.lo[k]
            elif d < 0:
                if self.up[k] is None: ok = False
                else: self.x[k] = self.up[k]
        self.recompute()
        return ok

    def dual(self, limit=5000, log=None):
        """Bounded dual simplex, Bland by index on ties. Returns 'optimal' or 'infeasible'."""
        for it in range(limit):
            p = None; worst = F(0); below = True
            for i in range(self.m):
                k = self.head[i]; v = self.x[k]
                if self.lo[k] is not None and self.lo[k] - v > worst: worst, p, below = self.lo[k] - v, i, True
                if self.up[k] is not None and v - self.up[k] > worst: worst, p, below = v - self.up[k], i, False
            if log: log(it, self.objective(), worst, self.names[self.head[p]] if p is not None else '')
            if p is None: self.iterations = it; return 'optimal'
            # x_p = -sum T[p][k] x_k.  below: x_p must rise.
            basic = set(self.head); row = self.T[p]; cand = []
            for k in range(self.n + self.m):
                if k in basic or not row[k]: continue
                if self.lo[k] is not None and self.up[k] is not None and self.lo[k] == self.up[k]: continue
                a = row[k] if below else -row[k]
                d = self.d[k]
                # moving x_k by t changes x_p by -row[k]*t; for 'below' we need -row[k]*t > 0
                at_lo = self.lo[k] is not None and self.x[k] == self.lo[k]
                at_up = self.up[k] is not None and self.x[k] == self.up[k]
                if (at_lo and a < 0) or (at_up and a > 0) or (not at_lo and not at_up):
                    cand.append((abs(d / row[k]), k))
            if not cand: self.iterations = it; return 'infeasible'
            q = min(cand)[1]
            leaving = self.head[p]; target = self.lo[leaving] if below else self.up[leaving]
            self.pivot(p, q)
            self.x[leaving] = target
            self.recompute()
        raise SystemExit('iteration limit')

    def primal(self, limit=5000):
        """Bounded primal simplex from an exactly primal feasible basis, Bland's rule."""
        for it in range(limit):
            basic = set(self.head); q = None
            for k in range(self.n + self.m):
                if k in basic: continue
                if self.lo[k] is not None and self.lo[k] == self.up[k]: continue
                at_lo = self.lo[k] is not None and self.x[k] == self.lo[k]
                at_up = self.up[k] is not None and self.x[k] == self.up[k]
                d = self.d[k]
                if d < 0 and not at_up: q, s = k, 1; break
                if d > 0 and not at_lo: q, s = k, -1; break
            if q is None: self.iterations = it; return 'optimal'
            best = None; p = None
            if s > 0 and self.up[q] is not None: best = self.up[q] - self.x[q]
            if s < 0 and self.lo[q] is not None: best = self.x[q] - self.lo[q]
            for i in range(self.m):
                r = -self.T[i][q] * s; k = self.head[i]
                if r > 0 and self.up[k] is not None: t = (self.up[k] - self.x[k]) / r
                elif r < 0 and self.lo[k] is not None: t = (self.x[k] - self.lo[k]) / -r
                else: continue
                if best is None or t < best or (t == best and p is not None and k < self.head[p]): best, p = t, i
            if best is None: return 'unbounded'
            if p is None:
                self.x[q] += s * best; self.recompute(); continue
            leaving = self.head[p]; r = -self.T[p][q] * s
            target = self.up[leaving] if r > 0 else self.lo[leaving]
            newq = self.x[q] + s * best
            self.pivot(p, q); self.x[leaving] = target; self.recompute()
        raise SystemExit('iteration limit')

    def objective(self):
        return self.lp[8] + sum(self.cost[k] * self.x[k] for k in range(self.n) if self.x[k])

    def duals(self):
        """y_r: the multiplier of row r in d = c - A'y. The reduced cost of the logical s_r (column -e_r) is y_r."""
        return {r: self.d[self.n + i] for i, r in enumerate(self.rows)}

    def point(self): return {j: self.x[k] for k, j in enumerate(self.cols)}

def read_basis(path):
    st = {}
    for l in open(path):
        t = l.split()
        if len(t) == 2 and t[1].lstrip('-').isdigit() and not t[0].startswith('#'): st[t[0]] = int(t[1])
    return st

def optimum(lp, basisfile=None, log=None):
    rows, cols = lp[0], lp[1]
    if basisfile:
        st = read_basis(basisfile)
        basic = [j for j in cols if st[j] == 1] + ['#' + r for r in rows if st[r] == 1]
        up = [j for j in cols if st[j] == 2] + ['#' + r for r in rows if st[r] == 2]
    else:
        basic = ['#' + r for r in rows]; up = []
    t = Tableau(lp, basic, up)
    return t

if __name__ == '__main__':
    lp = read_mps(sys.argv[1])
    t = optimum(lp, sys.argv[2] if len(sys.argv) > 2 else None)
    dual_ok = t.flip_to_dual()
    print('start dual feasible:', dual_ok, ' value', float(t.objective()))
    if not dual_ok: raise SystemExit('needs a dual feasible start')
    status = t.dual(log=lambda it, z, w, nm: print(f'  it {it:3d}  value {float(z):.12f}  worst miss {float(w):.3e} {nm}'))
    print('status', status, 'after', t.iterations)
    if status == 'optimal':
        x = t.point(); y = t.duals()
        miss, where = point_miss(lp, x)
        print(f'EXACT optimum {float(t.objective()):.17g}')
        print('point: exact miss', miss, where, ' value', repr(float(value(lp, x))))
        b = weak_bound(lp, y)
        print('multipliers: exact weak-duality bound equals the value:', b == value(lp, x), ' largest |y|', f'{float(max(abs(v) for v in y.values())):.3e}')
