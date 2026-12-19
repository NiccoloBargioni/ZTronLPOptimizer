# Where |d_true - d_computed| exceeds E: by how much, relative to d and to rho.
import sys, collections
sys.path.insert(0, "/private/tmp/claude-501/s/917492272677/scratchpad/review-pre08/probes")
from fractions import Fraction as F
import f_analyse_lib as A
worst = []
n = 0
for r in A.rows(sys.argv[1]):
    if "planted" not in r["id"] and r["pas"] != 1: continue
    res = A.analyse(r)
    for k, s in res.items():
        if s is None: continue
        if abs(s["d_hi"]) > 1e-7: continue      # not a candidate: the code never computes d
        gap = abs(s["d_true"] - F(s["d_comp"])) - F(s["E"])
        if gap > 0:
            n += 1
            rel_d = float(gap / abs(F(s["d_comp"]))) if s["d_comp"] else float("inf")
            rel_rho = float(gap / F(s["rho"])) if s["rho"] not in (0, float("inf")) else float("nan")
            worst.append((rel_rho, rel_d, float(gap), r["id"], r["row"], r["pas"], k, r["verdict"], s["d_comp"], s["E"], float(s["d_true"]), s["rho"]))
worst.sort(reverse=True)
print("cases", n)
for w in worst[:6]: print(w)
print("largest gap relative to d_comp:", max((w[1] for w in worst), default=None))
