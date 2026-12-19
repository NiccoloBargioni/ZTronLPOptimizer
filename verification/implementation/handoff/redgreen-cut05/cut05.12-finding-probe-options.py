# Probe for CUT-05.12, question 2, second part: the whole recipe of the row,
#   g = (gamma(a, f0) + up(e / mu)).nextUp,
# against what W6c asks for, G = gamma_exact(a, f0) + e / mu, in exact fractions; and the
# same for two variants: more steps, and every operation of the formula rounded upward.
import math, random, sys
from fractions import Fraction as F

INF = math.inf
def up(x, exact):
    """x is the double nearest to `exact` (or any double); the result is never below exact."""
    return math.nextafter(x, INF) if F(x) < exact else x
def down(x, exact):
    return math.nextafter(x, -INF) if F(x) > exact else x

def sum_up(x, y):
    return up(x + y, F(x) + F(y))
def quot_up(x, y):
    return up(x / y, F(x) / F(y))

def mu(f0):
    return min(f0, 1 - f0)

# The formulas as the code has them.
def gamma_cont(a, f0):
    return abs(a) / (f0 if a >= 0 else 1 - f0)
def gamma_int(a, f0):
    fraction = a - math.floor(a)
    if fraction <= f0:
        return fraction / f0
    return (math.ceil(a) - a) / (1 - f0)

# Every operation toward the larger gamma.
def gamma_cont_up(a, f0):
    if a >= 0:
        return quot_up(a, f0)
    return quot_up(-a, down(1 - f0, 1 - F(f0)))
def gamma_int_up(a, f0):
    fl = float(math.floor(a))
    fraction = sum_up(a, -fl)
    if fraction <= f0:
        return quot_up(fraction, f0)
    return quot_up(sum_up(float(math.ceil(a)), -a), down(1 - f0, 1 - F(f0)))

def exact_cont(a, f0):
    a, f0 = F(a), F(f0)
    return a / f0 if a >= 0 else -a / (1 - f0)
def exact_int(a, f0):
    a, f0 = F(a), F(f0)
    f = a - math.floor(a)
    return f / f0 if f <= f0 else (1 - f) / (1 - f0)

def steps(x, k):
    for _ in range(k):
        x = math.nextafter(x, INF)
    return x

def run(name, integer, draws):
    formula = gamma_int if integer else gamma_cont
    formula_up = gamma_int_up if integer else gamma_cont_up
    exact = exact_int if integer else exact_cont
    short = {1: 0, 2: 0, 3: 0}
    short_up = 0
    worst_rel, worst_above = F(0), F(0)
    mu_wrong = 0
    for a, f0, e in draws:
        m = mu(f0)
        if F(m) > min(F(f0), 1 - F(f0)):
            mu_wrong += 1
        G = exact(a, f0) + F(e) / min(F(f0), 1 - F(f0))
        base = sum_up(formula(a, f0), quot_up(e, m))
        for k in short:
            if F(steps(base, k)) < G:
                short[k] += 1
        if G > 0:
            rel = (G - F(steps(base, 1))) / G
            worst_rel = max(worst_rel, rel)
        g_up = sum_up(formula_up(a, f0), quot_up(e, m))
        if F(g_up) < G:
            short_up += 1
        elif G > 0:
            worst_above = max(worst_above, (F(g_up) - G) / F(math.ulp(g_up)))
    n = len(draws)
    print(f"{name}: {n} cases; min(f0, 1-f0) above the exact one: {mu_wrong}")
    print(f"    the row's recipe below G after 1 step: {short[1]}, after 2: {short[2]}, after 3: {short[3]}")
    print(f"    after 1 step, short of G by at most {float(worst_rel) / 2.0**-53:.3f} x 2^-53 of G")
    print(f"    every operation upward (no step): below G in {short_up} cases; above G by at most {float(worst_above):.3f} ulp")

random.seed(20261212)
N = 300000
def f0s():
    return random.uniform(0.01 - 1e-9, 0.99 + 1e-9)
def errs():
    return random.choice([0.0, 0.0, 2.0 ** -random.randint(40, 70) * random.uniform(0.5, 1)])
def entries():
    r = random.random()
    if r < 0.4:
        return random.uniform(-0.5, 0.5)
    if r < 0.8:
        return random.uniform(-6, 6)
    return random.choice([-1, 1]) * random.uniform(0, 1) * 2.0 ** -random.randint(10, 80)
run("continuous", False, [(entries(), f0s(), errs()) for _ in range(N)])
run("integer", True, [(entries(), f0s(), errs()) for _ in range(N)])
