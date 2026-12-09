import os
"""Every rule-dependent assertion of Tests/ZTronLPCoreTests/PropagationTests.swift (as of
c24c04f), ported to Python and evaluated under
  old      proto/oldrule.py (port of the CURRENT Swift code; must pass everything),
  brief    proto/amended.py rule="brief" (= newrule.py), SwiftActivity backend,
  amended  proto/amended.py rule="amended", SwiftActivity backend.
Each check is (test, line, text, expected value as the test asserts it, actual value).
Not ported (no rule dependence): theRowQueueWrapsAround, `lp ==`, `tolerances ==`, the
unlimited creeping call (run separately: creep_amended.py).

Run: python3 -I current_tests.py            -> prints the checks that fail per rule
     python3 -I current_tests.py --all      -> prints every check
"""
import json
import math
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import amended as A  # noqa: E402
from amended import Problem, Tolerances, INF, SwiftActivity, next_up, next_down  # noqa: E402
from oldrule import OldPropagator  # noqa: E402
from newrule import accepted as accepted_fn  # noqa: E402

inf = INF
nan = math.nan
MAX = 10 ** 18


def S(v):
    if isinstance(v, float):
        return repr(v)
    if isinstance(v, (list, tuple)):
        return "[" + ", ".join(S(x) for x in v) + "]"
    return str(v)


class Env:
    def __init__(self, rule):
        self.rule = rule
        self.checks = []
        self.test = None

    def P(self, lp, tol=None):
        if self.rule == "old":
            return OldPropagator(lp, tol)
        return A.Propagator(lp, tol, activity="swift", rule=self.rule)

    def drained(self, lp, tol=None):
        p = self.P(lp, tol)
        for row in range(lp.m):
            got = p.next_row()
            assert got == row
        assert p.next_row() is None
        return p

    def accepted(self, p, new, old, rng, integer, lower_side):
        limit = None if self.rule == "old" else 0.5
        return accepted_fn(new, old, rng, integer, lower_side, p.itol, limit)

    def implied(self, lp, column):
        entry = next(e for e, (j, _a) in enumerate(lp.rows[0]) if j == column)
        p = self.P(lp)
        b = p.implied_bounds(0, entry)
        return b

    def activity_is_current(self, p):
        fresh = SwiftActivity(p.lp, p.lower, p.upper)
        a = p.activity
        return all(getattr(a, k) == getattr(fresh, k) for k in ("minH", "maxH", "minc", "maxc", "minL", "maxL"))

    def fixed_point(self, p):
        again = p.copy()
        for row in range(p.lp.m):
            again.tighten(row)
            if again.lower != p.lower or again.upper != p.upper or len(again.queue) != 0:
                return False
        return True

    def chk(self, line, text, actual, expected, ok=None):
        if ok is None:
            ok = eqv(actual, expected)
        self.checks.append(dict(test=self.test, line=line, text=text, expected=S(expected), actual=S(actual),
                                ok=bool(ok)))

    def cond(self, line, text, ok, actual=""):
        self.checks.append(dict(test=self.test, line=line, text=text, expected="true", actual=S(actual) if actual != "" else S(bool(ok)),
                                ok=bool(ok)))


def eqv(a, b):
    if isinstance(a, (list, tuple)) and isinstance(b, (list, tuple)):
        return len(a) == len(b) and all(eqv(x, y) for x, y in zip(a, b))
    return a == b


def trip(m, n, items, **kw):
    """SparseCSC.fromTriplets: entries sorted by column within each row (aT order)."""
    rows = [[] for _ in range(m)]
    for (i, j, a) in sorted(items, key=lambda t: (t[0], t[1])):
        rows[i].append((j, float(a)))
    return Problem(n, rows, **kw)


def problem(rows, rl, ru, xl, xu, integer=()):
    return Problem.dense(rows, rl=rl, ru=ru, xl=xl, xu=xu, integer=integer)


def one_row(coefficients, rl, ru, xl, xu, integer=()):
    return Problem.one_row(coefficients, rl, ru, xl, xu, integer)


def example():
    return trip(3, 3, [(0, 0, 2), (0, 1, 3), (1, 0, 1), (1, 2, -1)], rl=[-inf, -1, 0], ru=[12, inf, 0],
                xl=[0, -1, 0], xu=[4, 2, inf], integer=[1])


def tol(primal=1e-7, integrality=1e-6):
    return Tolerances(primal, integrality)


def plus(v):
    return math.copysign(1.0, v) > 0


# ------------------------------------------------------------------------------------------
def aNewPropagatorHoldsTheProblemBounds(E):
    E.test = "aNewPropagatorHoldsTheProblemBounds"
    lp = example()
    p = E.P(lp)
    E.chk(34, "propagator.lower == [0, -1, 0]", p.lower, [0, -1, 0])
    E.chk(35, "propagator.upper == [4, 2, inf]", p.upper, [4, 2, inf])
    E.chk(40, "queue.count == 3", len(p.queue), 3)
    E.chk(43, "queue.rows == [0, 1, 2]", p.queue.rows, [0, 1, 2])
    E.chk(49, "work == 0", p.work, 0)
    E.cond(56, "activity == RowActivity(lp, xl, xu)", E.activity_is_current(p))
    E.chk(57, "minActivity(0) == -3", p.activity.min_nearest(0), -3)
    E.chk(58, "maxActivity(0) == 14", p.activity.max_nearest(0), 14)
    E.chk(59, "minActivity(1) == -inf", p.activity.min_nearest(1), -inf)
    E.chk(60, "minInfinite[1] == 1", p.activity.minc[1], 1)
    E.chk(61, "maxActivity(1) == 4", p.activity.max_nearest(1), 4)
    custom = E.P(lp, tol(1e-5, 1e-4))
    E.chk(72, "custom.lower == lp.xl", custom.lower, lp.xl)
    E.chk(73, "custom.upper == lp.xu", custom.upper, lp.xu)
    rowless = Problem(2, [], [], [], [-inf, 1], [3, 1])
    empty = E.P(rowless)
    E.chk(79, "empty.lower == [-inf, 1]", empty.lower, [-inf, 1])
    E.chk(80, "empty.upper == [3, 1]", empty.upper, [3, 1])
    fractional = trip(2, 4, [(0, 0, 2), (0, 1, 3), (1, 2, 1), (1, 3, 1)], rl=[-inf, -inf], ru=[100, 100],
                      xl=[0.5, 3.2, 0.5, -2.9999999], xu=[3.0000000001, 3.8, 3.0000000001, inf], integer=[0, 1, 3])
    r = E.P(fractional)
    E.chk(106, "rounded.lower == [1, 4, 0.5, -3]", r.lower, [1, 4, 0.5, -3])
    E.chk(107, "rounded.upper == [3, 3, 3.0000000001, inf]", r.upper, [3, 3, 3.0000000001, inf])
    E.chk(111, "rounded.minActivity(0) == 14", r.activity.min_nearest(0), 14)
    E.chk(112, "rounded.maxActivity(0) == 15", r.activity.max_nearest(0), 15)
    E.chk(113, "rounded.minActivity(1) == -2.5", r.activity.min_nearest(1), -2.5)
    E.chk(119, "rounded.queue.rows == [0, 1]", r.queue.rows, [0, 1])
    near = one_row([1], 0, 10, [1.0005], [2.9995], integer=[0])
    E.chk(128, "LinearPropagator(near, integrality 1e-3).lower == [1]", E.P(near, tol(1e-7, 1e-3)).lower, [1])
    E.chk(129, "LinearPropagator(near, integrality 1e-3).upper == [3]", E.P(near, tol(1e-7, 1e-3)).upper, [3])
    E.chk(130, "LinearPropagator(near).lower == [2]", E.P(near).lower, [2])
    E.chk(131, "LinearPropagator(near).upper == [2]", E.P(near).upper, [2])
    for t in [-1e-9, nan, inf]:
        kept = E.P(near, tol(1e-7, t))
        E.chk(138, "integrality %r: kept.lower == [1.0005]" % t, kept.lower, [1.0005])
        E.chk(139, "integrality %r: kept.upper == [2.9995]" % t, kept.upper, [2.9995])
    odd = one_row([1, 1], 0, 10, [nan, -inf], [2.5, 7.5], integer=[0, 1])
    ob = E.P(odd)
    E.cond(144, "oddBounds.lower[0].isNaN && lower[1] == -inf", math.isnan(ob.lower[0]) and ob.lower[1] == -inf)
    E.chk(145, "oddBounds.upper == [2, 7]", ob.upper, [2, 7])


def impliedBoundsMatchHandComputation(E):
    E.test = "impliedBoundsMatchHandComputation"
    s = one_row([1, 1], -inf, 4, [0, 0], [inf, inf])
    b = E.implied(s, 0)
    E.chk(183, "x+y<=4, x: lower == -inf", b[0], -inf)
    E.chk(184, "x+y<=4, x: upper == 4", b[1], 4)
    b = E.implied(s, 1)
    E.chk(186, "x+y<=4, y: lower == -inf", b[0], -inf)
    E.chk(187, "x+y<=4, y: upper == 4", b[1], 4)
    d = one_row([1, -1], -inf, 4, [0, 0], [inf, inf])
    b = E.implied(d, 0)
    E.chk(193, "x-y<=4, x: lower == -inf", b[0], -inf)
    E.chk(194, "x-y<=4, x: upper == inf", b[1], inf)
    b = E.implied(d, 1)
    E.chk(199, "x-y<=4, y: lower == -4", b[0], -4)
    E.chk(200, "x-y<=4, y: upper == inf", b[1], inf)
    rg = one_row([2, -4], 1, 10, [0, -1], [3, 2])
    b = E.implied(rg, 0)
    E.chk(209, "1<=2x-4y<=10, x: lower == -1.5", b[0], -1.5)
    E.chk(210, "1<=2x-4y<=10, x: upper == 9", b[1], 9)
    b = E.implied(rg, 1)
    E.chk(212, "1<=2x-4y<=10, y: lower == -2.5", b[0], -2.5)
    E.chk(213, "1<=2x-4y<=10, y: upper == 1.25", b[1], 1.25)
    t = one_row([1, 1], 1, 1, [0, -1e-17], [5, 1e-17])
    b = E.implied(t, 0)
    E.chk(221, "1<=x+y<=1: lower == (1.0).nextDown", b[0], next_down(1.0))
    E.chk(222, "1<=x+y<=1: upper == (1.0).nextUp", b[1], next_up(1.0))
    tn = one_row([-1, 1], 1, 1, [-5, -1e-17], [0, 1e-17])
    b = E.implied(tn, 0)
    E.chk(228, "1<=-x+y<=1: lower == -(1.0).nextUp", b[0], -next_up(1.0))
    E.chk(229, "1<=-x+y<=1: upper == -(1.0).nextDown", b[1], -next_down(1.0))
    b = E.implied(one_row([1, 1], -inf, nan, [0, 0], [1, 1]), 0)
    E.chk(235, "NaN side: (-inf, inf)", list(b), [-inf, inf])
    b = E.implied(one_row([1, 1], inf, -inf, [0, 0], [1, 1]), 0)
    E.chk(240, "wrong-way sides: (-inf, inf)", list(b), [-inf, inf])
    nb = one_row([1, 1], -inf, 4, [0, nan], [1, 1])
    E.chk(246, "NaN bound on y, x: (-inf, inf)", list(E.implied(nb, 0)), [-inf, inf])
    b = E.implied(nb, 1)
    E.chk(249, "NaN bound on y, y: lower == -inf", b[0], -inf)
    E.chk(250, "NaN bound on y, y: upper == 4", b[1], 4)
    for c in [0.0, nan]:
        E.chk(255, "coefficient %r: (-inf, inf)" % c, list(E.implied(one_row([c, 1], 0, 4, [0, 0], [1, 1]), 0)), [-inf, inf])
    for c in [1e-300, -1e-300]:
        E.chk(268, "%r x >= 1e300: (-inf, inf)" % c, list(E.implied(one_row([c], 1e300, inf, [0], [1]), 0)), [-inf, inf])
        E.chk(272, "%r x <= -1e300: (-inf, inf)" % c, list(E.implied(one_row([c], -inf, -1e300, [0], [1]), 0)), [-inf, inf])


