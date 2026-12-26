from fractions import Fraction as F
import random, math
def up(f):
    d=float(f)   # nearest
    return d if F(d)>=f else math.nextafter(d,math.inf)
def dn(f):
    d=float(f); return d if F(d)<=f else math.nextafter(d,-math.inf)
def closes(p,x,r):
    t=0.0
    for a,b in zip(p,x): t=up(F(t)+F(up(F(a)*F(b))))
    s=up(F(1e-7)*F(min(1,max(map(abs,p)))))
    return t<dn(F(r)-F(s)), float(F(t)-F(r))
random.seed(3)
for terms in (2,3,5,10,30):
  for big in (10**6,10**7,10**8,10**9):
    for cmax in (100,10000):
      N=400; bad=0; ex=None; worst=0
      for _ in range(N):
        a=[random.randint(1,cmax)*random.choice((1,-1)) for _ in range(terms)]
        x=[random.randint(big//10,big) for _ in range(terms)]
        rl=sum(i*j for i,j in zip(a,x))
        y=random.choice((0.1,0.3,0.7,1/3,1/7,2/3,1.1,2.3,3/7,random.random()))
        p=[y*c for c in a]; r=y*rl; r=r-1e-9*(1+abs(r))
        c,m=closes(p,x,r)
        if c:
          bad+=1
          if m<worst: worst=m; ex=(a,x,rl,y)
      if bad: print(terms,big,cmax,bad,'/',N,worst, ex if terms<=3 else '')
# exact activity zero right-hand side: a.x = 0, no relaxation from |constant|
print('zero rhs')
for terms in (2,3,5,10,30):
  for big in (10**5,10**6,10**7,10**8,10**9):
    for cmax in (100,10000):
      N=400; bad=0; ex=None; worst=0
      for _ in range(N):
        a=[random.randint(1,cmax)*random.choice((1,-1)) for _ in range(terms-1)]
        x=[random.randint(big//10,big) for _ in range(terms-1)]
        s=sum(i*j for i,j in zip(a,x))
        if s==0: continue
        # last column takes the rest: coefficient d with s%d==0
        c=0
        for d in range(cmax,0,-1):
            if s%d==0 and abs(s)//d<=big: c=d;break
        if c==0: continue
        a.append(-c if s>0 else c); x.append(abs(s)//c)
        y=random.choice((0.1,0.3,0.7,1/3,1/7,2/3,1.1,2.3,3/7,random.random()))
        p=[y*q for q in a]
        c2,m=closes(p,x,-1e-9)
        if c2:
          bad+=1
          if m<worst: worst=m; ex=(a,x,y)
      if bad: print(terms,big,cmax,bad,'/',N,worst, ex if terms<=3 else '')
