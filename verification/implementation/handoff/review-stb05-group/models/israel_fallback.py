# The +-1e6 fallback started from the basis a budget-stopped phase 1 leaves, against the fallback started
# from the basis phase 1 was called on (israel, no presolve, no scaling), in the Python re-implementation.
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from parse_mps import read_mps
from dualsim import Engine, start, AT_LOWER, AT_UPPER, FREE, FIXED, BASIC, INF
from israel_repair import remove_phase_one, phase_one

lp = read_mps(sys.argv[1])
m, n = lp['m'], lp['n']
cap = 6000
for pert in ('off', 'onStall'):
    for budget in (1, 5, 316):
        e, _ = start(lp, dict(perturbation=pert))
        res, _, _ = phase_one(e, budget)
        it1 = e.iterations
        # what is left at the hand-over
        wrong = [(j, e.status[j], float(e.d[j])) for j in range(e.total) if e.pos[j] < 0 and ((j < n and e.d[j] < -1e-7) or (j >= n and e.d[j] > 1e-7))]
        zero = sum(1 for j in range(e.total) if e.pos[j] < 0 and abs(e.d[j]) <= 1e-7)
        nonb = sum(1 for j in range(e.total) if e.pos[j] < 0)
        e.installArtificial()
        samples = []
        def sample(en, infsum, ninf):
            if en.iterations % 500 == 0 and (not samples or samples[-1][0] != en.iterations): samples.append((en.iterations, en.objective()))
        ended = e.runDual(cap, sample)
        print('%s, budget %3d: phase 1 %s after %d; dual infeasibilities handed on %s; %d of %d nonbasic reduced costs are 0; the +-1e6 run from that basis: %s after %d more, objective %.9g, perturbed %s'
              % (pert, budget, res, it1, wrong, zero, nonb, ended, e.iterations - it1, e.objective(), e.costsPerturbed))
        print('    objective every 500:', ['%.6g' % s[1] for s in samples[:8]])
    # the same budget, with the entry basis put back before the boxes
    e, _ = start(lp, dict(perturbation=pert))
    entry = (list(e.head), list(e.pos), list(e.status))
    res, _, _ = phase_one(e, 316)
    it1 = e.iterations
    e.head, e.pos, e.status = list(entry[0]), list(entry[1]), list(entry[2])
    for j in range(e.total):
        if e.pos[j] < 0: e.place(j)
    e.dse = np.ones(m)
    e.refactorize(); e.computePrimals(); e.computeDuals()
    e.installArtificial()
    ended = e.runDual(cap)
    print('%s, budget 316, the entry basis put back: the +-1e6 run %s after %d more, objective %.9g' % (pert, ended, e.iterations - it1, e.objective()))
