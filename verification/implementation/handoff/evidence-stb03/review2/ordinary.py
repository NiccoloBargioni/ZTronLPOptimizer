import sys, random; sys.path.insert(0, '.')
from port import *
R = random.Random(7)
def dec(): return R.choice([-1,1]) * R.randint(1, 999) / R.choice([10, 100, 1000])
stats = {"cols":0, "slack>0":0, "uncertain":0, "uncertain&exact0":0, "exact0":0}
for trial in range(4000):
    m = R.randint(1, 30)
    k = R.randint(1, min(m, 12))
    rowsidx = R.sample(range(m), k)
    a = {i: dec() for i in rowsidx}
    y = [dec() if R.random() < 0.8 else 0.0 for _ in range(m)]
    for mode in ("naive", "fma-free exact-round", "integer"):
        if mode == "integer":
            aa = {i: float(R.randint(-9, 9) or 1) for i in rowsidx}; yy = [float(R.randint(-9, 9)) for _ in range(m)]
        else:
            aa, yy = a, y
        if mode == "naive":
            s = 0.0
            for i in rowsidx: s += aa[i] * yy[i]
            c = s
        else:
            c = float(sum((F(aa[i]) * F(yy[i]) for i in rowsidx), F(0)))
        d = NS(); d.add(c)
        for i in rowsidx: d.addp(-aa[i], yy[i])
        ex = d.exact()
        stats["cols"] += 1
        if d.slack > 0: stats["slack>0"] += 1
        unc = d.slack > 0 and not (abs(d.value) > d.slack)
        if unc: stats["uncertain"] += 1
        if ex == 0: stats["exact0"] += 1
        if unc and ex == 0: stats["uncertain&exact0"] += 1
print(stats)
