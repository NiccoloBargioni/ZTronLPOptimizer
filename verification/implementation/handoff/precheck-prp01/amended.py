import os
"""amended.py -- newrule.py (the brief's rule, kept bit for bit as the default) plus the AMENDED
rule of verification/implementation/handoff/DECISIONS-PRP-01-fix-pass.md, selectable.

SELECTING THE RULE
    Propagator(lp, rule="brief")      the brief's rule exactly as newrule.py has it (default)
    Propagator(lp, rule="amended")    decisions D-A, D-B, D-C, D-D, D-F, D-G all on
    AmendedPropagator(lp)             the same as rule="amended"
    Propagator(lp, decisions={"A", "F"})   any subset, to see one decision alone
  Literal readings of the brief's TEXT that newrule.py did not take (to show what they give):
    scope="column"   E' over the row's other COLUMNS (PRP-01.4/§8.2 wording before D-C);
                     newrule.py and D-C sum over the other stored ENTRIES (scope="entry").
    unit="literal"   u_i = min(1, largest |a_ij|) even when that is 0 (before D-D); newrule.py
                     and D-D use 1 for a row whose largest |a_ij| is 0 (unit="else1").
  With D-C on, scope is forced to "entry"; with D-D on, unit is forced to "else1".

THE DECISIONS AS BUILT (r = R = 1e4 * 2^-52, tau = primal feasibility, t = integrality)
  D-A  gamma_i = (n_i + 3)*2^-53 / (1 - (n_i + 3)*2^-53) rounded up, n_i = stored entries of the
       row (zeros included).  E = (1 + 3r + gamma_i)*tau*(u_i + sum|a| over continuous entries)
       + (3r + gamma_i)*sum|a*b| over the entries summed; every operation rounded up.  The
       numerator of an implied bound is widened by (2r + gamma_i)*|N| (rounded outward).
  D-B  initializer, finite bound of an integer column (doubles, nearest, in this order):
         lower = ceil(Swift.min(l - (tau + R*abs(l)), l - t)),
         upper = floor(Swift.max(u + (tau + R*abs(u)), u + t)),
       the second argument left out unless 0 <= t < 0.5 and finite; 0 -> +0; a result that is
       not finite keeps the bound as given.  setBounds/fix: rounded inward with t as now, kept
       as given when t is negative, not finite or >= 0.5; accepted() takes no integer bound
       with such a t (both as newrule.py's int_tol_limit=0.5 already does).
  D-C  E and E' over stored entries (newrule.py already does this).
  D-D  u_i = 1 when the largest |a_ij| is 0 (newrule.py already does this).
  D-F  sides contradict: ru == -inf, rl == +inf, or
       rl - ru > 2*tau*u_i + 2r*(|rl| + |ru|) + 2*ulp(max(|rl|, |ru|))   (nearest doubles).
  D-G  continuous column crossed: lower == +inf, upper == -inf, or
       lower - (tau + R*abs(lower)) > upper + (tau + R*abs(upper))   (nearest, in this order).
  D-E, D-H: no propagator change.  D-I: requeue="literal" (the default) is the decision.

THE SECOND BUILD (section "After the build and the first verification", D-M ... D-T)
    Propagator(lp, rule="second")     D-A, D-B, D-C, D-D, D-F, D-G plus D-N, D-O, D-P, D-Q,
                                      D-S, D-T, D-U  (SECOND_DECISIONS = "ABCDFGNOPQSTU")
    Propagator(lp, decisions={"A", ..., "N"})   one by one, as above (letters N, O, P, Q, S, T, U)
    (Until 2026-12-04 rule="second" was D-A ... D-Q without S and T; that rule is
     decisions=A.SECOND_DECISIONS - {"S", "T", "U"}, and with crossing="room0" it is D-A ... D-S
     plus U.  The second build as built (D-A ... D-T, before the third round) is
     decisions=A.SECOND_DECISIONS - {"U"}.)
  D-N  E's tau part is tau*S + (3r + gamma_i)*|tau|*S, S = u_i + sum|a| over continuous entries:
       (1 + 3r + gamma_i)*tau*S as before for tau >= 0 (bit for bit), and for tau < 0
       (1 - 3r - gamma_i)*tau*S, the factor rounded DOWN (1 - 3r exact, minus gamma_i rounded
       down), the products rounded up, so that E is never below its exact value.  (With D-T,
       S = u_i for tau < 0.)
  D-O  E and E' gain (n_i + 3)*2^-1074 (n_i the row's stored entries), added last and rounded
       up like every other step: E_O = add_up(E, (n_i + 3)*2^-1074).  NOTE: rounded up, the
       term moves every finite E that is not itself a tiny multiple of 2^-1074 to its next double
       (nextUp), at any tau; what it does to implied bounds is then the rounding of ru + E'.
  D-P  D-B's clause: a lower result of -inf and an upper result of +inf are taken; any other
       result that is not finite (NaN, or infinite the other way) keeps the bound as given.
  D-Q  an entry whose coefficient is 0, NaN or +-inf offers no bound (impliedBounds gives
       (-inf, +inf) for it); and, as Swift's AllowanceSums.term has it, such a coefficient's
       term in E is not finite, so E (and E' of the other entries) is +inf.
  D-R  no prototype change: row_fails already compares with ru + E rounded up and rl - E
       rounded down.
  D-M  no prototype change (a measured property of D-L's sums, see allowance="running").
  D-S  the room of the continuous crossing test is never negative: a continuous column is
       crossed when lower == +inf, upper == -inf, or lower - rho(lower) > upper + rho(upper),
       rho(b) = tau + R*abs(b) in nearest doubles, taken as 0 when below 0 (a NaN kept:
       `c < 0 ? 0 : c`); crosses_room0.  Integer columns: lower > upper (unchanged).  The same
       as D-G for tau >= 0.  The letter S selects this test with or without G (it is D-G's test
       with the room clamped); crossing="room0" with G is an alias of S.
  D-T  for tau < 0 a continuous column has no room in E either: S = S' = u_i (no sum|a| over
       continuous entries) in E, in E' and in D-L's running sums (allowance="running"); the
       tau part is then (1 - 3r - gamma_i)*tau*u_i with N ((1 + 3r + gamma_i)*tau*u_i without
       N).  For tau >= 0 (and a NaN tau, -0 included) nothing changes.
  D-U  (third round) at tau = +-0 the tau part of E and of E' is 0 whatever S, in the one-pass
       sums (row_allowance) and in D-L's running sums (RunningSums): Propagator.tau_part()
       returns +0.0 there instead of tauF*S rounded up.  The exact tau*S is 0 (S sums finite
       coefficients); without U the double S overflowing to +inf gave 0*inf = NaN.  Where S is
       finite, E is the same double with or without U (tauF*S is +-0 and the magnitude part is
       >= +0).  Elsewhere nothing changes: +inf (no bound) for a counted term, at tau = +inf, or
       at tau > 0 with S overflowing; at tau = -inf the tau part stays -inf (E NaN only when the
       magnitude sum overflows too); a NaN tau is outside the promise.
OPTIONS FOR COMPARING WITH THE SWIFT CODE (defaults keep the behavior above bit for bit)
  allowance="running"  D-L: tighten() takes E' from running sums as the first build's
                       Propagation.swift does (AllowanceSums): the sums of E's terms once at the
                       start of the call (upward, terms that are not finite counted), the
                       column's old terms out (rounded down, subtracted upward) and its new ones
                       in (rounded up) as its bounds are set, sides that moved only; E' = the
                       sums less the entry's own terms (each term rounded down, the difference
                       up), +inf while another entry has a counted term.  impliedBounds() and
                       the row test keep the one-pass value (as the Swift code does).
                       Default "onepass".  Also selectable as the letter "L" in `decisions`.
  crossing="room0"     an alias of the letter S (D-S) when G is on (it was the D1 candidate
                       that became D-S); without G it has no effect, as before.  Default "rule".
  rounding="swift"     directed rounding as Swift's `Rounded` enum computes it: products and
                       quotients near the bottom of the range (|p| < 2^-968, or |x| or |q| <
                       2^-968 for a quotient) step one place outward even when exact, a product
                       with a zero factor or a quotient with a zero numerator is the IEEE one
                       (signed zeros kept), sums keep IEEE signed zeros.  Default "exact".

=== newrule.py's docstring follows ===

newrule.py -- Python oracle of the NEW tolerance rule of `LinearPropagator`.

Sources: SPECIFICATION-v0.2.md section 8.2 (paragraph "What the propagator promises", the
`propagate` and `setBounds` bullets), rows PRP-01.4/01.5/01.6, and
verification/implementation/handoff/BRIEF-PRP-01-fix-pass.md items 1-7.  Written from those
texts and from the current Swift code (Propagation.swift, RowActivity.swift at c24c04f), which
it follows wherever the brief says "as now".

Standard library only.  Python floats are IEEE doubles.  Use with `python3 -I`:

    import sys; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from newrule import *
    lp = Problem.dense([[1e-3], [1]], rl=[-INF, 3], ru=[3e-3 - 5e-8, INF], xl=[0], xu=[10])
    p = Propagator(lp)
    print(p.propagate(), p.lower, p.upper, p.work, p.queue.rows)

CONTENTS
  Problem             rows rl <= A x <= ru, column bounds, integer columns.  `rows[i]` is the
                      row-major form `lp.aT` (ascending column; a column may be stored twice),
                      `cols[j]` the column-major form `lp.a` (ascending row).
  Problem.dense       the test helper `problem` (zeros not stored).
  Problem.one_row     the test helper `oneRow` (every coefficient stored, zeros included).
  admits(p, lp, tau)  `IncumbentRule.admits`, replicated in doubles, same operation order.
  ExactActivity       row activities held exactly (Fraction), given out rounded outward (the
                      tightest a sound `minActivityBelow`/`maxActivityAbove` can be; the Swift
                      `RowActivity` is at least that conservative).  Same counting rule as
                      `RowActivity` (|fl(a*b)| > 1e15, infinite or NaN: counted, not summed).
  SwiftActivity       a port of RowActivity.swift (double-double sums, FMA remainders, the error
                      allowance, nearest `minActivity` and outward `minActivityBelow`).
  Propagator          the propagator under the new rule (see below).
  rounded_inward, accepted, crosses, sides_contradict, row_unit: the helpers, as functions.

THE NEW RULE AS BUILT (tau = primal feasibility, r = ROUNDOFF = 1e4 * 2^-52 exactly)
  u_i   = min(1, largest |a_ij| of the row), 1 for a row with no nonzero coefficient.
  E     = (1 + 3r)*tau*(u_i + sum |a_ij| over continuous columns summed) + 3r*sum |a_ij*b_j|
          over the entries summed (b_j the bound that activity uses: minimum -> lower for a > 0,
          upper for a < 0; maximum -> the other), every operation rounded up (exact directed
          rounding, one rounding per operation); +inf when a b_j is infinite or NaN; an entry
          with coefficient 0 is skipped.  `row_allowance(row, at_minimum, without)`.
  implied bounds of entry k (a = a_ik), L'/U' outward residuals, E'min/E'max without k:
          most  = (ru + E'min) - L'   (each op rounded up),   most  += 2r*|most|  (rounded up)
          least = (rl - E'max) - U'   (each op rounded down), least -= 2r*|least| (rounded down)
          a > 0: lower = least/a (down), upper = most/a (up)
          a < 0: lower = most/a (down),  upper = least/a (up)
          a side that is not finite (or NaN) is "no bound" (-inf / +inf).
  accepted   the current Swift `accepted` unchanged (thresholds, step 3, inward rounding).
  tighten    current entry order, second offer of the lower side, requeue rules, work
             counting; no clamp: a taken bound is installed as it is.
             `requeue="literal"` (default): the row is queued again when an integer bound was
             taken strictly inside the implied value as computed above (WITH the allowance),
             which is what "the same requeue rules" says literally.  `requeue="plain"`: compare
             with the implied value computed without E and without the 2r widening (the old
             code's implied value: residual rounded outward, difference rounded outward).
  propagate  (1) first row whose sides contradict (ru == -inf, rl == +inf, or
             rl - ru > 2*tau*u_i + 2r*(|rl| + |ru|), nearest doubles), found in the
             initializer; (2) a crossed column (lower == +inf, upper == -inf; integer:
             lower > upper; continuous: lower - upper > (tau + r|lower|) + (tau + r|upper|),
             nearest doubles), named by crossing_row or the first row of the lowest crossed
             column; (3) the queue: row infeasible when outward min activity > ru + E(min, all)
             (sum rounded up) or outward max < rl - E(max, all) (rounded down); else dequeued
             and tightened; a column crossed after the tighten -> crossing_row = row.
             `row_test="nearest"` is the mutant "minActivity/maxActivity instead of
             minActivityBelow/maxActivityAbove" (meaningful with activity="swift").
  initializer / set_bounds / fix: integer bounds rounded inward with the integrality
             tolerance (floor(u + tol), ceil(l - tol), -0 -> +0), continuous bounds as given.
             `int_tol_limit` (default 0.5): an integrality tolerance >= this rounds nothing
             (brief item 7; set None for the current code's "negative or not finite" only).

Results of propagate: "consistent", "limit", or ("infeasible", row) with row an int or None.
"""

