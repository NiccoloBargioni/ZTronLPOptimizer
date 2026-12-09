import os
"""Step 1: each change of the amended rule checked by a small case of its own: the case run with
the brief's rule, with that one decision added, and with the whole amended rule.
Run: python3 -I check_decisions.py"""
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from fractions import Fraction as Fr

from common import *  # noqa: F401,F403
import amended as A

OK = []


def show(name, cond, detail):
    OK.append(bool(cond))
    print(("PASS " if cond else "FAIL ") + name + "\n     " + detail)


def P(lp, decisions, tolerances=None, **kw):
    return A.Propagator(lp, tolerances, decisions=decisions, activity=kw.pop("activity", "exact"), **kw)


# --- D-A ------------------------------------------------------------------------------
# (a) gamma itself, exact
for n in (1, 2, 3, 1000, 24001):
    g = A.gamma_up(n)
    q = Fr(n + 3, 2 ** 53)
    exact = q / (1 - q)
    show("D-A gamma_%d rounded up" % n, Fr(g) >= exact and Fr(A.next_down(g)) < exact,
         "gamma = %r, exact %.17g" % (g, float(exact)))
# (b) E on a 3-entry row: E_A - E_brief = gamma*(tau*(u + S_c) + M) to rounding
lp = Problem.dense([[2.0, -3.0, 0.5]], rl=[-inf], ru=[100], xl=[1, -2, 4], xu=[5, 7, 9], integer=[1])
pb, pa = P(lp, set()), P(lp, {"A"})
Eb, Ea = pb.row_allowance(0, True), pa.row_allowance(0, True)
g = A.gamma_up(3)
# minimum uses x0 lower 1 (a>0), x1 upper 7 (a<0), x2 lower 4: M = 2 + 21 + 2 = 25; S_c = 2 + 0.5; u = 1
pred = g * (1e-7 * (1 + 2 + 0.5) + 25)
show("D-A E grows by gamma*(tau*(u+S_c) + M) on 2x0 - 3x1 + 0.5x2", abs((Ea - Eb) - pred) <= 4 * math.ulp(Ea),
     "E brief %r, E D-A %r, difference %r, predicted %r (within 4 ulp(E) = %r)" % (Eb, Ea, Ea - Eb, pred, 4 * math.ulp(Ea)))
# (c) the widening: x <= -1e-12 on [0, 1] (one entry): upper grows by gamma_1*|N|
lp = Problem.dense([[1], [1]], rl=[-inf, -inf], ru=[-1e-12, 100], xl=[0], xu=[1])
ub = P(lp, set()).implied_bounds(0, 0)[1]
ua = P(lp, {"A"}).implied_bounds(0, 0)[1]
show("D-A widening on x <= -1e-12 (gamma_1 = %r)" % A.gamma_up(1), ua > ub and ua - ub < 1e-21,
     "upper brief %r, D-A %r (difference %r: gamma*tau ~ 4.4e-23 plus gamma*|N|)" % (ub, ua, ua - ub))
# (d) H-A's bound form, m = 24000: brief excludes x0 = 2^49, D-A keeps it
m = 24000
rows = [[(0, 1.0)] + [(j, 0.0625) for j in range(1, m + 1)]]
lpH = Problem(m + 1, rows, [-inf], [2.0 ** 49 - 1250], [0] + [1] * m, [2.0 ** 50] + [2] * m, list(range(m + 1)))
point = [2.0 ** 49] + [1.0] * m
ok, why = admits_detail(point, lpH)
for dec in (set(), {"A"}):
    p = P(lpH, dec)
    d = p.implied_bounds(0, 0, detail=True)
    up = d["upper"]
    taken = A.rounded_inward(up, False, 1e-6)
    print("     H-A m=24000 %-6s implied upper of x0 %r = 2^49 %+.6f, integer bound %r" % (
        "brief" if not dec else "D-A", up, up - 2.0 ** 49, taken))
