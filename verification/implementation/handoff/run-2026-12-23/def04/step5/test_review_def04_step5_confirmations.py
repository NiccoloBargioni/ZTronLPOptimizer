"""Review of DEF-04.5: what was checked and found right (green), and the mutants the selftest kills.
Run: DEF04_SCRIPTS=<.../Scripts/miplib> python3 -I <this file> (`python3 -I -m unittest <file>` cannot import it: -I takes
the folder off the path; `python3 -I -m unittest discover -s <folder> -p <file>` does)."""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.environ.get("DEF04_SCRIPTS") or os.path.join(HERE, "..", "pkg", "Scripts", "miplib")
CHECKER = os.path.join(SCRIPTS, "check_solution.py")
SELFTEST = os.path.join(SCRIPTS, "selftest")


def text(path):
    with open(path) as f:
        return f.read()


def model(rows="", columns=" x c 1\n", rhs="", ranges="", bounds="", sense=""):
    return (f"NAME m\n{sense}ROWS\n N c\n{rows}COLUMNS\n{columns}RHS\n{rhs}RANGES\n{ranges}BOUNDS\n{bounds}ENDATA\n")


INTEGER = " M 'MARKER' 'INTORG'\n x c 1\n M 'MARKER' 'INTEND'\n"


class ReviewDEF04Step5ConfirmationTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.mkdtemp(prefix="def04-step5-")
        self.addCleanup(shutil.rmtree, self.folder, True)

    def reasons(self, mps, sol):
        paths = [os.path.join(self.folder, n) for n in ("m.mps", "p.sol")]
        for path, content in zip(paths, (mps, sol)):
            with open(path, "w") as f:
                f.write(content)
        r = subprocess.run([sys.executable, "-I", CHECKER] + paths, capture_output=True, text=True)
        answer = json.loads(r.stdout)
        self.assertEqual(r.returncode, 0 if answer["accepted"] else 1)
        self.assertEqual(answer["accepted"], not answer["reasons"])
        return answer["reasons"]

    def test_theSelftestPrints12Of12FromAnotherFolder(self):
        r = subprocess.run(["bash", os.path.abspath(os.path.join(SCRIPTS, "selftest-check.sh"))],
                           capture_output=True, text=True, cwd=self.folder)
        self.assertEqual((r.returncode, r.stdout), (0, "12 of 12\n"))

    def test_boundsAreJudgedExactlyAtTheLimitOnBothSides(self):
        m = model(bounds=" LO b x -4\n UP b x 1000\n")
        for x, want in (("-4.000004", []), ("-4.0000040000000001", ["bound"]),
                        ("1000.001", []), ("1000.0010000000001", ["bound"])):
            with self.subTest(x):
                self.assertEqual(self.reasons(m, f"# objective {x}\nx {x}\n"), want)

    def test_rowsOfEachTypeAreJudgedExactlyAtTheLimit(self):
        for kind, low, high in (("L", [], ["row"]), ("G", ["row"], []), ("E", ["row"], ["row"])):
            m = model(f" {kind} r\n", " x r 1\n", " r 10\n")
            for x, want in (("9.99999", []), ("9.9999899999", low), ("10.00001", []), ("10.0000100001", high)):
                with self.subTest(kind=kind, x=x):
                    self.assertEqual(self.reasons(m, f"x {x}\n"), want)

    def test_integralityIsJudgedExactlyAtTheLimitOnBothSides(self):
        m = model(columns=INTEGER, bounds=" LO b x -10\n UP b x 10\n")
        for x, want in (("2.000001", []), ("2.0000010000001", ["integrality"]), ("1.999999", []),
                        ("-2.0000010000001", ["integrality"]), ("0.5", ["integrality"])):
            with self.subTest(x):
                self.assertEqual(self.reasons(m, f"x {x}\n"), want)

    def test_theObjectiveIsJudgedOnBothSidesOfTheHeader(self):
        for h, want in (("1000001.000001", []), ("1000001.1", ["objective"]), ("999999.000001", []),
                        ("999998.9", ["objective"])):
            with self.subTest(h):
                self.assertEqual(self.reasons(model(), f"# objective {h}\nx 1000000\n"), want)
        self.assertEqual(self.reasons(model(), "# objective 0\nx 1e-6\n"), [])
        self.assertEqual(self.reasons(model(), "# objective 0\nx 1.1e-6\n"), ["objective"])

    def test_aMaximizationIsReadWithItsOwnSign(self):
        m = model(columns=" x c 2\n", sense="OBJSENSE MAX\n")
        self.assertEqual(self.reasons(m, "# objective 4\nx 2\n"), [])
        self.assertEqual(self.reasons(m, "# objective -4\nx 2\n"), ["objective"])

    def test_aPointWithAllSixFaultsHasAllSixReasonsInOrder(self):
        m = model(" E r\n", INTEGER + " y c 1\n", " r 1\n", "", " UP b x 1\n")
        self.assertEqual(self.reasons(m, "# objective 9\nx 2.5\nz 1\n"),
                         ["bound", "row", "integrality", "objective", "unknown name", "missing column"])

    def test_theFixedLayoutCopiesReadAsTheFreeModelsAndStandInTheFixedColumns(self):
        fields = [(2, 3), (5, 12), (15, 22), (25, 36), (40, 47), (50, 61)]
        for k in ("m1", "m2", "m3"):
            free, fixed = (subprocess.run([sys.executable, "-I", CHECKER, "--dump", os.path.join(SELFTEST, k + e)],
                                          capture_output=True, text=True, check=True).stdout
                           for e in (".mps", "-fixed.mps"))
            self.assertEqual(free, fixed)
            for line in text(os.path.join(SELFTEST, k + "-fixed.mps")).splitlines():
                if line.startswith(" "):
                    for at in re.finditer(r"\S+", line):
                        self.assertTrue(any(a <= at.start() + 1 and at.end() <= b for a, b in fields), line)

    def test_nothingButTheStandardLibraryAndNoFloatOnThePath(self):
        source = text(CHECKER)
        self.assertEqual(re.findall(r"^(?:import|from) (\w+)", source, re.M), ["json", "re", "sys", "fractions"])
        self.assertNotRegex(source, r"\bfloat\(|\bmath\.")

    def test_theSelftestKillsTheseMutants(self):
        source = text(CHECKER)
        for name, old, new in (
                ("no upper end", "or (upper is not None and value - upper > TOLERANCE * max(1, abs(upper))))", "or False)"),
                ("absolute tolerance", "value - upper > TOLERANCE * max(1, abs(upper))", "value - upper > TOLERANCE"),
                ("tolerance 1.4e-6", "TOLERANCE = Fraction(1, 10 ** 6)", "TOLERANCE = Fraction(14, 10 ** 7)"),
                ("tolerance 0.7e-6", "TOLERANCE = Fraction(1, 10 ** 6)", "TOLERANCE = Fraction(7, 10 ** 7)"),
                ("no integrality", "distance > TOLERANCE)", "False)"),
                ("no objective", 'rejected.add("objective")', "pass"),
                ("no unknown name", 'rejected.add("unknown name")', "pass"),
                ("no missing column", 'rejected.add("missing column")', "pass"),
                ("no constant", "objective = m.constant()", "objective = Fraction(0)"),
                ("always exit 0", "return 0 if pairs[0][1] else 1", "return 0")):
            with self.subTest(name):
                self.assertEqual(source.count(old), 1)
                folder = os.path.join(self.folder, name)
                shutil.copytree(SELFTEST, os.path.join(folder, "selftest"))
                shutil.copy(os.path.join(SCRIPTS, "selftest-check.sh"), folder)
                with open(os.path.join(folder, "check_solution.py"), "w") as f:
                    f.write(source.replace(old, new))
                r = subprocess.run(["bash", os.path.join(folder, "selftest-check.sh")], capture_output=True, text=True)
                self.assertEqual(r.returncode, 1, r.stdout[-200:])
                self.assertNotIn("12 of 12", r.stdout)


if __name__ == "__main__":
    unittest.main()
