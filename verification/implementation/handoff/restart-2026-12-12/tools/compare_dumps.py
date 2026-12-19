#!/usr/bin/env python3
"""Compare two dumps of the generated problems (one line a problem; bases[].cuts[] one entry
a row tried): which rows have the same cut bit for bit, which changed, which were won or lost."""
import json, sys, collections
def load(path):
    out = {}
    for line in open(path):
        r = json.loads(line)
        for bi, b in enumerate(r["bases"]):
            for ci, c in enumerate(b["cuts"]):
                key = (r["id"], bi, b["kind"], b["off"], c["col"], ci)
                out[key] = (b["kind"], b["off"], c)
    return out
def kind(c):
    return "cut" if "final" in c else str(c.get("finalRefusal", c.get("refusal")))
a, b = load(sys.argv[1]), load(sys.argv[2])
print("rows:", len(a), len(b), "common:", len(a.keys() & b.keys()))
tally = collections.Counter(); examples = collections.defaultdict(list)
for key in sorted(a.keys() & b.keys(), key=str):
    ca, cb = a[key][2], b[key][2]
    ka, kb = kind(ca), kind(cb)
    opt = "optimum" if (a[key][0], a[key][1]) == ("simplex", 0) else "other bases"
    if ka == "cut" and kb == "cut":
        same = ca["final"] == cb["final"]
        t = "same cut, bit for bit" if same else "cut with other numbers"
    elif ka == kb: t = "same refusal (" + ka + ")"
    else: t = ka + " -> " + kb
    tally[(opt, t)] += 1
    if len(examples[(opt, t)]) < 3: examples[(opt, t)].append(key)
for (opt, t), n in sorted(tally.items()): print(f"{opt:12} {n:6}  {t}   e.g. {examples[(opt, t)][:2]}")
