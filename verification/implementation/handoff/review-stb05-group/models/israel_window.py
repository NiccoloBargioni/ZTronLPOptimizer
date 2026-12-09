# israel: a stall test with a shorter window in place of a budget (Python re-implementation).
# The dual method checks every 100 iterations; the first check only sets the reference.
import sys, os, io, contextlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from parse_mps import read_mps
from dualsim import Engine, start
F = '/Users/admin/Documents/ZTronLPOptimizer/Sources/ZTronLPTestSupport/Fixtures/netlib/israel.mps'
with contextlib.redirect_stdout(io.StringIO()):
    sys.argv = [sys.argv[0], F]
    from israel_repair import phase_one
lp = read_mps(F)
for w in (100, 200, 300, 1000):
    e, _ = start(lp, dict(perturbation='onStall', stall_window=w))
    res, pert, rem = phase_one(e, 20000)
    print('stall window %4d: phase 1 %s after %d iterations (perturbed inside: %s), left on the true costs %s' % (w, res, e.iterations, pert, rem))
