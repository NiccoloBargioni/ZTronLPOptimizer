import os
"""Step 2: every instance of DECISIONS-PRP-01-fix-pass.md (R1-R6, H-A..H-G, K1-K5, the D-I
requeue instances): the admitted point and admits() of it, and what the current code (oldrule),
the brief's rule, the amended rule (Swift RowActivity port and exact activities) give; for K1-K5
the mutant (a behavior of the code after the fix, and where it applies of the current code).
Run: python3 -I instances.py      (writes instances.json and instances.out beside it)"""
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import itertools
import json
import math

from common import *  # noqa: F401,F403
import amended as A
from oldrule import OldPropagator, _crosses_by_rounding, _settled  # noqa: F401

HERE = os.path.dirname(os.path.abspath(__file__)) + "/"


class OldMutant(OldPropagator):
    """The current code with one behavior change: requeue_ne_lower (K3) only."""

    def __init__(self, lp, tolerances=None, mutant=None):
        self.mutant = mutant
        super().__init__(lp, tolerances)

    def _offered(self, implied, old, other, integer, lower_side, coef):
        r = super()._offered(implied, old, other, integer, lower_side, coef)
        if r is None or not integer:
            return r
        taken, inside = r
        if self.mutant == "requeue_ne_lower" and lower_side:
            inside = taken != implied
        if self.mutant == "requeue_ne_both":
            inside = taken != implied
        return taken, inside


def maker(rule):
    if rule == "old":
        return lambda lp, t=None: OldPropagator(lp, t)
    if rule == "old-nearest":
        return lambda lp, t=None: OldPropagator(lp, t)
    if rule.startswith("old-mutant:"):
        return lambda lp, t=None: OldMutant(lp, t, mutant=rule.split(":", 1)[1])
    if rule.startswith("mutant:"):
        return lambda lp, t=None: Mutant(lp, t, mutant=rule.split(":", 1)[1])
    if rule == "brief":
        return lambda lp, t=None: A.Propagator(lp, t, rule="brief", activity="swift")
    if rule == "brief-column-scope":
        return lambda lp, t=None: A.Propagator(lp, t, rule="brief", activity="swift", scope="column")
    if rule == "amended":
        return lambda lp, t=None: A.Propagator(lp, t, rule="amended", activity="swift")
    if rule == "amended-exact":
        return lambda lp, t=None: A.Propagator(lp, t, rule="amended", activity="exact")
    raise ValueError(rule)


def propagate(p, rule):
    if rule == "old-nearest":
        return p.propagate(nearest_row_test=True)
    return p.propagate()


def st(p, verdict=None):
    d = {}
    if verdict is not None:
        d["verdict"] = verdict if isinstance(verdict, str) else "infeasible(%s)" % (
            "nil" if verdict[1] is None else verdict[1])
    d["lower"] = list(p.lower)
    d["upper"] = list(p.upper)
    d["queue"] = p.queue.rows
    d["work"] = p.work
    return d


# --- scenarios -------------------------------------------------------------------------------
def sc_propagate(lp, t=None):
    def run(rule):
        p = maker(rule)(lp, t)
        return st(p, propagate(p, rule))
    return run


def sc_initial(lp, t=None):
    def run(rule):
        p = maker(rule)(lp, t)
        return st(p)
    return run


def sc_drained_tighten(lp, t=None, row=0, times=1):
    def run(rule):
        p = maker(rule)(lp, t)
        for _ in range(times):
            drain(p)               # the second tighten follows nextRow(), as the tests do
            p.tighten(row)
        return st(p)
    return run


def sc_ops_propagate(lp, ops, t=None, then_propagate=True):
    """ops: list of ("set", column, lower, upper) / ("fix", column, value)."""
    def run(rule):
        p = maker(rule)(lp, t)
        for op in ops:
            if op[0] == "set":
                p.set_bounds(op[1], op[2], op[3])
            else:
                p.fix(op[1], op[2])
        if not then_propagate:
            return st(p)
        return st(p, propagate(p, rule))
    return run


