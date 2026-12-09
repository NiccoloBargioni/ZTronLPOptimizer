# Exact implied bounds for PropagationTests+Mutants.swift (clause: every operation of an implied
# bound rounds outward, PRP-01.4): the exact value of (ru + E'min - L')(1 + w)/a and its mirrors,
# E' the exact amended formula, L', U' the exact residual activities, w = 2r + gamma_i (gamma_i
# the double rounded up). Printed rounded outward (a double lower <= real l iff lower <= RD(l);
# upper >= real u iff upper >= RU(u)). Run: python3 -I -B exact_implied.py
import sys, math
sys.dont_write_bytecode = True
sys.path.insert(0, '.')
import emu
from fractions import Fraction as Fr
INF = math.inf
MUTS = ["M36","M38","M39","M41","M42","M43","M45","M46","M51","M52","M53"]
def show(name, a, integer, lo, up, rl, ru, tau, entry):
    el, eu = emu.exact_implied(a, integer, lo, up, rl, ru, tau, entry)
    bl, bu = emu.implied(a, integer, lo, up, rl, ru, tau, entry)
    kl, ku = [], []
    for m in MUTS:
        ml, mu = emu.implied(a, integer, lo, up, rl, ru, tau, entry, mut=(m,))
        if el is not None and Fr(ml) > el: kl.append(m)
        if eu is not None and Fr(mu) < eu: ku.append(m)
    print(f"{name}: RD(exact lower) = {emu.rd_(el)!r} ({emu.rd_(el).hex()}), RU(exact upper) = {emu.ru_(eu) if eu is not None else None!r}"
          f" ({emu.ru_(eu).hex() if eu is not None else '-'}); build ({bl!r}, {bu!r}); lower above exact: {kl}; upper below exact: {ku}")
show("A+  3x0 + x1, x1 in [0.3, 0.6], -1.3 <= row <= 0, tau 1e-7", [3.0, 1.0], [False, False], [-INF, 0.3], [INF, 0.6], -1.3, 0.0, 1e-7, 0)
show("A-  -3x0 - x1, x1 in [0.3, 0.6], 0 <= row <= 1.3, tau 1e-7", [-3.0, -1.0], [False, False], [-INF, 0.3], [INF, 0.6], 0.0, 1.3, 1e-7, 0)
el, eu = emu.exact_implied([0.2], [False], [-INF], [INF], 0.0, INF, 0.0, 0)
print("L0  0.2x >= 0, x free, tau 0: RD(exact lower) =", repr(emu.rd_(el)), "units", float(el / Fr(emu.TINY)), "build", emu.implied([0.2], [False], [-INF], [INF], 0.0, INF, 0.0, 0),
      {m: emu.implied([0.2], [False], [-INF], [INF], 0.0, INF, 0.0, 0, mut=(m,))[0] for m in MUTS if Fr(emu.implied([0.2], [False], [-INF], [INF], 0.0, INF, 0.0, 0, mut=(m,))[0]) > el})
# D-T (M227): tau = -0.5, x + y <= 2.5, x in [0, 10], y in [0, 10] (y >= 0 set by the caller), entry x.
el, eu = emu.exact_implied([1.0, 1.0], [False, False], [0.0, 0.0], [10.0, 10.0], -INF, 2.5, -0.5, 0)
print("DT  x + y <= 2.5, tau -0.5, y in [0, 10]: RU(exact upper) =", repr(emu.ru_(eu)), emu.ru_(eu).hex(), "build",
      emu.implied([1.0, 1.0], [False, False], [0.0, 0.0], [10.0, 10.0], -INF, 2.5, -0.5, 0)[1],
      "M227", emu.implied([1.0, 1.0], [False, False], [0.0, 0.0], [10.0, 10.0], -INF, 2.5, -0.5, 0, mut=("M227",))[1])