import math
from collections import deque
from fractions import Fraction

INF = math.inf
NAN = math.nan
MAXD = 1.7976931348623157e308
ROUNDOFF = 1e4 * 2.0 ** -52          # exact: 625 * 2^-48
R = ROUNDOFF
THREE_R = 3 * ROUNDOFF               # exact: 1875 * 2^-48
TWO_R = 2 * ROUNDOFF                 # exact
ONE_PLUS_3R = 1 + THREE_R            # exact: (2^48 + 1875) * 2^-48
ONE_MINUS_3R = 1 - THREE_R           # exact: (2^48 - 1875) * 2^-48 (D-N)
TINY = 2.0 ** -1074                  # Double.leastNonzeroMagnitude (D-O)
LARGEST_SUMMED = 1e15
SMALLEST_EXACT_PRODUCT = 2.0 ** -968
INTEGER_IMPROVEMENT = 1e-6
CONTINUOUS_IMPROVEMENT = 1e-3
ONE_SIDED_IMPROVEMENT = 1e-3

__all__ = [
    "INF", "NAN", "ROUNDOFF", "R", "Tolerances", "Problem", "admits", "admits_detail",
    "ExactActivity", "SwiftActivity", "RowQueue", "Propagator", "rounded_inward", "accepted",
    "crosses", "sides_contradict", "row_unit", "given_to_integer", "drained", "is_at_fixed_point",
    "next_up", "next_down", "rd", "ru_", "rn", "add_up", "add_down", "sub_up", "sub_down",
    "mul_up", "mul_down", "div_up", "div_down", "fma", "F",
    "AmendedPropagator", "gamma_up", "rule_rounded_integer_bound", "sides_contradict_amended",
    "crosses_amended", "valid_integrality", "ALL_DECISIONS", "amended_drained", "swift_ulp",
    "SECOND_DECISIONS", "KNOWN_DECISIONS", "TINY", "ONE_MINUS_3R", "RunningSums", "swift_sum",
    "swift_product", "swift_quotient", "second_drained", "crosses_room0",
]

ALL_DECISIONS = frozenset("ABCDFG")
SECOND_DECISIONS = frozenset("ABCDFGNOPQSTU")
KNOWN_DECISIONS = SECOND_DECISIONS | frozenset("L")   # "L" = allowance="running" (an option)

F = Fraction


# ------------------------------------------------------------------------------------------
# Directed rounding, exact
# ------------------------------------------------------------------------------------------

def next_up(x):
    return math.nextafter(x, INF)


def next_down(x):
    return math.nextafter(x, -INF)


