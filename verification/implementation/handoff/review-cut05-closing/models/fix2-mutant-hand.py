from fractions import Fraction as F
import math
def up_div(x, y):
    q = x / y
    return q if F(q) >= F(x) / F(y) else math.nextafter(q, math.inf)
def up_add(x, y):
    s = x + y
    return s if F(s) >= F(x) + F(y) else math.nextafter(s, math.inf)
# F6: own (0.75, 3*2^-56, 0), entry (1, 0, 0)
q = 1 / 0.75
print("F6: q", q.hex(), "3q == 4 - 2^-52:", 3 * F(q) == 4 - F(1, 2**52))
A = F(0.75) + 3 * F(1, 2**56)
L = 0.75 - 2.0**-53
print("   L", L.hex(), "L <= |A| exactly-down:", F(L) <= A and F(math.nextafter(L, 1)) > F(0.75) - 3 * F(1, 2**56))
res = 1 - F(q) * A
print("   exact residual 1 - q*A == 2^-108:", res == F(1, 2**108))
E = up_div(2.0**-108, L)
print("   E", E.hex(), "== 0x1.5555555555557p-108:", E == float.fromhex("0x1.5555555555557p-108"))
dev = abs(1 / A - F(q))
print("   |1/A - q| == 2^-108/A:", dev == F(1, 2**108) / A, "~", float(dev), " E >= it:", F(E) >= dev, " 0 < it:", 0 < dev)
# F7: own (7, -2^-53, 0), entry (7, 0, 0)
s = 1 / 7
print("F7: s", s.hex(), "7s == 1 - 2^-54:", 7 * F(s) == 1 - F(1, 2**54))
A = 7 - F(1, 2**53); L = 7 - 2.0**-50
print("   L", L.hex(), "down of 7 - 2^-53:", F(L) <= A and F(math.nextafter(L, 8)) > A)
c2 = (2.0**-53) / 7
print("   c2", c2.hex(), "== s*2^-53:", c2 == s * 2.0**-53)
C = 1 + F(c2)
R = 7 - C * A
print("   R == 2^-107 (1 + 2s):", R == F(1, 2**107) * (1 + 2 * F(s)))
Rv = float(R); Rl = float(R - F(Rv))
print("   R pair", Rv.hex(), Rl.hex(), "exact pair:", F(Rv) + F(Rl) == R)
num = up_add(abs(Rv), abs(Rl))
E = up_div(num, L)
E7 = up_div(abs(Rv), L)
n3 = (abs(R)) / F(L)
print("   numerator", num.hex(), "E", E.hex(), "E under F7", E7.hex())
print("   E7 < N3_measured bound (|R̂| + r)/L:", F(E7) < n3, " E >= it:", F(E) >= n3)
dev = abs(7 / A - C)
print("   exact |7/A - C| == R/A:", dev == R / A, " E7 >= it:", F(E7) >= dev)
# F8: own (3, 0, 0), entry (0, 0, 1)
t3 = 1 / 3
print("F8: fl(1/3)", t3.hex(), "< 1/3:", F(t3) < F(1, 3), " up:", up_div(1.0, 3.0).hex())
