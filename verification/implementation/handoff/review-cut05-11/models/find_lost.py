import random, struct, subprocess, math
from fractions import Fraction as F
hx=lambda v: format(struct.unpack('<Q',struct.pack('<d',v))[0],'x')
unh=lambda s: struct.unpack('<d',struct.pack('<Q',int(s,16)))[0]
R=random.Random(3)
cands=[1/3,0.1,0.7,2/3,0.2,0.3,1/7,0.9,1.1,5/3]
cases=[]
for _ in range(20000):
    k=R.randint(2,3)
    cols=[(R.choice(cands)*R.choice([1,-1]), R.choice([0.1,0.3,0.7,1/3,3.0,2.5,1e3/3])) for _ in range(k)]
    cases.append(cols)
def ln(cols):
    t=[str(len(cols)),'0']
    for (e,b) in cols: t+=['4',hx(b),hx(b),'0']
    t+=[hx(b) for (e,b) in cols]
    t.append(str(len(cols)))
    for i,(e,b) in enumerate(cols): t+=[str(i),hx(e),'0','0']
    return ' '.join(t)
inp='\n'.join(ln(c) for c in cases)+'\n'
o1=subprocess.run(['./harness'],input=inp,capture_output=True,text=True).stdout.splitlines()
best=None
for c,a in zip(cases,o1):
    p=a.split()
    if p[0]!='OK': continue
    de=unh(p[2])
    B=-sum(F(e)*F(b) for e,b in c); f0=unh(p[1]); k=math.floor(B-F(f0)+F(1,2))
    w=abs(B-k-F(f0))
    # the remainders alone (no lost): recompute: if w > (de - lost) we need lost
    if de>0 and (best is None or len(c)<len(best[0])):
        best=(c,a,float(w),de)
print(best)
o2=subprocess.run(['./harness_m2'],input=inp,capture_output=True,text=True).stdout.splitlines()
found=[]
for c,a,b2 in zip(cases,o1,o2):
    p=b2.split()
    if p[0]!='OK': continue
    de=unh(p[2]); B=-sum(F(e)*F(b) for e,b in c); f0=unh(p[1]); k=math.floor(B-F(f0)+F(1,2))
    w=abs(B-k-F(f0))
    if w>F(de): found.append((len(c),c,a,b2,float(w),de))
found.sort(key=lambda t:t[0])
print(len(found)); 
for f in found[:3]: print(f)
