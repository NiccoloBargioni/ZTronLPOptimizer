import sys, math
sys.dont_write_bytecode = True
sys.path.insert(0, '.')
import emu
from fractions import Fraction as Fr
MUTS = ["M06","M16","M17","M18","M19","M20","M51","M202","M204","M209","M212","M213","M232","M233","M239"]
def inst_tiny(k, tau, lo0):
    a = [1.0] + [1.5 * 2.0**-54] * k
    return dict(a=a, integer=[True] + [False]*k, lo=[lo0]*(k+1), up=[2.0]*(k+1), tau=tau)
insts = {
 "I1 tiny tau0": inst_tiny(16, 0.0, 1.0),
 "I2 tiny tau1e-7 at 0": inst_tiny(16, 1e-7, 0.0),
 "I3 low": dict(a=[1.0,1.0,1.0], integer=[False]*3, lo=[emu.TINY]*3, up=[1.0]*3, tau=0.0),
 "I4 canc": dict(a=[1.0]+[0.0]*358, integer=[True]+[False]*358, lo=[2.0**37]+[0.0]*358, up=[2.0**38]+[1.0]*358, tau=-0.909),
 "I5 zeros tau0": dict(a=[0.5, 0.0], integer=[False, False], lo=[0.0, 0.0], up=[1.0, 1.0], tau=0.0),
}
for name, d in insts.items():
    ex = emu.exact_E(d['a'], d['integer'], d['lo'], d['up'], d['tau'], True)
    b = emu.E(d['a'], d['integer'], d['lo'], d['up'], d['tau'], True)
    kills = []
    for m in MUTS:
        v = emu.E(d['a'], d['integer'], d['lo'], d['up'], d['tau'], True, mut=(m,))
        if Fr(v) < ex: kills.append(m)
    print(name, "build", repr(b), "RU(exact)", repr(emu.ru_(ex)), "ok", Fr(b) >= ex, "kills", kills)
