import os
"""Copy of A-values/values.py run on proto/amended.py; argv: rule (brief|amended), activity (exact|swift)."""
"""Every value stated in BRIEF-PRP-01-fix-pass.md "Row values" and in the test columns of rows
PRP-01.4, PRP-01.5, PRP-01.6 (SPECIFICATION-v0.2.md), computed with the NEW-rule oracle
(proto/newrule.py, exact activities rounded outward), compared with what is stated, and with
what the OLD rule (proto/oldrule.py, port of the current Swift code, validated by
validate_old.py) gives.  Also: every final state is checked against IncumbentRule.admits on a
set of candidate points (PRP-01.8's form: integer coordinates inside the bounds, continuous ones
within tau + r*|bound|, and no `.infeasible` when an admitted point exists).

Run: python3 -I values.py        (writes values.json beside it)
"""
import itertools
import json
import math
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from amended import *                                    # noqa: E402,F401
from amended import R, Propagator, Problem, Tolerances   # noqa: E402
from oldrule import OldPropagator, old_drained, old_is_at_fixed_point  # noqa: E402

import amended as _amended
RULE = sys.argv[1] if len(sys.argv) > 1 else "amended"
ACT = sys.argv[2] if len(sys.argv) > 2 else "exact"
_orig_init = _amended.Propagator.__init__
def _patched_init(self, lp, tolerances=None, **kw):
    kw.setdefault("rule", RULE)
    kw.setdefault("activity", ACT)
    _orig_init(self, lp, tolerances, **kw)
_amended.Propagator.__init__ = _patched_init


inf = INF
RECORDS = []
VIOLATIONS = []
TAU = 1e-7


def S(x):
    if isinstance(x, float):
        return repr(x)
    if isinstance(x, (list, tuple)):
        return "[" + ", ".join(S(v) for v in x) + "]" if isinstance(x, list) else "(" + ", ".join(S(v) for v in x) + ")"
    return str(x)


def rec(source, instance, expected, computed, ok, note="", old=""):
    RECORDS.append(dict(source=source, instance=instance, expected=expected, computed=computed,
                        comes_out=bool(ok), note=note, old=old))
    print("%s | %s | %s\n    expected: %s\n    computed: %s\n    old: %s%s" % (
        "OK  " if ok else "DIFF", source, instance, expected, computed, old,
        ("\n    note: " + note) if note else ""))


def near(x, target, tol):
    return abs(x - target) <= tol


def state(p):
    return "lower %s upper %s queue %s work %d" % (S(p.lower), S(p.upper), p.queue.rows, p.work)


# ----------------------------------------------------------------------------------------
# Promise check on candidate points
# ----------------------------------------------------------------------------------------

def candidates(lp, extra=()):
    per = []
    for j in range(lp.n):
        base = set()
        for v in (lp.xl[j], lp.xu[j]):
            if math.isfinite(v):
                base.add(v)
        for i, row in enumerate(lp.rows):
            for (jj, a) in row:
                if jj == j and a != 0 and len(row) == 1:
                    for s in (lp.rl[i], lp.ru[i]):
                        if math.isfinite(s):
                            base.add(s / a)
        base.update(x for (jj, x) in extra if jj == j)
        vals = set()
        if lp.is_integer[j]:
            for b in base:
                for d in range(-2, 3):
                    vals.add(float(math.floor(b) + d))
            lo, hi = lp.xl[j], lp.xu[j]
            if math.isfinite(lo) and math.isfinite(hi) and hi - lo <= 60:
                vals.update(float(k) for k in range(int(math.ceil(lo - 1)), int(math.floor(hi + 1)) + 1))
        else:
            for b in base:
                for d in (0, 1e-12, 1e-9, 2.5e-8, 5e-8, 7.5e-8, 1e-7, 1.25e-7, 1.5e-7, 2e-7, 1e-3):
                    vals.add(b + d)
                    vals.add(b - d)
                vals.add(next_up(b))
                vals.add(next_down(b))
                vals.add(b * (1 + 1e-12))
                vals.add(b * (1 - 1e-12))
            lo, hi = lp.xl[j], lp.xu[j]
            if math.isfinite(lo) and math.isfinite(hi) and hi > lo:
                for k in range(41):
                    vals.add(lo + (hi - lo) * k / 40)
        per.append(sorted(v for v in vals if math.isfinite(v)))
    return per


def promise(label, lp, p, result, extra=(), tau=TAU):
    """lp: the problem whose admitted points must be kept (bounds as the caller set them)."""
    per = candidates(lp, extra)
    count = 1
    for v in per:
        count *= len(v)
    if count > 200000:
        return "skipped (%d points)" % count
    admitted = 0
    bad = []
    for pt in itertools.product(*per):
        pt = list(pt)
        if not admits(pt, lp, tau):
            continue
        admitted += 1
        if isinstance(result, tuple) and result[0] == "infeasible":
            bad.append(("infeasible but admitted", pt))
            continue
        for j in range(lp.n):
            lo, up = p.lower[j], p.upper[j]
            if lp.is_integer[j]:
                if not (lo <= pt[j] <= up):
                    bad.append(("integer coordinate outside", j, pt))
            else:
                if pt[j] < lo - (tau + R * abs(lo)) or pt[j] > up + (tau + R * abs(up)):
                    bad.append(("continuous coordinate outside", j, pt))
    if bad:
        VIOLATIONS.append((label, bad[:3]))
        return "VIOLATED: %s" % S(bad[:2])
    return "kept (%d admitted of %d candidates)" % (admitted, count)


# ========================================================================================
# BRIEF "Row values" and PRP-01.4
# ========================================================================================

# --- x <= -1e-12 ------------------------------------------------------------------------
lp = Problem.dense([[1], [1]], rl=[-inf, -inf], ru=[-1e-12, 100], xl=[0], xu=[1])
p = drained(lp); p.tighten(0)
o = old_drained(lp); o.tighten(0)
target = 1e-7 - 1e-12
rec("brief Row values; PRP-01.4 anImpliedBoundCarriesTheAllowanceOfItsRow",
    "x <= -1e-12 (row 0; row 1 x <= 100), x continuous in [0,1], drained, tighten(0)",
    "upper = 1e-7 - 1e-12 to 1e-15; not crossed, not fixed",
    "%s; upper - (1e-7 - 1e-12) = %r; crossed %s; promise %s" % (state(p), p.upper[0] - target, p.crossed_columns > 0,
                                                                 promise("x<=-1e-12", lp, p, None)),
    near(p.upper[0], target, 1e-15) and p.lower == [0] and p.crossed_columns == 0,
    old="%s (fixed at 0 by the clamp)" % state(o))
