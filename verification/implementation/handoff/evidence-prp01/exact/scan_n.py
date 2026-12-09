import sys, math
sys.dont_write_bytecode = True
sys.path.insert(0, '.')
import emu
from fractions import Fraction as Fr
A = emu.A
r = Fr(emu.R)
best = []
for n in range(1, 3000):
    g = A.gamma_up(n)
    fex = 1 - 3*r - Fr(g)
    fd = emu.r_diff(emu.ONE_MINUS_3R, g, False); fu = emu.r_diff(emu.ONE_MINUS_3R, g, True)
    Mex = 3*r + Fr(g); M = emu.r_sum(emu.THREE_R, g, True)
    dfu = (Fr(fu) - fex) / Fr(2)**-53   # M202 deficit (units of 2^-53 * |tau|)
    dfd = (fex - Fr(fd)) / Fr(2)**-53   # build tp slack
    dM = (Fr(M) - Mex) * 2**37 / Fr(2)**-53   # M slack per 2^37 Sigma, same units
    d204 = (Fr(emu.ONE_MINUS_3R) - fex) / Fr(2)**-53
    best.append((float(dfu - dM), n, float(dfu), float(dfd), float(dM), float(d204)))
best.sort(reverse=True)
for b in best[:8]: print(b)