def anImpliedBoundKeepsEveryFeasiblePointOfALargeRow(E):
    E.test = "anImpliedBoundKeepsEveryFeasiblePointOfALargeRow"
    large = one_row([0.05, 1, 1], -inf, 1e15 + 0.125, [0, 1e15, 0.0749999], [1, 1e15, 1])
    b = E.implied(large, 0)
    E.cond(293, "large: upper >= 1", b[1] >= 1, b[1])
    E.chk(294, "large: upper == 2.5", b[1], 2.5)
    E.chk(295, "large: lower == -inf", b[0], -inf)
    mirrored = one_row([0.05, 1, 1], -(1e15 + 0.125), inf, [-1, -1e15, -1], [0, -1e15, -0.0749999])
    b = E.implied(mirrored, 0)
    E.cond(304, "mirrored: lower <= -1", b[0] <= -1, b[0])
    E.chk(305, "mirrored: lower == -2.5", b[0], -2.5)
    E.chk(306, "mirrored: upper == inf", b[1], inf)
    integer = one_row([0.01, 1, 1], -inf, 1000000000.0200001, [0, 1e9, 1.0003580322223992e-07], [10, 1e9, 1], integer=[0])
    b = E.implied(integer, 0)
    E.cond(320, "1e9 row: upper >= 2", b[1] >= 2, b[1])
    E.chk(321, "1e9 row: upper == 2.0000100135803223", b[1], 2.0000100135803223)
    E.chk(322, "1e9 row: lower == -inf", b[0], -inf)
    c, fixed, z0, step = 0.6063151133477824, 1644299513976797.0, -0.05942802945410417, 2.0 ** -38
    lossy = one_row([step, c, 1, -c], -inf, z0 + step, [0, fixed, z0, fixed], [10, fixed, z0, fixed], integer=[0])
    b = E.implied(lossy, 0)
    E.cond(343, "lossy: upper >= 1", b[1] >= 1, b[1])
    E.chk(344, "lossy: upper == 1 + 2^-19", b[1], 1 + 2.0 ** -19)
    E.chk(345, "lossy: lower == -inf", b[0], -inf)


def boundsAreRoundedInwardAndThresholded(E):
    E.test = "boundsAreRoundedInwardAndThresholded"
    p = E.P(example())
    acc = lambda *a: E.accepted(p, *a)  # noqa: E731
    cases = [
        (359, (2.9999999, 10, 10, True, False), 3), (360, (2.4, 10, 10, True, False), 2),
        (362, (2.0000001, 0, 10, True, True), 2), (363, (2.4, 0, 10, True, True), 3),
        (366, (2.99999, 10, 10, True, False), 2), (367, (2.00001, 0, 10, True, True), 3),
        (371, (3.2, 3, 3, True, False), None), (372, (2.5, 3, 3, True, True), None),
        (373, (5.5, 3, 3, True, False), None), (377, (1999999.3, 2e6, 2e6, True, False), None),
        (378, (1999996.5, 2e6, 2e6, True, False), 1999996), (382, (9007199254740994.0, -inf, inf, True, True), 9007199254740994.0),
        (389, (1 - 1e-5, 1, 1, False, False), None), (390, (1e-5, 0, 1, False, True), None),
        (391, (0.99, 1, 1, False, False), 0.99), (392, (0.01, 0, 1, False, True), 0.01),
        (393, (2.4, 10, 10, False, False), 2.4), (395, (99.95, 100, 100, False, False), None),
        (396, (99.5, 100, 100, False, False), 99.5), (399, (9, 10, 1000, False, False), None),
        (400, (8.5, 10, 1000, False, False), 8.5),
        (414, (1999998.2, 2e6, 1, True, False), 1999998), (420, (5000000, 5000005, 5, True, False), 5000000),
        (423, (5000001, 5000005, 5, True, False), None), (425, (5000005, 5000000, 5, True, True), 5000005),
        (431, (0, 1e-5, 1e-5, False, False), 0), (432, (1e-6, 1e-5, 1e-5, False, False), None),
        (435, (0.0005, 0, 0, False, True), 0.0005), (436, (6.5, 7, 0, True, False), 6),
        (437, (0, 0, 0, False, True), None), (438, (7.3, 7, 0, True, False), None),
        (439, (-1, 0, 0, False, True), None), (443, (1999998.2, 2e6, -3, True, False), None),
        (447, (5, 0, inf, False, True), 5), (448, (1e-5, 0, inf, False, True), None),
        (450, (1e6 + 500, 1e6, inf, False, True), None), (451, (1e6 + 2000, 1e6, inf, False, True), 1e6 + 2000),
        (455, (5, 0, nan, False, True), 5), (456, (1e-5, 0, nan, False, True), None),
        (460, (1e-9, -inf, inf, False, True), 1e-9), (461, (1e30, inf, inf, False, False), 1e30),
        (462, (2.5, inf, inf, True, False), 2), (463, (2.5, -inf, inf, True, True), 3),
        (467, (2, 3, 10, False, False), 2), (468, (2, 3, 10, False, True), None),
        (469, (4, 3, 10, False, True), 4), (470, (4, 3, 10, False, False), None),
        (471, (3, 3, 10, False, True), None), (472, (3, 3, 10, False, False), None),
        (491, (5, inf, -inf, False, True), None), (492, (5, -inf, -inf, False, False), None),
    ]
    for (i, r) in enumerate(range(1)):
        pass
    for rng in [0.01, -2.0]:
        cases.append((404, (0.0005, 0, rng, False, True), None))
        cases.append((405, (0.005, 0, rng, False, True), 0.005))
    for lower_side in [True, False]:
        for integer in [True, False]:
            for new in [nan, inf, -inf]:
                cases.append((478, (new, 0, 1, integer, lower_side), None))
                cases.append((479, (new, -inf if lower_side else inf, inf, integer, lower_side), None))
            cases.append((484, (5, nan, nan, integer, lower_side), None))
            cases.append((486, (-5, nan, nan, integer, lower_side), None))
    for (line, args, expected) in cases:
        E.chk(line, "accepted%r == %r" % (args, expected), acc(*args), expected)
    lenient = E.P(example(), tol(1e-7, 1e-3))
    E.chk(500, "lenient accepted(2.9995, 10, 10, int, up) == 3", E.accepted(lenient, 2.9995, 10, 10, True, False), 3)
    unusable = E.P(example(), tol(1e-7, nan))
    E.chk(505, "NaN integrality: accepted int == nil", E.accepted(unusable, 2.4, 10, 10, True, False), None)
    E.chk(506, "NaN integrality: accepted cont == 2.4", E.accepted(unusable, 2.4, 10, 10, False, False), 2.4)
    for t in [-0.5, -1e-9, inf, -inf]:
        w = E.P(example(), tol(1e-7, t))
        E.chk(513, "integrality %r: accepted(3, 10, 10, int, up) == nil" % t, E.accepted(w, 3, 10, 10, True, False), None)
        E.chk(514, "integrality %r: accepted(3, 0, 10, int, low) == nil" % t, E.accepted(w, 3, 0, 10, True, True), None)
        E.chk(515, "integrality %r: accepted(3, inf, inf, int, up) == nil" % t, E.accepted(w, 3, inf, inf, True, False), None)
        E.chk(516, "integrality %r: accepted(3, 10, 10, cont, up) == 3" % t, E.accepted(w, 3, 10, 10, False, False), 3)


