# A healthy base whose substituted row (step 6, shift by L) gives, by the formula of 6.10 step 3,
# a cut that removes an integer point of the base.  a*x <= b, x integer in [L, L+10].
from fractions import Fraction as F
import math
u = F(1, 2**53)
found = 0
for a in (0.1, 0.3, 0.7, 1.1):
    for L in range(2**53 - 4000, 2**53 - 20):
        Lf = float(L); assert int(Lf) == L
        p = a * Lf                         # fl(a*L), as `a * lower`
        for k in (1, 2, 3, 4, 5):          # x = L + k is to be a point of the base
            # the smallest double b with a*(L+k) <= b  (so x = L+k satisfies the base exactly)
            t = F(a) * (L + k)
            b = float(t)
            if F(b) < t: b = math.nextafter(b, math.inf)
            xs = Lf + 0.4                  # the point: nearer to L, shifted
            if Lf + 0.4 == Lf: xs = Lf     # (at this size the point is an integer; a tie still shifts)
            rhs = b - p                    # `rhs -= a * lower`
            if not math.isfinite(rhs): continue
            beta = rhs / a; fl = math.floor(beta); f = beta - fl
            if not (0.05 <= f <= 0.95): continue
            # delta = a: abar = 1, cut  xbar <= floor(beta)
            if fl < k:
                found += 1
                if found <= 3:
                    exact = F(b) - F(a) * L
                    print("a=%r L=2^53-%d k=%d: b=%r fl(a*L)=%r stored rhs'=%r exact b-a*L=%s (=%.6f)" % (a, 2**53 - L, k, b, p, rhs, exact, float(exact)))
                    print("   beta=%r floor=%d f=%.4f -> cut xbar <= %d ; x=L+%d has a*x<=b exactly: %s ; error of rhs' = %.4f <= u*(|a*L|+|rhs'|) = %.4f" % (
                        beta, fl, f, fl, k, F(a)*(L+k) <= F(b), float(exact - F(rhs)), float(u*(abs(F(a)*L) + abs(F(rhs))))))
print("cases found:", found)

# the bound |error of rhs'| <= u * sum(|P_k| + |r_k|), checked on random rows
import random
random.seed(6)
worst = 0.0
for _ in range(20000):
    K = random.randint(1, 6)
    b = random.uniform(-1e3, 1e3); r = b; ex = F(b); bound = F(0)
    for _ in range(K):
        a = random.uniform(-9.5, 9.5); B = float(random.randint(-10**random.randint(0, 9), 10**random.randint(0, 9)))
        r = r - a * B; ex -= F(a) * F(B)
        bound += u * (abs(F(a) * F(B)) + abs(F(r)))
    err = abs(F(r) - ex)
    assert err <= bound
    if bound > 0: worst = max(worst, float(err / bound))
print("bound held on 20000 rows; largest error/bound:", worst)
