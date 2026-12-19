import sys, struct
from fractions import Fraction as F

def d(h):
    return struct.unpack('<d', struct.pack('<Q', int(h, 16)))[0]

def fr(x):
    return F(x)  # exact for finite doubles

viol = 0; total = 0; nonfinite = 0; examples = []
maxratio = 0
for line in sys.stdin:
    parts = line.rstrip('\n').split(';')
    c, n = int(parts[0]), int(parts[1])
    rows = []
    for r in parts[2].split('|'):
        rows.append([] if r == '' else [(int(e.split(':')[0]), d(e.split(':')[1])) for e in r.split(',')])
    terms = []
    for t in parts[3].split(','):
        col, g, up, b = t.split(':')
        terms.append((int(col), d(g), up == '1', d(b)))
    coef = [d(h) for h in parts[4].split(',')]
    err = [d(h) for h in parts[5].split(',')]
    const, cerr = d(parts[6]), d(parts[7])
    total += 1
    vals = coef + err + [const, cerr]
    if any(v != v or v in (float('inf'), float('-inf')) for v in vals):
        nonfinite += 1
        continue
    ck = [F(0)] * n
    C = F(0)
    for col, g, up, b in terms:
        s = -1 if up else 1
        if col < n:
            ck[col] += s * fr(g)
        else:
            for k, a in rows[col - n]:
                ck[k] += s * fr(g) * fr(a)
        C += s * fr(g) * fr(b)
    bad = []
    for k in range(n):
        dev = abs(ck[k] - fr(coef[k]))
        if dev > fr(err[k]):
            bad.append(('coef', k, coef[k].hex(), err[k].hex(), float(dev)))
        if False:
            maxratio = max(maxratio, float(fr(err[k]) / dev))
    dev = abs(C - fr(const))
    if dev > fr(cerr):
        bad.append(('const', const.hex(), cerr.hex(), float(dev)))
    if bad:
        viol += 1
        if len(examples) < 5:
            examples.append((line.strip(), bad))
print(f"cases {total}, checked {total - nonfinite}, nonfinite skipped {nonfinite}, violations {viol}")
for e in examples:
    print(e)
