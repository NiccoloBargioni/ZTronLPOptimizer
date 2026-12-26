"""linefam.py: the two small models of the line at many distances, for the probe, and HiGHS's defaults on each."""
import sys
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk
INF = tk.INF
D = [0.9e-6, 0.99e-6, 1.01e-6, 1.05e-6, 1.09e-6, 1.11e-6, 1.15e-6, 1.2e-6, 1.25e-6, 1.3e-6, 1.35e-6, 1.4e-6, 1.5e-6, 1.7e-6, 2e-6, 3e-6, 1e-5, 1e-4, 1e-3]
L = []
for d in D:
    a = 0.9e-7 / d
    L.append(tk.Model("whole/%g" % d, [-1.0, 0.0], [0.0, 0.0], [3.0, 1.0], [True, False], [(-INF, 2 * a - 0.9e-7, [(0, a), (1, 1.0)])]))
    for end in (1.0, 20.0, 200.0):
        b = min(0.05, 0.9e-7 / d)
        L.append(tk.Model("cont/%g/%g" % (d, end), [1.0, 0.0, 0.0], [0.0, 0.0, -1.0], [1.0, end + 5, 0.0], [True, False, False], [(b * (end + d), INF, [(1, b), (2, 1.0)]), (-INF, end, [(0, -2.0), (1, 1.0)])]))
if __name__ == "__main__":
    if sys.argv[1] == "write": tk.write_models("models/linefam.txt", L); print(len(L), "written")
    else:
        from judge import read
        A = read("linefam-c2b4.out")
        for d in D:
            row = []
            for m in [m for m in L if m.name.split("/")[1] == "%g" % d]:
                h = tk.highs(tk.Model(m.name.replace("/", "_"), m.c, m.l, m.u, m.integer, m.rows), "default"); a = [A[(m.name, c)] for c in ("primal+det", "dual+det")]
                row.append("%s: HiGHS %s, ours %s" % (m.name.split("/")[0] + ("" if m.name.startswith("whole") else " " + m.name.split("/")[2]), "%.6g" % h[1] if h[1] is not None else h[0], " ".join("%s%s" % ("%.6g" % b["obj"] if b["obj"] is not None else "-", "" if b["status"] == "optimal" else " (" + b["full"] + ")") for b in a)))
            print("d = %.3g | " % d + " | ".join(row))