# --- admitted-point search (PRP-01.8's form) -----------------------------------------------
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
        else:
            for b in base:
                for d in (0, 1e-12, 1e-9, 2.5e-8, 5e-8, 7.5e-8, 1e-7, 1.25e-7, 1.5e-7, 2e-7, 1e-5, 2e-5, 3e-5, 1e-3):
                    vals.add(b + d)
                    vals.add(b - d)
                vals.add(next_up(b))
                vals.add(next_down(b))
        per.append(sorted(v for v in vals if math.isfinite(v)))
    return per


def promise_check(lp, result, extra=()):
    """result: a state dict (bounds after) with verdict; the caller's problem lp."""
    per = candidates(lp, extra)
    count = 1
    for v in per:
        count *= len(v)
    if count > 100000:
        return "skipped (%d points)" % count
    admitted = 0
    bad = []
    for pt in itertools.product(*per):
        pt = list(pt)
        if not admits(pt, lp):
            continue
        admitted += 1
        if result.get("verdict", "").startswith("infeasible"):
            bad.append(("infeasible but admitted", pt))
            continue
        for j in range(lp.n):
            lo, up = result["lower"][j], result["upper"][j]
            if lp.is_integer[j]:
                if not (lo <= pt[j] <= up):
                    bad.append(("integer outside", j, pt))
            elif pt[j] < lo - (TAU + R * abs(lo)) or pt[j] > up + (TAU + R * abs(up)):
                bad.append(("continuous outside", j, pt))
    if bad:
        return "VIOLATED %s (%d admitted of %d)" % (S(bad[:2]), admitted, count)
    return "kept (%d admitted of %d candidates)" % (admitted, count)


def point_kept(point, lp, result):
    if result.get("verdict", "").startswith("infeasible"):
        return False
    for j, v in enumerate(point):
        lo, up = result["lower"][j], result["upper"][j]
        if lp.is_integer[j]:
            if not (lo <= v <= up):
                return False
        elif v < lo - (TAU + R * abs(lo)) or v > up + (TAU + R * abs(up)):
            return False
    return True


RECORDS = []


def record(iid, description, lp, point, scenario, rules=("old", "brief", "amended", "amended-exact"),
           admit_lp=None, note="", extra_rules=(), search=True):
    alp = admit_lp or lp
    d = {"id": iid, "description": description, "note": note}
    if point is not None:
        ok, why = admits_detail(point, alp)
        d["point"] = point
        d["admits"] = ok
        d["admits_detail"] = why
    else:
        d["point"] = None
    d["results"] = {}
    for rule in tuple(rules) + tuple(extra_rules):
        res = scenario(rule)
        if point is not None and "lower" in res:
            res["point_kept"] = point_kept(point, alp, res)
        d["results"][rule] = res
    if search:
        d["promise_amended"] = promise_check(alp, d["results"]["amended"],
                                             extra=[(j, v) for j, v in enumerate(point)] if point else ())
        d["promise_old"] = promise_check(alp, d["results"]["old"],
                                         extra=[(j, v) for j, v in enumerate(point)] if point else ())
    RECORDS.append(d)
    return d


def P(matrix, rl, ru, xl, xu, integer=()):
    return Problem.dense(matrix, rl, ru, xl, xu, integer)


# ============================================================================================
# R1: the verdict depends on the order of the rows
# ============================================================================================
for kind, a, ru, integer in (("continuous", 1e-3, 3e-3 - 5e-8, ()), ("integer", 0.01, 0.029999985, (0,))):
    for order in ("AB", "BA"):
        if order == "AB":
            lp = P([[a], [1]], rl=[-inf, 3], ru=[ru, inf], xl=[0], xu=[10], integer=integer)
        else:
            lp = P([[1], [a]], rl=[3, -inf], ru=[inf, ru], xl=[0], xu=[10], integer=integer)
        record("R1-%s-%s" % (kind, order),
               "%s: A: %r*x <= %r, B: x >= 3, x %s in [0, 10], rows in order %s, propagate" % (
                   kind, a, ru, kind, "A, B" if order == "AB" else "B, A"),
               lp, None, sc_propagate(lp))

