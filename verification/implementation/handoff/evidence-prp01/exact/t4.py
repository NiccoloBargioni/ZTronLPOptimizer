import sys, math
sys.dont_write_bytecode = True
sys.path.insert(0, '.')
import emu
from fractions import Fraction as Fr
A = emu.A
for tau in [2.0**-23]:
    for k in range(10, 30):
        b = 2.0 ** k
        a = [1.0]; integer = [True]; lo = [b]; up = [2 * b]
        g = A.gamma_up(1)
        Fu = emu.r_sum(emu.ONE_PLUS_3R, g, True)
        tauF = emu.r_prod(Fu, tau, True)
        tp = emu.r_prod(tauF, 1.0, True)
        M = emu.r_sum(emu.THREE_R, g, True)
        mp = emu.r_prod(M, b, True)
        exact_parts = (Fr(tp) * 1, Fr(M) * Fr(b))
        assert Fr(mp) == Fr(M) * Fr(b)
        V = emu.ru_(Fr(tp) + Fr(mp))
        inexact = Fr(V) != Fr(tp) + Fr(mp)
        E = emu.E(a, integer, lo, up, tau, True)
        res = {m: emu.E(a, integer, lo, up, tau, True, mut=(m,)) for m in ["M232", "M213", "M19"]}
        print(k, inexact, E == emu.nu(V), {m: (v == V) for m, v in res.items()}, repr(tp), repr(mp), repr(V))
