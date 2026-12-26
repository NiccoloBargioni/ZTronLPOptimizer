"""moved.py <after folder> [family...]: what the repair changes against before/, search by search. An answer that was .optimal
within the gap of the rule's own optimum (ownrule.py's value, the reference of the brief) and whose status or value moved is counted
as "right today and moved"."""
import sys, collections
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
from judge import read, near
import judge
X = "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch/"
after = sys.argv[1]; fams = sys.argv[2:] or ["c12", "planted", "plantednr", "own", "healthy", "hostile"]
for fam in fams:
    A = read(X + "before/" + fam + ".txt"); B = read(X + after + "/" + fam + ".txt")
    assert set(A) == set(B), (fam, len(A), len(B))
    c = collections.Counter(); lines = []
    for q, a in A.items():
        b = B[q]
        same_answer = a["status"] == b["status"] and a["obj"] == b["obj"]
        if same_answer and a["nodes"] == b["nodes"] and a["iters"] == b["iters"]: c["the same in everything"] += 1; continue
        if same_answer: c["same answer, other nodes or iterations"] += 1; lines.append(("NODES", q, a, b)); continue
        if a["status"] == b["status"] and near(a["obj"], b["obj"]): c["same status, value within the gap"] += 1; lines.append(("ROUND", q, a, b)); continue
        if a["status"] == "optimal" and b["status"] != "optimal": c["optimal before and not now"] += 1; lines.append(("LOST", q, a, b)); continue
        c["%s -> %s, %s value" % (a["status"].split("(")[0], b["status"].split("(")[0], "same" if near(a["obj"], b["obj"]) else "better" if b["obj"] is not None and (a["obj"] is None or b["obj"] < a["obj"]) else "worse")] += 1
    print("==", fam, len(A), "searches", dict(c))
    for w, q, a, b in lines[:12]: print("   ", w, *q, a["status"], a["obj"], a["nodes"], a["iters"], "->", b["status"], b["obj"], b["nodes"], b["iters"])
