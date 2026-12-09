# Is the stall of the +-1e6 run after a budget-stopped phase 1 the plateau itself, or the placement of
# reduced costs that are 0 up to rounding (installArtificialBounds places by d >= 0, no tolerance)?
import sys, os, io, contextlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from parse_mps import read_mps
from dualsim import Engine, start, AT_UPPER, AT_LOWER
F = '/Users/admin/Documents/ZTronLPOptimizer/Sources/ZTronLPTestSupport/Fixtures/netlib/israel.mps'
with contextlib.redirect_stdout(io.StringIO()):
    sys.argv = [sys.argv[0], F]
    from israel_repair import phase_one
lp = read_mps(F)
n = lp['n']
for clean in (False, True):
    e, _ = start(lp)
    res, _, _ = phase_one(e, 316)
    it1 = e.iterations
    tiny = sum(1 for j in range(e.total) if e.pos[j] < 0 and 0 < abs(e.d[j]) <= 1e-9)
    neg = sum(1 for j in range(e.total) if e.pos[j] < 0 and -1e-9 <= e.d[j] < 0)
    if clean:
        for j in range(e.total):
            if e.pos[j] < 0 and abs(e.d[j]) <= 1e-9: e.d[j] = 0.0
    e.installArtificial()
    at_big = sum(1 for j in range(e.total) if e.pos[j] < 0 and abs(e.x[j]) >= 1e6)
    ended = e.runDual(6000)
    print('reduced costs cleaned to 0 before the boxes: %s; nonbasic d that are rounding (0 < |d| <= 1e-9): %d, of them negative: %d; nonbasics placed at +-1e6: %d; the +-1e6 run: %s after %d more, objective %.9g'
          % (clean, tiny, neg, at_big, ended, e.iterations - it1, e.objective()))
