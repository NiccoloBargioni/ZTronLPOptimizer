import sys, math
sys.dont_write_bytecode = True
sys.path.insert(0, '.')
import emu
from fractions import Fraction as Fr
INF = math.inf
for a0 in [-1.0, -0.2, -0.5, 1.0, 0.2, 0.5, -2.0]:
    for (rl, ru) in [(0.0, INF), (-INF, 0.0), (0.0, 0.0)]:
        a = [a0]; integer = [False]; lo = [0.0]; up = [INF] if a0 < 0 else [INF]
        lo = [-INF] if True else lo
        lo = [-INF]; up = [INF]
        exl, exu = emu.exact_implied(a, integer, lo, up, rl, ru, 0.0, 0)
        b = emu.implied(a, integer, lo, up, rl, ru, 0.0, 0)
        m = emu.implied(a, integer, lo, up, rl, ru, 0.0, 0, mut=("M42",))
        kl = exl is not None and math.isfinite(m[0]) and Fr(m[0]) > exl
        ku = exu is not None and math.isfinite(m[1]) and Fr(m[1]) < exu
        print(a0, rl, ru, "build", b, "M42", m, "exact", (None if exl is None else emu.rd_(exl), None if exu is None else emu.ru_(exu)), "kill", kl or ku)
