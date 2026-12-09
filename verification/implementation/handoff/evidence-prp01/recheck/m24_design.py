# M24 killing instance (design): tau 0; columns x2, x1, x3 (row order), min-side terms eps, eps, 1 (sum exact 1+2eps);
# x1's lower moves by rl, its old term eps taken out: M24 rounds S - eps down to 1 (exact rest 1 + eps), so x3's E'
# (its own term 1 dominates) falls short.
import sys, math
sys.dont_write_bytecode = True
sys.path.insert(0, '/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/evidence-prp01/exact')
import emu, emu_t
from fractions import Fraction as Fr
INF = math.inf
eps = 2.0**-53
a1 = a2 = 2.0**-60
a = [a2, a1, 1.0]
integer = [False, False, False]
lo = [128.0, 128.0, -1.0]
up = [6400.0, 12800.0, 0.01]
tau = 0.0
# rl: x1's numerator rl - E'max1 - U'1 ~ 1.5 eps
U1 = a2 * up[0] + up[2]
g = emu.A.gamma_up(3)
E1 = (3 * Fr(emu.R) + Fr(g)) * (Fr(a2) * Fr(up[0]) + Fr(up[2]))
rl = float(Fr(U1) + E1 + Fr(1.5 * eps))
for ru_try in [1.0]:
    lw, uw, log = emu_t.tighten(a, integer, lo, up, rl, ru_try, tau)
print("rl", repr(rl), "after: lower", lw, "upper", uw)
ell = lw[1]
ru = emu.ru_(Fr(a2) * Fr(lo[0]) + Fr(a1) * Fr(ell))
print("ell", repr(ell), "a1*ell/eps", float(Fr(a1) * Fr(ell) / Fr(eps)), "ru", repr(ru), ru.hex())
for m in ((), ("M24",), ("M23",), ("M25",), ("M26",), ("M27",), ("M28",)):
    lw2, uw2, log2 = emu_t.tighten(a, integer, lo, up, rl, ru, tau, mut=m)
    before = log2[2][0]
    el, eu = emu.exact_implied(a, integer, before[0], before[1], rl, ru, tau, 2)
    print(m, "x3 upper", repr(uw2[2]), "RU(exact)", repr(emu.ru_(eu)), "ok" if Fr(uw2[2]) >= eu else "BELOW EXACT", "taken", log2[2][2], "x1", lw2[1], uw2[1], "x2", lw2[0], uw2[0], "x3 lower", lw2[2])
# the property used by a test: x3's upper >= 3r*(a2*lb2 + a1*ell) (a lower bound of the exact value, since ru >= L' exact)
lb = 3 * Fr(emu.R) * (Fr(a2) * Fr(lo[0]) + Fr(a1) * Fr(ell))
print("3r*(eps + a1*ell) =", float(lb))
