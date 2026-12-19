import random, struct, math, subprocess, sys
from fractions import Fraction as F
def hx(v): return format(struct.unpack('<Q',struct.pack('<d',v))[0],'x')
def unh(s): return struct.unpack('<d',struct.pack('<Q',int(s,16)))[0]
R=random.Random(7)
cases=[]
for _ in range(200000):
    c=R.random()
    if c<0.3: h=float(R.randint(-2**R.randint(1,60),2**R.randint(1,60)))
    elif c<0.5: h=R.uniform(-1,1)*2.0**R.randint(-1074,60)
    elif c<0.7: h=float(R.randint(-9,9))+R.choice([1,-1])*2.0**-R.randint(1,70)
    elif c<0.8: h=R.choice([1,-1])*(2.0**R.randint(50,56)+R.choice([0.5,0.25,-0.5,0.75,1,-1,0.3]))
    else: h=R.uniform(-5,5)
    u=math.ulp(h)
    c=R.random()
    if c<0.25: l=R.choice([u/2,-u/2])
    elif c<0.5: l=R.uniform(-u/2,u/2)
    elif c<0.7: l=R.choice([1,-1])*2.0**R.randint(-1074,-40)
    elif c<0.85: l=R.uniform(-1,1)
    else: l=R.choice([0.3,-0.3,0.7,-0.7,0.5,-0.5,0.99,-0.01])
    b=R.choice([1.0,1.0,-1.0,2.0,0.5,3.0])
    cases.append((h,l,b))
lines=[]
for h,l,b in cases:
    # one fixed column at bound b with entry -h, low -l : beta = h*b + l*b
    lines.append(' '.join(['1','0','4',hx(b),hx(b),'0',hx(b),'1','0',hx(-h),hx(-l),'0']))
out=subprocess.run(['./harness'],input='\n'.join(lines)+'\n',capture_output=True,text=True).stdout.splitlines()
worst=0;bad=0;from collections import Counter;cnt=Counter();tight=0
for (h,l,b),o in zip(cases,out):
    p=o.split()
    if p[0]=='FAIL':
        cnt[o]+=1
        if 'fraction' in o:
            # verify: true fraction of exact beta is outside the range, or close to 0/1 within delta... just record
            pass
        continue
    cnt['OK']+=1
    f0=unh(p[1]);de=unh(p[2])
    B=(F(-h)*F(b)+F(-l)*F(b))*-1
    k=math.floor(B-F(f0)+F(1,2))
    w=abs(B-k-F(f0))
    r=float(w/F(de)) if de>0 else (0 if w==0 else math.inf)
    if r>worst: worst=r; wc=(h,l,b,f0,de)
    if r>1: bad+=1; print('BAD',h.hex(),l.hex(),b,f0,de)
    if not (0<f0<1 and math.isfinite(de) and de>=0): bad+=1; print('RANGE',h,l,b,f0,de)
print(cnt,'worst',worst,wc,'bad',bad)