p2 = Propagator(lp); r = p2.propagate()
rec("extra (old test aBoundThatCrossesByRoundingFixesTheColumn)", "x <= -1e-12 as above, fresh propagate",
    "(not stated) consistent", "%s %s" % (r, state(p2)), r == "consistent",
    old=str((lambda q: (q.propagate(), state(q)))(OldPropagator(lp))))

# --- x <= -1e-3 -------------------------------------------------------------------------
lp = Problem.dense([[1], [1]], rl=[-inf, -inf], ru=[-1e-3, 100], xl=[0], xu=[1])
p = drained(lp); p.tighten(0)
o = old_drained(lp); o.tighten(0)
target = -1e-3 + 1e-7
r = p.propagate()
rec("brief Row values; PRP-01.4 anImpliedBoundCarriesTheAllowanceOfItsRow",
    "x <= -1e-3 (row 1 x <= 100), x continuous in [0,1], drained, tighten(0)",
    "upper = -1e-3 + 1e-7 to 1e-12, and the column is crossed",
    "upper %r (diff %r); crossed %s; then propagate -> %s; %s" % (p.upper[0], p.upper[0] - target, p.crossed_columns > 0, r, state(p)),
    near(p.upper[0], target, 1e-12) and p.crossed_columns == 1,
    old="%s (upper -1e-3, crossed)" % state(o))
q = Propagator(lp); rq = q.propagate()
rec("extra", "x <= -1e-3, fresh propagate", "(not stated) infeasible(row 0)",
    "%s %s; promise %s" % (rq, state(q), promise("x<=-1e-3", lp, q, rq)), rq == ("infeasible", 0),
    old=str(OldPropagator(lp).propagate()))

# --- 0.05 <= x <= 1 ---------------------------------------------------------------------
lp = Problem.dense([[1], [1]], rl=[0.05, -inf], ru=[1, 1000], xl=[0], xu=[100])
p = drained(lp); p.tighten(0)
o = old_drained(lp); o.tighten(0)
rec("brief Row values; PRP-01.4 aRefusedSideIsOfferedAgainAfterTheOtherMoves",
    "0.05 <= x <= 1 (row 1 x <= 1000), x continuous in [0,100], drained, one tighten(0)",
    "[0.05 - 1e-7, 1 + 1e-7] to 1e-11 (old test also: queue [1], work 3)",
    "%s; diffs %r, %r; promise %s" % (state(p), p.lower[0] - (0.05 - 1e-7), p.upper[0] - (1 + 1e-7),
                                      promise("0.05<=x<=1", lp, p, None)),
    near(p.lower[0], 0.05 - 1e-7, 1e-11) and near(p.upper[0], 1 + 1e-7, 1e-11) and p.queue.rows == [1] and p.work == 3,
    old=state(o))
p.next_row(); p.tighten(0)
rec("extra (old test)", "0.05 <= x <= 1, a second tighten(0)", "(old test) nothing left: queue empty, work 4",
    state(p), p.queue.rows == [] and p.work == 4, old="queue [], work 4, [0.05, 1]")
lp1 = Problem.dense([[1]], rl=[0.05], ru=[1], xl=[0], xu=[100])
p = Propagator(lp1); r = p.propagate()
o = OldPropagator(lp1); ro = o.propagate()
rec("PRP-01.5 propagationReachesAFixedPoint", "0.05 <= x <= 1 alone, x continuous in [0,100], propagate",
    ".consistent, then a tighten of any row changes no bound and queues nothing (old test: work 2)",
    "%s %s; fixed point %s" % (r, state(p), is_at_fixed_point(p)),
    r == "consistent" and is_at_fixed_point(p) and p.work == 2,
    old="%s %s fixed point %s" % (ro, state(o), old_is_at_fixed_point(o)))

# --- 0.01 x <= ... integer --------------------------------------------------------------
for ru, exp_upper, label in [(0.029999985, 2.0, "[3, 2]"), (0.0299999995, 3.0, "[3, 3]"), (0.025, 2.0, "[3, 2]")]:
    lp = Problem.dense([[0.01], [1]], rl=[-inf, -inf], ru=[ru, 100], xl=[3], xu=[10], integer=[0])
    p = drained(lp)
    d = p.implied_bounds(0, 0, detail=True)
    p.tighten(0)
    o = old_drained(lp); o.tighten(0)
    rec("brief Row values; PRP-01.4 anImpliedBoundCarriesTheAllowanceOfItsRow",
        "0.01*x <= %r (row 1 x <= 100), x integer in [3,10], drained, tighten(0)" % ru,
        label,
        "implied upper %r; %s; promise %s" % (d["upper"], state(p), promise("0.01x<=%r" % ru, lp, p, None)),
        p.lower == [3] and p.upper == [exp_upper],
        old=state(o))

# --- x <= 2.9999999 integer in [3, 10] ----------------------------------------------------
lp = Problem.dense([[1]], rl=[-inf], ru=[2.9999999], xl=[3], xu=[10], integer=[0])
p = drained(lp); d = p.implied_bounds(0, 0, detail=True); p.tighten(0)
o = old_drained(lp); o.tighten(0)
rec("brief Row values; PRP-01.4", "x <= 2.9999999, x integer in [3,10], drained, tighten(0)",
    "stays at 3 ([3, 3]: the bound is 3 to within rounding and rounds to 3)",
    "implied upper %r; %s" % (d["upper"], state(p)), p.lower == [3] and p.upper == [3],
    old=state(o))

# --- 2e7 and 100 -----------------------------------------------------------------------
lp = Problem.dense([[1]], rl=[-inf], ru=[2e7 - 1], xl=[2e7], xu=[2e7], integer=[0])
p = drained(lp); d = p.implied_bounds(0, 0, detail=True); p.tighten(0)
o = old_drained(lp); o.tighten(0)
rec("brief Row values; PRP-01.4", "x integer fixed at 2e7, row x <= 2e7 - 1, drained, tighten(0)",
    "[2e7, 2e7 - 1]", "implied upper %r; %s" % (d["upper"], state(p)),
    p.lower == [2e7] and p.upper == [2e7 - 1], old=state(o) + " (clamped: fixed at 2e7)")
q = Propagator(lp); rq = q.propagate()
qo = OldPropagator(lp); rqo = qo.propagate()
rec("extra (old test)", "x fixed at 2e7, x <= 2e7 - 1, fresh propagate", "(old test) infeasible(row 0), work 0",
    "%s %s" % (rq, state(q)), rq == ("infeasible", 0) and q.work == 0, old="%s %s" % (rqo, state(qo)))
lp = Problem.dense([[1]], rl=[-inf], ru=[99], xl=[100], xu=[100], integer=[0])
p = drained(lp); p.tighten(0)
o = old_drained(lp); o.tighten(0)
rec("PRP-01.4", "x integer fixed at 100, row x <= 99, drained, tighten(0)", "[100, 99]", state(p),
    p.lower == [100] and p.upper == [99], old=state(o))

