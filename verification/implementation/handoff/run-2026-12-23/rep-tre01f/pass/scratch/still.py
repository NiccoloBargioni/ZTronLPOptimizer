"""still.py <after folder>: every answer that build 6 moved, and whether it still moves to the same value; and answers that move now and did not."""
import sys
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
from judge import read
near = lambda a, b: a is not None and b is not None and abs(a - b) <= 1e-6 * max(1, abs(a), abs(b))
new = sys.argv[1]; allm = {}
for fam in ("planted", "plantednr", "own", "healthy", "hostile"):
    A, B, C = (read("%s/%s.txt" % (f, fam)) for f in ("before", "after6", new)); moved = {}; odd = []
    for q, a in A.items():
        m6 = not (a["status"] == B[q]["status"] and near(a["obj"], B[q]["obj"])) and not (a["obj"] is None and B[q]["obj"] is None and a["status"] == B[q]["status"])
        m7 = not (a["status"] == C[q]["status"] and near(a["obj"], C[q]["obj"])) and not (a["obj"] is None and C[q]["obj"] is None and a["status"] == C[q]["status"])
        if m6 or m7:
            same = B[q]["status"] == C[q]["status"] and near(B[q]["obj"], C[q]["obj"])
            moved.setdefault(q[0], []).append(same)
            if not same: odd.append((q, a["full"], a["obj"], "build 6", B[q]["full"], B[q]["obj"], "now", C[q]["full"], C[q]["obj"]))
    print("==", fam, len(A), "searches; moved on build 6 or now:", sum(map(len, moved.values())), "of", len(moved), "models; the same as on build 6:", sum(sum(v) for v in moved.values())); [print("   ", *o) for o in odd]
    for k in moved: allm.setdefault(k, set()).add(fam)
print(len(allm), "models:", " ".join(sorted((k.replace("plantedmixed-", "") for k in allm), key=lambda s: (len(s), s))))
