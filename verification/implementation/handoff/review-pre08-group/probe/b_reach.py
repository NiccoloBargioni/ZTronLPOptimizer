# Mutant "reach not rounded up" (isRounding): seen != 0 and unseen != 0, rho == fl(seen + unseen).
from fl import *
T = float.fromhex("0x1.8p-55")
c = T / 1e-10
for _ in range(64): c = down(c)
s = None
for _ in range(128):
    if 1e-10 * c == T: s = c; break
    c = up(c)
print("s =", s.hex(), repr(s))
row = Row([1.0, 0.1, 0.2, s], [2.0**-56, 1, 1, 0], [2.0**-56, 5, 5, 1], -INF, 0.3)
row.fix(0)
why = {}
print("ru", row.ru == 0.3, "ruRounding", row.ruR.hex(), "minErr", row.mn.err, "L", row.mn.high.hex(), row.mn.low.hex())
print("verdict", row.forcing_side(why), why)
# the mutant of isRounding
seen, unseen, rho = why["seen"], why["unseen"], why["rho"]
print("seen", seen.hex(), "unseen", unseen.hex(), "plain sum", (seen + unseen).hex(), "rho", rho.hex(),
      "mutant passes rho:", seen + unseen <= rho, " real passes:", up(seen + unseen) <= rho, "sigma ok:", why["sigma_ok"])
d = row.true_min() - row.true_ru()
print("d_true == rho:", d == F(rho), float(d))
