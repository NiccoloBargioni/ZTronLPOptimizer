#!/usr/bin/env python3
"""Closing review CUT-21: partner + aggregate ported from after/.../MIRCuts.swift (lines 1422-1610),
run over chains of up to 4 aggregations; the stored base is checked, in exact fractions, against
the exact combination start + sum lambda_k * side_k within the bounds (one-shot certificate)."""
import math, random, sys
from fractions import Fraction as F
INF = math.inf
SC = 2.0 ** -968
TINY = 5e-324
MINN = 2.2250738585072014e-308

def fma(x, y, z): return float(F(x) * F(y) + F(z))
def srem(x, y, s):
    yp = s - x; xp = s - yp
    return (x - xp) + (y - yp)
def sum_up(x, y):
    s = x + y
    return math.nextafter(s, INF) if srem(x, y, s) > 0 else s
def prod_up(x, y):
    p = x * y
    if x == 0 or y == 0: return p
    return math.nextafter(p, INF) if (fma(x, y, -p) > 0 or p < SC) else p
def quot_up(x, y):
    q = x / y
    if x == 0: return q
    unc = q * y < SC or (0 < q < MINN)
    return math.nextafter(q, INF) if (fma(-q, y, x) > 0 or unc) else q
def quot_down(x, y):
    q = x / y
    if x == 0 or not math.isfinite(q) or q == 0: return q
    unc = q * y < SC or (0 < q < MINN)
    return math.nextafter(q, -INF) if (fma(-q, y, x) < 0 or unc) else q
def add_product(x, y, high, low, error):
    product = x * y
    if product == 0 and (x == 0 or y == 0): return high, low, error
    remainder = fma(x, y, -product)
    s = high + product
    rest = srem(high, product, s)
    gathered = rest + remainder
    tail = low + gathered
    error = sum_up(error, abs(srem(rest, remainder, gathered)))
    error = sum_up(error, abs(srem(low, gathered, tail)))
    if abs(product) < SC: error = sum_up(error, TINY)
    if not math.isfinite(error): error = INF
    return s, tail, error
def renorm(high, low, error):
    v = high + low
    rest = srem(high, low, v)
    return v, rest, (error if (math.isfinite(rest) and math.isfinite(error)) else INF)
def st_up(h, l, e):
    v, l2, e2 = renorm(h, l, e)
    s = sum_up(v, sum_up(l2, e2))
    return s if (math.isfinite(e2) and math.isfinite(s)) else None
def st_down(h, l, e):
    v, l2, e2 = renorm(h, l, e)
    s = -sum_up(-v, sum_up(-l2, e2))
    return s if (math.isfinite(e2) and math.isfinite(s)) else None

# a base: (cols list ascending, coefs list, rhs)
def side_of(lp, i, upper):
    cols, vals, rl, ru = lp['rows'][i]
    if upper:
        return (cols, vals, ru) if math.isfinite(ru) else None
    return (cols, [-v for v in vals], -rl) if math.isfinite(rl) else None

def coef(base, c):
    cols, co, _ = base
    return co[cols.index(c)] if c in cols else None

def partner(c, base, used, lp, tight=None):
    own = coef(base, c)
    if own is None or own == 0 or not math.isfinite(own): return None
    hasL, hasU = math.isfinite(lp['xl'][c]), math.isfinite(lp['xu'][c])
    best = None
    for i, (cols, vals, rl, ru) in enumerate(lp['rows']):
        if c not in cols: continue
        entry = vals[cols.index(c)]
        if entry == 0 or not math.isfinite(entry) or i in used: continue
        s = side_of(lp, i, (entry > 0) != (own > 0))
        if s is None: continue
        if tight is not None and not tight(s): continue
        if hasL or hasU:
            down = (own > 0) == hasL
            m = quot_down(abs(own), abs(entry)) if down else quot_up(abs(own), abs(entry))
        else:
            m = abs(own) / abs(entry)
        if not (m > 0 and math.isfinite(m)): continue
        entries = len(s[0])
        if best is not None and (best[2], best[0]) <= (entries, i): continue
        best = (i, m, entries)
    return None if best is None else (best[0], best[1])

