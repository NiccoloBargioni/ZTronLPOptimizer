import sys, random, math
sys.dont_write_bytecode = True
sys.path.insert(0, '.')
import emu, emu_t
from fractions import Fraction as Fr
random.seed(int(sys.argv[1]) if len(sys.argv) > 1 else 5)
MUTS = ["M23","M24","M25","M26","M27","M28"]
found = {m: [] for m in MUTS}
INF = math.inf
M3 = 3 * emu.R
def run(a, integer, lo, up, rl, ru, tau):
    bl, bu, blog = emu_t.tighten(a, integer, lo, up, rl, ru, tau)
    n = len(a)
    exact = []
    for k in range(n):
        before = blog[k][0]
        exact.append(emu.exact_implied(a, integer, before[0], before[1], rl, ru, tau, k))
        el, eu = exact[k]
        if not integer[k]:
            if blog[k][2][0] and el is not None: assert Fr(bl[k]) <= el
            if blog[k][2][1] and eu is not None: assert Fr(bu[k]) >= eu
    for m in MUTS:
        if len(found[m]) >= 3: continue
        ml, mu, mlog = emu_t.tighten(a, integer, lo, up, rl, ru, tau, mut=(m,))
        for k in range(n):
            if integer[k]: continue
            if mlog[k][0] != blog[k][0]: break
            el, eu = exact[k]
            if blog[k][2][0] and mlog[k][2][0] and el is not None and Fr(ml[k]) > el:
                found[m].append(("lower", k, a, integer, lo, up, rl, ru, tau, bl[k], ml[k], float(el))); break
            if blog[k][2][1] and mlog[k][2][1] and eu is not None and Fr(mu[k]) < eu:
                found[m].append(("upper", k, a, integer, lo, up, rl, ru, tau, bu[k], mu[k], float(eu))); break
for it in range(int(sys.argv[2]) if len(sys.argv) > 2 else 4000):
    fam = random.random()
    tau = -float(f"{random.uniform(0.05, 1.0):.3g}") if fam < 0.7 else random.choice([2.0**-23, 1e-7, 0.0])
    c = abs(tau) / (2 * M3) * random.uniform(0.7, 1.3) if tau < 0 else random.uniform(1, 1e6)
    c = float(f"{c:.7g}")
    l3 = float(f"{random.uniform(0.01, 5):.4g}")
    a3 = random.choice([1.0, 0.7, 1.3, 0.3])
    # family A: x3 target last, x1 integer rising from rl, x2 cancels
    order = random.choice(["123", "312", "132"])
    ent = {"1": (1.0, False, c, c + random.choice([1.0, 10.0, 1e3])),
           "2": (-1.0, False, c - random.choice([1.0, 10.0]), c),
           "3": (a3, False, l3, l3 + random.choice([1.0, 100.0, 1e4]))}
    if random.random() < 0.5:
        # x1 integer, its lower bound below the target so that the rl side raises it
        cc = float(round(c)); 
        ent["1"] = (1.0, True, cc - random.randint(1, 50), cc + random.randint(1, 50))
        ent["2"] = (-1.0, False, cc - 3.0, cc)
    a = [ent[k][0] for k in order]; integer = [ent[k][1] for k in order]
    lo = [ent[k][2] for k in order]; up = [ent[k][3] for k in order]
    ru = random.choice([0.0, 0.0, 1.3, l3 * a3 + random.uniform(-1, 1)])
    rl = random.choice([-INF, ru - random.choice([0.5, 5.0, 50.0])])
    try:
        run(a, integer, lo, up, rl, ru, tau)
    except AssertionError as e:
        print("ASSERT", e); raise
for m in MUTS:
    print(m, len(found[m]))
    for f in found[m][:3]: print("   ", f)
