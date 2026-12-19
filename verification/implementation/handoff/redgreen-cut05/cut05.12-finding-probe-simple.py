# The simplest cases in which the gamma of the code, stepped once, is below the exact one.
import math
from fractions import Fraction as F
INF = math.inf
def gamma_cont(a, f0): return abs(a) / (f0 if a >= 0 else 1 - f0)
def exact_cont(a, f0):
    a, f0 = F(a), F(f0); return a / f0 if a >= 0 else -a / (1 - f0)
def gamma_int(a, f0):
    fr = a - math.floor(a)
    return fr / f0 if fr <= f0 else (math.ceil(a) - a) / (1 - f0)
def exact_int(a, f0):
    a, f0 = F(a), F(f0); f = a - math.floor(a)
    return f / f0 if f <= f0 else (1 - f) / (1 - f0)
def need(g, e):
    k = 0
    while F(g) < e:
        g = math.nextafter(g, INF); k += 1
    return k
print("continuous")
found = 0
for fi in range(1, 50):
    f0 = fi / 100
    for a in [-1.0, -2.0, -3.0, -0.5, -0.25, -1.5, -5.0, -7.0]:
        k = need(gamma_cont(a, f0), exact_cont(a, f0))
        if k >= 2 and found < 12:
            g = gamma_cont(a, f0)
            print(f"  a={a} f0={f0}: {k} steps; below by {float((exact_cont(a,f0)-F(g))/F(math.ulp(g))):.3f} ulp; g={g!r}")
            found += 1
print("integer")
found = 0
for fi in range(1, 50):
    f0 = fi / 100
    for ai in range(1, 200):
        a = ai / 100 if ai < 100 else -(ai - 100) / 100
        if a == 0: continue
        k = need(gamma_int(a, f0), exact_int(a, f0))
        if k >= 3 and found < 20:
            g = gamma_int(a, f0)
            print(f"  a={a} f0={f0}: {k} steps; below by {float((exact_int(a,f0)-F(g))/F(math.ulp(g))):.3f} ulp; g={g!r}")
            found += 1
print("integer, 2 steps, simplest")
found = 0
for f0 in [0.25, 0.125, 0.375, 0.3, 0.1, 0.2, 0.4, 0.45]:
    for a in [0.3, 0.4, 0.45, 0.49, 0.35, 0.2, 0.15, -0.1, -0.2, -0.3, -0.4, 0.7, 0.9, 1.3, 2.4]:
        k = need(gamma_int(a, f0), exact_int(a, f0))
        if k >= 2 and found < 12:
            g = gamma_int(a, f0)
            print(f"  a={a} f0={f0}: {k} steps; below by {float((exact_int(a,f0)-F(g))/F(math.ulp(g))):.3f} ulp; g={g!r}")
            found += 1
