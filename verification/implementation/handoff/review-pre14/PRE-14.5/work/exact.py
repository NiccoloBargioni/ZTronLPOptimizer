from fractions import Fraction as F
a1y = F(1 - 1e-11); u1 = F(0.0005); l2 = F(1.00000001)
y = F(1); t = F(5000000075, 10**13)  # x + y
x = t - y
print("x in [-1,1]:", -1 <= x <= 1)
print("row0 1000(x+y) in [-1,1]:", -1 <= 1000*t <= 1, float(1000*t))
print("row1 x + a1y*y <= u1:", x + a1y*y <= u1, float(x + a1y*y - u1))
print("row2 2000x+2000y >= l2:", 2000*t >= l2, float(2000*t - l2))
print("double gap:", 1.00000001/2 - 0.0005/0.001)
