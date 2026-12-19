"""Exact check of the dumped cover cuts (CUT-09.4 review)."""
import sys
from fractions import Fraction as F
from collections import Counter, defaultdict

def parse(line):
    t = line.split()
    d = {"index": int(t[1]), "kind": int(t[2]), "tag": t[3]}
    for tok in t[4:]:
        if "=" in tok:
            k, v = tok.split("=", 1)
            d[k] = v
        else:
            d[tok] = True
    return d

def floats(s):
    return [float(v) for v in s.split(",")] if s else []

def ints(s):
    return [int(v) for v in s.split(",")] if s else []

stats = Counter()
cache = {}
viol = []
form_bad = []
refused_minimal = Counter()
refused_examples = defaultdict(list)
kinds = {0: "whole", 1: "tenths", 2: "random", 3: "ulp-edge", 4: "tiny-mixed"}
for line in open(sys.argv[1]):
    d = parse(line)
    cap = float(d["cap"])
    w = floats(d["w"])
    col = ints(d["col"])
    comp = [c == "1" for c in d["comp"].split(",")]
    cover = ints(d["cover"])
    ext = ints(d["ext"])
    n = len(w)
    stats["calls"] += 1
    if d["tag"] == "minimal":
        stats["minimal"] += 1
        exact = sum(F(w[p]) for p in cover)
        if exact > F(cap):
            stats["minimal_true_cover"] += 1
            if "NIL" in d:
                refused_minimal[kinds[d["kind"]]] += 1
                refused_examples[kinds[d["kind"]]].append(line.strip())
        stats["minimal_kind_" + kinds[d["kind"]]] += 1
    if "NIL" in d:
        stats["nil"] += 1
        continue
    stats["cuts"] += 1
    ccols = ints(d["cols"])
    coef = floats(d["coef"])
    lower = float(d["lower"])
    # expected stored form (V7): coefficient per column = -(sum of +1 / -1), lower = -(|C|-1-ncomp)
    E = cover + ext
    exp = defaultdict(int)
    for p in E:
        exp[col[p]] += -1 if not comp[p] else 1
    expected = sorted((c, v) for c, v in exp.items() if v != 0)
    got = list(zip(ccols, [int(v) for v in coef]))
    nc = sum(1 for p in E if comp[p])
    if expected != got or lower != -(len(cover) - 1 - nc) or d["fam"] != "knapsackCover" or any(v != int(v) for v in coef):
        form_bad.append(line.strip())
    # exact validity at every 0/1 point of the columns, in scaled integers (doubles are dyadic)
    key = (d["index"],)
    if key not in cache:
        fr = [F(v) for v in w] + [F(cap)]
        den = 1
        for f in fr: den = max(den, f.denominator)
        iw = [int(f * den) for f in fr[:-1]]; icap = int(fr[-1] * den)
        ncols = max(col) + 1
        pts = []
        for bits in range(1 << ncols):
            xv = [(bits >> j) & 1 for j in range(ncols)]
            tot = 0
            for p in range(n):
                h = (1 - xv[col[p]]) if comp[p] else xv[col[p]]
                if h: tot += iw[p]
            if tot <= icap: pts.append(xv)
        cache.clear(); cache[key] = pts
    pts = cache[key]
    stats["row_points"] += len(pts)
    ic = [int(v) for v in coef]; il = int(lower)
    for xv in pts:
        if sum(cf * xv[c] for c, cf in zip(ccols, ic)) < il:
            viol.append((line.strip(), xv)); break
for k, v in sorted(stats.items()):
    print(k, v)
print("violations", len(viol))
for v in viol[:20]:
    print("VIOL", v)
print("form mismatches", len(form_bad))
for v in form_bad[:10]:
    print("FORM", v)
print("minimal covers refused by kind", dict(refused_minimal))
for k, ex in refused_examples.items():
    ex.sort(key=len)
    for e in ex[:3]:
        print("REFUSED", k, e)
