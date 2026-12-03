# The surviving mutant "E not rounded up": a row with ruRounding != 0 and minFiniteError != 0
# in which the nextUp of their sum decides forcingSide.
from fl import *

def build(k, s=None, order="f_last"):
    # columns: x, y, z, w as in case (b) of theSumsOwnRoundingCountsInTheForcingTest,
    # f: 0.1 fixed at 10*2^k (product 2^k exactly, remainder 2^(k-54)), q: s with lower bound 0.
    y = float.fromhex("0x1.0000000000001p-10")
    z = float.fromhex("0x1.0000000000001p-5")
    w = -(2.0**-5 + 2.0**-10)
    v = 10.0 * 2.0**k
    a = [2.0**49, y, z, w, 0.1, (s if s is not None else 1.0)]
    xl = [1.0, 1.0, 1.0, 0.0, v, 0.0]
    xu = [2.0, 2.0, 2.0, 1.0, v, 1.0]
    ru = 2.0**49 + 2.0**k
    row = Row(a, xl, xu, -INF, ru)
    return row

for k in range(0, 12):
    row = build(k)
    assert F(row.model_ru) == F(2)**49 + F(2)**k
    row.fix(4)
    B, S = row.ruR, row.mn.err
    T = B + S
    exact = F(B) + F(S)
    # s with fl(1e-10*s) == T
    s0 = T / 1e-10
    found = None
    c = s0
    for _ in range(64):
        c = down(c)
    for _ in range(128):
        if 1e-10 * c == T:
            found = c
            break
        c = up(c)
    print("k=%d ru=%r L=(%r,%r) B=%s S=%s  fl(B+S)=%s  exact-fl=%.3g ulp  s=%r" % (
        k, row.ru, row.mn.high, row.mn.low, B.hex(), S.hex(), T.hex(),
        float((exact - F(T)) / F(up(T) - T)), found))
    if found is None:
        continue
    row = build(k, found)
    row.fix(4)
    why = {}; whym = {}
    real = row.forcing_side(why)
    mut = row.forcing_side(whym, mutant=True)
    d_true = row.true_min() - row.true_ru()
    print("    real:", real, " mutant:", mut, " rho=%s E=%s E_mutant=%s seen=%r sigma=%r" % (
        why["rho"].hex(), why["unseen"].hex(), whym["unseen"].hex(), why["seen"], why["sigma"]))
    print("    d_true - rho = %.3g ulp(rho);  d_true = %.17g  smallest term s=%s (%r) < 2^-10: %s" % (
        float((d_true - F(why["rho"])) / F(up(why["rho"]) - why["rho"])), float(d_true), found.hex(), found, found < 2.0**-10))
