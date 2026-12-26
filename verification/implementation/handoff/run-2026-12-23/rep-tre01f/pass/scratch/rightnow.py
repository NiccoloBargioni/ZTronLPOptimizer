"""rightnow.py <after folder>: for each model whose .optimal value the repair changes, what today's value is by HiGHS 1.16.1:
the optimum of the model at its defaults, at 1e-9, and whether today's own choice of whole numbers has a point as written."""
import sys, collections
from concurrent.futures import ThreadPoolExecutor
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk
from judge import read, near
from typed import fixed, mode
X = "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch/"
after = sys.argv[1]
def says(o, today, new):
    if o is None: return "none"
    return "today's" if near(o, today) else "the new one" if near(o, new) else "another (%.6g)" % o
for fam, models in (("planted", "plantedmixed.txt"), ("plantednr", "plantedmixed.txt"), ("hostile", "hostile.txt")):
    A = read(X + "before/" + fam + ".txt"); B = read(X + after + "/" + fam + ".txt"); M = {m.name: m for m in tk.read_models(X + "models/" + models)}
    todo = {}
    for q, a in A.items():
        b = B[q]
        if a["obj"] is None or b["obj"] is None or near(a["obj"], b["obj"]): continue
        if fam == "hostile" and q[0].startswith("planted"): continue
        todo.setdefault(q[0], []).append((q[1], a["status"], a["obj"], b["status"], b["obj"], [float(t) for t in a["x"].split(",")] if a["x"] not in ("-", "") else None))
    def one(k):
        m = M[k]; x = todo[k][0][5]
        return k, tk.highs(m, "default")[:2], tk.highs(m, mode)[:2], tk.highs(fixed(m, x), mode)[:2] if x else (None, None)
    with ThreadPoolExecutor(3) as p: R = [r for r in p.map(one, todo)]
    c = collections.Counter()
    for k, d, t, f in R:
        e = todo[k][0]; td, tt = says(d[1], e[2], e[4]), says(t[1], e[2], e[4]); w = "a point as written" if f[0] == "Optimal" else "empty as written"
        c[("default says " + td.split(" (")[0], "at 1e-9 " + tt.split(" (")[0], "today's whole numbers: " + w)] += 1
        print(fam, k, len(todo[k]), "searches", e[1], "%.9g" % e[2], "->", e[3], "%.9g" % e[4], "| default:", td, "| 1e-9:", tt, "|", w)
    print("==", fam, len(todo), "models")
    for k, v in c.most_common(): print("   ", v, *k, sep="  ")
