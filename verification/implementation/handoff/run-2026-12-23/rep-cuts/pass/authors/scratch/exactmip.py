"""Exact branch and bound over the rationals (Bland's rule), for the small models of port.py: the truth for the sides as written."""
from fractions import Fraction as F
import math, sys
INF=math.inf
def lp(c,A,rl,ru,xl,xu):
    """min c·x: ('infeasible',), ('unbounded',) or ('optimal', value, x)."""
    n=len(c); cols=[]  # x_j = off_j + sum sign*y
    off=[F(0)]*n; ub=[]
    for j in range(n):
        if xl[j]>xu[j]: return ('infeasible',)
        if xl[j]!=-INF: off[j]=F(xl[j]); cols.append((j,1)); ub.append(None if xu[j]==INF else F(xu[j])-F(xl[j]))
        elif xu[j]!=INF: off[j]=F(xu[j]); cols.append((j,-1)); ub.append(None)
        else: cols.append((j,1)); ub.append(None); cols.append((j,-1)); ub.append(None)
    R=[];b=[];kind=[]
    def row(coef,t,rhs): R.append(coef); kind.append(t); b.append(rhs)
    for i in range(len(A)):
        a=[F(A[i][j])*s for j,s in cols]; base=sum(F(A[i][j])*off[j] for j in range(n))
        if rl[i]==ru[i]: row(a,0,F(rl[i])-base)
        else:
            if ru[i]!=INF: row(a,1,F(ru[i])-base)
            if rl[i]!=-INF: row([-v for v in a],1,base-F(rl[i]))
    for k,u in enumerate(ub):
        if u is not None: row([F(1) if q==k else F(0) for q in range(len(cols))],1,u)
    N=len(cols); M=len(R); slack=[i for i in range(M) if kind[i]==1]; total=N+len(slack)+M
    T=[]; basis=[]
    for i in range(M):
        r=R[i]+[F(1) if s==i else F(0) for s in slack]; rhs=b[i]
        if rhs<0: r=[-v for v in r]; rhs=-rhs
        r=r+[F(1) if q==i else F(0) for q in range(M)]+[rhs]; T.append(r); basis.append(N+len(slack)+i)
    art=N+len(slack)
    def solve(cost,allowed):
        z=cost[:]+[F(0)]
        for i in range(M):
            if z[basis[i]]!=0:
                f=z[basis[i]]; z=[p-f*q for p,q in zip(z,T[i])]
        while True:
            e=next((j for j in range(allowed) if z[j]<0),None)
            if e is None: return 'optimal',-z[-1]
            best=None
            for i in range(M):
                if T[i][e]>0:
                    t=T[i][-1]/T[i][e]
                    if best is None or t<best[0] or (t==best[0] and basis[i]<basis[best[1]]): best=(t,i)
            if best is None: return 'unbounded',None
            i=best[1]; pv=T[i][e]; T[i]=[v/pv for v in T[i]]
            for k in range(M):
                if k!=i and T[k][e]!=0: f=T[k][e]; T[k]=[p-f*q for p,q in zip(T[k],T[i])]
            f=z[e]; z=[p-f*q for p,q in zip(z,T[i])]; basis[i]=e
    s,v=solve([F(0)]*art+[F(1)]*M,total)
    if v!=0: return ('infeasible',)
    for i in range(M):
        if basis[i]>=art:
            e=next((j for j in range(art) if T[i][j]!=0),None)
            if e is not None:
                pv=T[i][e]; T[i]=[v/pv for v in T[i]]
                for k in range(M):
                    if k!=i and T[k][e]!=0: f=T[k][e]; T[k]=[p-f*q for p,q in zip(T[k],T[i])]
                basis[i]=e
    s,v=solve([F(c[j])*sg for j,sg in cols]+[F(0)]*(len(slack)+M),art)
    if s=='unbounded': return ('unbounded',)
    x=off[:]
    for i in range(M):
        if basis[i]<N: j,sg=cols[basis[i]]; x[j]+=sg*T[i][-1]
    return ('optimal',sum(F(c[j])*x[j] for j in range(n)),x)
def mip(p,limit=4000,slackness=None):
    """The exact answer; with `slackness` the sides are moved out by that share of the row's size first."""
    A,rl,ru=p['A'],[F(v) if abs(v)!=INF else v for v in p['rl']],[F(v) if abs(v)!=INF else v for v in p['ru']]
    if slackness: 
        rl=[v if v==-INF else v-F(slackness)*max(1,abs(v)) for v in rl]; ru=[v if v==INF else v+F(slackness)*max(1,abs(v)) for v in ru]
    best=None; stack=[([F(v) if abs(v)!=INF else v for v in p['xl']],[F(v) if abs(v)!=INF else v for v in p['xu']])]; nodes=0
    while stack:
        lo,up=stack.pop(); nodes+=1
        if nodes>limit: return ('limit',best)
        r=lp(p['c'],A,rl,ru,lo,up)
        if r[0]=='infeasible': continue
        if r[0]=='unbounded': return ('unbounded relaxation',None)
        if best and r[1]>=best[0]: continue
        j=next((j for j in range(p['n']) if p['int'][j] and r[2][j].denominator!=1),None)
        if j is None: best=(r[1],r[2]); continue
        f=math.floor(r[2][j]); a,b=up[:],lo[:]; a[j]=F(f); b[j]=F(f+1); near=r[2][j]-f<F(1,2)
        stack+= [(b,up),(lo,a)] if near else [(lo,a),(b,up)]
    return ('optimal',best) if best else ('infeasible',None)
