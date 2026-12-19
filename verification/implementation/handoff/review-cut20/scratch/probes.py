import sys
sys.path.insert(0, '/private/tmp/claude-501/s/600476338267/scratchpad/review/group/scratch')
from mir import *
from fractions import Fraction as F

print("--- A. the doc's '(E + tau)/(1 - f), at most 20 times': z - 1000x <= 0.5, z integer in [0,3], x >= 0 continuous")
lp = dict(xl=[0.0, 0.0], xu=[3.0, inf], int=[True, False])
base = ([0, 1], [1.0, -1000.0], 0.5)
tr = {}
cut = mir_cut(base, [0.5, 0.0], lp, {}, tr)
print(' cut (<= form):', cut, ' rounded row:', tr['passed'][2][0], 'delta', tr['passed'][2][1])
pt = [F(0), F(-1, 10**9)]
print(' base at (0, -1e-9):', float(sum(F(c) * pt[j] for j, c in zip(base[0], base[1])) - F(base[2])), '(<= 0: satisfied)')
print(' cut  at (0, -1e-9): violated by', float(sum(F(c) * pt[j] for j, c in zip(cut[0], cut[1])) - F(cut[2])))
print(' Cut.clean allowance 1e-9*(1+|rhs|) =', 1e-9 * (1 + abs(cut[2])))

print("--- A2. small divisor: 0.001 z - x <= 0.0005")
base = ([0, 1], [0.001, -1.0], 0.0005)
tr = {}
cut = mir_cut(base, [0.5, 0.0], lp, {}, tr)
print(' cut:', cut, 'delta', tr['passed'][2][1])
print(' cut at (0, -1e-9): violated by', float(sum(F(c) * pt[j] for j, c in zip(cut[0], cut[1])) - F(cut[2])), ' allowance', 1e-9 * (1 + abs(cut[2])))

print("--- B. the side of the way back: a witness where to-nearest is below the exact sum")
import random
rng = random.Random(1)
found = 0
for G, L in [(0.1, 3.0), (0.7, 3.0), (0.3, 7.0), (1.1, 3.0), (0.1, 7.0), (2.3, 3.0), (0.9, 7.0)]:
    for rhs in [1.0, 2.0, 0.0, 5.0]:
        lpw = dict(xl=[L], xu=[L + 5], int=[True])
        row = ([[0, G, False, 5.0]], [], rhs)
        c = cut_of(row, lpw)
        exact = F(rhs) + F(G) * F(L)
        nearest = float(exact)
        fused = fma(G, L, rhs)
        plain = rhs + G * L
        if F(nearest) < exact or F(plain) < exact:
            found += 1
            print(f' G={G} L={L} rhs={rhs}: stored {c[2]!r}, exact {float(exact)!r}+, to nearest {nearest!r} ({"below" if F(nearest)<exact else "not below"}), rhs+G*L {plain!r} ({"below" if F(plain)<exact else "not below"})')
print(' witnesses:', found)