pbH, paH = P(lpH, set()), P(lpH, {"A"})
show("D-A H-A (m = 24000): point admitted, brief cuts it, D-A keeps it",
     ok and A.rounded_inward(pbH.implied_bounds(0, 0)[1], False, 1e-6) < 2.0 ** 49
     and A.rounded_inward(paH.implied_bounds(0, 0)[1], False, 1e-6) >= 2.0 ** 49,
     "admits(p) = %s (%s)" % (ok, why))

# --- D-B ------------------------------------------------------------------------------
lp = Problem(1, [], [], [], [1e6 + 1.5e-6], [1e6 + 0.5], [0])
pb, pB = P(lp, set()), P(lp, {"B"})
show("D-B [1e6+1.5e-6, 1e6+0.5] integer", pb.lower == [1000001.0] and pB.lower == [1e6] and pB.upper == [1e6],
     "brief %s, D-B %s; admits(1e6) = %s" % (S([pb.lower, pb.upper]), S([pB.lower, pB.upper]), admits([1e6], lp)))
lp = Problem(1, [], [], [], [0.2], [3.2], [0])
t15 = tol(1e-7, 1.5)
pb, pB = P(lp, set(), t15), P(lp, {"B"}, t15)
show("D-B integrality 1.5, [0.2, 3.2]", pb.lower == [0.2] and pB.lower == [1] and pB.upper == [3],
     "brief %s (rounds nothing), D-B %s" % (S([pb.lower, pb.upper]), S([pB.lower, pB.upper])))
lp10 = Problem(1, [], [], [], [-10], [10], [0])
q = P(lp10, {"B"}, t15)
q.set_bounds(0, 0.2, 3.2)
show("D-B setBounds with integrality 1.5 keeps the caller's bounds", q.lower == [0.2] and q.upper == [3.2],
     "after setBounds(0.2, 3.2): %s" % S([q.lower, q.upper]))
show("D-B accepted() with integrality 1.5 takes no integer bound", q.accepted(3, 10, 10, True, False) is None
     and q.accepted(3, 10, 10, False, False) == 3, "integer: %r, continuous: %r" % (
         q.accepted(3, 10, 10, True, False), q.accepted(3, 10, 10, False, False)))
lp = Problem(1, [], [], [], [-5e-7], [MAXD := 1.7976931348623157e308], [0])
pB = P(lp, {"B"})
show("D-B -0 becomes +0; a non-finite result keeps the bound", pB.lower == [0.0] and math.copysign(1, pB.lower[0]) > 0
     and pB.upper == [1.7976931348623157e308], "lower %r (sign %+d), upper %r" % (
         pB.lower[0], math.copysign(1, pB.lower[0]), pB.upper[0]))
lp = Problem(1, [], [], [], [3.00000005], [10], [0])
t0 = tol(1e-7, 0.0)
pb, pB = P(lp, set(), t0), P(lp, {"B"}, t0)
show("D-B integrality 0, [3.00000005, 10]", pb.lower == [4] and pB.lower == [3],
     "brief %r, D-B %r; admits(3) = %s" % (pb.lower[0], pB.lower[0], admits([3.0], lp)))
b = 450347580818.0
for side in (True, False):
    v = A.rule_rounded_integer_bound(b, side, 1e-7, 1e-6)
    print("     D-B integral bound b = %r, %s: %r (tau + r*b = %r; fl(b -+ that) = %r)" % (
        b, "lower" if side else "upper", v, 1e-7 + R * b, (b - (1e-7 + R * b)) if side else (b + (1e-7 + R * b))))
# below 4e5: the same as today's rounding, for every valid tolerance
import random  # noqa: E402
random.seed(7)
counts = {}
examples = {}
for _ in range(20000):
    x = random.uniform(-4e5, 4e5) if random.random() < 0.5 else random.randint(-400000, 400000) + random.choice([0, 1e-7, -1e-7, 5e-7, -5e-7, 9e-7, -9e-7, 1.1e-6])
    t = random.choice([1e-6, 1e-9, 0.0, 1e-3, 0.49])
    for side in (True, False):
        old = A.given_to_integer(x, side, t, 0.5)
        new = A.rule_rounded_integer_bound(x, side, 1e-7, t)
        c = counts.setdefault(t, [0, 0])
        c[0] += 1
        if old != new:
            c[1] += 1
            examples.setdefault(t, (x, side, old, new))
