from fractions import Fraction as F
import math
for rhs,a,R in [(1.0,0.1,3.0),(0.3,0.1,3.0),(1.0,0.1,7.0),(2.0,0.7,3.0),(0.5,0.1,3.0)]:
    ex = F(rhs)-F(a)*F(R)
    near = float(ex)  # fma result
    naive = rhs - a*R
    print(rhs,a,R, F(near)-ex, F(naive)-ex, repr(near), repr(math.nextafter(near, math.inf)) if F(near)<ex else '')
