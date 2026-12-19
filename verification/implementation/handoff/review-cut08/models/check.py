#!/usr/bin/env python3
# Exact checker for knapsackRow results (CUT-08 review). Usage: check.py instances results
import struct, sys, itertools, math
from fractions import Fraction as F
from collections import Counter

def d(s): return struct.unpack('<d', struct.pack('<Q', int(s, 16)))[0]
INF = float('inf')

def parse_inst(line):
    t = line.split(); k = 0
    def nx():
        nonlocal k; k += 1; return t[k - 1]
    n = int(nx()); rl = d(nx()); ru = d(nx()); cnt = int(nx())
    ent = [(int(nx()), d(nx())) for _ in range(cnt)]
    xl = [d(nx()) for _ in range(n)]; xu = [d(nx()) for _ in range(n)]
    ints = [nx() == '1' for _ in range(n)]
    handed = nx() == '1'
    lo, up = xl, xu
    if handed:
        lo = [d(nx()) for _ in range(n)]; up = [d(nx()) for _ in range(n)]
    return dict(n=n, rl=rl, ru=ru, ent=ent, xl=xl, xu=xu, ints=ints, handed=handed, lo=lo, up=up)

def parse_res(line):
    out = []
    for p in line.split('|'):
        t = p.split()
        if t[0] == 'N': out.append(None); continue
        cap = d(t[1]); m = int(t[2]); items = []
        for i in range(m):
            items.append((int(t[3 + 3 * i]), d(t[4 + 3 * i]), t[5 + 3 * i] == '1'))
        out.append((cap, items))
    return out

def fr(x): return F(x)

def maxlin(coef, lo, up):
    """max of sum coef_j x_j over box; None for +inf"""
    s = F(0)
    for c, l, u in zip(coef, lo, up):
        if c == 0: continue
        b = u if c > 0 else l
        if math.isinf(b): return None
        s += c * fr(b)
    return s

def lpmax(c, a, b, lo, up):
    """exact max c.x s.t. a.x <= b, lo <= x <= up (one row). Returns ('inf'|'infeasible'|value)."""
    # feasibility: min a.x <= b
    mn = maxlin([-x for x in a], lo, up)
    if mn is not None and -mn > b: return 'infeasible'
    lams = {F(0)} | {c[j] / a[j] for j in range(len(a)) if a[j] != 0 and c[j] / a[j] > 0}
    best = None
    for lam in lams:
        g = maxlin([c[j] - lam * a[j] for j in range(len(a))], lo, up)
        if g is None: continue
        v = lam * b + g
        best = v if best is None or v < best else best
    if best is None: return 'inf'
    # check lambda -> infinity direction (slope) not needed when feasible; dual min attained at a breakpoint
    return best