# ============================================================================================
# R2: sides that differ by tau to 2*tau*u
# ============================================================================================
for rl, pt in ((0.50000015, 0.500000075), (0.50000005, 0.500000025), (0.5000003, None)):
    lp = P([[1]], rl=[rl], ru=[0.5], xl=[0], xu=[1])
    record("R2-%r" % rl, "%r <= x <= 0.5, x continuous in [0, 1], propagate" % rl, lp,
           [pt] if pt else None, sc_propagate(lp))

# ============================================================================================
# R3: the column measure and the absolute tau of the row test
# ============================================================================================
lp = P([[1]], rl=[0], ru=[1e12], xl=[0.3 + 1.5e-7], xu=[0.3])
record("R3a", "x continuous given [0.3 + 1.5e-7, 0.3] (= [%r, 0.3]), row 0 <= x <= 1e12, propagate" % (0.3 + 1.5e-7),
       lp, [0.300000075], sc_propagate(lp))
lp = P([[1]], rl=[0], ru=[1e12], xl=[1e7 + 0.5], xu=[1e7])
record("R3b", "x continuous given [1e7 + 0.5, 1e7], row 0 <= x <= 1e12, propagate", lp, None, sc_propagate(lp))
lp = P([[1]], rl=[-inf], ru=[5e6 - 1.5e-7], xl=[5e6], xu=[5e6])
record("R3c", "x continuous given [5e6, 5e6], row x <= 5e6 - 1.5e-7 (= %r), propagate" % (5e6 - 1.5e-7),
       lp, [5e6], sc_propagate(lp))
lp = P([[1]], rl=[-inf], ru=[1], xl=[1 + 2e-7], xu=[2])
record("R3d", "x continuous in [1 + 2e-7, 2], row x <= 1, propagate", lp, [1.0000001], sc_propagate(lp))

# ============================================================================================
# R4: which bound a clamp keeps decides the verdict
# ============================================================================================
lpg = P([[1000]], rl=[-inf], ru=[300], xl=[0.3 + 5e-8], xu=[0.3])
record("R4-init", "1000*x <= 300, x continuous given [0.3 + 5e-8, 0.3], propagate", lpg, [0.3], sc_propagate(lpg))
lp01 = P([[1000]], rl=[-inf], ru=[300], xl=[0], xu=[1])
for name, ops in (("R4-setBounds-one-call", [("set", 0, 0.3 + 5e-8, 0.3)]),
                  ("R4-setBounds-upper-then-lower", [("set", 0, -inf, 0.3), ("set", 0, 0.3 + 5e-8, inf)]),
                  ("R4-setBounds-lower-then-upper", [("set", 0, 0.3 + 5e-8, inf), ("set", 0, -inf, 0.3)])):
    record(name, "1000*x <= 300, x continuous in [0, 1], %s, propagate" % (
        "; ".join("setBounds(0, %r, %r)" % (o[2], o[3]) for o in ops)), lp01, [0.3],
        sc_ops_propagate(lp01, ops), admit_lp=lpg)

# ============================================================================================
# R5: the clamps exclude admitted points / keep rejected ones
# ============================================================================================
lp = P([[1]], rl=[-inf], ru=[-1e-12], xl=[0], xu=[1])
record("R5a", "x <= -1e-12, x continuous in [0, 1], propagate", lp, [5e-8], sc_propagate(lp))
lp = P([[1]], rl=[0.05], ru=[1], xl=[0], xu=[100])
record("R5b", "0.05 <= x <= 1, x continuous in [0, 100], propagate", lp, [1 + 5e-8], sc_propagate(lp))
lp = P([[0.01]], rl=[-inf], ru=[0.029999985], xl=[3], xu=[10], integer=[0])
record("R5c-propagate", "0.01*x <= 0.029999985, x integer in [3, 10], propagate", lp, None, sc_propagate(lp))
record("R5c-tighten", "0.01*x <= 0.029999985, x integer in [3, 10], drained, tighten(0)", lp, None,
       sc_drained_tighten(lp), search=False)
