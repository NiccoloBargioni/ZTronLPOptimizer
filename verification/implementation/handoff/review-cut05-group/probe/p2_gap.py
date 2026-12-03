# The infinite-bound gap on a correctly rounded inverse row (no defect in the solve).
# Rows: x0 + x1 + 0.25*x2 + c*x3 = 2.5 ; 3*x1 - K*x3 = 0.  x0 int [0,10], x1 cont [0, inf) basic;
# x2 int [0,10], x3 cont [0,10] at lower. B = [[1,1],[0,3]], row 0 of B^-1 = (1, -1/3), computed as (1, -fl(1/3)).
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from fractions import Fraction as F
from lib import *

third = 1.0 / 3.0
def model(K, x1_upper):
    c = 1 - third * K           # exact for K a power of two up to 2^52: checked below
    assert F(c) == 1 - F(third) * F(K), "c is not exact"
    return dict(
        m=2, n=4, xl=[0, 0, 0, 0], xu=[10, x1_upper, 10, 10], rl=[2.5, 0], ru=[2.5, 0], integer=[1, 0, 1, 0],
        status=[BASIC, BASIC, AT_LOWER, AT_LOWER, FIXED, FIXED], x=[2.5, 0, 0, 0],
        A=[[1, 1, 0.25, c], [0, 3, 0, -K]], rho=[[1, -third], [0, third]], j=0)

for K in [2.0 ** 32, 2.0 ** 40, 2.0 ** 20]:
    for upper in [INF, None]:
        # the far feasible integer point: x0 = 2, x2 = 0, row 0 and row 1 exactly
        c = F(1 - third * K)
        x3 = F(1, 2) / (c + F(K) / 3)
        x1 = F(K) * x3 / 3
        ub = INF if upper is INF else float(2 ** math.ceil(math.log2(float(x1))))  # a finite bound that holds at the point
        case = model(K, ub)
        r = run([case])[0]
        x = [F(2), x1, F(0), x3]
        assert activity(case, x) == [F(5, 2), 0] and 0 <= x3 <= 10 and (ub == INF or x1 <= F(ub))
        cut = r["cut"]
        lhs = cut_left_side(case, cut, x)
        allowed = 1 - cut_right_side(cut)
        clean = allowed + F(1e-9) * 2   # Cut.clean: 1e-9*(1 + |lower|) with lower about 1
        print("K=2^%d x1 upper=%g: x1=%.6g x3=%.12g rowError=%.3e entries=%s" % (
            math.log2(K), ub, float(x1), float(x3), r["rowError"], [(k, e, err) for k, e, err in r["row"]["structural"]]))
        print("   terms=%s f0=%g valueError=%.3e  lhs-1=%.6e  allowance V/room+8ulp=%.3e (+2e-9 of clean=%.3e)  INVALID beyond both: %s" % (
            cut["terms"], cut["fraction"], cut["valueError"], float(lhs - 1), float(allowed), float(clean), lhs < 1 - clean))
        # the true miss of the row for this rho: d1* = 1 - 3*third
        d1 = 1 - 3 * F(third)
        print("   exact d1* = %.4e (2^-54 = %.4e); miss d1*x1 = %.4e" % (float(d1), 2.0 ** -54, float(d1 * x1)))