def _round(q, direction):
    """Fraction q -> double; direction -1 down, +1 up, 0 nearest.  Exact zero -> +0.0."""
    if q == 0:
        return 0.0
    try:
        f = q.numerator / q.denominator      # correctly rounded int/int division
    except OverflowError:
        if q > 0:
            return INF if direction >= 0 else MAXD
        return -INF if direction <= 0 else -MAXD
    if direction == 0:
        return f
    if math.isinf(f):
        if f > 0:
            return INF if direction > 0 else MAXD
        return -INF if direction < 0 else -MAXD
    fq = Fraction(f)
    if direction < 0 and fq > q:
        return next_down(f)
    if direction > 0 and fq < q:
        return next_up(f)
    return f


def rd(q):
    """Largest double <= q."""
    return _round(Fraction(q), -1)


def ru_(q):
    """Smallest double >= q."""
    return _round(Fraction(q), 1)


def rn(q):
    """Nearest double to q."""
    return _round(Fraction(q), 0)


def _op(x, y, fn, direction):
    if not (math.isfinite(x) and math.isfinite(y)):
        return fn(x, y)                      # IEEE: inf / nan propagate as Swift would
    return _round(fn(Fraction(x), Fraction(y)), direction)


def add_up(x, y):
    return _op(x, y, lambda a, b: a + b, 1)


def add_down(x, y):
    return _op(x, y, lambda a, b: a + b, -1)


def sub_up(x, y):
    return _op(x, y, lambda a, b: a - b, 1)


def sub_down(x, y):
    return _op(x, y, lambda a, b: a - b, -1)


def mul_up(x, y):
    return _op(x, y, lambda a, b: a * b, 1)


def mul_down(x, y):
    return _op(x, y, lambda a, b: a * b, -1)


def _ieee_div(x, y):
    if y == 0:
        if x == 0 or math.isnan(x):
            return NAN
        neg = (math.copysign(1.0, x) < 0) != (math.copysign(1.0, y) < 0)
        return -INF if neg else INF
    return x / y


def div_up(x, y):
    if not (math.isfinite(x) and math.isfinite(y)) or y == 0:
        return _ieee_div(x, y)
    return _round(Fraction(x) / Fraction(y), 1)


def div_down(x, y):
    if not (math.isfinite(x) and math.isfinite(y)) or y == 0:
        return _ieee_div(x, y)
    return _round(Fraction(x) / Fraction(y), -1)


def fma(a, b, c):
    """a*b + c rounded once to nearest: Swift's `c.addingProduct(a, b)`."""
    if not (math.isfinite(a) and math.isfinite(b) and math.isfinite(c)):
        return a * b + c
    return _round(Fraction(a) * Fraction(b) + Fraction(c), 0)


def swift_max(x, y):
    """Swift.max(x, y) for doubles: `y >= x ? y : x`."""
    return y if y >= x else x


def swift_min(x, y):
    """Swift.min(x, y): `y < x ? y : x`."""
    return y if y < x else x


# Swift's `Rounded` enum (Propagation.swift), operation for operation (rounding="swift").

def swift_sum(x, y, up):
    """Rounded.sum: the IEEE sum, or its neighbour on the side asked for when the two-sum
    error shows the exact sum beyond it; IEEE signed zeros and non-finite results kept."""
    s = x + y
    if not math.isfinite(s):
        return s
    err = Fraction(x) + Fraction(y) - Fraction(s)
    if up:
        return s if err <= 0 else next_up(s)
    return s if err >= 0 else next_down(s)


def swift_product(x, y, up):
    """Rounded.product: a zero factor gives the IEEE product; |p| < 2^-968 steps one place
    outward whether exact or not; else the FMA remainder decides."""
    p = x * y
    if not math.isfinite(p):
        return p
    if x == 0 or y == 0:
        return p
    if abs(p) < 2.0 ** -968:
        return next_up(p) if up else next_down(p)
    err = Fraction(x) * Fraction(y) - Fraction(p)
    if up:
        return p if err <= 0 else next_up(p)
    return p if err >= 0 else next_down(p)


def swift_quotient(x, y, up):
    """Rounded.quotient: x == 0 gives the IEEE quotient; |x| or |q| < 2^-968 steps one place
    outward; else the sign of the exact remainder x - q*y (over y) decides."""
    q = _ieee_div(x, y)
    if not math.isfinite(q):
        return q
    if x == 0:
        return q
    if abs(x) < 2.0 ** -968 or abs(q) < 2.0 ** -968:
        return next_up(q) if up else next_down(q)
    rem = Fraction(x) - Fraction(q) * Fraction(y)
    if rem == 0:
        return q
    above = (rem > 0) == (y > 0)
    if up:
        return next_up(q) if above else q
    return q if above else next_down(q)


# ------------------------------------------------------------------------------------------
# Problem
# ------------------------------------------------------------------------------------------

class Tolerances:
    def __init__(self, primal_feasibility=1e-7, integrality=1e-6):
        self.primal_feasibility = primal_feasibility
        self.integrality = integrality


class Problem:
    """rows[i] = [(column, coefficient), ...] in lp.aT order; cols[j] = [(row, entry index in
    rows[row], coefficient), ...] in lp.a order (ascending row, then stored order)."""

    def __init__(self, n, rows, rl, ru, xl, xu, integer=()):
        self.n = n
        self.m = len(rows)
        self.rows = [[(int(j), float(a)) for (j, a) in r] for r in rows]
        self.rl = [float(v) for v in rl]
        self.ru = [float(v) for v in ru]
        self.xl = [float(v) for v in xl]
        self.xu = [float(v) for v in xu]
        assert len(self.rl) == self.m == len(self.ru) and len(self.xl) == n == len(self.xu)
        self.integer = sorted(set(int(j) for j in integer))
        self.is_integer = [j in self.integer for j in range(n)]
        self.cols = [[] for _ in range(n)]
        for i, r in enumerate(self.rows):
            for e, (j, a) in enumerate(r):
                self.cols[j].append((i, e, a))

    @staticmethod
    def dense(matrix, rl, ru, xl, xu, integer=()):
        n = len(xl)
        rows = [[(j, a) for j, a in enumerate(r) if a != 0] for r in matrix]
        return Problem(n, rows, rl, ru, xl, xu, integer)

    @staticmethod
    def one_row(coefficients, rl, ru, xl, xu, integer=()):
        n = len(coefficients)
        return Problem(n, [[(j, a) for j, a in enumerate(coefficients)]], [rl], [ru], xl, xu, integer)

    def reordered(self, order):
        return Problem(self.n, [self.rows[i] for i in order], [self.rl[i] for i in order],
                       [self.ru[i] for i in order], self.xl, self.xu, self.integer)

    with_rows = reordered

    def with_bounds(self, xl, xu):
        return Problem(self.n, self.rows, self.rl, self.ru, xl, xu, self.integer)


# ------------------------------------------------------------------------------------------
# IncumbentRule.admits, in doubles
# ------------------------------------------------------------------------------------------

def admits_detail(point, lp, feasibility=1e-7):
    """Replicates IncumbentRule.admits operation by operation.  Returns (bool, reason)."""
    if len(point) != lp.n:
        return False, "count"
    for j in lp.integer:
        v = point[j]
        # `v != v.rounded()`: rounded() is to nearest, ties away from zero; NaN != NaN.
        if math.isnan(v) or (math.isfinite(v) and v != float(_round_half_away(v))):
            return False, "integer %d" % j
    for j in range(lp.n):
        v = point[j]
        if not math.isfinite(v):
            return False, "not finite %d" % j
        if v < lp.xl[j] - (feasibility + R * abs(lp.xl[j])):
            return False, "below lower %d" % j
        if v > lp.xu[j] + (feasibility + R * abs(lp.xu[j])):
            return False, "above upper %d" % j
    act = [0.0] * lp.m
    mag = [0.0] * lp.m
    big = [0.0] * lp.m
    for j in range(lp.n):
        v = point[j]
        for (i, _e, a) in lp.cols[j]:
            term = a * v
            act[i] += term
            mag[i] += abs(term)
            big[i] = swift_max(big[i], abs(a))
    for i in range(lp.m):
        unit = swift_min(1, big[i]) if big[i] > 0 else 1
        slack = feasibility * unit + R * mag[i]
        if not (act[i] >= lp.rl[i] - slack and act[i] <= lp.ru[i] + slack):
            return False, "row %d (activity %r, slack %r)" % (i, act[i], slack)
    return True, "admitted"


