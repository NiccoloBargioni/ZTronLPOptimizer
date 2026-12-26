import sys, collections, concurrent.futures as cf
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk, gen, variant, narrower
from judge import read
tk.OPTS["default, no presolve"] = tk.OPTS["default"] + "presolve = off\n"; P = cf.ThreadPoolExecutor(4)
M = {m.name: m for m in tk.read_models("models/plantedmixed.txt")}
for k in (52, 63, 85, 155, 406, 772, 778, 793, 980):
    print(k, [("%s %.9g" % t if t[1] is not None else t[0]) for t in P.map(lambda q: tk.highs(M["plantedmixed-%d" % k], q)[:2], ("default", "default, no presolve", "tight"))])
S = gen.siblings(); A = read("variant.out"); low = [k for k, s in enumerate(S) if narrower.says(A[("var-%d" % k, "primal+det")]["obj"], gen.optimum(s)) == "below"]
print("variants below on the package:", len(low), "with a warning of a second search:", sum(A[("var-%d" % k, "primal+det")]["warn"] not in ("-", "", None) for k in low), "admitted by the rule:", sum(A[("var-%d" % k, "primal+det")]["admits"] == "1" for k in low), "by the checker:", sum(A[("var-%d" % k, "primal+det")]["checker"] == "1" for k in low))
gaps = [(gen.optimum(s) - 0, A[("var-%d" % k, "primal+det")]["obj"]) for k, s in enumerate(S)]
print("above, largest relative distance:", max((o - e) / abs(e) for e, o in gaps))
for mode in ("default", "default, no presolve", "tight"):
    R = list(P.map(lambda k: tk.highs(variant.variant(gen.sibling(k, S[k]), "v%d" % k), mode)[:2], low)); print("HiGHS", mode, dict(collections.Counter(narrower.says(o, gen.optimum(S[k])) for (_, o), k in zip(R, low))), dict(collections.Counter(s for s, _ in R)), flush=True)
