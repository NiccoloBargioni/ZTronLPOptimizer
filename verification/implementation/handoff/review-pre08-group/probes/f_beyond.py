# Rows P3 takes although the true distance (exact, on the doubles) is beyond sigma or rho: which of the two, and by how much.
import sys, collections
sys.path.insert(0, "/private/tmp/claude-501/s/917492272677/scratchpad/review-pre08/probes")
from fractions import Fraction as F
import f_analyse_lib as A
c = collections.Counter(); worst_rho = (0, None); worst_sig = (0, None)
for r in A.rows(sys.argv[1]):
    if "planted" not in r["id"] and r["pas"] != 1: continue
    res = A.analyse(r)
    k = r["verdict"]
    if k == "N" or res[k] is None: continue
    s = res[k]
    c["taken"] += 1
    if abs(s["d_true"]) > F(s["rho"]):
        c["beyond rho"] += 1
        q = float(abs(s["d_true"]) / F(s["rho"]))
        if q > worst_rho[0]: worst_rho = (q, (r["id"], {k2: (float(v) if isinstance(v, F) else v) for k2, v in s.items()}))
    if abs(s["d_true"]) > F(s["sigma"]):
        c["beyond sigma"] += 1
        q = float(abs(s["d_true"]) / F(s["sigma"])) if s["sigma"] else float("inf")
        if q > worst_sig[0]: worst_sig = (q, (r["id"], {k2: (float(v) if isinstance(v, F) else v) for k2, v in s.items()}))
    if abs(s["d_true"] - F(s["d_comp"])) > F(s["E"]): c["|d_true - d_comp| > E  (E does not cover)"] += 1
print(dict(c)); print("worst rho ratio", worst_rho); print("worst sigma ratio", worst_sig)
