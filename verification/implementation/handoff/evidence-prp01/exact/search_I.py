import sys, random, math
sys.dont_write_bytecode = True
sys.path.insert(0, '.')
import emu
from fractions import Fraction as Fr
random.seed(17)
MUTS = ["M36","M38","M39","M41","M42","M43","M45","M46","M52","M53","M51"]
found = {m: [] for m in MUTS}
INF = math.inf
def check(a, integer, lo, up, rl, ru, tau, entry):
    exl, exu = emu.exact_implied(a, integer, lo, up, rl, ru, tau, entry)
    bl, bu = emu.implied(a, integer, lo, up, rl, ru, tau, entry)
    if exl is not None and math.isfinite(bl): assert Fr(bl) <= exl, ("L", a, lo, up, rl, ru, tau, entry, bl, float(exl))
    if exu is not None and math.isfinite(bu): assert Fr(bu) >= exu, ("U", a, lo, up, rl, ru, tau, entry, bu, float(exu))
    for m in MUTS:
        if len(found[m]) >= 4: continue
        ml, mu = emu.implied(a, integer, lo, up, rl, ru, tau, entry, mut=(m,))
        side = None
        if exl is not None and math.isfinite(ml) and Fr(ml) > exl: side = "lower"
        if exu is not None and math.isfinite(mu) and Fr(mu) < exu: side = "upper"
        if side:
            found[m].append((side, a, integer, lo, up, rl, ru, tau, entry, (bl, bu), (ml, mu), (float(exl) if exl is not None else None, float(exu) if exu is not None else None)))
dec = [0.3, 0.6, 1.3, 2.9, 0.7, 1.1, 3.7, 0.1, 5.3, 0.9]
for it in range(40000):
    tau = random.choice([1e-7, 0.0, 1e-7, 0.0, 0.3])
    a0 = random.choice([1.0, -1.0, 3.0, -3.0, 0.3, -0.3, 0.7, -2.9, 2.0, -0.5])
    a1 = random.choice([1.0, -1.0, 0.6, 2.9, -3.7, 0.3])
    # other column at a bound making L' or U' large and mixed
    b1lo = random.choice([1.3, -7.7, 0.7, 1e3+0.1, -12345.67, 3.1])
    b1up = b1lo + random.choice([0.0, 0.3, 2.2, 100.5])
    lo = [-INF, b1lo]; up = [INF, b1up]
    integer = [False, random.random() < 0.3 and b1lo == round(b1lo)]
    rl = random.choice([0.0, 2.9, -1.3, 0.1, 5.0]); ru = rl + random.choice([0.0, 1.3, 2.1])
    check([a0, a1], integer, lo, up, rl, ru, tau, 0)
for m in MUTS:
    print(m, len(found[m]))
    for f in found[m][:2]: print("   ", f)
