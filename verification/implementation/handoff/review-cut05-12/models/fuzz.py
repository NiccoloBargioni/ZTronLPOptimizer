"""Fuzz the compiled copy of gomoryRow's per-term arithmetic against exact fractions.

usage: python3 -I fuzz.py N SEED [MUTANT] [FAMILYSET]
FAMILYSET: 'all' (adversarial + uniform, default) or 'test' (the sweep of the step's test only:
the five families of `everyOperationOfGammaIsRoundedTowardTheWeakerCut`, errors 0 and e).
Prints: counts by status, below-exact cases (the worst), the excess histogram (doubles above the
smallest double that is enough), and checks of F and U.
"""
import math, random, struct, subprocess, sys
from fractions import Fraction as Fr

HERE = __file__.rsplit('/', 1)[0]
N = int(sys.argv[1]); SEED = int(sys.argv[2])
MUT = sys.argv[3] if len(sys.argv) > 3 else '0'
FAM = sys.argv[4] if len(sys.argv) > 4 else 'all'
rng = random.Random(SEED)
MAXD = sys.float_info.max
TINY = 5e-324

def b(x): return struct.pack('>d', x).hex()
def fb(h): return struct.unpack('>d', bytes.fromhex(h.rjust(16, '0')))[0]
def ulp_step(x, k):
    for _ in range(abs(k)):
        x = math.nextafter(x, math.inf if k > 0 else -math.inf)
    return x
def U(lo, hi): return rng.uniform(lo, hi)
def randbits_in(lo, hi):
    # a double with a random mantissa between lo and hi (both positive)
    while True:
        e = rng.randint(math.frexp(lo)[1] - 1, math.frexp(hi)[1])
        m = rng.getrandbits(52) | (1 << 52)
        x = math.ldexp(m, e - 53)
        if lo <= x <= hi: return x

def gen_f0():
    r = rng.random()
    if FAM == 'test':
        return U(0.01, 0.99) if rng.random() < 0.5 else U(0.4, 0.6)
    if r < 0.2: return U(0.01, 0.99)
    if r < 0.3: return U(0.4, 0.6)
    if r < 0.45: return ulp_step(0.5, rng.randint(-64, 64))
    if r < 0.5: return ulp_step(0.01 - 1e-9 if rng.random() < .5 else 0.01, rng.randint(-3, 40))
    if r < 0.55: return ulp_step(0.99 + 1e-9 if rng.random() < .5 else 0.99, rng.randint(-40, 3))
    if r < 0.7: return randbits_in(0.0099999989, 0.9900000011)
    if r < 0.8: return rng.randint(1, 999) / 1000
    if r < 0.85: return ulp_step(rng.choice([0.25, 0.75, 1/3, 2/3, 0.125, 0.875, 0.46, 0.3, 0.2]), rng.randint(-4, 4))
    # outside the shift's range but inside (0, 1): the functions' own contract
    return rng.choice([TINY, 2.0**-1022, 2.0**-60, 2.0**-54, 2.0**-53, 1e-300, 1 - 2.0**-53,
                       1 - 2.0**-52, 1 - 2.0**-50, 2.0**-30, randbits_in(1e-300, 1e-3),
                       1 - randbits_in(2**-53, 1e-3)])

def gen_a(f0):
    if FAM == 'test':
        k = rng.randrange(5)
        return [U(-0.5, 0.5), U(-6, 6), U(0.4, 0.5), U(-1, 1) * 2.0**-40, U(-3, 3) * 2.0**10][k]
    r = rng.random()
    n = rng.choice([0, 0, 1, -1, 2, -2, rng.randint(-1000, 1000), rng.randint(-2**40, 2**40)])
    if r < 0.15: return [U(-0.5, 0.5), U(-6, 6), U(0.4, 0.5), U(-1, 1) * 2.0**-40, U(-3, 3) * 2.0**10][rng.randrange(5)]
    if r < 0.30:  # fraction near f0: the branch boundary of an integer t
        return ulp_step(n + f0 if n >= 0 else (n + f0), rng.randint(-6, 6))
    if r < 0.40:  # a in (-1, 0) with fraction near f0: F = 1 + a rounds
        return ulp_step(f0 - 1, rng.randint(-6, 6))
    if r < 0.50:  # near an integer
        return ulp_step(float(n), rng.randint(-5, 5))
    if r < 0.57:  # tiny negative or positive: F rounds to 1, or a subnormal
        x = math.ldexp(rng.random() + 0.5, -rng.randint(30, 1074))
        return -x if rng.random() < 0.7 else x
    if r < 0.63:  # huge
        base = rng.choice([2.0**52, 2.0**53, 2.0**52 + 0.5, 2.0**51 + 0.25, 1e300, MAXD, 1e16, 2.0**1022])
        x = ulp_step(base, rng.randint(-3, 3)) if base != MAXD else ulp_step(MAXD, -rng.randint(0, 3))
        return -x if rng.random() < .5 else x
    if r < 0.66: return rng.choice([0.0, -0.0])
    if r < 0.72:  # near 0.5, ±(1 − f0), ±f0
        return ulp_step(rng.choice([0.5, -0.5, 1 - f0, f0 - 1, f0, -f0, 0.25, -0.75]), rng.randint(-4, 4))
    if r < 0.80:  # the fraction of a just below 0.5 with a < 0 and f0 near 0.5
        return ulp_step(-0.5 - n if n >= 0 else -0.5, rng.randint(-4, 4))
    # random finite bit pattern of moderate size
    x = randbits_in(2.0**-80, 2.0**60)
    return -x if rng.random() < .5 else x

