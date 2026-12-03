import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from fractions import Fraction as F
from lib import *

# ---- the textbook example, inverse rows injected correctly rounded: B = [[-1,1],[8,2]], B^-1 = [[-0.2,0.1],[0.8,0.1]]
tb = dict(m=2, n=2, xl=[0, 0], xu=[10, 10], rl=[-INF, -INF], ru=[2, 17], integer=[1, 1],
          status=[BASIC, BASIC, AT_UPPER, AT_UPPER], x=[1.3, 3.3], A=[[-1, 1], [8, 2]], rho=[[-0.2, 0.1], [0.8, 0.1]], j=0)
for j in (0, 1):
    r = run([dict(tb, j=j)])[0]
    cut = r["cut"]
    print("textbook row of x%d: rowError=%.3e entries=%s" % (j, r["rowError"], r["shift"]["entries"]))
    print("   value=%r f0=%r valueError=%.3e terms=%s" % (r["shift"]["value"], cut["fraction"], cut["valueError"], cut["terms"]))
    print("   gamma - 2/7 = %.3e, gamma - 1/3 = %.3e" % (cut["terms"][0][1] - 2 / 7, cut["terms"][1][1] - 1 / 3))
    pts = 0
    worst = None
    for x0 in range(11):
        for x1 in range(11):
            if -x0 + x1 <= 2 and 8 * x0 + 2 * x1 <= 17:
                pts += 1
                lhs = cut_left_side(tb, cut, [F(x0), F(x1)])
                assert lhs >= cut_right_side(cut)
                if worst is None or lhs < worst[0]:
                    worst = (lhs, x0, x1)
    print("   %d integer points; smallest left side - 1 = %.3e at (%d, %d); 1 - V/room - 8ulp = 1 - %.3e" % (
        pts, float(worst[0] - 1), worst[1], worst[2], float(1 - cut_right_side(cut))))
# the exact hand numbers
t = lambda x0, x1: (2 + x0 - x1, 17 - 8 * x0 - 2 * x1)
print("hand: (2/7)t0+(1/3)t1 at (1,3) =", F(2, 7) * t(1, 3)[0] + F(1, 3) * t(1, 3)[1], "; 5x0+2x1<=11 at LP point:", 5 * 1.3 + 2 * 3.3)

# ---- the Healthy model of the Lean file with bounds W on x1 (and x3): how large can W get
third = 1.0 / 3.0
print()
for W in [1e9, 1e12, 1e13, 1e14, 1e15, 1e16]:
    h = dict(m=2, n=5, xl=[0, -W, 0, 0, 0], xu=[10, W, 10, W, 10], rl=[2.5, 0], ru=[2.5, 0], integer=[1, 0, 1, 0, 0],
             status=[BASIC, BASIC, AT_LOWER, AT_LOWER, AT_LOWER, FIXED, FIXED], x=[2.5, 0, 0, 0, 0],
             A=[[1, 1, 0.25, 0, 1], [0, 3, 0, -1, 0]], rho=[[1, -third], [0, third]], j=0)
    r = run([h])[0]
    exact_miss = (1 - 3 * F(third)) * F(W)
    line = "Healthy W=%g: rowError=%.4e  exact miss over bounds=%.4e (ratio %.1f)" % (W, r["rowError"], float(exact_miss), r["rowError"] / float(exact_miss))
    if r["row"] is None:
        line += "  ROW nil"
    elif r["cut"] is None:
        line += "  CUT nil"
    else:
        c = r["cut"]
        line += "  cut f0=%g V=%.3e relaxation V/room=%.3e" % (c["fraction"], c["valueError"], c["valueError"] / min(c["fraction"], 1 - c["fraction"]))
    print(line)
# the same with a relative solve error of 1e-13 on rho (the question of the brief), bounds 1e12
for eps, W in [(1e-13, 1e12), (1e-13, 4e12), (1e-13, 5.1e12), (1e-15, 1e12), (1e-13, 1e9)]:
    h = dict(m=2, n=5, xl=[0, -W, 0, 0, 0], xu=[10, W, 10, W, 10], rl=[2.5, 0], ru=[2.5, 0], integer=[1, 0, 1, 0, 0],
             status=[BASIC, BASIC, AT_LOWER, AT_LOWER, AT_LOWER, FIXED, FIXED], x=[2.5, 0, 0, 0, 0],
             A=[[1, 1, 0.25, 0, 1], [0, 3, 0, -1, 0]], rho=[[1, -third * (1 + eps)], [0, third]], j=0)
    r = run([h])[0]
    c = r["cut"]
    print("solve off by %g relative, W=%g: rowError=%.4e row=%s cut=%s" % (
        eps, W, r["rowError"], "nil" if r["row"] is None else "given",
        "nil" if c is None else "V/room=%.3e at f0=%g" % (c["valueError"] / min(c["fraction"], 1 - c["fraction"]), c["fraction"])))

# ---- the doc example of rowError(ofBasicColumn:): rho = (1, -0.7/3) on the column (0.7, 3)
rho1 = -0.7 / 3
print()
print("fl(rho1*3) == -0.7:", rho1 * 3 == -0.7, " exact miss 0.7 + 3*rho1 = %.4e" % float(F(0.7) + 3 * F(rho1)),
      " e = 2*ulp*(0.7+0.7) = %.4e" % (2 * ULP * 1.4))
