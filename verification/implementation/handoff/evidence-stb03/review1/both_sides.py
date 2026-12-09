# Reviewer: the prototype's "exact products" double (bit for bit the Swift result per the differential run)
# against the exact bound, on both sides, in units of the last place of the exact bound.
import math, os, random
from fractions import Fraction as F
HERE = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(HERE, "..", "evidence-stb03", "stb03.1-exact-prototype.py"), encoding="utf-8").read()
ns = {}; exec(compile(src.split("rng = random.Random(20261206)")[0], "proto", "exec"), ns)
rng = random.Random(20261206)
for big in [1.0, 1e3, 1e6, 1e9, 1e12, 1e15, 1e18]:
    up = down = F(0); nearest = 0
    for _ in range(200):
        P, y = ns["problem"](rng, rng.randint(3, 12), rng.randint(3, 20), big)
        ex = ns["bound_exact"](P, y)
        got = ns["bound_float"](P, y, "exact-products")
        u = F(math.ulp(float(ex)))
        dev = (F(got) - ex) / u
        up = max(up, dev); down = min(down, dev)
        nearest += got == float(ex)
    print(f"{big:8g} | above by at most {float(up):.4f} ulp | below by at most {float(-down):.4f} ulp | the nearest double in {nearest}/200")