def gen_e():
    if FAM == 'test':
        return 0.0 if rng.random() < 0.5 else U(0.5, 1) * (2.0**-20 if rng.random() < 1/3 else 2.0**-60)
    r = rng.random()
    if r < 0.35: return 0.0
    if r < 0.40: return math.ldexp(rng.random(), -1074 + rng.randint(0, 60))
    if r < 0.60: return U(0.5, 1) * 2.0**-60
    if r < 0.75: return U(0.5, 1) * 2.0**-20
    if r < 0.85: return randbits_in(2.0**-100, 1.0)
    if r < 0.92: return randbits_in(1.0, 1e10)
    return rng.choice([1e300, MAXD, 1e306, 2.0**1020, randbits_in(1e300, MAXD)])

cases = []
for _ in range(N):
    f0 = gen_f0(); a = gen_a(f0); e = gen_e()
    kind = 'i' if rng.random() < 0.5 else 'c'
    cases.append((kind, a, f0, e))
inp = ''.join(f"{k} {b(a)} {b(f0)} {b(e)}\n" for k, a, f0, e in cases)
res = subprocess.run([HERE + '/gomory', MUT], input=inp, capture_output=True, text=True).stdout.split('\n')

def floorF(x): return Fr(math.floor(x))
def gamma_exact(kind, a, f0):
    A, F0 = Fr(a), Fr(f0)
    if kind == 'c':
        return A / F0 if a >= 0 else -A / (1 - F0)
    fr = A - floorF(a)
    return fr / F0 if fr <= F0 else (1 - fr) / (1 - F0)

def smallest_double_at_least(q):
    if q > Fr(MAXD): return math.inf
    d = float(q)
    if Fr(d) < q: d = math.nextafter(d, math.inf)
    return d
def steps_between(lo, hi):  # both >= 0 finite doubles
    return struct.unpack('>q', struct.pack('>d', hi))[0] - struct.unpack('>q', struct.pack('>d', lo))[0]

stat = {}; below = []; excess = {}; badF = badU = 0; skip_bad = 0; nil_suspect = []; worst_ratio = (Fr(0), None); exr = {True: {}, False: {}}
for (kind, a, f0, e), line in zip(cases, res):
    p = line.split()
    stat[p[0]] = stat.get(p[0], 0) + 1
    F0 = Fr(f0); mu = min(F0, 1 - F0)
    g_ex = gamma_exact(kind, a, f0)
    need = g_ex + Fr(e) / mu
    if p[0] == 'G':
        G = fb(p[1]); F = fb(p[4]); Uv = fb(p[5])
        if Fr(G) < need:
            below.append((float((need - Fr(G)) / need), kind, a.hex(), f0.hex(), e.hex(), G.hex()))
        else:
            sd = smallest_double_at_least(need)
            k = steps_between(sd, G) if G != 0 else 0
            excess[k] = excess.get(k, 0) + 1
            inr = 0.0099999989 <= f0 <= 0.9900000011
            exr[inr][k] = exr[inr].get(k, 0) + 1
            if need > 0 and inr and G >= 2.0**-1000:
                ratio = (Fr(G) - need) / need
                if ratio > worst_ratio[0]: worst_ratio = (ratio, (kind, a.hex(), f0.hex(), e.hex(), G.hex(), k))
        if kind == 'i' and MUT in ('0',):
            A = Fr(a)
            if not math.isnan(F) and Fr(F) < A - floorF(a): badF += 1
            if not math.isnan(Uv) and Fr(Uv) < Fr(math.ceil(a)) - A: badU += 1
    elif p[0] == 'SKIP':
        if not (g_ex == 0 and e == 0): skip_bad += 1; below.append(('SKIP', kind, a.hex(), f0.hex(), e.hex()))
    else:  # NIL or NOTFINITE: legitimate when the exact coefficient is above the largest double
        if math.isfinite(a) and need <= Fr(MAXD):
            nil_suspect.append((p[0], kind, a.hex(), f0.hex(), e.hex(), float(need)))

print('mutant', MUT, 'family', FAM, 'cases', N, 'status', stat)
print('below exact:', len(below))
for x in sorted(below, key=lambda t: -t[0] if isinstance(t[0], float) else 0)[:5]: print('  ', x)
print('excess histogram', dict(sorted(excess.items())))
print('excess, f0 in the shift range', dict(sorted(exr[True].items())), ' outside', dict(sorted(exr[False].items())))
print('worst relative excess (f0 in range)', float(worst_ratio[0]), worst_ratio[1])
print('F below exact fract:', badF, ' U below exact ceil-a:', badU, ' bad skips:', skip_bad)
print('refused although the exact coefficient is a double:', len(nil_suspect), nil_suspect[:3])
