import sys
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk
INF = tk.INF
for end in (2, 20, 200):
    print("end", end, end=": ")
    for d in (9.0e-7, 9.5e-7, 9.9e-7, 1.01e-6, 1.05e-6, 1.2e-6, 5e-6, 5e-5, 5e-4):
        a = 0.9e-7 / d; m = tk.Model("e%d-%g" % (end, d), [-1.0, 0.0], [0.0, 0.0], [end + 1.0, 1.0], [True, False], [(-INF, end * a - 0.9e-7, [(0, a), (1, 1.0)])])
        o = tk.highs(m, "default")[1]; print("%.2e %s" % (d, "taken" if o == -end else "not" if o == 1 - end else o), end=" | ")
    print()
for end in (1, 20, 200):
    print("continuous, end", end, end=": ")
    for d in (9.0e-7, 9.5e-7, 9.9e-7, 1.01e-6, 1.05e-6, 1.2e-6, 5e-6, 5e-5, 5e-4):
        a = 0.9e-7 / d; m = tk.Model("c%d-%g" % (end, d), [1.0, 0.0, 0.0], [0.0, 0.0, 0.0], [1.0, 2.0 * end, 1.0], [True, False, False], [((end + d) * a, INF, [(1, a), (2, 1.0)]), (-INF, 0.0, [(2, 1.0)]), (-INF, float(end), [(0, -2.0), (1, 1.0)])])
        o = tk.highs(m, "default")[1]; print("%.2e %s" % (d, "taken" if o == 0 else "not" if o == 1 else o), end=" | ")
    print()
