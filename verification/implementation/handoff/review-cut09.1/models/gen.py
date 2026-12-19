# My own generator of knapsack rows and points for greedyCover / sumDownward (CUT-09.1 review).
import random, math, sys
from fractions import Fraction as F
R = random.Random(int(sys.argv[2]) if len(sys.argv) > 2 else 9091)
N = int(sys.argv[1]) if len(sys.argv) > 1 else 20000
u = 2.0**-52
MAX = sys.float_info.max
SUB = 2.0**-1074
def wclass(c):
    if c == 0: return float(R.randint(1, 30))
    if c == 1: return R.randint(1, 99) / 10
    if c == 2: return R.randint(1, 30) / 3
    if c == 3: return R.choice([1.0, 1 + u, 1 + 2*u, u/2, u, 3*u/2, u/4, 2.0, 0.5, 0.5 + u/2])
    if c == 4: return R.choice([MAX, MAX/2, MAX/3, 1e308, 8e307, math.nextafter(MAX, 0)])
    if c == 5: return R.choice([1e-300, 3e-310, SUB, 2*SUB, 5*SUB, 2.0**-1022, 1e-320])
    if c == 6: return R.random() * 10 ** R.randint(-5, 5)
    if c == 7: return R.randint(1, 99) / 100
def down(q):  # largest double <= q (finite q)
    d = float(q)
    if F(d) > q: d = math.nextafter(d, -math.inf)
    return d
def up(q):
    d = float(q) if abs(q) < F(MAX) else (MAX if q > 0 else -MAX)
    if F(d) < q: d = math.nextafter(d, math.inf)
    return d
def capclass(ws, c):
    n = len(ws)
    sub = [w for w in ws if R.random() < 0.6] or ws[:1]
    tot = sum(F(w) for w in ws if math.isfinite(w))
    s = sum(F(w) for w in sub if math.isfinite(w))
    if c == 0: return 0.0
    if c == 1:
        if s >= F(MAX): return MAX
        d = float(s) ; k = R.randint(-3, 3)
        for _ in range(abs(k)): d = math.nextafter(d, math.inf if k > 0 else -math.inf)
        return max(d, 0.0)
    if c == 2:  # at the edge of the total
        if tot >= F(MAX): return MAX
        base = R.choice([down(tot), up(tot), float(tot)])
        k = R.randint(-4, 2)
        for _ in range(abs(k)): base = math.nextafter(base, math.inf if k > 0 else -math.inf)
        return max(base, 0.0)
    if c == 3: return R.randint(0, 60) / 10
    if c == 4: return R.random() * float(min(tot, F(MAX)))
    if c == 5: return float(R.randint(0, 50))
def xval(comp):
    c = R.randint(0, 9)
    if c <= 2: return 0.0 if R.random() < .5 else 1.0
    if c <= 5: return R.random()
    if c == 6: return 1 + R.choice([2**-20, 1e-9, u, 1e-6])
    if c == 7: return -R.choice([2**-20, 1e-9, SUB, 1e-6, 0.0])
    if c == 8: return R.randint(0, 10) / 10
    return R.choice([1/3, 2/3, 0.5, 1 - u/2, u/2])
out = open(sys.argv[3] if len(sys.argv) > 3 else 'instances.txt', 'w')
for t in range(N):
    n = R.randint(1, 8)
    mode = R.randint(0, 9)
    if mode < 7:
        cls = R.choice([0, 1, 2, 3, 7]) if R.random() < .7 else R.randint(0, 7)
        ws = [wclass(cls if R.random() < .8 else R.randint(0, 7)) for _ in range(n)]
    else:
        ws = [wclass(R.randint(0, 7)) for _ in range(n)]
    cap = capclass(ws, R.randint(0, 5))
    ncol = max(1, n - (R.randint(0, 2) if R.random() < .2 else 0))
    cols = list(range(ncol)); R.shuffle(cols)
    columns = [cols[i % ncol] if i < ncol else R.randrange(ncol) for i in range(n)]
    comp = [R.random() < .35 for _ in range(n)]
    x = [xval(False) for _ in range(ncol)]
    items = ' '.join(f'{c},{w.hex()},{int(b)}' for c, w, b in zip(columns, ws, comp))
    out.write(f'{cap.hex()};{items};{" ".join(v.hex() for v in x)}\n')