def tighteningARowQueuesItsNeighbours(E):
    E.test = "tighteningARowQueuesItsNeighbours"
    lp = trip(3, 3, [(0, 0, 2), (0, 1, 3), (1, 0, 1), (1, 2, 1), (2, 2, 1)], rl=[-inf] * 3, ru=[6, 20, 15],
              xl=[0, 0, 0], xu=[10, 10, 10], integer=[0, 1, 2])
    p = E.drained(lp)
    p.tighten(0)
    E.chk(610, "lower == [0, 0, 0]", p.lower, [0, 0, 0])
    E.chk(611, "upper == [3, 2, 10]", p.upper, [3, 2, 10])
    E.chk(612, "queue.rows == [1]", p.queue.rows, [1])
    E.chk(613, "work == 5", p.work, 5)
    E.cond(614, "activityIsCurrent", E.activity_is_current(p))
    E.chk(616, "maxActivity(0) == 12", p.activity.max_nearest(0), 12)
    E.chk(617, "maxActivity(1) == 13", p.activity.max_nearest(1), 13)
    p.tighten(0)
    E.chk(621, "again: upper == [3, 2, 10]", p.upper, [3, 2, 10])
    E.chk(622, "again: queue.rows == [1]", p.queue.rows, [1])
    E.chk(623, "again: work == 7", p.work, 7)
    p.tighten(1)
    p.tighten(2)
    E.chk(628, "rows 1, 2: upper == [3, 2, 10]", p.upper, [3, 2, 10])
    E.chk(629, "rows 1, 2: queue.rows == [1]", p.queue.rows, [1])
    E.chk(630, "rows 1, 2: work == 10", p.work, 10)
    fresh = E.P(lp)
    fresh.tighten(0)
    E.chk(635, "fresh.upper == [3, 2, 10]", fresh.upper, [3, 2, 10])
    E.chk(636, "fresh.queue.rows == [0, 1, 2]", fresh.queue.rows, [0, 1, 2])
    eq = trip(2, 2, [(0, 0, 3), (0, 1, 2), (1, 1, 1)], rl=[10, -inf], ru=[10, 100], xl=[0, 0], xu=[10, 10], integer=[0, 1])
    c = E.drained(eq)
    c.tighten(0)
    E.chk(658, "chained 1: lower == [0, 1]", c.lower, [0, 1])
    E.chk(659, "chained 1: upper == [3, 5]", c.upper, [3, 5])
    E.chk(660, "chained 1: queue.rows == [1, 0]", c.queue.rows, [1, 0])
    E.chk(661, "chained 1: work == 5", c.work, 5)
    E.cond(662, "chained 1: activityIsCurrent", E.activity_is_current(c))
    c.tighten(0)
    E.chk(664, "chained 2: lower == [0, 2]", c.lower, [0, 2])
    E.chk(665, "chained 2: upper == [2, 5]", c.upper, [2, 5])
    E.chk(666, "chained 2: work == 10", c.work, 10)
    c.tighten(0)
    E.chk(668, "chained 3: lower == [0, 2]", c.lower, [0, 2])
    E.chk(669, "chained 3: upper == [2, 5]", c.upper, [2, 5])
    E.chk(670, "chained 3: queue.rows == [1, 0]", c.queue.rows, [1, 0])
    E.chk(671, "chained 3: work == 12", c.work, 12)
    E.cond(672, "chained 3: activityIsCurrent", E.activity_is_current(c))
    mixed = trip(4, 3, [(0, 0, 1), (0, 1, -1), (1, 2, 4), (3, 0, 1), (3, 2, 1)], rl=[-inf, 2, -inf, -inf],
                 ru=[2, 10, 0, 100], xl=[0, 0, 0], xu=[10, 3, 10])
    s = E.drained(mixed)
    s.tighten(2)
    E.chk(690, "mixed row 2: work == 0", s.work, 0)
    E.cond(691, "mixed row 2: queue.isEmpty", s.queue.is_empty, s.queue.rows)
    s.tighten(1)
    E.chk(693, "mixed row 1: lower == [0, 0, 0.5]", s.lower, [0, 0, 0.5])
    E.chk(694, "mixed row 1: upper == [10, 3, 2.5]", s.upper, [10, 3, 2.5])
    E.chk(695, "mixed row 1: queue.rows == [3]", s.queue.rows, [3])
    E.chk(696, "mixed row 1: work == 3", s.work, 3)
    s.tighten(0)
    E.chk(698, "mixed row 0: lower == [0, 0, 0.5]", s.lower, [0, 0, 0.5])
    E.chk(699, "mixed row 0: upper == [5, 3, 2.5]", s.upper, [5, 3, 2.5])
    E.chk(700, "mixed row 0: queue.rows == [3]", s.queue.rows, [3])
    E.chk(701, "mixed row 0: work == 7", s.work, 7)
    E.cond(702, "mixed: activityIsCurrent", E.activity_is_current(s))
    crossing = problem([[1]], [7], [inf], [0], [5])
    x = E.drained(crossing)
    x.tighten(0)
    E.chk(711, "x>=7 on [0,5]: lower == [7]", x.lower, [7])
    E.chk(712, "x>=7 on [0,5]: upper == [5]", x.upper, [5])
    E.cond(713, "x>=7: activityIsCurrent", E.activity_is_current(x))
    E.cond(714, "x>=7: minActivity(0) == 7 && maxActivity(0) == 5",
           x.activity.min_nearest(0) == 7 and x.activity.max_nearest(0) == 5,
           [x.activity.min_nearest(0), x.activity.max_nearest(0)])
    twice = Problem(1, [[(0, 1.0), (0, 1.0)]], [-inf], [6], [0], [10])
    d = E.drained(twice)
    E.chk(726, "x+x<=6: maxActivity(0) == 20", d.activity.max_nearest(0), 20)
    d.tighten(0)
    E.chk(728, "x+x<=6: lower == [0]", d.lower, [0])
    E.chk(729, "x+x<=6: upper == [6]", d.upper, [6])
    E.chk(730, "x+x<=6: queue.rows == [0]", d.queue.rows, [0])
    E.chk(731, "x+x<=6: work == 4", d.work, 4)
    E.chk(732, "x+x<=6: maxActivity(0) == 12", d.activity.max_nearest(0), 12)
    E.cond(733, "x+x<=6: activityIsCurrent", E.activity_is_current(d))
    d.next_row()
    d.tighten(0)
    E.chk(737, "x+x<=6 again: upper == [6]", d.upper, [6])
    E.cond(738, "x+x<=6 again: queue.isEmpty", d.queue.is_empty, d.queue.rows)
    E.chk(739, "x+x<=6 again: work == 6", d.work, 6)


