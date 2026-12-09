import sys, random; sys.path.insert(0, '.')
from port import *
inf = INF
R = random.Random(3)
def dec(): return R.choice([-1,1]) * R.randint(1, 999) / R.choice([10, 100, 1000, 1e6, 1e9])
found = 0
for t in range(200000):
    k = R.randint(2, 4)
    a = [dec() for _ in range(k)]; u = [dec() for _ in range(k)]
    rows = [[v] for v in a] + [[-v] for v in a]
    y = u + u
    perm = list(range(2*k)); R.shuffle(perm)
    rows = [rows[p] for p in perm]; y = [y[p] for p in perm]
    lp = LP([0.0], [-inf], [inf], rows, [0.0]*(2*k), [0.0]*(2*k))
    info = []
    r = dualBound(lp, y, info=info)
    if r is None:
        found += 1
        if found <= 3: print("exact d = 0, free column, refused:", [rw[0] for rw in rows], y, info)
print("refused", found, "of 200000")
