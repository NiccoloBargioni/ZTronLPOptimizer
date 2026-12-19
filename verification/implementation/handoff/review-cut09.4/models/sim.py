import math, itertools
from fractions import Fraction as F
def sumUp(x,y):
    s=x+y; yp=s-x; xp=s-yp; r=(x-xp)+(y-yp)
    return math.nextafter(s, math.inf) if r>0 else s
def sumDown(x,y): return -sumUp(-x,-y)
def seq(ws):
    t=0.0
    for w in ws: t=sumDown(t,w)
    return t
def minimal(w, cap, cover, slack):
    visit=sorted(range(len(cover)), key=lambda s:(-slack[s], cover[s], s))
    after=[0.0]*(len(cover)+1)
    for v in reversed(range(len(cover))): after[v]=sumDown(after[v+1], w[cover[visit[v]]])
    kept=0.0; keep=[True]*len(cover)
    for v in range(len(cover)):
        if sumDown(kept, after[v+1])>cap: keep[visit[v]]=False
        else: kept=sumDown(kept, w[cover[visit[v]]])
    return [cover[i] for i in range(len(cover)) if keep[i]]
# whole weights below 2^53
a=2.0**53-1
w=[a,1.0,1.0,1.0,1.0]; cap=2.0**53
best=None
for perm in itertools.permutations(range(5)):
    for sl in itertools.product([0.0,0.5,1.0], repeat=5):
        if seq([w[p] for p in perm])<=cap: continue  # greedy would not certify
        m=minimal(w,cap,list(perm),[sl[p] for p in perm])
        exact=sum(F(w[p]) for p in m)
        if exact>cap and seq([w[p] for p in m])<=cap:
            print("whole-weight refusal: cover order",perm,"slack",sl,"minimal",m,"exact",exact,"cap",F(cap)); best=1; break
    if best: break
print("seq all", seq(w), "exact", sum(F(x) for x in w))
