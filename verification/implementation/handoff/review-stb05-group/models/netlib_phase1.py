# Phase 1 on the 13 bundled netlib models (no presolve, no scaling), in the Python re-implementation:
# as the snapshot runs it (no perturbation), and with the subproblem's costs perturbed at its start.
import sys, os, io, contextlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from parse_mps import read_mps
from dualsim import Engine, start, INF
with contextlib.redirect_stdout(io.StringIO()):
    sys.argv = [sys.argv[0], '/Users/admin/Documents/ZTronLPOptimizer/Sources/ZTronLPTestSupport/Fixtures/netlib/afiro.mps']
    from israel_repair import phase_one
D = '/Users/admin/Documents/ZTronLPOptimizer/Sources/ZTronLPTestSupport/Fixtures/netlib/'
names = ['afiro', 'sc50a', 'sc50b', 'sc105', 'kb2', 'adlittle', 'blend', 'share2b', 'stocfor1', 'scagr7', 'beaconfd', 'israel', 'degen2']
print('%-9s %5s %5s  %-28s %-34s %-34s' % ('model', 'm', 'n', 'start', 'phase 1 as it is (off)', 'phase 1, perturbed at its start'))
for name in names:
    lp = read_mps(D + name + '.mps')
    m, n = lp['m'], lp['n']
    e, rem = start(lp)
    pinf = sum(1 for k in range(m) if max(e.lower[e.head[k]] - e.x[e.head[k]], e.x[e.head[k]] - e.upper[e.head[k]]) > 1e-7)
    if rem <= 1e-7: st = 'dual feasible: no phase 1'
    elif pinf == 0: st = 'primal feasible: primal method'
    else: st = 'phase 1'
    cols = [st]
    if st == 'phase 1':
        cap = 20 * (m + n)
        res, _, r = phase_one(e, cap)
        cols.append('%s, %d its = %.2f (m+n)' % (res, e.iterations, e.iterations / (m + n)))
        e2, _ = start(lp, dict(perturb_start=True))
        res2, _, r2 = phase_one(e2, cap)
        cols.append('%s, %d its = %.2f (m+n), left %s' % (res2, e2.iterations, e2.iterations / (m + n), ('%.1e' % r2) if r2 is not None else '-'))
    else:
        cols += ['-', '-']
    print('%-9s %5d %5d  %-28s %-34s %-34s' % (name, m, n, cols[0], cols[1], cols[2]))
    sys.stdout.flush()
