import random, subprocess, math, sys, struct
from fractions import Fraction as F
random.seed(int(sys.argv[1]) if len(sys.argv)>1 else 1)
INF=float('inf')
def b2d(h): return struct.unpack('<d', struct.pack('<Q', int(h,16)))[0]
def rnd():
    k=random.random()
    if k<0.15: return random.choice([1e15,-1e15,5e14,-5e14,(1e15).__sub__(0.125),1e15+0.125, 2**-1074, -2**-1074, 2**-1022, 2**-968, 2**-969, 0.1,0.2,0.3,0.7, -0.0, 0.0])
    if k<0.5: return random.choice([-1,1])*random.random()*10**random.randint(-5,15)
    if k<0.6: return random.choice([-1,1])*random.random()*2.0**random.randint(-1074,-900)
    if k<0.7: return random.choice([-1,1])*(2**random.randint(0,60))*(1+random.random())
    return random.choice([-1,1])*random.randint(0,1000)/random.choice([1,3,7,10,1024])
cases=[]
for _ in range(20000):
    n=random.randint(1,12)
    terms=[]
    for j in range(n):
        a=rnd(); 
        if a==0: a=1.0
        l=rnd(); u=rnd()
        if l>u: l,u=u,l
        if random.random()<0.05: l=-INF
        if random.random()<0.05: u=INF
        terms.append((a,l,u))
    cases.append(terms)
inp="\n".join("-inf inf "+" ".join(f"{a.hex()} {l.hex() if math.isfinite(l) else ('-inf' if l<0 else 'inf')} {u.hex() if math.isfinite(u) else ('-inf' if u<0 else 'inf')}" for a,l,u in t) for t in cases)
inp=inp.replace("-inf","-inf").replace(" inf"," inf")
out=subprocess.run(["./harness"],input=inp,capture_output=True,text=True).stdout.split("\n")
bad=0; loose=0; finmiss=0
for t,o in zip(cases,out):
    lo,up=map(b2d,o.split())
    mn=F(0); mx=F(0); mninf=False; mxinf=False
    for a,l,u in t:
        bm = l if a>0 else u; bx = u if a>0 else l
        pm=a*bm; px=a*bx
        if not (abs(pm)<=1e15): mninf=True
        else: mn+=F(a)*F(bm)
        if not (abs(px)<=1e15): mxinf=True
        else: mx+=F(a)*F(bx)
    if math.isnan(lo) or math.isnan(up): print("NAN",t); bad+=1; continue
    if math.isfinite(lo) and (mninf or F(lo)>mn): print("BAD LOW",t,lo,mn); bad+=1
    if math.isfinite(up) and (mxinf or F(up)<mx): print("BAD UP",t,up,mx); bad+=1
    if not mninf and not math.isfinite(lo): finmiss+=1
    if not mxinf and not math.isfinite(up): finmiss+=1
print("cases",len(cases),"bad",bad,"finite-missed",finmiss)
