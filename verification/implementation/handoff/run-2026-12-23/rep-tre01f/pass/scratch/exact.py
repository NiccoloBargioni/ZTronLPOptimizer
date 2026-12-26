"""exact.py <answers> <models> [name ...]: in fractions, by how much each returned point misses each side, in units of the
rule's plain part (1e-7 of the row's unit; 1e-7 for a column), and which row that is (I: integer columns alone)."""
import sys
from fractions import Fraction as F
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk
from judge import read
def misses(m, x):
    out = []; T = F(1, 10**7)
    for j in range(m.n):
        for side, miss in ((m.l[j], None), (m.u[j], None)):
            pass
        if m.l[j] > -tk.INF and F(x[j]) < F(m.l[j]): out.append((float((F(m.l[j]) - F(x[j])) / T), f"x{j} low" + (" int" if m.integer[j] else ""), 0.0))
        if m.u[j] < tk.INF and F(x[j]) > F(m.u[j]): out.append((float((F(x[j]) - F(m.u[j])) / T), f"x{j} up" + (" int" if m.integer[j] else ""), 0.0))
    for i, (rl, ru, e) in enumerate(m.rows):
        act = sum(F(a) * F(x[j]) for j, a in e); size = float(sum(abs(F(a) * F(x[j])) for j, a in e))
        unit = F(min(1.0, max([abs(a) for _, a in e] or [1.0]) or 1.0))
        tag = f"r{i}" + (" INT" if all(m.integer[j] for j, _ in e) else "")
        room = 2.2e-12 * size / float(T * unit)
        if rl > -tk.INF and act < F(rl): out.append((float((F(rl) - act) / (T * unit)), tag + " low", room))
        if ru < tk.INF and act > F(ru): out.append((float((act - F(ru)) / (T * unit)), tag + " up", room))
    return sorted(out, reverse=True)
if __name__ == "__main__":
    A = read(sys.argv[1]); M = {m.name: m for m in tk.read_models(sys.argv[2])}; names = sys.argv[3:]
    for (n, e), a in A.items():
        if n in names and a["x"] not in ("-", ""):
            x = [float(t) for t in a["x"].split(",")]
            print(n, e, a["full"], a["obj"], "exact objective", float(M[n].objective(x)))
            for r, w, room in misses(M[n], x)[:3]: print(f"     {w}: {r:.4f} times the plain part of the rule; the part for rounding is {room:.4f} more")
