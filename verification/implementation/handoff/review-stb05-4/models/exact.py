# Exact checks for the review of STB-05.4 (questions A and D). Engine convention:
# variables z = (x, s), rows A x - s = 0, logical column -e_i, d_j = c_j - a_j^T y,
# d_{n+i} = c_{n+i} + y_i with B^T y = c_B.
from fractions import Fraction as F
from itertools import combinations, product

INF = None

def solve(M, b):
    n = len(M); A = [row[:] + [b[i]] for i, row in enumerate(M)]
    for c in range(n):
        p = next((r for r in range(c, n) if A[r][c] != 0), None)
        if p is None: return None
        A[c], A[p] = A[p], A[c]
        for r in range(n):
            if r != c and A[r][c] != 0:
                f = A[r][c] / A[c][c]
                A[r] = [a - f * b2 for a, b2 in zip(A[r], A[c])]
    return [A[i][n] / A[i][i] for i in range(n)]

def col(A, j, n, m):
    return [A[i][j] for i in range(m)] if j < n else [F(-1) if i == j - n else F(0) for i in range(m)]

def box(lo, up):
    if lo is None and up is None: return (F(-1000), F(1000))
    if up is None: return (F(0), F(1))
    if lo is None: return (F(-1), F(0))
    return (F(0), F(0))

def values(A, n, m, basis, nb_vals):
    rhs = [sum(-col(A, j, n, m)[i] * v for j, v in nb_vals.items()) for i in range(m)]
    B = [[col(A, j, n, m)[i] for j in basis] for i in range(m)]
    xb = solve(B, rhs)
    if xb is None: return None
    z = dict(nb_vals); z.update(zip(basis, xb)); return [z[j] for j in range(n + m)]

def duals(A, c, n, m, basis):
    BT = [[col(A, j, n, m)[i] for i in range(m)] for j in basis]
    y = solve(BT, [c[j] for j in basis])
    d = [F(0) if j in basis else c[j] - sum(A[i][j] * y[i] for i in range(m)) for j in range(n)]
    d += [F(0) if n + i in basis else c[n + i] + y[i] for i in range(m)]
    return y, d

def subproblem_min(A, c, lo, up, n, m):
    bx = [box(lo[j], up[j]) for j in range(n + m)]
    best = None
    for basis in combinations(range(n + m), m):
        nbs = [j for j in range(n + m) if j not in basis]
        for ends in product(*[(bx[j][0], bx[j][1]) for j in nbs]):
            z = values(A, n, m, list(basis), dict(zip(nbs, ends)))
            if z is None: continue
            if all(bx[j][0] <= z[j] <= bx[j][1] for j in range(n + m)):
                obj = sum(c[j] * z[j] for j in range(n + m))
                if best is None or obj < best[0]: best = (obj, z, basis)
    return best, bx

def handed_on(A, c, lo, up, n, m, basis):
    y, d = duals(A, c, n, m, list(basis))
    nb = {}
    for j in range(n + m):
        if j in basis: continue
        if lo[j] is not None and up[j] is not None: nb[j] = lo[j] if d[j] >= 0 else up[j]
        elif lo[j] is not None: nb[j] = lo[j]
        elif up[j] is not None: nb[j] = up[j]
        else: nb[j] = F(0)
    z = values(A, n, m, list(basis), nb)
    return z, d

def ray(A, n, m, basis, q, sign):
    # nonbasic q moves by sign*t; basic values change by -B^{-1} a_q * sign
    B = [[col(A, j, n, m)[i] for j in basis] for i in range(m)]
    a = col(A, q, n, m)
    w = solve(B, a)
    r = [F(0)] * (n + m); r[q] = F(sign)
    for k, j in enumerate(basis): r[j] = -w[k] * sign
    return r

