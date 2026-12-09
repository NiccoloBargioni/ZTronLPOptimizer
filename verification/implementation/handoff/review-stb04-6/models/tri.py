import math, random
from fractions import Fraction as F
def run(m, s, x0):
    U=[[1.0 if i==j else (-1.0 if j>i else 0.0) for j in range(m)] for i in range(m)]
    def resid(x):  # r_i = sum_j u_ij x_j - s_i  (structural basic, logical nonbasic at s_i)
        return [F(sum(F(U[i][j])*F(x[j]) for j in range(m)))-F(s[i]) for i in range(m)]
    def floors(x): 
        out=[]
        for i in range(m):
            t=0.0
            for j in range(m): t+=abs(U[i][j]*x[j])
            out.append(4*math.ulp(t))
        return out
    r=resid(x0); rd=[float(v) for v in r]
    b=[-v for v in rd]
    # column-oriented back substitution (dtrsv upper, no transpose)
    z=b[:]
    for j in range(m-1,-1,-1):
        z[j]=z[j]/U[j][j]
        for i in range(j):
            z[i]=z[i]-z[j]*U[i][j]
    x1=[x0[k]+z[k] for k in range(m)]
    r1=resid(x1)
    n0=max(abs(v) for v in r); n1=max(abs(v) for v in r1)
    fl=floors(x0)
    under=all(abs(r[i])<=fl[i] for i in range(m))
    return float(n0),float(n1),float(n1/n0),under,max(fl)
random.seed(3)
for m in (20,30,40,50,60):
    s=[random.uniform(-1,1) for _ in range(m)]
    print(m, run(m,s,[0.0]*m))
# smallest m where ratio > 1/4, over a few seeds
for m in range(2,40):
    worst=0
    for seed in range(30):
        random.seed(seed); s=[random.uniform(-1,1) for _ in range(m)]
        n0,n1,q,u,f=run(m,s,[0.0]*m)
        worst=max(worst,q)
    if worst>0.25: print('first m with ratio>1/4:',m,worst); break
