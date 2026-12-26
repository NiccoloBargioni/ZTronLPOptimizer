"""The verdict of one run of the runner against the reference: one module for run-panel.py,
compare.py and sweep.py (specification v0.2 §13.4, row DEF-04.7).

`verdict(record, reference, checker)` gives (cell text, category) by the rules of BEN-01.6, the
ones the first sweep's tables.py had:
  ✓  `optimal` within 1e-4 relative or 1e-6 absolute of a proven optimum; `infeasible` or
     `unbounded` where the reference says so; for an LP engine on an integer model, a relaxation
     value no worse than the reference's (marked "bound").
  ✗  a contradiction: a wrong optimum, an incumbent better than the proven optimum, a wrong
     infeasible or unbounded claim, a point claimed on a model the reference proves infeasible
     (not by an LP engine on an integer model: its relaxation may have points) or an optimum on
     one it proves unbounded, or a returned point that is not a point of the model, or not one of
     the record's objective, under a claim (`optimal` or `feasible`; marked "point").
  ⏱  stopped by the limit with a point no better than the optimum.
  —  no answer (no point, `noSolution`, unsupported model, error, killed).
  ≈ / ↑  `optimal` against a best-known value: equal, or better (a claim to check); ?  no
     value in the reference, or a claim whose point nobody checked, or that came with none, or a
     conflict with the reference (the cell says so, category `conflict`; see below).
Categories: ok, wrong, stopped, noanswer, claim, conflict, unchecked, missing.

An LP engine on an integer model answers for its relaxation, and is judged by what that says about
the model. `infeasible`: every point of the model is one of the relaxation, so the model has none
either, ✓ or ✗ like the answer of a search. `unbounded` and `infeasibleOrUnbounded`: the model is
infeasible or unbounded, for a point of the model and a ray of the relaxation make it unbounded
(verification/lean/UnboundedInteger.lean, `mi_unbounded_of_point_and_ray`). So: ✗ against a proven
optimum; ✓ where the reference says unbounded; ↑ beside a best-known value, whose point leaves only
"unbounded", better than every value (a claim to check); and ? on a model the reference proves
infeasible, whose relaxation may have an optimum, or a ray (`u4b_infeasible` there).
`optimal`: the value of the reference, proven or best known, is that of a point of the model, which
is one of the relaxation too, so the optimum of the relaxation is no worse. Where it is, by more than
the tolerance of the ✓, the answer or the reference is not exact, and the two values do not say
which: a conflict, neither ✓ nor ✗, for somebody to look at. The sweeps have one of each kind. On
supportcase35 the engine is wrong: the relaxation is unbounded. On shiftreg5-1 the reference is not
exact: every point of the relaxation is worth at least 520.839888, the reference's 520.256236.

Whether the returned point is a point of the model is taken from `checker`: the answer of
check_solution.py on the point's file and the model, as `check` returns it and as a record
carries it in its `checker` field. The point is refused when the answer has a reason (`bound`,
`row`, `integrality`, `objective`, `unknown name`, `missing column`) or does not accept it, and
when its `objective`, the exact value of the point, is more than 1e-6 * max(1, |v|) from the
objective v of the record, whatever the header of the point's file says or lacks. `integrality`
is not counted for an LP engine, whose point is a point of the relaxation. Without an answer
(`judge` says which case it is):
  - `checker` is None: the checker was never asked (a run without a folder of points, or from
    before there was a checker). The runner's own measures decide: bounds, rows and integrality
    (not for an LP engine) within 1e-5.
  - `unread` is `model`: the checker does not read this model (a section such as INDICATORS).
    The runner's own measures decide in the same way, and the cell says "(model not read)".
  - anything else: the point's file is gone or cannot be read, the runner could not write it, or
    the checker crashed, did not end in time or could not open the model. Nobody checked the
    point: a ✗ and a conflict stay what they are, every other cell becomes `?`, category
    `unchecked`, and the cell says "(point not checked)". The runner's own measures alone never
    make a ✓ here.
A record that says `optimal` or `feasible` and returned no point (no `violationRows`, which the
runner writes with every point) is treated like that last case, and the cell says "(no point)": its
objective alone is no ✓.

`check(model, point)` runs check_solution.py as a process of its own (`python3 -I`), so nothing
of the checker is loaded here, and returns its JSON line as a dict (numbers as floats), or
`{"error": ..., "exit": ...}` when it gave none. `checked(record, model, points)` is the record
with that answer as `checker`, for a record that returned a point.
"""
import collections, json, os, re, subprocess, sys
from fractions import Fraction

