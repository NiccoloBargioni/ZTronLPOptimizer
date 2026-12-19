"""Numbers for the gap tests of the review of CUT-20.2 (finding 1): on each of the reviewer's
eight rows `a′·x̄ − s ≤ b′` with divisor δ, the formula's coefficient and weight in exact
fractions of the doubles, written as the largest double not above the coefficient and the least
double not below the weight; what the code stores (the model of doubles.py); and what one
rounding turned the other way stores. Also finding 3: which of x̄ ≤ k + 0.95 and x̄ ≤ k + 0.05
are refused; and the side of a turned row (CUT-20.5, finding 3)."""
import sys, io, contextlib, math
from fractions import Fraction as F
with contextlib.redirect_stdout(io.StringIO()):
    sys.path.insert(0, '.'); import doubles as D
def exact(a, w, rhs, delta):
    beta = F(rhs) / F(delta); k = math.floor(beta); f = beta - k
    r = F(a) / F(delta); n = math.floor(r); g = r - n
    return n + max(F(0), g - f) / (1 - f), F(w) / (F(delta) * (1 - f)), k
def down(q):
    x = float(q); return x if F(x) <= q else math.nextafter(x, -math.inf)
def up(q):
    x = float(q); return x if F(x) >= q else math.nextafter(x, math.inf)
W = [("f to nearest", -4.0, -0.3, 1.0), ("f downward", -1.45, -0.45, 1.0), ("the ratio to nearest", -3.6, -3.95, 3.0),
     ("the excess upward", -3.05, 0.1, 1.0), ("the share to nearest", -3.05, -3.9, 1.0), ("n + share to nearest", -3.3, -3.9, 1.0),
     ("1 − f downward in the share", 0.1, 0.05, 1.0), ("1 − f upward in the weight", -4.0, 0.05, 1.0)]
for name, a, b, d in W:
    G, Wt, k = exact(a, 1.0, b, d)
    r = D.mir_row([a], [1.0], b, d)
    assert r is not None and F(r[0][0]) <= G and F(r[1][0]) >= Wt and r[2] == k
    print(f'({a!r}, {d!r}, {b!r}, {down(G)!r}, {up(Wt)!r}, {float(k)!r}),  // {name}; stored {r[0][0]!r}, {r[1][0]!r}; given away {float(G - F(r[0][0])):.1e}, {float(F(r[1][0]) - Wt):.1e}')
refused95 = [k for k in range(100) if D.mir_row([1.0], [], k + 0.95, 1.0) is None]
refused05 = [k for k in range(100) if D.mir_row([1.0], [], k + 0.05, 1.0) is None]
print(len(refused95), 'of 100 rows x ≤ k + 0.95 refused; first', refused95[:8]); print(len(refused05), 'of 100 rows x ≤ k + 0.05 refused; first', refused05[:8])
# The same in exact decimals: every one of them has the fraction 0.95 (or 0.05), inside the window.
side = F(1.0) - 3 * F(0.1)
print('turned side of 1 − 0.1·3: exact', float(side), 'nearest', 1.0 - 0.1 * 3, 'fused nearest', float(F(1.0) - 3 * F(0.1)), 'up', up(side), F(0.7) < side)
