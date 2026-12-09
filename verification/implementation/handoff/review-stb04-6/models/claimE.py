import random, math, sys
from fractions import Fraction as F
random.seed(int(sys.argv[1]))
def lu_solve(B, b):
    a00,a01,a10,a11=B[0][0],B[0][1],B[1][0],B[1][1]
    if abs(a10)>abs(a00):
        a00,a01,a10,a11=a10,a11,a00,a01; b=[b[1],b[0]]
    l=a10/a00
    u11=a11-l*a01
    y0=b[0]; y1=b[1]-l*y0
    if u11==0: return [math.nan,math.nan]
    z1=y1/u11
    z0=(y0-a01*z1)/a00
    return [z0,z1]
def resid(B,x,s):
    return [float(F(B[i][0])*F(x[0])+F(B[i][1])*F(x[1])-F(s[i])) for i in range(2)]
def floors(B,x):
    return [4*math.ulp(abs(B[i][0]*x[0])+abs(B[i][1]*x[1])) for i in range(2)]
found={'perrow':None,'attaining':None,'largest':None}
for t in range(200000):
    e=math.ldexp(random.random(),-random.randint(30,52))
    a=random.uniform(0.5,2); b=random.uniform(0.5,2); c=random.uniform(0.5,2)
    B=[[a,b],[c,(b*c)/a*(1+e)]]
    x=[random.uniform(-2,2),random.uniform(-2,2)]
    s=[random.uniform(-2,2),random.uniform(-2,2)]
    r=resid(B,x,s)
    if not all(math.isfinite(v) for v in r): continue
    d=lu_solve(B,[-v for v in r])
    if not all(math.isfinite(v) for v in d): continue
    x2=[x[0]+d[0],x[1]+d[1]]
    r2=resid(B,x2,s)
    fl=floors(B,x)
    n0=max(map(abs,r)); n1=max(map(abs,r2))
    if n1<=n0/4: continue
    perrow=all(abs(r[i])<=fl[i] for i in range(2))
    k=max(range(2),key=lambda i:abs(r[i]))
    att=abs(r[k])<=fl[k]
    lg=n0<=max(fl)
    for name,ok in (('perrow',perrow),('attaining',att),('largest',lg)):
        if not ok and (found[name] is None or n1/n0>found[name][0]):
            found[name]=(n1/n0,B,x,s,r,r2,fl)
for k,v in found.items(): print(k,v)
