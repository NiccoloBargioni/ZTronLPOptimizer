import sys, math, random
sys.path.insert(0, sys.argv[1])
import importlib.util
spec = importlib.util.spec_from_file_location("m", sys.argv[1] + "/aggregate-model.py")
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
_f = m.fma
def safe_fma(x, y, z):
    if not (math.isfinite(x) and math.isfinite(y) and math.isfinite(z)): return x * y + z
    v = F(x) * F(y) + F(z)
    try: return float(v)
    except OverflowError: return INF if v > 0 else -INF
m.fma = safe_fma
from fractions import Fraction as F
INF = math.inf
rng = random.Random(7)
def num():
    k = rng.random()
    if k < 0.2: return rng.choice([1.0, 0.1, 1/3, 3.0, 0.7]) * rng.choice([1, -1])
    if k < 0.4: return rng.uniform(-1, 1) * 2.0 ** rng.randint(-1074, -900)
    if k < 0.55: return rng.uniform(-1, 1) * 2.0 ** rng.randint(900, 1023)
    if k < 0.7: return rng.uniform(-1, 1) * 2.0 ** rng.randint(-60, 60)
    return rng.uniform(-10, 10)
def bnd():
    k = rng.randint(0, 7)
    if k == 0: return (-INF, INF)
    if k == 1: v = rng.uniform(0.1, 5); return (v, INF)           # positive lower
    if k == 2: v = rng.uniform(-5, -0.1); return (-INF, v)        # negative upper
    if k == 3: v = rng.uniform(0.1, 5); return (v, v + rng.uniform(0, 3))
    if k == 4: v = rng.uniform(-5, -0.1); return (v - rng.uniform(0, 3), v)
    if k == 5: return (-rng.uniform(0, 1e300), rng.uniform(0, 1e300))
    if k == 6: return (0.0, INF)
    return (-INF, rng.uniform(-3, 3))
made = bad = refused = 0
for it in range(int(sys.argv[2])):
    n = rng.randint(2, 6)
    xl, xu = zip(*(bnd() for _ in range(n))); xl, xu = list(xl), list(xu)
    c = rng.randrange(n)
    a = {j: num() for j in range(n) if j == c or rng.random() < 0.6}
    r = {j: num() for j in range(n) if j == c or rng.random() < 0.6}
    a = {j: v for j, v in a.items() if v != 0}; r = {j: v for j, v in r.items() if v != 0}
    if c not in a: a[c] = 1.0
    if c not in r: r[c] = -1.0
    if (a[c] > 0) == (r[c] > 0): r = {j: -v for j, v in r.items()}
    b, rho = num(), num()
    k = rng.random()
    if k < 0.5: lam = m.multiplier(a[c], r[c], xl[c], xu[c])
    elif k < 0.75: lam = abs(a[c]) / abs(r[c])
    else: lam = abs(num())
    if not (lam > 0 and math.isfinite(lam)): continue
    res = m.aggregate((a, b), (r, rho), lam, c, xl, xu)
    if res is None: refused += 1; continue
    made += 1
    if not m.check((a, b), (r, rho), lam, c, xl, xu, res):
        bad += 1
        if bad < 4: print("BAD", a, r, b, rho, lam, c, xl, xu, res)
print(made, refused, bad)