def _round_half_away(v):
    f = math.floor(v)
    d = v - f
    if d > 0.5 or (d == 0.5 and v > 0):
        return f + 1
    return f


def admits(point, lp, feasibility=1e-7):
    return admits_detail(point, lp, feasibility)[0]


# ------------------------------------------------------------------------------------------
# Activities
# ------------------------------------------------------------------------------------------

def is_summed(a, b):
    """RowActivity.isSummed: |fl(a*b)| <= 1e15 (False for NaN)."""
    return abs(a * b) <= LARGEST_SUMMED


class ExactActivity:
    """Exact sums; outward values are the exact sums rounded outward to a double."""

    def __init__(self, lp, lower, upper):
        self.lp = lp
        self.mins = [F(0)] * lp.m
        self.maxs = [F(0)] * lp.m
        self.minc = [0] * lp.m
        self.maxc = [0] * lp.m
        for j in range(lp.n):
            for (i, _e, a) in lp.cols[j]:
                if a == 0:
                    continue
                bmin = lower[j] if a > 0 else upper[j]
                bmax = upper[j] if a > 0 else lower[j]
                if is_summed(a, bmin):
                    self.mins[i] += F(a) * F(bmin)
                else:
                    self.minc[i] += 1
                if is_summed(a, bmax):
                    self.maxs[i] += F(a) * F(bmax)
                else:
                    self.maxc[i] += 1

    def copy(self):
        c = ExactActivity.__new__(ExactActivity)
        c.lp = self.lp
        c.mins, c.maxs, c.minc, c.maxc = list(self.mins), list(self.maxs), list(self.minc), list(self.maxc)
        return c

    def _replace(self, sums, cnt, i, a, old, new):
        if is_summed(a, old):
            sums[i] -= F(a) * F(old)
        else:
            assert cnt[i] > 0
            cnt[i] -= 1
        if is_summed(a, new):
            sums[i] += F(a) * F(new)
        else:
            cnt[i] += 1

    def update(self, column, old, new):
        lc = old[0] != new[0]
        uc = old[1] != new[1]
        if not lc and not uc:
            return
        for (i, _e, a) in self.lp.cols[column]:
            if a == 0:
                continue
            if (lc if a > 0 else uc):
                o, nw = (old[0], new[0]) if a > 0 else (old[1], new[1])
                self._replace(self.mins, self.minc, i, a, o, nw)
            if (uc if a > 0 else lc):
                o, nw = (old[1], new[1]) if a > 0 else (old[0], new[0])
                self._replace(self.maxs, self.maxc, i, a, o, nw)

    @staticmethod
    def _residual(a, b, total, counted):
        if a == 0:
            return None if counted > 0 else total
        if is_summed(a, b):
            return None if counted > 0 else total - F(a) * F(b)
        assert counted > 0
        return total if counted == 1 else None

    # whole row
    def min_below(self, i):
        return -INF if self.minc[i] > 0 else _round(self.mins[i], -1)

    def max_above(self, i):
        return INF if self.maxc[i] > 0 else _round(self.maxs[i], 1)

    def min_nearest(self, i):
        return -INF if self.minc[i] > 0 else _round(self.mins[i], 0)

    def max_nearest(self, i):
        return INF if self.maxc[i] > 0 else _round(self.maxs[i], 0)

    # without one entry (a = coefficient, lower/upper = that column's bounds as last given)
    def min_below_without(self, i, a, lower, upper):
        q = self._residual(a, lower if a > 0 else upper, self.mins[i], self.minc[i])
        return -INF if q is None else _round(q, -1)

    def max_above_without(self, i, a, lower, upper):
        q = self._residual(a, upper if a > 0 else lower, self.maxs[i], self.maxc[i])
        return INF if q is None else _round(q, 1)

    def exact_min(self, i):
        return None if self.minc[i] > 0 else self.mins[i]

    def exact_max(self, i):
        return None if self.maxc[i] > 0 else self.maxs[i]


def _dd_add(a, bound, negated, high, low, allowance):
    """RowActivity.add, line by line.  Returns (high, low, allowance)."""
    product = a * bound
    remainder = fma(a, bound, -product)
    if negated:
        product = -product
        remainder = -remainder
    s = high + product
    shifted = s - high
    error = (high - (s - shifted)) + (product - shifted)
    gathered = error + remainder
    tail = low + gathered
    gshift = gathered - error
    glost = (error - (gathered - gshift)) + (remainder - gshift)
    tshift = tail - low
    tlost = (low - (tail - tshift)) + (gathered - tshift)
    lost = abs(glost) + abs(tlost)
    if abs(product) < SMALLEST_EXACT_PRODUCT and a != 0 and bound != 0:
        lost += 5e-324
    if lost != 0:
        allowance = next_up(allowance + next_up(lost))
    total = s + tail
    moved = total - s
    low = (s - (total - moved)) + (tail - moved)
    high = total
    return high, low, allowance


class SwiftActivity:
    """Port of RowActivity.swift: per row and side a double-double (high, low), an error
    allowance and a count of counted contributions."""

    def __init__(self, lp, lower, upper):
        self.lp = lp
        m = lp.m
        self.minH, self.minL, self.minE, self.minc = [0.0] * m, [0.0] * m, [0.0] * m, [0] * m
        self.maxH, self.maxL, self.maxE, self.maxc = [0.0] * m, [0.0] * m, [0.0] * m, [0] * m
        for j in range(lp.n):
            for (i, _e, a) in lp.cols[j]:
                if a == 0:
                    continue
                bmin = lower[j] if a > 0 else upper[j]
                bmax = upper[j] if a > 0 else lower[j]
                if is_summed(a, bmin):
                    self.minH[i], self.minL[i], self.minE[i] = _dd_add(a, bmin, False, self.minH[i], self.minL[i], self.minE[i])
                else:
                    self.minc[i] += 1
                if is_summed(a, bmax):
                    self.maxH[i], self.maxL[i], self.maxE[i] = _dd_add(a, bmax, False, self.maxH[i], self.maxL[i], self.maxE[i])
                else:
                    self.maxc[i] += 1

    def copy(self):
        c = SwiftActivity.__new__(SwiftActivity)
        c.lp = self.lp
        for k in ("minH", "minL", "minE", "minc", "maxH", "maxL", "maxE", "maxc"):
            setattr(c, k, list(getattr(self, k)))
        return c

    def _replace(self, side, i, a, old, new):
        H, L, E, C = (self.minH, self.minL, self.minE, self.minc) if side == "min" else (self.maxH, self.maxL, self.maxE, self.maxc)
        if is_summed(a, old):
            H[i], L[i], E[i] = _dd_add(a, old, True, H[i], L[i], E[i])
        else:
            assert C[i] > 0
            C[i] -= 1
        if is_summed(a, new):
            H[i], L[i], E[i] = _dd_add(a, new, False, H[i], L[i], E[i])
        else:
            C[i] += 1

    def update(self, column, old, new):
        lc = old[0] != new[0]
        uc = old[1] != new[1]
        if not lc and not uc:
            return
        for (i, _e, a) in self.lp.cols[column]:
            if a == 0:
                continue
            if (lc if a > 0 else uc):
                self._replace("min", i, a, old[0] if a > 0 else old[1], new[0] if a > 0 else new[1])
            if (uc if a > 0 else lc):
                self._replace("max", i, a, old[1] if a > 0 else old[0], new[1] if a > 0 else new[0])

    @staticmethod
    def _parts(a, b, high, low, allowance, counted):
        if a == 0:
            return None if counted > 0 else (high, low, allowance)
        if is_summed(a, b):
            if counted > 0:
                return None
            return _dd_add(a, b, True, high, low, allowance)
        assert counted > 0
        return (high, low, allowance) if counted == 1 else None

    def min_below_without(self, i, a, lower, upper):
        p = self._parts(a, lower if a > 0 else upper, self.minH[i], self.minL[i], self.minE[i], self.minc[i])
        if p is None:
            return -INF
        h, l, e = p
        rounded = h if l >= 0 else next_down(h)
        if e == 0:
            return rounded
        lowered = next_down(rounded - e)
        return -INF if math.isnan(lowered) else lowered

    def max_above_without(self, i, a, lower, upper):
        p = self._parts(a, upper if a > 0 else lower, self.maxH[i], self.maxL[i], self.maxE[i], self.maxc[i])
        if p is None:
            return INF
        h, l, e = p
        rounded = h if l <= 0 else next_up(h)
        if e == 0:
            return rounded
        raised = next_up(rounded + e)
        return INF if math.isnan(raised) else raised

    def min_below(self, i):
        return self.min_below_without(i, 0.0, 0.0, 0.0)

    def max_above(self, i):
        return self.max_above_without(i, 0.0, 0.0, 0.0)

    def min_nearest(self, i):
        """RowActivity.minActivity(_:)."""
        return -INF if self.minc[i] > 0 else self.minH[i]

    def max_nearest(self, i):
        return INF if self.maxc[i] > 0 else self.maxH[i]

    def min_nearest_without(self, i, a, lower, upper):
        """RowActivity.minActivity(_:withoutEntry:...) (nearest)."""
        p = self._parts(a, lower if a > 0 else upper, self.minH[i], self.minL[i], self.minE[i], self.minc[i])
        return -INF if p is None else p[0]

    def max_nearest_without(self, i, a, lower, upper):
        p = self._parts(a, upper if a > 0 else lower, self.maxH[i], self.maxL[i], self.maxE[i], self.maxc[i])
        return INF if p is None else p[0]


