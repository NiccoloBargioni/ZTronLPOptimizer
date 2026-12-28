#!/usr/bin/env python3
"""Prototype of the joint pay (REP-CUTS): reads the dump of ZZCutsFamily, takes every refused row with its raw
numbers, pays its free columns together and writes a dump of the cuts so won for check06.py."""
import json, math, struct, sys
from fractions import Fraction as Fr
from collections import Counter
INF = math.inf
TINY = 5e-324
CERT = 2.0 ** -968
def dbl(h): return struct.unpack('>d', bytes.fromhex(h.zfill(16)))[0]
def hx(d): return format(struct.unpack('>Q', struct.pack('>d', d))[0], 'x')
def rem(x, y, s):
    yp = s - x; xp = s - yp
    return (x - xp) + (y - yp)
def upsum(x, y):
    s = x + y
    return math.nextafter(s, INF) if rem(x, y, s) > 0 else s
def prem(x, y, p):          # fma(x, y, -p)
    if not (math.isfinite(x) and math.isfinite(y) and math.isfinite(p)): return math.nan
    return float(Fr(x) * Fr(y) - Fr(p))
def upprod(x, y):
    p = x * y
    if x == 0 or y == 0: return p
    return math.nextafter(p, INF) if (prem(x, y, p) > 0 or p < CERT) else p
def upquot(x, y):
    q = x / y
    if x == 0: return q
    if not math.isfinite(q): return q
    unc = q * y < CERT or abs(q) < 2.2250738585072014e-308
    return math.nextafter(q, INF) if (Fr(x) - Fr(q) * Fr(y) > 0 or unc) else q
def add(gamma, factor, sign, value, error):
    p = gamma * factor
    lost = abs(prem(gamma, factor, p))
    if abs(p) < CERT and gamma != 0 and factor != 0: lost = upsum(lost, TINY)
    s = value + sign * p
    lost = upsum(lost, abs(rem(value, sign * p, s)))
    return s, upsum(error, lost)
def addProduct(x, y, st):
    high, low, error = st
    p = x * y
    if p == 0 and (x == 0 or y == 0): return st
    r = prem(x, y, p)
    s = high + p
    e = rem(high, p, s)
    g = e + r
    t = low + g
    error = upsum(error, abs(rem(e, r, g)))
    error = upsum(error, abs(rem(low, g, t)))
    if abs(p) < CERT: error = upsum(error, TINY)
    if not math.isfinite(error): error = INF
    return (s, t, error)

class Sub: pass