# --- sides close: 0.50000005 / 0.50000015 / 0.5000003 ---------------------------------
for rl, exp in [(0.50000005, (0.49999995, 0.5000001)), (0.50000015, (0.50000005, 0.5000001)), (0.5000003, None)]:
    lp = Problem.dense([[1]], rl=[rl], ru=[0.5], xl=[0], xu=[1])
    p = Propagator(lp); r = p.propagate()
    o = OldPropagator(lp); ro = o.propagate()
    pr = promise("sides %r" % rl, lp, p, r)
    if exp is None:
        rec("brief Row values; PRP-01.5 aRowWhoseSidesContradictIsReported", "%r <= x <= 0.5, x in [0,1], propagate" % rl,
            "infeasible(row 0)", "%s %s; rl - ru = %r vs 2*tau*u + 2r(|rl|+|ru|) = %r; promise %s" % (
                r, state(p), rl - 0.5, 2 * 1e-7 * 1 + 2 * R * (rl + 0.5), pr),
            r == ("infeasible", 0), old="%s %s" % (ro, state(o)))
    else:
        rec("brief Row values; PRP-01.5 aRowWhoseSidesContradictIsReported", "%r <= x <= 0.5, x in [0,1], propagate" % rl,
            "consistent, x in [%r, %r] to 1e-11" % exp,
            "%s %s; diffs %r, %r; fixed point %s; promise %s" % (r, state(p), p.lower[0] - exp[0], p.upper[0] - exp[1],
                                                                 is_at_fixed_point(p), pr),
            r == "consistent" and near(p.lower[0], exp[0], 1e-11) and near(p.upper[0], exp[1], 1e-11),
            old="%s %s" % (ro, state(o)))

# --- the order cases ------------------------------------------------------------------
A = Problem.dense([[1e-3], [1]], rl=[-inf, 3], ru=[3e-3 - 5e-8, inf], xl=[0], xu=[10])
Ai = Problem.dense([[0.01], [1]], rl=[-inf, 3], ru=[0.029999985, inf], xl=[0], xu=[10], integer=[0])
for name, lp0 in [("1e-3*x <= 3e-3 - 5e-8 and x >= 3, x continuous in [0,10]", A),
                  ("0.01*x <= 0.029999985 and x >= 3, x integer in [0,10]", Ai)]:
    for order in ([0, 1], [1, 0]):
        lp = lp0.with_rows(order)
        p = Propagator(lp); r = p.propagate()
        o = OldPropagator(lp); ro = o.propagate()
        rec("brief Row values; PRP-01.5 theVerdictDoesNotDependOnTheOrderOfTheRows",
            "%s, rows in order %s (%s first), propagate" % (name, order, "the <= row" if order[0] == 0 else "x >= 3"),
            ".infeasible", "%s %s; promise %s" % (r, state(p), promise("order " + name, lp, p, r, extra=[(0, 3.0), (0, 2.99995)])),
            isinstance(r, tuple) and r[0] == "infeasible", old="%s %s" % (ro, state(o)))

# --- 1000 x <= 300 with [0.3 + 5e-8, 0.3] -----------------------------------------------
given = (0.3 + 5e-8, 0.3)
lp = Problem.dense([[1000]], rl=[-inf], ru=[300], xl=[given[0]], xu=[given[1]])
p = Propagator(lp); r = p.propagate()
o = OldPropagator(lp); ro = o.propagate()
rec("brief Row values; PRP-01.5; PRP-01.6 boundsWithinTheAllowanceAreNotACrossing",
    "1000*x <= 300, x continuous given as [0.3 + 5e-8, 0.3] by the initializer, propagate",
    ".consistent, bounds as given", "%s %s; promise %s" % (r, state(p), promise("1000x init", lp, p, r, extra=[(0, 0.3)])),
    r == "consistent" and p.lower == [given[0]] and p.upper == [given[1]], old="%s %s" % (ro, state(o)))
unit = Problem.dense([[1000]], rl=[-inf], ru=[300], xl=[0], xu=[1])
for label, calls in [("setBounds(l, u) in one call", [(given[0], given[1])]),
                     ("setBounds(lower) then setBounds(upper)", [(given[0], inf), (-inf, given[1])]),
                     ("setBounds(upper) then setBounds(lower)", [(-inf, given[1]), (given[0], inf)])]:
    p = Propagator(unit)
    o = OldPropagator(unit)
    for (l, u) in calls:
        p.set_bounds(0, l, u)
        o.set_bounds(0, l, u)
    after = state(p)
    r = p.propagate(); ro = o.propagate()
    rec("brief Row values; PRP-01.5; PRP-01.6 boundsWithinTheAllowanceAreNotACrossing",
        "1000*x <= 300, x continuous in [0,1], %s with [0.3 + 5e-8, 0.3], propagate" % label,
        ".consistent, bounds as given", "after setBounds: %s; propagate %s %s; promise %s" % (
            after, r, state(p), promise("1000x " + label, lp, p, r, extra=[(0, 0.3)])),
        r == "consistent" and p.lower == [given[0]] and p.upper == [given[1]], old="%s %s" % (ro, state(o)))

above = 0.30000000000000004
ten = Problem.dense([[1]], rl=[-inf], ru=[10], xl=[above], xu=[0.3])
unit10 = Problem.dense([[1]], rl=[-inf], ru=[10], xl=[0], xu=[1])
p = Propagator(ten); r = p.propagate(); o = OldPropagator(ten); ro = o.propagate()
rec("PRP-01.6 boundsWithinTheAllowanceAreNotACrossing", "x continuous given as [0.30000000000000004, 0.3], row x <= 10, initializer, propagate",
    "keeps its bounds as given, .consistent", "%s %s" % (r, state(p)),
    r == "consistent" and p.lower == [above] and p.upper == [0.3], old="%s %s (fixed at 0.30000000000000004)" % (ro, state(o)))
for label, calls in [("one call", [(above, 0.3)]), ("lower then upper", [(above, inf), (-inf, 0.3)]),
                     ("upper then lower", [(-inf, 0.3), (above, inf)])]:
    p = Propagator(unit10); o = OldPropagator(unit10)
    for (l, u) in calls:
        p.set_bounds(0, l, u); o.set_bounds(0, l, u)
    r = p.propagate(); ro = o.propagate()
    rec("PRP-01.6 boundsWithinTheAllowanceAreNotACrossing", "[0.30000000000000004, 0.3] through setBounds (%s) on x in [0,1], row x <= 10" % label,
        "kept as given, .consistent", "%s %s" % (r, state(p)),
        r == "consistent" and p.lower == [above] and p.upper == [0.3], old="%s %s" % (ro, state(o)))
