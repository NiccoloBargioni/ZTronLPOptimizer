"""Smallest hand cases (decimal literals) that kill mutants 3 (U/D to nearest), 5 (U to nearest)
and 7 (the raise to nearest): the mutant's coefficient is below the exact γ + e/μ, the code's is not."""
import math, struct, subprocess
from fractions import Fraction as Fr
def b(x): return struct.pack('>d', x).hex()
def fb(h): return struct.unpack('>d', bytes.fromhex(h.rjust(16, '0')))[0]
def need(k, a, f0, e):
    A, F = Fr(a), Fr(f0); mu = min(F, 1 - F)
    if k == 'c': g = A / F if a >= 0 else -A / (1 - F)
    else:
        fr = A - math.floor(a); g = fr / F if fr <= F else (1 - fr) / (1 - F)
    return g + Fr(e) / mu
def run(m, cases):
    inp = ''.join(f"{k} {b(a)} {b(f)} {b(e)}\n" for k, a, f, e in cases)
    return [l.split() for l in subprocess.run(['./gomory', str(m)], input=inp, capture_output=True, text=True).stdout.split('\n')[:len(cases)]]
found = {}
# integer t, a in (f0, 0.5), decimals with three digits, no error: mutants 3 and 5
cases = [('i', a / 1000, f / 100, 0.0) for f in range(1, 50) for a in range(f * 10 + 1, 500)]
cases += [('i', a / 100, f / 100, 0.0) for f in range(1, 99) for a in range(1, 100) if a / 100 > f / 100]
for m in (3, 5):
    for c, r in zip(cases, run(m, cases)):
        if r[0] == 'G' and Fr(fb(r[1])) < need(*c):
            found[m] = (c, fb(r[1]).hex()); break
# mutant 7: continuous a = 0 (γ = 0) or integer a = 3, error e, f0 decimal: raise alone
cases = [('c', 0.0, f / 100, k * 2.0 ** -60) for f in range(1, 100) for k in range(1, 40)]
cases += [('c', 1.0, f / 100, k * 2.0 ** -60) for f in range(1, 100) for k in range(1, 40)]
for c, r in zip(cases, run(7, cases)):
    if r[0] == 'G' and Fr(fb(r[1])) < need(*c):
        found[7] = (c, fb(r[1]).hex()); break
for m, (c, g) in found.items():
    code = run(0, [c])[0]
    k, a, f, e = c
    print(f"mutant {m}: {k} a={a!r} ({a.hex()}) f0={f!r} ({f.hex()}) e={e!r} ({e.hex()}): mutant {g}, code {fb(code[1]).hex()}, "
          f"smallest sufficient double ~ {float(need(*c)).hex()} (exact need {float(need(*c))!r})")