def joint(sub, A, lb, ub, free, status, n, m, cutrows, opt, why):
    c, E, C, EC = sub.c[:], sub.e[:], sub.C, sub.EC
    largest = max([abs(v) for v in c] + [0.0])
    floor = 2e-6 / 1 * largest * 1.0
    floor = opt['floor'] * largest
    F0 = [k for k in range(n) if free[k] and E[k] != 0]
    if not F0: why['no error']+=1; return None
    if not all(math.isfinite(c[k]) and math.isfinite(E[k]) and E[k] >= 0 for k in F0): why['notfinite']+=1; return None
    def allowed(i):
        if not (math.isfinite(lb[i]) or math.isfinite(ub[i])): return False
        if opt['rows'] == 'cut': return i in cutrows
        if opt['rows'] == 'tight': return status[n + i] != 0 or i in cutrows
        return True
    # closure
    F = set(F0); rows = set(); queue = list(F0)
    while queue:
        k = queue.pop()
        for i in range(m):
            if i in rows or A[i][k] == 0 or not allowed(i): continue
            rows.add(i)
            for j in range(n):
                if free[j] and A[i][j] != 0 and j not in F:
                    F.add(j); queue.append(j)
    F = sorted(F); rows = sorted(rows); p = len(F)
    if p > opt['limit']: why['too many columns']+=1; return None
    if len(rows) < p: why['fewer rows than columns']+=1; return None
    # complete pivoting for the rows
    W = {i: [A[i][k] for k in F] for i in rows}
    def two(i): return math.isfinite(lb[i]) and math.isfinite(ub[i])
    scale = {i: max(abs(v) for v in W[i]) for i in rows}
    weight = {i: (1.0 if two(i) else opt['onesided']) * (1.0 if status[n+i] != 0 else opt['slackrow']) for i in rows}
    left = set(range(p)); S = []
    avail = set(rows)
    for step in range(p):
        best = None
        for i in sorted(avail):
            for q in sorted(left):
                v = abs(W[i][q]) / scale[i]
                if v < 2.0 ** -40: continue
                v *= weight[i]
                if best is None or v > best[0]: best = (v, i, q)
        if best is None: why['rank']+=1; return None
        _, i, q = best
        S.append(i); avail.discard(i); left.discard(q)
        for i2 in avail:
            f = W[i2][q] / W[i][q]
            if f != 0:
                W[i2] = [a - f * b for a, b in zip(W[i2], W[i])]
                W[i2][q] = 0.0
    S.sort()
    X = [i for i in rows if i not in S] if opt['extra'] else []
    # inverse Y of T: T[k][a] = A[S[a]][F[k]]
    M = [[A[S[a]][F[k]] for a in range(p)] + [1.0 if b == k else 0.0 for b in range(p)] for k in range(p)]
    for col in range(p):
        piv = max(range(col, p), key=lambda r: abs(M[r][col]))
        if M[piv][col] == 0: why['singular']+=1; return None
        M[col], M[piv] = M[piv], M[col]
        d = M[col][col]
        M[col] = [v / d for v in M[col]]
        for r in range(p):
            if r != col and M[r][col] != 0:
                f = M[r][col]
                M[r] = [a - f * b for a, b in zip(M[r], M[col])]
                M[r][col] = 0.0
    Y = [M[a][p:] for a in range(p)]        # Y[a][k]
    if not all(math.isfinite(v) for r in Y for v in r): why['singular']+=1; return None
    G = [[0.0] * p for _ in range(p)]
    for k in range(p):
        for l in range(p):
            st = (-1.0 if k == l else 0.0, 0.0, 0.0)
            for a in range(p): st = addProduct(A[S[a]][F[k]], Y[a][l], st)
            G[k][l] = upsum(upsum(abs(st[0]), abs(st[1])), st[2])
    Z = [q for q in range(p) if upsum(abs(c[F[q]]), E[F[q]]) < floor] if opt['zero'] else []
    L = [q for q in range(p) if q not in Z]
    R = S + X; r = len(R)
    s = [0 if two(i) else (1 if math.isfinite(lb[i]) else -1) for i in R]
    needed = [2 * sum(abs(Y[a][k]) * (E[F[k]] + 2.0 ** -50 * abs(c[F[k]]) + 2.0 ** -1000) for k in range(p)) for a in range(p)] + [0.0] * len(X)
    base = [-sum(Y[a][k] * c[F[k]] for k in Z) for a in range(p)] + [0.0] * len(X)
    gens = [[Y[a][l] for a in range(p)] + [0.0] * len(X) for l in L]
    for q, i in enumerate(X):
        gens.append([-sum(Y[a][k] * A[i][F[k]] for k in range(p)) for a in range(p)] + [1.0 if q2 == q else 0.0 for q2 in range(len(X))])
    size = [max(abs(A[i][k]) for k in F) for i in R]
    for attempt in range(opt['tries']):
        # lam[a] = s (need + u), u >= 0 for a row with one side; free for one with two.
        lam = [s[a] * (opt['room'] * needed[a]) for a in range(r)]
        # Z equations: sum_a A[R[a]][F[q]] lam[a] = -c
        one = [a for a in range(r) if s[a] != 0]; twos = [a for a in range(r) if s[a] == 0]
        M = []
        for q in Z:
            row = [A[R[a]][F[q]] / size[a] * (s[a] if s[a] != 0 else 1) for a in range(r)]
            rhs = -c[F[q]] - sum(A[R[a]][F[q]] * lam[a] for a in one)
            M.append(row + [rhs])
        basic = [-1] * len(M)
        def pivot(e, col):
            d = M[e][col]; M[e] = [v / d for v in M[e]]; M[e][col] = 1.0
            for o in range(len(M)):
                if o != e and M[o][col] != 0:
                    f = M[o][col]; M[o] = [v - f * w for v, w in zip(M[o], M[e])]; M[o][col] = 0.0
            basic[e] = col
        # two-sided rows into the basis first
        openE = list(range(len(M)))
        cand = twos[:]
        while openE and cand:
            v, e, col = max((abs(M[e][col]), e, col) for e in openE for col in cand)
            if v < 2.0 ** -40: break
            pivot(e, col); openE.remove(e); cand.remove(col)
        for e in openE:
            if M[e][-1] < 0: M[e] = [-v for v in M[e]]
        # phase 1 over the others
        ok = True
        bigrhs = max([M[e][-1] for e in openE] + [0.0])
        it = 0
        while openE:
            it += 1
            if it > opt['pivots']: ok = False; break
            infeas = [e for e in openE if basic[e] == -1]
            left_ = sum(M[e][-1] for e in infeas)
            if not infeas or left_ <= 2.0 ** -30 * bigrhs: break
            red = {col: sum(M[e][col] for e in infeas) for col in one if col not in basic}
            col = max(red, key=lambda q: red[q], default=None)
            if col is None or red[col] < 2.0 ** -30: ok = False; break
            best = min(((M[e][-1] / M[e][col], e) for e in openE if M[e][col] > 2.0 ** -40), default=None)
            if best is None: ok = False; break
            pivot(best[1], col)
        if not ok: why['signs']+=1; return None
        for e in range(len(M)):
            col = basic[e]
            if col == -1: continue
            u = M[e][-1] / size[col]
            if s[col] != 0: lam[col] = s[col] * (opt['room'] * needed[col] + max(0.0, u))
            else: lam[col] = u
        # targets
        target = [0.0] * p; Et = [0.0] * p
        for q in range(p):
            v, e = c[F[q]], E[F[q]]
            for a in range(r): v, e = add(lam[a], A[R[a]][F[q]], 1.0, v, e)
            if q in Z: target[q] = 0.0; Et[q] = upsum(e, abs(v))
            else: target[q] = v; Et[q] = e
        z = Et[:]
        good = False
        for it in range(50):
            z2 = [ (Et[k] + sum(G[k][l] * z[l] for l in range(p))) * (1 + 2.0 ** -10) + 2.0 ** -1000 for k in range(p)]
            def test(z):
                for k in range(p):
                    t = Et[k]
                    for l in range(p): t = upsum(t, upprod(G[k][l], z[l]))
                    if not t < z[k]: return False
                return True
            z = z2
            if test(z): good = True; break
            if not all(math.isfinite(v) for v in z): break
        if not good: why['condition']+=1; return None
        N = []
        for a in range(p):
            t = 0.0
            for k in range(p): t = upsum(t, upprod(abs(Y[a][k]), z[k]))
            N.append(t)
        N += [0.0] * len(X)
        if all(s[a] == 0 or s[a] * lam[a] >= N[a] for a in range(r)): break
        needed = [4 * v for v in N]
    else:
        why['signs after tries']+=1; return None
    inF = set(F)
    cost = 0.0
    for a in range(r):
        i = R[a]
        if lam[a] == 0 and N[a] == 0: continue
        for j in range(n):
            if A[i][j] == 0 or j in inF: continue
            c[j], E[j] = add(lam[a], A[i][j], 1.0, c[j], E[j])
            E[j] = upsum(E[j], upprod(N[a], abs(A[i][j])))
        if lb[i] == ub[i] or lam[a] - N[a] >= 0 and math.isfinite(lb[i]): b = lb[i]
        elif lam[a] + N[a] <= 0 and math.isfinite(ub[i]): b = ub[i]
        else: b = None
        if b is not None:
            C, EC = add(lam[a], b, 1.0, C, EC)
            EC = upsum(EC, upprod(N[a], abs(b)))
        else:
            EC = upsum(EC, upprod(upsum(abs(lam[a]), N[a]), max(abs(lb[i]), abs(ub[i]))))
    for q in range(p): c[F[q]], E[F[q]] = target[q], 0.0
    if not (math.isfinite(C) and math.isfinite(EC)) or not all(map(math.isfinite, c)) or not all(map(math.isfinite, E)):
        why['not finite after']+=1; return None
    o = Sub(); o.c, o.e, o.C, o.EC, o.relax = c, E, C, EC, sub.relax
    o.info = (p, len(rows), len(Z), max(abs(v) for v in lam), max(N))
    return o

