import sys
sys.path.insert(0, '/private/tmp/claude-501/s/600476338267/scratchpad/review/group/scratch')
from mir import *
from fractions import Fraction as F
lp = dict(xl=[0.0, 0.0], xu=[3.0, 3.0], int=[True, True])
base = ([0, 1], [0.1, 0.2], 0.3)
for x in ([1.5, 0.75], [0.5, 1.25], [2.5, 0.25], [1.0, 1.0 + 1e-12]):
    tr = {}
    cut = mir_cut(base, x, lp, {}, tr)
    print('x*', x, '->', cut, 'delta', tr['passed'][2][1] if tr.get('passed') and tr['passed'][2] else None)
    if cut:
        for p in ([1, 1], [3, 0], [0, 1], [2, 0]):
            b = sum(F(c) * p[j] for j, c in zip(base[0], base[1])) - F(base[2])
            v = sum(F(c) * p[j] for j, c in zip(cut[0], cut[1])) - F(cut[2])
            print('    point', p, 'base exact slack', float(-b), 'cut violated by', float(v), ' clean allows', 1e-9 * (1 + abs(cut[2])))
