import random, struct, subprocess, sys, math
from fractions import Fraction as F

def h(x): return format(struct.unpack('<Q', struct.pack('<d', x))[0], 'x')
def d(s): return struct.unpack('<d', struct.pack('<Q', int(s, 16)))[0]
INF = math.inf

def colinf(cp, ch, E, l, u):
    """inf over x in [l,u], c~ in [ch-E, ch+E] of (cp - c~) x; None for -inf."""
    ds = [F(cp) - (F(ch) - F(E)), F(cp) - (F(ch) + F(E))]
    vals = []
    for dd in ds:
        if dd == 0: vals.append(F(0)); continue
        if dd > 0:
            if l == -INF: return None
            vals.append(dd * F(l))
        else:
            if u == INF: return None
            vals.append(dd * F(u))
    return min(vals)

rng = random.Random(int(sys.argv[1]) if len(sys.argv) > 1 else 1)
mags = [0.0, 5e-324, 2.0**-1074 * 3, 2.0**-1000, 1e-300, 2.0**-968, 1e-200, 2.0**-60, 1e-16, 2.0**-55, 1e-9, 0.1, 0.25, 0.5, 1.0, 3.0, 1e3, 1e9, 1e15, 2.0**53, 1e20, 1e100, 1e300, 2.0**1021, 1.7e308]

def rnum(scale_list=mags):
    r = rng.random()
    if r < 0.3:
        m = rng.choice(scale_list)
    elif r < 0.6:
        m = rng.choice(scale_list) * rng.uniform(0.5, 2)
    else:
        m = 10 ** rng.uniform(-20, 20)
    if m == INF or math.isnan(m): m = 1.0
    return m * rng.choice([1, -1])

def rerr(c):
    r = rng.random()
    if r < 0.25: return 0.0
    if r < 0.45: return abs(c) * 2.0**-rng.randint(50, 56)
    if r < 0.55: return rng.choice([5e-324, 2.0**-1074 * 7, 1e-300, 2.0**-1000])
    if r < 0.65: return rng.choice([1e10, 1e100, 1e300])
    return abs(rnum())

def rbounds():
    r = rng.random()
    a, b = rnum(), rnum()
    l, u = min(a, b), max(a, b)
    if r < 0.15: return (l, INF)
    if r < 0.3: return (-INF, u)
    if r < 0.33: return (-INF, INF)
    if r < 0.4: return (0.0, abs(u))
    if r < 0.45: return (-0.0, 0.0)
    if r < 0.5: return (l, l)
    return (l, u)

def rx(l, u):
    lo = l if l != -INF else (u - 1e6 if u != INF else -1e6)
    hi = u if u != INF else (lo + 1e6)
    r = rng.random()
    if r < 0.3: return lo
    if r < 0.6: return hi
    v = rng.uniform(lo, hi) if math.isfinite(hi - lo) else lo
    return min(max(v, lo), hi)

cases = []
N = int(sys.argv[2]) if len(sys.argv) > 2 else 20000
for _ in range(N):
    n = rng.randint(1, 4)
    C = rnum() if rng.random() < 0.8 else rng.choice([-1.0, -1.0 + 2**-53, -(1 + 2**-52), 1e308, -1e308, -1.7e308])
    EC = 0.0 if rng.random() < 0.4 else abs(rnum())
    rel = rng.choice([0.0, 0.0, abs(rnum()), rng.random(), 1e-9, 2.0**-60])
    cols = []
    for k in range(n):
        c = rnum() if rng.random() < 0.85 else 0.0
        E = rerr(c)
        l, u = rbounds()
        x = rx(l, u)
        cols.append((c, E, l, u, x))
    cases.append((n, C, EC, rel, cols))

inp = []
for (n, C, EC, rel, cols) in cases:
    s = f"{n} {h(C)} {h(EC)} {h(rel)} {h(0.0)}"
    for (c, E, l, u, x) in cols: s += f" {h(c)} {h(E)} {h(l)} {h(u)} {h(x)}"
    inp.append(s)
out = subprocess.run(['./seam'], input='\n'.join(inp) + '\n', capture_output=True, text=True).stdout.splitlines()
assert len(out) == len(cases)
stats = dict(OK=0, NF=0, UB=0, cleaned=0, nil=0, bad_w=0, bad_c=0, ub_wrong=0)
bad = []
for case, line in zip(cases, out):
    n, C, EC, rel, cols = case
    f = line.split()
    if f[0] == 'NF': stats['NF'] += 1; continue
    if f[0] == 'UB':
        stats['UB'] += 1
        k = int(f[1]); c, E, l, u, x = cols[k]
        if not (E > 0 and l == -INF and u == INF): stats['ub_wrong'] += 1; bad.append(('ub', case, line))
        continue
    stats['OK'] += 1
    lower = F(d(f[1])); m = int(f[2])
    cp = {}
    for t in range(m): cp[int(f[3 + 2*t])] = d(f[4 + 2*t])
    L0 = 1 - F(rel) + F(C) - F(EC)
    tot = F(0); unb = False
    for k, (c, E, l, u, x) in enumerate(cols):
        v = colinf(cp.get(k, 0.0), c, E, l, u)
        if v is None: unb = True; break
        tot += v
    if unb or tot < lower - L0:
        stats['bad_w'] += 1; bad.append(('weak', case, line, None if unb else float(tot - (lower - L0)))); continue
    rest = f[3 + 2*m:]
    assert rest[0] == '|'
    if rest[1] == 'NIL': stats['nil'] += 1; continue
    stats['cleaned'] += 1
    low2 = F(d(rest[1])); m2 = int(rest[2]); cp2 = {}
    for t in range(m2): cp2[int(rest[3 + 2*t])] = d(rest[4 + 2*t])
    tot = F(0); unb = False
    for k, (c, E, l, u, x) in enumerate(cols):
        v = colinf(cp2.get(k, 0.0), c, E, l, u)
        if v is None: unb = True; break
        tot += v
    if unb or tot < low2 - L0:
        stats['bad_c'] += 1; bad.append(('clean', case, line, None if unb else float(tot - (low2 - L0))))
print(stats)
for b in bad[:8]: print(b)
