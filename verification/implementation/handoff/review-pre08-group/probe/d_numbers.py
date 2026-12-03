# D(3): numbers the tests assert, recomputed.
from fl import *
ok = lambda name, v: print(("ok   " if v else "FAIL ") + name)

edge = 2.7755575615628914e-07
ok("edge: 1e-10*edge == 2^-55", 1e-10 * edge == 2.0**-55)
ok("edge.nextDown below", 1e-10 * down(edge) < 2.0**-55)
p = 0.1 * 3
ok("0.1*3 == 0.30000000000000004, 1.3-p == 1, 1/2.5e-7 == 4e6", p == 0.30000000000000004 and 1.3 - p == 1 and 1.0 / 2.5e-7 == 4_000_000)
ok("0.7*3 == 2.0999999999999996", 0.7 * 3 == 2.0999999999999996)

# aSingletonRowWidens...: 0.7 z + 1e-12 x >= 0.7*3, z = 3
r = Row([0.7, 1e-12], [3, -1], [3, 1], 0.7 * 3, INF); r.fix(0)
ok("rl == 0, rlRounding == 2^-52", r.rl == 0 and r.rlR == 2.0**-52)
tb = -(2.0**-52) / 1e-12
xl = singleton_bound(r.rl, r.rlR, "lower", 1e-12)
ok("widened bound outside true bound, within 1e-12 relative", xl <= tb and xl >= tb * (1 + 1e-12))
# gate table
for a, b, left, value in [(1, 1.3, 1, 1), (3e-7, p, 0, 0), (edge, p, 0, 0), (2.5e-7, 1.3, 1, 4_000_000)]:
    r = Row([0.1, a], [3, -1e7], [3, 1e7], b, b); r.fix(0)
    lo = singleton_bound(r.rl, r.rlR, "lower", a); hi = singleton_bound(r.ru, r.ruR, "upper", a)
    ok("gate a=%g b=%r: left %r E=(%s,%s) -> [%r, %r]" % (a, b, r.rl, r.rlR.hex(), r.ruR.hex(), lo, hi),
       r.rl == left and r.ru == left and r.rlR == 2.0**-55 and r.ruR == 2.0**-55 and lo == value and hi == value)
r = Row([0.1, 2.5e-7], [3, -1e7], [3, 1e7], p, p); r.fix(0)
rng = 2.0**-55 / 2.5e-7
lo = singleton_bound(r.rl, r.rlR, "lower", 2.5e-7); hi = singleton_bound(r.ru, r.ruR, "upper", 2.5e-7)
ok("above the gate: widened strictly outside, within 1e-12", lo < -rng and lo >= -rng * (1 + 1e-12) and hi > rng and hi <= rng * (1 + 1e-12))
r = Row([0.1, down(edge)], [3, -1e7], [3, 1e7], p, p); r.fix(0)
lo = singleton_bound(r.rl, r.rlR, "lower", down(edge)); hi = singleton_bound(r.ru, r.ruR, "upper", down(edge))
ok("one double below the edge: widened to about 1e-10", lo < -1e-10 and lo > -1.001e-10 and hi > 1e-10 and hi < 1.001e-10)

# theGateOfASingletonRowHoldsAtItsEdges
ratio = 1e-10
B = singleton_bound
ok("E == gate: plain", all(B(0, ratio, s, 1) == 0 and B(0, ratio, s, -1) == 0 and B(8, 8 * ratio, s, 4) == 2 and B(8, 8 * ratio, s, -4) == -2 for s in ("lower", "upper")))
ab = up(ratio)
ok("one ulp above", B(0, ab, "lower", 1) < -ratio and B(0, ab, "lower", 1) > -1.001e-10 and B(0, ab, "upper", 1) > ratio and B(0, ab, "upper", 1) < 1.001e-10)
b, known, a = 1.0000001190719527, 1.3978976785462329e-09, 1.0000004755056926
ok("triple 1 precondition", known > ratio * (a * (b / a)))
v = B(b, known, "lower", a)
ok("triple 1: %r <= 0.9999996421685325" % v, v <= 0.9999996421685325 and v > 0.999999642168532)
true1 = (F(b) - F(known)) / F(a)
ok("triple 1: true bound between 0.9999996421685325 and its nextUp", F(0.9999996421685325) < true1 < F(up(0.9999996421685325)) and up(0.9999996421685325) == 0.9999996421685327)
# the mutant "difference not rounded outward"
q_m = down((b - known) / a)
ok("triple 1 kills 'difference not rounded outward' (mutant gives %r, inside the true bound)" % q_m, F(q_m) > true1)
b2, known2, a2 = 1.0000000005253213, 8.019090366319243e-10, 0.7854185431812477
ok("triple 2 precondition", known2 > ratio * (a2 * (b2 / a2)) and up(1.2732065067792095) == 1.2732065067792098)
v2 = B(b2, known2, "lower", a2)
true2 = (F(b2) - F(known2)) / F(a2)
ok("triple 2: %r" % v2, v2 <= 1.2732065067792095 and v2 > 1.273206506779209)
ok("triple 2: true bound strictly between the two doubles", F(1.2732065067792095) < true2 < F(1.2732065067792098))
q_m2 = down(b2 - known2) / a2
ok("triple 2 kills 'quotient not rounded outward' (mutant gives %r)" % q_m2, F(q_m2) > true2)
below = 2.96e-314; scaled = below * 1e300; within = 4e-24
ok("subnormal facts", scaled == 2.9600000000511884e-14 and scaled / below == 1e300 and ratio * below == 5e-324
   and ratio * below * 1e300 == 4.940656458412466e-24 and ratio * (below * 1e300) == 2.9600000000511884e-24)
