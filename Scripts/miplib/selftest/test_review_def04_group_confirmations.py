"""Confirmations of the group review of DEF-04 (row DEF-04.10: "the whole group") on the scripts of
§13.4: the verdict rules under every reference, the checker as a process, the store by its own
functions, the self-test. Every test passes as the scripts are.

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

import ast, itertools

# min 2x + 3y, x + y >= 2, x and y integer in [0, 10]: the optimum is 4 at (2, 0).
MIN_MODEL = """NAME small
ROWS
 N cost
 G need
COLUMNS
 M1 'MARKER' 'INTORG'
 x cost 2 need 1
 y cost 3 need 1
 M2 'MARKER' 'INTEND'
RHS
 rhs need 2
BOUNDS
 UP b x 10
 UP b y 10
ENDATA
"""
# max 2x + 3y, x + y <= 2, x and y integer in [0, 10]: the optimum is 6 at (0, 2).
MAX_MODEL = """NAME smallmax
OBJSENSE
 MAX
ROWS
 N gain
 L cap
COLUMNS
 M1 'MARKER' 'INTORG'
 x gain 2 cap 1
 y gain 3 cap 1
 M2 'MARKER' 'INTEND'
RHS
 rhs cap 2
BOUNDS
 UP b x 10
 UP b y 10
ENDATA
"""
# Two sets of right-hand sides (the second names another row), and two sets of bounds.
TWO_RHS = MIN_MODEL.replace(" rhs need 2\n", " rhs need 2\n other cost 0\n")
TWO_RHS_OTHER_ROW = """NAME two
ROWS
 N cost
 G need
 L cap
COLUMNS
 x cost 2 need 1
 x cap 1
 y cost 3 need 1
RHS
 RHS1 need 2
 RHS2 cap 1
BOUNDS
 UP b x 10
 UP b y 10
