"""Tests of the repair of the verdict rules (step 7 of the review of DEF-04, findings 1 to 3): who
judged the point of a claim, the record's objective against the point's own, and a point on a
model the reference proves infeasible. The healthy cases stand beside the defects.

    python3 -I <this file>      (DEF04_SCRIPTS: the folder of the scripts)
"""
import contextlib, importlib.util, io, json, os, random, shutil, sys, tempfile, unittest
from fractions import Fraction

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.abspath(os.environ.get("DEF04_SCRIPTS") or os.path.join(HERE, ".."))
BBDUAL, DUAL = "BranchAndBound(engine: Simplex(.dual))", "Simplex(.dual)"

# min 3x + 2y, x + y >= 2, x and y integer in [0, 4]: the optimum is 4 at (0, 2); (2, 0) is worth 6.
MODEL = """NAME TINY
ROWS
 N cost
 G r1
COLUMNS
 M1 'MARKER' 'INTORG'
 x cost 3 r1 1
 y cost 2 r1 1
 M2 'MARKER' 'INTEND'
RHS
 rhs r1 2
BOUNDS
 UP b x 4
 UP b y 4
ENDATA
"""
GOOD = "# objective 4\n# status optimal\nx 0\ny 2\n"


def module(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


class RepDEF04VerdictTests(unittest.TestCase):

    def setUp(self):
        self.root = os.path.realpath(tempfile.mkdtemp(prefix="def04rep-"))
        self.addCleanup(shutil.rmtree, self.root, True)
        self.v = module("verdict", os.path.join(SCRIPTS, "verdict.py"))
        self.model = self.write("m.mps", MODEL)

    def write(self, name, text):
        path = os.path.join(self.root, name)
        with open(path, "w", encoding="utf-8") as f:
            f.write(text)
        return path

    def record(self, objective=4, status="optimal", **more):
        """A record whose own measures find nothing wrong."""
        return {"instance": "m", "strategy": BBDUAL, "status": status, "objective": objective, "wall": 0.0,
                "violationBounds": 0, "violationRows": 0, "integrality": 0, **more}

    def cell(self, record, kind="opt", value=4.0, sense="min", integers=2, lp_engine=False):
        return self.v.verdict(record, self.v.Reference(kind, value, sense, integers, lp_engine), record.get("checker"))

    def checked(self, text, record=None, model=None):
        """The record with the real checker's answer on a point's file that holds `text` (None: no file)."""
        points = os.path.join(self.root, "points")
        os.makedirs(points, exist_ok=True)
        path = os.path.join(points, "m.bbdual.sol")
        if text is not None:
            self.write(os.path.join("points", "m.bbdual.sol"), text)
        elif os.path.exists(path):
            os.remove(path)
        return self.v.checked({**(record or self.record()), "solution": "m.bbdual.sol"}, model or self.model, points)

    def stand_in(self, text):
        """The checker replaced by the script `text`."""
        self.v.CHECKER = self.write("checker.py", text)

    def assertNotChecked(self, record, **reference):
        text, category = self.cell(record, **reference)
        self.assertEqual(category, "unchecked", (text, record))
        self.assertNotIn("✓", text)
        self.assertIn("(point not checked)", text)

    # The point nobody could check.

    def test_aPointFileThatCannotBeReadOrIsGoneIsNotChecked(self):
        for text in ("x nan\ny 2\n", "# objective 4\nx 0\ny", "x 0\nx 0\ny 2\n", "\x00\x01\n", None):
            record = self.checked(text)
            self.assertIn("error", record["checker"], repr(text))
            self.assertEqual(record["checker"]["unread"], "point", record["checker"])
            self.assertNotChecked(record)
            self.assertNotChecked({**record, "status": "feasible(stoppedBy: timeLimit)", "objective": 5}, value=4.0)
            self.assertNotChecked(record, kind="best")
            self.assertNotChecked({**record, "objective": 3}, kind="best")  # not `↑` either

    def test_aPointTheRunnerCouldNotWriteIsNotChecked(self):
        record = self.v.checked({**self.record(), "solutionError": "the point could not be written to /x/y"},
                                self.model, os.path.join(self.root, "points"))
        self.assertNotChecked(record)
        self.assertNotIn("/x/y", record["checker"]["error"])  # `append` scrubs only the record's own texts

    def test_aCheckerThatCrashedOrContradictsItselfGaveNoAnswer(self):
        yes = '{"accepted": true, "reasons": [], "objective": 4, "sense": "min"}'
        for script, says in (
                ("raise SystemError('boom')", "boom"),
                (f"print('{yes}'); raise SystemError('boom')", "boom"),  # the answer, and then a crash
                (f"import sys; print('{yes}'); sys.exit(1)", "no answer"),  # accepted, with the code of a rejection
                (f"import sys; print('{yes}'); sys.exit(2)", "no answer"),
                (f"import os, sys; print('{yes}', flush=True); os.kill(os.getpid(), 9)", "no answer"),
                ("print('{\"accepted\": false, \"reasons\": [\"row\"]}')", "no answer"),  # rejected, with exit 0
                ("print('{\"accepted\": \"yes\", \"reasons\": []}')", "no answer"),
                ("print('{\"accepted\": true}')", "no answer"),
                ("import sys; sys.stdout.buffer.write(b'\\xff\\xfe'); sys.exit(1)", "no answer")):
            self.stand_in(script)
            record = self.checked(GOOD)
            self.assertNotIn("accepted", record["checker"], script)
            self.assertIn(says, record["checker"]["error"], script)
            self.assertNotChecked(record)

    def test_aCheckerThatDidNotEndGaveNoAnswer(self):
        self.stand_in("import time; time.sleep(20)")
        answer = self.v.check(self.model, "p.sol", timeout=1)
        self.assertNotChecked({**self.record(), "solution": "p.sol", "checker": answer})

    def test_aModelWhoseFileIsGoneIsNotAModelTheCheckerDoesNotRead(self):
        record = self.checked(GOOD, model=os.path.join(self.root, "gone.mps"))
        self.assertIn("error", record["checker"])
        self.assertNotIn("unread", record["checker"])
        self.assertNotChecked(record)

    def test_aContradictionStaysOneWhereNobodyCheckedThePoint(self):
        record = self.checked(None)
        for change, reference in (({"objective": 5}, {}), ({"objective": 3, "status": "feasible(x)"}, {}),
                                  ({"violationRows": 1.0}, {}), ({"violationBounds": -1}, {}), ({"integrality": 0.5}, {}),
                                  ({}, {"kind": "inf", "value": None})):
            text, category = self.cell({**record, **change}, **reference)
            self.assertEqual(category, "wrong", (change, text))
            self.assertIn("✗", text)

    # Healthy: what must keep its verdict.

    def test_aPointTheCheckerAcceptsKeepsItsTick(self):
        record = self.checked(GOOD)
        self.assertIs(record["checker"]["accepted"], True, record["checker"])
        self.assertEqual(self.cell(record), ("4 ✓ 0.0s", "ok"))

    def test_aModelTheCheckerDoesNotReadKeepsItsTickAndTheCellSaysSo(self):
        model = self.write("indicators.mps", MODEL.replace("ENDATA", "INDICATORS\nENDATA"))
        record = self.checked(GOOD, model=model)
        self.assertEqual(record["checker"]["unread"], "model", record["checker"])
        self.assertEqual(self.cell(record), ("4 ✓ (model not read) 0.0s", "ok"))
        stopped = {**record, "status": "feasible(x)", "objective": 5}
        self.assertEqual(self.cell(stopped), ("5 ⏱ (model not read) 0.0s", "stopped"))
        # the runner's own measures judge there, within 1e-5, as before
        self.assertEqual(self.cell({**record, "violationRows": 2e-5})[1], "wrong")

    def test_aRecordOfARunBeforeTheCheckerKeepsItsVerdict(self):
        self.assertEqual(self.cell(self.record()), ("4 ✓ 0.0s", "ok"))
        # the panel label `d4` is of such a run: it wrote its points and had no checker to ask
        self.assertEqual(self.cell(self.record(solution="m.bbdual.sol")), ("4 ✓ 0.0s", "ok"))
        self.assertEqual(self.cell(self.record(violationRows=2e-5)), ("4 ✗ point 0.0s", "wrong"))
        self.assertIs(self.v.checked(self.record(), self.model, None)["objective"], 4)

    def test_aClaimThatRestsOnNoPointDoesNotDependOnTheChecker(self):
        for status, kind in (("infeasible", "inf"), ("unbounded", "unbd"), ("infeasibleOrUnbounded", "inf")):
            record = self.checked(None, self.record(status=status))
            self.assertEqual(self.cell(record, kind=kind, value=None)[1], "ok", status)
        self.assertEqual(self.cell(self.checked(None, self.record(status="noSolution(x)", objective=None)))[1], "noanswer")

    # The record's objective against the point's own.

    def test_theRecordsObjectiveIsComparedWithThePointsOwn(self):
        for text in ("# objective 6\nx 2\ny 0\n", "x 2\ny 0\n"):  # feasible, worth 6; the record says 4
            record = self.checked(text)
            self.assertIs(record["checker"]["accepted"], True, "premise")
            self.assertEqual(self.cell(record), ("4 ✗ point 0.0s", "wrong"))
        relaxed = self.checked("x 2\ny 0\n", self.record(objective=5.5))
        self.assertEqual(self.cell(relaxed, value=6.0, lp_engine=True)[1], "wrong")  # an LP engine's is compared too

    def test_theObjectivesMayDifferAsMuchAsTheCheckerAllows(self):
        good = {"accepted": True, "reasons": []}
        for value, record, category in ((10.0, 10.00001, "ok"), (10.0, 10.0000101, "wrong"), (10.0, 9.9999901, "ok"),
                                        (10.0, 9.99999, "wrong"), (0.0, 1e-6, "ok"), (0.0, 1.01e-6, "wrong"),
                                        (0.5, 0.5000001, "ok"), (-1e9, -1e9 + 999, "ok"), (-1e9, -1e9 + 1001, "wrong")):
            r = self.record(objective=record, checker={**good, "objective": value})
            self.assertEqual(self.cell(r, value=record)[1], category, (value, record))

    def test_anObjectiveThatIsNoNumberOfTheRecordIsNotATick(self):
        for value in (10 ** 400, float("inf"), float("nan"), "4"):
            r = self.record(checker={"accepted": True, "reasons": [], "objective": value})
            self.assertEqual(self.cell(r)[1], "wrong", value)

    def test_noPointTheCheckerAcceptsIsRefusedForTheRoundingOfItsObjective(self):
        """Healthy: the runner writes the double of its record with 17 significant digits as the
        point's header, the checker compares the exact value with that text, and the record
        carries the nearest double of the exact value. Where the checker accepts, so must the
        comparison with the record, also when the two are just inside the tolerance."""
        rng = random.Random(4)
        tight = 0
        for _ in range(20000):
            reported = rng.choice([1, -1]) * rng.random() * 10.0 ** rng.randint(-8, 18)
            header = Fraction(f"{reported:.17g}")
            limit = Fraction(1, 10 ** 6) * max(1, abs(header))
            exact = header + rng.choice([1, -1]) * limit * rng.choice(
                [0, Fraction(rng.random()), 1, 1 - Fraction(1, 10 ** 12)])
            self.assertLessEqual(abs(exact - header), limit)  # the checker accepts
            tight += abs(exact - header) == limit
            r = self.record(objective=reported, checker={"accepted": True, "reasons": [], "objective": float(exact)})
            self.assertNotIn("point", self.cell(r, value=reported)[0], (reported, exact))
        self.assertGreater(tight, 4000)

    def test_aFractionalPointOfAnLPEngineIsStillAPointOfTheRelaxation(self):
        record = self.checked("# objective 4.5\nx 0.5\ny 1.5\n", self.record(objective=4.5))
        self.assertEqual(record["checker"]["reasons"], ["integrality"], record["checker"])
        self.assertEqual(self.cell(record, value=6.0, lp_engine=True), ("4.5 ✓ bound 0.0s", "ok"))
        self.assertEqual(self.cell(record, value=4.5), ("4.5 ✗ point 0.0s", "wrong"))

    # A point on a model without one.

    def test_aPointOnAModelProvedInfeasibleIsAContradiction(self):
        for status in ("optimal", "feasible(stoppedBy: timeLimit)"):
            record = self.checked(GOOD, self.record(status=status))
            self.assertEqual(self.cell(record, kind="inf", value=None), ("4 ✗ 0.0s", "wrong"))
            self.assertEqual(self.cell(record, kind="inf", value=None, integers=0, lp_engine=True)[1], "wrong")

    def test_anOptimumOnAModelProvedUnboundedIsAContradiction(self):
        record = self.checked(GOOD)
        self.assertEqual(self.cell(record, kind="unbd", value=None)[1], "wrong")
        self.assertEqual(self.cell(record, kind="unbd", value=None, lp_engine=True)[1], "wrong")  # its relaxation is unbounded too

    def test_theRelaxationOfAnInfeasibleModelAndAPointOfAnUnboundedOneAreNoContradiction(self):
        """Healthy: 172 LP engines' answers of the first sweep are `optimal` on integer models whose
        relaxation has points; a stopped search may well have a point of an unbounded model."""
        record = self.checked(GOOD)
        self.assertEqual(self.cell(record, kind="inf", value=None, lp_engine=True), ("4 ? 0.0s", "unchecked"))
        stopped = self.checked(GOOD, self.record(status="feasible(stoppedBy: timeLimit)"))
        self.assertEqual(self.cell(stopped, kind="unbd", value=None), ("4 ? 0.0s", "unchecked"))
        self.assertEqual(self.cell(record, kind="unkn", value=None), ("4 ? 0.0s", "unchecked"))

    # The summary.

    def summary(self, *records):
        panel = module("panel", os.path.join(SCRIPTS, "run-panel.py"))
        path = os.path.join(self.root, "t.jsonl")
        with open(path, "w", encoding="utf-8") as f:
            for r in records:
                f.write(json.dumps({"instance": r["instance"], "phase": "read", "rows": 1, "columns": 2, "integers": 2,
                                    "sense": "min", "class": "guard"}) + "\n")
                f.write(json.dumps({**r, "class": "guard"}) + "\n")
        panel.solu = lambda: {r["instance"]: ("opt", 4.0) for r in records}
        with contextlib.redirect_stderr(io.StringIO()):
            return panel.summary(path, "t")

    def test_theSummaryCountsAPointNobodyCheckedByItselfAndSaysWhatItMeans(self):
        good = {**self.checked(GOOD), "instance": "a"}
        lost = {**self.checked(None), "instance": "b"}
        out = self.summary(good, lost)
        self.assertIn("| guard | solved 1, bound 0, point 0, nothing 0, ✗ 0, not checked 1 |", out)
        self.assertIn("| 4 ✓ 0.0s |", out)
        self.assertIn("| 4 ? (point not checked) 0.0s |", out)
        self.assertEqual(len([l for l in out.splitlines() if l.startswith("(point not checked):")]), 1)
        self.assertNotIn("(model not read):", out)

    def test_theSummaryOfAHealthyRunIsAsItWas(self):
        out = self.summary({**self.checked(GOOD), "instance": "a"})
        self.assertIn("| guard | solved 1, bound 0, point 0, nothing 0, ✗ 0 |", out)
        self.assertNotIn("not checked", out)
        self.assertNotIn("not read", out)


if __name__ == "__main__":
    unittest.main()
