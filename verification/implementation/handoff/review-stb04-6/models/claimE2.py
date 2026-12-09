import math
from fractions import Fraction as F
exec(open('claimE.py').read().split('found=')[0].split('random.seed')[0])
exec('\n'.join(l for l in open('claimE.py').read().split('found=')[0].splitlines() if l.startswith(('def','    ')) ))
best=None
for k in range(1,9):
  for p in range(0,8):
    for q in range(1,8):
      B=[[1.0,1.0],[1.0,1.0+k*2**-52]]
      x=[0.0,0.0]; s=[1.0, p/q]
      r=resid(B,x,s)
      d=lu_solve(B,[-v for v in r])
      x2=[x[0]+d[0],x[1]+d[1]]
      r2=resid(B,x2,s)
      ratio=max(map(abs,r2))/max(map(abs,r))
      if best is None or ratio>best[0]: best=(ratio,k,p,q,r,d,x2,r2)
      if ratio>0.25: print(ratio,k,p,q,r,d,r2)
print('best',best)
