from fractions import Fraction as F
tol = 2.0**-23
L = 100*tol
print("limit", repr(L), F(L))
lower = 1.0
for k in range(1,6):
    x = 1 - k*L            # as the test computes it, in doubles
    exact = F(1) - k*F(L)
    assert F(x) == exact, k
    below = lower - x
    lim = 100*tol*max(1.0, abs(lower))
    assert F(below) == F(L) and below <= lim and not (below < lim), (k, below, lim)
    # mutant without max(1,.)
    limm = 100*tol*abs(lower)
    print(k, "x", repr(x), "below", repr(below), "lim", repr(lim), "mutant(no max) absorbs:", below <= limm)
    lower = x
print("distance", repr(1-lower), F(1-lower) == 5*F(L), (1-lower) > 5.9e-5)
# two pushes of 5e-6 on a bound of 1: sum vs limit with tol 1e-7
t=1e-7; Lr = 100*t*max(1,1.0)
w = 1.0 - 5e-6; v = w - 5e-6
print("2 pushes:", repr(1.0 - v), "limit", repr(Lr), (1.0-v) > Lr, F(1.0-v)-F(Lr))