crossed = Problem.dense([[1]], rl=[-inf], ru=[10], xl=[0.4], xu=[0.3])
p = Propagator(crossed); r = p.propagate(); o = OldPropagator(crossed); ro = o.propagate()
rec("PRP-01.6", "x given as [0.4, 0.3], row x <= 10, initializer, propagate", "left crossed, .infeasible",
    "%s %s" % (r, state(p)), r == ("infeasible", 0) and p.lower == [0.4] and p.upper == [0.3], old="%s %s" % (ro, state(o)))
for label, calls in [("one call", [(0.4, 0.3)]), ("lower then upper", [(0.4, inf), (-inf, 0.3)]),
                     ("upper then lower", [(-inf, 0.3), (0.4, inf)])]:
    p = Propagator(unit10); o = OldPropagator(unit10)
    for (l, u) in calls:
        p.set_bounds(0, l, u); o.set_bounds(0, l, u)
    r = p.propagate(); ro = o.propagate()
    rec("PRP-01.6", "[0.4, 0.3] through setBounds (%s) on x in [0,1]" % label, "left crossed, .infeasible",
        "%s %s" % (r, state(p)), r == ("infeasible", 0) and p.lower == [0.4] and p.upper == [0.3], old="%s %s" % (ro, state(o)))

# --- sides contradiction cases ---------------------------------------------------------
for label, lp in [
        ("1e7 + 0.5 <= x <= 1e7 + 0.4, x in [1e7, 1e7 + 1]", Problem.dense([[1]], rl=[1e7 + 0.5], ru=[1e7 + 0.4], xl=[1e7], xu=[1e7 + 1])),
        ("1 <= x + y <= 0.5, x, y in [0, 10]", Problem.dense([[1, 1]], rl=[1], ru=[0.5], xl=[0, 0], xu=[10, 10])),
        ("1 <= x + y <= 0, x, y free", Problem.dense([[1, 1]], rl=[1], ru=[0], xl=[-inf, -inf], xu=[inf, inf])),
        ("0.6 <= x <= 0.4, x in [0, 1]", Problem.dense([[1]], rl=[0.6], ru=[0.4], xl=[0], xu=[1]))]:
    p = Propagator(lp); r = p.propagate(); r2 = p.propagate()
    o = OldPropagator(lp); ro = o.propagate()
    rec("brief Row values; PRP-01.5 aRowWhoseSidesContradictIsReported", label + ", propagate twice",
        ".infeasible(row: 0), no bound changed, work 0 (queue [0])",
        "%s then %s; %s" % (r, r2, state(p)),
        r == ("infeasible", 0) and r2 == r and p.work == 0 and p.lower == lp.xl and p.upper == lp.xu and p.queue.rows == [0],
        old="%s %s" % (ro, state(o)))
later = Problem.dense([[1], [1], [1], [1]], rl=[-inf, 0, 0.6, 3], ru=[0.5, 1, 0.4, 2], xl=[0], xu=[1])
p = Propagator(later); r = p.propagate()
rec("extra (old test aRowWhoseSidesContradictIsReported)", "rows x<=0.5, 0<=x<=1, 0.6<=x<=0.4, 3<=x<=2", "(old test) infeasible(row 2), work 0",
    "%s %s" % (r, state(p)), r == ("infeasible", 2) and p.work == 0, old=str(OldPropagator(later).propagate()))
both = Problem.dense([[1], [1]], rl=[-inf, 0.6], ru=[10, 0.4], xl=[2], xu=[1])
p = Propagator(both); r = p.propagate()
rec("extra (old test)", "x in [2,1] and row 1 0.6 <= x <= 0.4", "(old test) infeasible(row 1), work 0",
    "%s %s" % (r, state(p)), r == ("infeasible", 1) and p.work == 0, old=str(OldPropagator(both).propagate()))
close = Problem.dense([[1]], rl=[0.50000005], ru=[0.5], xl=[0], xu=[1])
p = Propagator(close, Tolerances(primal_feasibility=1e-9)); r = p.propagate()
rec("extra (old test)", "0.50000005 <= x <= 0.5 at tau = 1e-9", "(old test) infeasible(row 0), work 0",
    "%s %s" % (r, state(p)), r == ("infeasible", 0) and p.work == 0,
    old=str(OldPropagator(close, Tolerances(primal_feasibility=1e-9)).propagate()))
for label, lp, exp, eb in [("NaN <= x <= 0.4", Problem.dense([[1]], rl=[NAN], ru=[0.4], xl=[0], xu=[1]), "consistent, [0, 0.4]", ([0.0], [0.4])),
                       ("0.6 <= x <= NaN", Problem.dense([[1]], rl=[0.6], ru=[NAN], xl=[0], xu=[1]), "consistent, [0.6, 1]", ([0.6], [1.0])),
                       ("0.5 <= x <= 0.5", Problem.dense([[1]], rl=[0.5], ru=[0.5], xl=[0], xu=[1]), "consistent, [0.5, 0.5]", ([0.5], [0.5]))]:
    p = Propagator(lp); r = p.propagate(); o = OldPropagator(lp); ro = o.propagate()
    rec("extra (old test)", label + ", x in [0,1]", "(old test) " + exp, "%s %s" % (r, state(p)), r == "consistent" and (p.lower, p.upper) == eb,
        old="%s %s" % (ro, state(o)), note="old-test value; the new rule's allowance moves the bound (no stated new value)")

# --- integer cases ---------------------------------------------------------------------
lp = Problem.dense([[2, 3, 0], [1, 0, 1], [0, 0, 1]], rl=[-inf] * 3, ru=[6, 20, 15], xl=[0, 0, 0], xu=[10, 10, 10], integer=[0, 1, 2])
p = drained(lp); p.tighten(0)
pp = drained(lp, requeue="plain"); pp.tighten(0)
o = old_drained(lp); o.tighten(0)
rec("brief Row values; PRP-01.4 tighteningARowQueuesItsNeighbours",
    "2x + 3y <= 6 (rows 1: x + z <= 20, 2: z <= 15), integers in [0,10], drained, tighten(0)",
    "x <= 3 and y <= 2, and a second row holding x is queued (old test also: queue == [1], work 5)",
    "literal requeue: %s; plain requeue: %s" % (state(p), state(pp)),
    p.upper == [3, 2, 10] and 1 in p.queue.rows,
    old=state(o),
    note="the old test asserts queue == [1]; under the literal requeue rule row 0 queues itself too")
p.tighten(0); pp.tighten(0)
rec("extra (old test)", "2x + 3y <= 6 as above, tighten(0) again", "(old test) queue [1], work 7",
    "literal: %s; plain: %s" % (state(p), state(pp)), p.queue.rows == [1] and p.work == 7, old="queue [1], work 7")

