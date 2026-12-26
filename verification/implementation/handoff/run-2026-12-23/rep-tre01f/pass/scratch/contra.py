"""contra.py write|read <out>: the four and the siblings whose admitted point beats the optimum, each with one row in front whose columns are
fixed and which contradicts them in the last places (1000 y + 0.001 z = 1000.001 at y = z = 1: missed by 2.4e-11)."""
import sys
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk, gen, ends3
S = gen.siblings(); L = [(ends3.with_pair(m, "c-" + m.name), o) for m, o in zip(gen.FOUR, (4.25, 4.2499999991667, -3.33371087, 15.5075757573))]
for k, s in enumerate(S):
    end, turn, scale, size = s[:4]
    if turn >= end or (end - turn) / 1e4 / (3000 * scale) > 0.99e-7: continue
    o = gen.optimum(s); x2 = turn / 1e4; v = 2.5 * size - 2.6875 - 0.8125 * x2 + (end - turn) / 1e4 / (1200 * scale)
    if v < o - 1e-6 * max(1, abs(o)): L.append((ends3.with_pair(gen.sibling(k, s), "c-sib-%d" % k), o))
if sys.argv[1] == "write": tk.write_models("models/contra.txt", [m for m, _ in L]); print(len(L), "written")
elif sys.argv[1] == "highs":
    tk.OPTS["default, no presolve"] = tk.OPTS["default"] + "presolve = off\n"
    for q in ("default", "no presolve", "tight"):
        r = [(m.name, tk.highs(m, {"default": "default", "no presolve": "default, no presolve", "tight": "tight"}[q])[:2], o) for m, o in L[:4] + L[4::9]]
        ok = [abs(h[1] - o) <= 1e-5 * max(1, abs(o)) if h[1] is not None else None for _, h, o in r]; print(q, len(r), "models: the optimum", ok.count(True), "another value", ok.count(False), "no value", ok.count(None), [(n, h, o) for (n, h, o), t in zip(r, ok) if t is False][:3])
else:
    from judge import read
    A = read(sys.argv[2])
    for c in ("primal+det", "dual+det"):
        r = [(m.name, A[(m.name, c)], o) for m, o in L]; print(c, len(r), "models:", sum(a["status"] == "optimal" and a["obj"] < o - 1e-5 * max(1, abs(o)) for _, a, o in r), "optimal and below,", sum(a["status"] == "optimal" and abs(a["obj"] - o) <= 1e-5 * max(1, abs(o)) for _, a, o in r), "right,", sum(a["status"] != "optimal" for _, a, o in r), "not optimal;", [(n, a["full"], a["obj"], o) for n, a, o in r[:4]])
