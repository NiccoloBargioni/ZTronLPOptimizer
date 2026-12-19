import math
def divisors(coefs, uppers, vals, tol=1e-9, cap=6):
    el=[p for p in range(len(coefs)) if vals[p]>0 and vals[p]<uppers[p] and coefs[p]!=0 and math.isfinite(coefs[p])]
    el.sort(key=lambda p:(-vals[p],p))
    found=[]
    for p in el:
        c=abs(coefs[p])
        if any(abs(c-d)<=tol*max(c,d) for d in found): continue
        found.append(c)
        if len(found)==cap: break
    return found
m,e=1+0.8e-9,1+1.6e-9
print(abs(m-1)<=1e-9*m, abs(e-m)<=1e-9*e, abs(e-1)<=1e-9*e)
import itertools
for perm in itertools.permutations([0,1,2]):
    vals=[0]*3
    for rank,p in enumerate(perm): vals[p]=3-rank
    print([ ['1','m','e'][p] for p in perm], divisors([1,m,e],[10]*3,vals))
print(abs((1+5e-10)-1)<=1e-9*(1+5e-10), abs((1+4e-9)-(1+5e-10))<=1e-9*(1+4e-9))
a,b,c=1000.0,1000+5e-7,1000+4e-6
print(abs(b-a)<=1e-9*b, abs(c-a)<=1e-9*c, abs(c-b)<=1e-9*c)
# absolute tol mutant
print(divisors([1000,-(1000+5e-7),1000+4e-6],[10]*3,[3,2,1],tol=None) if False else '')
# subnormals
print(divisors([5e-324,1e-323],[10,10],[2,1]))
print(divisors([1e-310,1e-310*(1+5e-10)],[10,10],[2,1]))
