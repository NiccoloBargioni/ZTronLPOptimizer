# Exact check, in fractions, of every scaled entry: the stored (C.value, C.low, E) bounds the
# exact quotient alpha_k / alpha_j for every alpha_k within e_k of v_k + l_k and every alpha_j
# within e of v + l (the four corners suffice: a linear-fractional function whose denominator
# keeps its sign takes its extremes at the vertices of the box).
import sys, struct
from fractions import Fraction as F
def d(h): return struct.unpack(">d", bytes.fromhex(h.rjust(16, "0")))[0]
rows = set(); entries = 0; bad = 0; worst_ratio = 0.0; tight = None; own_rows_logical = set()
for line in open(sys.argv[1]):
    p = line.split()
    name, col, which = p[1], p[2], p[3]
    v, l, e, vk, lk, ek, cv, cl, E = (F(d(h)) for h in p[4:13])
    same = p[13] == "1"
    rows.add((name, col)); entries += 1
    if not same:
        print("ORDER", line.strip()); bad += 1; continue
    A = v + l
    if (which.startswith("s") and which[1:] == col):
        # the own column: must be stored as exactly (1, 0, 0)
        if (cv, cl, E) != (1, 0, 0): print("OWN", line.strip()); bad += 1
        continue
    if which.startswith("l"):
        pass
    C = cv + cl
    assert abs(A) > e, line
    worst = F(0)
    for sk in (-1, 1):
        for sj in (-1, 1):
            ak, aj = vk + lk + sk * ek, A + sj * e
            assert aj != 0 and (aj > 0) == (A > 0)
            dev = abs(ak / aj - C)
            worst = max(worst, dev)
    if worst > E:
        print("VIOLATED", line.strip(), float(worst), float(E)); bad += 1
    elif E > 0:
        r = float(worst / E)
        if r > worst_ratio: worst_ratio, tight = r, line.strip()
print(f"rows {len(rows)} entries {entries} violated-or-bad {bad} largest worst/E {worst_ratio}")
print("tightest:", tight)
