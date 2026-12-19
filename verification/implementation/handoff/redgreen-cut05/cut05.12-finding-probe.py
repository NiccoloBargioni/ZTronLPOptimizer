# Probe for CUT-05.12, question 2: how far below the exact gamma of the doubles (a, f0)
# can gamma(integer:f0:) and gamma(continuous:f0:) come out, in units of the last place of
# the computed gamma, and does one step to the next double cover it?
# Exact arithmetic: fractions.Fraction. Doubles: Python floats (IEEE binary64, to nearest).
import math, random
from fractions import Fraction as F

def gamma_cont(a, f0):
    return abs(a) / (f0 if a >= 0 else 1 - f0)

def exact_cont(a, f0):
    a, f0 = F(a), F(f0)
    return a / f0 if a >= 0 else -a / (1 - f0)

def gamma_int(a, f0):
    fraction = a - math.floor(a)
    if fraction <= f0:
        return fraction / f0
    return (math.ceil(a) - a) / (1 - f0)

def exact_int(a, f0):
    a, f0 = F(a), F(f0)
    f = a - math.floor(a)
    return f / f0 if f <= f0 else (1 - f) / (1 - f0)

def study(name, computed, exact, draws):
    worst, worst_case, short, n = F(0), None, 0, 0
    worst_after, worst_after_case = F(0), None
    for a, f0 in draws:
        g = computed(a, f0)
        e = exact(a, f0)
        n += 1
        if g == 0 and e == 0:
            continue
        ulp = F(math.ulp(g)) if g > 0 else F(5e-324)
        low = (e - F(g)) / ulp
        if low > worst:
            worst, worst_case = low, (a, f0)
        up = math.nextafter(g, math.inf)
        if F(up) < e:
            short += 1
            after = (e - F(up)) / F(math.ulp(up))
            if after > worst_after:
                worst_after, worst_after_case = after, (a, f0)
    print(f"{name}: {n} cases; computed below exact by at most {float(worst):.4f} ulp at {worst_case};")
    print(f"    next double still below exact in {short} cases, by at most {float(worst_after):.4f} ulp at {worst_after_case}")
    return worst_case, worst_after_case

random.seed(20261212)
def f0s():
    return random.uniform(0.01, 0.99)

N = 400000
print("continuous, a >= 0")
study("cont a>=0", gamma_cont, exact_cont, [(random.uniform(0, 4), f0s()) for _ in range(N)])
print("continuous, a < 0, f0 >= 0.5")
study("cont a<0 f0>=.5", gamma_cont, exact_cont, [(-random.uniform(0, 4), random.uniform(0.5, 0.99)) for _ in range(N)])
print("continuous, a < 0, f0 < 0.5")
c1 = study("cont a<0 f0<.5", gamma_cont, exact_cont, [(-random.uniform(0, 4), random.uniform(0.01, 0.5)) for _ in range(N)])
print("integer, a >= 0.5 or a <= -0.5")
study("int |a|>=.5", gamma_int, exact_int, [(random.choice([-1, 1]) * random.uniform(0.5, 6), f0s()) for _ in range(N)])
print("integer, a in (0, 0.5)")
c2 = study("int (0,.5)", gamma_int, exact_int, [(random.uniform(0, 0.5), f0s()) for _ in range(N)])
print("integer, a in (-0.5, 0)")
c3 = study("int (-.5,0)", gamma_int, exact_int, [(-random.uniform(0, 0.5), f0s()) for _ in range(N)])
print("integer, a tiny")
study("int tiny", gamma_int, exact_int, [(random.choice([-1, 1]) * random.uniform(0, 1) * 2.0 ** -random.randint(20, 80), f0s()) for _ in range(N)])
print("continuous, a tiny negative")
study("cont tiny", gamma_cont, exact_cont, [(-random.uniform(0, 1) * 2.0 ** -random.randint(20, 80), f0s()) for _ in range(N)])
for case in (c1, c2, c3):
    for a_f0 in case:
        if a_f0:
            print("instance", a_f0[0].hex(), a_f0[1].hex())
