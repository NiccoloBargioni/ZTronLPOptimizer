# What the outward rounding costs: 3*x1 + 2*x2 <= 12.5, x1 integer in [2.9999999999, 10]
# (the integers 3..10), x2 integer in [0, 10]; LP point x* = (3, 1.75), on the row.
from fractions import Fraction as F
import math, itertools

def mir(terms, rhs, delta):
    # terms: list of (a', xbar*) ; integer-only row  sum a' xbar <= rhs ; step 3 of 6.10
    beta = rhs / delta; fl = math.floor(beta); f = beta - fl
    if not (F(5,100) <= f <= F(95,100)): return None
    coefs = []
    for a, _ in terms:
        ab = a / delta; fj = ab - math.floor(ab)
        coefs.append(math.floor(ab) + max(F(0), fj - f) / (1 - f))
    viol = sum(c * xb for c, (_, xb) in zip(coefs, terms)) - fl
    norm = math.sqrt(sum(float(c) ** 2 for c in coefs))
    return coefs, fl, float(viol), (float(viol) / norm if norm > 0 else 0.0)

a = [F(3), F(2)]; b = F(25, 2); xs = [F(3), F(7, 4)]
for name, L1 in (("outward, L = floor(2.9999999999) = 2", 2), ("to the integer the bound means, L = 3", 3)):
    Ls = [F(L1), F(0)]; Us = [F(10), F(10)]
    best = None
    for comp in itertools.product((False, True), repeat=2):
        terms = []; rhs = b
        for j in range(2):
            if comp[j]:
                terms.append((-a[j], Us[j] - xs[j])); rhs -= a[j] * Us[j]
            else:
                terms.append((a[j], xs[j] - Ls[j])); rhs -= a[j] * Ls[j]
        for d in (F(3), F(2), F(3,2), F(1), F(3,4), F(1,2), F(3,8), F(1,4)):
            r = mir(terms, rhs, d)
            if r and r[2] > 0 and (best is None or r[3] > best[0]):
                # the cut on the structural columns
                cx = []; r0 = F(r[1])
                for j in range(2):
                    c = r[0][j]
                    if comp[j]: cx.append(-c); r0 -= c * Us[j]
                    else: cx.append(c); r0 += c * Ls[j]
                best = (r[3], comp, d, cx, r0)
    eff, comp, d, cx, r0 = best
    # validity over the integer points of the true model
    ok = all(cx[0]*x1 + cx[1]*x2 <= r0 for x1 in range(3, 11) for x2 in range(0, 11) if 3*x1 + 2*x2 <= b)
    print("%s: best efficacy %.4f, complemented %s, delta %s, cut %s*x1 + %s*x2 <= %s, valid %s" % (name, eff, comp, d, cx[0], cx[1], r0, ok))
