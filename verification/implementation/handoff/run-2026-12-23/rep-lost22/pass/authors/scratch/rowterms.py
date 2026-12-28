import sys
# the rows of a free MPS whose terms at a HiGHS solution are large: activity, sides, sum of |terms|, one last place of the largest term
import math
name=sys.argv[1]
sec=None; rows={}; order=[]; cols={}; rhs={}; rng={}
for l in open(name+'.mps'):
    if l.startswith('*') or not l.strip(): continue
    if not l[0].isspace(): sec=l.split()[0]; continue
    p=l.split()
    if sec=='ROWS': rows[p[1]]=p[0]; order.append(p[1])
    elif sec=='COLUMNS':
        if 'MARKER' in l: continue
        for r,v in zip(p[1::2],p[2::2]): cols.setdefault(p[0],{})[r]=float(v)
    elif sec=='RHS':
        q=p[1:] if len(p)%2==1 else p
        for r,v in zip(q[0::2],q[1::2]): rhs[r]=float(v)
    elif sec=='RANGES':
        q=p[1:] if len(p)%2==1 else p
        for r,v in zip(q[0::2],q[1::2]): rng[r]=float(v)
x={}; on=False
for l in open(name+'.sol'):
    p=l.split()
    if l.startswith('# Columns'): on=True; continue
    if l.startswith('# Rows'): break
    if on and len(p)==2: x[p[0]]=float(p[1])
act={r:[] for r in order}
for c,e in cols.items():
    for r,v in e.items(): act[r].append(v*x.get(c,0.0))
out=[]
for r in order:
    if rows[r]=='N': continue
    big=max([abs(t) for t in act[r]] or [0.0]); s=math.fsum(act[r])
    out.append((big,r,rows[r],rhs.get(r,0.0),rng.get(r),s,math.ulp(big)))
for o in sorted(out,reverse=True)[:6]: print('largest term %.3e row %s %s rhs %.6e range %s activity %.6e last place of the term %.3e'%o)
