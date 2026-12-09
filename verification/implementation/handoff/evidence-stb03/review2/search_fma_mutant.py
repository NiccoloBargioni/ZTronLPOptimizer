import sys, random, math; sys.path.insert(0, '.')
import port
from port import *
inf = INF
# mutant: the product's error is added to lost without its rounding going to slack
def addp_mut(self, a, b):
    if math.isfinite(a) and math.isfinite(b): self.terms.append(F(a) * F(b))
    product = a * b
    self.lost = self.lost + fma(a, b, -product)
    if abs(product) < port.FLOOR and a != 0 and b != 0: self.widen(port.TINY)
    self.add(product, _record=False)
orig = NS.addp
R = random.Random(11)
cands = [1.0, 3.0, 0.1, 0.7, 0.3, 2.0**-30, 2.0**-60, 2.0**30, 1e-5, 1/3, 2.0**53, 5.0]
best = None
for t in range(300000):
    k = R.randint(2, 4)
    a = [R.choice(cands) * R.choice([-1, 1]) for _ in range(k)]
    y = [R.choice(cands) for _ in range(k)]
    # c makes the reduced cost tiny: correctly rounded sum of products
    c = float(sum((F(a[i]) * F(y[i]) for i in range(k)), F(0)))
    lp = LP([c], [-inf], [inf], [[v] for v in a], [0.0]*k, [0.0]*k)
    ex = exact_bound(lp, y)
    if ex is not None: continue
    NS.addp = addp_mut; rm = dualBound(lp, y); NS.addp = orig
    if rm is not None:
        r = dualBound(lp, y)
        if best is None or k < len(best[0]):
            best = (a, y, c, rm, r)
            print(best)
print("done", best)
