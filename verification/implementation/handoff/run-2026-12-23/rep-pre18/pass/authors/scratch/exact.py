# exact.py <file>: each model (JSON lines, numbers as hex doubles) in exact rational arithmetic, as stored and with every
# side and bound moved out by share*max(1,|b|): no point, optimum, or unbounded. Bland's rule on Fractions.
import json, sys
from fractions import Fraction as Q
def num(s): return None if s in ('inf', '-inf') else Q(float.fromhex(s))
def solve(rows, rl, ru, c, xl, xu):
    n = len(c); cols = []; const = [Q(0)] * n          # x_j = const_j + sum over (k, sign)
    G, h, upper = [], [], []
    for j in range(n):
        if xl[j] is not None:
            const[j] = xl[j]; cols.append((j, 1))
            if xu[j] is not None: upper.append((len(cols) - 1, xu[j] - xl[j]))
        elif xu[j] is not None: const[j] = xu[j]; cols.append((j, -1))
        else: cols += [(j, 1), (j, -1)]
    for i, r in enumerate(rows):
        base = sum(r[j] * const[j] for j in range(n)); line = [r[j] * s for j, s in cols]
        if ru[i] is not None: G.append(line); h.append(ru[i] - base)
        if rl[i] is not None: G.append([-v for v in line]); h.append(base - rl[i])
    for k, u in upper: G.append([Q(int(t == k)) for t in range(len(cols))]); h.append(u)
    m, N = len(G), len(cols); T, basis = [], []; art = [i for i in range(m) if h[i] < 0]
    for i in range(m):
        neg = h[i] < 0; f = -1 if neg else 1
        T.append([f * v for v in G[i]] + [Q(f * int(k == i)) for k in range(m)] + [Q(int(neg and a == i)) for a in art] + [f * h[i]])
        basis.append(N + m + art.index(i) if neg else N + i)
    W = N + m + len(art)
    def run(cost, allowed):
        z = cost[:] + [Q(0)]
        for i, b in enumerate(basis):
            if z[b] != 0: f = z[b]; z = [a - f * t for a, t in zip(z, T[i])]
        while True:
            e = next((j for j in range(allowed) if z[j] < 0), None)
            if e is None: return 'optimal', -z[-1]
            best = None
            for i in range(m):
                if T[i][e] > 0:
                    q = T[i][-1] / T[i][e]
                    if best is None or q < best[0] or (q == best[0] and basis[i] < basis[best[1]]): best = (q, i)
            if best is None: return 'unbounded', None
            r = best[1]; p = T[r][e]; T[r] = [v / p for v in T[r]]
            for i in range(m):
                if i != r and T[i][e] != 0: f = T[i][e]; T[i] = [a - f * t for a, t in zip(T[i], T[r])]
            if z[e] != 0: f = z[e]; z = [a - f * t for a, t in zip(z, T[r])]
            basis[r] = e
    if art:
        s, v = run([Q(0)] * (N + m) + [Q(1)] * len(art), W)
        if v > 0: return 'no point', v
        for i in range(m):                       # an artificial left in the basis at 0
            if basis[i] >= N + m:
                e = next((j for j in range(N + m) if T[i][j] != 0), None)
                if e is None: continue
                p = T[i][e]; T[i] = [v / p for v in T[i]]
                for k in range(m):
                    if k != i and T[k][e] != 0: f = T[k][e]; T[k] = [a - f * t for a, t in zip(T[k], T[i])]
                basis[i] = e
    s, v = run([c[j] * sg for j, sg in cols] + [Q(0)] * (m + len(art)), N + m)
    return s, None if v is None else v + sum(c[j] * const[j] for j in range(n))
def moved(b, d, share): return [None if v is None else v + d * share * max(Q(1), abs(v)) for v in b]
def show(r): return r[0] + ('' if r[1] is None else ' %.6g' % float(r[1]))
if __name__ == '__main__':
    for line in open(sys.argv[1]):
        if not line.startswith('{'): continue
        d = json.loads(line); M = [[num(v) for v in r] for r in d['rows']]
        b = {k: [num(v) for v in d[k]] for k in ('rl', 'ru', 'c', 'xl', 'xu')}
        out = []
        for share in (Q(0), Q(1, 10**7), Q(1, 10**6)):
            out.append(show(solve(M, moved(b['rl'], -1, share), moved(b['ru'], 1, share), b['c'], moved(b['xl'], -1, share), moved(b['xu'], 1, share))))
        print(d['name'], '| as stored:', out[0], '| sides out by 1e-7:', out[1], '| by 1e-6 (the checker):', out[2])