def report(name, A, c, lo, up, n, m):
    print("==", name)
    zero = [F(0) if lo[j] is None or lo[j] <= 0 else lo[j] for j in range(n + m)]
    allb = list(range(n, n + m))
    z0, d0 = handed_on(A, c, lo, up, n, m, allb)
    pinf = sum(max(F(0), (lo[j] - z0[j]) if lo[j] is not None else F(0)) + max(F(0), (z0[j] - up[j]) if up[j] is not None else F(0)) for j in range(n + m))
    dinf = sum(max(F(0), -d0[j]) if (lo[j] is not None and up[j] is None) else (max(F(0), d0[j]) if (up[j] is not None and lo[j] is None) else (abs(d0[j]) if lo[j] is None and up[j] is None else F(0))) for j in range(n + m) if j not in allb)
    print("all-logical: z", z0, "d", d0, "primal infeasibility", pinf, "dual infeasibility after flips", dinf)
    best, bx = subproblem_min(A, c, lo, up, n, m)
    print("boxes", bx)
    print("subproblem min", best[0], "at", best[1], "basis", best[2])
    z, d = handed_on(A, c, lo, up, n, m, best[2])
    print("handed on: z", z, "d", d)
    return best, z, d

# A: the row's model, no scaling: min -x, x - y <= 1, x, y >= 0
A = [[F(1), F(-1)]]; c = [F(-1), F(0), F(0)]
lo = [F(0), F(0), None]; up = [None, None, F(1)]
best, z, d = report("row's model", A, c, lo, up, 2, 1)
r = ray(A, 2, 1, list(best[2]), 0, +1)
print("ray from basis", best[2], "x entering up:", r, "cost along ray", sum(ci * ri for ci, ri in zip(c, r)))

# A: sixteenths, scaled: column factors (4, 1/4), row factor 1/4: a'_ij = r_i a_ij s_j, c'_j = c_j s_j
s = [F(4), F(1, 4)]; rf = F(1, 4)
A16 = [[F(1), F(-16)]]
As = [[rf * A16[0][j] * s[j] for j in range(2)]]
cs = [F(-1) * s[0], F(0) * s[1], F(0)]
print("scaled matrix", As, "scaled costs", cs, "scaled row upper", rf * 1)
los = [F(0), F(0), None]; ups = [None, None, rf * 1]
best, z, d = report("sixteenths, scaled", As, cs, los, ups, 2, 1)
r = ray(As, 2, 1, list(best[2]), 0, +1)
print("scaled ray", r, "unscaled (x, y) =", [r[0] * s[0], r[1] * s[1]], "check x - 16y =", r[0] * s[0] - 16 * r[1] * s[1], "cost", -r[0] * s[0])
# geometric-mean scaling of [1, -16]: row 1/sqrt(1*16), columns 1/(r*|a|)
print("geometric: row", F(1, 4), "cols", 1 / (F(1, 4) * 1), 1 / (F(1, 4) * 16))

# D: the row's model plus x + y >= 1
A2 = [[F(1), F(-1)], [F(1), F(1)]]; c2 = [F(-1), F(0), F(0), F(0)]
lo2 = [F(0), F(0), None, F(1)]; up2 = [None, None, F(1), None]
best, z, d = report("with x + y >= 1", A2, c2, lo2, up2, 2, 2)
pinf = sum(max(F(0), lo2[j] - z[j]) if lo2[j] is not None else F(0) for j in range(4)) + sum(max(F(0), z[j] - up2[j]) if up2[j] is not None else F(0) for j in range(4))
print("handed-on primal infeasibility", pinf)
# s2 (index 3) is at lower with d < 0: it enters upward
r = ray(A2, 2, 2, list(best[2]), 3, +1)
print("ray (s2 up):", r, "cost along ray", sum(ci * ri for ci, ri in zip(c2, r)))
# without the hand-over: what would the old path do from the all-logical start

print("== the engine's basis {y} (index 1), both cases")
for name, AA, cc, ll, uu, sf in [("row's model", A, c, lo, up, [F(1), F(1)]), ("scaled", As, cs, los, ups, s)]:
    zb = values(AA, 2, 1, [1], {0: F(1), 2: F(0)})
    print(name, "subproblem vertex with y basic, x at box upper, s at box upper:", zb, "objective", sum(ci * zi for ci, zi in zip(cc, zb)))
    z, d = handed_on(AA, cc, ll, uu, 2, 1, [1])
    rr = ray(AA, 2, 1, [1], 0, +1)
    print(name, "handed on z", z, "d", d, "ray (x up)", rr, "unscaled", [rr[0] * sf[0], rr[1] * sf[1]], "cost along", sum(ci * ri for ci, ri in zip(cc, rr)))
