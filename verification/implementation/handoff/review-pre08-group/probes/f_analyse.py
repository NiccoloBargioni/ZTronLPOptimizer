# Exact arithmetic (fractions) on the dumps of Pre08Probes: which rows that are forcing does P3 decline, and why.
import sys, collections
from fractions import Fraction as F
fh = float.fromhex
INF = float("inf")

def rows(path):
    cur = None
    for line in open(path):
        p = line.split()
        if p[0] == "R":
            if cur: yield cur
            cur = dict(id=p[1], pas=int(p[2]), row=int(p[3]), verdict=p[4], vals=[fh(v) for v in p[5:]], ent=[])
        elif p[0] == "E":
            cur["ent"].append((fh(p[1]), p[2] == "1", fh(p[3]), fh(p[4]), fh(p[5])))
    if cur: yield cur

def analyse(r):
    lrl, lru, wrl, wru, rlR, ruR, minE, maxE, minA, minLow, maxA, maxLow, tau = r["vals"]
    shift = sum(F(a) * F(v) for a, act, lo, hi, v in r["ent"] if not act and a != 0)
    act = [(a, lo, hi) for a, on, lo, hi, v in r["ent"] if on and a != 0]
    res = {}
    for side in ("U", "L"):
        atMin = side == "U"
        wb = wru if atMin else wrl
        lb = lru if atMin else lrl
        bs = [(a, (lo if (a > 0) == atMin else hi)) for a, lo, hi in act]
        if wb in (INF, -INF) or any(b in (INF, -INF) for a, b in bs) or any(abs(a * b) > 1e15 for a, b in bs):
            res[side] = None; continue
        true_bound = F(lb) - shift
        ext = sum(F(a) * F(b) for a, b in bs)               # exact L (upper side) or U (lower side)
        d_true = (ext - true_bound) if atMin else (true_bound - ext)   # > 0 missed, < 0 slack
        sigma = 1e-12 * max(abs(wb), sum(abs(a * b) for a, b in bs))
        rho = 1e-10 * min([abs(a) * max(1.0, abs(b)) for a, b in bs], default=INF)
        # the other side at the forced point
        ob = wrl if atMin else wru
        other_ok = True
        if ob not in (INF, -INF):
            other_true = F(lrl if atMin else lru) - shift
            other_ok = (other_true <= ext + F(tau)) if atMin else (other_true >= ext - F(tau))
        hi_part = minA if atMin else maxA
        low = minLow if atMin else maxLow
        d_hi = (hi_part - wb) if atMin else (wb - hi_part)
        d_comp = d_hi + low if atMin else d_hi - low
        E = (ruR + minE) if atMin else (rlR + maxE)
        res[side] = dict(d_true=d_true, sigma=sigma, rho=rho, other_ok=other_ok, d_hi=d_hi, d_comp=d_comp, E=E,
                         bound_rounding=(ruR if atMin else rlR), sum_err=(minE if atMin else maxE))
    return res

def reason(s):
    if abs(s["d_hi"]) > 1e-7: return "first test (|d| on the high parts > 1e-7)"
    if not s["other_ok"]: return "other side"
    if abs(s["d_comp"]) > s["sigma"]: return "sigma"
    if abs(s["d_comp"]) + s["E"] > s["rho"]:
        if abs(s["d_comp"]) > s["rho"]: return "rho: |d| alone above rho"
        return "rho: |d| + E above rho (E=%s)" % ("bound rounding" if s["bound_rounding"] >= s["sum_err"] else "sum allowance")
    return "?"

def report(path, final_only=False):
    fam = collections.defaultdict(lambda: collections.Counter())
    examples = collections.defaultdict(list)
    for r in rows(path):
        name = r["id"].split("-")[0].rstrip("0123456789") if "planted" in r["id"] else r["id"].split("-")[0]
        if "planted" not in r["id"] and r["pas"] != 1: continue
        res = analyse(r)
        c = fam[name]
        c["states"] += 1
        exact = [k for k, s in res.items() if s and s["d_true"] == 0 and s["other_ok"]]
        within = [k for k, s in res.items() if s and abs(s["d_true"]) <= F(s["sigma"]) and abs(s["d_true"]) <= F(s["rho"]) and s["other_ok"]]
        if r["verdict"] != "N": c["taken"] += 1
        if exact:
            c["exactly forcing"] += 1
            if r["verdict"] == "N":
                c["exactly forcing, declined"] += 1
                c["exactly forcing, declined, final state" if r["pas"] == 99 else "exactly forcing, declined, mid pass"] += 1
                c["  why: " + reason(res[exact[0]])] += 1
                if len(examples[name]) < 3: examples[name].append((r["id"], r["row"], r["pas"], {k: (float(v) if isinstance(v, F) else v) for k, v in res[exact[0]].items()}))
        if within:
            c["within sigma and rho on the true numbers"] += 1
            if r["verdict"] == "N":
                c["within, declined"] += 1
                c["  within-why: " + reason(res[within[0]])] += 1
        if "planted" not in r["id"]:
            # every generated row is forcing at upper as written in decimals
            s = res["U"]
            if s is None: c["unknown side"] += 1; continue
            if r["verdict"] == "N":
                c["decimal-forcing, declined"] += 1
                c["  dec-why: " + reason(s)] += 1
                if len(examples[name]) < 2: examples[name].append((r["id"], {k: (float(v) if isinstance(v, F) else v) for k, v in s.items()}))
            if r["verdict"] == "N" and s["d_true"] == 0: c["decimal: declined though exact"] += 1
            if s["d_true"] < 0 and r["verdict"] == "U": c["decimal: taken with true slack"] += 1
            if s["d_true"] > 0 and r["verdict"] == "U": c["decimal: taken though truly missed"] += 1
            if r["verdict"] == "U" and (abs(s["d_true"]) > F(s["rho"]) or abs(s["d_true"]) > F(s["sigma"])): c["decimal: TAKEN BEYOND rho or sigma (true)"] += 1
        else:
            for k, s in res.items():
                if s and r["verdict"] == k and (abs(s["d_true"]) > F(s["rho"]) or abs(s["d_true"]) > F(s["sigma"])): c["TAKEN BEYOND rho or sigma (true)"] += 1
    for name in fam:
        print("==", name)
        for k, v in sorted(fam[name].items()): print("   %-60s %d" % (k, v))
        for e in examples[name]: print("   e.g.", e)

report(sys.argv[1])
