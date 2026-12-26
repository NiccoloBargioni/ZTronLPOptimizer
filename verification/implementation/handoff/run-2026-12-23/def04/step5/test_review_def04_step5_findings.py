"""Review of DEF-04.5: one bare failing test per finding, named by what should hold.
Run: DEF04_SCRIPTS=<.../Scripts/miplib> python3 -I <this file> (`python3 -I -m unittest <file>` cannot import it: -I takes
the folder off the path; `python3 -I -m unittest discover -s <folder> -p <file>` does)."""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.environ.get("DEF04_SCRIPTS") or os.path.join(HERE, "..", "pkg", "Scripts", "miplib")


def text(path):
    with open(path) as f:
        return f.read()
ONE = "NAME one\nROWS\n N c\n L r\nCOLUMNS\n x c 1 r 1\nRHS\n rhs r 10\nENDATA\n"
TWO = "NAME two\nROWS\n N c\nCOLUMNS\n x c 1\n y c 1\nENDATA\n"


class ReviewDEF04Step5FindingTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.mkdtemp(prefix="def04-step5-")
        self.addCleanup(shutil.rmtree, self.folder, True)

    def check(self, model, point, timeout=30):
        """(exit code, stdout, stderr) of the checker; code None when it did not end in time."""
        paths = []
        for name, content in (("m.mps", model), ("p.sol", point)):
            paths.append(os.path.join(self.folder, name))
            with open(paths[-1], "w") as f:
                f.write(content)
        try:
            r = subprocess.run([sys.executable, "-I", os.path.join(SCRIPTS, "check_solution.py")] + paths,
                               capture_output=True, text=True, timeout=timeout)
        except subprocess.TimeoutExpired:
            return None, "", ""
        return r.returncode, r.stdout, r.stderr

    def selftest_of_mutant(self, old, new):
        """(exit code, last line) of selftest-check.sh over the checker with `old` replaced by `new`."""
        source = text(os.path.join(SCRIPTS, "check_solution.py"))
        self.assertEqual(source.count(old), 1, "premise: the mutated text is in the checker once")
        shutil.copytree(os.path.join(SCRIPTS, "selftest"), os.path.join(self.folder, "selftest"))
        shutil.copy(os.path.join(SCRIPTS, "selftest-check.sh"), self.folder)
        with open(os.path.join(self.folder, "check_solution.py"), "w") as f:
            f.write(source.replace(old, new))
        r = subprocess.run(["bash", os.path.join(self.folder, "selftest-check.sh")], capture_output=True, text=True)
        return r.returncode, r.stdout.strip().splitlines()[-1]

    # high
    def test_theSelftestTurnsRedWhenNoLowerBoundAndNoLowerSideIsJudged(self):
        """Every bound and row violation of the six spoiled points is above an upper end. A
        checker that accepts x = -1000 against x >= 0, or 0 in a row >= 5, gets `12 of 12`."""
        code, last = self.selftest_of_mutant(
            "return ((lower is not None and lower - value > TOLERANCE * max(1, abs(lower)))\n            or ", "return (")
        self.assertNotEqual(code, 0, f"the selftest says `{last}` for a checker blind below")

    # medium
    def test_theSelftestTurnsRedWhenAReportedObjectiveAboveThePointsIsAccepted(self):
        """m2 is a maximization and its spoiled header (3.49999) lies below the point's 3.499994.
        The claim that flatters the run (a header above it) is accepted by this mutant."""
        code, last = self.selftest_of_mutant("abs(objective - reported) > TOLERANCE", "objective - reported > TOLERANCE")
        self.assertNotEqual(code, 0, f"the selftest says `{last}`")

    # medium
    def test_theSelftestTurnsRedWhenAnUnreadableFileExitsZero(self):
        """The row's `2 unreadable` is in no case of the selftest; m3-sc.mps lies unused beside it."""
        code, last = self.selftest_of_mutant("        return 2\n    print(USAGE", "        return 0\n    print(USAGE")
        self.assertNotEqual(code, 0, f"the selftest says `{last}`")

    # medium
    def test_theAcceptedPointOfTheIntegralityCaseLiesJustInsideTheLimit(self):
        """The script's header: `where the rule has a limit, the accepted point lies just inside
        it`. In the integrality case the accepted x2 is 1 exactly, so a checker that takes no
        distance at all (healthy answers refused) gets `12 of 12`."""
        code, last = self.selftest_of_mutant("distance > TOLERANCE)", "distance > 0)")
        self.assertNotEqual(code, 0, f"the selftest says `{last}`")

    # medium
    def test_anObjectiveLineThatIsNotReadIsNotAcceptedUntested(self):
        """The objective is 1. A `# objective` line that is not exactly one number is taken for a
        comment, the objective is not tested and the point is accepted (`reported` null)."""
        for header in ("# objective = 5", "# objective 5 (best)", "# objective"):
            with self.subTest(header):
                code, out, _ = self.check(ONE, header + "\nx 1\n")
                self.assertNotEqual(code, 0, out)

    # medium
    def test_anUncaughtErrorDoesNotExitWithTheCodeOfARejectedPoint(self):
        """A number of more than 4300 digits, read or written, ends in a traceback and exit 1,
        which says `rejected`; promised is 2 with one line on stderr, or a verdict."""
        if not hasattr(sys, "get_int_max_str_digits"):
            self.skipTest("this Python has no limit on the digits of an int")
        for what, model, point in (("read", ONE, "x 0." + "1" * 5000 + "\n"), ("written", TWO, "x 1\ny 1e-5000\n")):
            with self.subTest(what):
                code, out, err = self.check(model, point)
                self.assertNotIn("Traceback", err)
                self.assertTrue(code == 0 and out or code == 2 and len(err.splitlines()) == 1, (code, err[-120:]))

    # low (the line is `number`'s, step 1)
    def test_anAbsurdExponentIsAnsweredWithinFiveSeconds(self):
        """`x 1e999999999`: 10 ** 999999999 is built. The runs that use the checker wait 900 s for it."""
        code, _, _ = self.check(ONE, "x 1e999999999\n", timeout=5)
        self.assertIsNotNone(code, "the checker did not end within 5 s")

    # low
    def test_aSpoiledPointDiffersFromTheAcceptedOneInOneLine(self):
        """The script's header: `differs from the accepted one in one value, one header or one line`."""
        for good, bad in (("m3-good", "m3-bound"), ("m2-good", "m2-row"), ("m1-good", "m1-integrality"),
                          ("m2-good", "m2-objective"), ("m1-good", "m1-unknown-name"), ("m3-good", "m3-missing-column")):
            with self.subTest(bad):
                a, b = (set(text(os.path.join(SCRIPTS, "selftest", n + ".sol")).splitlines())
                        for n in (good, bad))
                self.assertLessEqual(max(len(a - b), len(b - a)), 1, sorted(a ^ b))


if __name__ == "__main__":
    unittest.main()
