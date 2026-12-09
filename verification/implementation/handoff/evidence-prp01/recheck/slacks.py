import sys, math
sys.dont_write_bytecode = True
sys.path.insert(0, '/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/evidence-prp01/exact')
import emu
from fractions import Fraction as Fr
r = Fr(emu.R)
res = []
for n in range(4, 3000):
    g = emu.A.gamma_up(n)
    M = emu.ru_(3 * r + Fr(g)); sM = float((Fr(M) - 3 * r - Fr(g)) / Fr(math.ulp(M)))
    F = emu.rd_(1 - 3 * r - Fr(g)); sF = float((1 - 3 * r - Fr(g) - Fr(F)) / Fr(math.ulp(F)))
    res.append((sM, sF, n))
res.sort()
print(res[:12])
print("n=4", [x for x in res if x[2] == 4])
small = sorted([x for x in res if x[0] < 0.3], key=lambda t: t[2])
print([ (x[2], round(x[0],3)) for x in small[:30]])
