import sys, random, math
sys.dont_write_bytecode = True
sys.path.insert(0, '.')
import emu, emu_t
from fractions import Fraction as Fr
random.seed(23)
MUTS = ["M23","M24","M25","M26","M27","M28"]
found = {m: [] for m in MUTS}
INF = math.inf
dec = [0.3, 0.6, 1.3, 2.9, 0.7, 1.1, 3.7, 0.1, -0.3, -0.7, -1.3, -2.9, 0.9, -0.9]
for it in range(60000):
    n = random.choice([2, 3, 3])
    a = [random.choice(dec) for _ in range(n)]
    integer = [random.random() < 0.5] + [False] * (n - 1)
    lo = []; up = []
    for j in range(n):
        if integer[j]:
            l = float(random.randint(-6, 3)); u = l + random.randint(1, 9)
        else:
            l = random.choice([0.0, 0.3, -1.7, 1.1, 3.7, -0.9, 0.7]); u = l + random.choice([0.3, 1.1, 2.3, 10.0])
        lo.append(l); up.append(u)
    tau = random.choice([0.0, 1e-7, 0.0, 0.3])
    rl = random.choice([0.0, -1.3, 0.7, 2.9, -INF]); ru = random.choice([0.0, 1.3, 3.7, INF])
    if ru < rl: rl, ru = ru, rl
    try:
        bl, bu, blog = emu_t.tighten(a, integer, lo, up, rl, ru, tau)
    except Exception as ex:
        continue
    # exact per entry at its moment (build's bounds), check build
    exact = []
    for k in range(n):
        before = blog[k][0]
        el, eu = emu.exact_implied(a, integer, before[0], before[1], rl, ru, tau, k)
        exact.append((el, eu))
        if not integer[k]:
            if blog[k][2][0] and el is not None: assert Fr(bl[k]) <= el
            if blog[k][2][1] and eu is not None: assert Fr(bu[k]) >= eu
    for m in MUTS:
        if len(found[m]) >= 3: continue
        ml, mu, mlog = emu_t.tighten(a, integer, lo, up, rl, ru, tau, mut=(m,))
        for k in range(n):
            if integer[k]: continue
            if mlog[k][0] != blog[k][0]: break   # moments differ from here on
            el, eu = exact[k]
            if blog[k][2][0] and mlog[k][2][0] and el is not None and Fr(ml[k]) > el:
                found[m].append(("lower", k, a, integer, lo, up, rl, ru, tau, bl, ml, float(el))); break
            if blog[k][2][1] and mlog[k][2][1] and eu is not None and Fr(mu[k]) < eu:
                found[m].append(("upper", k, a, integer, lo, up, rl, ru, tau, bu, mu, float(eu))); break
for m in MUTS:
    print(m, len(found[m]))
    for f in found[m][:3]: print("   ", f)
