import math, itertools, random
from fractions import Fraction as F
exec(open('sim.py').read().split('# whole weights')[0])
def greedy(w, comp, cap, xh):
    order=sorted(range(len(w)), key=lambda p:((1-xh[p])/w[p], p))
    t=0.0; c=[]
    for p in order:
        c.append(p); t=sumDown(t,w[p])
        if t>cap: return c
    return None
def run(w, cap, xh):
    g=greedy(w,None,cap,xh)
    if g is None: return None
    m=minimal(w,cap,g,[1-xh[p] for p in g])
    ex=sum(F(w[p]) for p in m)
    return g,m, ex>F(cap), seq([w[p] for p in m])>cap
random.seed(94)
for kind in ["tenths","hundredths","random"]:
    found=None; tried=0; refused=0; true=0
    for n in range(2,7):
        for trial in range(40000):
            if kind=="tenths": w=[random.randint(1,30)/10 for _ in range(n)]
            elif kind=="hundredths": w=[random.randint(1,300)/100 for _ in range(n)]
            else: w=[0.01+random.random()*3 for _ in range(n)]
            # capacity: a nearest sum of a subset, as a modeller would write it (e.g. decimal) or nudged
            sub=[x for x in w if random.random()<0.5]
            mode=random.randint(0,2)
            if kind!="random" and mode==0: cap=round(sum(F(int(round(x*(10 if kind=="tenths" else 100)))) for x in sub)/(10 if kind=="tenths" else 100),10); cap=float(cap)
            elif mode==1: cap=math.fsum(sub)
            else: cap=sum(sub)
            xh=[random.choice([0.0,1.0,random.random()]) for _ in range(n)]
            r=run(w,cap,xh)
            if r is None: continue
            tried+=1
            g,m,tc,cert=r
            if tc: true+=1
            if tc and not cert:
                refused+=1
                if found is None or (len(w),len(m))<(len(found[0]),len(found[3])): found=(w,cap,xh,m,g)
    print(kind,"minimal covers",tried,"true",true,"refused",refused,"smallest",found)
