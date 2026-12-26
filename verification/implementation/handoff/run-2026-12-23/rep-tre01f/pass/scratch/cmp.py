"""cmp.py <before> <after>: every search whose status, objective (to the last digit), nodes or iterations differ."""
import sys, collections
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
from judge import read
A, B = read(sys.argv[1]), read(sys.argv[2]); lim = int(sys.argv[3]) if len(sys.argv) > 3 else 40
n = collections.Counter(); out = []
for k, a in A.items():
    b = B.get(k)
    if b is None: n["missing"] += 1; continue
    what = [w for w in ("full", "obj", "nodes", "iters") if a[w] != b[w]]
    n["same" if not what else "+".join(what)] += 1
    if what: out.append((k[0], k[1], a["full"], a["obj"], a["nodes"], a["iters"], "->", b["full"], b["obj"], b["nodes"], b["iters"]))
print(len(A), "searches:", dict(n))
for o in out[:lim]: print(*o)
