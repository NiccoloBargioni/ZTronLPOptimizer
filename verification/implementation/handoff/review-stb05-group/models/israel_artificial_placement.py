# How many nonbasics installArtificialBounds (d >= 0 -> lower end, else upper end; no tolerance, no
# preference for the true bound) puts on an artificial +-1e6 bound on israel: from the all-logical
# start, and from the basis a budget-stopped phase 1 leaves (Python re-implementation).
import sys, os, io, contextlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from parse_mps import read_mps
from dualsim import Engine, start
F = '/Users/admin/Documents/ZTronLPOptimizer/Sources/ZTronLPTestSupport/Fixtures/netlib/israel.mps'
with contextlib.redirect_stdout(io.StringIO()):
    sys.argv = [sys.argv[0], F]
    from israel_repair import phase_one
lp = read_mps(F)
n = lp['n']
for budget in (0, 1, 316):
    e, _ = start(lp)
    if budget: phase_one(e, budget)
    nonbasic = [j for j in range(e.total) if e.pos[j] < 0]
    wrong = [j for j in nonbasic if (j < n and e.d[j] < -1e-7) or (j >= n and e.d[j] > 1e-7)]
    e.installArtificial()
    big = [j for j in nonbasic if abs(e.x[j]) >= 1e6]
    e.computePrimals()
    largest = max(abs(e.x[j]) for j in range(e.total))
    print('phase-1 budget %3d: nonbasic %d (logicals %d); dual infeasible beyond the tolerance %d; placed on an artificial bound %d (logicals %d); largest basic value after the install %.3g'
          % (budget, len(nonbasic), sum(1 for j in nonbasic if j >= n), len(wrong), len(big), sum(1 for j in big if j >= n), largest))
