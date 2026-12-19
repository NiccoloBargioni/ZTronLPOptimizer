import random, subprocess, math, sys, struct
from fractions import Fraction as F
random.seed(int(sys.argv[1]))
INF=float('inf')
def b2d(h): return struct.unpack('<d', struct.pack('<Q', int(h,16)))[0]
def fmt(x):
    if math.isnan(x): return "nan"
    if math.isinf(x): return "inf" if x>0 else "-inf"
    return x.hex()
cases=[]
for _ in range(3000):
    n=random.choice([2,3,50,400])
    terms=[]
    for j in range(n):
        # cancellation: alternate huge and tiny
        if j%2==0:
            a=random.choice([1,-1])*random.uniform(0.5,1)*10**random.randint(10,15); l=random.uniform(0.5,1); u=l+random.random()
            if abs(a*u)>1e15: a/=4
        else:
            a=random.choice([1,-1])*random.uniform(0,1)*10**random.randint(-20,0); l=-random.random()*10**random.randint(-10,3); u=random.random()*10**random.randint(-10,3)
        terms.append((a,l,u))
    cases.append(terms)
inp="\n".join("-inf inf "+" ".join(f"{fmt(a)} {fmt(l)} {fmt(u)}" for a,l,u in t) for t in cases)
out=subprocess.run(["./harness"],input=inp,capture_output=True,text=True).stdout.split("\n")
bad=0; worst=0
for t,o in zip(cases,out):
    lo,up=map(b2d,o.split())
    mn=F(0); mx=F(0)
    for a,l,u in t:
        bm = l if a>0 else u; bx = u if a>0 else l
        mn+=F(a)*F(bm); mx+=F(a)*F(bx)
    if not(F(lo)<=mn): bad+=1; print("BAD LOW", lo, float(mn))
    if not(F(up)>=mx): bad+=1; print("BAD UP")
    worst=max(worst, float(mn-F(lo)), float(F(up)-mx))
print("bad",bad,"worst slack",worst)
