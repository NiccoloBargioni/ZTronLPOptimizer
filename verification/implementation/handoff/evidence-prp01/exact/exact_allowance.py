# Exact values for PropagationTests+Mutants.swift, tests of E and E' (clauses D-A, D-N, D-O):
# the exact value of the amended formula (§8.2, PRP-01.4) in fractions, printed rounded up (for
# "E >= exact": a double E is >= a real e iff E >= RU(e)). Also the build's value and which
# mutants fall below, from emu.py (the build's arithmetic, Swift's Rounded semantics).
# Run: python3 -I -B exact_allowance.py
import sys, math
sys.dont_write_bytecode = True
sys.path.insert(0, '.')
import emu
from fractions import Fraction as Fr
A = emu.A
TINY = emu.TINY
MUTS = ["M06","M16","M17","M18","M19","M20","M51","M202","M204","M209","M212","M213","M232","M233","M239"]
def show(name, a, integer, lo, up, tau, at_min, without=None):
    ex = emu.exact_E(a, integer, lo, up, tau, at_min, without)
    b = emu.E(a, integer, lo, up, tau, at_min, without)
    k = [m for m in MUTS if Fr(emu.E(a, integer, lo, up, tau, at_min, without, mut=(m,))) < ex]
    r = emu.ru_(ex)
    print(f"{name}: RU(exact) = {r!r} ({r.hex()}), units of 2^-1074: {float(ex / Fr(TINY)) if abs(ex) < 1e-300 else '-'}; build {b!r} ok={Fr(b) >= ex}; below exact: {k}")
k = 16
t = 1.5 * 2.0 ** -54
print("coefficient 1.5*2^-54 =", repr(t), t.hex())
show("I1 tiny terms, tau 0, minimum", [1.0] + [t] * k, [True] + [False] * k, [1.0] * (k + 1), [2.0] * (k + 1), 0.0, True)
show("I2 tiny continuous coefficients, tau 1e-7, minimum at 0", [1.0] + [t] * k, [True] + [False] * k, [0.0] * (k + 1), [2.0] * (k + 1), 1e-7, True)
show("I3 underflow, tau 0", [1.0] * 3, [False] * 3, [TINY] * 3, [1.0] * 3, 0.0, True)
show("I4 cancellation tau -0.909, 359 stored", [1.0] + [0.0] * 358, [True] + [False] * 358, [2.0**37] + [0.0] * 358, [2.0**38] + [1.0] * 358, -0.909, True)
show("I6 cancellation tau -0.0536, 359 stored", [0.6] + [0.0] * 358, [True] + [False] * 358, [9575460000.0] + [0.0] * 358, [2 * 9575460000.0] + [1.0] * 358, -0.0536, True)
show("Z1 kM06 row, tau 1e-7, maximum", [1.0] + [0.0] * 999, [False] * 1000, [0.0] * 1000, [2e6] + [1.0] * 999, 1e-7, False)
show("Z2 0.5x + 0y, tau 0, minimum", [0.5, 0.0], [False, False], [0.0, 0.0], [1.0, 1.0], 0.0, True)
show("D1 0.2x <= 0, tau 0, E' of x", [0.2], [False], [0.0], [math.inf], 0.0, True, 0)
show("D2 0.2x + 0.3y <= 0, tau 0, E' of x (y at 0)", [0.2, 0.3], [False, False], [0.0, 0.0], [math.inf, 1.0], 0.0, True, 0)
# implied bounds of D1 (public impliedBounds)
ex = emu.exact_implied([0.2], [False], [0.0], [math.inf], -math.inf, 0.0, 0.0, 0)
print("D1 implied upper: RU(exact) =", repr(emu.ru_(ex[1])), "units", float(ex[1] / Fr(TINY)), "build", emu.implied([0.2], [False], [0.0], [math.inf], -math.inf, 0.0, 0.0, 0),
      "M236", emu.implied([0.2], [False], [0.0], [math.inf], -math.inf, 0.0, 0.0, 0, mut=("M236",)),
      "M233", emu.implied([0.2], [False], [0.0], [math.inf], -math.inf, 0.0, 0.0, 0, mut=("M233",)))
# D-O added last (T4): tau = 2^-23, x integer in [2^16, 2^17], E at the minimum
tau = 2.0 ** -23; b = 2.0 ** 16
g = A.gamma_up(1)
F = emu.ru_(1 + 3 * Fr(emu.R) + Fr(g))          # (1 + 3r + gamma_1) rounded up
Mg = emu.ru_(3 * Fr(emu.R) + Fr(g))             # 3r + gamma_1 rounded up
tp = Fr(F) * Fr(tau)                             # exact: tau a power of two, S = u_i = 1
mp = Fr(Mg) * Fr(b)                              # exact: b a power of two
V = emu.ru_(tp + mp)
print("T4: gamma_1", g.hex(), "factor", F.hex(), "magnitude factor", Mg.hex())
print("T4: tau part", repr(float(tp)), float(tp) == tp, "magnitude part", repr(float(mp)), float(mp) == mp, "sum exact?", Fr(V) == tp + mp)
print("T4: V = RU(tau part + magnitude part) =", repr(V), V.hex(), "; V.nextUp =", repr(emu.nu(V)), emu.nu(V).hex())
e = emu.E([1.0], [True], [b], [2 * b], tau, True)
print("T4: build E", repr(e), e == emu.nu(V), {m: repr(emu.E([1.0], [True], [b], [2 * b], tau, True, mut=(m,))) for m in ["M232", "M213", "M19"]})
# T4 with the real factors 1 + 3r + gamma_1 and 3r + gamma_1 (gamma_1 the double rounded up, the
# factors not rounded): the upward rounding of the exact sum of the two parts without the term.
tpr = (1 + 3 * Fr(emu.R) + Fr(g)) * Fr(tau)
mpr = (3 * Fr(emu.R) + Fr(g)) * Fr(b)
Vr = emu.ru_(tpr + mpr)
print("T4: RU(real tau part + real magnitude part) =", repr(Vr), Vr.hex(), "equal to V:", Vr == V)