HERE = os.path.dirname(os.path.abspath(__file__))
CHECKER = os.path.join(HERE, "check_solution.py")
CHECK_TIMEOUT = 900  # seconds for one run of the checker
POINT_TOLERANCE = 1e-5  # the runner's own measures, where the checker gave no answer
# The checker's own limit between a point's objective and the reported one, relative to
# max(1, |reported|), and a billionth of it for the rounding of the two doubles compared here.
OBJECTIVE_TOLERANCE = Fraction(1, 10 ** 6) * (1 + Fraction(1, 10 ** 9))
# How check_solution.py begins its line on stderr when it did not read a file.
UNREAD = re.compile(r"check_solution: (cannot open )?the (model|point) ")
CONFLICT = "(conflict with the reference)"
# By `judge`, and for a claim without a point.
MARKS = {"model not read": " (model not read)", "nobody": " (point not checked)", "no point": " (no point)"}
LEGEND = {
    "(model not read)": "check_solution.py does not read this model; the runner's own measures judged the point",
    "(point not checked)": "the checker gave no answer on the point (`checker` in the record says why)",
    "(no point)": "the answer claims a point of the model and came with none",
    CONFLICT: "the optimum of the relaxation is worse than the reference's value: one of the two is not exact, look at both",
}

# What a run is judged against: `kind` and `value` as the .solu file has them (`opt`, `best`,
# `inf`, `unbd`, `unkn`; the value or None), the model's `sense` (`min` or `max`), its number of
# integer columns, and whether the strategy is an LP engine (its answer on an integer model is a
# relaxation).
Reference = collections.namedtuple("Reference", "kind value sense integers lp_engine")


def num(v):
    return f"{v:.6g}"


def check(model, point, timeout=CHECK_TIMEOUT):
    """The answer of check_solution.py on `point` and `model`: its JSON line as a dict, or
    `{"error": text, "exit": code}` when it gave none, with `"unread": "model"` for a model it
    does not read and `"unread": "point"` for a point's file it cannot read or open. An answer
    has `accepted` (true or false) and `reasons` (a list), and the exit code that goes with it (0
    or 1). The text names the files without their folders: it goes into a record."""
    try:
        done = subprocess.run([sys.executable, "-I", CHECKER, model, point], capture_output=True, text=True,
                              errors="replace", timeout=timeout)
    except subprocess.TimeoutExpired:
        return {"error": f"the checker did not end within {timeout} s", "exit": None}
    except OSError as e:
        return {"error": f"the checker could not be started: {e.strerror or e}", "exit": None}
    lines = done.stdout.strip().splitlines()
    try:
        answer = json.loads(lines[-1]) if lines else None
    except ValueError:
        answer = None
    if (isinstance(answer, dict) and isinstance(answer.get("accepted"), bool) and isinstance(answer.get("reasons"), list)
            and done.returncode == (0 if answer["accepted"] else 1)):
        return answer
    said = done.stderr.strip().splitlines()
    text = said[-1] if said else "the checker printed no answer"
    unread = UNREAD.match(text) if done.returncode == 2 else None
    for path in (model, point, CHECKER):
        text = text.replace(path, os.path.basename(path))
    error = {"error": text[:300], "exit": done.returncode}
    if unread and (unread.group(2) == "point" or not unread.group(1)):  # a model that cannot be opened is neither
        error["unread"] = unread.group(2)
    return error


def checked(record, model, points):
    """`record` with the checker's answer on its point as `checker`; the record itself when it
    returned no point or there is no folder of points. A point the runner wrote to no file is
    one that nobody can check: its `checker` is an error."""
    if not points:
        return record
    if isinstance(record.get("solution"), str):
        return {**record, "checker": check(model, os.path.join(points, record["solution"]))}
    if "violationRows" in record:
        return {**record, "checker": {"error": "the runner wrote no file for the point", "exit": None, "unread": "point"}}
    return record


def answered(checker):
    """Whether `checker` is an answer on the point, and not the note that there is none."""
    return isinstance(checker, dict) and "accepted" in checker


def judge(checker):
    """Who says whether a returned point is a point of the model, by what the record has as
    `checker`: the `checker`, the `runner` by its own measures (the checker was never asked),
    the runner again where the `model` is `not read` by the checker, or `nobody`."""
    if checker is None:
        return "runner"
    if answered(checker):
        return "checker"
    return "model not read" if isinstance(checker, dict) and checker.get("unread") == "model" else "nobody"


def claims_point(record):
    """Whether the record's answer is a point of the model: `optimal` or `feasible`, whether or not
    the point came with it."""
    return str(record.get("status")).startswith(("optimal", "feasible"))


def judged_by(record, checker):
    """Who says whether the point that `record` claims is one: `judge(checker)`, or `no point`
    where the record returned none."""
    return judge(checker) if "violationRows" in record else "no point"


def nobody_checked(record):
    """Whether the answer of `record` is a point that neither the checker nor, in its place, the
    runner's own measures may judge, or one that did not come with the answer."""
    return claims_point(record) and judged_by(record, record.get("checker")) in ("nobody", "no point")


def apart(value, reported):
    """Whether the objective `value` of a point is too far from the `reported` one, exactly; one
    that is no finite number is far from every other."""
    if not isinstance(value, (int, float)) or not isinstance(reported, (int, float)):
        return True
    try:
        value, reported = Fraction(value), Fraction(reported)
    except (ValueError, OverflowError):  # nan, an infinity
        return True
    return abs(value - reported) > OBJECTIVE_TOLERANCE * max(1, abs(reported))


