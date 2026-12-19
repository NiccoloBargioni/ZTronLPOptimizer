# A small decimal row, forcing as written, that the first test of P3 refuses though the true distance is below 1e-7 (and within sigma and rho).
from fractions import Fraction as F
best = None
for a1, a2 in [(2000, 3000), (3000, 3000), (5000, 2000), (4000, 1000), (3000, 5000)]:
    for k1 in range(0, 2000):
        s1 = "%d.%d" % (100000 + 13 * k1, k1 % 9 + 1)
        for k2 in range(0, 12):
            s2 = "%d.%d" % (100000 + 1000 * k2, (3 * k2) % 9 + 1)
            b1 = float(s1); b2 = float(s2)
            dec = F(s1) * a1 + F(s2) * a2
            ru = float(dec)
            if F(ru) != dec or not (2 ** 29 <= ru < 2 ** 30): continue
            exact = F(float(a1)) * F(b1) + F(float(a2)) * F(b2)
            d = exact - F(ru)
            Lh = float(exact)
            if abs(Lh - ru) > 1e-7 and abs(d) < F(1e-7):
                cand = (k1 + 100 * k2, a1, s1, a2, s2, ru, float(d), Lh - ru)
                if best is None or cand < best: best = cand
print(best)
if best:
    _, a1, s1, a2, s2, ru, d, dh = best
    b1, b2 = float(s1), float(s2)
    sigma = 1e-12 * max(abs(ru), abs(a1 * b1) + abs(a2 * b2)); rho = 1e-10 * min(a1 * max(1, b1), a2 * max(1, b2))
    print("row: %g x + %g y <= %r, x >= %s, y >= %s; exact L - ru = %.6g; high part - ru = %.6g; sigma = %.3g, rho = %.3g" % (a1, a2, ru, s1, s2, d, dh, sigma, rho))
