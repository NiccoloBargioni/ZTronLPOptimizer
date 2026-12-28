"""The generator of ZZCutsFamily.swift in Python: the models that `searches()` solves, in its order (no draws of the dump)."""
import math
M64=(1<<64)-1; INF=float('inf')
class RNG:
    def __init__(s, seed): s.a=(seed*0x2545F4914F6CDD1D+1)&M64; s.b=seed^0xDEADBEEFCAFEF00D
    def next(s):
        s0,s1x=s.a,s.b; r=(s0+s1x)&M64; s1=s1x^s0
        s.a=(((s0<<24)&M64)|(s0>>40))^s1^((s1<<16)&M64); s.b=((s1<<37)&M64)|(s1>>27); return r
    def int(s,lo,hi): return lo+(s.next()>>11)%(hi-lo+1)
    def unit(s): return (s.next()>>11)*2.0**-53
    def chance(s,p): return s.unit()<p
    def pick(s,v): return v[s.int(0,len(v)-1)]
    def shuffled(s,n):
        v=list(range(n))
        for i in range(n-1,0,-1):
            k=s.int(0,i); v[i],v[k]=v[k],v[i]
        return v
fl=lambda v: v if math.isinf(v) else float(math.floor(v))
ce=lambda v: v if math.isinf(v) else float(math.ceil(v))
def cancel(g):
    f=g.int(1,2); ec=g.int(0,2); er=g.int(0,2); n=2+f+ec; m=1+f+er
    p=g.shuffled(n); B,J=p[0],p[1]; K=[p[2+i] for i in range(f)]; O=[p[2+f+i] for i in range(ec)]
    I=[False]*n; xl=[0.0]*n; xu=[0.0]*n; z=[0.0]*n
    I[B]=True; z[B]=float(g.int(-3,6)); k=g.int(0,4)
    if k==0: xl[B],xu[B]=-INF,INF
    elif k==1: xl[B],xu[B]=z[B]-3,INF
    else:
        lo=z[B]-float(g.int(1,5)); xl[B],xu[B]=lo,z[B]+float(g.int(1,5))
    I[J]=g.chance(0.4); k=g.int(0,5)
    if k in(0,1): xl[J],xu[J]=0.0,INF
    elif k==2: xl[J],xu[J]=-INF,0.0
    elif k==3: xl[J],xu[J]=0.0,g.pick([1e9,1e12,1e15])
    elif k==4: xl[J],xu[J]=g.pick([-1e9,-1e12,-3.0,2.0]),INF
    else: xl[J],xu[J]=-INF,g.pick([5.0,1e10,-7.0])
    z[J]=xl[J] if math.isfinite(xl[J]) else xu[J]
    for k in K: I[k]=g.chance(0.2); xl[k],xu[k]=-INF,INF
    for o in O:
        I[o]=g.chance(0.5); z[o]=float(g.int(-2,5)) if I[o] else float(g.int(-8,16))/4; k=g.int(0,4)
        if k==0: xl[o],xu[o]=z[o],INF
        elif k==1: xl[o],xu[o]=-INF,z[o]
        elif k==2: xl[o],xu[o]=z[o]-1e9,z[o]+2
        else:
            lo=z[o]-float(g.int(0,3)); xl[o],xu[o]=lo,z[o]+float(g.int(0,3))
    R=[[0.0]*n for _ in range(m)]; e0=float(g.pick([1,1,1,2,-1,0.5])); R[0][B]=e0; w=0.0
    for t,k in enumerate(K):
        a=float(g.pick([0.1,0.3,1.0/3,3,0.7,5,1e-3,7e5,-0.1,-1.0/7,1,0.75,1e-9])); q0=float(g.pick([1,2,0.5,-1,-4,1,3,0.1])); v=float(g.pick([1,2,4,0.5,8,-2,3,1e6,0.3]))
        R[0][k]=a; R[1+t][k]=q0; R[1+t][J]=-v; w-=a*v/q0
        if t==1 and g.chance(0.4):
            q=float(g.pick([1,-2,0.5,0.1])); R[2][K[0]]=q; v1=-R[1][J]/R[1][K[0]]; w+=a*v/q0; w-=a*(v-q*v1)/q0
    if g.chance(0.85): R[0][J]=w
    else: R[0][J]=w*(1+g.pick([1e-12,-1e-9,2.0**-50]))
    for o in O:
        for i in range(1+f):
            if g.chance(0.6): x=float(g.pick([-3,-1,1,2,5])); R[i][o]=x*g.pick([1,0.1,0.25,1.0/3])
    for i in range(1+f,m):
        for j in range(n):
            if g.chance(0.6): x=float(g.pick([-3,-2,-1,1,2,4])); R[i][j]=x*g.pick([1,0.1,0.5,1.0/3])
        if all(v==0 for v in R[i]): R[i][B]=1.0
    for t,k in enumerate(K):
        rest=0.0
        for j in range(n):
            if j!=k: rest+=R[1+t][j]*z[j]
        z[k]=-rest/R[1+t][k]
    rl=[];ru=[]
    for i in range(m):
        act=0.0
        for j in range(n): act+=R[i][j]*z[j]
        fr=g.pick([0.5,0.25,0.3,0.75,1.0/3,0.9])*e0 if i==0 else 0.0; so=[0.0,0.5,1.0,3.0]
        k=g.pick([0,0,0,1,2,3]) if i<1+f else g.pick([0,1,2,3,2,3])
        if k==0: rl.append(act+fr); ru.append(act+fr)
        elif k==1: rl.append(act+fr-g.pick(so)); ru.append(act+fr)
        elif k==2: rl.append(-INF); ru.append(act+fr)
        else: rl.append(act+fr); ru.append(INF)
    c=[float(g.int(-3,3)) for _ in range(n)]
    return dict(n=n,m=m,shape=9,A=R,xl=xl,xu=xu,rl=rl,ru=ru,int=I,z=z,c=c)