def weakened(sub, xl, xu):
    off = upsum(sub.EC, sub.relax)
    cols, coefs = [], []
    for k in range(len(sub.c)):
        c, e = sub.c[k], sub.e[k]
        if c == 0 and e == 0: continue
        moved = c
        if e != 0:
            if math.isfinite(xl[k]):
                moved = upsum(c, e); step = upsum(upsum(moved, -c), e); off = upsum(off, upprod(step, max(0.0, -xl[k])))
            elif math.isfinite(xu[k]):
                moved = -upsum(-c, e); step = upsum(upsum(c, -moved), e); off = upsum(off, upprod(step, max(0.0, xu[k])))
            else: return None
        if moved != 0: cols.append(k); coefs.append(moved)
    s = 1 + sub.C
    base = math.nextafter(s, -INF) if rem(1.0, sub.C, s) < 0 else s
    d = base - off
    lower = math.nextafter(d, -INF) if rem(base, -off, d) < 0 else d
    if not math.isfinite(lower): return None
    return cols, coefs, lower

def loweredBound(lower, a, bound):
    ex = Fr(lower) - Fr(a) * Fr(bound)
    r = float(ex)
    if Fr(r) <= ex: return r if Fr(a * bound) == Fr(a) * Fr(bound) else math.nextafter(r, -INF)
    return math.nextafter(r, -INF)

