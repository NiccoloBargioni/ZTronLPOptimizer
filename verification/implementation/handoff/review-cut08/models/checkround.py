import struct, sys, math
from fractions import Fraction as F
from collections import Counter
def d(s): return struct.unpack('<d', struct.pack('<Q', int(s, 16)))[0]
c = Counter(); bad = []
MAX = F(1.7976931348623157e308)
for line in open(sys.argv[1]):
    k, a, b, r = line.split(); x, y, z = d(a), d(b), d(r)
    ex = F(x) * F(y) if k == 'P' else F(x) + F(y)
    c[k] += 1
    if math.isnan(z): c[k + ' nan'] += 1; bad.append(line); continue
    if math.isinf(z):
        if z > 0: c[k + ' +inf'] += 1; continue
        c[k + ' -inf'] += 1
        if ex > -MAX: bad.append(line)
        continue
    if F(z) < ex: c[k + ' BELOW'] += 1; bad.append((k, x, y, z))
    elif F(z) > ex: c[k + ' above'] += 1
    else: c[k + ' exact'] += 1
print(dict(c)); print(bad[:10])
