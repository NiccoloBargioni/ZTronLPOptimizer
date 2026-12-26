"""rightbyrule.py <after folder>: every search of the planted family whose answer moved: today's value and the new one against
ownrule.py's value of the model (ref/plantedmixed-own2.txt)."""
import sys, collections
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
from judge import read, near, refs
X = "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch/"
R = refs("plantedmixed")
for fam in ("planted", "plantednr"):
    try: A = read(X + "before/" + fam + ".txt"); B = read(X + sys.argv[1] + "/" + fam + ".txt")
    except FileNotFoundError: print(fam, "not there yet"); continue
    c = collections.Counter()
    for q, a in A.items():
        b = B[q]
        if a["status"] == b["status"] and (a["obj"] == b["obj"] or near(a["obj"], b["obj"])): continue
        r = R.get(q[0], ("?", None))
        def w(o): return "no reference" if r[1] is None else "= the rule's optimum" if near(o, r[1]) else "worse" if o > r[1] else "better"
        k = (a["status"] + " today: " + w(a["obj"]), "new: " + w(b["obj"])); c[k] += 1
        if "=" in k[0] or "=" not in k[1]: print("  ", fam, *q, a["obj"], "->", b["obj"], "| reference", r, "| rule admits the new point:", b["admits"], "checker:", b["checker"])
    print("==", fam, len(A), "searches;", sum(c.values()), "moved"); [print("     ", v, *k, sep="  ") for k, v in c.most_common()]