def clean(cut, xl, xu, x):
    cols, coefs, lower = cut
    if not coefs: return None
    largest = max(abs(a) for a in coefs); floor = FLOOR * largest
    oc, oa = [], []
    for j, a in zip(cols, coefs):
        if abs(a) >= floor: oc.append(j); oa.append(a); continue
        dropAt, raiseAt = (xu[j], xl[j]) if a > 0 else (xl[j], xu[j])
        if not (math.isfinite(dropAt) or math.isfinite(raiseAt)): return None
        dc = abs(a) * ((dropAt - x[j]) if a > 0 else (x[j] - dropAt))
        rc = (floor - abs(a)) * ((x[j] - raiseAt) if a > 0 else (raiseAt - x[j]))
        if math.isfinite(dropAt) and not (math.isfinite(raiseAt) and rc < dc): lower = loweredBound(lower, a, dropAt)
        else:
            r = floor if a > 0 else -floor
            lower = loweredBound(loweredBound(lower, a, raiseAt), -r, raiseAt); oc.append(j); oa.append(r)
    if not oc or not math.isfinite(lower): return None
    lower -= 1e-9 * (1 + abs(lower))
    return oc, oa, lower
FLOOR = 2.0 / 1e6

def main():
    path, out = sys.argv[1], sys.argv[2]
    opt = {'rows': 'tight', 'limit': 16, 'onesided': 0.125, 'slackrow': 1.0, 'zero': True, 'tries': 5, 'sweeps': 32, 'floor': FLOOR, 'extra': 1, 'aim': 0.5, 'scaled': 1, 'debug': -1, 'room': 1.0, 'pivots': 50}
    for a in sys.argv[3:]:
        k, v = a.split('='); opt[k] = type(opt[k])(eval(v)) if not isinstance(opt[k], str) else v
    stages = opt.pop('stages') if 'stages' in opt else None
    why = {}
    total, won, wonviol = Counter(), Counter(), Counter()
    f = open(out, 'w'); detail = []
    for line in open(path):
        p = json.loads(line); n, m = p['n'], p['m']; hit = False; A = None
        cases = []
        for case in p['cases']:
            keep = []
            for cut in case['cuts']:
                if cut['row'] != 'ok' or 'refusal' not in cut: continue
                kind = cut['refusal'].split('(')[0]
                tag = f"{case['kind']}|{'exact' if case['off'] == 0 else 'off'}|{kind}"
                total[tag] += 1
                if A is None: A = [[dbl(h) for h in r] for r in p['A']]
                xl, xu = [dbl(h) for h in case['bl']], [dbl(h) for h in case['bu']]
                lb, ub = [dbl(h) for h in case['lb']], [dbl(h) for h in case['ub']]
                x = [dbl(h) for h in case['x']]
                free = [a == -INF and b == INF for a, b in zip(xl, xu)]
                raw = cut['raw']; sub = Sub()
                sub.c, sub.e = [dbl(h) for h in raw['c']], [dbl(h) for h in raw['e']]
                sub.C, sub.EC, sub.relax = dbl(raw['C']), dbl(raw['EC']), dbl(raw['relax'])
                w = why.setdefault(tag, Counter())
                r = None
                for rows in opt['rows'].split('+'):
                    o = dict(opt); o['rows'] = rows; o['id'] = p['id']; w1 = Counter()
                    r1 = joint(sub, A, lb, ub, free, case['status'], n, m, set(raw['rows']), o, w1)
                    if r1 is None: w[rows + ': ' + next(iter(w1))] += 1; continue
                    wc = weakened(r1, xl, xu)
                    if wc is None: w[rows + ': weakened none'] += 1; continue
                    cc = clean(wc, xl, xu, x)
                    if cc is None: w[rows + ': cleaned'] += 1; continue
                    r = r1; w[rows + ': won'] += 1; break
                if r is None: continue
                won[tag] += 1
                v = cc[2] - sum(a * x[j] for j, a in zip(cc[0], cc[1]))
                if v > 0.99: wonviol[tag] += 1
                detail.append((p['id'], case['kind'], case['off'], cut['col'], kind, v, r.info))
                keep.append({'col': cut['col'], 'cand': cut['cand'], 'row': 'ok', 'cols': cc[0], 'coef': [hx(a) for a in cc[1]], 'lower': hx(cc[2]), 'viol': hx(v)})
            if keep:
                c2 = {k: case[k] for k in case if k != 'cuts'}; c2['cuts'] = keep; cases.append(c2)
        if cases:
            q = {k: p[k] for k in p if k != 'cases'}; q['cases'] = cases; f.write(json.dumps(q) + '\n')
    for tag in sorted(total):
        print(f"{tag}: {won[tag]} of {total[tag]} won, {wonviol[tag]} violated by more than 0.99 at the point; {dict(why[tag])}")
    json.dump(detail, open(out + '.detail.json', 'w'))
main()