# ------------------------------------------------------------------------------------------
# Queue
# ------------------------------------------------------------------------------------------

class RowQueue:
    """FIFO holding a row at most once (the ring of the Swift code behaves as this)."""

    def __init__(self, m):
        self.q = deque(range(m))
        self.flag = [True] * m

    def copy(self):
        c = RowQueue(0)
        c.q = deque(self.q)
        c.flag = list(self.flag)
        return c

    def enqueue(self, row):
        if self.flag[row]:
            return False
        self.q.append(row)
        self.flag[row] = True
        return True

    def dequeue(self):
        if not self.q:
            return None
        row = self.q.popleft()
        self.flag[row] = False
        return row

    @property
    def first(self):
        return self.q[0] if self.q else None

    @property
    def rows(self):
        return list(self.q)

    def __len__(self):
        return len(self.q)

    @property
    def is_empty(self):
        return not self.q


# ------------------------------------------------------------------------------------------
# Helpers of the rule
# ------------------------------------------------------------------------------------------

def rounded_inward(bound, lower_side, tolerance, limit=0.5):
    """`roundedInward`: ceil(bound - tol) / floor(bound + tol) (sum rounded to nearest),
    -0 -> +0, None when tol is negative, NaN, infinite (or >= limit), or the result infinite."""
    if not (tolerance >= 0 and math.isfinite(tolerance)):
        return None
    if limit is not None and tolerance >= limit:
        return None
    if lower_side:
        v = bound - tolerance
        r = float(math.ceil(v)) if math.isfinite(v) else v
    else:
        v = bound + tolerance
        r = float(math.floor(v)) if math.isfinite(v) else v
    if r == 0:
        return 0.0
    return r if math.isfinite(r) else None


def given_to_integer(bound, lower_side, tolerance, limit=0.5):
    """`givenToAnIntegerColumn`."""
    if not math.isfinite(bound):
        return bound
    r = rounded_inward(bound, lower_side, tolerance, limit)
    return bound if r is None else r


def accepted(new, old, rng, integer, lower_side, int_tol=1e-6, limit=0.5):
    """`accepted(new:old:range:integer:lowerSide:)`, unchanged from the current Swift code."""
    if not math.isfinite(new):
        return None
    cand = new
    if integer:
        r = rounded_inward(new, lower_side, int_tol, limit)
        if r is None:
            return None
        cand = r
    if old == (-INF if lower_side else INF):
        return cand
    improvement = cand - old if lower_side else old - cand
    if improvement > 0 and rng >= 0 and math.isfinite(rng) and improvement >= rng:
        return cand
    if integer:
        threshold = INTEGER_IMPROVEMENT * swift_max(1, abs(old))
    elif math.isfinite(rng):
        threshold = CONTINUOUS_IMPROVEMENT * swift_max(1, rng)
    else:
        threshold = ONE_SIDED_IMPROVEMENT * swift_max(1, abs(old))
    return cand if improvement > threshold else None


def crosses(lower, upper, integer, tau):
    """New crossing test (nearest doubles, as written in the brief)."""
    if lower == INF or upper == -INF:
        return True
    if integer:
        return lower > upper
    return lower - upper > (tau + R * abs(lower)) + (tau + R * abs(upper))


def row_unit(row):
    big = 0.0
    for (_j, a) in row:
        big = swift_max(big, abs(a))
    return swift_min(1, big) if big > 0 else 1.0


def sides_contradict(rl, ru, u, tau):
    """New sides test (nearest doubles, as written in the brief)."""
    return ru == -INF or rl == INF or rl - ru > 2 * tau * u + 2 * R * (abs(rl) + abs(ru))


# ------------------------------------------------------------------------------------------
# Helpers of the amended rule (DECISIONS-PRP-01-fix-pass.md)
# ------------------------------------------------------------------------------------------

def gamma_up(n):
    """D-A: gamma = (n + 3)*2^-53 / (1 - (n + 3)*2^-53), n = stored entries of the row, rounded
    up (exact rational, one rounding)."""
    q = Fraction(n + 3, 2 ** 53)
    return ru_(q / (1 - q))


def swift_ulp(x):
    """Swift's `Double.ulp`: NaN for an infinite or NaN value, leastNonzeroMagnitude for 0."""
    if not math.isfinite(x):
        return NAN
    return math.ulp(x)


def sides_contradict_amended(rl, ru, u, tau):
    """D-F: the brief's threshold plus 2*ulp(max(|rl|, |ru|)), nearest doubles, left to right."""
    if ru == -INF or rl == INF:
        return True
    threshold = 2 * tau * u + 2 * R * (abs(rl) + abs(ru)) + 2 * swift_ulp(swift_max(abs(rl), abs(ru)))
    return rl - ru > threshold


def crosses_amended(lower, upper, integer, tau):
    """D-G: a continuous column is crossed when
    `lower - (tau + R*abs(lower)) > upper + (tau + R*abs(upper))` in nearest doubles, in that
    order (IncumbentRule.admits' two column tests), or lower == +inf or upper == -inf.
    Integer columns: lower > upper (unchanged)."""
    if lower == INF or upper == -INF:
        return True
    if integer:
        return lower > upper
    return lower - (tau + R * abs(lower)) > upper + (tau + R * abs(upper))


def crosses_room0(lower, upper, integer, tau):
    """D-S (found by D1 as a candidate, decided 2026-12-04): D-G with each bound's room
    max(0, tau + R*abs(b)), i.e. `lower - room(lower) > upper + room(upper)`, room(b) = 0 when
    tau + R*abs(b) < 0, else tau + R*abs(b) (NaN stays NaN).  The same as D-G for tau >= 0; for
    tau < 0 a working bound that the rule does not measure (an implied bound, a caller's bound)
    is not shrunk by the negative room."""
    if lower == INF or upper == -INF:
        return True
    if integer:
        return lower > upper
    rl_ = tau + R * abs(lower)
    ru2 = tau + R * abs(upper)
    rl_ = 0.0 if rl_ < 0 else rl_        # a NaN room stays NaN (no crossing), as in D-G
    ru2 = 0.0 if ru2 < 0 else ru2
    return lower - rl_ > upper + ru2


