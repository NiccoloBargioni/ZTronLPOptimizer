import sys, random, math
sys.dont_write_bytecode = True
sys.path.insert(0, '.')
import emu
from fractions import Fraction as Fr
random.seed(17)
MUTS = ["M36","M38","M39","M41","M42","M43","M45","M46","M52"]
INF = math.inf
def kills(a, integer, lo, up, rl, ru, tau, entry):
    exl, exu = emu.exact_implied(a, integer, lo, up, rl, ru, tau, entry)
    bl, bu = emu.implied(a, integer, lo, up, rl, ru, tau, entry)
    if exl is not None and math.isfinite(bl): assert Fr(bl) <= exl
    if exu is not None and math.isfinite(bu): assert Fr(bu) >= exu
    k = set()
    for m in MUTS:
        ml, mu = emu.implied(a, integer, lo, up, rl, ru, tau, entry, mut=(m,))
        if exl is not None and math.isfinite(ml) and Fr(ml) > exl: k.add(m)
        if exu is not None and math.isfinite(mu) and Fr(mu) < exu: k.add(m)
    return k
cands = []
for it in range(40000):
    tau = random.choice([1e-7, 0.0])
    a0 = random.choice([1.0, -1.0, 3.0, -3.0, 0.3, -0.3, 0.7, -2.9, -0.7, 2.9])
    a1 = random.choice([1.0, -1.0, 0.6, 2.9, -3.7, 0.3])
    b1lo = random.choice([1.3, -7.7, 0.7, 3.1, -1.1, 0.3])
    b1up = b1lo + random.choice([0.0, 0.3, 2.2])
    lo = [-INF, b1lo]; up = [INF, b1up]
    rl = random.choice([0.0, 2.9, -1.3, 0.1, 5.0]); ru = rl + random.choice([0.0, 1.3, 2.1])
    k = kills([a0, a1], [False, False], lo, up, rl, ru, tau, 0)
    if k: cands.append((frozenset(k), ([a0, a1], lo, up, rl, ru, tau)))
# greedy cover
need = set(MUTS) - {"M42"}
chosen = []
while need:
    best = max(cands, key=lambda c: len(c[0] & need))
    if not best[0] & need: break
    chosen.append(best); need -= best[0]
for c in chosen: print(sorted(c[0]), c[1])
print("uncovered", need)
# pairs: prefer two instances, one a>0, one a<0
for c in cands:
    if c[0] >= {"M36","M38","M39","M41","M43","M52"}: print("big+", sorted(c[0]), c[1]); break
for c in cands:
    if c[0] >= {"M45","M46","M36","M38"}: print("big-", sorted(c[0]), c[1]); break