def problem(g):
    n=g.int(2,7); m=g.int(1,5); shape=g.int(0,8); I=[g.chance(0.5) for _ in range(n)]
    kind=[g.pick([0,0,0,0,1,1,2,2,3,4]) for _ in range(n)]; free=[]
    if shape<=3 or shape==6 or g.chance(0.3):
        f=min(n-1,g.int(1,3)); free=g.shuffled(n)[:f]
        for j in free: kind[j]=3
        if shape==2: I[free[0]]=True
        else:
            for j in free: I[j]=g.chance(0.25)
    free=[j for j in range(n) if kind[j]==3]
    if True not in I: I[g.int(0,n-1)]=True
    z=[0.0]*n; xl=[0.0]*n; xu=[0.0]*n; big=shape==5 or g.chance(0.15)
    for j in range(n):
        if I[j]: z[j]=float(g.int(-4,9))
        else:
            v=[float(g.int(-20,40))/4,float(g.int(-9,20))/3,float(g.int(-30,60))/10]; z[j]=g.pick(v)
        be=float(g.int(0,6)) if I[j] else float(g.int(0,24))/4; ab=float(g.int(0,6)) if I[j] else float(g.int(0,24))/4
        if big and g.chance(0.6):
            b=g.pick([1e9,1e10,1e12,1e15,4.5e13,7e9,2.0**40]); k=g.int(0,2)
            if k==0: be=b
            elif k==1: ab=b
            else: be=ab=b
        xl[j],xu[j]=z[j]-be,z[j]+ab
        if I[j]: xl[j],xu[j]=fl(xl[j]),ce(xu[j])
        k=kind[j]
        if k==1: xu[j]=INF
        elif k==2: xl[j]=-INF
        elif k==3: xl[j],xu[j]=-INF,INF
        elif k==4: xu[j]=xl[j]
    def entry():
        k=g.int(0,11)
        if k<=4: v=float(g.pick([-5,-3,-2,-1,1,1,2,3,4,6]))
        elif k<=6: v=float(g.pick([-7,-3,-1,1,3,5,9])); v=v/float(g.pick([2,4,8,16]))
        elif k<=8: v=0.1*float(g.pick([-17,-7,-3,-1,1,3,7,13]))
        elif k==9: v=float(g.pick([-7,-4,-2,-1,1,2,5,8]))/3
        else: v=float(g.pick([-11,-5,-1,1,6,13]))/7
        if shape==4 or g.chance(0.06):
            k=g.int(0,4)
            if k==0: v*=g.pick([1e-7,1e-9,1e-12,3e-6,2.0**-30])
            elif k==1: v*=g.pick([1e6,1e8,1e10,7e5,2.0**33])
            elif k==2: v*=g.pick([1e-3,1e3])
        return v
    R=[];rl=[];ru=[]
    for i in range(m):
        row=[0.0]*n
        if shape==7 and i>0 and g.chance(0.6):
            row=list(R[i-1]); j=g.int(0,n-1); x=row[j]*(1+g.pick([1e-9,-1e-12,1e-6,2.0**-40])); row[j]=x+g.pick([0,0,1e-8,1])
        else:
            d=g.pick([0.35,0.55,0.8])
            for j in range(n):
                if g.chance(d): row[j]=entry()
            if free:
                f=len(free)
                if shape==0:
                    for j in free: row[j]=0.0
                    row[free[i%f]]=entry()
                    if (i%f)+1<f: row[free[(i%f)+1]]=entry()
                elif shape==1:
                    for j in free: row[j]=0.0
                    row[free[i%f]]=entry(); row[free[(i+1)%f]]=entry()
                elif shape==6:
                    for j in free: row[j]=entry()
                elif g.chance(0.7):
                    k=g.pick(free); row[k]=entry()
            if all(v==0 for v in row): row[g.int(0,n-1)]=1.0
        act=0.0
        for j in range(n): act+=row[j]*z[j]
        offs=[0,0,0.5,0.25,1,2,0.1,1.0/3,3.75,0.01,6]; touches=any(row[j]!=0 for j in free)
        k=g.pick([0,0,0,1,2,2,3,3,4])
        if shape==3 and touches: k=g.pick([2,3])
        if k==4 and not g.chance(0.4): k=0
        if k==0: rl.append(act); ru.append(act)
        elif k==1: rl.append(act-g.pick(offs)); ru.append(act+g.pick(offs))
        elif k==2: rl.append(-INF); ru.append(act+g.pick(offs))
        elif k==3: rl.append(act-g.pick(offs)); ru.append(INF)
        else: rl.append(-INF); ru.append(INF)
        R.append(row)
    c=[float(g.int(-4,4)) for _ in range(n)]
    return dict(n=n,m=m,shape=shape,A=R,xl=xl,xu=xu,rl=rl,ru=ru,int=I,z=z,c=c)
def models(seed,count):
    g=RNG(seed)
    for i in range(count):
        p=cancel(g) if g.chance(0.3) else problem(g); p['id']=i; yield p
