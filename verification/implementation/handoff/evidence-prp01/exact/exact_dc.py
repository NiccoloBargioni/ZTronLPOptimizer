# D-C (one-pass E' over stored entries): the row 1*x + 5*x <= 5.9999993, x continuous in [1, 10],
# stored as two entries of one column, tau 1e-7. Exact E' of each entry (the other entry kept)
# and the exact implied upper bounds, rounded up. Run: python3 -I -B exact_dc.py
import sys, math
sys.dont_write_bytecode = True
sys.path.insert(0, '.')
import emu
INF = math.inf
a = [1.0, 5.0]; integer = [False, False]; lo = [1.0, 1.0]; up = [10.0, 10.0]
for e in (0, 1):
    ex = emu.exact_E(a, integer, lo, up, 1e-7, True, e)
    el, eu = emu.exact_implied(a, integer, lo, up, -INF, 5.9999993, 1e-7, e)
    print(f"entry {e}: RU(exact E'min) = {emu.ru_(ex)!r}, RU(exact implied upper) = {emu.ru_(eu)!r}; build E' {emu.E(a, integer, lo, up, 1e-7, True, e)!r}, implied {emu.implied(a, integer, lo, up, -INF, 5.9999993, 1e-7, e)}")
# what E' would be with the whole column left out (mutant M09): only u_i, tau
print("E' with the column left out (M09):", emu.E([1.0], [False], [1.0], [10.0], 1e-7, True, 0))
