"""exact.py: the optimum of a small mixed model in exact fractions, no tolerance anywhere. A bounded primal simplex over
fractions with Bland's rule (sum of infeasibilities first), and a branch and bound over it. The models are lines
`@@M seed=.. n=.. m=.. c=.. xl=.. xu=.. rl=.. ru=.. int=.. a=r:c:v,..` as the family test prints them. `typed`: every number
as its shortest decimal; `stored`: the double it is. `slack` moves every side and every bound out by slack*max(1,|b|)."""
import sys, math
from fractions import Fraction as F
INF=float('inf')
def parse(line):
    d=dict(f.split('=',1) for f in line.split() if '=' in f)
    lst=lambda t:[x for x in t.split(',') if x]
    m=dict(seed=int(d.get('seed','-1')),n=int(d['n']),m=int(d['m']),c=lst(d['c']),xl=lst(d['xl']),xu=lst(d['xu']),rl=lst(d['rl']),
           ru=lst(d['ru']),int=[int(x) for x in lst(d.get('int',''))],a=[(int(r),int(c),v) for r,c,v in (x.split(':') for x in lst(d['a']))])
    return m
def num(t,stored):
    if t in('inf','+inf'): return INF
    if t=='-inf': return -INF
    return F(float(t)) if stored else F(t)
class LP:
    def __init__(s,m,stored=False,slack=F(0)):
        N=lambda t:num(t,stored)
        s.n,s.m=m['n'],m['m']; s.c=[N(v) for v in m['c']]
        def out(v,sign):
            if v in(INF,-INF) or slack==0: return v
            return v+sign*slack*max(F(1),abs(v))
        ints=set(m['int'])
        s.lo=[(N(v) if j in ints else out(N(v),-1)) for j,v in enumerate(m['xl'])]+[out(N(v),-1) for v in m['rl']]
        s.up=[(N(v) if j in ints else out(N(v),1)) for j,v in enumerate(m['xu'])]+[out(N(v),1) for v in m['ru']]
        s.A=[[F(0)]*s.n for _ in range(s.m)]
        for r,c,v in m['a']: s.A[r][c]+=N(v)
        s.ints=sorted(ints)
