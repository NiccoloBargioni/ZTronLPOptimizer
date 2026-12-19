import sys, random; sys.path.insert(0,'.')
from checklib import *
random.seed(7)
def ext():
    c=random.random()
    if c<0.2: return random.choice([1,-1])*2.0**random.uniform(-1074,-1000)
    if c<0.4: return random.choice([1,-1])*2.0**random.uniform(-1074,1023)
    if c<0.5: return random.choice([1,-1])*random.choice([5e-324,1e-308,2.2250738585072014e-308,1.7976931348623157e308,0.0,-0.0,1e-20,1-2**-53,2**52+0.5,2**53])
    if c<0.7: return random.choice([1,-1])*random.uniform(0,10)
    return random.choice([1,-1])*random.randint(1,40)/random.choice([3,7,10,9])
n=0; bad_n=0; acc=0
for it in range(40000):
    a=[ext() for _ in range(2)]; w=[abs(ext())]; b=ext(); d=abs(ext())
    if d==0: continue
    try:
        bad=check(a,w,b,d,frozenset())
    except Exception as e:
        print('EXC',a,w,b,d,e); continue
    if bad is None: continue
    acc+=1
    if bad: bad_n+=1; print(a,w,b,d,bad)
# also near-window rhs with varied delta
for it in range(40000):
    d=random.choice([3,0.1,0.3,7,1e-300,1e300,2**-1070, 1.7e308])
    b=d*random.uniform(-5,5)
    a=[ext(),random.uniform(-5,5)*d]; w=[abs(ext())]
    bad=check(a,w,b,d,frozenset())
    if bad is None: continue
    acc+=1
    if bad: bad_n+=1; print(a,w,b,d,bad)
print('accepted',acc,'bad',bad_n)