def aBoundThatCrossesByRoundingFixesTheColumn(E):
    E.test = "aBoundThatCrossesByRoundingFixesTheColumn"
    s = problem([[1, 1], [1, 1]], [0.3, -inf], [0.3, 100], [0.1, 0.2], [0.1, 0.2])
    f = E.drained(s)
    E.chk(776, "x+y=0.3: impliedBounds(0, x).upper == 0.09999999999999998", f.implied_bounds(0, 0)[1], 0.09999999999999998)
    f.tighten(0)
    E.chk(778, "x+y=0.3: lower == [0.1, 0.2]", f.lower, [0.1, 0.2])
    E.chk(779, "x+y=0.3: upper == [0.1, 0.2]", f.upper, [0.1, 0.2])
    E.cond(780, "x+y=0.3: queue.isEmpty", f.queue.is_empty, f.queue.rows)
    E.chk(781, "x+y=0.3: work == 2", f.work, 2)
    barely = problem([[1], [1]], [-inf, -inf], [-1e-12, 100], [0], [1])
    p = E.drained(barely)
    p.tighten(0)
    E.chk(790, "x<=-1e-12: lower == [0]", p.lower, [0])
    E.chk(791, "x<=-1e-12: upper == [0]", p.upper, [0])
    E.chk(792, "x<=-1e-12: queue.rows == [1]", p.queue.rows, [1])
    E.chk(793, "x<=-1e-12: work == 3", p.work, 3)
    E.cond(794, "x<=-1e-12: activityIsCurrent", E.activity_is_current(p))
    E.chk(797, "x<=-1e-12: nextRow() == 1", p.next_row(), 1)
    p.tighten(0)
    E.cond(799, "x<=-1e-12 again: lower == [0] && upper == [0]", p.lower == [0] and p.upper == [0], [p.lower, p.upper])
    E.cond(800, "x<=-1e-12 again: queue.isEmpty", p.queue.is_empty, p.queue.rows)
    E.chk(801, "x<=-1e-12 again: work == 4", p.work, 4)
    clearly = problem([[1], [1]], [-inf, -inf], [-1e-3, 100], [0], [1])
    e = E.drained(clearly)
    e.tighten(0)
    E.chk(808, "x<=-1e-3: lower == [0]", e.lower, [0])
    E.chk(809, "x<=-1e-3: upper == [-1e-3]", e.upper, [-1e-3])
    E.chk(810, "x<=-1e-3: queue.rows == [1]", e.queue.rows, [1])
    E.cond(811, "x<=-1e-3: activityIsCurrent", E.activity_is_current(e))
    pa = E.drained(problem([[1]], [1 + 1e-12], [inf], [0], [1]))
    pa.tighten(0)
    E.cond(818, "x>=1+1e-12: lower == [1] && upper == [1]", pa.lower == [1] and pa.upper == [1], [pa.lower, pa.upper])
    ea = E.drained(problem([[1]], [1.001], [inf], [0], [1]))
    ea.tighten(0)
    E.cond(822, "x>=1.001: lower == [1.001] && upper == [1]", ea.lower == [1.001] and ea.upper == [1], [ea.lower, ea.upper])
    narrow = problem([[1], [1]], [5, -inf], [5 - 1e-12, 100], [0], [10])
    b = E.drained(narrow)
    b.tighten(0)
    E.chk(835, "5<=x<=5-1e-12: lower == [5]", b.lower, [5])
    E.chk(836, "5<=x<=5-1e-12: upper == [5]", b.upper, [5])
    E.chk(837, "5<=x<=5-1e-12: queue.rows == [1]", b.queue.rows, [1])
    E.chk(838, "5<=x<=5-1e-12: work == 3", b.work, 3)
    E.cond(839, "5<=x<=5-1e-12: activityIsCurrent", E.activity_is_current(b))
    scaled = problem([[2.0 ** -17, 1], [1, 1]], [1000000.3000022889, -inf], [1000000.3000022889, 1e9],
                     [0.3, 1000000.3], [0.3, 1000000.3])
    sm = E.drained(scaled)
    ix = sm.implied_bounds(0, 0)
    E.chk(858, "2^-17 row: impliedForX.lower == 0.3000030517578125", ix[0], 0.3000030517578125)
    E.cond(859, "2^-17 row: lower - 0.3 > 1e-7 && 2^-17*(lower - 0.3) < 1e-7",
           ix[0] - 0.3 > 1e-7 and 2.0 ** -17 * (ix[0] - 0.3) < 1e-7, ix[0])
    sm.tighten(0)
    E.chk(861, "2^-17 row: lower == [0.3, 1000000.3]", sm.lower, [0.3, 1000000.3])
    E.chk(862, "2^-17 row: upper == [0.3, 1000000.3]", sm.upper, [0.3, 1000000.3])
    E.cond(863, "2^-17 row: queue.isEmpty", sm.queue.is_empty, sm.queue.rows)
    E.chk(864, "2^-17 row: work == 2", sm.work, 2)
    decimal = problem([[1e-5, 1], [1, 1]], [1000000.3000030001, -inf], [1000000.3000030001, 1e9],
                      [0.3, 1000000.3], [0.3, 1000000.3])
    lo = E.drained(decimal)
    o = lo.implied_bounds(0, 0)
    E.cond(877, "1e-5 row: 0.29999 < outward.lower < 0.3", 0.29999 < o[0] < 0.3, o[0])
    E.cond(878, "1e-5 row: 0.3 < outward.upper < 0.30002", 0.3 < o[1] < 0.30002, o[1])
    lo.tighten(0)
    E.chk(880, "1e-5 row: lower == [0.3, 1000000.3]", lo.lower, [0.3, 1000000.3])
    E.chk(881, "1e-5 row: upper == [0.3, 1000000.3]", lo.upper, [0.3, 1000000.3])
    E.cond(882, "1e-5 row: queue.isEmpty", lo.queue.is_empty, lo.queue.rows)
    E.chk(883, "1e-5 row: work == 2", lo.work, 2)
    un = E.drained(problem([[1, 1]], [1000000.6000023], [1000000.6000023], [0.3, 1000000.3], [0.3, 1000000.3]))
    un.tighten(0)
    E.cond(891, "x+y=1000000.6000023: 0.3000022 < lower[0] < 0.3000024", 0.3000022 < un.lower[0] < 0.3000024, un.lower[0])
    E.chk(892, "x+y=1000000.6000023: upper[0] == 0.3", un.upper[0], 0.3)
    ca = problem([[1], [1]], [-inf, -inf], [1e9 - 2, 1e12], [1e9], [1e9 - 1])
    k = E.drained(ca)
    E.cond(904, "[1e9, 1e9-1]: starts lower == [1e9] && upper == [1e9]", k.lower == [1e9] and k.upper == [1e9], [k.lower, k.upper])
    k.tighten(0)
    E.chk(906, "[1e9, 1e9-1], x<=1e9-2: lower == [1e9]", k.lower, [1e9])
    E.chk(907, "[1e9, 1e9-1], x<=1e9-2: upper == [1e9]", k.upper, [1e9])
    E.cond(908, "[1e9, 1e9-1], x<=1e9-2: queue.isEmpty", k.queue.is_empty, k.queue.rows)
    E.chk(909, "[1e9, 1e9-1], x<=1e9-2: work == 1", k.work, 1)
    cb = problem([[1], [1]], [1e9 + 2, -inf], [inf, 1e12], [1e9 + 1], [1e9])
    kb = E.drained(cb)
    kb.tighten(0)
    E.chk(915, "[1e9+1, 1e9], x>=1e9+2: lower == [1e9+1]", kb.lower, [1e9 + 1])
    E.chk(916, "[1e9+1, 1e9], x>=1e9+2: upper == [1e9+1]", kb.upper, [1e9 + 1])
    E.cond(917, "[1e9+1, 1e9], x>=1e9+2: queue.isEmpty", kb.queue.is_empty, kb.queue.rows)
    big, slight = 2.0 ** 30, 2.0 ** -40
    cw = problem([[slight], [1]], [-inf, -inf], [slight * (big - 512), 1e12], [big], [big - 256])
    kw = E.drained(cw)
    E.cond(931, "[2^30, 2^30-256]: starts as given", kw.lower == [big] and kw.upper == [big - 256], [kw.lower, kw.upper])
    kw.tighten(0)
    E.chk(933, "[2^30, 2^30-256] 2^-40 row: lower == [2^30]", kw.lower, [big])
    E.chk(934, "[2^30, 2^30-256] 2^-40 row: upper == [2^30-256]", kw.upper, [big - 256])
    E.cond(935, "[2^30, 2^30-256] 2^-40 row: queue.isEmpty", kw.queue.is_empty, kw.queue.rows)
    E.chk(936, "[2^30, 2^30-256] 2^-40 row: work == 1", kw.work, 1)
    cwb = problem([[slight], [1]], [slight * (big + 768), -inf], [inf, 1e12], [big + 256], [big])
    kwb = E.drained(cwb)
    kwb.tighten(0)
    E.chk(942, "[2^30+256, 2^30] 2^-40 row: lower == [2^30+256]", kwb.lower, [big + 256])
    E.chk(943, "[2^30+256, 2^30] 2^-40 row: upper == [2^30]", kwb.upper, [big])
    E.cond(944, "[2^30+256, 2^30] 2^-40 row: queue.isEmpty", kwb.queue.is_empty, kwb.queue.rows)
    E.chk(945, "[2^30+256, 2^30] 2^-40 row: work == 1", kwb.work, 1)
    kh = E.drained(problem([[slight], [1]], [-inf, -inf], [2 * slight, 1e12], [5], [3], integer=[0]))
    kh.tighten(0)
    E.chk(954, "integer [5,3], 2^-40 x <= 2^-39: lower == [5]", kh.lower, [5])
    E.chk(955, "integer [5,3], 2^-40 x <= 2^-39: upper == [3]", kh.upper, [3])
    E.cond(956, "integer [5,3], 2^-40 x <= 2^-39: queue.isEmpty", kh.queue.is_empty, kh.queue.rows)
    E.chk(957, "integer [5,3], 2^-40 x <= 2^-39: work == 1", kh.work, 1)
    whole = problem([[1]], [-inf], [2e7 - 1], [2e7], [2e7], integer=[0])
    w = E.drained(whole)
    w.tighten(0)
    E.chk(969, "x fixed 2e7, x<=2e7-1: lower == [2e7]", w.lower, [2e7])
    E.chk(970, "x fixed 2e7, x<=2e7-1: upper == [2e7]", w.upper, [2e7])
    E.chk(971, "x fixed 2e7, x<=2e7-1: work == 1", w.work, 1)
    wr = E.P(whole)
    E.chk(973, "x fixed 2e7, x<=2e7-1: propagate == infeasible(0)", wr.propagate(MAX), ("infeasible", 0))
    E.chk(974, "x fixed 2e7, x<=2e7-1: work == 0", wr.work, 0)
    h = E.drained(problem([[1]], [-inf], [99], [100], [100], integer=[0]))
    h.tighten(0)
    E.chk(980, "x fixed 100, x<=99: lower == [100]", h.lower, [100])
    E.chk(981, "x fixed 100, x<=99: upper == [99]", h.upper, [99])
    nearly = problem([[0.01], [1]], [-inf, -inf], [0.029999985, 100], [3], [10], integer=[0])
    ra = E.drained(nearly)
    iu = ra.implied_bounds(0, 0)[1]
    E.cond(996, "0.01x<=0.029999985: 2.99999849 < impliedUpper < 2.99999851", 2.99999849 < iu < 2.99999851, iu)
    ra.tighten(0)
    E.chk(998, "0.01x<=0.029999985 int [3,10]: lower == [3]", ra.lower, [3])
    E.chk(999, "0.01x<=0.029999985 int [3,10]: upper == [3]", ra.upper, [3])
    E.chk(1000, "0.01x<=0.029999985 int [3,10]: queue.rows == [1]", ra.queue.rows, [1])
    E.chk(1001, "0.01x<=0.029999985 int [3,10]: work == 3", ra.work, 3)
    E.cond(1002, "0.01x<=0.029999985 int: activityIsCurrent", E.activity_is_current(ra))
    ct = E.drained(problem([[0.01], [1]], [-inf, -inf], [0.029999985, 100], [3], [10]))
    ct.tighten(0)
    E.cond(1007, "0.01x<=0.029999985 continuous: lower == [3] && upper == [3]", ct.lower == [3] and ct.upper == [3], [ct.lower, ct.upper])
    fa = E.drained(problem([[0.01]], [-inf], [0.029999985], [3], [3], integer=[0]))
    fa.tighten(0)
    E.cond(1012, "0.01x<=0.029999985 int fixed 3: lower == [3] && upper == [3]", fa.lower == [3] and fa.upper == [3], [fa.lower, fa.upper])
    E.chk(1013, "0.01x<=0.029999985 int fixed 3: work == 1", fa.work, 1)
    cbw = E.drained(problem([[0.01]], [-inf], [0.025], [3], [10], integer=[0]))
    cbw.tighten(0)
    E.chk(1019, "0.01x<=0.025: lower == [3]", cbw.lower, [3])
    E.chk(1020, "0.01x<=0.025: upper == [2]", cbw.upper, [2])
    ru7 = E.drained(problem([[0.01]], [0.070000015], [inf], [0], [7], integer=[0]))
    ru7.tighten(0)
    E.cond(1027, "0.01x>=0.070000015 int [0,7]: lower == [7] && upper == [7]", ru7.lower == [7] and ru7.upper == [7], [ru7.lower, ru7.upper])
    ca7 = E.drained(problem([[0.01]], [0.075], [inf], [0], [7], integer=[0]))
    ca7.tighten(0)
    E.cond(1031, "0.01x>=0.075 int [0,7]: lower == [8] && upper == [7]", ca7.lower == [8] and ca7.upper == [7], [ca7.lower, ca7.upper])
    gz = E.P(problem([[1]], [-inf], [10], [0], [5], integer=[0]))
    E.cond(1037, "given [0,5] int: lower == [0], +0", gz.lower == [0] and plus(gz.lower[0]), gz.lower)
    iz = E.drained(problem([[1]], [0], [inf], [-5], [5], integer=[0]))
    iz.tighten(0)
    E.cond(1041, "x>=0 on int [-5,5]: lower == [0], +0", iz.lower == [0] and plus(iz.lower[0]), iz.lower)
    E.chk(1042, "x>=0 on int [-5,5]: upper == [5]", iz.upper, [5])
    uz = E.P(problem([[1]], [-inf], [10], [-5], [-1e-7], integer=[0]))
    E.cond(1046, "int [-5,-1e-7]: upper == [0], +0", uz.upper == [0] and plus(uz.upper[0]), uz.upper)
    cancelling = Problem(1, [[(0, 1.0), (0, -1.0)]], [0.5], [1], [0], [10])
    t = E.drained(cancelling)
    t.tighten(0)
    E.chk(1060, "0.5<=x-x<=1: lower == [0.5]", t.lower, [0.5])
    E.chk(1061, "0.5<=x-x<=1: upper == [9.5]", t.upper, [9.5])
    E.chk(1062, "0.5<=x-x<=1: work == 6", t.work, 6)
    E.chk(1063, "0.5<=x-x<=1: queue.rows == [0]", t.queue.rows, [0])
    summed = Problem(1, [[(0, 1.0), (0, 1.0)]], [-inf], [6], [0], [10])
    on = E.drained(summed)
    on.tighten(0)
    E.chk(1071, "x+x<=6: upper == [6]", on.upper, [6])
    E.chk(1072, "x+x<=6: work == 4", on.work, 4)
    E.chk(1073, "x+x<=6: queue.rows == [0]", on.queue.rows, [0])
    E.chk(1074, "x+x<=6: queue.count == 1", len(on.queue), 1)


