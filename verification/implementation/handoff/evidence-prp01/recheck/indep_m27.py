import sys, math
sys.dont_write_bytecode = True
sys.path.insert(0, '.')
from indep_exact import implied, ru, rd, F, r, gamma
eps = 2.0**-53
Z = 248
a = [1.0, 1.0, 1.0, -1.0] + [0.0] * Z
lo = [2.0**-56, 3.875 * eps, 1.0, -2.0] + [0.0] * Z
up = [1.0, 1.0, 2.0, 1.0] + [1.0] * Z
l, u = implied(a, [False] * len(a), lo, up, -math.inf, 3.875 * eps, -2.0**-36, 0)
print("M27 instance: RU(exact upper of x_a) =", repr(ru(u)), ru(u).hex())
# M24 instance
a1 = 2.0**-60
ell = 191.9999999991472
ru_ = ru(F(a1) * 128 + F(a1) * F(ell))
l, u = implied([a1, a1, 1.0], [False]*3, [128.0, ell, -1.0], [6400.0, 12800.0, 0.01], 0.010000000000072338, ru_, 0.0, 2)
print("M24 instance: ru", repr(ru_), "RU(exact upper of x3) =", repr(ru(u)), " 3r*sum =", float(3 * r * (F(a1) * 128 + F(a1) * F(ell))))
