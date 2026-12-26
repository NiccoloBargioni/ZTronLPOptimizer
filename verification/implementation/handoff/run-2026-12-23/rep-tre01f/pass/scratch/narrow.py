"""narrow.py <answers>: how many searches, by status, have a closing that is not shown on the rule's reading, by kind."""
import sys, re, collections
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
from judge import read
A = read(sys.argv[1]); by = collections.defaultdict(collections.Counter); tot = collections.Counter(); models = collections.defaultdict(set)
for (n, e), a in A.items():
    m = re.search(r"NARROW ends=(\d+) nodes=(\d+) probes=(\d+) leaves=(\d+) bounds=(\d+) asked=(\d+)", a["warn"])
    s = a["status"]; tot[s] += 1
    if not m: by[s]["no reading (closed before the tree)"] += 1; continue
    c = dict(zip(("ends", "nodes", "probes", "leaves", "bounds", "asked"), map(int, m.groups())))
    for k, v in c.items():
        if v: by[s][k] += 1; by[s][k + " in all"] += v
    if any(c[k] for k in ("ends", "nodes", "probes", "leaves")): by[s]["open (e n p l)"] += 1; models[s].add(n)
    if any(c[k] for k in ("ends", "nodes", "probes", "leaves", "bounds")): by[s]["open (with b)"] += 1
for s in tot: print(s, tot[s], dict(by[s]), "models", len(models[s]))
if len(sys.argv) > 2:
    for s in models: print(s, sorted(models[s])[:40])