def valid_integrality(t, limit=0.5):
    return t >= 0 and math.isfinite(t) and t < limit


def rule_rounded_integer_bound(bound, lower_side, tau, t, take_infinite=False):
    """D-B, the initializer's reading of a finite bound of an integer column, in the rule's own
    float order:  lower = ceil(Swift.min(l - (tau + R*abs(l)), l - t)),
                  upper = floor(Swift.max(u + (tau + R*abs(u)), u + t)),
    the second argument left out when t is not in [0, 0.5) or not finite; a result of 0 is +0;
    a result that is not finite keeps the bound as given.  Infinite / NaN bounds as given.
    take_infinite (D-P): a lower result of -inf and an upper result of +inf are taken; any
    other result that is not finite keeps the bound as given."""
    if not math.isfinite(bound):
        return bound
    if lower_side:
        first = bound - (tau + R * abs(bound))
        v = swift_min(first, bound - t) if valid_integrality(t) else first
        r = float(math.ceil(v)) if math.isfinite(v) else v
    else:
        first = bound + (tau + R * abs(bound))
        v = swift_max(first, bound + t) if valid_integrality(t) else first
        r = float(math.floor(v)) if math.isfinite(v) else v
    if take_infinite and r == (-INF if lower_side else INF):
        return r
    if not math.isfinite(r):
        return bound
    if r == 0:
        return 0.0
    return r


# ------------------------------------------------------------------------------------------
# The propagator
# ------------------------------------------------------------------------------------------

