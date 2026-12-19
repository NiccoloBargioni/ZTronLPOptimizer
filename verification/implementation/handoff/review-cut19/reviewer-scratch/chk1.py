from fractions import Fraction as F
import math, struct, random

def hexd(x): return float(x).hex()

# ---- (a) step 6 rounding of b' : base 0.1*x <= 0.4, x integer in [3,10], x*=3.5 (shift, L=3)
a=0.1; b=0.4; L=3.0; xl=3.0; xu=10.0; xs=3.5
U=math.ceil(xu); Lr=math.floor(xl)
comp = (U - xs) < (xs - Lr)
print("(a) complemented?", comp)
rhs = b - a*Lr
print("    a*L =", repr(a*Lr), " rhs' =", repr(rhs), hexd(rhs))
exact = F(b) - F(a)*F(Lr)
print("    exact b - a*L =", float(exact), " exact - stored =", float(exact - F(rhs)))
# x = 4 : base satisfied exactly?
print("    base at x=4: a*4 <= b exactly?", F(a)*4 <= F(b), " (a*4 == b:", F(a)*4 == F(b), ")")
# stored row at xbar = 1 : a*1 <= rhs ?
print("    stored row at xbar=1 (x=4): a*1 <= rhs' ?", F(a)*1 <= F(rhs), " violated by", float(F(a) - F(rhs)))
beta = rhs / a
print("    beta = rhs'/delta (delta=a) =", repr(beta), " floor", math.floor(beta), " f=", beta-math.floor(beta))

# ---- (b) upper = U - L beyond 2^53
L=-1.0; U=2.0**53
print("(b) U-L =", repr(U-L), " exact", int(U)-int(L), " upper below true range by", (int(U)-int(L)) - int(U-L))
L=0.0; U=2.0**53+2
print("    L=0,U=2^53+2: U-L exact", int(U-L)==int(U)-int(L))
L=-3.0; U=2.0**53+2
print("    L=-3,U=2^53+2: U-L =", int(U-L), "true", int(U)-int(L), "diff", (int(U)-int(L)) - int(U-L))
print("    L=-1e308,U=1e308: U-L =", 1e308-(-1e308))

# ---- (c) undo with raw bound: 2x <= 7, x integer in [0.5,3.5], x*=3.4 -> complemented at U=4
a=2.0; b=7.0; xl=0.5; xu=3.5
U=math.ceil(xu); rhs=b-a*U; ap=-a
print("(c) row: %g*xbar <= %g" % (ap, rhs))
delta=2.0; beta=F(rhs)/F(delta); fl=math.floor(beta); f=beta-fl
abar=F(ap)/F(delta); fj=abar-math.floor(abar)
coef = math.floor(abar) + max(F(0), fj-f)/(1-f)
print("    delta=2: beta",beta,"f",f,"abar",abar,"cut: %s*xbar <= %s"%(coef, fl))
# undo with U=4:  coef*(4-x) <= fl  ->  -coef*x <= fl - coef*4
for name,Ub in (("ceil(xu)=4",F(4)),("raw xu=3.5",F(7,2))):
    # coef*(Ub - x) <= fl
    feas=[x for x in (1,2,3) if coef*(Ub-x) <= fl]
    print("    undone with",name,": integer points 1,2,3 kept:",feas)

# ---- (e) rule from raw vs rounded bounds: x in [0,3.5] at 1.9
xl=0.0; xu=3.5; xs=1.9
print("(e) rounded rule complement?", (math.ceil(xu)-xs) < (xs-math.floor(xl)), " raw rule complement?", (xu-xs) < (xs-xl))
