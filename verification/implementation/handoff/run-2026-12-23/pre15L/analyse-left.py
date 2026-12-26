#!/usr/bin/env python3
# analyse-left.py <log> [<log> ...]: the lines LEFT and LEFTPRE of the probes of item 106.
# For each family and engine: the answers of the three ways by class, the default reading
# against `.left`, what is lost and gained by seed, and the objectives against the reference.
#   E       optimal, every row met to the rounding of its side (1e-12 of max(1, side)), no
#           reduced cost on a bound its column is not on
#   T       optimal, rows met to 1e-7, no such reduced cost
#   Wrows   optimal with a row or a bound missed by more than 1e-7
#   Wsigns  optimal with a reduced cost, beyond 1e-7 and its own rounding, on no bound of its column
#   F       no answer (any other status)
import sys, math, collections

A = {}      # (family, model, engine, way) -> dict
PRE = {}    # (family, model, way) -> (outcome, fired, columns, rows)
for path in sys.argv[1:]:
    for l in open(path, encoding="utf-8", errors="replace"):
        f = l.rstrip("\n").split("\t")
        if f[0] == "LEFT" and len(f) == 14:
            A[(f[1], int(f[2]), f[3], f[4])] = dict(
                status=f[5], obj=float(f[6]), ref=float(f[7]), rows=float(f[8]), bounds=float(f[9]),
                size=float(f[10]), signs=int(f[11]), largest=float(f[12]), relative=float(f[13]))
        elif f[0] == "LEFTPRE" and len(f) == 8:
            PRE[(f[1], int(f[2]), f[3])] = (f[4], int(f[5]), int(f[6]), int(f[7]))

def cls(a):
    if a is None: return "-"
    if a["status"] != "optimal": return "F"
    if a["rows"] > 1e-7 * (1 + 1e-6) or a["bounds"] > 1e-7 * (1 + 1e-6): return "Wrows"
    if a["signs"] != 0: return "Wsigns"
    if a["rows"] <= 1e-12 * max(1.0, a["size"]): return "E"
    return "T"

def same(x, y): return abs(x - y) <= 1e-6 * max(1.0, abs(y))
good = ("E", "T")
families = sorted({k[0] for k in A})
for fam in families:
    models = sorted({k[1] for k in A if k[0] == fam})
    engines = sorted({k[2] for k in A if k[0] == fam})
    print(f"==== family {fam}: {len(models)} models, engines {engines}")
    # presolve: what each reading takes
    for way in ("b", "c"):
        rows = [PRE[k] for k in PRE if k[0] == fam and k[2] == way]
        if rows:
            out = collections.Counter(r[0] for r in rows)
            print(f"  presolve {way}: outcomes {dict(out)}, P8 fired {sum(r[1] for r in rows)}, columns removed {sum(r[2] for r in rows)}, rows removed {sum(r[3] for r in rows)}")
    diff = [m for m in models if (fam, m, "b") in PRE and (fam, m, "c") in PRE and PRE[(fam, m, "b")] != PRE[(fam, m, "c")]]
    if PRE: print(f"  models whose presolve differs between the readings: {len(diff)} {diff[:30]}")
    # the best exact answer of a model, over every engine and way (minimisation and maximisation alike: the
    # reference decides where there is one)
    has_ref = any(not math.isnan(A[k]["ref"]) for k in A if k[0] == fam)
    for eng in engines:
        get = lambda m, w: A.get((fam, m, eng, w))
        for way in ("b", "c", "none"):
            c = collections.Counter(cls(get(m, way)) for m in models)
            line = f"  {eng:8s} {way:4s}: " + ", ".join(f"{k} {c[k]}" for k in ("E", "T", "Wrows", "Wsigns", "F") if c[k])
            if has_ref:
                opt = [m for m in models if get(m, way) and get(m, way)["status"] == "optimal"]
                off = [m for m in opt if not same(get(m, way)["obj"], get(m, way)["ref"])]
                line += f"; optimal {len(opt)}, objective off the planted one on {len(off)} {off[:12]}"
            print(line)
        tab = collections.Counter((cls(get(m, "b")), cls(get(m, "c"))) for m in models)
        print(f"  {eng:8s} (b, c): " + ", ".join(f"{k[0]}>{k[1]} {v}" for k, v in sorted(tab.items())))
        lost = [m for m in models if cls(get(m, "b")) in good and cls(get(m, "c")) not in good]
        gained = [m for m in models if cls(get(m, "b")) not in good and cls(get(m, "c")) in good]
        print(f"  {eng:8s} holds under b and not under c: {len(lost)} {lost}")
        for m in lost[:40]:
            b, c, n = get(m, "b"), get(m, "c"), get(m, "none")
            print(f"      {m}: b {cls(b)} {b['obj']:.12g} rows {b['rows']:.3g} | c {cls(c)} {c['status']} {c['obj']:.12g} rows {c['rows']:.3g} signs {c['signs']} | none {cls(n)} {n['status'] if n else '-'} {n['obj'] if n else float('nan'):.12g}")
        print(f"  {eng:8s} holds under c and not under b: {len(gained)} {gained[:60]}")
        # both hold: the objectives
        both = [m for m in models if cls(get(m, "b")) in good and cls(get(m, "c")) in good]
        apart = [m for m in both if not same(get(m, "b")["obj"], get(m, "c")["obj"])]
        print(f"  {eng:8s} both hold: {len(both)}; objectives apart on {len(apart)} {apart[:20]}")
        for m in apart[:12]:
            b, c = get(m, "b"), get(m, "c")
            print(f"      {m}: b {cls(b)} {b['obj']:.12g} rows {b['rows']:.3g} | c {cls(c)} {c['obj']:.12g} rows {c['rows']:.3g}")
        # an optimal answer with an objective above an exact answer of the same model is not optimal
        # (minimisation; the families without a reference minimise)
        if not has_ref:
            for way in ("b", "c", "none"):
                worse = []
                for m in models:
                    a = get(m, way)
                    if not a or a["status"] != "optimal": continue
                    exact = [A[k]["obj"] for k in A if k[0] == fam and k[1] == m and cls(A[k]) == "E"]
                    if exact and a["obj"] > min(exact) + 1e-6 * max(1.0, abs(min(exact))): worse.append(m)
                print(f"  {eng:8s} {way:4s}: optimal above an exact answer of the same model: {len(worse)} {worse[:25]}")
        wr = sorted(get(m, w)["largest"] for m in models for w in ("b",) if cls(get(m, w)) == "Wsigns")
        if wr: print(f"  {eng:8s} b: wrong signs on {len(wr)}: median {wr[len(wr)//2]:.3g}, largest {wr[-1]:.3g}")
        wr = sorted(get(m, w)["largest"] for m in models for w in ("c",) if cls(get(m, w)) == "Wsigns")
        if wr: print(f"  {eng:8s} c: wrong signs on {len(wr)}: median {wr[len(wr)//2]:.3g}, largest {wr[-1]:.3g}")
print("lines read:", len(A), "answers,", len(PRE), "presolve runs")
