import sys, math; sys.path.insert(0, '.')
import port
from port import *
inf = INF
lost = -6.661338147750939e-18
w = float.fromhex('0x1.89374bc6a7efap-61')
print("e11: w == -(lost*0.1):", w == -(lost * 0.1), " result == exact err:", F(lost)*F(0.1) + F(w) == F(float.fromhex('0x1.0624dd2f1aa00p-119')))

# --- tests proposed by this review ---
x = 2.0**62
Y = [1.0, 1.0, 1.0, 2.0**53]
def reordered(lower, upper):   # the uz problem with the 2^-60 row first
    return LP([2.0**53, -2.0**115], [lower, 1], [upper, 1],
              [[2.0**-60, 0], [-1, 0], [1, 0], [1, 0]], [4, -x, x, x], [inf]*4)
def twice():                    # two losses of 2^-60, the reduced cost -2^-61 reads 1.5*2^-60
    rows = [[-1.0], [2.0**-60], [2.0**-60], [2.0**54], [1.0], [-2.0**53], [-1.5 * 2.0**-60]]
    z = [0.0] * len(rows)
    return LP([2.0**53], [0], [inf], rows, z, z), [1.0] * len(rows)
def floorcase():
    return LP([2.0**-968], [-inf], [inf], [[2.0**-484]], [0], [0]), [2.0**-484]
def belowfloor():               # row term 2^-100, column d = -2^-1100 read as 0 with both bounds
    return LP([0.0], [-2.0**1000], [2.0**1000], [[2.0**-550]], [2.0**450], [inf]), [2.0**-550]

def run(tag):
    t = twice(); f = floorcase(); b = belowfloor()
    print(f"[{tag}] reordered free:", dualBound(reordered(-inf, inf), Y), " exact:", exact_bound(reordered(-inf, inf), Y),
          "| twice:", dualBound(*t), "exact:", exact_bound(*t),
          "| floor:", dualBound(*f), "exact:", exact_bound(*f),
          "| belowfloor:", dualBound(*b), "exact:", exact_bound(*b))

run("as is")
# mutant A: carry's rounded amount without the lost part
orig_carry = NS.carry
def carryA(self, error):
    kept = self.lost + error; shadow = kept - self.lost
    rounded = abs(error - shadow)
    if rounded > 0: self.widen(rounded)
    self.lost = kept
NS.carry = carryA; run("mutant rounded = abs(error - shadow)"); NS.carry = orig_carry
# mutant A2: fast-two-sum in carry
def carryA2(self, error):
    kept = self.lost + error
    rounded = abs((self.lost - kept) + error)
    if rounded > 0: self.widen(rounded)
    self.lost = kept
NS.carry = carryA2; run("mutant rounded = abs((lost - kept) + error)"); NS.carry = orig_carry
# mutant B: widen by max
orig_widen = NS.widen
def widenB(self, amount): self.slack = math.nextafter(max(self.slack, amount), inf)
NS.widen = widenB; run("mutant slack = max(slack, amount).nextUp"); NS.widen = orig_widen
# mutant C: floor raised
port.FLOOR = 2.0**-967; run("mutant floor 2^-967"); port.FLOOR = 2.0**-968
port.FLOOR = 1.0; run("mutant floor 1"); port.FLOOR = 2.0**-968

# the existing new tests under mutants A, A2, B
def existing():
    out = []
    def canc(s=1.0, cost=2.0**53, lower=-inf, upper=inf):
        return LP([s*cost, -2.0**115], [lower, 1], [upper, 1], [[-s,0],[s*2.0**-60,0],[s,0],[s,0]], [-x,4,x,x], [inf]*4)
    out.append(dualBound(canc(1, 2.0**53, -inf, inf), Y) is None)
    out.append(dualBound(canc(1, 2.0**53, -x, inf), Y) is None)
    out.append(dualBound(canc(-1, 2.0**53, -inf, x), Y) is None)
    r = dualBound(canc(1, 2.0**53+2, -x, inf), Y); out.append(r is not None and r[0] == -2.0**63)
    q = 2.0**-114
    rows = [[-1.0],[2.0**-60],[q],[q],[q],[q],[q],[2.0**54],[1.0],[-2.0**53],[-(2.0**-60+2.0**-112)]]
    z=[0.0]*11
    out.append(dualBound(LP([2.0**53],[0],[inf],rows,z,z), [1.0]*11) is None)
    out.append(dualBound(LP([2.0**53],[0],[1],rows,z,z), [1.0]*11) is not None)
    tiny = LP([0],[-inf],[inf],[[2.0**-600]],[0],[0]); out.append(dualBound(tiny, [2.0**-600]) is None)
    fct = 2.0**-500*(1+2.0**-52); out.append(dualBound(LP([fct*fct],[-inf],[inf],[[fct]],[0],[0]), [fct]) is None)
    out.append(dualBound(tiny, [0.0]) == (0.0, 0.0))
    out.append(dualBound(LP([1e16], [-inf], [inf], [[1],[1],[1]], [0,0,0], [0,0,0]), [-1.0,-1.0,1e16+2]) == (0.0,0.0))
    return all(out), out
for nm, attr, fn in [("A", "carry", carryA), ("A2", "carry", carryA2), ("B", "widen", widenB)]:
    o = getattr(NS, attr); setattr(NS, attr, fn); print(nm, "existing new tests all pass:", existing()); setattr(NS, attr, o)
for fl in (2.0**-967, 2.0**-900, 1.0):
    port.FLOOR = fl; print("floor", fl, "existing new tests all pass:", existing()); port.FLOOR = 2.0**-968
