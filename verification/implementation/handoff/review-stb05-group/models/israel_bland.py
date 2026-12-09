# israel: the subproblem's run with Bland's rule on from its first pivot (Python re-implementation),
# and the verdict runDualPhaseOne would take from where it ends. Shows how much the stall depends on
# the first pivot (the steepest-edge choice takes the row that is the cost row, B174).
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
for opts in (dict(always_bland=True), dict(always_bland=True, longstep=False)):
    o = dict(opts); o['trace'] = True
    e, _ = start(lp, o)
    res, _, rem = phase_one(e, 5000)
    wrong = [(j, float(e.d[j])) for j in range(e.total) if e.pos[j] < 0 and ((j < n and e.d[j] < -1e-7) or (j >= n and e.d[j] > 1e-7))]
    print(opts, '->', res, 'after', e.iterations, 'pivots; left', rem, '; true dual infeasibilities', wrong)
    print('   leaving variables, in order:', [l[1] for l in e.log][:12], '(315 is the logical of row B174)')
