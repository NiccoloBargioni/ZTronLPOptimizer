import sys
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk, least, narrower, gen
for m in tk.read_models("models/small3.txt"):
    R = least.run_on(m, 60); print(m.name, "root ends", [(None if a is None else float(a), None if b is None else float(b)) for a, b in zip(*R)][:3], {str(t): narrower.ask((m, t)) for t in (1e-6, 1e-5, None)}, "HiGHS default", tk.highs(m, "default")[:2])
# how many rounds the chains need until the wrong whole number is beyond the ends by a unit
for m, j, v in ((gen.FOUR[2], 2, -1.0), (gen.FOUR[3], 1, 3.0)):
    for r in range(1, 40):
        l, _ = least.run_on(m, r)
        if l[j] is not None and float(l[j]) - v > 0.5: print(m.name, "x%d" % j, "rounds of M1 needed:", r); break
