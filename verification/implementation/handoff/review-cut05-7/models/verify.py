import sys, struct, math
from fractions import Fraction as F
def d(h): return struct.unpack("<d", struct.pack("<Q", int(h,16)))[0]
def ulp(v):
    v = abs(v)
    if v == 0: return 2.0**-1074
    m, e = math.frexp(v)  # v = m*2^e, m in [0.5,1)
    return 2.0**max(e-53, -1074)
bad = 0; n = 0; nonzero_err = 0
for line in open(sys.argv[1]):
    a, b, v, l, e = line.split()
    r = [d(x) for x in a.split(",")]; c = [d(x) for x in b.split(",")]
    v, l, e = d(v), d(l), d(e)
    n += 1
    if e != 0: nonzero_err += 1
    if any(not math.isfinite(x) for x in r + c):
        bad += 1; print("FINITE ERROR WITH NONFINITE INPUT", line.strip()); continue
    exact = sum((F(x)*F(y) for x, y in zip(r, c)), F(0))
    theta = exact - (F(v) + F(l))
    ok = abs(theta) <= F(e) and e >= 0
    ok2 = F(abs(l)) <= F(ulp(v))/2
    ok3 = (F(v)+F(l)).numerator/(F(v)+F(l)).denominator == v if math.isfinite(v) else False
    if not (ok and ok2 and ok3):
        bad += 1
        if bad < 10: print("BAD", ok, ok2, ok3, line.strip(), float(theta), e)
print("checked", n, "bad", bad, "nonzero error", nonzero_err)
