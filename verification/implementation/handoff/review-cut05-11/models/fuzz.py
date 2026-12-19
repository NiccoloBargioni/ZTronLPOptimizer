import random, struct, math, subprocess, sys
from fractions import Fraction as F
INF=float('inf'); NAN=float('nan')
def hx(v): return format(struct.unpack('<Q',struct.pack('<d',v))[0],'x')
def unh(s): return struct.unpack('<d',struct.pack('<Q',int(s,16)))[0]
def ulp(v): return math.ulp(v)
R=random.Random(int(sys.argv[1]) if len(sys.argv)>1 else 1)

def rbound():
    c=R.random()
    if c<0.25: return float(R.randint(-20,20))
    if c<0.4: return R.choice([1e15,-1e15,2.0**52+R.randint(-3,3),-(2.0**53),1e9,-1e9])*R.choice([1,1,R.random()])
    if c<0.55: return R.uniform(-10,10)
    if c<0.65: return R.choice([1e-300,-1e-300,5e-324,2.0**-1060,0.1,-0.3,1e-17])
    if c<0.75: return R.choice([0.0,-0.0])
    return R.uniform(-1e6,1e6)
def rentry():
    c=R.random()
    if c<0.2: return float(R.randint(-5,5)) or 1.0
    if c<0.4: return R.choice([1/3,2.0**-54,-2.0**-54,0.1,0.7,1e-300,5e-324,-1e-17,1e8,0.5+2.0**-53])
    if c<0.5: return R.uniform(-1,1)*2.0**R.randint(-80,40)
    return R.uniform(-10,10)
def rlow(e):
    c=R.random()
    if c<0.5 or e==0: return 0.0
    if c<0.8:
        u=ulp(e)/2
        return R.choice([u,-u,R.uniform(-u,u)])
    return R.uniform(-1,1)*2.0**R.randint(-120,-40)
def rerr():
    c=R.random()
    if c<0.6: return 0.0
    return R.choice([2.0**-70,2.0**-108/3,R.uniform(0,1e-15),5e-324,R.uniform(0,1e-9)])

def instance():
    n=R.randint(1,6); m=R.randint(0,2)
    st=[];lo=[];up=[];fl=[]
    for j in range(n+m):
        s=R.randint(0,4); a=rbound(); b=rbound()
        if a>b: a,b=b,a
        c=R.random()
        if c<0.15: b=a  # equal
        elif c<0.25: a=-INF
        elif c<0.35: b=INF
        elif c<0.40: a=NAN
        elif c<0.45: b=NAN
        st.append(s); lo.append(a); up.append(b); fl.append(R.random()<0.5)
    x=[]
    for j in range(n):
        c=R.random()
        if c<0.1: x.append(NAN)
        else:
            a=lo[j] if math.isfinite(lo[j]) else -50; b=up[j] if math.isfinite(up[j]) else 50
            x.append(R.uniform(min(a,b),max(a,b)) if c<0.8 else R.choice([a,b,a-1e-9,b+1e-9]))
    dense=[[float(R.randint(-3,3)) if R.random()<0.5 else 0.0 for _ in range(n)] for _ in range(m)]
    ents=[]
    for c in range(n+m):
        if R.random()<0.2: continue
        if not (math.isfinite(lo[c]) or math.isfinite(up[c])):
            # make it a takes-no-part column (integer flag, exact integer entry)
            fl[c]=True; ents.append((c,float(R.randint(-4,4)) or 2.0,0.0,0.0)); continue
        e=rentry(); ents.append((c,e,rlow(e),rerr()))
    # optional designed pair: a fixed column with bound 1 or 2^k
    if R.random()<0.5 and n>=1:
        c=0; b=R.choice([1.0,1.0,2.0,-1.0,0.5])
        st[0]=4; lo[0]=b; up[0]=b
        hh=R.choice([R.uniform(-3,3), float(R.randint(-5,5)), 2.0**53-R.random(), -(2.0**52)-R.random(), 2.0**60, 1e-310, -1e-310,
                     float(R.randint(-5,5))+R.choice([1,-1])*2.0**-R.randint(30,60), 0.125+2.0**-54, R.choice([0.99,0.01,0.989999999,0.0100000001])])
        u=ulp(hh)/2 if hh!=0 else 0
        ll=R.choice([0.0,u,-u,R.uniform(-u,u),-2.0**-60 if abs(hh)>=1 else 0.0])
        ents=[(cc,e,l,er) for (cc,e,l,er) in ents if cc!=0]
        ents.insert(0,(0,-hh/b,-ll/b,rerr()))
    ents.sort(key=lambda t:t[0])
    return n,m,st,lo,up,fl,x,dense,ents

