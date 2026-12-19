import sys, random; sys.path.insert(0,'.')
from sim import *
random.seed(3)
def r():
    c=random.random()
    if c<0.4: return 2.0**random.uniform(-1074,1023)
    if c<0.7: return 2.0**random.uniform(-1074,-950)
    return random.uniform(0,1000)
bad=0; badnu=0; above=[]; nonmax=0
for i in range(300000):
    x=r(); y=r()
    if y==0: continue
    q=qDown(x,y); ex=F(x)/F(y)
    if math.isinf(q):
        above.append((x,y)); continue
    if F(q)>ex: bad+=1; print('ABOVE',x,y,q)
    elif math.isfinite(q) and F(nu(q))<=ex: nonmax+=1
    q2=qDown(x,y,{'qd_nounc'})
    if math.isfinite(q2) and F(q2)>ex:
        badnu+=1
        if badnu<3: print('nounc wrong',x,y,q2,float(ex))
print('bad',bad,'overflow-inf',len(above),'not-greatest',nonmax,'nounc-wrong',badnu)
print(above[:2])
x,y=1.7976931348623157e308,0.5
print(qDown(x,y), x/y)