lp = Problem.dense([[2, 3]], rl=[-inf], ru=[6], xl=[0, 0], xu=[10, 10], integer=[0, 1])
p = drained(lp); d0 = p.implied_bounds(0, 0); p.tighten(0)
pp = drained(lp, requeue="plain"); pp.tighten(0)
o = old_drained(lp); o.tighten(0)
rec("extra (old test anIntegerRoundingQueuesTheRowAgain)", "2x + 3y <= 6 alone, integers in [0,10], drained, tighten(0)",
    "(old test) upper [3, 2], queue empty ('an integer bound that is the implied value itself does not queue the row')",
    "implied upper of x %r; literal: %s; plain: %s" % (d0[1], state(p), state(pp)),
    p.upper == [3, 2] and p.queue.rows == [], old=state(o))

lp = Problem.dense([[1]], rl=[-inf], ru=[2.9999999], xl=[0], xu=[10], integer=[0])
p = drained(lp); d0 = p.implied_bounds(0, 0); p.tighten(0)
pp = drained(lp, requeue="plain"); pp.tighten(0)
o = old_drained(lp); o.tighten(0)
rec("extra (old test; brief item 7 'outward rounding does not queue the row', upper side)",
    "x <= 2.9999999, x integer in [0,10], drained, tighten(0)", "(old test) upper 3, queue empty",
    "implied upper %r; literal: %s; plain: %s" % (d0[1], state(p), state(pp)),
    p.upper == [3] and p.queue.rows == [], old=state(o))
lp = Problem.dense([[1]], rl=[3.0000001], ru=[inf], xl=[0], xu=[10], integer=[0])
p = drained(lp); d0 = p.implied_bounds(0, 0); p.tighten(0)
pp = drained(lp, requeue="plain"); pp.tighten(0)
o = old_drained(lp); o.tighten(0)
rec("review finding 5 / brief item 7 (lower side of 'outward rounding does not queue the row')",
    "x >= 3.0000001, x integer in [0,10], drained, tighten(0)", "lower 3, queue empty (review: under the mutant it is [0])",
    "implied lower %r; literal: %s; plain: %s" % (d0[0], state(p), state(pp)),
    p.lower == [3] and p.queue.rows == [], old=state(o))

lp = Problem.dense([[3, 2]], rl=[10], ru=[10], xl=[0, 0], xu=[5, 5], integer=[0, 1])
for variant in ("literal", "plain"):
    p = drained(lp, requeue=variant)
    steps = []
    p.tighten(0); steps.append(state(p)); c1 = p.lower == [0, 1] and p.upper == [3, 5] and p.queue.rows == [0]
    p.next_row(); p.tighten(0); steps.append(state(p)); c2 = p.lower == [0, 2] and p.upper == [2, 5] and p.queue.rows == [0]
    p.next_row(); p.tighten(0); steps.append(state(p)); c3 = p.lower == [0, 2] and p.upper == [2, 5] and p.queue.rows == []
    if variant == "literal":
        rec("brief Row values; PRP-01.4 anIntegerRoundingQueuesTheRowAgain",
            "3u + 2v = 10, u, v integers in [0,5], drained, three tighten(0) calls (next_row between)",
            "call 1: u <= 3, v >= 1, queued; call 2: u <= 2, v >= 2, queued; call 3: no change, not queued; (old test) work 10",
            " | ".join(steps), c1 and c2 and c3 and p.work == 10,
            old="call 1 [0,1]/[3,5] queue [0]; call 2 [0,2]/[2,5] queue [0]; call 3 queue [], work 10")
    else:
        rec("same, requeue=plain", "3u + 2v = 10 as above", "as above", " | ".join(steps), c1 and c2 and c3 and p.work == 10)

lp = Problem.dense([[3, 2], [0, 1]], rl=[10, -inf], ru=[10, 100], xl=[0, 0], xu=[10, 10], integer=[0, 1])
p = drained(lp); s = []
p.tighten(0); s.append(state(p)); p.tighten(0); s.append(state(p)); p.tighten(0); s.append(state(p))
o = old_drained(lp); so = []
o.tighten(0); so.append(state(o)); o.tighten(0); so.append(state(o)); o.tighten(0); so.append(state(o))
rec("extra (old test tighteningARowQueuesItsNeighbours, part 2)", "3u + 2v = 10 and v <= 100, integers in [0,10], three tighten(0) without dequeue",
    "(old test) [0,1]/[3,5] queue [1,0] work 5; [0,2]/[2,5] work 10; same, queue [1,0], work 12",
    " | ".join(s), s == so, old=" | ".join(so))

lp = Problem.dense([[3, 2], [1, 1]], rl=[10, -inf], ru=[10, 100], xl=[0, 0], xu=[5, 5], integer=[0, 1])
p = Propagator(lp); r = p.propagate()
o = OldPropagator(lp); ro = o.propagate()
rec("PRP-01.5 propagationReachesAFixedPoint", "3u + 2v = 10 and u + v <= 100, integers in [0,5], propagate",
    ".consistent; then a tighten of any row changes no bound and queues nothing (old test: [0,2]/[2,5], work 18)",
    "%s %s; fixed point %s" % (r, state(p), is_at_fixed_point(p)),
    r == "consistent" and is_at_fixed_point(p) and p.lower == [0, 2] and p.upper == [2, 5] and p.work == 18,
    old="%s %s fixed point %s" % (ro, state(o), old_is_at_fixed_point(o)))

creep = Problem.dense([[2, 2]], rl=[-9], ru=[-9], xl=[-inf, -2], xu=[4, inf], integer=[0, 1])
p = Propagator(creep); r = p.propagate(10000)
o = OldPropagator(creep); ro = o.propagate(10000)
rec("brief Row values; PRP-01.5 aCreepingRowEndsAtTheLimit", "2x + 2y = -9, x <= 4, y >= -2 integers, propagate(workLimit: 10000)",
    ".limit, work 10,004 (old test: x <= -2503, y >= 2499, queue [0])", "%s %s" % (r, state(p)),
    r == "limit" and p.work == 10004 and p.upper[0] == -2503 and p.lower[1] == 2499 and p.queue.rows == [0],
    old="%s %s" % (ro, state(o)))

lp = Problem.dense([[1, 1], [2, 0]], rl=[-inf, 1], ru=[10, 1], xl=[0, 0], xu=[1, 1], integer=[0, 1])
p = Propagator(lp); r = p.propagate(); st = state(p); r2 = p.propagate()
o = OldPropagator(lp); ro = o.propagate()
rec("brief Row values; PRP-01.5 aCrossingMadeByTighteningIsReported", "x + y <= 10 and 2x = 1, x, y integers in [0,1], propagate twice",
    ".infeasible(row: 1), x in [1, 0], work 5, rows 0 and 1 queued; second call the same at the same work",
    "%s %s; second %s %s" % (r, st, r2, state(p)),
    r == ("infeasible", 1) and p.lower == [1, 0] and p.upper == [0, 1] and p.work == 5 and p.queue.rows == [0, 1] and r2 == r,
    old="%s %s" % (ro, state(o)))