lp = P([[1]], rl=[-inf], ru=[2e7 - 1], xl=[2e7], xu=[2e7], integer=[0])
record("R5d-tighten", "x integer given [2e7, 2e7], x <= 2e7 - 1, drained, tighten(0)", lp, None,
       sc_drained_tighten(lp), search=False)
record("R5d-propagate", "x integer given [2e7, 2e7], x <= 2e7 - 1, propagate", lp, None, sc_propagate(lp))

# ============================================================================================
# R6: integrality tolerance of 0.5 or more
# ============================================================================================
t15 = tol(1e-7, 1.5)
lp = P([[1]], rl=[-inf], ru=[100], xl=[0.2], xu=[3.2], integer=[0])
record("R6a-init", "x integer given [0.2, 3.2], integrality 1.5, row x <= 100, new propagator (bounds), then propagate",
       lp, [1.0], sc_propagate(lp, t15), search=False)
lp10 = P([[1]], rl=[-inf], ru=[100], xl=[-10], xu=[10], integer=[0])
record("R6b-setBounds", "x integer in [-10, 10], integrality 1.5, row x <= 100, setBounds(0, 0.2, 3.2), no propagate",
       lp10, [1.0], sc_ops_propagate(lp10, [("set", 0, 0.2, 3.2)], t15, then_propagate=False),
       admit_lp=P([[1]], rl=[-inf], ru=[100], xl=[0.2], xu=[3.2], integer=[0]), search=False)
lpa = P([[1]], rl=[-inf], ru=[3.2], xl=[0], xu=[10], integer=[0])
record("R6c-accepted", "x integer in [0, 10], integrality 1.5, row x <= 3.2, drained, tighten(0)", lpa, [3.0],
       sc_drained_tighten(lpa, t15), search=False)

# ============================================================================================
# H-B, H-C, H-F, H-G
# ============================================================================================
lp = Problem(1, [], [], [], [1e6 + 1.5e-6], [1e6 + 0.5], [0])
record("H-B1", "y integer given [1e6 + 1.5e-6, 1e6 + 0.5], no rows, propagate", lp, [1e6], sc_propagate(lp))
lp = Problem(1, [], [], [], [3.00000005], [10], [0])
record("H-B2", "y integer given [3.00000005, 10], integrality 0, no rows, propagate", lp, [3.0],
       sc_propagate(lp, tol(1e-7, 0.0)))
b = 450347580818.0
aHB = 0.30518417179607166
ruHB = 137438953471.69539
lpHB = P([[aHB, 0.1]], rl=[-inf], ru=[ruHB], xl=[b, 0], xu=[b + 10, 1], integer=[0, 1])
record("H-B3", "%r*x + 0.1*y <= %r, x integer in [b, b + 10], b = %r, y integer in [0, 1], propagate" % (aHB, ruHB, b),
       lpHB, [b - 1, 0.0], sc_propagate(lpHB))
lp = Problem(1, [[(0, 1.0), (0, 5.0)]], [-inf], [5.9999993], [1], [10])
record("H-C", "1*x + 5*x <= 5.9999993 (two stored entries of column 0), x continuous in [1, 10], propagate",
       lp, [0.9999999], sc_propagate(lp), extra_rules=("brief-column-scope",))
rlF, ruF = 0.5000000505022205, 0.4999999504977796
lp = P([[0.5, -0.25]], rl=[rlF], ru=[ruF], xl=[-1.499999999, -3], xu=[inf, -2], integer=[1])
record("H-F", "%r <= 0.5*x1 - 0.25*x2 <= %r, x1 continuous in [-1.499999999, inf), x2 integer in [-3, -2], propagate"
       % (rlF, ruF), lp, [-0.499999999, -3.0], sc_propagate(lp))
