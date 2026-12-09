# israel under perturbation .always, in the Python re-implementation: the subproblem is not perturbed
# (SimplexEngine+Dual.swift:318 excludes it under the boxes, and both stall rules ask for .onStall),
# so phase 1 runs as under .off; the +-1e6 run after a budget would perturb at its start.
import sys, os, io, contextlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from parse_mps import read_mps
from dualsim import Engine, start
F = '/Users/admin/Documents/ZTronLPOptimizer/Sources/ZTronLPTestSupport/Fixtures/netlib/israel.mps'
with contextlib.redirect_stdout(io.StringIO()):
    sys.argv = [sys.argv[0], F]
    from israel_repair import phase_one
lp = read_mps(F)
m, n = lp['m'], lp['n']
e, _ = start(lp)                       # .always: nothing perturbs under the boxes
res, _, _ = phase_one(e, 5000)
print('.always, as the snapshot: phase 1', res, 'after', e.iterations, 'objective of the subproblem stuck: the run ends at its cap')
for budget in (316,):
    e, _ = start(lp)
    res, _, _ = phase_one(e, budget)
    it1 = e.iterations
    e.o['perturb_start'] = True        # the +-1e6 run is an ordinary dual run: .always perturbs at its start
    e.installArtificial()
    ended = e.runDual(20000)
    print('.always, budget %d then the +-1e6 boxes on the basis phase 1 left: %s after %d more (objective %.9g)' % (budget, ended, e.iterations - it1, e.objective()))
