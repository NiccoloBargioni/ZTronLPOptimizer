"""exactray.py <lines> <models.jsonl>: for each "unbounded" with no whole ray near: the direction that its basis stands for, solved in fractions
from what is outside the basis (as the check takes it, at each of its two shares), is it a ray? Against the check's own word."""
import sys,json
from fractions import Fraction as F
from collections import Counter,defaultdict
INF=float('inf')
def num(t):
    v=float.fromhex(t); return None if v in (INF,-INF) else F(v)
M={}
for l in open(sys.argv[2]):
    if l.strip():
        d=json.loads(l)
        M[d['family'],d['k']]=dict(n=len(d['c']),m=len(d['rl']),c=[num(v) for v in d['c']],lo=[num(v) for v in d['xl']]+[num(v) for v in d['rl']],
            up=[num(v) for v in d['xu']]+[num(v) for v in d['ru']],col=[{int(i):num(v) for i,v in c if num(v)!=0} for c in d['a']])
def solve(A,b):
    """dense elimination in fractions; None where singular"""
    n=len(b); A=[r[:]+[b[i]] for i,r in enumerate(A)]
    for k in range(n):
        p=next((i for i in range(k,n) if A[i][k]!=0),None)
        if p is None: return None
        A[k],A[p]=A[p],A[k]; piv=A[k][k]
        for i in range(k+1,n):
            if A[i][k]!=0:
                f=A[i][k]/piv
                for j in range(k,n+1):
                    if A[k][j]!=0: A[i][j]-=f*A[k][j]
    x=[F(0)]*n
    for k in range(n-1,-1,-1): x[k]=(A[k][n]-sum(A[k][j]*x[j] for j in range(k+1,n)))/A[k][k]
    return x
def direction(m,ray,basic,status,share):
    n,r=m['n'],m['m']; big=max((abs(v) for v in ray),default=0.0)
    x=[F(v) if abs(v)>share*big else F(0) for v in ray]
    act=[F(0)]*r; size=[F(0)]*r
    for j in range(n):
        if x[j]!=0:
            for i,a in m['col'][j].items(): act[i]+=a*x[j]; size[i]+=abs(a*x[j])
    inb=set(basic); d=[F(0)]*(n+r)
    for j in range(n+r):
        if j in inb: continue
        v,s=(x[j],F(big)) if j<n else (F(float(act[j-n])),size[j-n])
        if abs(v)>F(share)*s: d[j]=v
    cols=[j for j in basic if j<n]; rows=[i for i in range(r) if n+i not in inb]
    if len(cols)!=len(rows): return None
    rhs=[]
    for i in rows: rhs.append(d[n+i]-sum(m['col'][j].get(i,F(0))*d[j] for j in range(n) if j not in inb and d[j]!=0))
    y=solve([[m['col'][j].get(i,F(0)) for j in cols] for i in rows],rhs)
    if y is None: return None
    for j,v in zip(cols,y): d[j]=v
    for i in range(r):
        if n+i in inb: d[n+i]=sum(m['col'][j].get(i,F(0))*d[j] for j in range(n) if d[j]!=0)
    return d
def isray(m,d):
    if d is None: return False
    for j,v in enumerate(d):
        if v>0 and m['up'][j] is not None: return False
        if v<0 and m['lo'][j] is not None: return False
    return sum(m['c'][j]*d[j] for j in range(m['n']))<0
t=defaultdict(Counter); bad=[]; missed=defaultdict(list); zeros=Counter()
for l in open(sys.argv[1]):
    if not l.strip(): continue
    fam,k,cfg,said,ray,basic,status=l.rstrip('\n').split('|')
    m=M[fam,int(k)]; ray=[float.fromhex(v) for v in ray.split()]; basic=[int(v) for v in basic.split()]
    ok=False
    for share in (1e-9,1e-12):
        d=direction(m,ray,basic,status,share)
        if isray(m,d):
            ok=True
            if any(d[j]==0 and m['lo'][j] is not None and m['up'][j] is not None or d[j]==0 and (m['lo'][j] is not None or m['up'][j] is not None) for j in basic): zeros[fam]+=1
            break
    t[fam][('proved' if said=='true' else 'not proved')+', exactly '+('a ray' if ok else 'no ray')]+=1
    if said=='true' and not ok: bad.append((fam,k,cfg))
    if said!='true' and ok: missed[fam].append((int(k),cfg))
for f in t: print(f,dict(t[f]),'with a basic place that rests at exactly 0 and has a bound:',zeros[f])
print('proved and exactly no ray:',len(bad),bad[:20])
for f in missed: print('not proved and exactly a ray',f,len(missed[f]),missed[f][:30])
