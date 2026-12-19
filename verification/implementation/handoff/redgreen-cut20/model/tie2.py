import sys; sys.path.insert(0, '.')
from fractions import Fraction as F
from mir import *
import itertools
vals = [F(n, 4) for n in range(1, 17)]
found = 0
for a1, a2 in itertools.permutations(vals, 2):
    if not a1 < a2: continue          # the first term (larger x̄*) has the smaller divisor
    for rhs8 in range(1, 80):
        rhs = F(rhs8, 8)
        ints = [(a1, F(5)), (a2, F(5))]
        r1 = mir_row(ints, [], rhs, a1); r2 = mir_row(ints, [], rhs, a2)
        if r1 is None or r2 is None or r1 != r2: continue
        for x1n, x2n in itertools.product(range(1, 40), repeat=2):
            x1, x2 = F(x1n, 8), F(x2n, 8)
            if not x1 > x2: continue
            xb = [x1, x2]
            v = violation(r1, xb, [])
            if v > 0 and a1 * x1 + a2 * x2 <= rhs:
                b = best(ints, [], rhs, xb, [])
                if b[1] == a2:
                    found += 1
                    if found <= 5: print(str(a1), str(a2), "<=", rhs, "at", str(x1), str(x2), "row", [str(g) for g in r1[0]], r1[2], "viol", v, "best", b[1], b[2])
                    break
print("found", found)
