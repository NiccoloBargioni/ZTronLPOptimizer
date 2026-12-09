import os
"""Shared helpers for the B-proto scripts: rule factories, mutants (as behaviors of the code after
the fix), state summaries, and a candidate search for admitted points."""
import itertools
import math
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import amended as A  # noqa: E402
from amended import (Problem, Tolerances, INF, R, admits, admits_detail, next_up, next_down,  # noqa: E402,F401
                     add_up, sub_down, mul_up, swift_max, swift_min, swift_ulp, ONE_PLUS_3R, THREE_R)
from oldrule import OldPropagator  # noqa: E402

inf = INF
nan = math.nan
MAX = 10 ** 18
TAU = 1e-7


def S(v):
    if isinstance(v, float):
        return repr(v)
    if isinstance(v, (list, tuple)):
        return "[" + ", ".join(S(x) for x in v) + "]"
    if isinstance(v, dict):
        return "{" + ", ".join("%s: %s" % (k, S(x)) for k, x in v.items()) + "}"
    return str(v)


# ------------------------------------------------------------------------------------------
# Mutants of the code AFTER the fix, as behaviors
# ------------------------------------------------------------------------------------------

class Mutant(A.Propagator):
    """rule="amended" plus one behavior change, named by `mutant`:
      sides_no_r        sides threshold without the 2r*(|rl| + |ru|) term            (K1)
      sides_no_ulp      sides threshold without the 2*ulp term                         (D-F)
      rowtest_tau       row test against ru + tau / rl - tau (the old absolute tau)  (K2)
      rowtest_2E        row test against ru + 2E                                      (K2)
      rowtest_halfE     row test against ru + E/2                                     (K2)
      E_no_gamma        E and the widening without gamma_i (the brief's D-A-less E)   (K2, H-A)
      E_no_cont         E without the tau*(u_i + sum|a| over continuous) term         (K2)
      requeue_ne_lower  lower side's "rounded inside" test is `taken != implied`      (K3)
      requeue_ne_both   both sides' test is `taken != implied`                        (K3)
      unit_literal      u_i = min(1, largest |a|) with no "else 1"                    (K4)
      nearest_rowtest   row test reads the nearest activities (minActivity)           (K5)
    """

    def __init__(self, lp, tolerances=None, mutant=None, **kw):
        self.mutant = mutant
        kw.setdefault("rule", "amended")
        kw.setdefault("activity", "swift")
        if mutant == "unit_literal":
            kw["decisions"] = A.ALL_DECISIONS - {"D"}
            kw["unit"] = "literal"
        if mutant == "nearest_rowtest":
            kw["row_test"] = "nearest"
        super().__init__(lp, tolerances, **kw)
        if mutant == "E_no_gamma":
            self.gammas = [0.0] * lp.m

    def _sides_contradict(self, rl, ru, u):
        if self.mutant == "sides_no_r":
            return ru == -INF or rl == INF or rl - ru > 2 * self.tau * u + 2 * swift_ulp(swift_max(abs(rl), abs(ru)))
        if self.mutant == "sides_no_ulp":
            return A.sides_contradict(rl, ru, u, self.tau)
        return super()._sides_contradict(rl, ru, u)

    def row_allowance(self, row, at_minimum, without=None):
        if self.mutant == "E_no_cont":
            tau = self.tau
            self.tau = 0.0
            try:
                return super().row_allowance(row, at_minimum, without)
            finally:
                self.tau = tau
        return super().row_allowance(row, at_minimum, without)

    def row_fails(self, row):
        if self.mutant in ("rowtest_tau", "rowtest_2E", "rowtest_halfE"):
            L = self.activity.min_below(row)
            U = self.activity.max_above(row)
            if self.mutant == "rowtest_tau":
                Emin = Emax = self.tau
            else:
                f = 2.0 if self.mutant == "rowtest_2E" else 0.5
                Emin = f * self.row_allowance(row, True, None)
                Emax = f * self.row_allowance(row, False, None)
            return L > add_up(self.lp.ru[row], Emin) or U < sub_down(self.lp.rl[row], Emax)
        return super().row_fails(row)

    def _offered(self, implied, plain, old, other, integer, lower_side):
        r = super()._offered(implied, plain, old, other, integer, lower_side)
        if r is None:
            return None
        taken, inside = r
        if self.mutant == "requeue_ne_lower" and lower_side and integer:
            inside = taken != implied
        if self.mutant == "requeue_ne_both" and integer:
            inside = taken != implied
        return taken, inside


def factory(rule, activity="swift", mutant=None):
    """rule: old | brief | amended | amended-exact | brief-exact | mutant:<name>."""
    def make(lp, tol=None):
        if rule == "old":
            return OldPropagator(lp, tol)
        if rule.startswith("mutant:"):
            return Mutant(lp, tol, mutant=rule.split(":", 1)[1], activity=activity)
        base, _, act = rule.partition("-")
        return A.Propagator(lp, tol, activity=act or activity, rule=base)
    return make


RULES = ["old", "brief", "amended", "amended-exact"]


def state(p, verdict=None):
    d = {}
    if verdict is not None:
        d["verdict"] = verdict
    d["lower"] = list(p.lower)
    d["upper"] = list(p.upper)
    d["queue"] = p.queue.rows
    d["work"] = p.work
    return d


def drain(p):
    while p.next_row() is not None:
        pass
    return p


def fmt(d):
    return S(d)


def tol(primal=1e-7, integrality=1e-6):
    return Tolerances(primal, integrality)


def with_bounds(lp, xl, xu):
    return Problem(lp.n, lp.rows, lp.rl, lp.ru, xl, xu, lp.integer)


def inside(point, p):
    """Whether `point` lies within the working bounds of propagator p in PRP-01.8's sense:
    integer coordinates inside, continuous within tau + r*|bound|."""
    for j, v in enumerate(point):
        lo, up = p.lower[j], p.upper[j]
        if p.is_integer[j]:
            if not (v >= lo and v <= up):
                return False
        else:
            if math.isfinite(lo) and v < lo - (p.tau + R * abs(lo)):
                return False
            if math.isfinite(up) and v > up + (p.tau + R * abs(up)):
                return False
    return True


def strictly_inside(point, p):
    return all((v >= p.lower[j] and v <= p.upper[j]) for j, v in enumerate(point))
