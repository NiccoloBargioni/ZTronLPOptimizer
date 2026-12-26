"""contra2.py: HiGHS on the siblings behind the row 1000 y + 0.001 z = 1000.001 - 1e-10 with y = z = 1 (missed by 1e-10, z's ends cross by 1e-7)."""
import sys
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk, gen
S = gen.siblings(); L = []
def front(m, by, name):
    n = m.n; side = 1000.001 - by; rows = [(side, side, [(n, 1000.0), (n + 1, 0.001)])]
    return tk.Model(name, list(m.c) + [0.0, 0.0], list(m.l) + [1.0, 1.0], list(m.u) + [1.0, 1.0], list(m.integer) + [False, False], rows + list(m.rows))
for m, o in zip(gen.FOUR, (4.25, 4.2499999991667, -3.33371087, 15.5075757573)): L.append((front(m, 1e-10, "d-" + m.name), o))
for k, s in enumerate(S):
    end, turn, scale, size = s[:4]
    if turn >= end or (end - turn) / 1e4 / (3000 * scale) > 0.99e-7: continue
    o = gen.optimum(s); x2 = turn / 1e4; v = 2.5 * size - 2.6875 - 0.8125 * x2 + (end - turn) / 1e4 / (1200 * scale)
    if v < o - 1e-6 * max(1, abs(o)): L.append((front(gen.sibling(k, s), 1e-10, "d-sib-%d" % k), o))
if __name__ == "__main__":
    tk.write_models("models/contra2.txt", [m for m, _ in L])
    r = [(m.name, tk.highs(m, "default")[:2], o) for m, o in L[:4] + L[4::9]]
    ok = [abs(h[1] - o) <= 1e-5 * max(1, abs(o)) if h[1] is not None else None for _, h, o in r]
    print(len(L), "models;", "HiGHS at its defaults on", len(r), "of them: the optimum", ok.count(True), "another value", ok.count(False), "no value", ok.count(None), [(n, h) for (n, h, _), t in zip(r, ok) if t is None][:2])