def aRefusedSideIsOfferedAgainAfterTheOtherMoves(E):
    E.test = "aRefusedSideIsOfferedAgainAfterTheOtherMoves"
    ranged = problem([[1], [1]], [0.05, -inf], [1, 1000], [0], [100])
    o = E.drained(ranged)
    o.tighten(0)
    E.chk(1088, "0.05<=x<=1: lower == [0.05]", o.lower, [0.05])
    E.chk(1089, "0.05<=x<=1: upper == [1]", o.upper, [1])
    E.chk(1090, "0.05<=x<=1: queue.rows == [1]", o.queue.rows, [1])
    E.chk(1091, "0.05<=x<=1: work == 3", o.work, 3)
    E.cond(1092, "0.05<=x<=1: activityIsCurrent", E.activity_is_current(o))
    E.chk(1094, "0.05<=x<=1: nextRow() == 1", o.next_row(), 1)
    o.tighten(0)
    E.cond(1096, "0.05<=x<=1 again: lower == [0.05] && upper == [1]", o.lower == [0.05] and o.upper == [1], [o.lower, o.upper])
    E.cond(1097, "0.05<=x<=1 again: queue.isEmpty", o.queue.is_empty, o.queue.rows)
    E.chk(1098, "0.05<=x<=1 again: work == 4", o.work, 4)
    eq = problem([[1]], [5000003], [5000003], [5000000], [5000010], integer=[0])
    f = E.drained(eq)
    f.tighten(0)
    E.chk(1109, "x=5000003: lower == [5000003]", f.lower, [5000003])
    E.chk(1110, "x=5000003: upper == [5000003]", f.upper, [5000003])
    E.cond(1111, "x=5000003: queue.isEmpty", f.queue.is_empty, f.queue.rows)
    E.chk(1112, "x=5000003: work == 2", f.work, 2)
    u = E.drained(problem([[1]], [0.05], [inf], [0], [100]))
    u.tighten(0)
    E.cond(1119, "0.05<=x alone: lower == [0] && upper == [100]", u.lower == [0] and u.upper == [100], [u.lower, u.upper])
    E.chk(1120, "0.05<=x alone: work == 1", u.work, 1)


def anIntegerRoundingQueuesTheRowAgain(E):
    E.test = "anIntegerRoundingQueuesTheRowAgain"
    eq = problem([[3, 2]], [10], [10], [0, 0], [5, 5], integer=[0, 1])
    p = E.drained(eq)
    p.tighten(0)
    E.chk(1141, "call 1: lower == [0, 1]", p.lower, [0, 1])
    E.chk(1142, "call 1: upper == [3, 5]", p.upper, [3, 5])
    E.chk(1143, "call 1: queue.rows == [0]", p.queue.rows, [0])
    E.chk(1144, "call 1: nextRow() == 0", p.next_row(), 0)
    p.tighten(0)
    E.chk(1146, "call 2: lower == [0, 2]", p.lower, [0, 2])
    E.chk(1147, "call 2: upper == [2, 5]", p.upper, [2, 5])
    E.chk(1148, "call 2: queue.rows == [0]", p.queue.rows, [0])
    E.chk(1149, "call 2: nextRow() == 0", p.next_row(), 0)
    p.tighten(0)
    E.chk(1151, "call 3: lower == [0, 2]", p.lower, [0, 2])
    E.chk(1152, "call 3: upper == [2, 5]", p.upper, [2, 5])
    E.cond(1153, "call 3: queue.isEmpty", p.queue.is_empty, p.queue.rows)
    E.chk(1156, "work == 10", p.work, 10)
    E.cond(1157, "activityIsCurrent", E.activity_is_current(p))
    fresh = E.P(eq)
    fresh.tighten(0)
    E.chk(1162, "fresh: queue.rows == [0]", fresh.queue.rows, [0])
    ex = E.drained(problem([[2, 3]], [-inf], [6], [0, 0], [10, 10], integer=[0, 1]))
    ex.tighten(0)
    E.chk(1169, "2x+3y<=6: upper == [3, 2]", ex.upper, [3, 2])
    E.cond(1170, "2x+3y<=6: queue.isEmpty", ex.queue.is_empty, ex.queue.rows)
    ow = E.drained(problem([[1]], [-inf], [2.9999999], [0], [10], integer=[0]))
    ow.tighten(0)
    E.chk(1176, "x<=2.9999999 int [0,10]: upper == [3]", ow.upper, [3])
    E.cond(1177, "x<=2.9999999 int [0,10]: queue.isEmpty", ow.queue.is_empty, ow.queue.rows)
    real = E.drained(problem([[3, 2]], [10], [10], [0, 0], [5, 5]))
    real.tighten(0)
    E.cond(1184, "3u+2v=10 reals: 3.33 < upper[0] < 3.34", 3.33 < real.upper[0] < 3.34, real.upper[0])
    E.chk(1185, "3u+2v=10 reals: lower == [0, 0]", real.lower, [0, 0])
    E.cond(1186, "3u+2v=10 reals: queue.isEmpty", real.queue.is_empty, real.queue.rows)


def propagationReachesAFixedPoint(E):
    E.test = "propagationReachesAFixedPoint"
    chain = problem([[1, -1, 0], [0, 1, -1], [1, 0, 0]], [0, 0, -inf], [inf, inf, 5], [0, 0, 0], [100, 100, 100])
    p = E.P(chain)
    E.chk(1220, "chain: propagate == consistent", p.propagate(MAX), "consistent")
    E.chk(1221, "chain: lower == [0, 0, 0]", p.lower, [0, 0, 0])
    E.chk(1222, "chain: upper == [5, 5, 5]", p.upper, [5, 5, 5])
    E.cond(1223, "chain: queue.isEmpty", p.queue.is_empty, p.queue.rows)
    E.chk(1224, "chain: work == 14", p.work, 14)
    E.cond(1225, "chain: activityIsCurrent", E.activity_is_current(p))
    E.cond(1226, "chain: isAtAFixedPoint", E.fixed_point(p))
    E.chk(1228, "chain: second propagate == consistent", p.propagate(MAX), "consistent")
    E.chk(1229, "chain: work == 14", p.work, 14)
    lim = E.P(chain)
    E.chk(1234, "limit 1: .limit", lim.propagate(1), "limit")
    E.chk(1235, "limit 1: upper == [100, 100, 100]", lim.upper, [100, 100, 100])
    E.chk(1236, "limit 1: queue.rows == [1, 2]", lim.queue.rows, [1, 2])
    E.chk(1237, "limit 1: work == 2", lim.work, 2)
    E.chk(1239, "then: consistent", lim.propagate(MAX), "consistent")
    E.chk(1240, "then: lower == propagator.lower", lim.lower, p.lower)
    E.chk(1241, "then: upper == propagator.upper", lim.upper, p.upper)
    E.chk(1243, "then: work == 14", lim.work, 14)
    st = E.P(chain)
    n = 0
    while st.propagate(1) == "limit":
        n += 1
    E.chk(1249, "stepped: limits == 4", n, 4)
    E.chk(1250, "stepped: upper == [5, 5, 5]", st.upper, [5, 5, 5])
    E.chk(1251, "stepped: work == 14", st.work, 14)
    nn = E.P(chain)
    E.chk(1254, "limit -1: .limit", nn.propagate(-1), "limit")
    E.cond(1255, "limit -1: work 0, queue [0,1,2]", nn.work == 0 and nn.queue.rows == [0, 1, 2])
    E.chk(1256, "limit 0: .limit", nn.propagate(0), "limit")
    E.cond(1257, "limit 0: work 2, queue [1,2]", nn.work == 2 and nn.queue.rows == [1, 2], [nn.work, nn.queue.rows])
    dr = E.drained(chain)
    E.chk(1260, "drained, limit -1: consistent", dr.propagate(-1), "consistent")
    ranged = problem([[1]], [0.05], [1], [0], [100])
    na = E.P(ranged)
    E.chk(1267, "0.05<=x<=1: consistent", na.propagate(MAX), "consistent")
    E.chk(1268, "0.05<=x<=1: lower == [0.05]", na.lower, [0.05])
    E.chk(1269, "0.05<=x<=1: upper == [1]", na.upper, [1])
    E.chk(1270, "0.05<=x<=1: work == 2", na.work, 2)
    E.cond(1271, "0.05<=x<=1: isAtAFixedPoint", E.fixed_point(na))
    eq = problem([[3, 2], [1, 1]], [10, -inf], [10, 100], [0, 0], [5, 5], integer=[0, 1])
    r = E.P(eq)
    E.chk(1283, "3u+2v=10, u+v<=100: consistent", r.propagate(MAX), "consistent")
    E.chk(1284, "3u+2v=10, u+v<=100: lower == [0, 2]", r.lower, [0, 2])
    E.chk(1285, "3u+2v=10, u+v<=100: upper == [2, 5]", r.upper, [2, 5])
    E.cond(1286, "3u+2v=10, u+v<=100: queue.isEmpty", r.queue.is_empty)
    E.chk(1287, "3u+2v=10, u+v<=100: work == 18", r.work, 18)
    E.cond(1288, "3u+2v=10: activityIsCurrent", E.activity_is_current(r))
    E.cond(1289, "3u+2v=10: isAtAFixedPoint", E.fixed_point(r))


