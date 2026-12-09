"""oldrule.py -- port of the CURRENT (old-rule) `LinearPropagator`
(Sources/ZTronLPCore/Model/Propagation.swift at c24c04f) over `newrule.SwiftActivity` (a port of
RowActivity.swift), to say what the code gives before the fix pass.  Validated against the
assertions of the current PropagationTests (A-values/validate_old.py).

Same interface as newrule.Propagator.  Use with `python3 -I` after
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))).
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from newrule import (  # noqa: E402
    INF, Tolerances, SwiftActivity, ExactActivity, RowQueue, accepted, given_to_integer,
    next_up, next_down, swift_max, swift_min, _ieee_div,
)

__all__ = ["OldPropagator", "LinearPropagatorOld", "old_drained", "old_is_at_fixed_point"]


def _finite(v, nb):
    return v if math.isfinite(v) else nb


def _difference(x, y, up):
    rounded = x - y
    if not math.isfinite(rounded):
        return rounded
    shifted = rounded - x
    error = (x - (rounded - shifted)) + (-y - shifted)
    if up:
        return rounded if error <= 0 else next_up(rounded)
    return rounded if error >= 0 else next_down(rounded)


def _crosses_by_rounding(bound, other, lower_side, coef, tol):
    crossing = bound - other if lower_side else other - bound
    if not (crossing > 0 and math.isfinite(crossing)):
        return False
    if crossing <= tol * swift_max(1, abs(other)):
        return True
    if coef is not None:
        return abs(coef) * crossing <= tol
    return False


def _settled(bound, old, other, lower_side, coef, tol):
    if not _crosses_by_rounding(bound, other, lower_side, coef, tol):
        return bound
    return swift_max(other, old) if lower_side else swift_min(other, old)


def _crosses(lower, upper):
    return lower > upper or lower == INF or upper == -INF


class OldPropagator:
    def __init__(self, lp, tolerances=None, activity="swift"):
        self.lp = lp
        self.tol = tolerances or Tolerances()
        self.tau = self.tol.primal_feasibility
        self.itol = self.tol.integrality
        self.is_integer = list(lp.is_integer)
        lower, upper = list(lp.xl), list(lp.xu)
        for j in range(lp.n):
            if self.is_integer[j]:
                lower[j] = given_to_integer(lower[j], True, self.itol, None)
                upper[j] = given_to_integer(upper[j], False, self.itol, None)
        for j in range(lp.n):
            if not self.is_integer[j]:
                upper[j] = _settled(upper[j], INF, lower[j], False, None, self.tau)
        self.lower, self.upper = lower, upper
        self.activity = (SwiftActivity if activity == "swift" else ExactActivity)(lp, lower, upper)
        self.queue = RowQueue(lp.m)
        self.work = 0
        self.contradicting_row = next(
            (i for i in range(lp.m)
             if lp.rl[i] - lp.ru[i] > self.tau or lp.ru[i] == -INF or lp.rl[i] == INF), None)
        self.crossed_columns = sum(1 for j in range(lp.n) if _crosses(lower[j], upper[j]))
        self.crossing_row = None

    def copy(self):
        c = OldPropagator.__new__(OldPropagator)
        c.__dict__.update(self.__dict__)
        c.lower, c.upper = list(self.lower), list(self.upper)
        c.activity = self.activity.copy()
        c.queue = self.queue.copy()
        return c

    def implied_bounds(self, row, entry):
        j, a = self.lp.rows[row][entry]
        rmin = self.activity.min_below_without(row, a, self.lower[j], self.upper[j])
        rmax = self.activity.max_above_without(row, a, self.lower[j], self.upper[j])
        most = _difference(self.lp.ru[row], rmin, True)
        least = _difference(self.lp.rl[row], rmax, False)
        if a > 0:
            return _finite(_ieee_div(least, a), -INF), _finite(_ieee_div(most, a), INF)
        return _finite(_ieee_div(most, a), -INF), _finite(_ieee_div(least, a), INF)

    def _offered(self, implied, old, other, integer, lower_side, coef):
        rng = other - old if lower_side else old - other
        taken = accepted(implied, old, rng, integer, lower_side, self.itol, None)
        if taken is None:
            return None
        if integer:
            passes = taken > other if lower_side else taken < other
            if passes and _crosses_by_rounding(implied, other, lower_side, coef, self.tau):
                b = _settled(implied, old, other, lower_side, coef, self.tau)
                return None if b == old else (b, False)
            return taken, (taken > implied if lower_side else taken < implied)
        b = _settled(taken, old, other, lower_side, coef, self.tau)
        return None if b == old else (b, False)

    def tighten(self, row):
        entries = self.lp.rows[row]
        self.work += len(entries)
        again = False
        for e, (j, a) in enumerate(entries):
            lo, up = self.implied_bounds(row, e)
            integer = self.is_integer[j]
            nl, nu = self.lower[j], self.upper[j]
            lm = um = False
            s = self._offered(lo, nl, nu, integer, True, a)
            if s:
                nl, lm = s[0], True
                again = again or s[1]
            s = self._offered(up, nu, nl, integer, False, a)
            if s:
                nu, um = s[0], True
                again = again or s[1]
            if um and not lm:
                s = self._offered(lo, nl, nu, integer, True, a)
                if s:
                    nl = s[0]
                    again = again or s[1]
            if not lm and not um:
                continue
            self._install(j, nl, nu)
            col = self.lp.cols[j]
            self.work += len(col)
            own = 0
            for (other, _e, _a) in col:
                if other == row:
                    own += 1
                else:
                    self.queue.enqueue(other)
            if own > 1:
                again = True
        if again:
            self.queue.enqueue(row)

    def _install(self, j, nl, nu):
        old = (self.lower[j], self.upper[j])
        was = _crosses(*old)
        self.lower[j], self.upper[j] = nl, nu
        self.activity.update(j, old, (nl, nu))
        now = _crosses(nl, nu)
        if now != was:
            self.crossed_columns += 1 if now else -1

    def next_row(self):
        return self.queue.dequeue()

    def propagate(self, work_limit=10 ** 18, nearest_row_test=False):
        if self.contradicting_row is not None:
            return ("infeasible", self.contradicting_row)
        if self.crossed_columns > 0:
            return ("infeasible", self.crossing_row if self.crossing_row is not None else self._first_crossed_row())
        start = self.work
        while self.queue.first is not None:
            row = self.queue.first
            if self.work - start > work_limit:
                return "limit"
            lo = self.activity.min_nearest(row) if nearest_row_test else self.activity.min_below(row)
            hi = self.activity.max_nearest(row) if nearest_row_test else self.activity.max_above(row)
            if lo > self.lp.ru[row] + self.tau or hi < self.lp.rl[row] - self.tau:
                return ("infeasible", row)
            self.queue.dequeue()
            self.tighten(row)
            if self.crossed_columns > 0:
                self.crossing_row = row
                return ("infeasible", row)
        return "consistent"

    def _first_crossed_row(self):
        for j in range(self.lp.n):
            if _crosses(self.lower[j], self.upper[j]):
                col = self.lp.cols[j]
                return col[0][0] if col else None
        return None

    def set_bounds(self, column, lower, upper):
        integer = self.is_integer[column]
        ol, ou = self.lower[column], self.upper[column]
        nl, nu = ol, ou
        changed = False
        gl = given_to_integer(lower, True, self.itol, None) if integer else lower
        if gl > ol:
            b = gl if integer else _settled(gl, ol, ou, True, None, self.tau)
            if b != ol:
                nl = b
                changed = True
        gu = given_to_integer(upper, False, self.itol, None) if integer else upper
        if gu < ou:
            b = gu if integer else _settled(gu, ou, nl, False, None, self.tau)
            if b != ou:
                nu = b
                changed = True
        if not changed:
            return
        self._install(column, nl, nu)
        col = self.lp.cols[column]
        self.work += len(col)
        for (i, _e, _a) in col:
            self.queue.enqueue(i)

    def fix(self, column, value):
        self.set_bounds(column, value, value)


def old_drained(lp, **kw):
    p = OldPropagator(lp, **kw)
    for _ in range(lp.m):
        p.next_row()
    return p


def old_is_at_fixed_point(p):
    again = p.copy()
    for row in range(p.lp.m):
        again.tighten(row)
        if again.lower != p.lower or again.upper != p.upper or len(again.queue) != 0:
            return False
    return True


LinearPropagatorOld = OldPropagator
