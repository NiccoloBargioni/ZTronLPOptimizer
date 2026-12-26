"""m831.py: model 831 on the reference's own problem (every side moved out by 1e-7 of the row's unit, HiGHS at 1e-9), whole and
with its integer columns at the values of the new answer; and the new point's misses in exact arithmetic."""
import sys
from fractions import Fraction as Fr
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk
from judge import read
X = "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch/"; INF = tk.INF
m = {m.name: m for m in tk.read_models(X + "models/plantedmixed.txt")}["plantedmixed-831"]
x = [float(t) for t in read(X + "after6/planted.txt")[("plantedmixed-831", "primal+det")]["x"].split(",")]
print("rows", len(m.rows), "columns", m.n, "integer", [j for j in range(m.n) if m.integer[j]], "x", x)
d = 1e-7
def wide(m, fix=None):
    l, u = [], []
    for j in range(m.n):
        if m.integer[j]: a, b = m.l[j], m.u[j]
        else: a, b = m.l[j] - d if m.l[j] > -INF else -INF, m.u[j] + d if m.u[j] < INF else INF
        if fix is not None and m.integer[j]: a = b = float(round(fix[j]))
        l.append(a); u.append(b)
    rows = []
    for lo, hi, es in m.rows:
        unit = min(1.0, max(abs(a) for _, a in es))
        rows.append((lo - d * unit if lo > -INF else -INF, hi + d * unit if hi < INF else INF, es))
    return tk.Model("w831", m.c, l, u, [False] * m.n if fix is not None else m.integer, rows, m.sense, m.c0)
for mode in tk.OPTS:
    print(mode, "whole model, sides as read:", tk.highs(wide(m), mode)[:2], "| whole numbers of the new answer:", tk.highs(wide(m, x), mode)[:2])
D = Fr(1, 10**7)
for i, (lo, hi, es) in enumerate(m.rows):
    unit = min(Fr(1), max(abs(Fr(a)) for _, a in es)); act = sum(Fr(a) * Fr(x[j]) for j, a in es); size = sum(abs(Fr(a) * Fr(x[j])) for j, a in es)
    miss = max(Fr(lo) - act if lo > -INF else Fr(0), act - Fr(hi) if hi < INF else Fr(0), Fr(0))
    if miss > 0: print("row", i, "misses by", float(miss), "= %.6f of the plain part" % float(miss / (D * unit)), "| the rule's rounding part 2.2e-12 x size =", float(size) * 2.2e-12, "| one ulp of the size", float(size) * 2.0**-52)