def anInfeasibleRowIsReported(E):
    E.test = "anInfeasibleRowIsReported"
    a = E.P(problem([[1, 1]], [-inf], [1], [1, 1], [2, 2]))
    E.chk(1306, "x+y<=1 on [1,2]: infeasible(0)", a.propagate(MAX), ("infeasible", 0))
    E.cond(1307, "x+y<=1: bounds unchanged", a.lower == [1, 1] and a.upper == [2, 2])
    E.chk(1308, "x+y<=1: work == 0", a.work, 0)
    E.chk(1309, "x+y<=1: queue.rows == [0]", a.queue.rows, [0])
    E.chk(1310, "x+y<=1: again infeasible(0)", a.propagate(MAX), ("infeasible", 0))
    b = E.P(problem([[1, 0], [1, 1]], [-inf, 5], [3, inf], [0, 0], [2, 2]))
    E.chk(1317, "x+y>=5 on [0,2]: infeasible(1)", b.propagate(MAX), ("infeasible", 1))
    E.chk(1318, "x+y>=5: work == 1", b.work, 1)
    E.chk(1319, "x+y>=5: queue.rows == [1]", b.queue.rows, [1])
    t = E.P(problem([[1]], [-inf], [1], [1 + 5e-8], [2]))
    E.chk(1327, "x<=1, x in [1+5e-8,2]: consistent", t.propagate(MAX), "consistent")
    E.cond(1328, "x<=1, x in [1+5e-8,2]: lower == [1+5e-8] && upper == [1+5e-8]",
           t.lower == [1 + 5e-8] and t.upper == [1 + 5e-8], [t.lower, t.upper])
    c = E.P(problem([[1]], [-inf], [1], [1 + 2e-7], [2]))
    E.chk(1332, "x<=1, x in [1+2e-7,2]: infeasible(0)", c.propagate(MAX), ("infeasible", 0))
    tb = E.P(problem([[1]], [1], [inf], [0], [1 - 5e-8]))
    E.chk(1335, "x>=1, x in [0,1-5e-8]: consistent", tb.propagate(MAX), "consistent")
    E.cond(1336, "x>=1, x in [0,1-5e-8]: lower == [1-5e-8] && upper == [1-5e-8]",
           tb.lower == [1 - 5e-8] and tb.upper == [1 - 5e-8], [tb.lower, tb.upper])
    rb = E.P(problem([[1]], [1], [inf], [0], [1 - 2e-7]))
    E.chk(1338, "x>=1, x in [0,1-2e-7]: infeasible(0)", rb.propagate(MAX), ("infeasible", 0))
    half = problem([[1]], [-inf], [1], [1.0005], [2])
    le = E.P(half, tol(1e-3, 1e-6))
    E.chk(1345, "tau 1e-3, x in [1.0005,2]: consistent", le.propagate(MAX), "consistent")
    E.chk(1346, "tau 1e-3: upper == [1.0005]", le.upper, [1.0005])
    sr = E.P(half)
    E.chk(1348, "tau 1e-7, x in [1.0005,2]: infeasible(0)", sr.propagate(MAX), ("infeasible", 0))
    never = problem([[1], [1]], [-inf, -inf], [10, -inf], [-inf], [5])
    ww = E.P(never)
    E.chk(1356, "x<=-inf: infeasible(1)", ww.propagate(MAX), ("infeasible", 1))
    E.cond(1357, "x<=-inf: work 0, queue [0,1]", ww.work == 0 and ww.queue.rows == [0, 1])
    wb = E.P(problem([[1]], [inf], [inf], [0], [inf]))
    E.chk(1360, "+inf<=x: infeasible(0)", wb.propagate(MAX), ("infeasible", 0))
    wd = E.drained(never)
    E.chk(1363, "x<=-inf drained, limit -1: infeasible(1)", wd.propagate(-1), ("infeasible", 1))
    fr = E.P(problem([[1], [1]], [nan, -inf], [nan, inf], [0], [1]))
    E.chk(1369, "NaN sides: consistent", fr.propagate(MAX), "consistent")
    E.cond(1370, "NaN sides: [0, 1]", fr.lower == [0] and fr.upper == [1], [fr.lower, fr.upper])
    os_ = E.P(problem([[1]], [nan], [-1], [0], [1]))
    E.chk(1374, "NaN <= x <= -1: infeasible(0)", os_.propagate(MAX), ("infeasible", 0))
    between = problem([[0, 1], [1, 1]], [-inf, -inf], [10, 10], [0, 0], [1, 1])
    ni = E.P(Problem(2, between.rows, between.rl, between.ru, [3.2, 0], [3.8, 1], [0]))
    E.cond(1384, "int [3.2,3.8]: [4, 3]", ni.lower[0] == 4 and ni.upper[0] == 3, [ni.lower, ni.upper])
    E.chk(1385, "int [3.2,3.8]: infeasible(1)", ni.propagate(MAX), ("infeasible", 1))
    E.chk(1386, "int [3.2,3.8]: work == 0", ni.work, 0)
    rc = E.P(problem([[0, 1]], [-inf], [10], [3.2, 0], [3.8, 1], integer=[0]))
    E.chk(1390, "rowless crossed column: infeasible(nil)", rc.propagate(MAX), ("infeasible", None))
    cr = E.P(problem([[1]], [-inf], [10], [2], [1]))
    E.chk(1393, "[2, 1]: infeasible(0)", cr.propagate(MAX), ("infeasible", 0))
    aa = E.P(problem([[1]], [-inf], [inf], [inf], [inf]))
    E.chk(1397, "[inf, inf]: infeasible(0)", aa.propagate(MAX), ("infeasible", 0))
    ab = E.P(problem([[1]], [-inf], [inf], [-inf], [-inf]))
    E.chk(1399, "[-inf, -inf]: infeasible(0)", ab.propagate(MAX), ("infeasible", 0))
    un = E.P(problem([[1]], [-inf], [inf], [nan], [1]))
    E.chk(1402, "[NaN, 1]: consistent", un.propagate(MAX), "consistent")
    odd = problem([[0, 0], [2, 0]], [-inf, 1], [inf, 1], [0, 0], [1, 1], integer=[0])
    pa = E.P(odd)
    E.chk(1410, "2x=1 int: infeasible(1)", pa.propagate(MAX), ("infeasible", 1))
    E.cond(1411, "2x=1: [1, 0]", pa.lower[0] == 1 and pa.upper[0] == 0, [pa.lower, pa.upper])
    E.chk(1412, "2x=1: work == 2", pa.work, 2)
    E.chk(1414, "2x=1: again infeasible(1)", pa.propagate(MAX), ("infeasible", 1))
    E.chk(1415, "2x=1: work == 2", pa.work, 2)


def aCrossingMadeByTighteningIsReported(E):
    E.test = "aCrossingMadeByTighteningIsReported"
    odd = problem([[1, 1], [2, 0]], [-inf, 1], [10, 1], [0, 0], [1, 1], integer=[0, 1])
    p = E.P(odd)
    E.chk(1432, "infeasible(1)", p.propagate(MAX), ("infeasible", 1))
    E.chk(1433, "lower == [1, 0]", p.lower, [1, 0])
    E.chk(1434, "upper == [0, 1]", p.upper, [0, 1])
    E.chk(1435, "work == 5", p.work, 5)
    E.chk(1436, "queue.rows == [0, 1]", p.queue.rows, [0, 1])
    E.chk(1439, "again infeasible(1)", p.propagate(MAX), ("infeasible", 1))
    E.chk(1440, "again work == 5", p.work, 5)
    E.chk(1441, "again queue.rows == [0, 1]", p.queue.rows, [0, 1])


def aRowWhoseSidesContradictIsReported(E):
    E.test = "aRowWhoseSidesContradictIsReported"
    names = ["1e7+0.5<=x<=1e7+0.4", "1<=x+y<=0.5", "1<=x+y<=0 free", "0.6<=x<=0.4"]
    cs = [problem([[1]], [1e7 + 0.5], [1e7 + 0.4], [1e7], [1e7 + 1]),
          problem([[1, 1]], [1], [0.5], [0, 0], [10, 10]),
          problem([[1, 1]], [1], [0], [-inf, -inf], [inf, inf]),
          problem([[1]], [0.6], [0.4], [0], [1])]
    for nm, lp in zip(names, cs):
        p = E.P(lp)
        E.chk(1469, nm + ": infeasible(0)", p.propagate(MAX), ("infeasible", 0))
        E.chk(1470, nm + ": lower == lp.xl", p.lower, lp.xl)
        E.chk(1471, nm + ": upper == lp.xu", p.upper, lp.xu)
        E.chk(1472, nm + ": work == 0", p.work, 0)
        E.chk(1473, nm + ": queue.rows == [0]", p.queue.rows, [0])
        E.chk(1474, nm + ": again infeasible(0)", p.propagate(MAX), ("infeasible", 0))
    later = problem([[1], [1], [1], [1]], [-inf, 0, 0.6, 3], [0.5, 1, 0.4, 2], [0], [1])
    th = E.P(later)
    E.chk(1482, "later: infeasible(2)", th.propagate(MAX), ("infeasible", 2))
    E.cond(1483, "later: upper [1], work 0", th.upper == [1] and th.work == 0)
    td = E.drained(later)
    E.chk(1486, "later drained, limit -1: infeasible(2)", td.propagate(-1), ("infeasible", 2))
    bo = E.P(problem([[1], [1]], [-inf, 0.6], [10, 0.4], [2], [1]))
    E.chk(1491, "contradiction before crossed column: infeasible(1)", bo.propagate(MAX), ("infeasible", 1))
    E.chk(1492, "work == 0", bo.work, 0)
    close = problem([[1]], [0.50000005], [0.5], [0], [1])
    f = E.P(close)
    E.chk(1499, "0.50000005<=x<=0.5: consistent", f.propagate(MAX), "consistent")
    E.chk(1500, "0.50000005<=x<=0.5: lower == [0.50000005]", f.lower, [0.50000005])
    E.chk(1501, "0.50000005<=x<=0.5: upper == [0.50000005]", f.upper, [0.50000005])
    E.cond(1502, "0.50000005<=x<=0.5: isAtAFixedPoint", E.fixed_point(f))
    rf = E.P(close, tol(1e-9, 1e-6))
    E.chk(1507, "tau 1e-9: infeasible(0)", rf.propagate(MAX), ("infeasible", 0))
    E.chk(1508, "tau 1e-9: work == 0", rf.work, 0)
    uo = E.P(problem([[1]], [nan], [0.4], [0], [1]))
    E.chk(1513, "NaN<=x<=0.4: consistent", uo.propagate(MAX), "consistent")
    E.cond(1514, "NaN<=x<=0.4: lower == [0] && upper == [0.4]", uo.lower == [0] and uo.upper == [0.4], [uo.lower, uo.upper])
    lo = E.P(problem([[1]], [0.6], [nan], [0], [1]))
    E.chk(1516, "0.6<=x<=NaN: consistent", lo.propagate(MAX), "consistent")
    E.cond(1517, "0.6<=x<=NaN: lower == [0.6] && upper == [1]", lo.lower == [0.6] and lo.upper == [1], [lo.lower, lo.upper])
    eq = E.P(problem([[1]], [0.5], [0.5], [0], [1]))
    E.chk(1520, "0.5<=x<=0.5: consistent", eq.propagate(MAX), "consistent")
    E.cond(1521, "0.5<=x<=0.5: lower == [0.5] && upper == [0.5]", eq.lower == [0.5] and eq.upper == [0.5], [eq.lower, eq.upper])


