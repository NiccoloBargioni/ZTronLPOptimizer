import sys; sys.path.insert(0, '.')
from port import *
import mutants2 as M
inf = INF
lp, y = M.twice(); print("twice:"); dualBound(lp, y, trace=True)
print("reordered:"); dualBound(M.reordered(-inf, inf), M.Y, trace=True)
lp = LP([0.0], [-inf], [inf], [[4.32e-07],[0.000989],[-4.32e-07],[-0.000989]], [0]*4, [0]*4)
y = [5.99, 0.588, 5.99, 0.588]
print("decimal zero:", dualBound(lp, y, trace=True), exact_bound(lp, y))
lpb = LP([0.0], [-1.0], [1.0], [[4.32e-07],[0.000989],[-4.32e-07],[-0.000989]], [0]*4, [0]*4)
print("same, boxed:", dualBound(lpb, y))
lpf = LP([2.0**-1000], [-inf], [inf], [[2.0**-500]], [0], [0])
print("2^-1000 exact:", dualBound(lpf, [2.0**-500]), exact_bound(lpf, [2.0**-500]))
