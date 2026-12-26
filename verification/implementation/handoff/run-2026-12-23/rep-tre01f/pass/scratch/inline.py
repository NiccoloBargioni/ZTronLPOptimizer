import sys
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk, ends2, separate, least
from fractions import Fraction as F
from judge import read
new = sys.argv[1]; M = {m.name: m for f in ("plantedmixed", "hostile") for m in tk.read_models("models/%s.txt" % f)}; D = []
for fam in ("planted", "plantednr", "hostile"):
    A, C = read("before/%s.txt" % fam), read("%s/%s.txt" % (new, fam))
    for q, a in A.items():
        c = C[q]
        if c["obj"] is None or (a["obj"] is not None and abs(a["obj"] - c["obj"]) <= 1e-6 * max(1, abs(a["obj"]))): continue
        x = separate.pt(c); D.append((ends2.beyond(M[q[0]], x, ends2.ends(M[q[0]])), separate.dist([F(v) for v in x], least.run_on(M[q[0]], 60)), q, a["obj"], c["obj"], c["admits"], c["checker"]))
D.sort(key=lambda d: d[0]); print(len(D), "searches moved, of", len({d[2][0] for d in D}), "models; furthest", D[-1][:3], "in fractions", max(d[1] for d in D)); print("the rule admits", sum(int(d[5]) for d in D), "the checker accepts", sum(int(d[6]) for d in D))
