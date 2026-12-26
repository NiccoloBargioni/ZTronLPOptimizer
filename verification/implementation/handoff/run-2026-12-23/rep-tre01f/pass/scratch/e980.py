import sys
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk, gen, least, separate, ends as E
from fractions import Fraction as F
from judge import read
M = {m.name: m for f in ("plantedmixed", "hostile") for m in tk.read_models("models/%s.txt" % f)}
m = M["plantedmixed-980"]
print("n", m.n, "ints", sorted(m.ints) if hasattr(m, "ints") else m.__dict__.keys())
for i, r in enumerate(m.rows): print(i, r)
print("l", m.l); print("u", m.u)
lo, hi = E.ends(m); el, eh = least.run_on(m, 60)[:2]
A = read("after6/planted.txt")
for cfg in ("primal+det", "dual+det"):
    b = A[(m.name, cfg)]; x = separate.pt(b); print(cfg, b["obj"], b["nodes"], b["warn"])
    for j, v in enumerate(x):
        print("  x%d = %.12g  ends proto [%.12g, %.12g] exact [%.12g, %.12g] beyond %.3g / %.3g" % (j, v, lo[j], hi[j], float(el[j]), float(eh[j]), max(lo[j]-v, v-hi[j], 0), max(float(el[j]-F(v)), float(F(v)-eh[j]), 0)))