ENDATA
"""
TWO_BOUNDS = MIN_MODEL.replace(" UP b y 10\n", " UP b y 10\n UP c x 1\n")
STATUSES = ["optimal", "feasible(stoppedBy: timeLimit)", "infeasible", "unbounded", "infeasibleOrUnbounded",
            "noSolution(stoppedBy: timeLimit)", "numericalFailure(\"x\")"]
KINDS = [("opt", 100.0), ("best", 100.0), ("inf", None), ("unbd", None), ("unkn", None)]


def point(objective, **values):
    return f"# objective {objective}\n# status feasible\n" + "".join(f"{k} {v}\n" for k, v in values.items())


class ReviewDEF04GroupConfirmationTests(unittest.TestCase):
    """What the group review of DEF-04 ran on the scripts and found sound."""

    def setUp(self):
        self.folder = tempfile.mkdtemp(prefix="review-def04-group-")
        self.addCleanup(shutil.rmtree, self.folder, ignore_errors=True)

    def write(self, name, text):
        path = os.path.join(self.folder, name)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as f:
            f.write(text)
        return path

    # The verdict rules, every reference with every status (item 3 (a) of the brief).

    def test_no_point_the_checker_rejects_or_could_not_judge_gets_a_tick(self):
        """Over the five kinds of reference, seven statuses, both senses, a search and an LP
        engine, three objectives: a point with a reason of the checker other than the integrality
        of a relaxation is "✗ point", and one the checker could not read, or that crashed it, is
        "?" with the mark; none is "✓", "≈" or "↑"."""
        seen = 0
        for (kind, value), status, lp, sense, objective in itertools.product(
                KINDS, STATUSES[:2], (False, True), ("min", "max"), (93.0, 100.0, 107.0)):
            for answer in (["row"], ["bound"], ["objective"], ["row", "integrality"], []):
                text, category = cell(kind, value, status, objective, lp, 5, answer, sense)
                self.assertIn("✗ point", text, (kind, status, lp, sense, objective, answer))
                self.assertEqual(category, "wrong")
                seen += 1
            for answer in ("unread point", "crashed"):
                text, category = cell(kind, value, status, objective, lp, 5, answer, sense)
                self.assertFalse(any(mark in text for mark in "✓≈↑"), (text, kind, status, lp, sense, objective, answer))
                self.assertIn("(point not checked)", text)
                seen += 1
            if not lp:
                text, category = cell(kind, value, status, objective, lp, 5, ["integrality"], sense)
                self.assertIn("✗ point", text)
                seen += 1
        self.assertEqual(seen, 5 * 2 * 2 * 2 * 3 * 7 + 5 * 2 * 2 * 3)

    def test_a_healthy_answer_keeps_its_tick_under_every_reference(self):
        for sense in ("min", "max"):
            self.assertEqual(cell("opt", 100.0, "optimal", 100.0, sense=sense), ("100 ✓", "ok"))
            self.assertEqual(cell("opt", 100.0, "optimal", 100.0 + 9e-3, sense=sense)[1], "ok")  # 1e-4 relative
            self.assertEqual(cell("best", 100.0, "optimal", 100.0, sense=sense), ("100 ≈", "ok"))
            better = 93.0 if sense == "min" else 107.0
            self.assertEqual(cell("best", 100.0, "optimal", better, sense=sense)[1], "claim")
            self.assertEqual(cell("opt", 100.0, "feasible(stoppedBy: timeLimit)", 200.0 - better, sense=sense)[1], "stopped")
            self.assertEqual(cell("unkn", None, "optimal", 100.0, sense=sense)[1], "unchecked")
            self.assertEqual(cell("unbd", None, "feasible(stoppedBy: timeLimit)", 100.0, sense=sense)[1], "unchecked")
        self.assertEqual(cell("inf", None, "infeasible", point=False), ("infeasible ✓", "ok"))
        self.assertEqual(cell("inf", None, "infeasibleOrUnbounded", point=False)[1], "ok")
        self.assertEqual(cell("unbd", None, "unbounded", point=False), ("unbounded ✓", "ok"))
        self.assertEqual(cell("unbd", None, "infeasibleOrUnbounded", point=False)[1], "ok")
        # The relaxation of an LP engine on an integer model: a bound, ticked with a fractional point.
        self.assertEqual(cell("opt", 100.0, "optimal", 93.0, lp_engine=True, answer=["integrality"]), ("93 ✓ bound", "ok"))
        self.assertEqual(cell("opt", 100.0, "optimal", 107.0, lp_engine=True, answer=["integrality"]), ("107 ✗ bound", "wrong"))
        self.assertEqual(cell("inf", None, "optimal", 93.0, lp_engine=True, answer=["integrality"])[1], "unchecked")

    def test_a_contradiction_with_the_reference_is_one_whatever_the_checker_says(self):
        for answer in ("accepted", None, "unread model"):
            self.assertEqual(cell("opt", 100.0, "optimal", 107.0, answer=answer)[1], "wrong")
            self.assertEqual(cell("opt", 100.0, "optimal", 93.0, answer=answer)[1], "wrong")
            self.assertEqual(cell("opt", 100.0, "feasible(stoppedBy: timeLimit)", 93.0, answer=answer)[1], "wrong")
            self.assertEqual(cell("inf", None, "optimal", 100.0, answer=answer)[1], "wrong")
            self.assertEqual(cell("inf", None, "feasible(stoppedBy: timeLimit)", 100.0, answer=answer)[1], "wrong")
            self.assertEqual(cell("unbd", None, "optimal", 100.0, answer=answer)[1], "wrong")
        for kind, value in KINDS[:2] + [("unbd", None)]:
            self.assertEqual(cell(kind, value, "infeasible", point=False)[1], "wrong")
        for kind, value in KINDS[:3]:
            self.assertEqual(cell(kind, value, "unbounded", point=False)[1], "wrong")

    def test_the_objective_of_a_record_is_held_to_the_checkers_limit_on_both_sides(self):
        """The record's objective against the exact value of its point: 1e-6 * max(1, |v|) apart
        is a tick, a little more is "✗ point", above and below, for a large value and a small one."""
        for value, limit in ((100.0, 1e-4), (0.25, 1e-6), (-3e6, 3.0)):
            for sign in (1, -1):
                def at(distance):
                    record = {"status": "optimal", "wall": 1.0, "objective": value, "violationBounds": 0, "violationRows": 0,
                              "integrality": 0, "solution": "p.sol",
                              "checker": {"accepted": True, "reasons": [], "objective": value + sign * distance}}
                    return verdicts.verdict(record, verdicts.Reference("unkn", None, "min", 5, False), record["checker"])[0]
                self.assertNotIn("✗ point", at(limit * 0.999))
                self.assertIn("✗ point", at(limit * 1.01))

    # The checker as a process (items 3 (c) and 5 of the brief).

    def test_two_sets_are_refused_and_named_and_one_set_is_read(self):
        """The choice of the repair, taken without the owner: a second set in RHS, RANGES or
        BOUNDS ends the checker with exit 2 and a line that names it, also where the second set
        names other rows. (HiGHS 1.16.1 reads such a file, the first value of a row or column and
        a warning; the package reads it too, and for a bound takes the last value. None of 168
        sampled instances of the collection and of miplib3 has a second set.) verdict.py then
        says "(model not read)" in the cell."""
        good = self.write("p.sol", point(4, x=2, y=0))
        self.assertEqual(checker(self.write("one.mps", MIN_MODEL), good)[0], 0)
        for name, text, section in (("rhs.mps", TWO_RHS, "RHS"), ("rhs2.mps", TWO_RHS_OTHER_ROW, "RHS"), ("bounds.mps", TWO_BOUNDS, "BOUNDS")):
            code, answer, said = checker(self.write(name, text), good)
            self.assertEqual((code, answer), (2, None), said)
            self.assertIn(f"a second set in {section}", said)
            self.assertNotIn("Traceback", said)
            asked = verdicts.check(os.path.join(self.folder, name), good)
            self.assertEqual(asked.get("unread"), "model", asked)
            self.assertEqual(verdicts.judge(asked), "model not read")

    def test_a_value_that_is_no_finite_number_makes_the_point_unread(self):
        """Step 6 and step 7 left open what a `nan` or an infinity in a returned point does: the
        runner prints them as `nan` and `inf` (`%.17g`), the checker ends with exit 2 on each,
        and the cell is "?" with "(point not checked)"."""
        model = self.write("m.mps", MIN_MODEL)
        for value in ("nan", "inf", "-inf", "+Infinity", "1e999999999", "0x10", "1_0", ""):
            code, answer, said = checker(model, self.write("p.sol", point(4, x=2, y=0).replace("y 0", f"y {value}")))
            self.assertEqual((code, answer), (2, None), (value, said))
            self.assertNotIn("Traceback", said)
        asked = verdicts.check(model, os.path.join(self.folder, "p.sol"))
        self.assertEqual(verdicts.judge(asked), "nobody")
        code, answer, said = checker(model, self.write("p.sol", point("nan", x=2, y=0)))
        self.assertNotEqual(code, 0, "a header that is no number is not an accepted objective")

    def test_the_reported_objective_is_judged_at_the_limit_on_both_sides(self):
        """The point is worth 4 exactly; the limit is 1e-6 * max(1, |reported|), of the reported
        value, so 4.000004 is accepted (4e-6 apart, limit 4.000004e-6) and 3.999996 is not."""
        model = self.write("m.mps", MIN_MODEL)
        for reported, accepted in (("4.000004", True), ("3.9999961", True), ("4.0000041", False), ("3.999996", False)):
            code, answer, said = checker(model, self.write("p.sol", point(reported, x=2, y=0)))
            self.assertEqual((code == 0, answer["accepted"]), (accepted, accepted), (reported, answer))
            self.assertEqual(answer["reasons"], [] if accepted else ["objective"])

    def test_the_checker_shares_nothing_with_the_scripts_around_it(self):
        """§13.4's independence, by the source: the checker imports four modules of the standard
        library, has no float in it, and its one tolerance is the fraction 1/10^6; verdict.py
        and run-panel.py do not import it (they start it as a process)."""
        tree = ast.parse(read(CHECKER))
        imported = set()
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                imported |= {alias.name for alias in node.names}
            elif isinstance(node, ast.ImportFrom):
                imported.add(node.module)
            elif isinstance(node, ast.Call) and isinstance(node.func, ast.Name):
                self.assertNotIn(node.func.id, ("float", "eval", "exec", "__import__"), f"line {node.lineno}")
            elif isinstance(node, ast.Constant):
                self.assertNotIsInstance(node.value, float, f"a float literal at line {node.lineno}")
        self.assertEqual(imported, {"json", "re", "sys", "fractions"})
        self.assertEqual(load("review_group_checker", CHECKER).TOLERANCE.as_integer_ratio(), (1, 10 ** 6))
        for script in ("verdict.py", "run-panel.py"):
            names = set()
            for node in ast.walk(ast.parse(read(os.path.join(SCRIPTS, script)))):
                if isinstance(node, ast.Import):
                    names |= {alias.name for alias in node.names}
                elif isinstance(node, ast.ImportFrom):
                    names.add(node.module)
            self.assertNotIn("check_solution", names, script)

    # The store (item 3 (b) of the brief), by its own functions in a tree of the test's own.

    def panel(self):
        scripts = os.path.join(self.folder, "tree", "Scripts", "miplib")
        os.makedirs(scripts)
        for name in ("run-panel.py", "verdict.py", "watchdog.py", "check_solution.py", "panel-quick.txt", "panel-full.txt"):
            shutil.copy(os.path.join(SCRIPTS, name), scripts)
        module = load("review_group_panel", os.path.join(scripts, "run-panel.py"))
        self.assertTrue(module.STORE.startswith(self.folder))
        return module

    def offer(self, panel, model, name, text, file="a.sol"):
        """The record of a point `text` after the checker and the store saw it."""
        points = os.path.join(self.folder, "points")
        self.write(os.path.join("points", file), text)
        record = {"status": "feasible", "objective": 0.0, "violationBounds": 0, "violationRows": 0, "integrality": 0, "solution": file}
        record = panel.verdicts.checked(record, model, points)
        with open(os.devnull, "w") as quiet:
            saved, sys.stderr = sys.stderr, quiet
            try:
                return panel.offer_to_store(name, record, model, points)
            finally:
                sys.stderr = saved

    def test_the_store_takes_a_better_point_only_in_the_models_sense(self):
        panel = self.panel()
        for model_text, name, worse, best in ((MIN_MODEL, "small", point(6, x=0, y=2), point(4, x=2, y=0)),
                                              (MAX_MODEL, "smallmax", point(4, x=2, y=0), point(6, x=0, y=2))):
            model = self.write(name + ".mps", model_text)
            stored = panel.store_path(name)
            self.assertTrue(self.offer(panel, model, name, worse).get("stored"))
            self.assertEqual(read(stored), worse)
            self.assertTrue(self.offer(panel, model, name, best, "b.sol").get("stored"))
            self.assertEqual(read(stored), best)
            for text in (worse, best, best.replace("# status feasible", "# status optimal")):  # worse, equal, equal
                self.assertIsNone(self.offer(panel, model, name, text, "c.sol").get("stored"))
                self.assertEqual(read(stored), best)
            self.assertEqual(panel.reference_from_store(name, model), (stored, ""))

    def test_the_store_takes_no_point_the_checker_did_not_accept(self):
        panel = self.panel()
        model = self.write("small.mps", MIN_MODEL)
        for text in (point(2, x=1, y=0), point(5, x=2, y=0), point(3.5, x=1.75, y=0), point(4, x=2), "# objective 4\nx 2\ny"):
            record = self.offer(panel, model, "small", text)
            self.assertIsNone(record.get("stored"), text)
            self.assertFalse(os.path.exists(panel.store_path("small")), text)

    def test_a_stored_file_spoiled_afterwards_is_no_reference_and_is_replaced(self):
        panel = self.panel()
        model = self.write("small.mps", MIN_MODEL)
        best, stored = point(4, x=2, y=0), panel.store_path("small")
        for spoiled in ("# objective 4\nx 2\ny", point(2, x=1, y=0), point(1, x=2, y=0), ""):
            self.assertTrue(self.offer(panel, model, "small", best).get("stored") or read(stored) == best)
            with open(stored, "w") as f:
                f.write(spoiled)
            path, why = panel.reference_from_store("small", model)
            self.assertIsNone(path, spoiled)
            self.assertTrue(why)
            # A worse point than the spoiled file claims to be still replaces it.
            self.assertTrue(self.offer(panel, model, "small", point(6, x=0, y=2), "w.sol").get("stored"), spoiled)
            self.assertEqual(read(stored), point(6, x=0, y=2))
            os.remove(stored)

    def test_the_store_is_of_the_default_collection_only(self):
        panel = self.panel()
        self.assertTrue(panel.store_is_of(panel.ZIP))
        self.assertFalse(panel.store_is_of(os.path.join(self.folder, "other.zip")))

    # The self-test (item 3 (d) of the brief).

    def test_the_forty_cases_notice_three_broken_checkers_of_the_reviews_own(self):
        """Of twelve broken checkers of the review's invention the 40 cases notice these three
        (the finding file has five of the nine they let through)."""
        broken = {
            "a `$` field in a COLUMNS line is data, not a comment": (
                "fields = without_comment(fields, 1, m.is_row)\n                if len(fields) >= 3 and fields[1].upper()",
                "if len(fields) >= 3 and fields[1].upper()"),
            "the objective's limit is absolute": ("TOLERANCE * max(1, abs(reported))", "TOLERANCE"),
            "an integer column is judged by its distance from the whole number below": (
                "distance = abs(x - round(x))", "distance = x - (x.numerator // x.denominator)"),
        }
        with concurrent.futures.ThreadPoolExecutor(3) as pool:
            results = dict(zip(broken, pool.map(lambda pair: planted(*pair), broken.values())))
        self.assertEqual([name for name, (noticed, _) in results.items() if not noticed], [])
        done = subprocess.run(["/bin/bash", os.path.join(SCRIPTS, "selftest-check.sh")], capture_output=True, text=True, timeout=300)
        self.assertEqual((done.returncode, done.stdout.strip().splitlines()[-1]), (0, "40 of 40"))


if __name__ == "__main__":
    unittest.main()
