# Reviewer: magnitude of the exact bounds of the prototype's problems, and the ulp figures recomputed.
import math, os, random, sys
from fractions import Fraction as F
HERE = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(HERE, "..", "evidence-stb03", "stb03.1-exact-prototype.py"), encoding="utf-8").read()
head = src.split("rng = random.Random(20261206)")[0]
ns = {}
exec(compile(head, "proto", "exec"), ns)
rng = random.Random(20261206)
for big in [1.0, 1e3, 1e6, 1e9, 1e12, 1e15, 1e18]:
    mags = []; worst_ulps = F(0); bigterm = []
    for _ in range(200):
        P, y = ns["problem"](rng, rng.randint(3, 12), rng.randint(3, 20), big)
        ex = ns["bound_exact"](P, y)
        mags.append(abs(float(ex)))
        # sum of |d_j * bound_j| over the columns with large bounds
        c, c0, cols, xl, xu, rl, ru = P
        s = F(0)
        for j, col in enumerate(cols):
            d = F(c[j]) - sum(F(a) * F(y[i]) for i, a in col)
            if abs(xl[j]) > 50 or abs(xu[j]) > 50:
                s += abs(d * (F(xl[j]) if d > 0 else F(xu[j])))
        bigterm.append(float(s))
        got = ns["bound_float"](P, y, "exact-products")
        over = F(got) - ex
        if over > 0:
            worst_ulps = max(worst_ulps, over / F(math.ulp(float(ex))))
    mags.sort(); bigterm.sort()
    print(f"{big:8g} |exact| median {mags[100]:.3g} max {mags[-1]:.3g} | large-column terms median {bigterm[100]:.3g} max {bigterm[-1]:.3g} | worst ulps {float(worst_ulps):.6f}")
