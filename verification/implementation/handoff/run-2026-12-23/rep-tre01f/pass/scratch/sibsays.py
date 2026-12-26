"""sibsays.py: HiGHS 1.16.1 at its defaults, with its presolve and without, on every sibling of seed 1305 that build 6 answers wrongly."""
import sys, collections, concurrent.futures as cf
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk, gen
from judge import read
A = read("decide.out"); S = gen.siblings()
tk.OPTS["default, no presolve"] = tk.OPTS["default"] + "presolve = off\n"
wrong = [k for k, s in enumerate(S) if A[("sib-%d" % k, "primal+det")]["full"].startswith("optimal") and abs(float(A[("sib-%d" % k, "primal+det")]["obj"]) - gen.optimum(s)) > 1e-5 * max(1, abs(gen.optimum(s)))]
print("wrong on build 6, primal engine, one worker:", len(wrong), collections.Counter(S[k][2] for k in wrong), "below the optimum:", sum(float(A[("sib-%d" % k, "primal+det")]["obj"]) < gen.optimum(S[k]) for k in wrong), flush=True)
def one(k):
    out = []
    for mode in ("default", "default, no presolve"):
        s, o, x = tk.highs(gen.sibling(k, S[k]), mode); e = gen.optimum(S[k])
        out.append("exact" if o is not None and abs(o - e) <= 1e-5 * max(1, abs(e)) else s if o is None else "below" if o < e else "above")
    return k, out
C = [collections.Counter(), collections.Counter()]; L = []
with cf.ThreadPoolExecutor(3) as pool:
    for k, out in pool.map(one, wrong):
        for c, w in zip(C, out): c[w] += 1
        if out[0] != "exact" or out[1] != "exact": L.append((k, S[k], out))
print("HiGHS default:", dict(C[0])); print("HiGHS default, no presolve:", dict(C[1])); print("first not exact:", L[:8]); print("not exact, by entry:", collections.Counter(s[2] for _, s, _ in L), "by end - turn:", sorted(collections.Counter(s[0] - s[1] for _, s, _ in L).items())[:12])
