import sys
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk, ends2, separate
from judge import read
M = {m.name: m for m in tk.read_models("models/plantedmixed.txt")}
A = read("after6/planted.txt"); B = read("after6/plantednr.txt")
for s in (52, 63, 85, 155, 406, 772, 778, 793, 980):
    for f, D, cfgs in (("rules", A, ("primal+det", "dual+det")), ("norules", B, ("primal+det+norules", "dual+det+norules"))):
        for c in cfgs:
            b = D.get(("plantedmixed-%d" % s, c))
            if b: print(s, c, b["obj"], "%.3g" % ends2.beyond(M["plantedmixed-%d" % s], separate.pt(b), ends2.ends(M["plantedmixed-%d" % s])))
