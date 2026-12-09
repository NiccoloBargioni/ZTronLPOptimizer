# The prototype (rule "second", Swift rounding, running sums) on the instances of the
# non-rounding tests of PropagationTests+Mutants.swift. Run: python3 -I -B proto_checks.py
import sys, math
sys.dont_write_bytecode = True
sys.path.insert(0, '.')
import emu
A = emu.A
INF = math.inf
def P(lp, tau=1e-7, itol=1e-6):
    return A.Propagator(lp, A.Tolerances(tau, itol), rule="second", activity="swift", allowance="running", rounding="swift")
one = A.Problem.one_row
# M09
lp = A.Problem(1, [[(0, 1.0), (0, 5.0)]], [-INF], [5.9999993], [1.0], [10.0])
p = P(lp)
print("M09 admits", A.admits([0.9999999], lp, 1e-7), "implied e0", p.implied_bounds(0, 0), "e1", p.implied_bounds(0, 1))
# M60
rl = float.fromhex("0x1.ad7f29abd325cp-23")
thr = 2 * 1e-7 * 1.0 + 2 * emu.R * (abs(rl) + 0.0) + 2 * math.ulp(max(abs(rl), 0.0))
p = P(one([1.0], rl, 0.0, [-1.0], [1.0])); print("M60 rl-ru == thr", rl - 0.0 == thr, p.propagate(), p.work, p.lower, p.upper)
# M64
lp = one([-1e-12, -1e-12], -8e-12, INF, [-9e26, 8.0], [0.0, 8.0], [0, 1]); p = P(lp); p.fix(0, 0.0)
print("M64 admits", A.admits([0.0, 8.0], lp, 1e-7), p.propagate(), p.work)
# M65 / M66
for name, lp in [("M65", one([1.0], -INF, 5e6 - 5e-5, [5e6], [1e7])), ("M66", one([1.0], -5e6 + 5e-5, INF, [-1e7], [-5e6]))]:
    p = P(lp); print(name, p.propagate(), p.work, p.lower, p.upper, p.queue.rows, "Emin", p.row_allowance(0, True), "Emax", p.row_allowance(0, False))
# M71 / M274
lp = A.Problem(1, [], [], [], [float.fromhex("0x1.6a1dce38efc9ap+6")], [90.52910678815718])
print("M274 admits", A.admits([90.5291068883582], lp, 1e-7), P(lp).propagate(), lp.xl[0])
lp = one([1.0], 0.0, 1e12, [1000.0000002044409], [1000.0])
p = P(lp); print("M71 admits", A.admits([1000.0000001022204], lp, 1e-7), p.propagate(), p.work)
# M72
lp = A.Problem(1, [], [], [], [3e11], [3e11 - 1], [0]); p = P(lp); print("M72a", p.lower, p.upper, p.propagate())
lp = one([1.0], -INF, 100.0, [0.0], [10.0], [0]); p = A.drained(lp, tolerances=A.Tolerances(1e-7, 0.5), rule="second", activity="swift", allowance="running", rounding="swift")
p.set_bounds(0, 3.00000005, 3.0); print("M72b", p.lower, p.upper, p.propagate())
# M74 / M75
for name, xl, xu, pt in [("M74", 1000.0000001022205, 2000.0, 1000.0), ("M75", 0.0, 999.9999998977795, 1000.0)]:
    lp = A.Problem(1, [], [], [], [xl], [xu], [0]); p = P(lp, itol=0.0)
    print(name, "admits", A.admits([pt], lp, 1e-7), p.lower, p.upper)
# M84
lp = one([1.0], -INF, 100.0, [0.0], [10.0], [0]); p = A.drained(lp, tolerances=A.Tolerances(1e-7, 0.5), rule="second", activity="swift", allowance="running", rounding="swift")
p.fix(0, 2.4); print("M84", p.lower, p.upper, p.work, p.queue.rows)
# M100
c = 5000002.999977
lp = one([1.0], c, c, [5000000.0], [5000010.0], [0]); p = A.drained(lp, rule="second", activity="swift", allowance="running", rounding="swift", tolerances=A.Tolerances(1e-7, 1e-6))
print("M100 implied", p.implied_bounds(0, 0)); p.tighten(0); print("M100", p.lower, p.upper, p.queue.rows, p.work)
# M216
lp = one([1.0], 0.1, INF, [0.0], [10.0]); x = 0.5999999999986677
p = P(lp, -0.5); p.set_bounds(0, 0.0, x)
print("M216 admits", A.admits([x], lp, -0.5), A.admits([math.nextafter(x, -INF)], lp, -0.5), p.propagate(), p.lower, p.upper, p.work)
# M227
lp = one([1.0, 1.0], -INF, 2.5, [0.0, -1.0], [10.0, 10.0]); p = P(lp, -0.5); p.set_bounds(1, 0.0, 10.0)
print("M227 admits", A.admits([2.000000000004441, 0.0], lp, -0.5), A.admits([math.nextafter(2.000000000004441, INF), 0.0], lp, -0.5), p.implied_bounds(0, 0))
# M236
lp = one([0.2], -INF, 0.0, [0.0], [INF]); print("M236 admits", A.admits([1e-323], lp, 0.0), P(lp, 0.0).implied_bounds(0, 0))
# M237
lo = 4 * emu.TINY
lp = one([1.0, 1.0, 1.0], -INF, 0.0, [lo] * 3, [1.0] * 3); p = P(lp, 0.0)
print("M237 min_below", p.activity.min_below(0) / emu.TINY, "E", p.row_allowance(0, True) / emu.TINY, p.propagate(), p.upper[0] / emu.TINY, p.work)
