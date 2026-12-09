from fractions import Fraction as F
import math, random
def ru(x):
    x=F(x); d=float(x)
    if F(d)<x: d=math.nextafter(d,math.inf)
    return d
def rd(x):
    x=F(x); d=float(x)
    if F(d)>x: d=math.nextafter(d,-math.inf)
    return d
r=F(10000)*F(2)**-52; tiny=F(2)**-1074
def gam(n): return ru(F(n+3)*F(2)**-53/(1-F(n+3)*F(2)**-53))
g=gam(1); f1=ru(1+3*r+F(g)); m=ru(3*r+F(g)); term=4*tiny
random.seed(7); found=[]
for it in range(20000):
    tau=float(random.choice([2**-random.randint(10,40), random.uniform(1e-9,1e-5)]))
    l=float(random.randint(1,2**random.randint(1,40)))
    S=F(1); Sig=F(l)
    tf=ru(F(f1)*F(tau)); tp=ru(F(tf)*S); mp=ru(F(m)*Sig)
    ewo=ru(F(tp)+F(mp)); E=ru(F(ewo)+term)
    e213=ru(F(rd(F(tp)+F(mp)))+term); e232=ru(F(ru(F(tp)+term))+F(mp))
    exact=F(tau)*S*(1+3*r+F(g))+(3*r+F(g))*Sig; lo=ru(exact)
    k213 = e213<=lo; k232 = e232<=lo
    if k213 and k232 and E>lo:
        found.append((tau,l,lo,E,e213,e232))
        if len(found)>=3: break
for t in found: print("tau",t[0].hex(),"l",t[1],"RU(exact_wo)",t[2].hex(),"build E",t[3].hex(),"M213",t[4].hex(),"M232",t[5].hex())
print(len(found))
