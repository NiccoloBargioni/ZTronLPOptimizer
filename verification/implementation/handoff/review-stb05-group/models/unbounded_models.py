# The two unbounded models of DualPhaseOneTests.unboundedThroughPhaseOne, exactly (Fraction):
# the all-logical start, the subproblem's minimum over the boxes (by enumerating box vertices of the
# structural columns: the objective is linear and the logicals are functions of them, so the minimum
# over the box-feasible set is found on a finer exact grid of candidate points), and the basis handed on.
from fractions import Fraction as F
from itertools import product

def check(name, c, rows, rl, ru, handed):
    n = len(c)
    INF = None
    # start: x = 0 -> s = 0
    pinf = [i for i in range(len(rows)) if (rl[i] is not None and 0 < rl[i]) or (ru[i] is not None and 0 > ru[i])]
    dinf = [j for j in range(n) if c[j] < 0]
    print(name)
    print('  all-logical start: primal infeasible rows', pinf, '; lower-only columns with d = c < 0:', dinf)
    # boxes: columns lower-only [0,1]; row logical: <= row (upper-only) [-1,0], >= row (lower-only) [0,1]
    def box(i):
        return (F(-1), F(0)) if rl[i] is None else (F(0), F(1))
    best = None
    grid = [F(k, 4) for k in range(0, 5)]
    for x in product(grid, repeat=n):
        s = [sum(rows[i][j] * x[j] for j in range(n)) for i in range(len(rows))]
        if all(box(i)[0] <= s[i] <= box(i)[1] for i in range(len(rows))):
            v = sum(c[j] * x[j] for j in range(n))
            if best is None or v < best[0]: best = (v, x, s)
    print('  subproblem minimum on the quarter grid of the boxes:', best[0], 'at x =', best[1], 's =', best[2])
    # the point handed on (true bounds), given by the test's doc: check rows and bounds
    x, s = handed
    ok_rows = all(sum(rows[i][j] * x[j] for j in range(n)) == s[i] for i in range(len(rows)))
    feas = all(v >= 0 for v in x) and all((rl[i] is None or s[i] >= rl[i]) and (ru[i] is None or s[i] <= ru[i]) for i in range(len(rows)))
    print('  handed on: x =', x, 's =', s, '; rows hold:', ok_rows, '; primal feasible:', feas)
    # the ray (1, 1, 0...): rows and cost
    ray = [F(1), F(1)] + [F(0)] * (n - 2)
    ar = [sum(rows[i][j] * ray[j] for j in range(n)) for i in range(len(rows))]
    print('  along (1, 1, 0..): A r =', ar, ' c r =', sum(c[j] * ray[j] for j in range(n)))

check('model 1: min -x, x - y <= 1, x + y >= 1', [F(-1), F(0)], [[F(1), F(-1)], [F(1), F(1)]], [None, F(1)], [F(1), None],
      ([F(1), F(0)], [F(1), F(1)]))
check('model 2: min -x, x - y <= 1, z >= 1', [F(-1), F(0), F(0)], [[F(1), F(-1), F(0)], [F(0), F(0), F(1)]], [None, F(1)], [F(1), None],
      ([F(0), F(-1), F(0)], [F(1), F(0)]))
