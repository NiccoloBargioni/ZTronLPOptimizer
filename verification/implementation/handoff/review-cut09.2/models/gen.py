# Generator of knapsack rows, points and covers for minimalCover (CUT-09.2 review).
import random, math, sys
from fractions import Fraction as F
rnd = random.Random(0x9202)
out = []
def ff(v): return float(v).hex()
def exact(ws): return sum((F(w) for w in ws), F(0))
def up_cap(c):  # a double not below the exact rational c
    try: d = float(c)
    except OverflowError: return math.inf
    return d if F(d) >= c else math.nextafter(d, math.inf)
def weights(kind, n):
    if kind == 'whole': return [float(rnd.randint(1, 20)) for _ in range(n)]
    if kind == 'wholebig': return [float(rnd.randint(2**50, 2**53 - 1)) for _ in range(n)]
    if kind == 'whole2e60': return [float(rnd.randint(1, 2**12) * 2**48 + rnd.randint(0, 64)) for _ in range(n)]
    if kind == 'decimal': return [rnd.choice([0.1, 0.2, 0.3, 0.7, 1.1, 2.2, 3.3]) * rnd.randint(1, 5) for _ in range(n)]
    if kind == 'uniform': return [rnd.uniform(0.01, 10) for _ in range(n)]
    if kind == 'ulp': return [rnd.choice([1.0, 1.0, 2.0**-53, 2.0**-52, 3 * 2.0**-53, 1 + 2.0**-52, 0.5]) for _ in range(n)]
    if kind == 'tiny': return [rnd.choice([5e-324, 1e-310, 1e-300, 2.0**-1074 * rnd.randint(1, 9), 1e-20]) for _ in range(n)]
    if kind == 'huge': return [rnd.choice([1e300, 1.7e308, 2.0**1000, 1e308, 3.0]) for _ in range(n)]
    if kind == 'mixed': return [rnd.choice([1e16, 1.0, 3.0, 1e-16, 0.1, 2.0**53, 1.5]) for _ in range(n)]
    raise ValueError
def point(n, style):
    if style == 'in': return [rnd.choice([0, 1, 0.5, 0.25, rnd.random()]) for _ in range(n)]
    if style == 'out': return [rnd.choice([-1e-9, 1 + 1e-9, 1 + 2.0**-52, -2.0**-60, rnd.random(), 1.0, 0.0]) for _ in range(n)]
    if style == 'ties': return [rnd.choice([0.0, 1.0, 0.5]) for _ in range(n)]
kinds = ['whole', 'wholebig', 'whole2e60', 'decimal', 'uniform', 'ulp', 'tiny', 'huge', 'mixed']
rid = 0
for rep in range(600):
    kind = kinds[rep % len(kinds)]
    n = rnd.randint(1, 12)
    ws = weights(kind, n)
    if not all(math.isfinite(w) and w > 0 for w in ws): continue
    tot = exact(ws)
    # capacity: exact sum of a random subset, at it, or one ulp below/above, or a fraction of total
    mode = rnd.choice(['frac', 'subset', 'subset_down', 'subset_up', 'zero'])
    if mode == 'frac': c = up_cap(tot * F(rnd.randint(1, 99), 100))
    elif mode == 'zero': c = 0.0
    else:
        sub = [w for w in ws if rnd.random() < 0.6] or ws[:1]
        c = up_cap(exact(sub))
        if mode == 'subset_down': c = math.nextafter(c, -math.inf)
        if mode == 'subset_up': c = math.nextafter(c, math.inf)
    if not (math.isfinite(c) and c >= 0) or exact(ws) <= F(c): continue
    cols = list(range(n))
    if n >= 2 and rnd.random() < 0.15:  # a column held twice
        i, j = rnd.sample(range(n), 2); cols[j] = cols[i]
    rnd.shuffle(cols) if rnd.random() < 0.3 else None
    comp = [1 if rnd.random() < 0.3 else 0 for _ in range(n)]
    ncol = max(cols) + 1
    x = point(ncol, rnd.choice(['in', 'out', 'ties']))
    covers = ['G']
    for t in range(3):  # covers of my own making: random subsets in random order that exceed c exactly
        perm = list(range(n)); rnd.shuffle(perm)
        sub = [p for p in perm if rnd.random() < 0.7]
        extra = [p for p in perm if p not in sub]
        while exact([ws[p] for p in sub]) <= F(c) and extra: sub.append(extra.pop())
        if exact([ws[p] for p in sub]) > F(c): covers.append(','.join(map(str, sub)))
    for cv in covers:
        out.append(';'.join([f'r{rid}-{kind}-{mode}', ff(c), ','.join(map(ff, ws)), ','.join(map(str, comp)),
                             ','.join(map(str, cols)), ','.join(map(ff, x)), cv]))
    rid += 1
open(sys.argv[1], 'w').write('\n'.join(out) + '\n')
print(len(out), 'lines', rid, 'rows')