def line(inst):
    n,m,st,lo,up,fl,x,dense,ents=inst
    t=[str(n),str(m)]
    for j in range(n+m): t+= [str(st[j]),hx(lo[j]),hx(up[j]),'1' if fl[j] else '0']
    t+=[hx(v) for v in x]
    for r in dense: t+=[hx(v) for v in r]
    t.append(str(len(ents)))
    for (c,e,l,er) in ents: t+=[str(c),hx(e),hx(l),hx(er)]
    return ' '.join(t)

def check(inst,out):
    n,m,st,lo,up,fl,x,dense,ents=inst
    p=out.split()
    if p[0]=='FAIL': return ('fail',out)
    f0=unh(p[1]); de=unh(p[2]); T=int(p[3]); terms=[]
    k=4
    for _ in range(T):
        terms.append((int(p[k]),unh(p[k+1]),unh(p[k+2]),unh(p[k+3]),p[k+4]=='1',p[k+5]=='1',p[k+6]=='1',unh(p[k+7]),unh(p[k+8]))); k+=9
    probs=[]
    if not (math.isfinite(de) and de>=0): probs.append('delta')
    if not (0<f0<1): probs.append('f0 range')
    hasB=lambda c: math.isfinite(lo[c]) or math.isfinite(up[c])
    nopart=lambda c,e,l,er: fl[c] and not hasB(c) and e==round(e) and l==0 and er==0
    expected=[]; B0=F(0); S=F(0)
    tmap={t[0]:t for t in terms}
    for (c,e,l,er) in ents:
        if nopart(c,e,l,er): continue
        isfixed = st[c]==4 and lo[c]==up[c] and math.isfinite(lo[c])
        if isfixed: b=lo[c]
        else:
            expected.append(c)
            if c not in tmap: probs.append(f'missing {c}'); continue
            _,coef,err,b,atU,isI,isB,rng,dist=tmap[c]
            if not math.isfinite(b): probs.append(f'bound inf {c}'); continue
            if b != (up[c] if atU else lo[c]): probs.append(f'bound mismatch {c}')
            sgn=-1 if atU else 1
            exact_a=sgn*(F(e)+F(l))
            if not math.isfinite(err) or abs(exact_a-F(coef))+F(er) > F(err) and False: pass
            # |a* - coef| <= err for a* = sgn*(e+l+theta), |theta|<=er
            if not math.isfinite(err) or abs(exact_a-F(coef))+F(er) > F(err): probs.append(f'term err {c}')
            if coef==0 and math.copysign(1,coef)<0: probs.append('neg zero')
            if math.isfinite(lo[c]) and math.isfinite(up[c]):
                if not (rng==INF or (rng>=0 and F(rng)>=F(up[c])-F(lo[c]))): probs.append(f'range {c}')
            elif rng!=INF: probs.append(f'range inf {c}')
            if not (dist>=0): probs.append(f'dist {c}')
            if isI and not (fl[c] and b==round(b)): probs.append(f'isInt {c}')
        B0 += -(F(e)+F(l))*F(b); S += F(er)*abs(F(b))
    if [t[0] for t in terms]!=expected: probs.append(f'terms {[t[0] for t in terms]} vs {expected}')
    # k: integer nearest to B0 - f0
    base=B0-F(f0); kk=math.floor(base+F(1,2))
    worst=max(abs(B0-S-kk-F(f0)),abs(B0+S-kk-F(f0)))
    ratio = float(worst/F(de)) if de>0 else (0.0 if worst==0 else INF)
    if ratio>1: probs.append(f'DELTA ratio {ratio}')
    return ('ok',probs,ratio)

N=int(sys.argv[2]) if len(sys.argv)>2 else 20000
insts=[instance() for _ in range(N)]
res=subprocess.run(['./harness'],input='\n'.join(line(i) for i in insts)+'\n',capture_output=True,text=True).stdout.splitlines()
assert len(res)==N
from collections import Counter
cnt=Counter(); worst=0; bad=0
for inst,out in zip(insts,res):
    r=check(inst,out)
    if r[0]=='fail': cnt[out.split('(')[0]]+=1; continue
    cnt['OK']+=1
    worst=max(worst,r[2])
    if r[1]:
        bad+=1
        if bad<=5: print('PROBLEM',r[1],line(inst)[:600])
print(cnt, 'worst ratio',worst,'bad',bad)
