import random, math, subprocess, sys
from fractions import Fraction as F
rng = random.Random(7)
def nd(v): return math.nextafter(v, -math.inf)
def sf(q):
    try: return float(q)
    except OverflowError: return math.inf if q > 0 else -math.inf
def rv(kind):
    s = rng.choice([-1,1])
    if kind == 0: return s*rng.uniform(0, 100)
    if kind == 1: return s*10.0**rng.uniform(-320, 308)
    if kind == 2: return s*2.0**rng.randint(-1074, 1023)
    if kind == 3: return float(s*rng.randint(0, 2**20))
    if kind == 4: return s*rng.choice([0.0, 1.0, 1e-9, 10.0, 1e13, 1e-13, 5e-324, 1.7976931348623157e308, 2.0**-918, nd(2.0**-918), 2.0**-1022])
    return s*(2.0**rng.randint(-1100, 1000))*rng.uniform(1,2)
cases = []
for _ in range(int(sys.argv[1])):
    L = rv(rng.randrange(6)); a = rv(rng.randrange(6)); b = rv(rng.randrange(6))
    if not (math.isfinite(a) and math.isfinite(b)): continue
    cases.append((L, a, b))
# targeted: lower ~ a*b (cancellation), product near exactProductFloor
for _ in range(int(sys.argv[1])//4):
    a = rv(5); b = rv(5)
    if not math.isfinite(a*b) or a*b == 0: continue
    L = a*b * rng.choice([1, 1+2**-52, 1-2**-53, 2, 0.5, -1])
    if math.isfinite(L): cases.append((L, a, b))
out = subprocess.run(["./lbx"], input="\n".join(f"{L!r} {a!r} {b!r}" for L,a,b in cases)+"\n", capture_output=True, text=True, check=True).stdout.split()
inv = needless = exact = other = 0; ex=[]
for (L,a,b), o in zip(cases, out):
    r = float(o)
    e = F(L) - F(a)*F(b)
    if r != -math.inf and (math.isnan(r) or F(r) > e if math.isfinite(r) else r == math.inf):
        inv += 1; ex.append((L,a,b,o)); continue
    c = sf(e)
    best = c if (math.isfinite(c) and F(c) <= e) else (nd(c) if math.isfinite(c) else (1.7976931348623157e308 if c == math.inf else -math.inf))
    if r == best: exact += 1
    elif math.isfinite(best) and r == nd(best): needless += 1
    else: other += 1; ex.append(("other",L,a,b,o,best))
print(len(cases), "invalid", inv, "best", exact, "one below best", needless, "other", other)
for e in ex[:8]: print(e)
