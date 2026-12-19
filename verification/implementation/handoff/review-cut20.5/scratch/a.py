from fractions import Fraction as F
import math
s=1.0/6
orig = (1.0*s - 0.0)/math.sqrt(1.0)
xp = 1.0 - s
act = 0.0 + (-1.0)*xp
turned = (act - (-1.0))/math.sqrt(1.0)
print(repr(orig), repr(turned), turned-orig, F(turned)-F(orig))
# side test
print(F(0.3)-3*F(0.1), float(F(0.3)-3*F(0.1)), 0.3-0.1*3, -2**-55)
print(F(0.3)*2**55, F(0.1)*3*2**55)
# hand-built
print(0.25/math.sqrt(5), 0.25/math.sqrt(2))
# viol of hand-built after
print((-1.0*0.75 + 1.0*1.0) - 0.0, ((-1*0.75)+(-1*2.0)) - (-3.0))
