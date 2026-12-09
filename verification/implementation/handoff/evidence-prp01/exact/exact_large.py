# Exact values for PropagationTests+Mutants.swift, test of E at a negative tau on a long row
# (clauses D-N: the factor 1 - 3r - gamma_i rounded down for tau < 0; D-A: gamma_i rounded up).
# For n_i = 65536*m - 60003 stored entries, 1 - 3r - (n_i + 3)*2^-53 = 1 - m*2^-37 is a double D
# and 3r + gamma_i = m*2^-37 + eps is one too when m = 3 (gamma_i's ulp is that of the sum), so
# with x integer at the power of two b and tau = -m*b*2^-37 every operation of E is exact and the
# tau part cancels the magnitude part down to b*(eps + m^2*2^-74): one ulp of the factor or of
# gamma_i shows. Prints RU(exact E), the build's E (emu.py) and the mutants' E.
# Run: python3 -I -B exact_large.py
import sys, math
sys.dont_write_bytecode = True
sys.path.insert(0, '.')
import emu
from fractions import Fraction as Fr
A = emu.A
def instance(m, b):
    n = 65536 * m - 60003
    tau = -m * b * 2.0 ** -37
    a = [1.0] + [0.0] * (n - 1)
    integer = [True] + [False] * (n - 1)
    lo = [b] + [0.0] * (n - 1)
    up = [2 * b] + [1.0] * (n - 1)
    return n, tau, a, integer, lo, up
for m in (1, 2, 3, 4, 5):
    for b in (2.0 ** 30,):
        n, tau, a, integer, lo, up = instance(m, b)
        g = A.gamma_up(n)
        exact_sum = Fr(3 * emu.R) + Fr(g)
        ex = emu.exact_E(a, integer, lo, up, tau, True)
        bE = emu.E(a, integer, lo, up, tau, True)
        res = {mm: emu.E(a, integer, lo, up, tau, True, mut=(mm,)) for mm in ("M20", "M202", "M204", "M209", "M06", "M51")}
        below = [mm for mm, v in res.items() if Fr(v) < ex]
        print(f"m={m} n={n} tau={tau!r} ({tau.hex()}) 3r+gamma exact double: {float(exact_sum) == exact_sum}; "
              f"RU(exact E) = {emu.ru_(ex)!r} ({emu.ru_(ex).hex()}); build {bE!r} ok={Fr(bE) >= ex}; below exact: {below}")
        for mm, v in res.items():
            print(f"    {mm}: {v!r} ({v.hex()})  {'BELOW' if Fr(v) < ex else 'ok'}")
