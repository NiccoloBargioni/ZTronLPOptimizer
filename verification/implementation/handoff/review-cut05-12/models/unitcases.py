"""The direct expectations of the step's tests on single coefficients, evaluated on each mutant of
the compiled copy: which mutants these hand cases kill (the sweep is measured by fuzz.py)."""
import math, struct, subprocess, sys
from fractions import Fraction as Fr
def b(x): return struct.pack('>d', x).hex()
def fb(h): return struct.unpack('>d', bytes.fromhex(h.rjust(16, '0')))[0]
nu = lambda x: math.nextafter(x, math.inf); nd = lambda x: math.nextafter(x, -math.inf)
def qup(x, y):
    q = x / y
    return nu(q) if Fr(q) < Fr(x) / Fr(y) else q
P = 2.0 ** -60
# (kind, a, f0, e, expected): expected a float, 'NIL', 'NOTFINITE', 'SKIP', or ('ge', exact) for the G7 pairs
C = [('i', 1.25, .5, 0, .5), ('i', .75, .5, 0, .5), ('i', .25, .25, 0, 1.0), ('i', -2.25, .5, 0, .5),
     ('c', 2.0, .25, 0, 8.0), ('c', -1.0, .75, 0, 4.0), ('c', -3.0, .5, 0, 6.0),
     ('c', 1.0, .75, 0, nu(1 / .75)), ('i', .25, .75, 0, nu(.25 / .75)), ('c', 1.0, .3, 0, 1 / .3),
     ('i', -nu(.25), .75, 0, 1.0), ('i', -nd(.25), .75, 0, nd(1.0)),
     ('c', 1e308, .01, 0, 'NIL'), ('c', -1e308, .99, 0, 'NIL'),
     ('i', 3.0, .25, P, 2.0 ** -58), ('i', 3.0, .25, 2.0 ** -61 + 2.0 ** -61, 2.0 ** -58), ('c', 0.0, .75, P, 2.0 ** -58),
     ('c', 3.0, .25, 0, 12.0), ('i', 3.0, .25, 0, 'SKIP'), ('c', 0.0, .25, 0, 'SKIP'), ('i', -7.0, .25, 0, 'SKIP'),
     ('i', .5, .875, 0, qup(.5, .875)), ('c', -.25, .875, 0, 2.0), ('c', -.5, .875, P, nu(4.0)),
     ('i', 1.0, .875, 0, 'SKIP'), ('c', 1.0, .875, 0, qup(1, .875)), ('c', 1.0, .375, 0, qup(1, .375)),
     ('i', 3.0, .25, 1e308, 'NOTFINITE'), ('c', 1e308, .25, 0, 'NIL'), ('c', 2.0 ** 1022, .5, 2.0 ** 1022, 'NOTFINITE'),
     ('c', 2.0 ** 1022, .5, 0, 2.0 ** 1023),
     ('c', -1.0, 0.46, 0, ('ge',)), ('i', 0.3, 0.2, 0, ('ge',)),
     ('i', float.fromhex('0x1.f68a626c0fd67p-2'), float.fromhex('0x1.ee6af41a144b1p-2'), 0, ('ge',))]
for z in (0.0, -0.0, 1.0, 3.0, -7.0, 2.0**60, -2.0**60, 2.0**1023, sys.float_info.max):
    for f in (.01, .3, .5, .75, .99): C.append(('i', z, f, 0, 'SKIP'))
for f in (.01, .3, .5, .75, .99):
    for t in (5e-324, -5e-324): C.append(('c', t, f, 0, ('pos',))); C.append(('i', t, f, 0, ('pos',)))
D = [(.25, .75, .25), (.75, .25, .25), (.5, .5, .5), (.46, nd(1 - .46), .46), (2.0 ** -60, nd(1.0), 2.0 ** -60), (.3, 1 - .3, .3)]
def exact(kind, a, f0):
    A, F = Fr(a), Fr(f0)
    if kind == 'c': return A / F if a >= 0 else -A / (1 - F)
    fr = A - math.floor(a); return fr / F if fr <= F else (1 - fr) / (1 - F)
inp = ''.join(f"{k} {b(a)} {b(f)} {b(e)}\n" for k, a, f, e, _ in C) + ''.join(f"d {b(f)}\n" for f, _, _ in D)
for m in sys.argv[1:]:
    out = subprocess.run(['./gomory', m], input=inp, capture_output=True, text=True).stdout.split('\n')
    fails = []
    for (k, a, f, e, want), line in zip(C, out):
        p = line.split(); got = p[0] if p[0] != 'G' else fb(p[1])
        if isinstance(want, tuple):
            ok = (want[0] == 'ge' and isinstance(got, float) and Fr(got) >= exact(k, a, f)) or (want[0] == 'pos' and isinstance(got, float) and got > 0)
        else: ok = got == want and (not isinstance(got, float) or math.copysign(1, got) == math.copysign(1, want))
        if not ok: fails.append((k, a, f, e, got, want))
    for (f, wd, wm), line in zip(D, out[len(C):]):
        d, mm = (fb(t) for t in line.split())
        if (d, mm) != (wd, wm): fails.append(('divisors', f, d, mm, wd, wm))
    print(f"mutant {m}: {len(fails)} hand cases fail", fails[:2])