class Propagator:
    def __init__(self, lp, tolerances=None, activity="exact", requeue="literal", row_test="outward",
                 int_tol_limit=0.5, rule="brief", decisions=None, scope="entry", unit="else1",
                 overflow="no_bound", allowance="onepass", rounding="exact", crossing="rule"):
        self.lp = lp
        self.overflow = overflow
        self.tol = tolerances or Tolerances()
        self.tau = self.tol.primal_feasibility
        self.itol = self.tol.integrality
        self.ilim = int_tol_limit
        self.requeue = requeue
        self.row_test = row_test
        self.activity_kind = activity
        if decisions is None:
            decisions = {"amended": ALL_DECISIONS, "second": SECOND_DECISIONS}.get(rule, frozenset())
        decisions = frozenset(decisions)
        assert decisions <= KNOWN_DECISIONS, decisions
        if "L" in decisions:
            allowance = "running"
            decisions = decisions - {"L"}
        assert allowance in ("onepass", "running"), allowance
        assert rounding in ("exact", "swift"), rounding
        self.allowance = allowance
        self.rounding = rounding
        assert crossing in ("rule", "room0"), crossing
        self.crossing = crossing
        self.decisions = decisions
        self.rule = "amended" if self.decisions == ALL_DECISIONS else (
            "second" if self.decisions == SECOND_DECISIONS else (
                "brief" if not self.decisions else "D-" + "".join(sorted(self.decisions))))
        if rounding == "swift":
            self._add_up = lambda x, y: swift_sum(x, y, True)
            self._add_down = lambda x, y: swift_sum(x, y, False)
            self._sub_up = lambda x, y: swift_sum(x, -y, True)
            self._sub_down = lambda x, y: swift_sum(x, -y, False)
            self._mul_up = lambda x, y: swift_product(x, y, True)
            self._mul_down = lambda x, y: swift_product(x, y, False)
            self._div_up = lambda x, y: swift_quotient(x, y, True)
            self._div_down = lambda x, y: swift_quotient(x, y, False)
        else:
            self._add_up, self._add_down, self._sub_up, self._sub_down = add_up, add_down, sub_up, sub_down
            self._mul_up, self._mul_down, self._div_up, self._div_down = mul_up, mul_down, div_up, div_down
        self.scope = "entry" if "C" in self.decisions else scope
        self.unit_rule = "else1" if "D" in self.decisions else unit
        self.is_integer = list(lp.is_integer)
        lower = list(lp.xl)
        upper = list(lp.xu)
        take_infinite = "P" in self.decisions
        for j in range(lp.n):
            if self.is_integer[j]:
                if "B" in self.decisions:
                    lower[j] = rule_rounded_integer_bound(lower[j], True, self.tau, self.itol, take_infinite)
                    upper[j] = rule_rounded_integer_bound(upper[j], False, self.tau, self.itol, take_infinite)
                else:
                    lower[j] = given_to_integer(lower[j], True, self.itol, self.ilim)
                    upper[j] = given_to_integer(upper[j], False, self.itol, self.ilim)
        self.lower = lower
        self.upper = upper
        self.activity = (ExactActivity if activity == "exact" else SwiftActivity)(lp, lower, upper)
        self.queue = RowQueue(lp.m)
        self.work = 0
        self.units = [self._row_unit(r) for r in lp.rows]
        self.gammas = [gamma_up(len(r)) if "A" in self.decisions else 0.0 for r in lp.rows]
        self.contradicting_row = next(
            (i for i in range(lp.m) if self._sides_contradict(lp.rl[i], lp.ru[i], self.units[i])), None)
        self.crossed_columns = sum(1 for j in range(lp.n) if self._crossed(j))
        self.crossing_row = None
        self.trace = []          # (event, data) for diagnostics

    def _row_unit(self, row):
        if self.unit_rule == "literal":
            big = 0.0
            for (_j, a) in row:
                big = swift_max(big, abs(a))
            return swift_min(1, big)
        return row_unit(row)

    def _sides_contradict(self, rl, ru, u):
        if "F" in self.decisions:
            return sides_contradict_amended(rl, ru, u, self.tau)
        return sides_contradict(rl, ru, u, self.tau)

    def copy(self):
        c = Propagator.__new__(Propagator)
        c.__dict__.update(self.__dict__)
        c.lower = list(self.lower)
        c.upper = list(self.upper)
        c.activity = self.activity.copy()
        c.queue = self.queue.copy()
        c.trace = list(self.trace)
        return c

    def _crossed(self, j):
        if "S" in self.decisions or ("G" in self.decisions and self.crossing == "room0"):
            return crosses_room0(self.lower[j], self.upper[j], self.is_integer[j], self.tau)
        if "G" in self.decisions:
            return crosses_amended(self.lower[j], self.upper[j], self.is_integer[j], self.tau)
        return crosses(self.lower[j], self.upper[j], self.is_integer[j], self.tau)

    # -- allowance ----------------------------------------------------------------------
    def row_allowance(self, row, at_minimum, without=None):
        """E over the entries of `row` (entry index `without` left out), rounded up.
        scope="column": every entry of the column of entry `without` is left out (the literal
        PRP-01.4 reading before D-C).  With D-A the factors carry gamma_i.  With D-T and tau < 0
        the continuous entries add nothing to S (S = u_i)."""
        entries = self.lp.rows[row]
        u = self.units[row]
        s_cont = u
        s_mag = 0.0
        skip_column = entries[without][0] if (without is not None and self.scope == "column") else None
        nonfinite_coefficient_counts = "Q" in self.decisions
        continuous_room = self.continuous_room()
        for e, (j, a) in enumerate(entries):
            if e == without or a == 0 or j == skip_column:
                continue
            if nonfinite_coefficient_counts and not math.isfinite(a):
                return INF                           # D-Q: as Swift's AllowanceSums.term
            if (a > 0) == at_minimum:
                b = self.lower[j]
            else:
                b = self.upper[j]
            if not math.isfinite(b) or math.isnan(a):
                return INF
            if continuous_room and not self.is_integer[j]:
                s_cont = self._add_up(s_cont, abs(a))
            s_mag = self._add_up(s_mag, self._mul_up(abs(a), abs(b)))
        return self.assembled_allowance(row, s_cont, s_mag)

    def continuous_room(self):
        """Whether E's tau part counts sum|a| over the continuous entries: always, except with
        D-T at tau < 0 (then S = S' = u_i)."""
        return not ("T" in self.decisions and self.tau < 0)

    def allowance_factors(self, row):
        """(tau factor times tau, magnitude factor): ((1 + 3r + gamma_i)*tau, 3r + gamma_i) rounded
        up; with D-N and tau < 0 the first is (1 - 3r - gamma_i) rounded down, times tau, rounded
        up."""
        g = self.gammas[row]
        if "N" in self.decisions and self.tau < 0:
            c_tau = self._sub_down(ONE_MINUS_3R, g) if g else ONE_MINUS_3R
        else:
            c_tau = self._add_up(ONE_PLUS_3R, g) if g else ONE_PLUS_3R
        c_mag = self._add_up(THREE_R, g) if g else THREE_R
        return self._mul_up(c_tau, self.tau), c_mag

    def tau_part(self, tau_f, s_cont):
        """E's tau part, tauF*S rounded up; with D-U it is 0 at tau = +-0, whatever S (the exact
        tau*S is 0: S sums finite coefficients; only the double S can overflow to +inf, where the
        product would be 0*inf = NaN).  For S finite the product is +-0 and E is the same double
        with or without U (t2 >= +0, and -0 + t2 = t2)."""
        if "U" in self.decisions and self.tau == 0:
            return 0.0
        return self._mul_up(tau_f, s_cont)

    def assembled_allowance(self, row, s_cont, s_mag):
        """E from its two sums: tauF*s_cont + c_mag*s_mag (rounded up), plus (D-O)
        (n_i + 3)*2^-1074 added last, rounded up.  The tau part is tau_part() (D-U)."""
        tau_f, c_mag = self.allowance_factors(row)
        t1 = self.tau_part(tau_f, s_cont)
        t2 = self._mul_up(c_mag, s_mag)
        e = self._add_up(t1, t2)
        if "O" in self.decisions:
            e = self._add_up(e, (len(self.lp.rows[row]) + 3) * TINY)
        return e

    def widening(self, row):
        """The factor of |N| that widens an implied bound's numerator: 2r (brief), 2r + gamma_i
        (D-A), rounded up."""
        g = self.gammas[row]
        return self._add_up(TWO_R, g) if g else TWO_R

    # -- implied bounds -----------------------------------------------------------------
    def residuals(self, row, entry):
        j, a = self.lp.rows[row][entry]
        Lp = self.activity.min_below_without(row, a, self.lower[j], self.upper[j])
        Up = self.activity.max_above_without(row, a, self.lower[j], self.upper[j])
        return Lp, Up

    def implied_bounds(self, row, entry, detail=False):
        j, a = self.lp.rows[row][entry]
        if "Q" in self.decisions and not (math.isfinite(a) and a != 0):
            # D-Q: an entry whose coefficient is 0, NaN or infinite offers no bound.
            if detail:
                return dict(lower=-INF, upper=INF, Lp=None, Up=None, Emin=None, Emax=None, most=None, least=None)
            return -INF, INF
        Emin = self.row_allowance(row, True, entry)
        Emax = self.row_allowance(row, False, entry)
        return self.implied_with(row, entry, Emin, Emax, detail)

    def implied_with(self, row, entry, Emin, Emax, detail=False):
        """The implied bounds of one entry from the allowances E'min, E'max given."""
        j, a = self.lp.rows[row][entry]
        if "Q" in self.decisions and not (math.isfinite(a) and a != 0):
            if detail:
                return dict(lower=-INF, upper=INF, Lp=None, Up=None, Emin=Emin, Emax=Emax, most=None, least=None)
            return -INF, INF
        rl, ru = self.lp.rl[row], self.lp.ru[row]
        Lp, Up = self.residuals(row, entry)
        most = self._sub_up(self._add_up(ru, Emin), Lp)
        least = self._sub_down(self._sub_down(rl, Emax), Up)
        w = self.widening(row)
        if math.isfinite(most):
            most = self._add_up(most, self._mul_up(w, abs(most)))
        if math.isfinite(least):
            least = self._sub_down(least, self._mul_up(w, abs(least)))
        if a > 0:
            lo, up = self._div_down(least, a), self._div_up(most, a)
        else:
            lo, up = self._div_down(most, a), self._div_up(least, a)
        lo = lo if math.isfinite(lo) else -INF
        up = up if math.isfinite(up) else INF
        if self.overflow == "no_bound":
            # The current code's contract ("the quotient is too large for a double" gives no
            # bound): exact directed rounding returns +-MAXD for an overflowing quotient, which
            # newrule.py kept as a finite bound (overflow="keep" reproduces that).
            nl, nu = (_ieee_div(least, a), _ieee_div(most, a)) if a > 0 else (_ieee_div(most, a), _ieee_div(least, a))
            if math.isinf(nl):
                lo = -INF
            if math.isinf(nu):
                up = INF
        if detail:
            return dict(lower=lo, upper=up, Lp=Lp, Up=Up, Emin=Emin, Emax=Emax, most=most, least=least)
        return lo, up

    def plain_implied_bounds(self, row, entry):
        """The implied value without E and without widening (old code's value, exact residual
        rounded outward, difference rounded outward, quotient rounded outward)."""
        j, a = self.lp.rows[row][entry]
        Lp, Up = self.residuals(row, entry)
        most = sub_up(self.lp.ru[row], Lp)
        least = sub_down(self.lp.rl[row], Up)
        if a > 0:
            lo, up = div_down(least, a), div_up(most, a)
        else:
            lo, up = div_down(most, a), div_up(least, a)
        return (lo if math.isfinite(lo) else -INF), (up if math.isfinite(up) else INF)

    def accepted(self, new, old, rng, integer, lower_side):
        return accepted(new, old, rng, integer, lower_side, self.itol, self.ilim)

    def _offered(self, implied, plain, old, other, integer, lower_side):
        rng = other - old if lower_side else old - other
        taken = self.accepted(implied, old, rng, integer, lower_side)
        if taken is None:
            return None
        ref = implied if self.requeue == "literal" else plain
        inside = integer and (taken > ref if lower_side else taken < ref)
        return taken, inside

    # -- tighten ------------------------------------------------------------------------
    def tighten(self, row):
        if self.allowance == "running":
            return self._tighten_running(row)
        entries = self.lp.rows[row]
        self.work += len(entries)
        again = False
        for e, (j, a) in enumerate(entries):
            lo, up = self.implied_bounds(row, e)
            plo, pup = self.plain_implied_bounds(row, e) if self.requeue != "literal" else (lo, up)
            integer = self.is_integer[j]
            nl, nu = self.lower[j], self.upper[j]
            lm = um = False
            s = self._offered(lo, plo, nl, nu, integer, True)
            if s:
                nl, lm = s[0], True
                again = again or s[1]
            s = self._offered(up, pup, nu, nl, integer, False)
            if s:
                nu, um = s[0], True
                again = again or s[1]
            if um and not lm:
                s = self._offered(lo, plo, nl, nu, integer, True)
                if s:
                    nl = s[0]
                    again = again or s[1]
            if not lm and not um:
                continue
            self.trace.append(("set", row, j, (self.lower[j], self.upper[j]), (nl, nu), (lo, up)))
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

    def _tighten_running(self, row):
        """D-L: Propagation.swift's tighten(row:) at the first build, line for line: E' from
        running sums (RowActivity's residuals as `activity` gives them)."""
        entries = self.lp.rows[row]
        self.work += len(entries)
        if not entries:
            return
        sums = RunningSums(self, row)
        again = False
        for e, (j, a) in enumerate(entries):
            integer = self.is_integer[j]
            ol, ou = self.lower[j], self.upper[j]
            emin = sums.less(True, a, integer, ol, ou)
            emax = sums.less(False, a, integer, ol, ou)
            lo, up = self.implied_with(row, e, emin, emax)
            nl, nu = ol, ou
            lm = um = False
            s = self._offered(lo, lo, nl, nu, integer, True)
            if s:
                nl, lm = s[0], True
                again = again or s[1]
            s = self._offered(up, up, nu, nl, integer, False)
            if s:
                nu, um = s[0], True
                again = again or s[1]
            if um and not lm:
                s = self._offered(lo, lo, nl, nu, integer, True)
                if s:
                    nl = s[0]
                    again = again or s[1]
            if not lm and not um:
                continue
            self.trace.append(("set", row, j, (ol, ou), (nl, nu), (lo, up)))
            self._install(j, nl, nu)
            col = self.lp.cols[j]
            self.work += len(col)
            own = 0
            for (other, _e, aa) in col:
                if other == row:
                    own += 1
                    sums.replace(aa, (ol, ou), (nl, nu))
                else:
                    self.queue.enqueue(other)
            if own > 1:
                again = True
        if again:
            self.queue.enqueue(row)

    def _install(self, j, nl, nu):
        old = (self.lower[j], self.upper[j])
        was = self._crossed(j)
        self.lower[j], self.upper[j] = nl, nu
        self.activity.update(j, old, (nl, nu))
        now = self._crossed(j)
        if now != was:
            self.crossed_columns += 1 if now else -1

    def next_row(self):
        return self.queue.dequeue()

    # -- row test -----------------------------------------------------------------------
    def row_fails(self, row):
        if self.row_test == "outward":
            L = self.activity.min_below(row)
            U = self.activity.max_above(row)
        else:
            L = self.activity.min_nearest(row)
            U = self.activity.max_nearest(row)
        Emin = self.row_allowance(row, True, None)
        Emax = self.row_allowance(row, False, None)
        top = self._add_up(self.lp.ru[row], Emin)
        bottom = self._sub_down(self.lp.rl[row], Emax)
        return L > top or U < bottom

    def row_test_detail(self, row):
        return dict(min_below=self.activity.min_below(row), max_above=self.activity.max_above(row),
                    min_nearest=self.activity.min_nearest(row), max_nearest=self.activity.max_nearest(row),
                    Emin=self.row_allowance(row, True), Emax=self.row_allowance(row, False),
                    top=self._add_up(self.lp.ru[row], self.row_allowance(row, True)),
                    bottom=self._sub_down(self.lp.rl[row], self.row_allowance(row, False)))

    # -- propagate ----------------------------------------------------------------------
    def propagate(self, work_limit=10 ** 18):
        if self.contradicting_row is not None:
            return ("infeasible", self.contradicting_row)
        if self.crossed_columns > 0:
            return ("infeasible", self.crossing_row if self.crossing_row is not None else self._first_crossed_row())
        start = self.work
        while self.queue.first is not None:
            row = self.queue.first
            if self.work - start > work_limit:
                return "limit"
            if self.row_fails(row):
                return ("infeasible", row)
            self.queue.dequeue()
            self.tighten(row)
            if self.crossed_columns > 0:
                self.crossing_row = row
                return ("infeasible", row)
        return "consistent"

    def _first_crossed_row(self):
        for j in range(self.lp.n):
            if self._crossed(j):
                col = self.lp.cols[j]
                return col[0][0] if col else None
        return None

    # -- bounds from the caller ---------------------------------------------------------
    def set_bounds(self, column, lower, upper):
        integer = self.is_integer[column]
        ol, ou = self.lower[column], self.upper[column]
        nl, nu = ol, ou
        changed = False
        gl = given_to_integer(lower, True, self.itol, self.ilim) if integer else lower
        if gl > ol:
            nl = gl
            changed = True
        gu = given_to_integer(upper, False, self.itol, self.ilim) if integer else upper
        if gu < ou:
            nu = gu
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


