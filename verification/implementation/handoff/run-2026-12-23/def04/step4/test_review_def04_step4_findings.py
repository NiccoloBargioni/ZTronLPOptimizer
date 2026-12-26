"""Review of row DEF-04.4 (the reader of points, the exact evaluation, the JSON line): one bare
failing test per finding. Run: python3 -I <this file>  (the scripts: DEF04_SCRIPTS)."""
import json, os, shutil, subprocess, sys, tempfile, unittest
from fractions import Fraction

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.environ.get("DEF04_SCRIPTS", os.path.join(HERE, "..", "pkg", "Scripts", "miplib"))
CHECKER = os.path.join(SCRIPTS, "check_solution.py")

# min x + y, x + y <= 10, x and y continuous in [0, inf)
MODEL = """NAME t
ROWS
 N  o
 L  r
COLUMNS
    x  o  1  r  1
    y  o  1  r  1
RHS
    s  r  10
ENDATA
"""


class ReviewDEF04Step4FindingTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)

    def ask(self, model, point, timeout=30):
        """(exit code, stdout, stderr); the code is None when the checker did not end in time."""
        m, p = (os.path.join(self.folder.name, name) for name in ("m.mps", "p.sol"))
        for path, text in ((m, model), (p, point)):
            with open(path, "w", encoding="utf-8") as f:
                f.write(text)
        try:
            done = subprocess.run([sys.executable, "-I", CHECKER, m, p], capture_output=True, text=True, timeout=timeout)
        except subprocess.TimeoutExpired:
            return None, "", ""
        return done.returncode, done.stdout, done.stderr

    # Finding 1 (medium). `# objective 99 (best)` has four fields and is taken for a comment:
    # the wrong 99 is not reported, and from step 5 on the point is accepted with it.
    def test_anObjectiveLineThatCannotBeReadIsNotTakenForAComment(self):
        for header in ("# objective 99 (best)", "# objective value 99", "# objective"):
            with self.subTest(header=header):
                code, out, err = self.ask(MODEL, header + "\nx 1\ny 2\n")
                self.assertEqual(code, 2, out)
                self.assertIn("line 1", err)

    # Finding 2 (medium). A decimal of more than 4300 digits, or a value whose exact
    # expansion has as many: ValueError, a traceback, exit 1 (from step 5 on: "rejected").
    def test_aVeryLongDecimalEndsInTheJSONLineOrInExitTwoWithALine(self):
        for text in ("0." + "1" * 5000, "1e5000", "1.5e-5000"):
            with self.subTest(text=text[:12]):
                code, out, err = self.ask(MODEL, f"x {text}\ny 2\n")
                self.assertIn(code, (0, 2) if '"accepted"' not in out else (0, 1, 2), err[-200:])
                self.assertNotIn("Traceback", err)

    # Finding 3 (medium). Thirteen characters of a point keep the checker busy without end: the
    # power of ten of the exponent is computed before anything looks at its size.
    def test_aHugeExponentEndsTheCheckerInTime(self):
        code, out, err = self.ask(MODEL, "x 1e999999999\ny 2\n", timeout=15)
        self.assertIsNotNone(code, "the checker did not end within 15 s")

    # Finding 4 (low). The reader of models takes a column named `#`; its line in the point,
    # `# 1`, is a comment, so a full point is said to miss a column (rejected from step 5 on).
    def test_aColumnNamedHashIsGivenByItsLine(self):
        code, out, err = self.ask(MODEL.replace("    x  o", "    #  o"), "# objective 3\n# 1\ny 2\n")
        if code != 2:  # a refusal that says so would do as well
            self.assertEqual(json.loads(out)["missingColumns"], 0, out)

    # Finding 5 (low). The module's text: exit 2 for "a wrong command line, with one line on
    # stderr"; the usage has two lines since this step.
    def test_aWrongCommandLineGivesOneLineOnStderr(self):
        done = subprocess.run([sys.executable, "-I", CHECKER], capture_output=True, text=True, timeout=30)
        self.assertEqual(done.returncode, 2)
        self.assertEqual(len(done.stderr.splitlines()), 1, done.stderr)

    # Finding 6 (medium). The step's own check (m1-good.sol: three zeros and 7) is green with a
    # checker whose excess is always 0, and so is step 5's selftest-check.sh, whose acceptance
    # has a comparison of its own: nothing kept in the package tests that `bound` and `row` of
    # the JSON line are the largest excess.
    def test_aKeptTestSeesAnExcessThatIsAlwaysZero(self):
        broken = os.path.join(self.folder.name, "miplib")
        os.mkdir(broken)
        shutil.copytree(os.path.join(SCRIPTS, "selftest"), os.path.join(broken, "selftest"))
        with open(CHECKER, encoding="utf-8") as f:
            text = f.read()
        line = "return max(below, above, Fraction(0))"
        self.assertEqual(text.count(line), 1)
        with open(os.path.join(broken, "check_solution.py"), "w", encoding="utf-8") as f:
            f.write(text.replace(line, "return Fraction(0)"))
        s = os.path.join(broken, "selftest")
        done = subprocess.run([sys.executable, "-I", os.path.join(broken, "check_solution.py"), f"{s}/m1.mps",
                               f"{s}/m1-good.sol"], capture_output=True, text=True, timeout=30)
        a = json.loads(done.stdout, parse_float=Fraction)
        seen = [(a["bound"], a["row"], a["integrality"], a["objective"]) != (0, 0, 0, 7)]  # the row's command
        script = os.path.join(SCRIPTS, "selftest-check.sh")  # of step 5
        if os.path.exists(script):
            shutil.copy(script, broken)
            done = subprocess.run(["bash", os.path.join(broken, "selftest-check.sh")], capture_output=True, text=True)
            seen.append(done.returncode != 0)
        self.assertTrue(any(seen), "every kept test is green with an excess that is always 0")


if __name__ == "__main__":
    unittest.main()
