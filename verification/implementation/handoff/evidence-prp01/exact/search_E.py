import sys, random, math
sys.dont_write_bytecode = True
sys.path.insert(0, '.')
import emu
from fractions import Fraction as Fr
random.seed(11)
MUTS = ["M16","M17","M18","M19","M51","M202","M204","M209","M212","M213","M20","M06","M239","M232","M233"]
found = {m: [] for m in MUTS}
def check(name, a, integer, lo, up, tau, side, without=None):
    ex = emu.exact_E(a, integer, lo, up, tau, side, without)
    b = emu.E(a, integer, lo, up, tau, side, without)
    assert Fr(b) >= ex, (name, a, lo, up, tau, b, float(ex))
    for m in MUTS:
        if len(found[m]) >= 3: continue
        v = emu.E(a, integer, lo, up, tau, side, without, mut=(m,))
        if Fr(v) < ex:
            found[m].append((name, a if len(a) < 6 else ('len', len(a), a[:3]), lo[:3], up[:3], tau, side, without, b, v, float(ex)))
# family 1: tiny terms at tau 0 / tau>0
for k in [8, 16, 32, 64]:
    for tau in [0.0, 1e-7]:
        a = [1.0] + [1.5 * 2.0**-54] * k
        integer = [True] + [False] * k
        check("tiny", a, integer, [1.0] * (k+1), [2.0] * (k+1), tau, True)
        check("tinyS", a, integer, [0.0] * (k+1), [2.0] * (k+1), tau, True)
# family 2: low range
for k in range(1, 6):
    for c in [1, 2, 4]:
        lo = [c * emu.TINY] * k
        check("low", [1.0] * k, [False] * k, lo, [1.0] * k, 0.0, True)
        check("lowI", [1.0] * k, [True] * k, [0.0]*k, [1.0] * k, 0.0, True)
# family 3: cancellation tau<0, one entry a (integer column), bound b, extra stored zeros
for it in range(20000):
    tau = random.choice([-0.5, -0.3, -0.7, -1e-7, -0.1, -0.25, -1.0])
    z = random.randint(0, 40)
    a0 = random.choice([1.0, 1.0, 1.3, 3.0, 0.7, 1.1, 7.0])
    M = 3 * emu.R
    target = abs(tau) / M
    kind = random.random()
    if kind < 0.3:
        b = 2.0 ** round(math.log2(target / abs(a0)))
    else:
        b = random.uniform(0.5, 1.5) * target / abs(a0)
    a = [a0] + [0.0] * z
    integer = [True] + [False] * z
    lo = [b] + [0.0] * z; up = [2 * b] + [1.0] * z
    check("canc", a, integer, lo, up, tau, True)
# family 4: tau = 0 single term, random
for it in range(20000):
    z = random.randint(0, 20)
    a0 = random.uniform(0.5, 4)
    b = random.uniform(0.5, 4) * 2.0 ** random.randint(-10, 30)
    a = [a0] + [0.0] * z
    check("t0", a, [True] + [False]*z, [b] + [0.0]*z, [2*b] + [1.0]*z, 0.0, True)
for m in MUTS:
    print(m, len(found[m]))
    for f in found[m][:2]:
        print("   ", f)
