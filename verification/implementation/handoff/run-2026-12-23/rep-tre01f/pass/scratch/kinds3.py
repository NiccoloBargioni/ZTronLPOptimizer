"""kinds3.py <folder> <family>...: searches by which kind of closing is open, and what the second searches cost."""
import sys, re, collections
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
from judge import read
X = "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch/"
for fam in sys.argv[2:]:
    A = read(X + sys.argv[1] + "/" + fam + ".txt"); B = read(X + "before/" + fam + ".txt")
    k = collections.Counter(); models = collections.defaultdict(set); sec = collections.Counter(); ended = collections.Counter(); asked = 0
    for (n, e), a in A.items():
        m = re.search(r"NARROW kinds=(\w*) asked=(\d+)", a["warn"])
        if m:
            asked += int(m.group(2)); was = B[(n, e)]["status"]
            if was == "optimal" or a["status"] == "optimal":
                k[m.group(1) or "none"] += 1
                if m.group(1): models["any"].add(n)
                if m.group(1).strip("f"): models["enplb"].add(n)
                if m.group(1).strip("bf"): models["enpl"].add(n)
        s = re.search(r"SECOND (\S+) (\S+) bound (\S+) nodes (\d+) iterations (\d+) seconds (\S+)", a["warn"])
        if s: sec["searches"] += 1; sec["nodes"] += int(s.group(4)); sec["iterations"] += int(s.group(5)); sec["ms"] += round(1000 * float(s.group(6)), 3); ended[s.group(1)] += 1
    print(fam, len(A), "searches; closings:", dict(k), "| models", {x: len(y) for x, y in models.items()}, "| rays asked", asked)
    print("    second:", {x: round(y, 1) for x, y in sec.items()}, dict(ended), "| all nodes before", sum(b["nodes"] for b in B.values()), "iterations", sum(b["iters"] for b in B.values()), "seconds before %.2f after %.2f" % (sum(b["sec"] for b in B.values()), sum(a["sec"] for a in A.values())))
    if len(models["enplb"]) < 25: print("    enplb models:", sorted(models["enplb"]))
