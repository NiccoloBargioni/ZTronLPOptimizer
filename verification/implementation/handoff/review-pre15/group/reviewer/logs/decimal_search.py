# Exact multiples in decimal that the residual test of P8 does not call rounded.
from fractions import Fraction as F
import itertools
def fl(x): return float(x)  # round-to-nearest of an exact rational
worst=0; hits=[]
decs=[F(i,10) for i in range(1,40)]+[F(i,100) for i in range(1,100,7)]
lams=[F(3),F(7),F(1,3),F(11,10),F(-3),F(13,10),F(9)]
for a1,a2 in itertools.permutations(decs[:30],2):
    for lam in lams:
        j=(fl(a1),fl(a2)); k=(fl(lam*a1),fl(lam*a2))
        ratio=k[0]/j[0]
        r=fl(F(k[1])-F(-ratio)*0 - F(ratio)*F(j[1]))  # fused: one rounding
        units=abs(r)/(abs(k[1])*2**-53) if r else 0
        if units>worst: worst=units
        if units>4: hits.append((str(a1),str(a2),str(lam),units))
print("worst units",worst,"cases over 4:",len(hits)); print(hits[:5])
