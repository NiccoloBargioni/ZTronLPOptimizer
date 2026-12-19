# Rows declined by sigma alone after a substitution: would sigma with rowShift in its magnitude take them, and is the true distance then within rho?
import sys, collections
sys.path.insert(0, ".")
from fractions import Fraction as F
import f_analyse_lib as A
c = collections.defaultdict(collections.Counter)
for r in A.rows(sys.argv[1]):
    if r["pas"] != 1 or r["verdict"] != "N": continue
    s = A.analyse(r)["U"]
    if s is None or A.reason(s) != "sigma": continue
    fam = r["id"].split("-")[0]
    shift = sum(abs(a * v) for a, on, lo, hi, v in r["ent"] if not on)
    sigma2 = max(s["sigma"], 1e-12 * shift)
    c[fam]["declined by sigma alone"] += 1
    if abs(s["d_comp"]) <= sigma2 and abs(s["d_comp"]) + s["E"] <= s["rho"]:
        c[fam]["taken with rowShift in sigma"] += 1
        if abs(s["d_true"]) > F(s["rho"]): c[fam]["... but true distance beyond rho"] += 1
        c[fam]["... largest true |d|/rho"] = max(c[fam]["... largest true |d|/rho"], float(abs(s["d_true"]) / F(s["rho"])))
for fam, v in c.items(): print(fam, dict(v))