def aggregate(base, i, lam, c, lp, stats=None):
    if not (lam > 0 and math.isfinite(lam)): return None
    own = coef(base, c)
    if own is None or own == 0 or not math.isfinite(own): return None
    cols, vals, rl, ru = lp['rows'][i]
    if c not in cols: return None
    entry = vals[cols.index(c)]
    if entry == 0 or not math.isfinite(entry): return None
    side = side_of(lp, i, (entry > 0) != (own > 0))
    if side is None: return None
    bc, bv, brhs = base
    sc, sv, srhs = side
    out_c, out_v = [], []
    price = 0.0
    p = q = 0
    while p < len(bc) or q < len(sc):
        fromBase = q == len(sc) or (p < len(bc) and bc[p] <= sc[q])
        fromSide = p == len(bc) or (q < len(sc) and sc[q] <= bc[p])
        j = bc[p] if fromBase else sc[q]
        a = bv[p] if fromBase else 0.0
        if fromBase: p += 1
        if not fromSide:
            if a != 0: out_c.append(j); out_v.append(a)
            continue
        r = sv[q]; q += 1
        high, low, error = add_product(lam, r, a, 0.0, 0.0)
        v, l2, e2 = renorm(high, low, error)
        if not math.isfinite(e2): return None
        exact = l2 == 0 and e2 == 0
        lower, upper = lp['xl'][j], lp['xu'][j]
        if j == c:
            if exact and v == 0: continue
            below, above = st_down(high, low, error), st_up(high, low, error)
            if below is None or above is None: return None
            if below >= 0 and math.isfinite(lower):
                price = sum_up(price, prod_up(above, max(0.0, -lower)))
                if stats is not None: stats['resL'] += 1
            elif above <= 0 and math.isfinite(upper):
                price = sum_up(price, prod_up(-below, max(0.0, upper)))
                if stats is not None: stats['resU'] += 1
            elif math.isfinite(lower) and math.isfinite(upper):
                price = sum_up(price, prod_up(max(-below, above), max(abs(lower), abs(upper))))
                if stats is not None: stats['resBoth'] += 1
            else:
                return None
            continue
        coefficient = v
        if not exact:
            below, above = st_down(high, low, error), st_up(high, low, error)
            if below is None or above is None: return None
            gap = sum_up(above, -below)
            if math.isfinite(lower):
                coefficient = below
                price = sum_up(price, prod_up(gap, max(0.0, -lower)))
            elif math.isfinite(upper):
                coefficient = above
                price = sum_up(price, prod_up(gap, max(0.0, upper)))
            else:
                return None
            if stats is not None: stats['rounded'] += 1
        if not math.isfinite(coefficient): return None
        if coefficient != 0: out_c.append(j); out_v.append(coefficient)
    high, low, error = add_product(lam, srhs, brhs, 0.0, 0.0)
    high, low, error = add_product(price, 1.0, high, low, error)
    rhs = st_up(high, low, error)
    if rhs is None: return None
    return (out_c, out_v, rhs), side

def boxmax(d, l, u):
    if d == 0: return F(0)
    b = u if d > 0 else l
    if not math.isfinite(b): return None
    return d * F(b)

def implied(stored, exactC, exactB, lp):
    cols, vals, rhs = stored
    sd = dict(zip(cols, vals))
    need = F(0)
    for j in set(sd) | set(exactC):
        d = F(sd.get(j, 0.0)) - exactC.get(j, F(0))
        m = boxmax(d, lp['xl'][j], lp['xu'][j])
        if m is None: return False, j
        need += m
    return (F(rhs) - exactB >= need), None

def number(rng, mode):
    NICE = [1.0, -1.0, 2.0, 0.5, 3.0, 0.1, 0.3, 1/3, 0.7, 2.5, 1e-3, 12.5, 7.0, 1e6, 0.1+0.2, 1e-9, 1e9]
    k = rng.random()
    if mode == 'tiny':
        return rng.uniform(-1, 1) * 2.0 ** rng.randint(-520, -440) or 1.0
    if mode == 'wide':
        return rng.uniform(-1, 1) * 10.0 ** rng.randint(-30, 30) or 1.0
    if k < 0.5: return rng.choice(NICE) * rng.choice([1, -1])
    if k < 0.8: return rng.uniform(-10, 10)
    return rng.uniform(-1, 1) * 10 ** rng.randint(-6, 9)

