import sys, random; sys.path.insert(0, '.')
from model import *
random.seed(1)
kinds={'compound':0,'last':0}
def best_mut(a,u,w,rhs,xi,ts,which):
    def rounding(d):
        r=mirRow(a,u,w,rhs,d)
        if r is None: return None
        e=efficacy(r,xi,ts)
        return None if e is None else (r,d,e)
    ds=divisors(a,u,xi); rows=[rounding(d) for d in ds]; rows=[r for r in rows if r]
    if not rows: return None
    b=None
    for t in rows:
        if b is None or t[2]>b[2] or (t[2]==b[2] and t[1]>b[1]): b=t
    base = {'last': rows[-1], 'largest': max(rows,key=lambda r:r[1])}[which]
    win=b
    for p in [2.,4.,8.]:
        t=rounding(base[1]/p)
        if t and t[2]>win[2]: win=t
    return win if win[2]>0 else None
shown={'compound':0,'last':0,'largest':0}
for it in range(200000):
    n=random.choice([1,2,2,3])
    a=[random.choice([-3,-2,-1.5,-1,-0.75,0.5,0.75,1,1.25,1.5,2,2.5,3,4]) for _ in range(n)]
    u=[random.choice([1,2,3,5]) for _ in range(n)]
    xi=[random.choice([k/8 for k in range(0,41)]) for _ in range(n)]
    xi=[min(x,uu) for x,uu in zip(xi,u)]
    w=random.choice([[],[1],[0.5]]); ts=[random.choice([0,0.25,0.5])] if w else []
    rhs=random.choice([k/8 for k in range(-8,41)])
    c=best(a,u,w,rhs,xi,ts)
    for k in shown:
        if shown[k]>=1: continue
        m = best(a,u,w,rhs,xi,ts,'compound') if k=='compound' else best_mut(a,u,w,rhs,xi,ts,k)
        cd = c and c[1]; md = m and m[1]
        if cd!=md:
            shown[k]+=1
            print(k,'a',a,'u',u,'w',w,'rhs',rhs,'x',xi,'t',ts,'correct',c and (c[1],c[0],c[2]),'mutant',m and (m[1],m[0],m[2]), 'list', divisors(a,u,xi))
