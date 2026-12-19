#!/usr/bin/env python3
# Reviewer's own generator of single-row instances for knapsackRow (CUT-08 review).
# Line format (whitespace separated, doubles as 16-hex-digit bit patterns):
#   n rl ru k (col val)*k xl*n xu*n int*n handed(0/1) [lo*n up*n]
import random, struct, sys

def h(x):
    return '%016x' % struct.unpack('<Q', struct.pack('<d', x))[0]

INF = float('inf'); NAN = float('nan')
COEF = [1, 2, 3, 4, 5, 7, 9, 0.1, 0.7, 1/3, 2/3, 0.3, 1e300, 1e-300, 5e-324, 2.2250738585072014e-308,
        1.7976931348623157e308, 1e16, 1e-16, 0.0, -0.0, 123.456, 1e154, 1e-154]
BND = [0, 1, -1, 2, 3, 0.5, -0.5, 1.5, 1e300, -1e300, 1e-300, -1e-300, 5e-324, 1e308, -1e308, 0.1, 1/3, -7, 10]

def rcoef(r):
    t = r.random()
    if t < 0.45:
        v = r.randint(1, 9)
    elif t < 0.7:
        v = r.choice([0.1, 0.7, 1/3, 0.3, 2/3, 1.1, 0.2])
    elif t < 0.8:
        v = r.uniform(0, 10)
    else:
        v = r.choice(COEF)
    if r.random() < 0.45:
        v = -v
    if r.random() < 0.003:
        v = r.choice([INF, -INF, NAN])
    return float(v)

def rcol(r):
    """kind, xl, xu, integer"""
    t = r.random()
    if t < 0.5:
        return 0.0, 1.0, True
    if t < 0.56:
        return r.choice([(0.0, 1.5), (-0.5, 1.0), (0.0, 0.0), (1.0, 1.0), (-0.0, 1.0), (0.0, 0.7)]) + (True,)
    if t < 0.66:
        lo = r.choice([-3, 0, 1, -INF]); up = r.choice([2, 3, 4, INF]); return float(lo), float(up), True
    if t < 0.7:
        return 0.0, 1.0, False  # continuous in [0, 1]
    lo = r.choice(BND + [-INF] * 3); up = r.choice(BND + [INF] * 3)
    if r.random() < 0.15:
        up = lo
    if lo > up:
        lo, up = up, lo
    if r.random() < 0.01:
        if r.random() < 0.5: lo = NAN
        else: up = NAN
    return float(lo), float(up), r.random() < 0.2

def instance(r, tuned):
    n = r.randint(1, 7)
    cols = [rcol(r) for _ in range(n)]
    entries = []
    for j in range(n):
        if r.random() < 0.85:
            entries.append((j, rcoef(r)))
            if r.random() < 0.04:
                entries.append((j, rcoef(r)))  # a repeated column
    if tuned:
        # integer data, capacity near the sum of positive parts
        entries = [(j, float(r.choice([1, 2, 3, 4, 5, 6, -1, -2, -3]) * r.choice([1, 1, 1, 0.1]))) for j in range(n)]
        cols = [(0.0, 1.0, True) if r.random() < 0.8 else (float(r.choice([0, 1, -1])), float(r.choice([1, 2, 5])), False) for _ in range(n)]
    def side():
        t = r.random()
        if t < 0.6: return float(r.randint(-6, 12)) * r.choice([1, 1, 0.1, 1/3])
        if t < 0.8: return r.choice([0.0, -0.0, 1e300, -1e300, 1e-300, 5e-324, 0.1, 0.7, 1e16])
        return r.choice([INF, -INF, NAN]) if r.random() < 0.05 else INF
    a, b = side(), side()
    t = r.random()
    if t < 0.15:
        rl = ru = a
    elif t < 0.4:
        rl, ru = -INF, a
    elif t < 0.55:
        rl, ru = a, INF
    elif t < 0.6:
        rl, ru = -INF, INF
    else:
        rl, ru = min(a, b), max(a, b)
        if a != a or b != b: rl, ru = a, b
    handed = r.random() < 0.3
    lo = [c[0] for c in cols]; up = [c[1] for c in cols]
    if handed:
        lo2, up2 = list(lo), list(up)
        for j in range(n):
            if r.random() < 0.5:
                lo2[j], up2[j] = r.choice([(0.0, 1.0), (0.0, 0.0), (1.0, 1.0), (-1.0, 2.0), (0.5, 0.5), (-INF, INF), (0.0, INF)])
    parts = [str(n), h(rl), h(ru), str(len(entries))]
    for j, v in entries:
        parts += [str(j), h(v)]
    parts += [h(x) for x in lo] + [h(x) for x in up] + ['1' if c[2] else '0' for c in cols]
    parts.append('1' if handed else '0')
    if handed:
        parts += [h(x) for x in lo2] + [h(x) for x in up2]
    return ' '.join(parts)

if __name__ == '__main__':
    seed = int(sys.argv[1]); count = int(sys.argv[2])
    r = random.Random(seed)
    with open(sys.argv[3], 'w') as f:
        for i in range(count):
            f.write(instance(r, tuned=(i % 4 == 3)) + '\n')
