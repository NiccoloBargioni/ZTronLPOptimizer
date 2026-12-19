"""Hand values of the step's tests, recomputed in exact arithmetic (Python floats are IEEE
binary64 to nearest, the old formulas' arithmetic)."""
import math
from fractions import Fraction as Fr
nu = lambda x: math.nextafter(x, math.inf)
def g_old(kind, a, f0):
    if kind == 'c': return abs(a) / (f0 if a >= 0 else 1 - f0)
    f = a - math.floor(a)
    return f / f0 if f <= f0 else (math.ceil(a) - a) / (1 - f0)
def exact(kind, a, f0):
    A, F = Fr(a), Fr(f0)
    if kind == 'c': return A / F if a >= 0 else -A / (1 - F)
    fr = A - math.floor(a); return fr / F if fr <= F else (1 - fr) / (1 - F)
def steps(kind, a, f0):
    g = g_old(kind, a, f0); k = 0
    while Fr(g) < exact(kind, a, f0): g = nu(g); k += 1
    return k
print('steps (1.25,.5,i)', steps('i', 1.25, .5), '(2,.25,c)', steps('c', 2, .25), '(-1,.46,c)', steps('c', -1, .46),
      '(.3,.2,i)', steps('i', .3, .2), 'c3', steps('i', float.fromhex('0x1.f68a626c0fd67p-2'), float.fromhex('0x1.ee6af41a144b1p-2'), ))
print('gamma(c,-1,.46)', repr(g_old('c', -1, .46)), ' gamma(i,.3,.2)', repr(g_old('i', .3, .2)))
for k, a, f in [('c', -1, .46), ('i', .3, .2), ('i', float.fromhex('0x1.f68a626c0fd67p-2'), float.fromhex('0x1.ee6af41a144b1p-2'))]:
    g = g_old(k, a, f); ex = exact(k, a, f)
    print(f'  {k} {a} {f}: below by {float((ex - Fr(g)) / (Fr(math.ulp(g)))):.3f} doubles; after one step {float((ex - Fr(nu(g))) / Fr(math.ulp(g))):.3f}')
# The textbook example: 2/7 and 1/3 at f0 = 0.3, and the 8 points and 62 points
pts = [(x0, x1) for x0 in range(11) for x1 in range(11) if 2 - (x1 - x0) >= 0 and 17 - (8 * x0 + 2 * x1) >= 0]
print('textbook integer points', len(pts), pts)
for (x0, x1) in pts:
    t0, t1 = Fr(2) - (x1 - x0), Fr(17) - (8 * x0 + 2 * x1)
    assert Fr(2, 7) * t0 + Fr(1, 3) * t1 >= 1, (x0, x1)
print('  cut 2/7 t0 + 1/3 t1 >= 1 holds at all; at (1,3):', Fr(2, 7) * 0 + Fr(1, 3) * 3)
mixed = [(0.1 * k, x1) for k in range(101) for x1 in range(11) if 2 - (x1 - 0.1 * k) >= 0 and 17 - (8 * 0.1 * k + 2 * x1) >= 0]
least = min(Fr(1) / Fr(3, 10) * Fr(x0) + Fr(2, 7) * (2 - (x1 - Fr(x0))) + Fr(1, 3) * (17 - 8 * Fr(x0) - 2 * x1) for x0, x1 in mixed)
print('mixed points', len(mixed), 'least left side (exact γ)', float(least))
# The model of CUT-05.8 (exact): ρ = (1, −1e-12); f0, γ on x1, x2, x3
r = Fr(1e-12); e6 = Fr(1e6)
beta = Fr(5, 2) - r * e6  # 2.5 − 1e-12·1e6, with the doubles 1e-12 and 1e6
f0 = beta - math.floor(beta)
print('CUT-05.8: f0 =', float(f0), ' g1 =', float(r / (1 - f0)), ' g2 =', float(Fr(1, 4) / f0), ' g3 =', float((1 - r * e6) / f0))
pts = []
for x2 in range(11):
    for q in range(41):
        x3 = Fr(q, 4); x0 = Fr(5, 2) - Fr(x2, 4) - x3; x1 = -e6 * x3
        if x0 >= 0 and x0.denominator == 1 and x1 >= -e6: pts.append((x0, x1, x2, x3))
g1, g2, g3 = r / (1 - f0), Fr(1, 4) / f0, (1 - r * e6) / f0
left = [g1 * (x1 + e6) + g2 * x2 + g3 * x3 for x0, x1, x2, x3 in pts]
print('  13 points?', len(pts), ' least left side', float(min(left)), ' all >= 1:', all(l >= 1 for l in left))
far = (2, -500000, 0, Fr(1, 2))
print('  plain cut at far:', float(Fr(1, 4) / Fr(1, 2) * 0 + (1 - r * e6) / Fr(1, 2) * Fr(1, 2)), ' whole-row cut at far:', float(g1 * (far[1] + e6) + g3 * far[3]),
      ' at the LP point:', float(g1 * e6))
