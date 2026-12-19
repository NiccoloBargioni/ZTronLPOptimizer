#!/usr/bin/env python3
# Exact check of the cuts of dump.jsonl: every cut at every feasible mixed-integer point found.
import json, struct, sys, random, itertools, math
from fractions import Fraction as F
from multiprocessing import Pool
from collections import Counter

INF = float('inf')

def dbl(bits):
    return struct.unpack('<d', struct.pack('<Q', bits))[0]

def fr(bits):
    d = dbl(bits)
    if d != d or d in (INF, -INF):
        return None
    return F(d)

def solve(M, rhs):
    """Exact solve of a square system by Gauss-Jordan; None when singular."""
    k = len(M)
    A = [row[:] + [r] for row, r in zip(M, rhs)]
    for c in range(k):
        p = None
        for r in range(c, k):
            if A[r][c] != 0:
                p = r
                break
        if p is None:
            return None
        A[c], A[p] = A[p], A[c]
        piv = A[c][c]
        A[c] = [v / piv for v in A[c]]
        for r in range(k):
            if r != c and A[r][c] != 0:
                f = A[r][c]
                A[r] = [a - f * b for a, b in zip(A[r], A[c])]
    return [A[r][k] for r in range(k)]

def points_of(P, rng, max_int=150, tries=10):
    n, m = P['n'], P['m']
    A = [[F(dbl(b)) for b in row] for row in P['A']]
    xl = [fr(b) for b in P['xl']]; xu = [fr(b) for b in P['xu']]
    xlf = [dbl(b) for b in P['xl']]; xuf = [dbl(b) for b in P['xu']]
    rl = [fr(b) for b in P['rl']]; ru = [fr(b) for b in P['ru']]
    rlf = [dbl(b) for b in P['rl']]; ruf = [dbl(b) for b in P['ru']]
    # a NaN bound: none in the generator
    def lo(j): return None if xlf[j] == -INF else xl[j]
    def hi(j): return None if xuf[j] == INF else xu[j]
    def rlo(i): return None if rlf[i] == -INF else rl[i]
    def rhi(i): return None if ruf[i] == INF else ru[i]
    isint = P['int']
    hints = [[] for _ in range(n)]
    for B in P['bases']:
        xs = [dbl(b) for b in B['x']]
        for j in range(n):
            if math.isfinite(xs[j]) and abs(xs[j]) < 1e17:
                hints[j].append(F(xs[j]))
    I = [j for j in range(n) if isint[j]]
    C = [j for j in range(n) if not isint[j]]
    cand = []
    for j in I:
        l, u = lo(j), hi(j)
        L = math.ceil(l) if l is not None else None
        U = math.floor(u) if u is not None else None
        if L is not None and U is not None and U - L <= 7:
            vals = set(range(L, U + 1))
        else:
            vals = {0, 1, -1, 2, 1000003, -1000003}
            if L is not None: vals |= {L, L + 1, L + 2, L + 5}
            if U is not None: vals |= {U, U - 1, U - 2, U - 5}
            for h in hints[j][:6]:
                fl = math.floor(h)
                vals |= {fl - 1, fl, fl + 1, fl + 2}
            vals = {v for v in vals if (L is None or v >= L) and (U is None or v <= U)}
        cand.append(sorted(vals))
    total = 1
    for c in cand: total *= max(1, len(c))
    if any(len(c) == 0 for c in cand):
        return []
    if total <= max_int:
        assigns = list(itertools.product(*cand))
    else:
        assigns = [tuple(rng.choice(c) for c in cand) for _ in range(max_int)]
        assigns = list(dict.fromkeys(assigns))
    def feasible(x):
        for j in range(n):
            l, u = lo(j), hi(j)
            if (l is not None and x[j] < l) or (u is not None and x[j] > u): return False
        for i in range(m):
            act = sum(A[i][j] * x[j] for j in range(n))
            l, u = rlo(i), rhi(i)
            if (l is not None and act < l) or (u is not None and act > u): return False
        return True
    pts = []
    k = len(C)
    for zI in assigns:
        x = [F(0)] * n
        for j, v in zip(I, zI): x[j] = F(v)
        if k == 0:
            if feasible(x): pts.append(x)
            continue
        base = [sum(A[i][j] * x[j] for j in I) for i in range(m)]
        planes = []   # (coefficients over C, rhs)
        for t, j in enumerate(C):
            e = [F(0)] * k; e[t] = F(1)
            if lo(j) is not None: planes.append((e, lo(j), 'b'))
            if hi(j) is not None and hi(j) != lo(j): planes.append((e, hi(j), 'b'))
            extra = set(hints[j][:4]) | {F(0), F(1, 2)}
            if lo(j) is not None: extra |= {lo(j) + F(1, 3), lo(j) + 1000}
            if hi(j) is not None: extra |= {hi(j) - F(1, 7), hi(j) - 1000}
            if lo(j) is None and hi(j) is None: extra |= {F(-12345), F(98765)}
            for v in extra: planes.append((e, v, 'x'))
        for i in range(m):
            row = [A[i][j] for j in C]
            if all(v == 0 for v in row): continue
            if rlo(i) is not None: planes.append((row, rlo(i) - base[i], 'r'))
            if rhi(i) is not None and rhi(i) != rlo(i): planes.append((row, rhi(i) - base[i], 'r'))
        # equality rows are always active: they must be in the system
        eq = [(row, r, t) for (row, r, t) in planes if False]
        eqrows = [i for i in range(m) if rlo(i) is not None and rlo(i) == rhi(i) and any(A[i][j] != 0 for j in C)]
        eqplanes = [([A[i][j] for j in C], rlo(i) - base[i], 'r') for i in eqrows]
        found = []
        if len(planes) < k and not eqplanes:
            continue
        for _ in range(tries):
            if len(eqplanes) > k:
                break
            need = k - len(eqplanes)
            others = [p for p in planes if p not in eqplanes]
            if len(others) < need: break
            chosen = eqplanes + rng.sample(others, need)
            y = solve([c[0][:] for c in chosen], [c[1] for c in chosen])
            if y is None: continue
            xx = x[:]
            for t, j in enumerate(C): xx[j] = y[t]
            if feasible(xx): found.append(xx)
        # interior points: exact convex combinations (the integer part is the same)
        if len(found) >= 2:
            a, b = found[0], found[-1]
            if a != b:
                found.append([(u + v) / 2 for u, v in zip(a, b)])
                found.append([(u + 3 * v) / 4 for u, v in zip(a, b)])
        pts.extend(found)
    # dedupe
    seen = set(); out = []
    for p in pts:
        t = tuple(p)
        if t not in seen:
            seen.add(t); out.append(p)
    return out

