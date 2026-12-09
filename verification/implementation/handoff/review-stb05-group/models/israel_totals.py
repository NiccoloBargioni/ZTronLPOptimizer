# israel: phase 1 and the dual phase 2 that follows it (true bounds, true costs), in the Python
# re-implementation, for the ways of ending the stall; against the +-1e6 start (242 here, 228 measured).
import sys, os, io, contextlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from parse_mps import read_mps
from dualsim import Engine, start
F = '/Users/admin/Documents/ZTronLPOptimizer/Sources/ZTronLPTestSupport/Fixtures/netlib/israel.mps'
with contextlib.redirect_stdout(io.StringIO()):
    sys.argv = [sys.argv[0], F]
    from israel_repair import phase_one
lp = read_mps(F)
cases = [('perturbed at the start of the subproblem', dict(perturb_start=True)),
         ('.onStall, window 100', dict(perturbation='onStall', stall_window=100)),
         ('.onStall as it is (window 1,000)', dict(perturbation='onStall'))]
for name, opts in cases:
    e, _ = start(lp, opts)
    res, _, rem = phase_one(e, 20000)
    p1 = e.iterations
    e.o['perturb_start'] = False          # phase 2 on the true costs, as .off/.onStall start it
    e.o['perturbation'] = 'off'
    ended = e.runDual(20000)
    print('%-42s phase 1 %s after %4d; phase 2 %s after %4d more; objective %.9g; total %d'
          % (name + ':', res, p1, ended, e.iterations - p1, e.objective(), e.iterations))
