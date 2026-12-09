import sys, random, math
sys.dont_write_bytecode = True
sys.path.insert(0, '.')
import emu, emu_t
from fractions import Fraction as Fr
INF = math.inf
random.seed(4)
stats = {"M27": 0, "M24": 0}
best = []
for it in range(3000):
    c1 = float(f"{random.uniform(1, 2) * 2.0 ** random.randint(-3, 20):.9g}")
    a1 = random.choice([1.0, 0.7, 1.3, 0.3, 3.7])
    l3 = float(f"{random.uniform(0.001, 0.1) * c1:.6g}")
    a = [1.0, a1, -a1]; integer = [False]*3; lo = [l3, c1, c1 - 5]; up = [l3 + c1, c1 + 5, c1]
    n = 359
    tauF, M, w, absolute = emu.factors(a + [0.0]*(n-3), 0.0, None)
    # running sums at the start (atMinimum): t3, t1, t2 in order
    t = [emu.term(a[j], lo[j] if a[j] > 0 else up[j], True) for j in range(3)]
    mag = 0.0
    for x in t: mag = emu.r_sum(mag, x, True)
    td = emu.term(a[0], lo[0], False)
    mb = emu.r_diff(mag, td, True); mm = emu.r_diff(mag, td, False)
    sig_ex = Fr(a1) * Fr(c1) + abs(Fr(-a1) * Fr(c1))
    Eb = emu.assembled(tauF, M, absolute, 1.0, mb, 0); Em = emu.assembled(tauF, M, absolute, 1.0, mm, 0)
    Eex = Fr(M) * sig_ex + 362 * Fr(emu.TINY)  # M exact for n=359
    gap_m = (Fr(Em) - Eex) / Fr(math.ulp(Eb))
    if mm < sig_ex: stats["M27"] += 1
    best.append((float(gap_m), c1, a1, l3, float((Fr(mm) - sig_ex) / Fr(math.ulp(mb)))))
best.sort()
print(stats)
for b in best[:5]: print(b)