def point_reasons(record, reference, checker):
    """Why the point a record returned is not a point of the model; [] when nothing says so."""
    if answered(checker):
        given = checker.get("reasons", [])
        reasons = [x for x in given if not (x == "integrality" and reference.lp_engine)]
        if checker["accepted"] is not True and not given:
            reasons.append("not accepted")
        if checker.get("objective") is not None and record.get("objective") is not None:
            if apart(checker["objective"], record["objective"]):
                reasons.append("objective")
        return reasons
    reasons = []
    if not (0 <= record["violationBounds"] <= POINT_TOLERANCE):
        reasons.append("bound")
    if not (0 <= record["violationRows"] <= POINT_TOLERANCE):
        reasons.append("row")
    if not reference.lp_engine and not (0 <= record.get("integrality", 0) <= POINT_TOLERANCE):
        reasons.append("integrality")
    return reasons


def against_reference(record, reference):
    """(cell text without the seconds, category) of the status and the objective of a record
    without an error, its point taken for granted."""
    r = record
    kind, ref, sense, integers, lp_engine = reference
    status, obj = r["status"], r.get("objective")

    def tol(v):
        return 1e-4 * max(1.0, abs(v)) + 1e-6

    def better(a, b):
        return a < b - tol(b) if sense == "min" else a > b + tol(b)

    val = num(obj) if obj is not None else ""
    optimal = status.startswith("optimal")
    relaxation = lp_engine and integers > 0
    if status.startswith("infeasible") and not status.startswith("infeasibleOrUnbounded"):
        ok = kind == "inf"
        return f"infeasible {'✓' if ok else '✗'}", "ok" if ok else ("wrong" if kind != "unkn" else "unchecked")
    if status.startswith(("unbounded", "infeasibleOrUnbounded")):
        answer = status.split("(")[0]
        if relaxation and kind == "inf":  # the relaxation of such a model may have anything
            return f"{answer} ?", "unchecked"
        if relaxation and kind == "best":  # with the known point: the model would be unbounded
            return f"{answer} ↑", "claim"
        ok = kind == "unbd" or (kind == "inf" and answer == "infeasibleOrUnbounded")
        return f"{answer} {'✓' if ok else '✗'}", "ok" if ok else ("wrong" if kind != "unkn" else "unchecked")
    if obj is None:
        bound = f" bound {num(r['bound'])}" if "bound" in r else ""
        return f"— {status.split('(')[0]}{bound}", "noanswer"
    # The reference proves that there is no point, or no best one. Its lines `=inf=` and `=unbd=`
    # carry no value, so this comes before the test for one. The relaxation of an infeasible
    # integer model may have an optimum; that of an unbounded one has none.
    if (kind == "inf" and (optimal or status.startswith("feasible")) and not relaxation) or (kind == "unbd" and optimal):
        return f"{val} ✗", "wrong"
    if kind in ("unkn", "inf", "unbd") or ref is None:
        return f"{val} ?", "unchecked"
    if relaxation:
        if not optimal:
            return f"{val} ⏱", "stopped"
        worse = obj > ref + tol(ref) if sense == "min" else obj < ref - tol(ref)
        if worse:
            return f"{val} ? {CONFLICT}", "conflict"
        return f"{val} ✓ bound", "ok"
    if optimal:
        if kind == "opt":
            ok = abs(obj - ref) <= tol(ref)
            return f"{val} {'✓' if ok else '✗'}", "ok" if ok else "wrong"
        if better(obj, ref):
            return f"{val} ↑", "claim"
        if abs(obj - ref) <= tol(ref):
            return f"{val} ≈", "ok"
        return f"{val} ✗", "wrong"
    if kind == "opt" and better(obj, ref):
        return f"{val} ✗", "wrong"
    return f"{val} ⏱", "stopped"


def verdict(record, reference, checker):
    """(cell text, category) of one run against the reference; see the module's text."""
    r = record
    if r is None:
        return "", "missing"
    secs = f" {r['wall']:.1f}s" if "wall" in r else ""
    if "error" in r:
        err = r["error"]
        short = "killed" if err.startswith(("runner ended with code", "killed")) else (
            "unsupported" if "unsupported" in err else "error")
        return f"— {short}{secs}", "noanswer"
    text, category = against_reference(r, reference)
    if not claims_point(r):
        return text + secs, category
    val = num(r["objective"]) if r.get("objective") is not None else ""
    by = judged_by(r, checker)
    if by != "no point" and point_reasons(r, reference, checker):
        text, category = f"{val} ✗ point", "wrong"
    elif by in ("nobody", "no point") and category not in ("wrong", "conflict", "noanswer"):
        text, category = f"{val} ?", "unchecked"
    return text + MARKS.get(by, "") + secs, category
