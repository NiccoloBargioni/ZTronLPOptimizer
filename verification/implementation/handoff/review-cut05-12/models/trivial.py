"""D: for δ < M (doubles), quotientUpward(δ, M) < 1, and 1 − that quotient (as CUT-06.4 might take it)."""
import math, random, struct, subprocess, sys
from fractions import Fraction as Fr
rng = random.Random(5)
def b(x): return struct.pack('>d', x).hex()
def fb(h): return struct.unpack('>d', bytes.fromhex(h.rjust(16, '0')))[0]
fs = [rng.uniform(0.0099999989, 0.9900000011) for _ in range(100000)]
fs += [math.nextafter(0.5, 0), 0.5, 0.25, 0.75, 0.01, 0.99, math.ldexp(1, -6), 1 - math.ldexp(1, -7)]
# M from the compiled divisors
out = subprocess.run(['./gomory'], input=''.join(f"d {b(f)}\n" for f in fs), capture_output=True, text=True).stdout.split()
Ms = [fb(out[2 * i + 1]) for i in range(len(fs))]
lines = []
for m in Ms:
    d = m
    for k in range(3):
        d = math.nextafter(d, 0); lines.append((d, m))
    lines.append((rng.uniform(0, m), m)); lines.append((math.ldexp(1, -1074), m)); lines.append((0.0, m))
out = subprocess.run(['./gomory'], input=''.join(f"q {b(d)} {b(m)}\n" for d, m in lines), capture_output=True, text=True).stdout.split()
bad = [(d.hex(), m.hex(), fb(q).hex()) for (d, m), q in zip(lines, out) if not fb(q) < 1]
worst = max(fb(q) for q in out)
print('pairs', len(lines), 'quotient >= 1:', len(bad), bad[:3], 'largest quotient', worst.hex())
