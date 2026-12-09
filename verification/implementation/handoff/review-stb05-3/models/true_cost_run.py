# finiteExample: min -x + 2y, x - y <= 1, x,y >= 0 (DualPhaseOneTests.swift:31). Exact trace of the
# dual run on the boxes with the TRUE costs, from the all-logical basis (what the run would do if
# the caller's perturbed costs were taken off at entry), against the step's test which plants c0=1.
from fractions import Fraction as F
c = [F(-1), F(2)]; a = [F(1), F(-1)]
d = c[:]                                    # slack basis
x = [F(1) if d[0] < 0 else F(0), F(1) if d[1] < 0 else F(0)]   # lower-only boxes [0,1]
s = a[0]*x[0] + a[1]*x[1]; print("start x_N", x, "s", s, "box [-1,0] violated:", s > 0)
# s above its upper end 0: sign +1, rho = -1, entries s*rho*a = (-1, +1)
e = [-a[0], -a[1]]
cand = []
if x[0] == 1 and e[0] < 0: cand.append(("x", min(d[0], 0) / e[0], e[0]))
if x[1] == 0 and e[1] > 0: cand.append(("y", max(d[1], 0) / e[1], e[1]))
cand.sort(key=lambda t: t[1]); print("candidates (name, ratio, entry)", cand)
gap = s - 0; red = abs(cand[0][2]) * 1; print("long step: gap", gap, "reduction", red, "-> gap-red <= tol: stop, enter", cand[0][0])
# x enters, s leaves at its upper end 0 (true: upper-only, status atUpper)
yrow = c[0] / a[0]                           # basis {x}
d_s = 0 + yrow; d_y = c[1] - a[1] * yrow
print("after the pivot: d_s", d_s, "(atUpper needs <= 0)", "d_y", d_y, "(atLower needs >= 0) -> .dualFeasible")
print("the step's code with cost[0]=1 planted: d=(1,2) -> box vertex feasible, 0 pivots; true d=(-1,2,0) -> .dualInfeasible")
