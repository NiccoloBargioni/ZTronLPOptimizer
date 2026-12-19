import random, math
from fractions import Fraction as F
inf=math.inf
def mb(lj,uj,lk,uk,r):
    if not math.isfinite(r) or r==0: return None
    if not (lj<inf and uj>-inf and lk<inf and uk>-inf): return None
    a = lk if r>0 else uk; b = uk if r>0 else lk
    lo=-inf; hi=inf
    if math.isfinite(lj) and math.isfinite(a):
        lo=lj+r*a
        if not math.isfinite(lo): return None
    if math.isfinite(uj) and math.isfinite(b):
        hi=uj+r*b
        if not math.isfinite(hi): return None
    return lo,hi
random.seed(7)
def rnd():
    e=random.choice([0,0,0,2,5,-3,10,50,-50,150,300,307])
    return random.choice([-1,1])*random.random()*10.0**e
def rr():
    e=random.choice([0,0,1,-1,3,-3,8,-8,20,-20,100,-100,300,-300,-310])
    return random.choice([-1,1])*random.uniform(0.1,10)*10.0**e
N=300000; flout=0; exout=0; worst_rel=0; worst_abs=0; ex=None; nilc=0; nanend=0
for _ in range(N):
    r=rr()
    lj,uj=sorted([rnd(),rnd()]); lk,uk=sorted([rnd(),rnd()])
    if random.random()<0.15: lj=-inf
    if random.random()<0.15: uj=inf
    if random.random()<0.15: lk=-inf
    if random.random()<0.15: uk=inf
    if random.random()<0.1: uj=lj
    if random.random()<0.1: uk=lk
    m=mb(lj,uj,lk,uk,r)
    if m is None: nilc+=1; continue
    lo,hi=m
    if math.isnan(lo) or math.isnan(hi): nanend+=1
    if lo>hi: print("CROSSED",lj,uj,lk,uk,r,m)
    # points: corners and random interior
    def pick(l,u):
        cands=[l,u] if math.isfinite(l) and math.isfinite(u) else [x for x in (l,u) if math.isfinite(x)] or [0.0]
        if math.isfinite(l) and math.isfinite(u): cands.append(l+(u-l)*random.random())
        elif math.isfinite(l): cands.append(l+abs(rnd()))
        elif math.isfinite(u): cands.append(u-abs(rnd()))
        else: cands.append(rnd())
        return [c for c in cands if l<=c<=u and math.isfinite(c)]
    for xj in pick(lj,uj):
        for xk in pick(lk,uk):
            z=xj+r*xk
            if not math.isfinite(z): continue
            if z<lo or z>hi: flout+=1; print("FLOUT",lj,uj,lk,uk,r,xj,xk,z,m)
            ez=F(xj)+F(r)*F(xk)
            for end,side in ((lo,-1),(hi,1)):
                if math.isfinite(end):
                    d=(ez-F(end))*side
                    if d>0:
                        exout+=1
                        da=float(d); rel=da/max(abs(end),1e-300)
                        if da>worst_abs: worst_abs=da; ex=(lj,uj,lk,uk,r,xj,xk,end)
                        worst_rel=max(worst_rel,rel)
print("cases",N,"nil",nilc,"nan ends",nanend,"fl(z) outside",flout,"exact z outside",exout,"worst abs",worst_abs,"worst rel",worst_rel, "ex",ex)
