# The Defect model of the Lean file / of theRowErrorCoversAMissAtEveryFeasiblePoint, through the real code.
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from fractions import Fraction as F
from lib import *

defect = dict(
    m=2, n=4, xl=[0, -1e6, 0, 0], xu=[10, 1e6, 10, 10], rl=[2.5, 0], ru=[2.5, 0], integer=[1, 0, 1, 0],
    status=[BASIC, BASIC, AT_LOWER, AT_LOWER, FIXED, FIXED], x=[2.5, 0, 0, 0],
    A=[[1, 0, 0.25, 1], [0, 1, 0, 1e6]], rho=[[1, -1e-12], [0, 1]], j=0)
exact = dict(defect, rho=[[1, 0], [0, 1]])
# The same with x1 free: the infinite-bound gap on a solve that is off.
free = dict(defect, xl=[0, -INF, 0, 0], xu=[10, INF, 10, 10])
# The former measure cannot be run (it is not in the code); the numbers are recomputed below.

res = run([defect, exact, free])
r = res[0]
print("== Defect, x1 in [-1e6, 1e6]")
print("rowError", repr(r["rowError"]), "== nextUp(1e-6):", r["rowError"] == next_up(1e-6))
print("hand 1e-12*1e6 == 1e-6:", 1e-12 * 1e6 == 1e-6, " remainder > 0:", fma(1e-12, 1e6, -(1e-12 * 1e6)) > 0)
print("row", r["row"])
print("shift", r["shift"])
print("cut", r["cut"])

def feasible_points():
    pts = []
    for x2 in range(0, 11):
        for q in range(0, 41):
            x3 = F(q, 4)
            x0 = F(5, 2) - F(x2, 4) - x3
            x1 = -1000000 * x3
            if x0 >= 0 and x0.denominator == 1 and x1 >= -1000000:
                pts.append([x0, x1, F(x2), x3])
    return pts

pts = feasible_points()
print("feasible integer points:", len(pts))
row = r["row"]
worst = None
for x in pts:
    s = activity(defect, x)
    assert s == [F(5, 2), 0]
    # the left side of the handed-out equation, exactly
    L = x[0] + sum(F(e) * x[k] for k, e, _ in row["structural"]) + sum(F(e) * s[i] for i, e in row["logical"])
    entries = sum(F(err) * abs(x[k]) for k, _, err in row["structural"])
    miss = abs(F(-1e-12) * x[1])
    over = abs(L) - F(row["rowError"])
    ok = abs(L) <= F(row["rowError"]) + entries
    lhs = cut_left_side(defect, r["cut"], x)
    rhs = cut_right_side(r["cut"])
    rhs0 = 1 - F(r["cut"]["valueError"]) / min(F(r["cut"]["fraction"]), 1 - F(r["cut"]["fraction"]))
    print([float(v) for v in x], "|L|=%.6e" % float(abs(L)), "|L|-rowError=%.3e" % float(over),
          "covered with entries:", ok, " cut lhs-1=%.3e" % float(lhs - 1), "lhs>=relaxed:", lhs >= rhs0)
    assert ok and lhs >= rhs
print("far point (2,-5e5,0,0.5): lhs-1 = %.6e" % float(cut_left_side(defect, r["cut"], [F(2), F(-500000), F(0), F(1, 2)]) - 1))
print("relaxation valueError/room = %.6e" % (r["cut"]["valueError"] / min(r["cut"]["fraction"], 1 - r["cut"]["fraction"])))

print("== exact solve")
print(res[1]["rowError"], res[1]["cut"])
print("== Defect with x1 free (weight 1): the gap")
g = res[2]
print("rowError", g["rowError"], "cut", g["cut"])
far = [F(2), F(-500000), F(0), F(1, 2)]
lhs = cut_left_side(free, g["cut"], far)
print("at the far feasible point: lhs - 1 = %.6e ; allowed relaxation = %.3e ; violated beyond it: %s" % (
    float(lhs - 1), float(1 - cut_right_side(g["cut"])), lhs < cut_right_side(g["cut"])))
