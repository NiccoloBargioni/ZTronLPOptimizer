import sys, collections
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk, ends3, ends6, separate, gen
from judge import read
S = gen.siblings(); sets = []
for n, cs in (("variant.out", ("primal+det",)), ("variant-final.out", ("primal+det", "dual+det")), ("variant-c2b4.out", ("primal+det", "dual+det"))):
    D = read(n)
    for c in cs: sets.append(frozenset(k for k, s in enumerate(S) if D[("var-%d" % k, c)]["obj"] < gen.optimum(s) - 1e-5 * max(1, abs(gen.optimum(s)))))
print("the five sets are one:", len(set(sets)) == 1, [len(s) for s in sets])
M = {m.name: m for f in ("plantedmixed", "hostile") for m in tk.read_models("models/%s.txt" % f)}; R = collections.OrderedDict()
for f in ("planted", "plantednr", "hostile"):
    A, B = read("before/%s.txt" % f), read("after-c2b4/%s.txt" % f)
    for k, a in A.items():
        b = B[k]
        if (a["obj"] == b["obj"] and a["full"] == b["full"]) or (f == "hostile" and k[0].startswith("planted")): continue
        m = M[k[0]]; R.setdefault(k[0], []).append((a["full"], a["obj"], b["full"], b["obj"], ends3.beyond(m, separate.pt(b), ends6.ends(m))))
def val(L, i): return ", ".join(sorted({("f " if l[i].startswith("feasible") else "") + "%.8g" % l[i + 1] for l in L}))
def key(n): return (1, int(n.split("-")[1])) if n.startswith("hair") else (0, int(n.split("-")[1]))
rows = ["  | %s | %d | %s | %s | %.2g |" % (n.replace("plantedmixed-", ""), len(L), val(L, 0), val(L, 2), max(l[4] for l in L)) for n, L in sorted(R.items(), key=lambda p: key(p[0]))]
print(len(rows), "models", sum(len(L) for L in R.values()), "searches; now optimal in all:", all(l[2] == "optimal" for L in R.values() for l in L))
t = open("sections13.md").read()
def rep(old, new):
    global t
    assert t.count(old) == 1, (t.count(old), old[:70]); t = t.replace(old, new)
rep("| model | searches | before | now | beyond an end by at most |\n|---|---|---|---|---|\n@@TABLE@@\n", "  | model | searches | before | now | beyond an end by at most |\n  |---|---|---|---|---|\n" + "\n".join(rows) + "\n")
rep("same code, with three wrong numbers in comments and one test case less.", "same code, with wrong numbers in three comments and one test case less.")
rep("the same 230 models on build 6 and on builds 1 to 4 of this cycle, and the same 230 by the dual simplex.", "230 on build 6 and on builds 1 to 4 of this cycle; by my runner one and the same set of models on build 6, on builds 3 and 4, and there by the dual simplex too.")
rep("The first search alone, which is the state before the kit, has nothing that would take `.optimal` from it.", "The first search alone calls it `.optimal`, and so must the state before the kit, which has no second one (by reasoning: it was not run on these models).")
rep("about ten lines in `offerFromInside`, and the strip shrinks from 1.4e-7 to about 1e-9.", "about ten lines in `offerFromInside`, and the strip would shrink from about 1e-7 to about 1e-9 (an estimate).")
rep("(build 4 against the state before; the healthy and the own ones are the same in status, objective, nodes and iterations)", "(build 4 against the state before; \"the same\" is status, objective to the last digit, nodes and iterations)")
open("sections13-final.md", "w").write(t)
b = open("report-first-cycle.md").read(); i = b.index("**Kit held: `kits/REP-held`")
top = "**Second cycle: take `kits/REP-final3`, sections 13 to 22. What follows here, down to section 12, is the first cycle's and stands as it was handed in at 18:22 UTC.**\n\n"
open("/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/report.md", "w").write(b[:i] + top + b[i:].rstrip("\n") + "\n" + t)
