import math
from fractions import Fraction as F
pairs = [l.split() for l in open('pairs.txt').read().split('\n')[:-1]]
outs = open('pairs.out').read().split('\n')[:-1]
above = []; cnt = dict(n=0, finite_exact=0, nan=0, inf=0, above=0, notexact_when_double=0, below_more_than_one=0)
MAXF = F(1.7976931348623157e308)
for (a, b), o in zip(pairs, outs):
    x = float.fromhex(a); y = float.fromhex(b); cnt['n'] += 1
    if o == 'nan': cnt['nan'] += 1; 
    if not (math.isfinite(x) and math.isfinite(y)):
        continue
    ex = F(x) + F(y); cnt['finite_exact'] += 1
    if o in ('inf', '-inf'):
        cnt['inf'] += 1
        if o == 'inf': above.append((a, b, o)); cnt['above'] += 1
        continue
    if o == 'nan': continue
    import struct
    s = struct.unpack('<d', struct.pack('<Q', int(o)))[0]
    if F(s) > ex: cnt['above'] += 1; above.append((a, b, s.hex()))
    # tightness: s should be the largest double <= ex
    if abs(ex) <= MAXF:
        d = float(ex)
        if F(d) > ex: d = math.nextafter(d, -math.inf)
        if s != d: cnt['below_more_than_one'] += 1
print(cnt); print(above[:6])
