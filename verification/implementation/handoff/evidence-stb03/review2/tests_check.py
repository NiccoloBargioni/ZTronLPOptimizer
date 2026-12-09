import sys; sys.path.insert(0, '.')
from port import *
inf = INF
def show(name, lp, y, **kw):
    r = dualBound(lp, y, **kw)
    print(name, r, "exact:", exact_bound(lp, y))
    return r

# e10
lp = LP([1e16], [-inf], [inf], [[1],[1],[1]], [0,0,0], [0,0,0])
show("e10", lp, [-1.0, -1.0, 1e16+2], trace=True)

# e11
c0v = float.fromhex('0x1.1eb851eb851ebp-4'); w = float.fromhex('0x1.89374bc6a7efap-61')
print("0.1*0.7 ==", c0v == 0.1*0.7)
lp = LP([c0v, 1], [0, w], [0.1, 1], [[0.1, 0]], [0], [10])
r = show("e11", lp, [0.7], trace=True)
print(" expected", float.fromhex('0x1.0624dd2f1aa00p-119'), r and r[0] == float.fromhex('0x1.0624dd2f1aa00p-119'))
print(" e11 rational target", F(9007199254741, 5846006549323611672814739330865132078623730171904), F(float.fromhex('0x1.0624dd2f1aa00p-119')))
print(" w = fl(0.1*(-d0))?", F(w), )

def cancelling(s=1.0, cost=2.0**53, lower=-inf, upper=inf):
    x = 2.0**62
    return LP([s*cost, -2.0**115], [lower, 1], [upper, 1], [[-s,0],[s*2.0**-60,0],[s,0],[s,0]], [-x,4,x,x], [inf]*4)
Y = [1.0, 1.0, 1.0, 2.0**53]
x = 2.0**62
for nm, l in [("free", cancelling(1, 2.0**53, -inf, inf)), ("noupper", cancelling(1, 2.0**53, -x, inf)), ("nolower", cancelling(-1, 2.0**53, -inf, x))]:
    show("uz "+nm, l, Y, trace=True)
show("certain_beside", cancelling(1, 2.0**53+2, -x, inf), Y, trace=True)
print(" 8-2^63 == -2^63", 8 - 2.0**63 == -2.0**63)
show("B1 second", cancelling(1, 2.0**53, -x, x), Y)
show("B1 last", LP([1,1],[1e16,-1],[2e16,0]), [])

q = 2.0**-114
rows = [[-1.0],[2.0**-60],[q],[q],[q],[q],[q],[2.0**54],[1.0],[-2.0**53],[-(2.0**-60+2.0**-112)]]
z=[0.0]*11
show("e13", LP([2.0**53],[0],[inf],rows,z,z), [1.0]*11, trace=True)
show("e13 boxed", LP([2.0**53],[0],[1],rows,z,z), [1.0]*11)

tiny = LP([0],[-inf],[inf],[[2.0**-600]],[0],[0])
show("tiny", tiny, [2.0**-600], trace=True)
f = 2.0**-500*(1+2.0**-52)
print(" f*f ==", f*f == 2.0**-1000*(1+2.0**-51))
rd = LP([f*f],[-inf],[inf],[[f]],[0],[0])
show("rounded", rd, [f], trace=True)
show("tiny y0", tiny, [0.0])
show("tiny2", LP([0],[-inf],[inf],[[2.0**-600],[1]],[0,0],[0,0]), [0.0,0.0])
# overflow sum
show("sum", LP([1,1],[2.0**1023]*2,[inf,inf]), [])
show("sum1", LP([1],[2.0**1023],[inf]), [])
