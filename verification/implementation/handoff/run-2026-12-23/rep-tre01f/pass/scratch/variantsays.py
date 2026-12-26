"""variantsays.py: the variants (the bound of x4 only where x0 = 0): the exact optimum, the value of the first search (from the warning of the
second) and the answer of build 6; what HiGHS says at its defaults, with presolve and without; what the narrower rule would say."""
import sys, re, collections, concurrent.futures as cf
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk, gen, variant, narrower
from judge import read
S = gen.siblings(); A = read("variant.out"); C = collections.Counter(); T = []
def rel(o, e): return narrower.says(o, e)
for k, s in enumerate(S):
    a = A[("var-%d" % k, "primal+det")]; e = gen.optimum(s); w = a["warn"] or ""
    g = re.search(r"first search end\w* (?:at|with)?[^0-9-]*(-?[0-9.]+(?:e-?[0-9]+)?)", w); first = float(g.group(1)) if g else a["obj"]
    C[("first search (today's answer) " + rel(first, e), "build 6 " + rel(a["obj"], e), a["full"])] += 1
    if rel(first, e) == "exact" and rel(a["obj"], e) != "exact": T.append(k)
for q, v in C.most_common(): print(v, q)
print("right today and wrong on build 6:", len(T)); sys.stdout.flush()
tk.OPTS["default, no presolve"] = tk.OPTS["default"] + "presolve = off\n"; P = cf.ThreadPoolExecutor(4)
for mode in ("default", "default, no presolve"):
    R = list(P.map(lambda k: tk.highs(variant.variant(gen.sibling(k, S[k]), "v%d" % k), mode)[:2], T)); print("HiGHS", mode, "on these:", dict(collections.Counter(rel(o, gen.optimum(S[k])) for (_, o), k in zip(R, T))), flush=True)
for tau in (1e-6, None):
    R = list(P.map(narrower.ask, [(variant.variant(gen.sibling(k, S[k]), "v%d" % k), tau) for k in T])); print("the rule, tau", tau, "on these:", dict(collections.Counter(rel(o, gen.optimum(S[k])) for (_, o), k in zip(R, T))), flush=True)
