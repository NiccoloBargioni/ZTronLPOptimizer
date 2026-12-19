"""Targeted search for the largest excess (doubles above the smallest sufficient double):
integer t, high branch with a in (f0, 0.5) so that U rounds, f0 < 0.5 so that D rounds,
an error whose raise rounds and whose sum with Q rounds."""
import math, random, struct, subprocess, sys
from fractions import Fraction as Fr
rng = random.Random(int(sys.argv[2])); N = int(sys.argv[1])
def b(x): return struct.pack('>d', x).hex()
def fb(h): return struct.unpack('>d', bytes.fromhex(h.rjust(16, '0')))[0]
cases = []
for _ in range(N):
    f0 = rng.uniform(0.01, 0.4999999)
    k = rng.random()
    if k < 0.5:
        a = rng.uniform(f0, 0.5); kind = 'i'
    else:
        a = -rng.uniform(1e-3, 50); kind = 'c'
    # an error of about the size of a few ulps of the coefficient: the raise and sum both round
    g = (1 - a) / (1 - f0) if kind == 'i' else -a / (1 - f0)
    e = g * min(f0, 1 - f0) * 2.0**-rng.randint(50, 56) * rng.uniform(1, 2)
    cases.append((kind, a, f0, e))
inp = ''.join(f"{k} {b(a)} {b(f0)} {b(e)}\n" for k, a, f0, e in cases)
res = subprocess.run([__file__.rsplit('/',1)[0] + '/gomory', '0'], input=inp, capture_output=True, text=True).stdout.split('\n')
hist = {}; below = 0; worst = None
for (kind, a, f0, e), line in zip(cases, res):
    p = line.split(); G = fb(p[1]); A, F0 = Fr(a), Fr(f0); mu = min(F0, 1 - F0)
    if kind == 'c': g = -A / (1 - F0)
    else:
        fr = A - math.floor(a); g = fr / F0 if fr <= F0 else (1 - fr) / (1 - F0)
    need = g + Fr(e) / mu
    if Fr(G) < need: below += 1; continue
    d = float(need)
    if Fr(d) < need: d = math.nextafter(d, math.inf)
    k = struct.unpack('>q', struct.pack('>d', G))[0] - struct.unpack('>q', struct.pack('>d', d))[0]
    hist[k] = hist.get(k, 0) + 1
    if worst is None or k > worst[0]: worst = (k, kind, a.hex(), f0.hex(), e.hex(), G.hex())
print('below', below, 'hist', dict(sorted(hist.items())), 'worst', worst)
