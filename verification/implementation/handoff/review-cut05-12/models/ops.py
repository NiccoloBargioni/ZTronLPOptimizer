"""quotientUpward, sumUpward and divisors(of:) of the compiled copy against exact fractions."""
import math, random, struct, subprocess, sys
from fractions import Fraction as Fr
rng = random.Random(int(sys.argv[2])); N = int(sys.argv[1])
MAXD = sys.float_info.max
def b(x): return struct.pack('>d', x).hex()
def fb(h): return struct.unpack('>d', bytes.fromhex(h.rjust(16, '0')))[0]
def rnd(lo_e, hi_e):
    return math.ldexp(rng.getrandbits(52) | (1 << 52), rng.randint(lo_e, hi_e) - 52)
def sub(): return math.ldexp(rng.getrandbits(rng.randint(1, 52)), -1074)
def step(x, k):
    for _ in range(abs(k)): x = math.nextafter(x, math.inf if k > 0 else -math.inf)
    return x
lines = []; meta = []
for _ in range(N):
    r = rng.random()
    # quotients: x >= 0, y > 0
    if r < 0.1: x, y = sub(), rnd(-5, 5)                      # subnormal results
    elif r < 0.2: x, y = rnd(-1022, -900), rnd(0, 120)        # results near / below 2^-968
    elif r < 0.3: x, y = rnd(1000, 1023), rnd(-60, 0)         # near overflow
    elif r < 0.35: x, y = step(MAXD, -rng.randint(0, 5)), step(1.0, -rng.randint(0, 5))
    elif r < 0.4: x, y = rng.choice([0.0, -0.0]), rnd(-1074 if False else -1022, 1023)
    elif r < 0.5: x, y = rnd(-1074 + 52, -1000), rnd(-1022, -1000)
    else: x, y = rnd(-80, 80), rnd(-10, 1)
    lines.append(f"q {b(x)} {b(y)}"); meta.append(('q', x, y))
    # sums of either sign
    r = rng.random()
    if r < 0.3: x, y = rnd(-60, 60), -rnd(-60, 60)
    elif r < 0.5: x, y = rng.choice([1.0, 2.0**52, 2.0**53, -1.0]), rnd(-120, 2) * rng.choice([1, -1])
    elif r < 0.6: x, y = sub() * rng.choice([1, -1]), sub() * rng.choice([1, -1])
    elif r < 0.7: x, y = step(MAXD, -rng.randint(0, 3)), rnd(960, 975)
    else: x, y = rnd(-1022, 1000) * rng.choice([1, -1]), rnd(-1022, 1000) * rng.choice([1, -1])
    lines.append(f"s {b(x)} {b(y)}"); meta.append(('s', x, y))
# divisors: every family of f0 in (0, 1)
fs = [5e-324, 2.0**-1022, 2.0**-54, 2.0**-53, 2.0**-52, 1 - 2.0**-53, 1 - 2.0**-52, 0.5, 0.25, 0.75]
for c in [0.01, 0.01 - 1e-9, 0.5, 0.99, 0.99 + 1e-9, 1 - 2.0**-53, 2.0**-54, 0.46, 0.3]:
    for k in range(-200, 201): fs.append(step(c, k))
for _ in range(N): fs.append(rng.uniform(0, 1))
for _ in range(N // 4): fs.append(math.ldexp(rng.getrandbits(52) | (1 << 52), -53 - rng.randint(0, 1100)))
fs = [f for f in fs if 0 < f < 1]
for f in fs: lines.append(f"d {b(f)}"); meta.append(('d', f, None))
out = subprocess.run([__file__.rsplit('/',1)[0] + '/gomory', '0'], input='\n'.join(lines) + '\n', capture_output=True, text=True).stdout.split('\n')
bad = {'q': [], 's': [], 'd': []}; cnt = {'q': 0, 's': 0, 'd': 0}; dexact_not_min = 0; Dsteps = {}
for (k, x, y), line in zip(meta, out):
    cnt[k] += 1
    if k == 'q':
        q = fb(line)
        if math.isinf(q):
            if Fr(x) / Fr(y) <= Fr(MAXD): bad['q'].append(('overflow although exact fits', x.hex(), y.hex()))
            continue
        if Fr(q) < Fr(x) / Fr(y): bad['q'].append((x.hex(), y.hex(), q.hex()))
        if x == 0 and not (q == 0): bad['q'].append(('zero', x, y, q))
        if x != 0 and q == 0: bad['q'].append(('nonzero to 0', x.hex(), y.hex()))
    elif k == 's':
        s = fb(line)
        if math.isinf(s) or math.isnan(s):
            if Fr(x) + Fr(y) <= Fr(MAXD): bad['s'].append(('inf', x.hex(), y.hex()))
            continue
        if Fr(s) < Fr(x) + Fr(y): bad['s'].append((x.hex(), y.hex(), s.hex()))
    else:
        D, Mv = (fb(t) for t in line.split())
        ex = 1 - Fr(x)
        if not (0 < D and Fr(D) <= ex): bad['d'].append(('D', x.hex(), D.hex()))
        if not (0 < Mv and Fr(Mv) <= min(Fr(x), ex)): bad['d'].append(('M', x.hex(), Mv.hex()))
        if Fr(Mv) != min(Fr(x), ex): dexact_not_min += 1
        if Mv != min(x, 1 - x): bad['d'].append(('M differs from nearest min', x.hex()))
        near = 1 - x
        st = struct.unpack('>q', struct.pack('>d', near))[0] - struct.unpack('>q', struct.pack('>d', D))[0]
        Dsteps[st] = Dsteps.get(st, 0) + 1
print(cnt)
for k in bad: print(k, len(bad[k]), bad[k][:4])
print('M not the exact min:', dexact_not_min, '  D below the nearest difference by (doubles):', Dsteps)
