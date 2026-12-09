# What the proposed rule (phase 1 stops after m + n iterations, then the +-1e6 boxes) and the alternative
# (perturb the subproblem's costs) do on israel, in the Python re-implementation of runDual (dualsim.py).
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from parse_mps import read_mps
from dualsim import Engine, start, AT_LOWER, AT_UPPER, FREE, FIXED, BASIC, INF

def remove_phase_one(e):
    for j in range(e.total):
        e.lower[j] = e.trueLower[j]; e.upper[j] = e.trueUpper[j]
        if e.pos[j] >= 0: continue
        boxed = e.lower[j] > -INF and e.upper[j] < INF and e.lower[j] != e.upper[j]
        if boxed: e.status[j] = AT_LOWER if e.d[j] >= 0 else AT_UPPER
        else: e.status[j] = e.natural(j)
        e.place(j)
    e.computePrimals()

def phase_one(e, limit):
    """runDualPhaseOne, as the snapshot has it (SimplexEngine+Dual.swift:253-276)."""
    if e.costsPerturbed: e.cost = e.trueCost.copy(); e.costsPerturbed = False
    e.computeDuals(); e.installPhaseOne()
    ended = e.runDual(limit)
    perturbed_inside = e.costsPerturbed
    d_perturbed = e.d.copy()
    if e.costsPerturbed: e.cost = e.trueCost.copy(); e.costsPerturbed = False
    e.refactorize(); e.computeDuals()
    remove_phase_one(e)
    if ended == 'iterationLimit': return 'iterationLimit', perturbed_inside, None
    rem, fl = e.flipsRestore()
    if fl: e.computePrimals()
    return ('dualFeasible' if rem <= e.tolD else 'dualInfeasible'), perturbed_inside, rem

lp = read_mps(sys.argv[1])
m, n = lp['m'], lp['n']
print('m + n =', m + n)

# 1. the proposed rule, perturbation off: budget m + n, then the +-1e6 boxes from the basis phase 1 stopped on
for budget in (0, (m + n) // 4, (m + n) // 2, m + n, 2 * (m + n)):
    e, _ = start(lp)
    res, _, _ = phase_one(e, budget) if budget > 0 else ('iterationLimit', False, None)
    it1 = e.iterations
    if res == 'iterationLimit':
        e.installArtificial()
        ended = e.runDual(20000)
        print('budget %4d: phase 1 %s after %d; +-1e6 run ends %s after %d more (objective %.9g); total %d before the primal clean-up'
              % (budget, res, it1, ended, e.iterations - it1, e.objective(), e.iterations))
    else:
        print('budget %4d: phase 1 %s after %d' % (budget, res, it1))

# 2. the subproblem perturbed at its start; the verdict as the snapshot takes it (on the true costs)
for seed in (0x5A17C0DE12345678, 1, 2, 3):
    e, _ = start(lp, dict(perturb_start=True, seed=seed))
    res, pert, rem = phase_one(e, 20000)
    print('perturbed at the start (seed %x): phase 1 %s after %d iterations; dual infeasibility left on the true costs %s'
          % (seed, res, e.iterations, rem))

# 3. onStall as it is
e, _ = start(lp, dict(perturbation='onStall'))
res, pert, rem = phase_one(e, 20000)
print('onStall: phase 1 %s after %d iterations, perturbed inside %s; dual infeasibility left on the true costs %s' % (res, e.iterations, pert, rem))
