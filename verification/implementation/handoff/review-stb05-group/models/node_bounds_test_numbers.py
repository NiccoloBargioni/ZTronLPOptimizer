# Exact numbers (Fraction) for the proposed test aNodeThatEntersPhaseOneKeepsItsBounds:
# minimize -x + 2y, x - y <= 1, x + y >= 1, x >= 0, y >= 0; the node holds y in [1/4, 3].
# Engine form: A x - s = 0, s1 <= 1, s2 >= 1; reduced cost of a logical = its row dual.
from fractions import Fraction as F
from itertools import product
c = [F(-1), F(2)]
A = [[F(1), F(-1)], [F(1), F(1)]]
# all-logical start
print('start: s = (0, 0); s2 = 0 < 1 is primal infeasible; d = c = (-1, 2): x lower-only with d < 0 is dual infeasible')
# subproblem boxes at the node: x [0,1]; y true [1/4,3] -> boxed -> [0,0]; s1 (upper-only) [-1,0]; s2 (lower-only) [0,1]
# after the one pivot (x in, s1 out at 0): basis {x, s2}
# duals: B = columns x and s2 of [A -I] = [[1,0],[1,-1]]; B^T y = c_B = (-1, 0)
y2 = F(0); y1 = F(-1) - y2
dy = c[1] - (A[0][1] * y1 + A[1][1] * y2)
ds1 = y1
print('after phase 1: y =', (y1, y2), ' d_y =', dy, ' d_s1 =', ds1, '-> y at its lower bound, s1 at its upper bound: dual feasible')
def vertex(ylow, s1):
    x = s1 + ylow          # row 1: x - y - s1 = 0
    s2 = x + ylow          # row 2
    return x, ylow, s1, s2, c[0] * x + c[1] * ylow
print('as built    (y at the node bound 1/4): x, y, s1, s2, objective =', vertex(F(1, 4), F(1)))
print('the mutant  (y at the problem bound 0): x, y, s1, s2, objective =', vertex(F(0), F(1)))
# optimum of the node LP by enumeration of vertices on a grid-free argument: objective = -x + 2y with x <= 1 + y
print('node optimum: x = 1 + y, objective = -1 + y, least at y = 1/4: -3/4; root optimum (y >= 0): -1')
