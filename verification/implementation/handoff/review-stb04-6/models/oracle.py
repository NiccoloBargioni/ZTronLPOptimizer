import random, math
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
def ulp(v): return math.ulp(v)
def err_ulps(terms):
    got,parts=msum_swift(terms)
    ex=sum(F(t) for t in terms)
    cr=float(ex)  # correctly rounded
    if got==cr: return 0,got,cr,parts
    # error in ulps of the correctly rounded value
    u=math.ulp(cr) if cr!=0 else math.ulp(0.0)
    return float(abs(F(got)-ex)/F(u)),got,cr,parts
random.seed(1)
worst=(0,)
def rnd():
    bits=random.choice([1,2,3,53,53])
    m=random.getrandbits(bits)|1
    e=random.randint(-60,5)
    return random.choice([-1,1])*math.ldexp(m,e)
for trial in range(300000):
    k=random.randint(2,7)
    terms=[rnd() for _ in range(k)]
    # add cancelling term
    if random.random()<0.7:
        terms.append(-math.fsum(terms)+random.choice([0,rnd()*2**-50]))
    random.shuffle(terms)
    e=err_ulps(terms)
    if e[0]>worst[0]:
        worst=(e[0],terms,e[1],e[2],e[3])
print(worst)
