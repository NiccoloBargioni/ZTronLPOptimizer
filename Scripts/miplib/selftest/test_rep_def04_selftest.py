"""Tests of the self-test itself (selftest-check.sh) after the review of DEF-04: it is green for the
checker as it is, and red for every checker that lost one of the things the reviewers took out
without it noticing.

    python3 -I <this file>      (DEF04_SCRIPTS: the folder of the scripts)

`test_theSelftestPrints40Of40FromAnotherFolder` is the corrected twin of
`test_theSelftestPrints12Of12FromAnotherFolder` (test_review_def04_step5_confirmations.py): the
twelve cases of that test did not notice the checkers below, so there are more of them now.
"""
import json, os, re, shutil, subprocess, sys, tempfile, unittest
from fractions import Fraction

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.abspath(os.environ.get("DEF04_SCRIPTS") or os.path.join(HERE, ".."))
SELFTEST = os.path.join(SCRIPTS, "selftest")

# What a checker lost, by the text taken out of it and the text put in its place.
MUTANTS = {
    "no lower bound of a column is judged":
        ("beyond(x, m.lower[j], m.upper[j])", "beyond(x, None, m.upper[j])"),
    "no lower side of a row is judged":
        ("beyond(activity[i], lower, upper)", "beyond(activity[i], None, upper)"),
    "the default [0, 1] of an integer column of the markers is gone":
        ("for j in m.integer - m.bounded:", "for j in ():"),
    "the default is given and not counted": ("m.defaulted += 1", "pass"),
    "MAX is read as min": ('"MAX": "max"', '"MAX": "min"'),
    "the sense on the section line is passed over":
        ("if len(fields) > 1:\n                        m.sense", "if False:\n                        m.sense"),
    "the sense on the line after it is passed over": ("m.sense = sense(fields[0], where)", "pass"),
    "a number goes through a float":
        ('Fraction(text.replace("d", "e").replace("D", "e"))', 'Fraction(float(text.replace("d", "e").replace("D", "e")))'),
    "PL does nothing": ('elif kind == "PL":\n        m.upper[j] = None', 'elif kind == "PL":\n        pass'),
    "FR leaves the upper bound": ("m.lower[j] = m.upper[j] = None", "m.lower[j] = None"),
    "FR leaves the lower bound": ("m.lower[j] = m.upper[j] = None", "m.upper[j] = None"),
    "a reported objective above the point's is accepted":
        ("abs(objective - reported) > TOLERANCE", "objective - reported > TOLERANCE"),
    "a reported objective below the point's is accepted":
        ("abs(objective - reported) > TOLERANCE", "reported - objective > TOLERANCE"),
    "a file that is not read exits 0": ("        return 2\n    print(USAGE", "        return 0\n    print(USAGE"),
    "no distance from an integer is accepted": ("distance > TOLERANCE)", "distance > 0)"),
    "the excess is always 0": ("return max(below, above, Fraction(0))", "return Fraction(0)"),
    "the excess below is not measured": ("return max(below, above, Fraction(0))", "return max(above, Fraction(0))"),
    "a type of bound that is not read is passed over":
        ('raise Unreadable(f"{where}: the bound type {fields[0]} is not read")', "return"),
    "fields after the name of a section are passed over": ("                if further:\n", "                if False:\n"),
}


def text(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


class RepDEF04SelftestTests(unittest.TestCase):

    def setUp(self):
        self.root = tempfile.mkdtemp(prefix="def04rep-")
        self.addCleanup(shutil.rmtree, self.root, True)

    def run_selftest(self, checker=None):
        """(exit code, output) of a copy of the self-test, with `checker` as the text of the checker."""
        folder = tempfile.mkdtemp(dir=self.root)
        shutil.copytree(SELFTEST, os.path.join(folder, "selftest"), ignore=shutil.ignore_patterns("*.py"))
        shutil.copy(os.path.join(SCRIPTS, "selftest-check.sh"), folder)
        with open(os.path.join(folder, "check_solution.py"), "w", encoding="utf-8") as f:
            f.write(checker or text(os.path.join(SCRIPTS, "check_solution.py")))
        done = subprocess.run(["bash", os.path.join(folder, "selftest-check.sh")], capture_output=True, text=True)
        return done.returncode, done.stdout

    def test_theSelftestPrints40Of40FromAnotherFolder(self):
        done = subprocess.run(["bash", os.path.join(SCRIPTS, "selftest-check.sh")], capture_output=True, text=True, cwd=self.root)
        self.assertEqual((done.returncode, done.stdout, done.stderr), (0, "40 of 40\n", ""))
        self.assertEqual(self.run_selftest(), (0, "40 of 40\n"), "the copy the tests below change")

    def test_theSelftestIsRedForACheckerThatLostOneThing(self):
        source = text(os.path.join(SCRIPTS, "check_solution.py"))
        for lost, (old, new) in MUTANTS.items():
            with self.subTest(lost):
                self.assertEqual(source.count(old), 1, "premise: the text is in the checker once")
                code, out = self.run_selftest(source.replace(old, new))
                self.assertEqual(code, 1, out)
                self.assertRegex(out.splitlines()[-1], r"^\d+ of 40$")
                self.assertIn("FAILED ", out)

    def test_everyWantedLineIsAnAnswerOfOneKind(self):
        """The hand-written answers: valid JSON, one for each point, with one reason or none, the
        header of the point as `reported` and `status`, and every reason of the rule among them."""
        reasons = []
        for name in sorted(os.listdir(SELFTEST)):
            if name.endswith(".json"):
                wanted = json.loads(text(os.path.join(SELFTEST, name)), parse_float=Fraction)
                self.assertTrue(os.path.exists(os.path.join(SELFTEST, name[:-5] + ".sol")), name)
                self.assertEqual(wanted["accepted"], not wanted["reasons"], name)
                self.assertLessEqual(len(wanted["reasons"]), 1, name)
                reasons += wanted["reasons"]
                header = dict(re.findall(r"^# (objective|status) (\S+)$", text(os.path.join(SELFTEST, name[:-5] + ".sol")), re.M))
                self.assertEqual((wanted["reported"], wanted["status"]), (Fraction(header["objective"]), header["status"]), name)
        self.assertEqual(sorted(reasons), sorted(["bound", "bound", "row", "row", "integrality", "objective", "objective",
                                                  "unknown name", "missing column"]))


if __name__ == "__main__":
    unittest.main()