# --- theRowTestReadsOutwardActivities -----------------------------------------------------
c, fixed, z0, step = 0.6063151133477824, 1644299513976797.0, -0.05942802945410417, 2.0 ** -38
exact0 = Tolerances(primal_feasibility=0)
for label, ru, old_exp in [("ru = z0 (the true minimum)", z0, "consistent, x fixed at 0"),
                           ("ru = z0.nextUp (the stored sum)", next_up(z0), "consistent, x fixed at 0"),
                           ("ru = z0 two doubles down", next_down(next_down(z0)), "infeasible(row 0)")]:
    lp = Problem.one_row([step, c, 1, -c], -inf, ru, [0, fixed, z0, fixed], [10, fixed, z0, fixed], integer=[0])
    res = []
    for kind in ("exact", "swift"):
        p = Propagator(lp, exact0, activity=kind)
        d = p.row_test_detail(0)
        r = p.propagate()
        res.append("%s activities: %s, x in [%r, %r], E_min %r, work %d" % (kind, r, p.lower[0], p.upper[0], d["Emin"], p.work))
    o = OldPropagator(lp, exact0); ro = o.propagate()
    pm = Propagator(lp, exact0, activity="swift", row_test="nearest"); rm = pm.propagate()
    rec("brief Row values; PRP-01.5 theRowTestReadsOutwardActivities",
        "lossy row 2^-38 x + c y + z - c w <= %s, tau = 0, propagate" % label,
        ("spec PRP-01.5: .consistent with x fixed at 0" if "nextUp" in label else
         ("(old test) .consistent, x fixed at 0" if "true" in label else "(old test) infeasible(row 0)")),
        "; ".join(res) + "; nearest-activity mutant: %s" % (rm,),
        ("two" not in label and all("consistent" in s and "x in [0.0, 0.0]" in s for s in res)),
        old="%s, x in [%r, %r]" % (ro, o.lower[0], o.upper[0]),
        note="E_min ~ 3r * (2 * 1e15) ~ 1.3e4 at tau 0: the one-ulp gap decides nothing; x stays [0, 10]")

# ========================================================================================
# PRP-01.4 other test-column values
# ========================================================================================
lp = Problem.dense([[1, 1], [1, 1]], rl=[0.3, -inf], ru=[0.3, 100], xl=[0.1, 0.2], xu=[0.1, 0.2])
p = drained(lp); d = p.implied_bounds(0, 0, detail=True); p.tighten(0)
o = old_drained(lp); o.tighten(0)
rec("PRP-01.4 anImpliedBoundCarriesTheAllowanceOfItsRow", "x + y = 0.3 (row 1 x + y <= 100), x fixed at 0.1, y at 0.2, drained, tighten(0)",
    "nothing changes and nothing is queued (spec text: implies x <= 0.1000002)",
    "implied x in [%r, %r]; %s" % (d["lower"], d["upper"], state(p)),
    p.lower == [0.1, 0.2] and p.upper == [0.1, 0.2] and p.queue.rows == [] and near(d["upper"], 0.1000002, 1e-11),
    old=state(o))
for coef, rhs in [(1e-5, 1000000.3000030001), (2.0 ** -17, 1000000.3000022889)]:
    lp = Problem.dense([[coef, 1], [1, 1]], rl=[rhs, -inf], ru=[rhs, 1e9], xl=[0.3, 1000000.3], xu=[0.3, 1000000.3])
    p = drained(lp); dx = p.implied_bounds(0, 0); dy = p.implied_bounds(0, 1); p.tighten(0)
    o = old_drained(lp); o.tighten(0)
    rec("PRP-01.4 anImpliedBoundCarriesTheAllowanceOfItsRow", "%r*x + y = %r, x fixed at 0.3, y at 1000000.3, drained, tighten(0)" % (coef, rhs),
        "nothing changes (old test also: queue empty, work 2)",
        "implied x %s, y %s; %s" % (S(dx), S(dy), state(p)),
        p.lower == [0.3, 1000000.3] and p.upper == [0.3, 1000000.3] and p.queue.rows == [] and p.work == 2, old=state(o))
twice = Problem(1, [[(0, 1.0), (0, 1.0)]], [-inf], [6], [0], [10])
p = drained(twice); p.tighten(0); s1 = state(p); p.next_row(); p.tighten(0)
o = old_drained(twice); o.tighten(0)
rec("PRP-01.4 anImpliedBoundCarriesTheAllowanceOfItsRow", "x + x <= 6 (two stored entries), x continuous in [0,10], drained, tighten(0)",
    "the row queued once (old test: upper 6, work 4, queue [0]; again after next_row: no change, queue empty, work 6)",
    "%s; then %s" % (s1, state(p)), s1.endswith("queue [0] work 4") and p.queue.rows == [] and p.work == 6, old=state(o),
    note="the upper bound is 6 + allowance (old 6)")
slight, big = 2.0 ** -40, 2.0 ** 30
for coef, label in [(slight, "2^-40*x <= 2^-39"), (1.0, "x <= 2")]:
    lp = Problem.dense([[coef], [1]], rl=[-inf, -inf], ru=[2 * coef, 1e12], xl=[5], xu=[3], integer=[0])
    p = drained(lp); p.tighten(0); o = old_drained(lp); o.tighten(0)
    rec("PRP-01.4 anImpliedBoundCarriesTheAllowanceOfItsRow", "integer x crossed already [5, 3], row %s, drained, tighten(0)" % label,
        "a bound that is tighter is set, none is loosened: [5, 2]", state(p), p.lower == [5] and p.upper == [2], old=state(o))
for coef, label in [(slight, "2^-40*x <= 2^-40*(2^30 - 512)"), (1.0, "x <= 2^30 - 512")]:
    lp = Problem.dense([[coef], [1]], rl=[-inf, -inf], ru=[coef * (big - 512), 1e12], xl=[big + 256], xu=[big])
    p = drained(lp); p.tighten(0); o = old_drained(lp); o.tighten(0)
    rec("PRP-01.4 anImpliedBoundCarriesTheAllowanceOfItsRow", "continuous x crossed already [2^30 + 256, 2^30], row %s, drained, tighten(0)" % label,
        "a bound that is tighter is set, none is loosened (upper near 2^30 - 512, lower 2^30 + 256)",
        "%s; upper - (2^30 - 512) = %r" % (state(p), p.upper[0] - (big - 512)),
        p.lower == [big + 256] and big - 512 <= p.upper[0] < big and p.upper[0] - (big - 512) < 0.01, old=state(o))
