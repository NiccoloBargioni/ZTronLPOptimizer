# Finding: P3's rounding allowance (sigma, rho) is a whole integer step of a column at |b| >= 1e10.
# Model: min -x + y (+c0), row 5e-8*x + y <= ru, x integer in [2e10, 2e10+3], y in [1e5, 1e5+1].
from fractions import Fraction as F
a = F(5e-8); b = F(2e10); ay = F(1); by = F(1e5)
ru = F(101000 + 9e-8)            # the double the test writes
L = a*b + ay*by                  # exact least activity
d = L - ru
print("a (double, exact) =", float(a), "exact - 5e-8 =", float(a - F(5,10**8)))
print("ru exact - (101000 + 9e-8) =", float(ru - F(101000) - F(9,10**8)))
print("d = L - ru =", float(d))
sigma = F(1e-12) * max(abs(ru), abs(a*b) + abs(ay*by))
rho = F(1e-10) * min(abs(a)*max(1,abs(b)), abs(ay)*max(1,abs(by)))
print("sigma =", float(sigma), " |d| <= sigma:", abs(d) <= sigma)
print("rho   =", float(rho),   " |d| <= rho:", abs(d) <= rho, " |d| <= 1e-7:", abs(d) <= F(1e-7))
for k in range(0, 4):
    act = a*(b+k) + ay*by
    print("x = 2e10 +", k, ": activity - ru =", float(act - ru), "feasible exactly:", act <= ru)
print("room of x = |d|/a =", float(abs(d)/a))
