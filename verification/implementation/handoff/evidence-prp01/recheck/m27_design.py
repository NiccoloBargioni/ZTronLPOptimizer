# M27 killing instance (design): tau = -2^-36 (the tau part nearly cancels the magnitude part), a row
# x_a + x_b + x3 - x4 + 0*(zeros), magnitudes [2^-56, 3.875*2^-53, 1, 1] summed exactly to 2 + 4*eps; E' of x_a
# rounds 2 + 3.875 eps down to 2 under M27. n_i chosen so that 3r + gamma_i is (nearly) a double.
import sys, math
sys.dont_write_bytecode = True
sys.path.insert(0, '/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/evidence-prp01/exact')
import emu, emu_t
from fractions import Fraction as Fr
eps = 2.0**-53
r = Fr(emu.R)
best = None
for n in range(230, 270):
    g = emu.A.gamma_up(n)
    M = emu.ru_(3 * r + Fr(g)); sM = float((Fr(M) - 3 * r - Fr(g)) / Fr(math.ulp(M)))
    if best is None or sM < best[0]: best = (sM, n)
print("n with least slack of 3r+gamma:", best)
for n in (best[1], 4, 100):
    Z = n - 4
    a = [1.0, 1.0, 1.0, -1.0] + [0.0] * Z
    integer = [False] * n
    lo = [2.0**-56, 3.875 * eps, 1.0, -2.0] + [0.0] * Z
    up = [1.0, 1.0, 2.0, 1.0] + [1.0] * Z
    tau = -2.0**-36
    ru = 3.875 * eps
    for m in ((), ("M27",), ("M24",), ("M25",), ("M28",), ("M23",), ("M26",)):
        lw, uw, log = emu_t.tighten(a[:4] + a[4:], integer, lo, up, -math.inf, ru, tau, mut=m)
        el, eu = emu.exact_implied(a, integer, log[0][0][0], log[0][0][1], -math.inf, ru, tau, 0)
        print(n, m, "x_a upper", repr(uw[0]), "RU(exact)", repr(emu.ru_(eu)), "ok" if Fr(uw[0]) >= eu else "BELOW EXACT", log[0][2])