def analyse(inst, upper, res, st):
    n = inst['n']; lo, up = inst['lo'], inst['up']
    side = inst['ru'] if upper else inst['rl']
    # aggregate row coefficients per column, exact
    A = [F(0)] * n
    sign = 1 if upper else -1
    ints = inst['ints']
    # exact reference of the knapsack construction and its nil reason
    reason = None
    if not math.isfinite(side): reason = 'side'
    capx = None; wsum = F(0); items_ref = []
    if reason is None:
        capx = fr(side) * sign
        for j, v in inst['ent']:
            a = -v if not upper else v
            if a == 0: continue
            if not math.isfinite(a) or math.isnan(lo[j]) or math.isnan(up[j]): reason = 'nan/inf entry or nan bound'; break
            if ints[j] and lo[j] == 0 and up[j] == 1:
                if a > 0: items_ref.append((j, a, False))
                else: items_ref.append((j, -a, True)); capx += fr(-a)
            else:
                bnd = lo[j] if a > 0 else up[j]
                if not math.isfinite(bnd): reason = 'unbounded'; break
                capx -= fr(a) * fr(bnd)
        if reason is None:
            if not items_ref: reason = 'no binary'
            elif capx < 0: reason = 'capacity<0'
            elif sum(fr(w) for _, w, _ in items_ref) <= capx: reason = 'weights fit'
    if res is None:
        st['nil'] += 1
        st['nil:' + (reason or 'ROUNDING (exact has a cover)')] += 1
        if reason is None:
            st['lost'].append((inst, upper, capx))
        # healthy-but-refused probes
        if reason == 'nan/inf entry or nan bound':
            st['nan-refusal'] += 1
        if any(ints[j] and lo[j] != up[j] and math.ceil(lo[j]) == 0 and math.floor(up[j]) == 1 and not (lo[j] == 0 and up[j] == 1)
               for j, v in inst['ent'] if v != 0 and math.isfinite(lo[j]) and math.isfinite(up[j])):
            st['nil with int col effectively binary'] += 1
        return
    st['ret'] += 1
    cap, items = res
    if reason is not None:
        st['returned though exact reason ' + reason] += 1
    if not math.isfinite(cap) or cap < 0: st['BAD cap'] += 1
    if any(not (w > 0) for _, w, _ in items): st['BAD weight'] += 1
    if capx is not None and fr(cap) < capx: st['CAP BELOW EXACT'].append((inst, upper))
    if capx is not None and fr(cap) > capx: st['cap rounded above exact'] += 1
    if sum(fr(w) for _, w, _ in items) <= fr(cap): st['returned without cover (exact weights <= stored cap)'] += 1
    if items != items_ref: st['items differ from exact reference'] += 1
    # validity: max over box of sum w xhat - cap subject to the side
    c = [F(0)] * n; const = F(0)
    for j, w, comp in items:
        if comp: c[j] -= fr(w); const += fr(w)
        else: c[j] += fr(w)
    a = [F(0)] * n
    for j, v in inst['ent']:
        if v != 0: a[j] += fr(v) * sign
    b = fr(side) * sign
    blo = [0.0 if (ints[j] and lo[j] == 0 and up[j] == 1) else lo[j] for j in range(n)]
    bup = [1.0 if (ints[j] and lo[j] == 0 and up[j] == 1) else up[j] for j in range(n)]
    m = lpmax(c, a, b, blo, bup)
    st['lp checks'] += 1
    if m == 'infeasible': st['side infeasible over box (vacuous)'] += 1
    elif m == 'inf' or m + const - fr(cap) > 0:
        st['VIOLATION'].append((inst, upper, res, m if m == 'inf' else m + const - fr(cap)))
    # 0/1 points and corners
    if n <= 7:
        choices = []
        for j in range(n):
            if ints[j] and lo[j] == 0 and up[j] == 1: choices.append([F(0), F(1)])
            else: choices.append([fr(x) for x in {lo[j], up[j]} if math.isfinite(x)] or [F(0)])
        for pt in itertools.product(*choices):
            if sum(a[j] * pt[j] for j in range(n)) <= b:
                st['points'] += 1
                if sum(c[j] * pt[j] for j in range(n)) + const > fr(cap):
                    st['POINT VIOLATION'].append((inst, upper, pt))

if __name__ == '__main__':
    insts = [parse_inst(l) for l in open(sys.argv[1])]
    ress = [parse_res(l) for l in open(sys.argv[2])]
    st = Counter(); st['lost'] = []; st['VIOLATION'] = []; st['POINT VIOLATION'] = []; st['CAP BELOW EXACT'] = []
    for inst, r in zip(insts, ress):
        for upper, res in zip([True, False], r):
            st['sides'] += 1
            analyse(inst, upper, res, st)
    for k in sorted(st, key=str):
        v = st[k]
        print(k, len(v) if isinstance(v, list) else v)
    for k in ['VIOLATION', 'POINT VIOLATION', 'CAP BELOW EXACT', 'lost']:
        for e in st[k][:5]:
            print(k, e)
