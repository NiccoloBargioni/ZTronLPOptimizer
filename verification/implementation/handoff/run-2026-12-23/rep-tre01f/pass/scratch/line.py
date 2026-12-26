"""line.py: where HiGHS draws the line. min -x0, y + a x0 <= 2a - 0.9e-7, x0 whole in 0...3, y in [0, 1]: x0 = 2 misses the row by 0.9 of the
rule's allowance and lies d = 0.9e-7 / a beyond the end 2 - d that the row shows for x0. As written the optimum is -1; the rule takes x0 = 2.
Then the same line for an end that a chain shows (two rows, entry 1/ratio) and for a continuous column behind a whole choice (1305's kind)."""
import sys
from fractions import Fraction as F
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk, least, narrower
INF = tk.INF; tk.OPTS["default, no presolve"] = tk.OPTS["default"] + "presolve = off\n"
def show(name, make, exact):
    print(name)
    for d in (3e-7, 5e-7, 8e-7, 1.2e-6, 2e-6, 1e-5, 1e-4, 1e-3, 1e-2):
        m = make(d); r = [tk.highs(m, q)[:2] for q in ("default", "default, no presolve", "tight")]
        n = narrower.ask((m, 1e-6)); w = narrower.ask((m, None)); print("   d = %.1e  as written %s | HiGHS default %s, no presolve %s, 1e-9 %s | the rule as it is %s, with the root's ends at 1e-6 %s" % (d, exact, *["%.6g" % t[1] if t[1] is not None else t[0] for t in r + [w, n]]), flush=True)
show("whole column, one row", lambda d: tk.Model("line%g" % d, [-1.0, 0.0], [0.0, 0.0], [3.0, 1.0], [True, False], [(-INF, 2 * (0.9e-7 / d) - 0.9e-7, [(0, 0.9e-7 / d), (1, 1.0)])]), -1)
# x0 whole in 0...1 costs 1 where it is 1; z in [0, 2] continuous with z >= 1 + d by a row whose entry is small; z <= 1 + 2 x0: x0 = 0 lies d short of the end
show("continuous column behind a whole choice", lambda d: tk.Model("cont%g" % d, [1.0, 0.0, 0.0], [0.0, 0.0, 0.0], [1.0, 2.0, 1.0], [True, False, False],
     [((1 + d) * (0.9e-7 / d), INF, [(1, 0.9e-7 / d), (2, 0.0 + 1.0)]), (-INF, 0.0, [(2, 1.0)]), (-INF, 1.0, [(0, -2.0), (1, 1.0)])]), 1)
