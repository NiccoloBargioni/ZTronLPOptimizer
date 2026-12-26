from fractions import Fraction as F
import random
random.seed(1)
# row a1*x - a2*z >= 0, integers, exact activity 0 ; multiplier y ; p = fl(y*a)
best=[]
for a1,a2 in [(7000,3000),(700,300),(7,3),(1700,1300)]:
  for k in (10**5,10**6,10**7,10**8):
    for y in (0.1,0.3,0.7,1/3,0.9,1.1,2.3,1/7):
      g=1
      x=a2*k//100; z=a1*k//100
      if x>1e9 or z>1e9: continue
      p1,p2=y*a1,y*a2
      act=F(p1)*x-F(p2)*z
      slack=1e-7*min(1,max(p1,p2))+1e-9
      if act< -slack: best.append((max(x,z),a1,a2,y,x,z,p1,p2,float(act),float(act)/slack))
best.sort()
for b in best[:25]: print(b)
