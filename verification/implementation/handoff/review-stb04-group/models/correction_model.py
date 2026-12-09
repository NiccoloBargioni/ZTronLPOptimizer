# A model of DoubleDouble.swift and of SimplexEngine.residualCorrection / refineResidual, in
# doubles, with the error of every step checked in exact fractions. The solve (factor.ftran)
# is modelled as an LU with partial pivoting in doubles: not the engine's factorization.
from fractions import Fraction as F
import math, random, sys

def fma(a, b, c):                      # one rounding of a*b + c
    return float(F(a) * F(b) + F(c))

def two_sum(a, b):
    s = a + b
    shadow = s - a
    return s, (a - (s - shadow)) + (b - shadow)

def two_product(a, b):
    p = a * b
    return p, fma(a, b, -p)

class CompensatedSum:
    def __init__(self): self.high = 0.0; self.low = 0.0
    def add(self, x):
        s, e = two_sum(self.high, x); self.high = s; self.low += e
    def add_product(self, a, b):
        p, e = two_product(a, b); self.low += e; self.add(p)
    @property
    def value(self): return self.high + self.low

# 1. the two transformations are error-free on random doubles (no overflow, no underflow)
rng = random.Random(4)
bad = 0
for _ in range(20000):
    a = rng.uniform(-1, 1) * 2.0 ** rng.randint(-40, 40)
    b = rng.uniform(-1, 1) * 2.0 ** rng.randint(-40, 40)
    s, e = two_sum(a, b)
    p, q = two_product(a, b)
    if F(s) + F(e) != F(a) + F(b) or F(p) + F(q) != F(a) * F(b): bad += 1
print("twoSum / twoProduct not exact in", bad, "of 20000 pairs")

# 2. the compensated row sum against the exact one, on rows that cancel
worst = 0.0
for _ in range(2000):
    k = rng.randint(2, 12)
    a = [rng.uniform(-1, 1) * 2.0 ** rng.randint(-10, 40) for _ in range(k)]
    x = [rng.uniform(-1, 1) * 2.0 ** rng.randint(-10, 10) for _ in range(k)]
    exact = sum(F(ai) * F(xi) for ai, xi in zip(a, x))
    s_log = float(exact)                      # a logical that cancels the row to rounding
    cs = CompensatedSum()
    for ai, xi in zip(a, x): cs.add_product(ai, xi)
    cs.add(-s_log)
    true = exact - F(s_log)
    mags = sum(abs(ai * xi) for ai, xi in zip(a, x))
    err = abs(F(cs.value) - true)
    worst = max(worst, float(err) / (4 * math.ulp(mags)))
print("largest error of the compensated residual, in rounding floors of its row:", worst)

# 3. signs: logical form [A -I]; r = A x - s; solve B d = -r; x_B += d
def lu_solve(B, rhs):                   # partial pivoting, doubles
    n = len(B); M = [row[:] for row in B]; b = rhs[:]
    for c in range(n):
        p = max(range(c, n), key=lambda r: abs(M[r][c]))
        M[c], M[p] = M[p], M[c]; b[c], b[p] = b[p], b[c]
        for r in range(c + 1, n):
            l = M[r][c] / M[c][c]
            for j in range(c, n): M[r][j] -= l * M[c][j]
            b[r] -= l * b[c]
    xs = [0.0] * n
    for r in reversed(range(n)):
        t = b[r]
        for j in range(r + 1, n): t -= M[r][j] * xs[j]
        xs[r] = t / M[r][r]
    return xs

def residual_correction(A, x, s, head):
    """A: m x n rows; x: structurals; s: logicals; head: basic columns (j < n structural, n+i logical)."""
    m, n = len(A), len(x)
    rows = [CompensatedSum() for _ in range(m)]
    for j in range(n):
        if x[j] == 0: continue
        for i in range(m):
            if A[i][j] != 0: rows[i].add_product(A[i][j], x[j])
    work = []; norm = 0.0
    for i in range(m):
        rows[i].add(-s[i]); r = rows[i].value
        if not math.isfinite(r): return math.inf
        work.append(-r); norm = max(norm, abs(r))
    B = [[(A[i][j] if j < n else (-1.0 if j - n == i else 0.0)) for j in head] for i in range(m)]
    d = lu_solve(B, work)
    for k, j in enumerate(head):
        if j < n: x[j] += d[k]
        else: s[j - n] += d[k]
    return norm

def refine_residual(A, x, s, head, passes=3):
    previous = math.inf; calls = []
    for _ in range(passes):
        r = residual_correction(A, x, s, head); calls.append(r)
        if not (math.isfinite(r) and r <= previous / 4): break
        previous = r
    return calls

def exact_residual(A, x, s):
    return max(abs(sum(F(A[i][j]) * F(x[j]) for j in range(len(x))) - F(s[i])) for i in range(len(A)))

# a basis of one structural and one logical, a nonbasic structural at a bound of 3, a nonbasic logical at 2
A = [[2.0, 1.0], [1.0, 3.0]]
x = [0.123, 3.0]; s = [2.0, 0.456]          # x0 and s1 basic, started off the vertex
head = [0, 3]
print("residual before:", float(exact_residual(A, x, s)))
calls = refine_residual(A, x, s, head)
print("calls returned:", calls)
print("after: x =", x, " s =", s, " exact residual:", float(exact_residual(A, x, s)))
print("  expected vertex: x0 = (2 - 3)/2 = -0.5, s1 = x0 + 9 = 8.5; nonbasic values unchanged:", x[1] == 3.0 and s[0] == 2.0)
