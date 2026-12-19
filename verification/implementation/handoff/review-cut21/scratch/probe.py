import sys, math, random
sys.path.insert(0, '/private/tmp/claude-501/s/522799068946/scratchpad/review/group/scratch')
import chain as C
from fractions import Fraction as F
INF = math.inf
# 1. aResidueOfUnknownSignNeedsBothBounds: what the code stores, and what mutants store
tiny = 2.0**-1000
lp = {'xl': [-2.0, 0.0, 0.0], 'xu': [8.0, 8.0, 3.0], 'rows': [([0, 1], [-tiny, 3.0], -INF, 0.0)]}
base = ([0, 2], [tiny, 1.0], 0.0)
res = C.aggregate(base, 0, 1.0, 0, lp)
print('unknown sign, c in [-2, 8]:', res[0], 'rhs in units of 2^-1074:', res[0][2] / 5e-324)
lp2 = dict(lp, xl=[-8.0, 0.0, 0.0], xu=[2.0, 8.0, 3.0])
print('c in [-8, 2]:', C.aggregate(base, 0, 1.0, 0, lp2)[0][2] / 5e-324)
# the same by hand with min in place of max
h, l, e = C.add_product(1.0, -tiny, tiny, 0.0, 0.0)
below, above = C.st_down(h, l, e), C.st_up(h, l, e)
print('below, above in units:', below / 5e-324, above / 5e-324)
for name, m in (('max', 8.0), ('min', 2.0)):
    price = C.sum_up(0.0, C.prod_up(max(-below, above), m))
    hh, ll, ee = C.add_product(1.0, 0.0, 0.0, 0.0, 0.0)
    hh, ll, ee = C.add_product(price, 1.0, hh, ll, ee)
    print(name, 'rhs units:', C.st_up(hh, ll, ee) / 5e-324)
print('0.45+0.35 =', repr(0.45 + 0.35), '0.8 - that =', 0.8 - (0.45 + 0.35))
# 2. (g): the base after one aggregation with a rounded multiplier, then the next steps
lp = {'xl': [0.0]*4, 'xu': [3.0, 10.0, 10.0, 10.0], 'rows': [([0, 1, 2], [1.0, -1.0, -1.0], -INF, -9.25), ([1, 2, 3], [3.0, 3.0, -3.0], 0.0, 0.0)]}
base = C.side_of(lp, 0, True)
f = C.partner(1, base, {0}, lp)
nb, side = C.aggregate(base, f[0], f[1], 1, lp)
print('(g):', f, nb, [x.hex() for x in nb[1]])
