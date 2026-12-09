import sys, random, math
sys.dont_write_bytecode = True
sys.path.insert(0, '.')
import emu
from fractions import Fraction as Fr
A = emu.A
r = Fr(emu.R)
random.seed(3)
good_n = []
for n in range(1, 400):
    g = A.gamma_up(n)
    M = emu.r_sum(emu.THREE_R, g, True)
    if Fr(M) == 3*r + Fr(g): good_n.append(n)
print("n with exact M:", good_n[:20], len(good_n))
hits = []
for it in range(20000):
    n = random.choice(good_n) if good_n and random.random() < 0.7 else random.randint(1, 60)
    tau = -random.uniform(0.05, 1.0)
    tau = float(f"{tau:.3g}")
    M = 3 * emu.R
    k = round(math.log2(abs(tau) / M))
    b = 2.0 ** k
    a = [1.0] + [0.0] * (n - 1)
    integer = [True] + [False] * (n - 1)
    lo = [b] + [0.0] * (n - 1); up = [2 * b] + [1.0] * (n - 1)
    ex = emu.E(a, integer, lo, up, tau, True)
    exE = emu.exact_E(a, integer, lo, up, tau, True)
    m = emu.E(a, integer, lo, up, tau, True, mut=("M209",))
    m202 = emu.E(a, integer, lo, up, tau, True, mut=("M202",))
    if Fr(m) < exE:
        hits.append((n, tau, b, ex, m, float(exE), Fr(m202) < exE))
print(len(hits))
for h in hits[:6]: print(h)
