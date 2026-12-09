import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from parse_mps import read_mps
from dualsim import Engine, start, AT_LOWER, AT_UPPER, FIXED, BASIC, INF
lp = read_mps(sys.argv[1])
limit = int(sys.argv[2])
e, rem = start(lp, dict(trace=True))
e.installPhaseOne()
ended = e.runDual(limit)
print('ended', ended, e.iterations, e.objective())
# pivots: (iteration, leaving p, entering q, flips, d_q before, thetaD, thetaP, alphaR, bland, fragile, candidates)
import collections
td = [abs(l[5]) for l in e.log]
print('thetaD: zero', sum(1 for v in td if v == 0), ' <1e-9', sum(1 for v in td if 0 < v < 1e-9), ' <1e-7', sum(1 for v in td if 1e-9 <= v < 1e-7), ' >=1e-7', sum(1 for v in td if v >= 1e-7))
for l in e.log[:70]:
    print('it %4d leave %3d enter %3d flips %3d d_q %+.3e thetaD %+.3e thetaP %+.3e alphaR %+.3e cands %d' % (l[0], l[1], l[2], l[3], l[4], l[5], l[6], l[7], l[10]))
print('...')
for l in e.log[-40:]:
    print('it %4d leave %3d enter %3d flips %3d d_q %+.3e thetaD %+.3e thetaP %+.3e alphaR %+.3e cands %d' % (l[0], l[1], l[2], l[3], l[4], l[5], l[6], l[7], l[10]))
# the state at the end: where does the objective -1 come from
n = e.n
contrib = [(j, e.x[j], e.trueCost[j], e.d[j], e.status[j]) for j in range(n) if e.x[j] != 0 and e.trueCost[j] != 0]
print('structurals with x != 0 and cost != 0:', len(contrib))
nb = [(j, e.status[j], e.x[j], e.d[j]) for j in range(e.total) if e.pos[j] < 0 and abs(e.d[j]) > 1e-9]
print('nonbasics with |d| > 1e-9:', len(nb))
for t in nb[:40]: print('   j %3d %s x %+g d %+.6g' % t)
wrong = [(j, e.status[j], e.x[j], e.d[j]) for j in range(e.total) if e.pos[j] < 0 and ((j < n and e.d[j] < -1e-9) or (j >= n and e.d[j] > 1e-9))]
print('true dual infeasibilities (lower-only with d<0, upper-only with d>0):', wrong)
