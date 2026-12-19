import sys, math, importlib.util
from fractions import Fraction as F
spec = importlib.util.spec_from_file_location("m", sys.argv[1] + "/aggregate-model.py")
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
INF = math.inf
# columns: 0 = c, 1 = t, 2 = z
a = {0: 1.0, 2: 1.0}; b = -0.3
r = {0: -10.0, 1: 3.0}; rho = 3.0
xl = [0.0, 1.0, -10.0]; xu = [8.0, 8.0, 10.0]
lam = math.nextafter(0.1, 0)
print("model multiplier", m.multiplier(1.0, -10.0, 0.0, 8.0) == lam)
res = m.aggregate((a, b), (r, rho), lam, 0, xl, xu)
print("as built:", res, m.check((a, b), (r, rho), lam, 0, xl, xu, res))
# mutant: max(0, -l) -> -l on a coefficient
orig = m.product_upward
def pu(x, y):
    p = x * y
    if x == 0 or y == 0: return p
    return math.nextafter(p, INF) if (m.fma(x, y, -p) > 0 or p < m.SMALLEST_CERTIFIED) else p
src = open(sys.argv[1] + "/aggregate-model.py").read().replace("cost = product_upward(gap, max(0.0, -l))", "cost = product_upward(gap, -l)")
g = {}; exec(compile(src.replace("if __name__ == '__main__':", "if False:"), "mut", "exec"), g)
mres = g['aggregate']((a, b), (r, rho), lam, 0, xl, xu)
print("mutant -xl:", mres, g['check']((a, b), (r, rho), lam, 0, xl, xu, mres))
u = F(1, 2**56)
point = {0: F(0), 1: F(1), 2: F(-0.3)}
print("base slack", F(b) - point[0] - point[2], "row slack", F(rho) - (-10*point[0] + 3*point[1]))
out, rhs = mres
lhs = sum(F(v) * point[j] for j, v in out.items())
print("mutant cut: lhs - rhs in u =", (lhs - F(rhs)) / u)
out, rhs = res
lhs = sum(F(v) * point[j] for j, v in out.items())
print("built cut: lhs - rhs in u =", (lhs - F(rhs)) / u)
