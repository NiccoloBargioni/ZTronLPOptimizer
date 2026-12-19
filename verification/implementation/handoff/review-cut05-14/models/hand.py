from fractions import Fraction as F
import math
a=1e-9; b=10.0
ex = F(1) - F(a)*F(b)
prod = a*b
print("fl(1e-9*10)", repr(prod), "== 1e-8?", prod==1e-8, "product exact?", F(prod)==F(a)*F(b))
r = float(ex)
print("rounded", repr(r), "rounded<=exact?", F(r)<=ex, "nextDown", repr(math.nextafter(r,-math.inf)))
# best double <= exact
best = r if F(r)<=ex else math.nextafter(r,-math.inf)
print("best", repr(best))
print("1-fl(1e-8)", repr(1-1e-8), F(1-1e-8)<=ex)
print("exact 1 - fl(1e-8) double?", F(1)-F(1e-8) == F(1-1e-8))
print("built claimed 0.9999999899999998 == nextDown(rounded)?", 0.9999999899999998 == math.nextafter(r,-math.inf))
print("exact - built in ulps:", float((ex - F(0.9999999899999998))/F(math.ulp(0.99999999))))
print("floorRatio", repr(2/1e6), F(2/1e6) < F(2,10**6), 2/1e6==2e-6)
