"""variant.py: the siblings of seed 1305 with the lower bound of x4 taken away and given by a row that asks for it only where x0 = 0
(x4 + 10 x0 >= -size, x4 >= -16 size): at x0 >= 1 every point costs 1 more, so the exact optimum stays; the root ends of x2 show nothing."""
import sys
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk, gen
def variant(m, name):
    size = -m.l[4]; return tk.Model(name, m.c, m.l[:4] + [-16.0 * size], m.u, m.integer, m.rows + [(-size, tk.INF, [(0, 10.0), (4, 1.0)])])
S = gen.siblings()
if __name__ == "__main__":
    tk.write_models("models/variant.txt", [variant(gen.FOUR[1], "var-beside")] + [variant(gen.sibling(k, s), "var-%d" % k) for k, s in enumerate(S)]); print("written")