lp = Problem.dense([[1]], rl=[-inf], ru=[10], xl=[0], xu=[5], integer=[0])
p = Propagator(lp)
rec("PRP-01.4", "integer x given [0, 5]", "lower +0", "lower %r sign %+.0f" % (p.lower[0], math.copysign(1, p.lower[0])),
    p.lower == [0] and math.copysign(1, p.lower[0]) > 0, old="+0")
lp = Problem.dense([[1]], rl=[0], ru=[inf], xl=[-5], xu=[5], integer=[0])
p = drained(lp); d = p.implied_bounds(0, 0); p.tighten(0)
o = old_drained(lp); o.tighten(0)
rec("PRP-01.4", "x >= 0 on integer x in [-5, 5], drained, tighten(0)", "lower +0 (old test also: upper 5)",
    "implied lower %r; %s; sign %+.0f" % (d[0], state(p), math.copysign(1, p.lower[0])),
    p.lower == [0] and math.copysign(1, p.lower[0]) > 0 and p.upper == [5], old=state(o))
lp = Problem.dense([[1]], rl=[-inf], ru=[10], xl=[-5], xu=[-1e-7], integer=[0])
p = Propagator(lp)
rec("extra (old test)", "integer x given [-5, -1e-7]", "(old test) upper +0", "upper %r sign %+.0f" % (p.upper[0], math.copysign(1, p.upper[0])),
    p.upper == [0] and math.copysign(1, p.upper[0]) > 0, old="+0")
canc = Problem(1, [[(0, 1.0), (0, -1.0)]], [0.5], [1], [0], [10])
p = drained(canc); p.tighten(0); o = old_drained(canc); o.tighten(0)
rec("PRP-01.4", "0.5 <= x - x <= 1 (two stored entries), x continuous in [0,10], drained, one tighten(0)",
    "adds 6 to work (old test also: [0.5, 9.5], queue [0])", state(p), p.work == 6 and p.queue.rows == [0], old=state(o),
    note="bounds become [0.5 - 2e-7, 9.5 + 2e-7]-ish (allowance), old [0.5, 9.5]")
lp = Problem.dense([[1]], rl=[5000003], ru=[5000003], xl=[5000000], xu=[5000010], integer=[0])
p = drained(lp); d = p.implied_bounds(0, 0); p.tighten(0)
pp = drained(lp, requeue="plain"); pp.tighten(0)
o = old_drained(lp); o.tighten(0)
rec("PRP-01.4 aRefusedSideIsOfferedAgainAfterTheOtherMoves", "x = 5000003, x integer in [5000000, 5000010], drained, one tighten(0)",
    "fixes x (old test also: queue empty, work 2)", "implied %s; literal: %s; plain: %s" % (S(d), state(p), state(pp)),
    p.lower == [5000003] and p.upper == [5000003], old=state(o),
    note="queue: old test asserts empty ('nothing was rounded'); literal requeue gives [0]")
lp = Problem.dense([[1]], rl=[0.05], ru=[inf], xl=[0], xu=[100])
p = drained(lp); p.tighten(0)
rec("extra (old test)", "0.05 <= x alone, x in [0,100]", "(old test) [0, 100] unchanged, work 1", state(p),
    p.lower == [0] and p.upper == [100] and p.work == 1, old="[0,100] work 1")
real = Problem.dense([[3, 2]], rl=[10], ru=[10], xl=[0, 0], xu=[5, 5])
p = drained(real); p.tighten(0); o = old_drained(real); o.tighten(0)
rec("extra (old test)", "3u + 2v = 10 over reals in [0,5], drained, tighten(0)", "(old test) u upper in (3.33, 3.34), lower [0,0], queue empty",
    state(p), 3.33 < p.upper[0] < 3.34 and p.lower == [0, 0] and p.queue.rows == [], old=state(o))

# ========================================================================================
# PRP-01.5 other values
# ========================================================================================
chain = Problem.dense([[1, -1, 0], [0, 1, -1], [1, 0, 0]], rl=[0, 0, -inf], ru=[inf, inf, 5], xl=[0, 0, 0], xu=[100, 100, 100])
p = Propagator(chain); r = p.propagate(); o = OldPropagator(chain); ro = o.propagate()
rec("PRP-01.5 propagationReachesAFixedPoint", "chain a - b >= 0, b - c >= 0, a <= 5 over [0,100], propagate",
    ".consistent; then a tighten of any row changes no bound and queues nothing (old test: [5,5,5], work 14)",
    "%s %s; fixed point %s" % (r, state(p), is_at_fixed_point(p)),
    r == "consistent" and is_at_fixed_point(p), old="%s %s" % (ro, state(o)),
    note="upper bounds drift by the allowance along the chain (old test asserts [5, 5, 5])")
q = Propagator(chain); r1 = q.propagate(1); s1 = state(q); r2 = q.propagate()
rec("PRP-01.5", "chain, propagate(workLimit: 1) then unlimited", ".limit, and a second call ends at the same bounds as one unlimited call",
    "%s %s; then %s %s" % (r1, s1, r2, state(q)), r1 == "limit" and q.lower == p.lower and q.upper == p.upper and q.work == p.work,
    old="limit (work 2, queue [1,2]) then consistent [5,5,5] work 14")
q = Propagator(chain); n = 0
while q.propagate(1) == "limit":
    n += 1
rec("extra (old test)", "chain stepped with limit 1", "(old test) 4 limits, work 14", "%d limits, %s" % (n, state(q)), n == 4 and q.work == p.work,
    old="4 limits, work 14")

