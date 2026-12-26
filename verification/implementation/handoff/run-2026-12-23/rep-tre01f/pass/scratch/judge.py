"""judge.py <answers> [family ...]: each answer against the own rule's optimum (ref/<family>-own2.txt: HiGHS at 1e-9 on the
model with every side moved out by what the rule for incumbents allows at the row's unit), for the families of hostile.txt."""
import collections, sys
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk
GAP = 1e-4
def near(a, b): return abs(a - b) <= GAP * max(1.0, abs(a), abs(b))
def read(p):
    out = collections.OrderedDict()
    for l in open(p, encoding="utf-8"):
        f = l.rstrip("\n").split("\t")
        out[(f[0], f[1])] = dict(status=f[2].split("(")[0], full=f[2], obj=None if f[3] == "-" else float(f[3]), bound=f[4],
                                 nodes=int(f[5]), iters=int(f[6]), sec=float(f[11]), admits=f[12], checker=f[13], kinds=f[16], x=f[17], warn=f[18])
    return out
def refs(fam, suffix="own2"):
    out = {}
    for line in open(f"/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch/ref/{fam}-{suffix}.txt"):
        a = line.rstrip("\n").split("|")
        out[a[0]] = (a[1], None if a[2] == "-" else float(a[2]))
    return out
def kind(a, r):
    if r[0] not in ("Optimal", "Infeasible"): return "own not known"
    if a["status"] == "infeasible": return "infeasible = own" if r[0] == "Infeasible" else "infeasible, own has a point"
    if a["status"] in ("optimal", "feasible"):
        s = a["status"]
        if r[0] == "Infeasible": return s + ", own infeasible"
        if near(a["obj"], r[1]): return s + " = own"
        return s + (", WORSE than own" if a["obj"] > r[1] else ", better than own")
    return a["full"]
if __name__ == "__main__":
    A = read(sys.argv[1]); fams = sys.argv[2:] or None
    R = {}
    tot = collections.defaultdict(collections.Counter); listed = []
    for (n, e), a in A.items():
        fam = n.rsplit("-", 1)[0]
        if fams and fam not in fams: continue
        if fam not in R:
            try: R[fam] = refs(fam)
            except FileNotFoundError: R[fam] = {}
        if n not in R[fam]: continue
        k = kind(a, R[fam][n]); tot[e][k] += 1; tot[fam + " " + e][k] += 1
        if "WORSE" in k or "better" in k or "own infeasible" in k: listed.append((n, e, a["full"], a["obj"], a["admits"], a["checker"], a["kinds"], R[fam][n][1], k))
    for k in tot: print(k, dict(tot[k]))
    for l in listed: print(*l)
