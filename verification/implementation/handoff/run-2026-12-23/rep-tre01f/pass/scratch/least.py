"""least.py: exact linear programs over the part of a point (its whole numbers fixed), in fractions:
  share   the least share s of the rule's plain allowance (1e-7, 1e-7 of the row's unit) at which the part has a point at all
  beyond  the least t such that the part has a point that the rule admits (allowance with its part for rounding, taken at the point found) and
          that lies no more than t, in each column's own units, beyond the ends that rule M1 gets on the model as written, run on (whole columns
          between their bounds as written, no rounding to whole numbers); beyond1 the same with the ends of one round"""
import sys
from fractions import Fraction as F
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk
INF = tk.INF; D = F(1, 10**7); ROUND = F(22, 10**13)
def simplex(G, h, cost):
    """min cost.z over G z >= h, z free, by the dual max h.y, G'y = cost >= 0, y >= 0: a tableau of fractions, Bland's rule, the
    artificial columns weighed before everything else. Returns (value, z)."""
    N, K = len(cost), len(G)
    T = [[G[k][i] for k in range(K)] + [F(int(i == r)) for r in range(N)] + [F(cost[i])] for i in range(N)]
    basis = [K + i for i in range(N)]
    w1 = [sum(T[i][k] for i in range(N)) for k in range(K)] + [F(0)] * N      # what a unit of y_k takes off the artificials
    w2 = [F(v) for v in h] + [F(0)] * N
    while True:
        enter = next((k for k in range(K) if w1[k] > 0 or (w1[k] == 0 and w2[k] > 0)), None)
        if enter is None: break
        best = None
        for i in range(N):
            if T[i][enter] > 0:
                r = T[i][-1] / T[i][enter]
                if best is None or r < best[0] or (r == best[0] and basis[i] < basis[best[1]]): best = (r, i)
        if best is None: return None, None
        i = best[1]; p = T[i][enter]; T[i] = [v / p for v in T[i]]
        for q in range(N):
            if q != i and T[q][enter] != 0:
                f = T[q][enter]; T[q] = [a - f * b for a, b in zip(T[q], T[i])]
        f1, f2 = w1[enter], w2[enter]
        w1 = [a - f1 * b for a, b in zip(w1, T[i][:-1])]; w2 = [a - f2 * b for a, b in zip(w2, T[i][:-1])]
        if basis[i] >= K: pass
        basis[i] = enter
        for a in range(N):                                                       # an artificial column never comes back
            pass
    if any(b >= K and T[i][-1] != 0 for i, b in enumerate(basis)): return None, None
    z = [-w2[K + i] for i in range(N)]
    return sum(F(c) * v for c, v in zip(cost, z)), z
def run_on(m, rounds):
    """The ends rule M1 gets on the model as written (fractions; whole columns between their bounds, nothing rounded)."""
    l = [None if v == -INF else F(v) for v in m.l]; u = [None if v == INF else F(v) for v in m.u]
    for r in range(rounds):
        nl, nu, moved = list(l), list(u), False
        for lo, hi, es in m.rows:
            for j, a in es:
                a = F(a)
                for side, up in ((lo, False), (hi, True)):
                    if abs(side) == INF: continue
                    rest = F(0)
                    for k, b in es:
                        if k == j: continue
                        b = F(b); v = (l[k] if (b > 0) == up else u[k])
                        if v is None: rest = None; break
                        rest += b * v
                    if rest is None: continue
                    e = (F(side) - rest) / a
                    if (a > 0) == up:
                        if nu[j] is None or e < nu[j]: nu[j] = e; moved = True
                    elif nl[j] is None or e > nl[j]: nl[j] = e; moved = True
        l, u = nl, nu
        if not moved or any(a is not None and b is not None and a > b for a, b in zip(l, u)): break
    return l, u
def part(m, x):
    """(constraints with (coefficients over the continuous columns, right side, plain allowance, rounding part)), continuous columns"""
    X = [F(v) for v in x]; cols = [j for j in range(m.n) if not m.integer[j]]; at = {j: k for k, j in enumerate(cols)}; C = []
    for j in cols:
        for side, s in ((m.l[j], 1), (m.u[j], -1)):
            if abs(side) != INF:
                g = [F(0)] * len(cols); g[at[j]] = F(s); C.append((g, s * F(side), D, ROUND * abs(F(side))))
    for lo, hi, es in m.rows:
        unit = min(F(1), max(abs(F(a)) for _, a in es)); size = sum(abs(F(a) * X[j]) for j, a in es); fixed = sum(F(a) * X[j] for j, a in es if m.integer[j])
        for side, s in ((lo, 1), (hi, -1)):
            if abs(side) == INF: continue
            g = [F(0)] * len(cols)
            for j, a in es:
                if j in at: g[at[j]] = s * F(a)
            C.append((g, s * (F(side) - fixed), D * unit, ROUND * size))
    return C, cols
def share(m, x):
    C, cols = part(m, x); v, z = simplex([g + [w] for g, _, w, _ in C] + [[F(0)] * len(cols) + [F(1)]], [h for _, h, _, _ in C] + [F(0)], [0] * len(cols) + [1])
    y = [F(v) for v in x]
    for j, t in zip(cols, z): y[j] = t
    return v, m.objective(y)
def beyond(m, x, rounds):
    C, cols = part(m, x); l, u = run_on(m, rounds); X = [F(v) for v in x]; G, h, least = [], [], F(0)
    for g, b, w, r in C: G.append(g + [F(0)]); h.append(b - w * F(102, 100) - r)
    for j in range(m.n):
        if m.integer[j]:
            if l[j] is not None: least = max(least, l[j] - X[j])
            if u[j] is not None: least = max(least, X[j] - u[j])
    for k, j in enumerate(cols):
        for e, s in ((l[j], 1), (u[j], -1)):
            if e is not None: g = [F(0)] * len(cols); g[k] = F(s); G.append(g + [F(1)]); h.append(s * e)
    G.append([F(0)] * len(cols) + [F(1)]); h.append(least)
    v, z = simplex(G, h, [0] * len(cols) + [1])
    if v is None: return None, None
    y = list(X)
    for j, t in zip(cols, z): y[j] = t
    return v, m.objective(y)
if __name__ == "__main__":
    import gen, time
    from judge import read
    X = "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch/"
    A = read(X + "decide.out"); B = read(X + "after6/planted.txt"); M = {m.name: m for m in tk.read_models(X + "models/plantedmixed.txt")}
    todo = [(m, A[(m.name, "primal+det")]) for m in gen.FOUR] + [(M["plantedmixed-%d" % k], B[("plantedmixed-%d" % k, "primal+det")]) for k in (52, 63, 85, 155, 406, 772, 778, 793, 980)]
    for m, a in todo:
        x = [float(t) for t in a["x"].split(",")]; t0 = time.time(); s, o = share(m, x); b1, o1 = beyond(m, x, 1); b, o2 = beyond(m, x, 60)
        print("%-18s value %.10g | least share %.6f (value there %.10g) | beyond one round %.4g | run on %.4g | %.1f s" % (m.name, float(a["obj"]), float(s), float(o), float(b1), float(b), time.time() - t0), flush=True)
