"""Findings of the group review of DEF-04 (row DEF-04.10: "the whole group") on the scripts of §13.4:
the verdict rules against hand-made records, and the self-test against broken checkers of the
review's own. Each test fails as the scripts are and is named by what should hold.

    python3 -I <this file>      (DEF04_SCRIPTS: the folder of the scripts)
"""
import concurrent.futures, importlib.util, json, os, shutil, subprocess, sys, tempfile, unittest

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.abspath(os.environ.get("DEF04_SCRIPTS") or os.path.join(HERE, ".."))
SELFTEST = os.path.join(SCRIPTS, "selftest") if os.path.isdir(os.path.join(SCRIPTS, "selftest")) else HERE
CHECKER = os.path.join(SCRIPTS, "check_solution.py")


def read(path):
    with open(path) as f:
        return f.read()


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


verdicts = load("review_group_verdict", os.path.join(SCRIPTS, "verdict.py"))


def checker(model, point):
    """(exit code, the JSON line or None, stderr) of check_solution.py as a process."""
    done = subprocess.run([sys.executable, "-I", CHECKER, model, point], capture_output=True, text=True, timeout=60)
    try:
        answer = json.loads(done.stdout.strip().splitlines()[-1])
    except (ValueError, IndexError):
        answer = None
    return done.returncode, answer, done.stderr.strip()


def cell(kind, value, status, objective=None, lp_engine=False, integers=5, answer="accepted", sense="min", point=True):
    """(cell, category) of verdict.py for a hand-made record. `answer`: "accepted", a list of the
    checker's reasons, "unread point", "unread model", "crashed" or None (the checker never asked)."""
    record = {"status": status, "wall": 1.0}
    if objective is not None:
        record["objective"] = objective
    if point:
        record.update(violationBounds=0, violationRows=0, integrality=0, solution="p.sol")
        if answer == "accepted":
            record["checker"] = {"accepted": True, "reasons": [], "objective": objective}
        elif isinstance(answer, list):
            record["checker"] = {"accepted": False, "reasons": answer, "objective": objective}
        elif answer == "unread point":
            record["checker"] = {"error": "the point p.sol line 3: not a number", "exit": 2, "unread": "point"}
        elif answer == "unread model":
            record["checker"] = {"error": "the model m.mps line 3: a second set", "exit": 2, "unread": "model"}
        elif answer == "crashed":
            record["checker"] = {"error": "Traceback", "exit": 1}
    text, category = verdicts.verdict(record, verdicts.Reference(kind, value, sense, integers, lp_engine), record.get("checker"))
    return text.replace(" 1.0s", ""), category


def planted(old, new):
    """Whether selftest-check.sh turns red for a checker with `old` replaced by `new`, in a copy of
    its own: (noticed, the last line it printed). The text must stand in the checker exactly once."""
    source = read(CHECKER)
    if source.count(old) != 1:
        raise AssertionError(f"the text to replace stands {source.count(old)} times in the checker: {old!r}")
    folder = tempfile.mkdtemp(prefix="review-def04-group-")
    try:
        shutil.copytree(SELFTEST, os.path.join(folder, "selftest"), ignore=shutil.ignore_patterns("test_*", "__pycache__"))
        shutil.copy(os.path.join(SCRIPTS, "selftest-check.sh"), folder)
        with open(os.path.join(folder, "check_solution.py"), "w") as f:
            f.write(source.replace(old, new))
        done = subprocess.run(["/bin/bash", os.path.join(folder, "selftest-check.sh")], capture_output=True, text=True, timeout=300)
        lines = done.stdout.strip().splitlines()
        return done.returncode != 0, lines[-1] if lines else ""
    finally:
        shutil.rmtree(folder, ignore_errors=True)


# Five broken checkers of this review's invention, none among the 19 of test_rep_def04_selftest.py.
BROKEN = {
    "the last N row is the objective, not the first": (
        "    elif m.objective is None:\n        m.objective = name\n    else:\n        m.dropped.add(name)",
        "    else:\n        if m.objective is not None:\n            m.dropped.add(m.objective)\n        m.objective = name"),
    "a reported objective of exactly 0 goes untested": (
        "if reported is not None and abs(objective - reported)", "if reported and abs(objective - reported)"),
    "a row's limit is 1e-6 * max(1, |activity|), not of its side": (
        "note(\"row\", excess(activity[i], lower, upper), name, beyond(activity[i], lower, upper))",
        "note(\"row\", excess(activity[i], lower, upper), name, excess(activity[i], lower, upper) > TOLERANCE * max(1, abs(activity[i])))"),
    "the excess over an upper bound is judged against the lower bound's size": (
        "(upper is not None and value - upper > TOLERANCE * max(1, abs(upper)))",
        "(upper is not None and value - upper > TOLERANCE * max(1, abs(lower if lower is not None else upper)))"),
    "a second set of bounds is read over the first again": ("    one_set(m, \"BOUNDS\", given, where)\n", ""),
}


class ReviewDEF04GroupFindingTests(unittest.TestCase):
    """One failing test per finding of the group review of DEF-04 on the scripts; each is named by
    what should hold. The grades are the group brief's."""

    def test_an_lp_engines_unbounded_on_an_integer_model_proved_infeasible_is_no_contradiction(self):
        """High by the brief's grade (a false "✗" on a healthy answer), narrow in reach, an older
        rule that row DEF-04.7 moved into verdict.py as it was. The relaxation of an infeasible
        integer model may have no best point (max x, 2y = 1, y integer: no point; without the
        integrality x grows without end). verdict.py says so for an optimum of the relaxation
        ("?") and calls "unbounded" of the same engine on the same model a contradiction."""
        text, category = cell("inf", None, "unbounded", lp_engine=True, integers=1, point=False)
        self.assertNotEqual(category, "wrong", text)

    def test_a_relaxations_optimum_beyond_a_known_point_is_not_a_tick(self):
        """High (a verdict silently wrong), an older rule moved as it was. `=best=` is the value
        of a known point of the model, so the optimum of the relaxation is at most that value (for
        a minimization). An LP engine that reports 107 where a point worth 100 is known has a
        wrong optimum; the cell is "107 ✓ bound", as it is "✗ bound" for the same numbers with
        `=opt=`."""
        text, category = cell("best", 100.0, "optimal", objective=107.0, lp_engine=True, answer=["integrality"])
        self.assertNotIn("✓", text)
        self.assertEqual(category, "wrong", text)

    def test_an_optimum_that_came_with_no_point_is_not_a_tick(self):
        """Low: no run of the review produced such a record. A record that says `optimal` with
        the reference's objective and carries no point (no `violationRows`, no `solution`) is
        "✓" on the objective alone: a tick that neither the checker nor the runner's own measures
        stand behind."""
        text, category = cell("opt", 100.0, "optimal", objective=100.0, point=False)
        self.assertNotIn("✓", text)

    def test_the_forty_cases_turn_red_for_five_more_broken_checkers(self):
        """Medium (the class is known from step 5; these five are new). `selftest-check.sh` prints
        40 of 40 for each of these checkers; the kept unit tests of the steps and of the repair
        notice every one of them, and the script that the row names does not run those."""
        with concurrent.futures.ThreadPoolExecutor(3) as pool:
            results = dict(zip(BROKEN, pool.map(lambda pair: planted(*pair), BROKEN.values())))
        unnoticed = [f"{name} ({line})" for name, (noticed, line) in results.items() if not noticed]
        self.assertEqual(unnoticed, [])


if __name__ == "__main__":
    unittest.main()