def work(line):
    P = json.loads(line)
    rng = random.Random(P['id'] * 7919 + 13)
    n, m = P['n'], P['m']
    A = [[F(dbl(b)) for b in row] for row in P['A']]
    pts = points_of(P, rng)
    res = {'id': P['id'], 'points': len(pts), 'cuts': 0, 'evals': 0, 'viol': [], 'refusals': Counter(),
           'tight': 0, 'boundviol': [], 'lp': [], 'cutsWithPoints': 0,
           'final': Counter(), 'finalviol': [], 'finalevals': 0, 'finaltight': 0, 'finallp': [], 'finalcuts': 0}
    # points as integers over a common denominator
    ipts = []
    for x in pts:
        ext = x + [sum(A[i][j] * x[j] for j in range(n)) for i in range(m)]
        q = 1
        for v in ext: q = q * v.denominator // math.gcd(q, v.denominator)
        ipts.append(([int(v * q) for v in ext], q))
    # the bounds object holds at every point
    bl = [dbl(b) for b in P['bl']]; bu = [dbl(b) for b in P['bu']]
    for (p, q) in ipts:
        for c in range(n + m):
            if bl[c] > -INF and F(p[c], q) < F(bl[c]): res['boundviol'].append((P['id'], c, 'lower'))
            if bu[c] < INF and F(p[c], q) > F(bu[c]): res['boundviol'].append((P['id'], c, 'upper'))
    for bi, B in enumerate(P['bases']):
        key = (B['kind'], B['off'])
        xs = [dbl(b) for b in B['x']]
        for cut in B['cuts']:
            # the finished cut over the structural columns (CUT-06.4)
            accepted = 'refusal' not in cut
            if 'finalRefusal' in cut:
                res['final'][(key, ('row accepted, ' if accepted else 'row refused, ') + cut['finalRefusal'].split('(')[0])] += 1
            elif 'final' in cut:
                fin = cut['final']
                res['final'][(key, 'cut')] += 1
                res['finalcuts'] += 1
                coef = [dbl(b) for b in fin['coef']]; low = dbl(fin['lower'])
                if not (all(math.isfinite(v) for v in coef) and math.isfinite(low)) or len(coef) != len(fin['cols']) or not coef:
                    res['finalviol'].append((P['id'], bi, key, cut['col'], 'final cut not finite or empty', coef, low))
                else:
                    cf = [F(v) for v in coef]; lowf = F(low)
                    for pi, x in enumerate(pts):
                        val = sum(a * x[k] for a, k in zip(cf, fin['cols'])) - lowf
                        res['finalevals'] += 1
                        if val < 0:
                            res['finalviol'].append((P['id'], bi, key, cut['col'], 'FINAL VIOLATED', float(val), [float(v) for v in x]))
                        elif val * 10**9 <= 1:
                            res['finaltight'] += 1
                    if all(math.isfinite(v) for v in xs):
                        res['finallp'].append((key, low - sum(a * xs[k] for a, k in zip(coef, fin['cols']))))
            if 'refusal' in cut:
                r = cut['refusal'].split('(')[0]
                res['refusals'][(key, r)] += 1
                continue
            res['refusals'][(key, 'cut')] += 1
            res['cuts'] += 1
            relax = F(dbl(cut['relax']))
            rhs = 1 - relax
            # functional over the extended point: sum g_c * v_c + K >= 0
            g = [F(0)] * (n + m); K = -rhs
            ok = True
            for (c, gb, up, bb) in cut['terms']:
                gam = dbl(gb); bnd = dbl(bb)
                if not (math.isfinite(gam) and gam > 0 and math.isfinite(bnd)):
                    res['viol'].append((P['id'], bi, key, cut['col'], 'gamma or bound not finite/positive', gam, bnd)); ok = False; break
                gam = F(gam); bnd = F(bnd)
                if up: g[c] -= gam; K += gam * bnd
                else: g[c] += gam; K -= gam * bnd
            if not ok: continue
            if not (0 <= relax < 1):
                res['viol'].append((P['id'], bi, key, cut['col'], 'relaxation outside [0,1)', float(relax)))
            den = 1
            for v in g + [K]: den = max(den, v.denominator)
            gi = [int(v * den) for v in g]; Ki = int(K * den)
            if ipts: res['cutsWithPoints'] += 1
            for pi, (p, q) in enumerate(ipts):
                val = sum(a * b for a, b in zip(gi, p)) + Ki * q
                res['evals'] += 1
                if val < 0:
                    res['viol'].append((P['id'], bi, key, cut['col'], 'VIOLATED', float(F(val, den * q)), [float(v) for v in pts[pi]]))
                elif val * 10**9 <= den * q:
                    res['tight'] += 1
            # the violation at the LP point, in doubles
            if all(math.isfinite(v) for v in xs):
                ext = xs + [sum(float(A[i][j]) * xs[j] for j in range(n)) for i in range(m)]
                lhs = sum(float(g[c]) * ext[c] for c in range(n + m)) + float(K) + float(rhs)
                res['lp'].append((key, float(rhs) - lhs, float(relax)))
    return res