ok("subnormal widened", B(scaled, within, "lower", below) < 1e300 * (1 - 1.3e-10) and B(scaled, within, "lower", below) > 1e300 * (1 - 1.4e-10))
ok("E at that gate: plain", B(scaled, ratio * scaled, "lower", below) == 1e300)
sub = 1e-320
ok("overflowing quotient", B(1e-5, 2.0**-55, "lower", sub) == INF and B(-1e-5, 2.0**-55, "upper", sub) == -INF
   and B(0.125, 0.25, "lower", sub) == -INF and B(1, 0.25, "lower", sub) == 1.7976931348623157e308)

# aSubstitutedEntryLeavesItsRoundingInTheRowBounds
r = Row([1.0] * 9, [0.0] * 9, [1.0] * 9, -INF, 10.0)
r.substitute(0.1, 3)
ok("row 1: ru == 9.7, ruRounding == (25*2^-55).nextUp", r.ru == 9.7 and r.ruR == up(25 * 2.0**-55) and r.shift == 0.30000000000000004)
r.substitute(1, 0.5)
ok("row 1 after exact entry", r.ru == 9.2 and r.ruR == up(25 * 2.0**-55))
r = Row([1.0] * 9, [0.0] * 9, [1.0] * 9, 1.0, 1.0)
r.substitute(1, 2.0**-60)
ok("row 2 first", r.rl == 1 and r.ru == 1 and r.rlR == 2.0**-60 and r.ruR == 2.0**-60)
r.substitute(1, 2.0**-60)
ok("row 2 second", r.rlR == up(2.0**-59) and r.ruR == up(2.0**-59) and r.shift == 2.0**-59)
r = Row([1.0] * 9, [0.0] * 9, [1.0] * 9, 0.0, 0.5)
r.substitute(0.1, 3)
ok("row 3", r.rl == -0.30000000000000004 and r.ru == 0.19999999999999996 and r.rlR == 2.0**-55 and r.ruR == 2.0**-55)

# aBoundRoundedBySubstitutionForcesNothingBelowItsRounding
r = Row([3, 1, 1e-18], [0.1, 0, 0], [0.1, 1, 1], -INF, 0.1 + 0.2); r.fix(0)
ok("3z + x + 1e-18 w: ru == 0, E == 2^-55, not forcing", r.ru == 0 and r.ruR == 2.0**-55 and r.forcing_side() is None and r.min_activity() == 0)
r = Row([1, 1, 1e-18], [-(2.0**-60), 1, 0], [-(2.0**-60), 2, 1], -INF, 1.0); r.fix(0)
ok("difference: ru == 1, E == 2^-60, not forcing", r.ru == 1 and r.ruR == 2.0**-60 and r.forcing_side() is None)
r = Row([300000.0, 1, 1], [1, 0, 0], [1, 1, 1], -INF, 300000.0); r.fix(0)
ok("knapsack 3e5", r.ru == 0 and r.bound_rounding(True) == 0 and r.forcing_side() == "upper")
# forcingSidesAreRecognised: the 12 rows
exp = ["upper", "lower", None, None, "lower", None, None, None, None, None, None, None]
rls = [-INF, 1, -INF, -INF, 2, -INF, -INF, -INF, -INF, 3, 0.5, -INF]
rus = [0, INF, 1e-3, -1, 2, 5e-8, -5e-8, 2e-7, -2e-7, 0, 0, 5e-324]
rows = [[1, 1], [1, -1]] + [[1, 1]] * 10
got = [Row(rows[i], [0, 0], [1, 1], rls[i], rus[i]).forcing_side() for i in range(12)]
ok("forcingSidesAreRecognised 12 rows: %s" % got, got == exp)
ok("decimal row 10 x 0.1 >= 1: lower", Row([0.1] * 10, [0.0] * 10, [1.0] * 10, 1.0, INF).forcing_side() == "lower")
ok("0.1x+0.2y<=0.3 forcing", Row([0.1, 0.2], [1, 1], [5, 5], -INF, 0.3).forcing_side() == "upper")
ok("low part sign", Row([0.1, 0.2, 5e-7], [1, 1, 0], [5, 5, 1], -INF, 0.3).forcing_side() == "upper"
   and Row([-0.1, -0.2, -5e-7], [1, 1, 0], [5, 5, 1], -0.3, INF).forcing_side() == "lower")
ok("1e-8 x + 1e8 y <= 3e8", Row([1e-8, 1e8], [0, 3], [1, 4], -INF, 3e8).forcing_side() == "upper"
   and Row([1e-8, 1e8], [0, 3], [1, 4], -INF, up(3e8)).forcing_side() is None)
ok("x + 1e-14 w <= 1000: nil", Row([1, 1e-14], [1000, -1], [2000, 1], -INF, 1000.0).forcing_side() is None)
ok("x+y <= 2 - 2^-52: upper", Row([1, 1], [1, 1], [5, 5], -INF, 2 - 2.0**-52).forcing_side() == "upper")