def bounds(rng, nofree):
    k = rng.randint(0 if not nofree else 1, 7)
    if k == 0: return (-INF, INF)
    if k == 1: return (0.0, INF)
    if k == 2: return (-INF, rng.choice([0.0, 5.0, -2.5, 1e6]))
    if k == 3: return (rng.choice([-3.0, -0.1, -1e6, -1e-300]), INF)
    if k == 4: return (0.0, rng.choice([1.0, 10.0, 0.7, 1e9]))
    if k == 5: return (rng.choice([0.1, 2.0, 1e-7]), rng.choice([3.0, 1e300]))
    low = rng.uniform(-100, 100)
    return (low, low + rng.uniform(0, 50))

def make(rng, mode):
    n = rng.randint(3, 8); m = rng.randint(3, 7)
    bs = [bounds(rng, rng.random() < 0.85) for _ in range(n)]
    xl = [b[0] for b in bs]; xu = [b[1] for b in bs]
    rows = []
    for i in range(m):
        cols = [j for j in range(n) if rng.random() < 0.6]
        if len(cols) < 2: cols = sorted(rng.sample(range(n), 2))
        md = mode if rng.random() < 0.7 else 'nice'
        vals = [number(rng, md) for _ in cols]
        kind = rng.randint(0, 3)
        rhs = number(rng, md)
        if kind == 0: rl, ru = -INF, rhs
        elif kind == 1: rl, ru = rhs, INF
        elif kind == 2: rl, ru = rhs, rhs
        else: rl, ru = rhs - abs(number(rng, md)), rhs
        rows.append((cols, vals, rl, ru))
    return {'xl': xl, 'xu': xu, 'rows': rows}

def run(cases, seed, mode):
    rng = random.Random(seed)
    stats = dict(resL=0, resU=0, resBoth=0, rounded=0)
    chains = [0]*5; bad = 0; steps = 0; reentered = 0
    for _ in range(cases):
        lp = make(rng, mode)
        i0 = rng.randrange(len(lp['rows']))
        upper = rng.random() < 0.5
        base = side_of(lp, i0, upper) or side_of(lp, i0, not upper)
        if base is None: continue
        C = {j: F(v) for j, v in zip(base[0], base[1])}; B = F(base[2])
        used = {i0}; cancelled = set(); added = 0
        while added < 4:
            cand = [j for j, v in zip(base[0], base[1]) if v != 0]
            rng.shuffle(cand)
            step = None
            for c in cand:
                f = partner(c, base, used, lp)
                if f is None: continue
                res = aggregate(base, f[0], f[1], c, lp, stats)
                if res is None: continue
                step = (c, f, res); break
            if step is None: break
            c, (i, lam), (nb, side) = step
            assert c not in nb[0], 'cancelled column present'
            assert all(v != 0 and math.isfinite(v) for v in nb[1]) and math.isfinite(nb[2])
            assert all(x < y for x, y in zip(nb[0], nb[0][1:]))
            for j, v in zip(side[0], side[1]): C[j] = C.get(j, F(0)) + F(lam) * F(v)
            B += F(lam) * F(side[2])
            if any(j in cancelled for j in nb[0]): reentered += 1
            cancelled.add(c)
            ok, why = implied(nb, C, B, lp)
            steps += 1
            if not ok:
                bad += 1
                if bad <= 3: print('NOT IMPLIED', mode, 'step', added + 1, 'col', why, lp, base, (i, lam), nb)
            base = nb; used.add(i); added += 1
        chains[added] += 1
    print(f'{mode}: {cases} models; chains by length {chains}; {steps} aggregations checked; {bad} not implied; '
          f'residue paid by lower {stats["resL"]}, upper {stats["resU"]}, both {stats["resBoth"]}; coefficients rounded {stats["rounded"]}; '
          f'steps where a cancelled column is back in the base {reentered}')

if __name__ == '__main__':
    n = int(sys.argv[1]) if len(sys.argv) > 1 else 20000
    for mode in ('nice', 'wide', 'tiny'):
        run(n, 2112 + len(mode), mode)
