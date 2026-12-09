# min x + y  s.t.  x + 2y = 1, x free, y >= 0; Simplex(.dual, presolve:false, scaling:.none, maxIterations:1)
from fractions import Fraction as F
# new path: phase-1 pivot leaves basis {x}; y flipped to box upper 1; s fixed at 0 in the box
x_sub = F(0) - 2*F(1)                 # subproblem: x + 2*1 = 0
x_true = F(1) - 2*F(0)                # after removePhaseOneBounds: y -> 0, s -> 1
x_boxes = F(1) - 2*F(10**6)           # installArtificialBounds: d_y = 1 - 2 = -1 < 0 -> y at 1e6
print("subproblem x", x_sub, "consistent x", x_true, "x under +-1e6 boxes (kept stale)", x_boxes)
print("reported objective", x_boxes + 0, "row activity", x_boxes + 2*0, "violation", abs(x_boxes - 1))
# old path: boxes on slack basis: x at -1e6, y at 0; y enters (ratio 1/2 < 1), s -> 1
y_old = (F(1) - F(-10**6)) / 2
print("old path stale y", y_old, "true y with x=0", F(1, 2), "objective", y_old, "violation", abs(2*y_old - 1))
