# the certificate of a wrong "infeasible" in exact fractions, on the program as stored, against points of the diagnostic's dump
import json, struct, sys
from fractions import Fraction as Q
def f(h): return struct.unpack('>d', bytes.fromhex(h.rjust(16,'0')))[0]
def load(p):
    d=json.load(open(p))
    for k,v in d.items():
        if isinstance(v,list) and v and isinstance(v[0],str): d[k]=[f(x) for x in v]
    return d
inf=float('inf')
def report(path):
    d=load(path); m,n=d['m'],d['n']; y0=d['ray']
    print('=====',path.split('/')[-1],m,'x',n)
    if not y0: print('no ray'); return
    cols=[[(d['index'][p],Q(d['values'][p])) for p in range(d['start'][j],d['start'][j+1])] for j in range(n)]
    for sign in (1,-1):
        y=[sign*Q(v) for v in y0]
        ok=True; droppedrows=[]
        for i in range(m):
            b=d['rl'][i] if y[i]>0 else d['ru'][i]
            if y[i]!=0 and abs(b)==inf: droppedrows.append((i,float(y[i]))); y[i]=Q(0)
        big=max(abs(v) for v in y)
        V=sum(y[i]*Q(d['rl'][i] if y[i]>0 else d['ru'][i]) for i in range(m) if y[i]!=0)
        left=[]
        for j in range(n):
            z=sum(a*y[i] for i,a in cols[j]); size=sum(abs(a*y[i]) for i,a in cols[j]); mx=max([abs(a) for i,a in cols[j]] or [Q(0)])
            if z==0: continue
            b=d['xu'][j] if z>0 else d['xl'][j]
            if abs(b)==inf: left.append((j,z,size,mx))
            else: V-=z*Q(b)
        negl=all(abs(z)<=Q(1e-9)*big*mx for j,z,s,mx in left)
        if V<=0 or any(abs(v)>1e-9*float(big) for i,v in droppedrows) : 
            print(' sign',sign,'value',float(V),'rows leaning on nothing',droppedrows[:3],'-> not the proof'); continue
        print(' sign',sign,'the value with the columns left out, exact:',float(V),'; largest multiplier',float(big),'; rows leaning on nothing',droppedrows)
        for j,z,s,mx in left: print('   column',j,'leans on a bound it does not have: z',float(z),'share of its terms %.3g'%float(abs(z)/s),'relative to largest multiplier x largest entry %.3g'%float(abs(z)/(big*mx)))
        for name in ('planted','first','second','answer'):
            x=d.get(name) or []
            if len(x)!=n: continue
            xq=[Q(v) for v in x]
            act=[Q(0)]*m; siz=[Q(0)]*m
            for j in range(n):
                for i,a in cols[j]: act[i]+=a*xq[j]; siz[i]+=abs(a*xq[j])
            carried=sum(z*xq[j] for j,z,s,mx in left)
            missrow=[]; weighed=Q(0)
            for i in range(m):
                lo,hi=d['rl'][i],d['ru'][i]; e=Q(0)
                if lo>-inf and act[i]<Q(lo): e=Q(lo)-act[i]
                if hi<inf and act[i]>Q(hi): e=act[i]-Q(hi)
                if e>0: missrow.append((i,float(e),float(e/siz[i]) if siz[i] else None))
                if y[i]!=0:
                    b=Q(lo) if y[i]>0 else Q(hi); s=(act[i]-b)*(1 if y[i]>0 else -1)
                    if s<0: weighed+=abs(y[i])*(-s)
            misscol=[]
            for j in range(n):
                e=max(Q(d['xl'][j])-xq[j] if d['xl'][j]>-inf else Q(0), xq[j]-Q(d['xu'][j]) if d['xu'][j]<inf else Q(0))
                if e>0: misscol.append((j,float(e)))
            rounding=sum(abs(y[i])*siz[i] for i in range(m))*Q(2)**-53
            print('   at',name,': the columns left out carry',float(carried),'of the value; short by',float(V-carried),'; what the point misses, weighed with the multipliers',float(weighed),'; one unit roundoff of the terms of the rows, weighed',float(rounding),'; rows missed exactly (row, by, share of its terms)',[(i,'%.3g'%e,'-' if r is None else '%.2g'%r) for i,e,r in missrow][:8],'columns missed',misscol[:5])
for p in sys.argv[1:]: report(p)