for label, lp, exp, chk in [
        ("x + y <= 1, x, y in [1, 2]", Problem.dense([[1, 1]], rl=[-inf], ru=[1], xl=[1, 1], xu=[2, 2]), "infeasible(0), work 0, queue [0]",
         lambda r, p: r == ("infeasible", 0) and p.work == 0 and p.queue.rows == [0]),
        ("x <= 3 and x + y >= 5, x, y in [0, 2]", Problem.dense([[1, 0], [1, 1]], rl=[-inf, 5], ru=[3, inf], xl=[0, 0], xu=[2, 2]),
         "infeasible(1), work 1, queue [1]", lambda r, p: r == ("infeasible", 1) and p.work == 1 and p.queue.rows == [1]),
        ("x <= 1, x in [1 + 5e-8, 2]", Problem.dense([[1]], rl=[-inf], ru=[1], xl=[1 + 5e-8], xu=[2]),
         "consistent, x fixed at 1 + 5e-8", lambda r, p: r == "consistent" and p.lower == [1 + 5e-8] and p.upper == [1 + 5e-8]),
        ("x <= 1, x in [1 + 2e-7, 2]", Problem.dense([[1]], rl=[-inf], ru=[1], xl=[1 + 2e-7], xu=[2]), "infeasible(0)",
         lambda r, p: r == ("infeasible", 0)),
        ("x >= 1, x in [0, 1 - 5e-8]", Problem.dense([[1]], rl=[1], ru=[inf], xl=[0], xu=[1 - 5e-8]), "consistent, x fixed at 1 - 5e-8",
         lambda r, p: r == "consistent" and p.lower == [1 - 5e-8] and p.upper == [1 - 5e-8]),
        ("x >= 1, x in [0, 1 - 2e-7]", Problem.dense([[1]], rl=[1], ru=[inf], xl=[0], xu=[1 - 2e-7]), "infeasible(0)",
         lambda r, p: r == ("infeasible", 0)),
        ("x <= 1, x in [1.0005, 2], default tau", Problem.dense([[1]], rl=[-inf], ru=[1], xl=[1.0005], xu=[2]), "infeasible(0)",
         lambda r, p: r == ("infeasible", 0)),
        ("x <= 10 and x <= -inf, x in (-inf, 5]", Problem.dense([[1], [1]], rl=[-inf, -inf], ru=[10, -inf], xl=[-inf], xu=[5]),
         "infeasible(1), work 0, queue [0,1]", lambda r, p: r == ("infeasible", 1) and p.work == 0 and p.queue.rows == [0, 1]),
        ("+inf <= x, x in [0, inf)", Problem.dense([[1]], rl=[inf], ru=[inf], xl=[0], xu=[inf]), "infeasible(0)",
         lambda r, p: r == ("infeasible", 0)),
        ("NaN <= x <= NaN and -inf <= x <= inf, x in [0,1]", Problem.dense([[1], [1]], rl=[NAN, -inf], ru=[NAN, inf], xl=[0], xu=[1]),
         "consistent, [0, 1]", lambda r, p: r == "consistent" and p.lower == [0] and p.upper == [1]),
        ("NaN <= x <= -1, x in [0,1]", Problem.dense([[1]], rl=[NAN], ru=[-1], xl=[0], xu=[1]), "infeasible(0)",
         lambda r, p: r == ("infeasible", 0)),
        ("x in [2, 1] continuous, row x <= 10", Problem.dense([[1]], rl=[-inf], ru=[10], xl=[2], xu=[1]), "infeasible(0)",
         lambda r, p: r == ("infeasible", 0)),
        ("x in [inf, inf]", Problem.dense([[1]], rl=[-inf], ru=[inf], xl=[inf], xu=[inf]), "infeasible(0)", lambda r, p: r == ("infeasible", 0)),
        ("x in [-inf, -inf]", Problem.dense([[1]], rl=[-inf], ru=[inf], xl=[-inf], xu=[-inf]), "infeasible(0)", lambda r, p: r == ("infeasible", 0)),
        ("x in [NaN, 1]", Problem.dense([[1]], rl=[-inf], ru=[inf], xl=[NAN], xu=[1]), "consistent", lambda r, p: r == "consistent"),
        ("2x = 1, x integer in [0,1] (row 0 empty)", Problem.dense([[0, 0], [2, 0]], rl=[-inf, 1], ru=[inf, 1], xl=[0, 0], xu=[1, 1], integer=[0]),
         "infeasible(1), x [1, 0], work 2", lambda r, p: r == ("infeasible", 1) and p.lower[0] == 1 and p.upper[0] == 0 and p.work == 2)]:
    p = Propagator(lp); r = p.propagate()
    o = OldPropagator(lp); ro = o.propagate()
    pr = promise("infeasible-row " + label, lp, p, r) if lp.n == 1 and all(math.isfinite(v) for v in lp.xl + lp.xu) else "n/a"
    rec("PRP-01.5 anInfeasibleRowIsReported (old test values)", label + ", propagate", "(old test) " + exp,
        "%s %s; promise %s" % (r, state(p), pr), chk(r, p), old="%s %s" % (ro, state(o)))
loose = Tolerances(primal_feasibility=1e-3)
lp = Problem.dense([[1]], rl=[-inf], ru=[1], xl=[1.0005], xu=[2])
p = Propagator(lp, loose); r = p.propagate(); o = OldPropagator(lp, loose); ro = o.propagate()
rec("PRP-01.5 anInfeasibleRowIsReported (old test values)", "x <= 1, x in [1.0005, 2], tau = 1e-3, propagate",
    "(old test) consistent, upper 1.0005", "%s %s" % (r, state(p)), r == "consistent" and p.upper == [1.0005], old="%s %s" % (ro, state(o)))
lp = Problem.dense([[0, 1], [1, 1]], rl=[-inf, -inf], ru=[10, 10], xl=[3.2, 0], xu=[3.8, 1], integer=[0])
p = Propagator(lp); r = p.propagate()
rec("PRP-01.5 anInfeasibleRowIsReported (old test values)", "x integer in [3.2, 3.8] (starts [4, 3]), rows 0*x + y <= 10 (x not stored), x + y <= 10",
    "(old test) [4, 3], infeasible(row 1), work 0", "%s %s" % (r, state(p)), r == ("infeasible", 1) and p.work == 0 and p.lower[0] == 4 and p.upper[0] == 3,
    old=str(OldPropagator(lp).propagate()))

# ========================================================================================
# PRP-01.6
# ========================================================================================
pair = Problem.dense([[1, 1]], rl=[1], ru=[1], xl=[0, 0], xu=[1, 1], integer=[0, 1])
for variant in ("literal", "plain"):
    p = Propagator(pair, requeue=variant); p.fix(0, 1.0); s0 = state(p); r = p.propagate()
    o = OldPropagator(pair); o.fix(0, 1.0); ro = o.propagate()
    rec("PRP-01.6 fixingAColumnImpliesItsPartner" + ("" if variant == "literal" else " (requeue=plain)"),
        "x + y = 1 over binaries, fix(x, 1), propagate", "y in [0, 0] (old test also: work 1 after fix, 4 after propagate, queue empty)",
        "after fix: %s; %s %s" % (s0, r, state(p)), r == "consistent" and p.lower == [1, 0] and p.upper == [1, 0] and p.work == 4,
        old="%s %s" % (ro, state(o)))
p = Propagator(pair); p.fix(0, 0.0); r = p.propagate()
rec("extra (old test)", "x + y = 1 binaries, fix(x, 0), propagate", "(old test) y in [1, 1], work 4", "%s %s" % (r, state(p)),
    r == "consistent" and p.lower == [0, 1] and p.upper == [0, 1] and p.work == 4, old="consistent [0,1]/[0,1] work 4")

json.dump(dict(records=RECORDS, violations=[(l, S(b)) for (l, b) in VIOLATIONS]),
          open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "values_%s_%s.json") % (RULE, ACT), "w"), indent=1)
print("\n%d records, %d come out, %d differ; promise violations: %d" % (
    len(RECORDS), sum(r["comes_out"] for r in RECORDS), sum(not r["comes_out"] for r in RECORDS), len(VIOLATIONS)))
for v in VIOLATIONS:
    print("VIOLATION", v)