def drained(lp, **kw):
    """The test helper `drained`: a new propagator with every row taken off the queue."""
    p = Propagator(lp, **kw)
    for _ in range(lp.m):
        p.next_row()
    return p


def is_at_fixed_point(p):
    """The test helper `isAtAFixedPoint`: one copy, every row tightened in turn, no bound
    changed and nothing queued."""
    again = p.copy()
    for row in range(p.lp.m):
        again.tighten(row)
        if again.lower != p.lower or again.upper != p.upper or len(again.queue) != 0:
            return False
    return True


class AmendedPropagator(Propagator):
    """The amended rule of DECISIONS-PRP-01-fix-pass.md: D-A, D-B, D-C, D-D, D-F, D-G."""

    def __init__(self, lp, tolerances=None, **kw):
        kw.setdefault("rule", "amended")
        super().__init__(lp, tolerances, **kw)


def amended_drained(lp, **kw):
    kw.setdefault("rule", "amended")
    return drained(lp, **kw)


def second_drained(lp, **kw):
    kw.setdefault("rule", "second")
    return drained(lp, **kw)


class RunningSums:
    """D-L: Propagation.swift's AllowanceSums at the first build (plus D-N's sign-aware factor,
    D-O's absolute term, D-T's S = S' = u_i at tau < 0, and D-U's tau part 0 at tau = +-0, when
    those decisions are on).  The sums are kept upward: a term put
    in is rounded up and added rounded up; a term taken out is rounded down and subtracted
    rounded up; a term that is not finite (coefficient or bound infinite or NaN, or an upward
    product that overflows) is counted instead of summed."""

    def __init__(self, p, row):
        self.p = p
        self.row = row
        self.tau_f, self.c_mag = p.allowance_factors(row)
        self.cont = p.units[row]
        self.continuous_room = p.continuous_room()   # False with D-T at tau < 0: cont stays u_i
        self.mag = {True: 0.0, False: 0.0}
        self.cnt = {True: 0, False: 0}
        for (j, a) in p.lp.rows[row]:
            if a == 0:
                continue
            if self.continuous_room and math.isfinite(a) and not p.is_integer[j]:
                self.cont = p._add_up(self.cont, abs(a))
            for side in (True, False):
                b = p.lower[j] if (a > 0) == side else p.upper[j]
                t = self.term(a, b, True)
                if t is None:
                    self.cnt[side] += 1
                else:
                    self.mag[side] = p._add_up(self.mag[side], t)

    def term(self, a, b, up):
        """AllowanceSums.term: abs(a*b) rounded up (or down), None when not finite."""
        if not (math.isfinite(a) and math.isfinite(b)):
            return None
        above = self.p._mul_up(abs(a), abs(b))
        if not math.isfinite(above):
            return None
        return above if up else self.p._mul_down(abs(a), abs(b))

    def replace(self, a, old, new):
        if a == 0:
            return
        for side in (True, False):
            o = old[0] if (a > 0) == side else old[1]
            n = new[0] if (a > 0) == side else new[1]
            if o == n:            # Swift `!=` (NaN != NaN moves)
                continue
            t = self.term(a, o, False)
            if t is None:
                self.cnt[side] -= 1
            else:
                self.mag[side] = self.p._sub_up(self.mag[side], t)
            t = self.term(a, n, True)
            if t is None:
                self.cnt[side] += 1
            else:
                self.mag[side] = self.p._add_up(self.mag[side], t)

    def _assembled(self, cont, mag, cnt):
        if cnt > 0:
            return INF
        p = self.p
        e = p._add_up(p.tau_part(self.tau_f, cont), p._mul_up(self.c_mag, mag))
        if "O" in p.decisions:
            e = p._add_up(e, (len(p.lp.rows[self.row]) + 3) * TINY)
        return e

    def whole(self, side):
        return self._assembled(self.cont, self.mag[side], self.cnt[side])

    def less(self, side, a, integer, lower, upper):
        mag, cnt, cont = self.mag[side], self.cnt[side], self.cont
        if a != 0:
            b = lower if (a > 0) == side else upper
            t = self.term(a, b, False)
            if t is None:
                cnt -= 1
            else:
                mag = self.p._sub_up(mag, t)
            if self.continuous_room and math.isfinite(a) and not integer:
                cont = self.p._sub_up(cont, abs(a))
        return self._assembled(cont, mag, cnt)
