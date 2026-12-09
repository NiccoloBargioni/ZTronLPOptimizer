import sys, random, math
sys.dont_write_bytecode = True
sys.path.insert(0, '.')
import emu
from fractions import Fraction as Fr
random.seed(7)
MUTS = ["M06","M17","M19","M51","M204","M209","M212"]
hits = []
for it in range(30000):
    n = random.choice([1, 2, 359, 5, 14])
    tau = -float(f"{random.uniform(0.05, 1.0):.3g}")
    a0 = random.choice([0.7, 0.3, 0.9, 1.3, 2.9, 0.6])
    u = min(1, abs(a0))
    M = 3 * emu.R
    b = float(f"{abs(tau) * u / (M * abs(a0)) * random.uniform(0.6, 1.4):.6g}")
    a = [a0] + [0.0] * (n - 1)
    integer = [True] + [False] * (n - 1)
    lo = [b] + [0.0] * (n - 1); up = [2 * b] + [1.0] * (n - 1)
    ex = emu.exact_E(a, integer, lo, up, tau, True)
    k = [m for m in MUTS if Fr(emu.E(a, integer, lo, up, tau, True, mut=(m,))) < ex]
    if "M51" in k:
        hits.append((len(k), n, tau, a0, b, k))
hits.sort(reverse=True)
print(len(hits))
for h in hits[:10]: print(h)
