from fractions import Fraction as F
import math
def down(x,y):
    q=x/y
    return q if F(q)<=F(x)/F(y) else math.nextafter(q,-math.inf)
def up(x,y):
    q=x/y
    return q if F(q)>=F(x)/F(y) else math.nextafter(q,math.inf)
nd=math.nextafter(0.1,0); nu3=math.nextafter(1/3,1)
print("0.1>1/10",F(0.1)>F(1,10), "nd<1/10",F(nd)<F(1,10))
print("1/3 dbl < 1/3", F(1/3)<F(1,3), F(nu3)>F(1,3))
print(down(1,10)==nd, up(1,10)==0.1, down(1,3)==1/3, up(1,3)==nu3)
for a,r,m in [(1,-10,nd),(1,-10,0.1),(1,-3,1/3),(1,-3,nu3),(-1,10,0.1),(-1,10,nd),(1,-4,.25)]:
    d=F(a)+F(m)*F(r); print(a,r,m,"delta sign", (d>0)-(d<0))
# fma check
for a,m,r in [(1.0,nd,-10),(1.0,0.1,-10),(1.0,1/3,-3),(1.0,nu3,-3),(-1.0,0.1,10),(-1.0,nd,10)]:
    print(math.fma(m,r,a) if hasattr(math,'fma') else 'nofma', float(F(a)+F(m)*F(r)))