def simplex(lp,lo,up):
    """min c x, A x - s = 0, lo<=(x,s)<=up. Returns ('optimal',value,x) / ('infeasible',..) / ('unbounded',..)."""
    n,m=lp.n,lp.m
    for k in range(n+m):
        if lo[k]>up[k]: return ('infeasible',None,None)
    T=[[-a for a in lp.A[i]]+[F(1) if q==i else F(0) for q in range(m)] for i in range(m)]     # s_i - A_i x = 0
    head=[n+i for i in range(m)]; pos={n+i:i for i in range(m)}
    val=[F(0)]*(n+m)
    for j in range(n):
        val[j]=lo[j] if lo[j]!=-INF else (up[j] if up[j]!=INF else F(0))
    def basics():
        for i in range(m):
            row=T[i]; b=head[i]; t=F(0)
            for k in range(n+m):
                if k!=b and row[k]!=0 and val[k]!=0: t-=row[k]*val[k]
            val[b]=t
    basics()
    cost=lp.c+[F(0)]*m
    it=0
    while True:
        it+=1
        if it>20000: return ('late',None,None)
        low=[i for i in range(m) if val[head[i]]<lo[head[i]]]; high=[i for i in range(m) if val[head[i]]>up[head[i]]]
        phase1=bool(low or high)
        g=[F(0)]*(n+m)
        if phase1:
            for i in low:
                for k in range(n+m): g[k]+=T[i][k]          # d(-x_B)/dx_k = +T
            for i in high:
                for k in range(n+m): g[k]-=T[i][k]
        else:
            g=cost[:]
            for i in range(m):
                cb=cost[head[i]]
                if cb!=0:
                    for k in range(n+m): g[k]-=cb*T[i][k]
        enter=None
        for k in range(n+m):
            if k in pos: continue
            if g[k]<0 and val[k]<up[k]: enter=(k,1); break
            if g[k]>0 and val[k]>lo[k]: enter=(k,-1); break
        if enter is None:
            if phase1: return ('infeasible',None,None)
            return ('optimal',sum(c*v for c,v in zip(lp.c,val)),val[:n])
        q,dr=enter
        step=(up[q]-lo[q]) if up[q]!=INF and lo[q]!=-INF else INF; leave=None
        if dr>0 and up[q]!=INF: step=up[q]-val[q]
        elif dr<0 and lo[q]!=-INF: step=val[q]-lo[q]
        else: step=INF
        for i in range(m):
            t=T[i][q]
            if t==0: continue
            b=head[i]; rate=-t*dr                          # d val[b] / d step
            v=val[b]
            if v<lo[b]:
                if rate>0: lim=(lo[b]-v)/rate; 
                else: continue
            elif v>up[b]:
                if rate<0: lim=(up[b]-v)/rate
                else: continue
            else:
                if rate>0:
                    if up[b]==INF: continue
                    lim=(up[b]-v)/rate
                else:
                    if lo[b]==-INF: continue
                    lim=(lo[b]-v)/rate
            if lim<step or (lim==step and leave is not None and b<head[leave]): step=lim; leave=i
        if step==INF: return ('unbounded',None,None) if not phase1 else ('odd',None,None)
        val[q]+=dr*step
        for i in range(m):
            t=T[i][q]
            if t!=0: val[head[i]]-=t*dr*step
        if leave is not None:
            p=T[leave][q]; row=[v/p if v else v for v in T[leave]]; T[leave]=row
            nz=[k for k in range(n+m) if row[k]!=0]
            for i in range(m):
                if i!=leave and T[i][q]!=0:
                    f=T[i][q]; r=T[i]
                    for k in nz: r[k]-=f*row[k]
            del pos[head[leave]]; head[leave]=q; pos[q]=leave
def solve(m,stored=False,slack=F(0),limit=4000):
    lp=LP(m,stored,slack); best=None; bx=None
    lo,up=lp.lo[:],lp.up[:]
    for j in lp.ints:
        if lo[j]!=-INF: lo[j]=F(math.ceil(lo[j]))
        if up[j]!=INF: up[j]=F(math.floor(up[j]))
    stack=[(lo,up)]; nodes=0
    while stack:
        lo,up=stack.pop(); nodes+=1
        if nodes>limit: return ('late',best,bx)
        st,v,x=simplex(lp,lo,up)
        if st=='infeasible': continue
        if st!='optimal': return (st,None,None)
        if best is not None and v>=best: continue
        fr=[j for j in lp.ints if x[j].denominator!=1]
        if not fr: best,bx=v,x; continue
        j=fr[0]; f=math.floor(x[j])
        u2=up[:]; u2[j]=F(f); l2=lo[:]; l2[j]=F(f+1)
        a,b=(lo,u2),(l2,up)
        if x[j]-f>F(1,2): stack+=[a,b]
        else: stack+=[b,a]
    return ('optimal',best,bx) if best is not None else ('infeasible',None,None)
if __name__=='__main__':
    want=set(int(x) for x in sys.argv[2].split(',')) if len(sys.argv)>2 else None
    for l in open(sys.argv[1],errors='replace'):
        if not l.startswith('@@M '): continue
        s=int(l.split('seed=',1)[1].split()[0])
        if want is not None and s not in want: continue
        m=parse(l); out=[]
        for name,st,sl in(('typed',False,F(0)),('stored',True,F(0)),('stored, a millionth out',True,F(1,10**6))):
            r=solve(m,st,sl); out.append('%s: %s %s'%(name,r[0],'-' if r[1] is None else repr(float(r[1]))))
        print(s,'|',' | '.join(out))
