import sys; sys.path.insert(0, '.')
from fractions import Fraction as F
from mir import *
import itertools
pows = [F(1, 2), F(1), F(2), F(4)]
third = [F(n, 4) for n in range(-12, 13) if n != 0]
found = 0
for d1, d2 in itertools.permutations(pows, 2):
    for s1, s2 in itertools.product([1, -1], repeat=2):
        for a3 in third:
            for rhs8 in range(-16, 41):
                rhs = F(rhs8, 8)
                ints = [(s1 * d1, F(3)), (s2 * d2, F(3)), (a3, F(1))]
                r1 = mir_row(ints, [], rhs, d1); r2 = mir_row(ints, [], rhs, d2)
                if r1 is None or r2 is None or r1 == r2: continue
                n1 = sum(g * g for g in r1[0]); n2 = sum(g * g for g in r2[0])
                if n1 != n2 or n1 == 0: continue
                for x1n, x2n in itertools.product(range(1, 24), repeat=2):
                    x1, x2 = F(x1n, 8), F(x2n, 8)
                    if not x1 > x2: continue
                    for x3 in (F(0), F(1)):
                        xb = [x1, x2, x3]
                        v1, v2 = violation(r1, xb, []), violation(r2, xb, [])
                        if v1 == v2 and v1 > 0 and sum(a * x for (a, _), x in zip(ints, xb)) <= rhs:
                            b = best(ints, [], rhs, xb, [])
                            # the halvings must not beat it
                            if b[1] in (d1, d2) and d2 > d1:
                                found += 1
                                if found <= 4:
                                    print([str(a) for a, _ in ints], "<=", rhs, "at", [str(x) for x in xb], "| d", d1, [str(g) for g in r1[0]], r1[2], "| d", d2, [str(g) for g in r2[0]], r2[2], "viol", v1, "best delta", b[1])
print("found", found)
