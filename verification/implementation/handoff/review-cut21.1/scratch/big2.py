import random
from fractions import Fraction as F
random.seed(2)
mx=0;ex=None
for _ in range(20000):
    a=[random.uniform(1e10,1e11) for _ in range(4)]
    z=[random.uniform(0,1) for _ in range(4)]
    t=float(sum(F(ai)*F(zi) for ai,zi in zip(a,z)))  # nearest double to exact activity
    act=0.0
    for ai,zi in zip(a,z): act+=ai*zi
    act+= -t
    s=-act
    if s>mx: mx=s;ex=(a,z,t)
print(mx, ex)
