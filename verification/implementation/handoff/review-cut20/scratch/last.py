import sys
sys.path.insert(0, '/private/tmp/claude-501/s/600476338267/scratchpad/review/group/scratch')
from mir import *
base = ([0, 1], [1.0, 1.0], 2.5)
x = [1.75, 0.75]
print('flags [true, false]:', mir_cut(base, x, dict(xl=[0.0, 0.0], xu=[3.0, 1.0], int=[True, False]), {}))
print('flags [true, true] :', mir_cut(base, x, dict(xl=[0.0, 0.0], xu=[3.0, 1.0], int=[True, True]), {}))
# an integer column with a fractional upper bound, complemented
lp = dict(xl=[0.0], xu=[3.5], int=[True])
tr = {}
print('x <= 2.5, x integer in [0, 3.5], at 2.75:', mir_cut(([0], [1.0], 2.5), [2.75], lp, {}, tr), tr['passed'][2][0])