lp = P([[1]], rl=[0], ru=[1e12], xl=[0.3], xu=[0.2999997999986677])
record("H-G", "x continuous given [0.3, 0.2999997999986677], row 0 <= x <= 1e12, propagate", lp,
       [0.29999989999933385], sc_propagate(lp))

# ============================================================================================
# K1-K5 (mutant killers) and the D-I requeue instances
# ============================================================================================
for rl, pt in ((1e7 + 5e-5, None), (1e7 + 3e-5, [1e7 + 1.5e-5])):
    lp = P([[1]], rl=[rl], ru=[1e7], xl=[1e7 - 1], xu=[1e7 + 1])
    record("K1-%r" % rl, "%r <= x <= 1e7, x continuous in [1e7 - 1, 1e7 + 1], propagate" % rl, lp, pt,
           sc_propagate(lp), extra_rules=("mutant:sides_no_r", "mutant:sides_no_ulp"))

lpE = P([[1]], rl=[-inf], ru=[5e6], xl=[5e6], xu=[5e6])
E_K2 = A.Propagator(lpE, rule="amended", activity="swift").row_allowance(0, True)
E_K2_brief = A.Propagator(lpE, rule="brief", activity="swift").row_allowance(0, True)
for f in (0.99, 1.01):
    ru = 5e6 - f * E_K2
    lp = P([[1]], rl=[-inf], ru=[ru], xl=[5e6], xu=[5e6])
    record("K2-%r" % f, "x continuous given [5e6, 5e6], x <= 5e6 - %r*E = %r (E = %r), propagate" % (f, ru, E_K2), lp,
           [5e6] if admits([5e6], lp) else None, sc_propagate(lp),
           extra_rules=("mutant:rowtest_tau", "mutant:rowtest_2E", "mutant:rowtest_halfE", "mutant:E_no_gamma",
                        "mutant:E_no_cont"))

for rl, ru, name in ((3.0000005, inf, "x >= 3.0000005"), (-inf, 2.9999995, "x <= 2.9999995"),
                     (3.0000001, inf, "x >= 3.0000001"), (-inf, 2.9999999, "x <= 2.9999999")):
    lp = P([[1]], rl=[rl], ru=[ru], xl=[0], xu=[10], integer=[0])
    pt = [3.0]
    record("D-I %s" % name, "%s, x integer in [0, 10], drained, one tighten(0)" % name, lp, pt,
           sc_drained_tighten(lp), search=False,
           extra_rules=("mutant:requeue_ne_lower", "mutant:requeue_ne_both", "old-mutant:requeue_ne_lower",
                        "old-mutant:requeue_ne_both"))
    record("D-I %s (second tighten)" % name, "%s, x integer in [0, 10], drained, tighten(0) twice" % name, lp, pt,
           sc_drained_tighten(lp, times=2), search=False)

lp = Problem.one_row([0.0], -inf, -5e-8, [0], [1])
record("K4", "0*x <= -5e-8 (one stored 0), x continuous in [0, 1], propagate", lp, [0.5], sc_propagate(lp),
       extra_rules=("mutant:unit_literal",))

lpK5 = P([[1e-12, 1e-12]], rl=[-inf], ru=[8e-12], xl=[-9e26, 8], xu=[0, 8], integer=[0, 1])
record("K5-i", "1e-12*x + 1e-12*y <= 8e-12, x integer in [-9e26, 0], y integer in [8, 8], fix(x, 0), propagate",
       lpK5, [0.0, 8.0], sc_ops_propagate(lpK5, [("fix", 0, 0.0)]),
       admit_lp=P([[1e-12, 1e-12]], rl=[-inf], ru=[8e-12], xl=[0, 8], xu=[0, 8], integer=[0, 1]),
       extra_rules=("mutant:nearest_rowtest", "old-nearest"), search=False)
t0 = tol(0.0, 1e-6)
lpK5b = P([[0.6063151133477824, 1]], rl=[-inf], ru=[4e-9], xl=[-1644299513976797, 4e-9], xu=[0, 4e-9])


def sc_k5b(rule):
    p = maker(rule)(lpK5b, t0)
    p.fix(0, 0.0)
    return st(p, propagate(p, rule))


