"""Finding 2 of the closing review of PRE-14: are its two models infeasible exactly?

Exact rational arithmetic on the doubles of the reviewer's test
(findings/ReviewPRE14GroupMergedScaleFindingTests.swift). For each model a certificate of
Farkas: multipliers on the rows whose combination cannot hold over the bounds. Prints the
exact gap of the certificate as a decimal. Usage: python3 -I exact-finding2.py
"""
from fractions import Fraction as F

def show(name, value):
    print(f"{name}: {float(value):.6e}  (exact sign: {'> 0' if value > 0 else '<= 0'})")

# Seed 738.  r3: 300x + 300y = b3.   r1: x + c*y = b1.   y >= 0.
b3, b1, c = F(0.299999955), F(0.000999999), F(1.00000000005)
# r1 - r3/300:  (c - 1)*y = b1 - b3/300, with c > 1 and y >= 0 the left side is >= 0.
print("seed 738")
show("  c - 1", c - 1)
show("  b3/300 - b1 (what the left side would have to be, negated)", b3 / 300 - b1)
print("  infeasible exactly:", (c - 1) > 0 and (b1 - b3 / 300) < 0)
# The nearest point: y = 0, x = b3/300; row r1 is then missed by b3/300 - b1.
show("  the miss of row r1 at the point x = b3/300, y = 0", b3 / 300 - b1)
show("  the miss of row r3 at the point x = b1, y = 0 (in r3's units)", 300 * (b3 / 300 - b1))

# Seed 699.  r1: x + a*y + b*z >= d1.   r2: p*x + q*y + r*z <= e2.   x >= 0, y free, 0 <= z <= 10.
a, b, d1 = F(0.0001), F(0.003), F(0.0010000003)
p, q, r, e2 = F(300.000000015), F(0.03), F(0.8999999999999999), F(0.3)
# u1*r1 - u2*r2 with u1 = q/a and u2 = 1 cancels y exactly:
u1 = q / a
cx = u1 - p            # coefficient of x in  u1*r1 - r2 >= u1*d1 - e2
cz = u1 * b - r        # coefficient of z
rhs = u1 * d1 - e2
# The left side is at most max(cx, 0)*inf ... so cx must be <= 0; z contributes at most max(cz,0)*10.
print("seed 699")
show("  u1 = q/a, minus 300", u1 - 300)
show("  coefficient of x (must be <= 0, x >= 0)", cx)
show("  coefficient of z", cz)
upper = (cz * 10 if cz > 0 else F(0))
show("  the most the left side can be over the bounds", upper)
show("  what it has to reach", rhs)
print("  infeasible exactly:", cx <= 0 and upper < rhs)
show("  the gap of the certificate", rhs - upper)
show("  the same gap in row r1's units (divided by u1)", (rhs - upper) / u1)
