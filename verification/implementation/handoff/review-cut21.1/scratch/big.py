import random
from fractions import Fraction as F
random.seed(1)
best=None
for _ in range(20000):
    a=[random.choice([3e10,7e10,1.3e11]) for _ in range(3)]
    z=[random.choice([0.1,0.3,0.7,0.35,0.45]) for _ in range(3)]
    # t = exact activity rounded once (the best a solver can give)
    t=float(sum(F(ai)*F(zi) for ai,zi in zip(a,z)))
    act=0.0
    for ai,zi in zip(a,z): act+=ai*zi
    act+= -1.0*t
    s=0.0-act
    if s>1e-6 and (best is None or s>best[0]): best=(s,a,z,t)
print(best)
