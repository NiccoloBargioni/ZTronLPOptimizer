import math, random
from fractions import Fraction as F
exec(open('search.py').read().split('random.seed(94)')[0])
random.seed(7)
from collections import Counter
c=Counter()
for kind,den in [("tenths",10),("hundredths",100)]:
  for trial in range(150000):
    n=random.randint(2,10)
    iw=[random.randint(1,30*den//10) for _ in range(n)]
    w=[i/den for i in iw]
    sub=[i for i in iw if random.random()<0.5]
    mode=random.randint(0,1)
    cap = (sum(sub)/den) if mode==0 else sum(w[k] for k,i in enumerate(iw) if i in sub)
    xh=[random.choice([0.0,1.0,random.random()]) for _ in range(n)]
    r=run(w,cap,xh)
    if r is None: continue
    g,m,tc,cert=r
    c[(kind,mode,"covers")]+=1
    if tc and not cert:
        c[(kind,mode,"refused")]+=1
        # decimal reading of the refused cover: weights vs decimal cap
        dec=sum(F(iw[p],den) for p in m); deccap=F(sum(sub),den) if mode==0 else None
        c[(kind,mode,"refused, decimal cover" if (deccap is not None and dec>deccap) or (deccap is None and dec>F(sum(sub),den)) else "refused, decimal NOT cover")]+=1
for k,v in sorted(c.items()): print(k,v)