def theRowTestReadsOutwardActivities(E):
    E.test = "theRowTestReadsOutwardActivities"
    c, fixed, z0, step = 0.6063151133477824, 1644299513976797.0, -0.05942802945410417, 2.0 ** -38
    t0 = tol(0, 1e-6)
    lossy = one_row([step, c, 1, -c], -inf, z0, [0, fixed, z0, fixed], [10, fixed, z0, fixed], integer=[0])
    r = E.P(lossy, t0)
    E.chk(1546, "minActivity(0) == z0.nextUp", r.activity.min_nearest(0), next_up(z0))
    E.cond(1547, "minActivity(0) > ru", r.activity.min_nearest(0) > lossy.ru[0])
    E.cond(1548, "minActivityBelow(0) <= ru", r.activity.min_below(0) <= lossy.ru[0])
    E.chk(1549, "ru = z0: consistent", r.propagate(MAX), "consistent")
    E.chk(1550, "ru = z0: lower == [0, fixed, z0, fixed]", r.lower, [0, fixed, z0, fixed])
    E.chk(1551, "ru = z0: upper == [0, fixed, z0, fixed]", r.upper, [0, fixed, z0, fixed])
    stored = one_row([step, c, 1, -c], -inf, next_up(z0), [0, fixed, z0, fixed], [10, fixed, z0, fixed], integer=[0])
    at = E.P(stored, t0)
    E.chk(1558, "ru = stored: consistent", at.propagate(MAX), "consistent")
    E.chk(1559, "ru = stored: upper == [0, fixed, z0, fixed]", at.upper, [0, fixed, z0, fixed])
    short = one_row([step, c, 1, -c], -inf, next_down(next_down(z0)), [0, fixed, z0, fixed], [10, fixed, z0, fixed], integer=[0])
    m = E.P(short, t0)
    E.chk(1567, "ru = z0 two doubles down: infeasible(0)", m.propagate(MAX), ("infeasible", 0))


def aCreepingRowEndsAtTheLimit(E):
    E.test = "aCreepingRowEndsAtTheLimit"
    cr = problem([[2, 2]], [-9], [-9], [-inf, -2], [4, inf], integer=[0, 1])
    p = E.P(cr)
    E.chk(1583, "limit 10000: .limit", p.propagate(10000), "limit")
    E.chk(1584, "work == 10004", p.work, 10004)
    E.chk(1585, "upper[0] == -2503", p.upper[0], -2503)
    E.chk(1586, "lower[1] == 2499", p.lower[1], 2499)
    E.chk(1587, "queue.rows == [0]", p.queue.rows, [0])


def fixingAColumnImpliesItsPartner(E):
    E.test = "fixingAColumnImpliesItsPartner"
    pair = problem([[1, 1]], [1], [1], [0, 0], [1, 1], integer=[0, 1])
    f = E.P(pair)
    f.fix(0, 1)
    E.chk(1611, "fix(x,1): lower == [1, 0]", f.lower, [1, 0])
    E.chk(1612, "fix(x,1): upper == [1, 1]", f.upper, [1, 1])
    E.chk(1613, "fix(x,1): work == 1", f.work, 1)
    E.chk(1614, "fix(x,1): queue.rows == [0]", f.queue.rows, [0])
    E.cond(1615, "fix(x,1): activityIsCurrent", E.activity_is_current(f))
    E.chk(1619, "fix(x,1), propagate: consistent", f.propagate(MAX), "consistent")
    E.chk(1620, "fix(x,1), propagate: lower == [1, 0]", f.lower, [1, 0])
    E.chk(1621, "fix(x,1), propagate: upper == [1, 0]", f.upper, [1, 0])
    E.chk(1622, "fix(x,1), propagate: work == 4", f.work, 4)
    E.cond(1623, "fix(x,1), propagate: queue.isEmpty", f.queue.is_empty, f.queue.rows)
    E.cond(1624, "fix(x,1), propagate: activityIsCurrent", E.activity_is_current(f))
    f.fix(0, 1)
    E.cond(1627, "fix(x,1) again: bounds [1,0]/[1,0]", f.lower == [1, 0] and f.upper == [1, 0])
    E.chk(1628, "fix(x,1) again: work == 4", f.work, 4)
    E.cond(1629, "fix(x,1) again: queue.isEmpty", f.queue.is_empty, f.queue.rows)
    f.fix(1, 1)
    E.cond(1635, "fix(y,1): lower == [1, 1] && upper == [1, 0]", f.lower == [1, 1] and f.upper == [1, 0], [f.lower, f.upper])
    E.chk(1636, "fix(y,1): work == 5", f.work, 5)
    E.chk(1637, "fix(y,1): queue.rows == [0]", f.queue.rows, [0])
    E.cond(1638, "fix(y,1): activityIsCurrent", E.activity_is_current(f))
    E.chk(1639, "fix(y,1): propagate == infeasible(0)", f.propagate(MAX), ("infeasible", 0))
    E.chk(1640, "fix(y,1): work == 5", f.work, 5)
    o = E.P(pair)
    o.fix(0, 0)
    E.cond(1645, "fix(x,0): lower == [0, 0] && upper == [0, 1]", o.lower == [0, 0] and o.upper == [0, 1], [o.lower, o.upper])
    E.chk(1646, "fix(x,0): consistent", o.propagate(MAX), "consistent")
    E.chk(1647, "fix(x,0): lower == [0, 1]", o.lower, [0, 1])
    E.chk(1648, "fix(x,0): upper == [0, 1]", o.upper, [0, 1])
    E.chk(1649, "fix(x,0): work == 4", o.work, 4)
    nr = E.P(pair)
    nr.fix(0, 0.9999999)
    E.cond(1656, "fix(x,0.9999999): [1,0]/[1,1]", nr.lower == [1, 0] and nr.upper == [1, 1], [nr.lower, nr.upper])
    h = E.P(pair)
    h.fix(0, 0.5)
    E.cond(1659, "fix(x,0.5): [1,0]/[0,1]", h.lower == [1, 0] and h.upper == [0, 1], [h.lower, h.upper])
    E.chk(1660, "fix(x,0.5): infeasible(0)", h.propagate(MAX), ("infeasible", 0))
    wide = problem([[1, 1]], [-inf], [100], [0, 0], [10, 10], integer=[0, 1])
    r = E.drained(wide)
    r.set_bounds(0, 0.2, 3.7)
    E.cond(1666, "setBounds(x, 0.2, 3.7): [1,0]/[3,10]", r.lower == [1, 0] and r.upper == [3, 10], [r.lower, r.upper])
    E.chk(1667, "setBounds(x, 0.2, 3.7): work == 1", r.work, 1)
    E.chk(1668, "setBounds(x, 0.2, 3.7): queue.rows == [0]", r.queue.rows, [0])
    r.set_bounds(1, -0.0000001, 10.9)
    E.cond(1670, "setBounds(y, -1e-7, 10.9): unchanged", r.lower == [1, 0] and r.upper == [3, 10])
    E.cond(1671, "y lower +0", plus(r.lower[1]))
    E.chk(1672, "work == 1", r.work, 1)
    ring = problem([[1, 1, 0], [0, 1, 1], [1, 0, 1]], [-inf] * 3, [10, 10, 10], [0, 0, 0], [10, 10, 10])
    s = E.drained(ring)
    s.set_bounds(2, 1, 4)
    E.cond(1683, "z in [1,4]", s.lower == [0, 0, 1] and s.upper == [10, 10, 4])
    E.chk(1684, "z in [1,4]: work == 2", s.work, 2)
    E.chk(1685, "z in [1,4]: queue.rows == [1, 2]", s.queue.rows, [1, 2])
    s.set_bounds(0, -5, 20)
    s.set_bounds(0, 0, 10)
    s.set_bounds(2, 1, 4)
    s.set_bounds(2, 0.5, 4.5)
    E.cond(1692, "no-op setBounds", s.lower == [0, 0, 1] and s.upper == [10, 10, 4])
    E.chk(1693, "no-op: work == 2", s.work, 2)
    E.chk(1694, "no-op: queue.rows == [1, 2]", s.queue.rows, [1, 2])
    s.set_bounds(0, 2, 20)
    E.cond(1698, "x >= 2", s.lower == [2, 0, 1] and s.upper == [10, 10, 4])
    E.chk(1699, "x >= 2: work == 4", s.work, 4)
    E.chk(1700, "x >= 2: queue.rows == [1, 2, 0]", s.queue.rows, [1, 2, 0])
    s.set_bounds(1, -inf, 3)
    E.cond(1703, "y <= 3", s.lower == [2, 0, 1] and s.upper == [10, 3, 4])
    E.chk(1704, "y <= 3: work == 6", s.work, 6)
    s.set_bounds(1, nan, nan)
    s.fix(1, nan)
    E.cond(1709, "NaN: unchanged", s.lower == [2, 0, 1] and s.upper == [10, 3, 4])
    E.chk(1710, "NaN: work == 6", s.work, 6)
    os_ = s.copy()
    os_.set_bounds(1, 1, nan)
    E.cond(1714, "y >= 1, NaN upper", os_.lower == [2, 1, 1] and os_.upper == [10, 3, 4])
    E.chk(1715, "y >= 1: work == 8", os_.work, 8)
    E.cond(1716, "set: activityIsCurrent", E.activity_is_current(s))
    E.cond(1717, "oneSided: activityIsCurrent", E.activity_is_current(os_))
    E.chk(1723, "ring propagate: consistent", s.propagate(MAX), "consistent")
    E.chk(1724, "ring propagate: lower == [2, 0, 1]", s.lower, [2, 0, 1])
    E.chk(1725, "ring propagate: upper == [9, 3, 4]", s.upper, [9, 3, 4])
    E.chk(1726, "ring propagate: work == 14", s.work, 14)
    E.cond(1727, "ring propagate: queue.isEmpty", s.queue.is_empty, s.queue.rows)
    E.cond(1728, "ring propagate: activityIsCurrent", E.activity_is_current(s))
    s.set_bounds(1, inf, inf)
    E.cond(1732, "y lower +inf", s.lower == [2, inf, 1] and s.upper[1] == 3 and s.upper[0] == s.upper[0], [s.lower, s.upper])
    E.chk(1733, "y lower +inf: work == 16", s.work, 16)
    E.chk(1734, "y lower +inf: queue.rows == [0, 1]", s.queue.rows, [0, 1])
    E.chk(1735, "y lower +inf: infeasible(0)", s.propagate(MAX), ("infeasible", 0))
    al = E.P(problem([[0, 1]], [-inf], [5], [0, 0], [1, 1]))
    al.set_bounds(0, 0.25, 0.5)
    E.cond(1739, "alone [0.25, 0.5]", al.lower == [0.25, 0] and al.upper == [0.5, 1])
    E.chk(1740, "alone: work == 0", al.work, 0)
    al.fix(0, 0.75)
    E.cond(1742, "alone fix 0.75: [0.75, 0.5]", al.lower == [0.75, 0] and al.upper == [0.5, 1], [al.lower, al.upper])
    E.chk(1743, "alone: infeasible(nil)", al.propagate(MAX), ("infeasible", None))


