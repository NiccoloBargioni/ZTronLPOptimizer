import sys, random; sys.path.insert(0, '.')
from port import *
inf = INF
R = random.Random(int(sys.argv[1]) if len(sys.argv) > 1 else 1)

def rdy(lo, hi):
    # dyadic-ish double with random exponent and random mantissa bits
    e = R.randint(lo, hi)
    kind = R.random()
    if kind < 0.3: m = 1.0
    elif kind < 0.6: m = 1 + R.randint(0, 7) / 8
    else: m = 1 + R.random()
    return R.choice([-1, 1]) * m * 2.0**e

def gen():
    m = R.randint(1, 8)
    n = 1
    lo, hi = R.choice([(-60, 60), (-120, 60), (-1100, -900), (-10, 10), (-560, -440)])
    rows = [[rdy(lo, hi) if R.random() < 0.8 else 0.0] for _ in range(m)]
    y = [rdy(lo, hi) if R.random() < 0.9 else 0.0 for _ in range(m)]
    # make c nearly cancel: c = some partial/rounded combination
    terms = [F(rows[i][0]) * F(y[i]) for i in range(m)]
    mode = R.random()
    if mode < 0.4:
        c = float(sum(terms, F(0)))                          # correctly rounded sum: |d| tiny
    elif mode < 0.7:
        s = 0.0
        for i in range(m): s += rows[i][0] * y[i]           # naive
        c = s
    else:
        c = float(sum(terms, F(0))) + rdy(lo - 60, lo)        # plus a nudge
    rl = [-1.0] * m; ru = [1.0] * m
    side = R.choice(["free", "lo", "hi", "both"])
    W = 2.0**R.randint(0, 60)
    xl = [-W if side in ("lo", "both") else -inf]
    xu = [W if side in ("hi", "both") else inf]
    return LP([c], xl, xu, rows, rl, ru), y

cnt = {}
ex_shown = 0
for t in range(200000):
    lp, y = gen()
    info = []
    r = dualBound(lp, y, info=info)
    ex = exact_bound(lp, y)
    if r is None and ex is not None:
        j, s, l, sl, rc, exd = info[0]
        fl = any(yy != 0 and abs(v*yy) < FLOOR for (i,v) in lp.cols[0] for yy in [y[i]])
        key = ("floor" if fl else "lost", "exact d==0" if exd == 0 else "d!=0")
        cnt[key] = cnt.get(key, 0) + 1
        if ex_shown < 4 and key[0] == "lost":
            ex_shown += 1; print(lp.c, lp.cols, lp.xl, lp.xu, y, info)
print(cnt)