def main():
    path = sys.argv[1]
    limit = int(sys.argv[2]) if len(sys.argv) > 2 else None
    lines = open(path).read().splitlines()
    if limit: lines = lines[:limit]
    with Pool(8) as pool:
        results = pool.map(work, lines, chunksize=8)
    tot = Counter(); refusals = Counter(); viol = []; boundviol = []; lp = []
    final = Counter(); finalviol = []; finallp = []
    withpts = 0
    for r in results:
        tot['problems'] += 1
        withpts += 1 if r['points'] else 0
        for k in ('points', 'cuts', 'evals', 'tight', 'cutsWithPoints'): tot[k] += r[k]
        refusals.update(r['refusals']); viol += r['viol']; boundviol += r['boundviol']; lp += r['lp']
        final.update(r['final']); finalviol += r['finalviol']; finallp += r['finallp']
        for k in ('finalevals', 'finaltight', 'finalcuts'): tot[k] += r[k]
    print('problems', tot['problems'], 'with a feasible point', withpts, 'points', tot['points'])
    print('cuts', tot['cuts'], 'cuts with at least one point', tot['cutsWithPoints'], 'cut-point evaluations', tot['evals'], 'tight (<1e-9)', tot['tight'])
    print('violations', len(viol)); [print('  ', v) for v in viol[:40]]
    print('bounds-object violations', len(boundviol)); [print('  ', v) for v in boundviol[:20]]
    keys = sorted({k for (k, _) in refusals})
    for k in keys:
        row = {r: c for ((kk, r), c) in refusals.items() if kk == k}
        print('  ', k, dict(sorted(row.items())))
    for k in keys:
        vs = [v for (kk, v, rel) in lp if kk == k]
        if not vs: continue
        vs.sort()
        def share(t): return sum(1 for v in vs if v >= t) / len(vs)
        print('   LP-point violation', k, 'n', len(vs), 'min %.3g median %.3g' % (vs[0], vs[len(vs) // 2]),
              '>=0.99: %.3f  >=0.9: %.3f  >=0.5: %.3f  <=0: %.3f' % (share(0.99), share(0.9), share(0.5), sum(1 for v in vs if v <= 0) / len(vs)))
    report_final(tot, final, finalviol, finallp)

def report_final(tot, final, finalviol, finallp):
    print()
    print('FINISHED CUTS (gomoryCut): cuts', tot['finalcuts'], 'cut-point evaluations', tot['finalevals'], 'tight (<1e-9)', tot['finaltight'])
    print('violations of finished cuts', len(finalviol)); [print('  ', v) for v in finalviol[:40]]
    keys = sorted({k for (k, _) in final})
    for k in keys:
        row = {r: c for ((kk, r), c) in final.items() if kk == k}
        print('  ', k, dict(sorted(row.items())))
    for k in keys:
        vs = sorted(v for (kk, v) in finallp if kk == k)
        if not vs: continue
        def share(t): return sum(1 for v in vs if v >= t) / len(vs)
        print('   LP-point violation of finished cuts', k, 'n', len(vs), 'min %.3g median %.3g' % (vs[0], vs[len(vs) // 2]),
              '>=0.99: %.3f  >=0.9: %.3f  >=0.5: %.3f  <=0: %.3f' % (share(0.99), share(0.9), share(0.5), sum(1 for v in vs if v <= 0) / len(vs)))

if __name__ == '__main__':
    main()
