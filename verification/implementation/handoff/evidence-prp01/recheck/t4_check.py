from fractions import Fraction as F
import math
def ru(x):
    x=F(x); d=float(x)
    if F(d)<x: d=math.nextafter(d,math.inf)
    return d
def rd(x):
    x=F(x); d=float(x)
    if F(d)>x: d=math.nextafter(d,-math.inf)
    return d
r=F(10000)*F(2)**-52
n=1
g=ru(F(n+3)*F(2)**-53/(1-F(n+3)*F(2)**-53))
tau=F(2)**-23; S=F(1); b=F(65536)
# (b) exact real factors
ex=tau*S*(1+3*r+F(g)) + (3*r+F(g))*(tau*S+b)
print("gamma",float(g).hex())
print("exact w/o term RU", ru(ex).hex(), "with term RU", ru(ex+4*F(2)**-1074).hex())
# (a) rounded factors
f1=ru(1+3*r+F(g)); f2=ru(3*r+F(g))
tp=ru(F(f1)*tau*S); mp=ru(F(f2)*tau*S + F(f2)*b)
mp2=ru(F(ru(F(f2)*tau*S))+F(ru(F(f2)*b)))
V=ru(F(tp)+F(mp)); V2=ru(F(tp)+F(mp2))
print("f1",f1.hex(),"f2",f2.hex(),"V",V.hex(),"V2",V2.hex())
print("test V", float.fromhex("0x1.2a64000001d4ep-21").hex())