for t in sorted(counts):
    print("     t = %r: %d of %d bounds differ from today's rounding%s" % (
        t, counts[t][1], counts[t][0], ("; e.g. x=%r %s: today %r, D-B %r" % (
            examples[t][0], "lower" if examples[t][1] else "upper", examples[t][2], examples[t][3])) if t in examples else ""))
show("D-B equals today's rounding for |b| < 4e5 when t >= tau + r*|b| (t in {1e-6, 1e-3, 0.49})",
     all(counts[t][1] == 0 for t in (1e-6, 1e-3, 0.49)), "")
show("D-B differs (widens) for valid t below tau + r*|b| (t in {0, 1e-9}): the decision's sentence "
     "'for abs(b) below 4e5 and a valid tolerance this is exactly today's rounding' needs t >= tau + r*abs(b)",
     counts[0.0][1] > 0 and counts[1e-9][1] > 0, "")

# --- D-C ------------------------------------------------------------------------------
lp = Problem(1, [[(0, 1.0), (0, 5.0)]], [-inf], [5.9999993], [1], [10])
pt = [0.9999999]
pc = P(lp, set(), scope="column")
pe = P(lp, {"C"})
rc, re_ = pc.propagate(), pe.propagate()
show("D-C 1x + 5x <= 5.9999993 (two entries of one column)", rc[0] == "infeasible" and re_ == "consistent" and inside(pt, pe),
     "column scope (literal PRP-01.4): %s %s; entry scope: %s %s; admits(0.9999999) = %s" % (
         rc, S([pc.lower, pc.upper]), re_, S([pe.lower, pe.upper]), admits(pt, lp)))

# --- D-D ------------------------------------------------------------------------------
lp = Problem.one_row([0.0], -inf, -5e-8, [0], [1])
pl = P(lp, set(), unit="literal")
pd = P(lp, {"D"})
show("D-D 0*x <= -5e-8 (one stored 0)", pl.propagate() == ("infeasible", 0) and pd.propagate() == "consistent",
     "u literal (0): %s; u = 1: consistent; admits(0.5) = %s" % (P(lp, set(), unit="literal").propagate(), admits([0.5], lp)))

# --- D-F ------------------------------------------------------------------------------
rl, ru = 0.5000000505022205, 0.4999999504977796
lp = Problem.dense([[0.5, -0.25]], rl=[rl], ru=[ru], xl=[-1.499999999, -3], xu=[inf, -2], integer=[1])
pt = [-0.499999999, -3.0]
pb, pF = P(lp, set()), P(lp, {"F"})
th_b = 2 * 1e-7 * 0.5 + 2 * R * (abs(rl) + abs(ru))
show("D-F sides 0.5x1 - 0.25x2 in [0.5000000505022205, 0.4999999504977796]",
     pb.propagate() == ("infeasible", 0) and pF.propagate() != ("infeasible", 0),
     "rl - ru = %r, brief threshold %r, + 2 ulp = %r; brief %s, D-F %s; admits(p) = %s" % (
         rl - ru, th_b, th_b + 2 * swift_ulp(max(abs(rl), abs(ru))), P(lp, set()).propagate(), P(lp, {"F"}).propagate(),
         admits(pt, lp)))

# --- D-G ------------------------------------------------------------------------------
lp = Problem.dense([[1]], rl=[0], ru=[1e12], xl=[0.3], xu=[0.2999997999986677])
pt = [0.29999989999933385]
pb, pG = P(lp, set()), P(lp, {"G"})
show("D-G x given [0.3, 0.2999997999986677]", pb.propagate() == ("infeasible", 0) and pG.propagate() == "consistent",
     "brief %s, D-G %s; thresholds %r / %r; admits(p) = %s" % (
         P(lp, set()).propagate(), P(lp, {"G"}).propagate(), 0.3 - (1e-7 + R * 0.3),
         0.2999997999986677 + (1e-7 + R * 0.2999997999986677), admits(pt, lp)))

print("\n%d of %d checks pass" % (sum(OK), len(OK)))
