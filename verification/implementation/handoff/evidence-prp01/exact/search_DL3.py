# Targeted: tau = 0, 359 stored entries (M exact), x3 (target, a=1) and two entries whose
# minimum activities cancel (L' = 0), ru = 0.
import sys, random, math
sys.dont_write_bytecode = True
sys.path.insert(0, '.')
import emu, emu_t
from fractions import Fraction as Fr
random.seed(int(sys.argv[1]))
MUTS = ["M24","M25","M27","M28","M23","M26"]
INF = math.inf
hits = []
Z = 356
for it in range(int(sys.argv[2])):
    tau = random.choice([0.0, 0.0, 2.0**-23])
    c1 = float(f"{random.uniform(1, 2) * 2.0 ** random.randint(-3, 20):.9g}")
    a1 = random.choice([1.0, 0.7, 1.3, 0.3, 3.7])
    a2 = -a1
    l3 = float(f"{random.uniform(0.001, 0.1) * c1:.6g}")
    order = random.choice([(2, 0, 1), (0, 2, 1), (0, 1, 2)])
    base = [(a1, False, c1, c1 + 5.0), (a2, False, c1 - 5.0, c1), (1.0, False, l3, l3 + c1)]
    ent = [base[i] for i in order] + [(0.0, False, 0.0, 1.0)] * Z
    a = [e[0] for e in ent]; integer = [e[1] for e in ent]; lo = [e[2] for e in ent]; up = [e[3] for e in ent]
    k3 = order.index(2)
    rl, ru = -INF, 0.0
    bl, bu, blog = emu_t.tighten(a, integer, lo, up, rl, ru, tau)
    if not blog[k3][2][1]: continue
    before = blog[k3][0]
    el, eu = emu.exact_implied(a, integer, before[0], before[1], rl, ru, tau, k3)
    assert Fr(bu[k3]) >= eu
    k = []
    for m in MUTS:
        ml, mu, mlog = emu_t.tighten(a, integer, lo, up, rl, ru, tau, mut=(m,))
        if mlog[k3][0] == before and mlog[k3][2][1] and Fr(mu[k3]) < eu: k.append(m)
    if k: hits.append((k, order, a[:3], lo[:3], up[:3], tau, bu[k3], float(eu)))
print(len(hits))
for h in hits[:10]: print(h)