def admits_tau0(point, lp):
    return admits_detail(point, lp, 0.0)


d = record("K5-ii", "tau = 0: 0.6063151133477824*y + z <= 4e-9, y continuous in [-1644299513976797, 0], "
           "z continuous fixed at 4e-9, fix(y, 0), propagate", lpK5b, None, sc_k5b,
           extra_rules=("mutant:nearest_rowtest", "old-nearest"), search=False)
lpK5b0 = P([[0.6063151133477824, 1]], rl=[-inf], ru=[4e-9], xl=[0, 4e-9], xu=[0, 4e-9])
ok, why = admits_detail([0.0, 4e-9], lpK5b0, 0.0)
d["point"] = [0.0, 4e-9]
d["admits"] = ok
d["admits_detail"] = why + " (tau = 0)"

# ============================================================================================
# H-A: bound form (m = 24000) and row-test form (m = 41000), by entry 0 and entry 1 (the other
# entries are identical to entry 1: same column bounds, coefficient and summation sequence)
# ============================================================================================


def ha_bound(m):
    rows = [[(0, 1.0)] + [(j, 0.0625) for j in range(1, m + 1)]]
    lp = Problem(m + 1, rows, [-inf], [2.0 ** 49 - 1250], [0] + [1] * m, [2.0 ** 50] + [2] * m, list(range(m + 1)))
    point = [2.0 ** 49] + [1.0] * m
    ok, why = admits_detail(point, lp)
    d = {"id": "H-A-bound", "description": "x0 + 0.0625*(x1 + ... + x%d) <= 2^49 - 1250, x0 integer in [0, 2^50], "
         "x_j integer in [1, 2], propagate (entries 1..m identical; computed by entry 0 and entry 1)" % m,
         "point": "(2^49, 1, ..., 1)", "admits": ok, "admits_detail": why, "results": {}, "note": ""}
    # old code: cheap, run in full
    p = OldPropagator(lp)
    v = p.propagate()
    r = st(p, v)
    r["lower"], r["upper"] = r["lower"][:2] + ["..."], r["upper"][:2] + ["..."]
    r["implied_upper_x0"] = OldPropagator(lp).implied_bounds(0, 0)[1]
    r["point_kept"] = not v != "consistent" and p.upper[0] >= 2.0 ** 49
    d["results"]["old"] = r
    for rule in ("brief", "amended", "amended-exact"):
        q = maker(rule)(lp)
        assert not q.row_fails(0)
        det = q.implied_bounds(0, 0, detail=True)
        up0 = det["upper"]
        lo1, up1 = q.implied_bounds(0, 1)
        taken0 = q._offered(det["lower"], det["lower"], q.lower[0], q.upper[0], True, True)
        taken0u = q._offered(up0, up0, q.upper[0], q.lower[0], True, False)
        s1u = q._offered(up1, up1, q.upper[1], q.lower[1], True, False)
        s1l = q._offered(lo1, lo1, q.lower[1], q.upper[1], True, True)
        new_up0 = taken0u[0] if taken0u else q.upper[0]
        requeue = bool(taken0u and taken0u[1])
        work = (m + 1) + (1 if taken0u else 0)
        queue = [0] if requeue else []
        if requeue:
            work += m + 1          # second tighten: entry 0 implied unchanged (x0's upper is not in L'), nothing taken
        r = {"verdict": "consistent", "lower": [0.0, 1.0, "..."], "upper": [new_up0, 2.0, "..."], "queue": [],
             "work": work, "implied_upper_x0": up0, "implied_upper_x0_minus_2^49": up0 - 2.0 ** 49,
             "Emin_without_x0": det["Emin"], "Lp": det["Lp"], "entry1_implied": [lo1, up1],
             "entry1_taken": [s1l, s1u], "queue_after_first_tighten": queue,
             "point_kept": new_up0 >= 2.0 ** 49}
        d["results"][rule] = r
    RECORDS.append(d)


