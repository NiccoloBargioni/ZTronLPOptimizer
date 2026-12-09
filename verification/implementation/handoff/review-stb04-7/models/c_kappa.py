from fractions import Fraction as F
import random, importlib.util, sys
def lu(B):
    (a,bb),(c,d) = B
    p = abs(c) > abs(a)
    if p: (a,bb),(c,d) = (c,d),(a,bb)
    l = c/a; u22 = d - l*bb
    def solve(r):
        r0, r1 = (r[1], r[0]) if p else (r[0], r[1])
        x2 = (r1 - l*r0)/u22
        return [(r0 - bb*x2)/a, x2]
    return solve
def kappa(B):
    (a,b),(c,d) = [[F(v) for v in r] for r in B]
    det = a*d-b*c
    inv = [[d/det, -b/det],[-c/det, a/det]]
    n1 = max(abs(a)+abs(b), abs(c)+abs(d)); n2 = max(abs(inv[0][0])+abs(inv[0][1]), abs(inv[1][0])+abs(inv[1][1]))
    return float(n1*n2), inv
random.seed(7)
found = None
for t in range(400000):
    a,bb,c = (random.uniform(0.5,2) for _ in range(3))
    eta = 10**random.uniform(-9,-7.5)
    d = bb*c/a + eta
    B = [[a,bb],[c,d]]
    x0 = [random.uniform(0.5,2), random.uniform(0.5,2)]
    b = [a*x0[0]+bb*x0[1], c*x0[0]+d*x0[1]]
    solve = lu(B); x = solve(b)
    det = F(a)*F(d)-F(bb)*F(c)
    xs = [(F(b[0])*F(d)-F(bb)*F(b[1]))/det, (F(a)*F(b[1])-F(c)*F(b[0]))/det]
    err = max(abs(float(F(x[i])-xs[i])) for i in range(2))
    k,_ = kappa(B)
    if err > 1.2e-7 and (found is None or k < found[0]):
        found = (k, B, b, x, xs, err)
k, B, b, x, xs, err = found
print("kappa_inf", k); print("B", B); print("b", b); print("xhat", x); print("x*", [float(v) for v in xs]); print("err", err)
solve = lu(B); cur = list(x)
for it in range(3):
    r = [F(b[i]) - F(B[i][0])*F(cur[0]) - F(B[i][1])*F(cur[1]) for i in range(2)]
    dl = solve([float(v) for v in r]); cur = [cur[i]+dl[i] for i in range(2)]
    print("call", it+1, "returned", max(abs(float(v)) for v in r), "x", cur, "move from xhat", [cur[i]-x[i] for i in range(2)])