def boundsThatCrossByRoundingAreAFixedColumn(E):
    E.test = "boundsThatCrossByRoundingAreAFixedColumn"
    above = 0.30000000000000004
    cu = problem([[1]], [-inf], [10], [above], [0.3])
    fp = E.P(cu)
    E.chk(1757, "init [above, 0.3]: lower == [above]", fp.lower, [above])
    E.chk(1758, "init [above, 0.3]: upper == [above]", fp.upper, [above])
    E.chk(1759, "init: work == 0", fp.work, 0)
    E.cond(1760, "init: activityIsCurrent", E.activity_is_current(fp))
    E.cond(1761, "init: min/max activity == above", fp.activity.min_nearest(0) == above and fp.activity.max_nearest(0) == above,
           [fp.activity.min_nearest(0), fp.activity.max_nearest(0)])
    E.chk(1762, "init: consistent", fp.propagate(MAX), "consistent")
    E.cond(1763, "init after propagate: [above, above]", fp.lower == [above] and fp.upper == [above], [fp.lower, fp.upper])
    E.chk(1764, "init: work == 1", fp.work, 1)
    unit = problem([[1]], [-inf], [10], [0], [1])
    fc = E.P(unit)
    fc.set_bounds(0, above, 0.3)
    E.chk(1771, "setBounds(above, 0.3): lower == [above]", fc.lower, [above])
    E.chk(1772, "setBounds(above, 0.3): upper == [above]", fc.upper, [above])
    E.chk(1773, "setBounds: work == 1", fc.work, 1)
    E.chk(1774, "setBounds: queue.rows == [0]", fc.queue.rows, [0])
    E.cond(1775, "setBounds: min/max activity == above", fc.activity.min_nearest(0) == above and fc.activity.max_nearest(0) == above,
           [fc.activity.min_nearest(0), fc.activity.max_nearest(0)])
    E.chk(1776, "setBounds: consistent", fc.propagate(MAX), "consistent")
    E.cond(1777, "setBounds == fromTheProblem", fc.lower == fp.lower and fc.upper == fp.upper, [fc.lower, fc.upper])
    E.chk(1778, "setBounds: work == 2", fc.work, 2)
    ci = E.P(problem([[1]], [-inf], [10], [0.4], [0.3]))
    E.cond(1783, "[0.4,0.3] init: kept", ci.lower == [0.4] and ci.upper == [0.3])
    E.chk(1784, "[0.4,0.3] init: infeasible(0)", ci.propagate(MAX), ("infeasible", 0))
    E.chk(1785, "[0.4,0.3] init: work == 0", ci.work, 0)
    cc = E.P(unit)
    cc.set_bounds(0, 0.4, 0.3)
    E.cond(1788, "[0.4,0.3] caller: kept", cc.lower == [0.4] and cc.upper == [0.3])
    E.chk(1789, "[0.4,0.3] caller: work == 1", cc.work, 1)
    E.chk(1790, "[0.4,0.3] caller: minActivity == 0.4", cc.activity.min_nearest(0), 0.4)
    E.chk(1791, "[0.4,0.3] caller: maxActivity == 0.3", cc.activity.max_nearest(0), 0.3)
    E.chk(1792, "[0.4,0.3] caller: infeasible(0)", cc.propagate(MAX), ("infeasible", 0))
    E.chk(1793, "[0.4,0.3] caller: work == 1", cc.work, 1)
    coarse = tol(2.0 ** -10, 1e-6)
    gl = [1, 1, 0.25, 1024, 1024, -1024, 3, 2]
    gu = [1 - 2.0 ** -10, 1 - 2.0 ** -10 - 2.0 ** -40, 0.25 - 2.0 ** -10, 1023, 1023 - 2.0 ** -20, -1025, 3, 5]
    eu = [1, 1 - 2.0 ** -10 - 2.0 ** -40, 0.25, 1024, 1023 - 2.0 ** -20, -1024, 3, 5]
    rowless = [[0] * 8]
    edge = E.P(problem(rowless, [-inf], [inf], gl, gu), coarse)
    E.chk(1814, "edge.lower == givenLower", edge.lower, gl)
    E.chk(1815, "edge.upper == endUpper", edge.upper, eu)
    es = E.P(problem(rowless, [-inf], [inf], [-inf] * 8, [inf] * 8), coarse)
    for j in range(8):
        es.set_bounds(j, gl[j], gu[j])
    E.chk(1823, "edgeSet.lower == edge.lower", es.lower, edge.lower)
    E.chk(1824, "edgeSet.upper == edge.upper", es.upper, edge.upper)
    er = es.copy()
    E.chk(1827, "edgeReported: infeasible(nil)", er.propagate(MAX), ("infeasible", None))
    tu = E.P(problem([[1]], [-inf], [10], [0], [0.3]))
    tu.set_bounds(0, above, inf)
    E.cond(1834, "[0,0.3] given lower above: [0.3, 0.3]", tu.lower == [0.3] and tu.upper == [0.3], [tu.lower, tu.upper])
    E.chk(1835, "atTheUpper: work == 1", tu.work, 1)
    tl = E.P(problem([[1]], [-inf], [10], [above], [1]))
    tl.set_bounds(0, -inf, 0.3)
    E.cond(1838, "[above,1] given upper 0.3: [above, above]", tl.lower == [above] and tl.upper == [above], [tl.lower, tl.upper])
    af = E.drained(cu)
    af.set_bounds(0, above + 1e-9, above - 1e-9)
    af.fix(0, 0.3)
    E.cond(1844, "alreadyFixed: [above, above]", af.lower == [above] and af.upper == [above], [af.lower, af.upper])
    E.chk(1845, "alreadyFixed: work == 0", af.work, 0)
    E.cond(1846, "alreadyFixed: queue.isEmpty", af.queue.is_empty, af.queue.rows)
    jo = E.P(unit)
    jo.fix(0, 1.00000005)
    E.cond(1851, "fix(1.00000005) on [0,1]: [1, 1]", jo.lower == [1] and jo.upper == [1], [jo.lower, jo.upper])
    ou = E.P(unit)
    ou.fix(0, 5)
    E.cond(1855, "fix(5) on [0,1]: [5, 1]", ou.lower == [5] and ou.upper == [1])
    E.chk(1856, "fix(5): infeasible(0)", ou.propagate(MAX), ("infeasible", 0))
    wp = E.P(problem([[1]], [-inf], [1e9], [2e7 + 1], [2e7], integer=[0]))
    E.cond(1863, "int [2e7+1, 2e7] init: kept", wp.lower == [2e7 + 1] and wp.upper == [2e7], [wp.lower, wp.upper])
    E.chk(1864, "int [2e7+1, 2e7] init: infeasible(0)", wp.propagate(MAX), ("infeasible", 0))
    wc = E.P(problem([[1]], [-inf], [1e9], [0], [4e7], integer=[0]))
    wc.set_bounds(0, 2e7 + 1, 2e7)
    E.cond(1868, "int caller [2e7+1, 2e7]: kept", wc.lower == [2e7 + 1] and wc.upper == [2e7], [wc.lower, wc.upper])
    E.chk(1869, "int caller: infeasible(0)", wc.propagate(MAX), ("infeasible", 0))
    wb = E.P(problem([[1]], [-inf], [1e9], [0], [2e7], integer=[0]))
    wb.set_bounds(0, 2e7 + 1, inf)
    E.cond(1875, "int lower 2e7+1 on [0,2e7]: [2e7+1, 2e7]", wb.lower == [2e7 + 1] and wb.upper == [2e7], [wb.lower, wb.upper])
    od = E.P(problem([[0, 0, 0, 0]], [-inf], [inf], [nan, 0.3, inf, 5], [0.3, nan, inf, -inf]))
    E.cond(1881, "odd col 0: NaN, 0.3", math.isnan(od.lower[0]) and od.upper[0] == 0.3)
    E.cond(1882, "odd col 1: 0.3, NaN", od.lower[1] == 0.3 and math.isnan(od.upper[1]))
    E.cond(1883, "odd col 2: inf, inf", od.lower[2] == inf and od.upper[2] == inf)
    E.cond(1884, "odd col 3: 5, -inf", od.lower[3] == 5 and od.upper[3] == -inf)
    for t in [0, -1, nan]:
        k = E.P(cu, tol(t, 1e-6))
        E.cond(1891, "tau %r: kept [above, 0.3]" % t, k.lower == [above] and k.upper == [0.3], [k.lower, k.upper])
        E.chk(1892, "tau %r: infeasible(0)" % t, k.propagate(MAX), ("infeasible", 0))
        ks = E.P(unit, tol(t, 1e-6))
        ks.set_bounds(0, above, 0.3)
        E.cond(1895, "tau %r: setBounds kept [above, 0.3]" % t, ks.lower == [above] and ks.upper == [0.3], [ks.lower, ks.upper])


TESTS = [aNewPropagatorHoldsTheProblemBounds, impliedBoundsMatchHandComputation,
         anImpliedBoundKeepsEveryFeasiblePointOfALargeRow, boundsAreRoundedInwardAndThresholded,
         tighteningARowQueuesItsNeighbours, aBoundThatCrossesByRoundingFixesTheColumn,
         aRefusedSideIsOfferedAgainAfterTheOtherMoves, anIntegerRoundingQueuesTheRowAgain,
         propagationReachesAFixedPoint, anInfeasibleRowIsReported, aCrossingMadeByTighteningIsReported,
         aRowWhoseSidesContradictIsReported, theRowTestReadsOutwardActivities, aCreepingRowEndsAtTheLimit,
         fixingAColumnImpliesItsPartner, boundsThatCrossByRoundingAreAFixedColumn]


def run(rule):
    env = Env(rule)
    for t in TESTS:
        t(env)
    return env.checks


if __name__ == "__main__":
    out = {}
    for rule in ("old", "brief", "amended"):
        checks = run(rule)
        out[rule] = checks
        bad = [c for c in checks if not c["ok"]]
        print("== %s: %d checks, %d fail" % (rule, len(checks), len(bad)))
        if "--all" in sys.argv or rule != "old":
            for c in (checks if "--all" in sys.argv else bad):
                print("  %s:%d  %s  expected %s  actual %s" % (c["test"], c["line"], c["text"], c["expected"], c["actual"]))
        elif bad:
            for c in bad:
                print("  OLD FAILS %s:%d  %s  expected %s  actual %s" % (c["test"], c["line"], c["text"], c["expected"], c["actual"]))
    json.dump(out, open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "current_tests.json"), "w"), indent=1)
