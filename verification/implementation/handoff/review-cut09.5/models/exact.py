import json, sys, itertools, math
from fractions import Fraction as Fr
INF=float('inf')
def F(s):
    v=float(s)
    return v if math.isinf(v) else Fr(v)
inst=0;cutsN=0;checks=0;viol=0;pts_total=0;skipped=0;examples=[]
for line in open(sys.argv[1]):
    d=json.loads(line)
    rows=[[F(v) for v in r] for r in d["rows"]]; rl=[F(v) for v in d["rl"]]; ru=[F(v) for v in d["ru"]]
    xl=[F(v) for v in d["xl"]]; xu=[F(v) for v in d["xu"]]; ints=set(d["int"])
    n=len(xl); inst+=1
    cuts=[(c["cols"],[F(v) for v in c["coef"]],F(c["lower"])) for c in d["cuts"]]
    if not cuts: continue
    cutsN+=len(cuts)
    for cols,_,_ in cuts:
        assert all(j in ints for j in cols), "cut on a continuous column"
    icols=sorted(ints)
    ranges=[]
    for j in icols:
        lo=math.ceil(xl[j]); hi=math.floor(xu[j]); ranges.append(range(lo,hi+1))
    size=1
    for r in ranges: size*=len(r)
    if size>300000: skipped+=1; continue
    # continuous min/max per row
    cmin=[];cmax=[]
    for r in rows:
        lo=Fr(0);hi=Fr(0)
        for j in range(n):
            if j in ints or r[j]==0: continue
            a=r[j]
            lo_t = a*xl[j] if a>0 else a*xu[j]
            hi_t = a*xu[j] if a>0 else a*xl[j]
            lo = lo+lo_t if not (isinstance(lo,float) or isinstance(lo_t,float)) else lo+lo_t
            hi = hi+hi_t
        cmin.append(lo);cmax.append(hi)
    for vals in itertools.product(*ranges):
        pt=dict(zip(icols,vals))
        ok=True
        for i,r in enumerate(rows):
            act=sum((r[j]*pt[j] for j in icols if r[j]!=0),Fr(0))
            if ru[i]!=INF and act+cmin[i]>ru[i]: ok=False;break
            if rl[i]!=-INF and act+cmax[i]<rl[i]: ok=False;break
        if not ok: continue
        pts_total+=1
        for cols,coef,lower in cuts:
            checks+=1
            v=lower-sum((a*pt[j] for j,a in zip(cols,coef)),Fr(0))
            if v>0:
                viol+=1
                if len(examples)<5: examples.append((d["inst"],d["tag"],cols,[str(c) for c in coef],str(lower),vals))
print(f"instance-runs {inst}, cuts {cutsN}, feasible (row-relaxed, exact) points {pts_total}, point checks {checks}, violations {viol}, skipped {skipped}")
for e in examples: print("VIOL",e)
