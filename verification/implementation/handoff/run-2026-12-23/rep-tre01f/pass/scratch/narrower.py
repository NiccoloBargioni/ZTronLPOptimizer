"""narrower.py <set>: what a narrower rule would answer, without a build: HiGHS 1.16.1 at 1e-9 on the model as the rule for incumbents reads it
(columns 1e-7, rows 1e-7 of their unit, rows of whole columns alone 1e-6 of it, all wider), with the ends that rule M1 gets on the model as
WRITTEN, run on, moved out by tau * max(1, |end|), as bounds beside. tau = inf is the rule as it is."""
import sys, math, collections, concurrent.futures as cf
from fractions import Fraction as F
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk, gen, least
from judge import read, refs
INF = tk.INF
RELATIVE = True
def narrowed(m, tau):
    l, u = list(m.l), list(m.u)
    for j in range(m.n):
        if not m.integer[j]: l[j], u[j] = l[j] - 1e-7, u[j] + 1e-7
    rows = []
    for lo, hi, es in m.rows:
        unit = min(1.0, max(abs(a) for _, a in es)); w = (1e-6 if all(m.integer[j] for j, _ in es) else 1e-7) * unit; rows.append((lo - w, hi + w, es))
    if tau is not None:
        L, U = least.run_on(m, 60)
        for j in range(m.n):
            if L[j] is not None:
                e = L[j] - F(tau) * (max(1, abs(L[j])) if RELATIVE else 1); e = float(math.ceil(e)) if m.integer[j] else float(e); l[j] = max(l[j], e)
            if U[j] is not None:
                e = U[j] + F(tau) * (max(1, abs(U[j])) if RELATIVE else 1); e = float(math.floor(e)) if m.integer[j] else float(e); u[j] = min(u[j], e)
            if l[j] > u[j]: l[j] = u[j] = m.l[j] if m.integer[j] else (l[j] + u[j]) / 2
    return tk.Model(m.name + "-n", m.c, l, u, m.integer, rows, m.sense, m.c0)
def ask(t):
    m, tau = t; s, o, x = tk.highs(narrowed(m, tau), "tight"); return s, o
def says(o, e): return "none" if o is None else "exact" if abs(o - e) <= 1e-5 * max(1, abs(e)) else "below" if o < e else "above"
if __name__ == "__main__":
    if len(sys.argv) > 2 and sys.argv[2] == "absolute": RELATIVE = False
    P = cf.ThreadPoolExecutor(4)
    if sys.argv[1] == "four":
        for m, e in zip(gen.FOUR, (4.25, 4.2499999991667, -3.333710875, 15.507575757325505)):
            print(m.name, "exact %.13g" % e, {("tau %g" % t if t else "the rule as it is"): "%s %s" % v for t, v in zip((None, 1e-6, 1e-5, 1e-4), P.map(ask, [(m, t) for t in (None, 1e-6, 1e-5, 1e-4)]))}, flush=True)
    elif sys.argv[1] == "siblings":
        S = gen.siblings(); ms = [gen.sibling(k, s) for k, s in enumerate(S)]
        for tau in (1e-6, 1e-5, None):
            R = list(P.map(ask, [(m, tau) for m in ms])); c = collections.Counter(says(o, gen.optimum(s)) for (_, o), s in zip(R, S)); print("siblings, tau", tau, dict(c), "statuses", dict(collections.Counter(s for s, _ in R)), [(S[k], R[k]) for k in range(len(S)) if says(R[k][1], gen.optimum(S[k])) in ("below", "above")][:3], flush=True)
    else:
        M = {m.name: m for f in ("plantedmixed", "hostile") for m in tk.read_models("models/%s.txt" % f)}
        for f in ("planted.txt", "plantednr.txt", "hostile.txt"):
            old, new = read("before/" + f), read("after6/" + f); L = {}
            for key, b in new.items():
                a = old.get(key)
                if a is None or key[0] not in M or b["obj"] is None or not b["full"].startswith("optimal"): continue
                if a["obj"] is None or abs(a["obj"] - b["obj"]) > 1e-6 * max(1, abs(b["obj"])): L[key[0]] = b["obj"]
            names = sorted(L)
            for tau in (1e-6, 1e-5, None):
                R = list(P.map(ask, [(M[n], tau) for n in names])); c = collections.Counter(says(o, L[n]) for (_, o), n in zip(R, names)); print(f, "models moved", len(names), "tau", tau, "against build 6's value:", dict(c), [(n, L[n], r) for n, r in zip(names, R) if says(r[1], L[n]) != "exact"][:6], flush=True)