def ha_rowtest(m):
    ru = float.fromhex("0x1.fffffffffb1e0p+39")
    rows = [[(0, 2.0 ** 40)] + [(j, 2.0 ** -13) for j in range(1, m + 1)]]
    lp = Problem(m + 1, rows, [-inf], [ru], [1] * (m + 1), [2] * (m + 1), list(range(m + 1)))
    point = [1.0] * (m + 1)
    ok, why = admits_detail(point, lp)
    d = {"id": "H-A-rowtest", "description": "2^40*x0 + 2^-13*(x1 + ... + x%d) <= 0x1.fffffffffb1e0p+39 (= %r = 2^40 %+r), "
         "every column integer in [1, 2], propagate" % (m, ru, ru - 2.0 ** 40),
         "point": "(1, ..., 1)", "admits": ok, "admits_detail": why, "results": {}, "note": ""}
    p = OldPropagator(lp)
    v = p.propagate()
    r = st(p, v)
    r["lower"], r["upper"] = r["lower"][:2] + ["..."], r["upper"][:2] + ["..."]
    r["min_below"] = p.activity.min_below(0)
    r["ru_plus_tau"] = ru + 1e-7
    d["results"]["old"] = r
    for rule in ("brief", "amended", "amended-exact"):
        q = maker(rule)(lp)
        det = q.row_test_detail(0)
        fails = q.row_fails(0)
        r = {"min_below": det["min_below"], "min_below_minus_2^40": det["min_below"] - 2.0 ** 40, "Emin": det["Emin"],
             "top": det["top"], "top_minus_2^40": det["top"] - 2.0 ** 40, "row_test_fails": fails}
        if fails:
            r.update({"verdict": "infeasible(0)", "lower": [1.0, 1.0, "..."], "upper": [2.0, 2.0, "..."],
                      "queue": [0], "work": 0})
        else:
            dd = q.implied_bounds(0, 0, detail=True)
            lo1, up1 = q.implied_bounds(0, 1)
            t0u = q._offered(dd["upper"], dd["upper"], q.upper[0], q.lower[0], True, False)
            t1u = q._offered(up1, up1, q.upper[1], q.lower[1], True, False)
            new_up0 = t0u[0] if t0u else 2.0
            requeue = bool(t0u and t0u[1])
            work = (m + 1) + (1 if t0u else 0) + ((m + 1) if requeue else 0)
            # after x0's upper falls to 1 the maximum activity changes; rl = -inf so no lower bound, and the
            # minimum (lower bounds) is unchanged: the second tighten takes nothing; the row test before it
            # reads the same minimum
            r.update({"verdict": "consistent", "lower": [1.0, 1.0, "..."], "upper": [new_up0, 2.0, "..."],
                      "queue": [], "work": work, "implied_upper_x0": dd["upper"], "entry1_implied_upper": up1,
                      "entry1_taken": t1u, "queue_after_first_tighten": [0] if requeue else []})
        r["point_kept"] = (not fails) and r["upper"][0] >= 1.0
        d["results"][rule] = r
    RECORDS.append(d)


ha_bound(24000)
ha_rowtest(41000)

# --------------------------------------------------------------------------------------------
json.dump(RECORDS, open(HERE + "instances.json", "w"), indent=1, default=repr)
with open(HERE + "instances.out", "w") as f:
    for d in RECORDS:
        f.write("%s | %s\n" % (d["id"], d["description"]))
        if d.get("point") is not None:
            f.write("    point %s admits %s (%s)\n" % (S(d["point"]) if not isinstance(d["point"], str) else d["point"],
                                                     d.get("admits"), d.get("admits_detail")))
        else:
            f.write("    point: none given\n")
        for rule, res in d["results"].items():
            f.write("    %-28s %s\n" % (rule, S(res)))
        for k in ("promise_amended", "promise_old"):
            if k in d:
                f.write("    %s: %s\n" % (k, d[k]))
print(open(HERE + "instances.out").read())
print("E_K2 amended %r, brief %r" % (E_K2, E_K2_brief))
