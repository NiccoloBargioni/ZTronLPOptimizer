from fractions import Fraction as F
a1y = F(1 - 5e-11); u1 = F(5e-7); l2 = F(1.000002); big=F(1e6); big2=F(2e6)
y = F(1); t = F(50003, 10**11)
x = t - y
print("x in [-1,1]:", -1 <= x <= 1)
print("row0:", -1 <= big*t <= 1, float(big*t))
print("row1:", x + a1y*y <= u1, float(x + a1y*y - u1))
print("row2:", big2*t >= l2, float(big2*t - l2))
print("double gap:", 1.000002/2 - 5e-7/(1/1e6), 1/1e6)
