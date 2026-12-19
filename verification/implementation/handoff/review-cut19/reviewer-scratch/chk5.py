# Step 6 as written, on  0.1*z + 0.1*x1 - 0.1*x2 <= b :  z integer in [0,10], x1, x2 integer in [L, L+10]
from fractions import Fraction as F
import math
def substitute_integers(cols, coefs, rhs, xl, xu, x):
    terms = []
    for j, a in zip(cols, coefs):
        if a == 0: continue
        lower, upper = math.floor(xl[j]), math.ceil(xu[j])
        lower, upper = float(lower), float(upper)
        rng = upper - lower
        if (upper - x[j]) < (x[j] - lower):
            terms.append((j, -a, True, rng)); rhs -= a * upper
        else:
            terms.append((j, a, False, rng)); rhs -= a * lower
    return terms, rhs
L = 6e15
b = math.nextafter(0.3, 1.0)            # 0.30000000000000004 = fl(0.1*3)
xl = [0.0, L, L]; xu = [10.0, L + 10, L + 10]
xs = [2.5, L + 1, L + 1]
base_at_xs = F(0.1)*F(xs[0]) + F(0.1)*F(xs[1]) - F(0.1)*F(xs[2])
print("b =", repr(b), " point x* satisfies the base:", base_at_xs <= F(b))
terms, rhs = substitute_integers([0, 1, 2], [0.1, 0.1, -0.1], b, xl, xu, xs)
print("terms:", terms); print("stored rhs' =", repr(rhs), " exact rhs' =", float(F(b) - F(0.1)*F(L) + F(0.1)*F(L)))
delta = 0.1
beta = rhs / delta; fl = math.floor(beta); f = beta - fl
print("delta = 0.1: beta =", beta, "f =", f, "tried:", 0.05 <= f <= 0.95)
co = []
for j, a, comp, r in terms:
    ab = a / delta; fj = ab - math.floor(ab)
    co.append(math.floor(ab) + max(0.0, fj - f) / (1 - f))
print("cut in the substituted space:", co, "<=", fl)
xbar_s = [xs[0] - 0, xs[1] - L, xs[2] - L]
print("violation at x*:", sum(c*v for c, v in zip(co, xbar_s)) - fl)
# undone: all three shifted
rhs_cut = fl + co[0]*0.0 + co[1]*L + co[2]*L
print("cut on the columns: %g*z + %g*x1 + %g*x2 <= %r ; relaxation 1e-9*(1+|rhs|) = %g" % (co[0], co[1], co[2], rhs_cut, 1e-9*(1+abs(rhs_cut))))
p = [3.0, L, L]
print("point (3, L, L): base holds exactly:", F(0.1)*3 + F(0.1)*F(L) - F(0.1)*F(L) <= F(b), "; cut activity", co[0]*p[0] + co[1]*p[1] + co[2]*p[2], "> rhs", rhs_cut)
# how small can the bound be?  stored rhs' = b rounded to a multiple of ulp(0.1*L)
for e in range(40, 53):
    Lm = float(2**e)
    for k in range(1, 40):
        t = F(0.1) * k; bb = float(t)
        if F(bb) < t: bb = math.nextafter(bb, math.inf)
        r = (bb - 0.1*Lm) + 0.1*Lm
        for d in (0.1, 0.05, 0.025, 0.0125):
            be = r / d; fl2 = math.floor(be); ff = be - fl2
            true_floor = math.floor(F(bb) / F(d))
            if 0.05 <= ff <= 0.95 and fl2 < true_floor:
                print("smallest power of two for L with a flip: 2^%d = %g (b = %r, delta = %g: stored floor %d, exact %d)" % (e, Lm, bb, d, fl2, true_floor)); break
        else: continue
        break
    else: continue
    break
