import sys
from fractions import Fraction as F
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk, gen, ends2
S = gen.siblings(); INF = tk.INF
print(len(S), S[0], type(S[0]))
def admits(m, x):
    for a, b, v in zip(m.l, m.u, x):
        if v < a - (1e-7 + 2.2e-12 * abs(a)) or v > b + (1e-7 + 2.2e-12 * abs(b)): return False
    for lo, hi, es in m.rows:
        act = sum(a * x[j] for j, a in es); size = sum(abs(a * x[j]) for j, a in es); unit = min(1.0, max(abs(a) for _, a in es)); t = 1e-7 * unit + 2.2e-12 * size
        if act < lo - t or act > hi + t: return False
    return True
ad = better = beyond = both = 0; least = 9; most = 0; inside = 0
for k, s in enumerate(S):
    m = gen.sibling(k, s); end, turn, scale, size = (s["end"], s["turn"], s["scale"], s["size"]) if isinstance(s, dict) else s[:4]
    x2 = turn / 1e4; x = [0.0, 0.0, x2, (4.3 + 0.5 * x2) / 4, -size - (end - turn) / 1e4 / (3000 * scale)]
    ok = admits(m, x) and turn < end; obj = sum(c * v for c, v in zip(m.c, x)); opt = gen.optimum(s)
    d = ends2.beyond(m, x, ends2.ends(m)); ad += ok
    if ok: least = min(least, d); most = max(most, d); inside += d <= 1e-6
    if ok and obj < opt - 1e-6 * max(1, abs(opt)): better += 1; both += d > 1e-6
    if turn >= end and k < 3: print(k, s, x, ok, d)
print("admitted at x1 = 0 below the end:", ad, "better than the optimum:", better, "of them beyond:", both, "distance", least, most, "inside", inside)
