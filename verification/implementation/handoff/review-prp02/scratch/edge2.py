import math
tau=1e-7; r=1e4*2.0**-52
def room(b):
    x=tau+r*abs(b); return 0.0 if x<0 else x
def f(l): return l-room(l)
def g(u): return u+room(u)
def crosses(l,u): return f(l)>g(u)
# lower side: l>0 small, raising l by one ulp drops f(l)
pairs=[]
a=1e-13
for step in range(60):
    lo,hi=a,1e-9
    want=room(lo)
    if room(hi)==want: break
    while True:
        mid=(lo+hi)/2
        if mid==lo or mid==hi: break
        if room(mid)==want: lo=mid
        else: hi=mid
    if math.nextafter(lo,math.inf)==hi and f(hi)<f(lo):
        pairs.append((lo,hi))
    a=hi
print(len(pairs))
for (l,lp) in pairs:
    hiT=f(l); loT=f(lp)   # need loT <= g(u) < hiT
    u=hiT-tau
    for _ in range(5): u=math.nextafter(u,-math.inf)
    for _ in range(200):
        if loT <= g(u) < hiT:
            print("l",repr(l),"l'",repr(lp),"u",repr(u),"crossed:",crosses(l,u),"after raising l:",crosses(lp,u)); break
        u=math.nextafter(u,math.inf)
    else: continue
    break
