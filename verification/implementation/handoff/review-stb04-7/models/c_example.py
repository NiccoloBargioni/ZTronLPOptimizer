from fractions import Fraction as F
import random
def lu_solve(B, b):
    # 2x2 partial pivoting GE in doubles; returns x and factors for reuse
    (a,bb),(c,d) = B
    p = 0
    if abs(c) > abs(a):
        p = 1
        (a,bb),(c,d) = (c,d),(a,bb)
    l = c / a
    u22 = d - l*bb
    def solve(r):
        r0, r1 = (r[1], r[0]) if p else (r[0], r[1])
        y1 = r1 - l*r0
        x2 = y1 / u22
        x1 = (r0 - bb*x2) / a
        return [x1, x2]
    return solve(b), solve
def exact_res(B, x, b):
    return [F(b[i]) - F(B[i][0])*F(x[0]) - F(B[i][1])*F(x[1]) for i in range(2)]
random.seed(1)
best=None
for t in range(200000):
    a = random.uniform(0.5,2); bb = random.uniform(0.5,2); c = random.uniform(0.5,2)
    eta = 10**random.uniform(-11,-9)
    d = bb*c/a + eta   # nearly singular
    B = [[a,bb],[c,d]]
    x0 = [random.uniform(0.5,2), random.uniform(0.5,2)]; b = [a*x0[0]+bb*x0[1], c*x0[0]+d*x0[1]]
    x, solve = lu_solve(B, b)
    # exact solution
    det = F(a)*F(d) - F(bb)*F(c)
    xs = [(F(b[0])*F(d) - F(bb)*F(b[1]))/det, (F(a)*F(b[1]) - F(c)*F(b[0]))/det]
    if max(abs(float(v)) for v in xs) > 10: continue
    err = max(abs(float(F(x[i]) - xs[i])) for i in range(2))
    if best is None or err > best[0]:
        best = (err, B, b, x, xs)
err, B, b, x, xs = best
print("B=", [[v.hex() for v in row] for row in B]); print("B=", B)
print("b=", b)
print("xhat=", x); print("x*  =", [float(v) for v in xs]); print("err", err)
_, solve = lu_solve(B, b)
cur = list(x)
for it in range(3):
    r = exact_res(B, cur, b)
    rn = max(abs(float(v)) for v in r)
    dl = solve([float(v) for v in r])
    cur = [cur[i] + dl[i] for i in range(2)]
    print("call", it+1, "returned", rn, "x->", cur, "err", max(abs(float(F(cur[i]) - xs[i])) for i in range(2)))
