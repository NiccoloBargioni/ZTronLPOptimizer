import random, math, sys
from fractions import Fraction as F
def msum_swift(terms):
    partials=[]
    for t in terms:
        x=t; kept=[]
        for p in partials:
            y=p
            if abs(x)<abs(y): x,y=y,x
            hi=x+y; lo=y-(hi-x)
            if lo!=0: kept.append(lo)
            x=hi
        kept.append(x); partials=kept
    total=0.0
    for p in partials: total+=p
    return total, partials
random.seed(int(sys.argv[1]))
worst=0;W=None
def rnd():
    k=random.randint(-3,3)
    c=random.choice([math.ldexp(1,k), math.ldexp(1,k)-math.ldexp(1,k-53), math.ldexp(1,k)+math.ldexp(1,k-52), math.ldexp(1,k)*1.5, math.ldexp(1,k-54)+math.ldexp(1,k-106), math.ldexp(1,k-53), math.ldexp(1,k-54)*3])
    return random.choice([-1,1])*c
for trial in range(400000):
    terms=[rnd() for _ in range(random.randint(2,9))]
    got,parts=msum_swift(terms)
    ex=sum(F(t) for t in terms)
    cr=float(ex)
    if got==cr: continue
    u=math.ulp(cr)
    e=float(abs(F(got)-ex)/F(u))
    if e>worst: worst=e;W=(terms,got,cr,parts)
print(worst,W)
