"""Tests of the self-test (selftest-check.sh) after the group review of DEF-04, finding F7: its 40 cases
let nine of the twelve broken checkers of that review through. With the ten cases of `more/` it is
red for each of the twelve, and still for the nineteen of test_rep_def04_selftest.py.

    python3 -I <this file>      (DEF04_SCRIPTS: the folder of the scripts)

Twins, for the count of the cases is another one now: `test_theSelftestPrints50Of50FromAnotherFolder`
of `test_theSelftestPrints40Of40FromAnotherFolder`, `test_theSelftestIsStillRedForTheNineteenOlderCheckers`
of `test_theSelftestIsRedForACheckerThatLostOneThing` (both in test_rep_def04_selftest.py), and
`test_theSelftestIsRedForEachOfTheTwelveCheckersOfTheReview` of
`test_the_forty_cases_notice_three_broken_checkers_of_the_reviews_own` (the group confirmations),
whose three are among the twelve.
"""
import concurrent.futures, importlib.util, json, os, re, shutil, subprocess, sys, tempfile, unittest
from fractions import Fraction

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.abspath(os.environ.get("DEF04_SCRIPTS") or os.path.join(HERE, ".."))
SELFTEST = os.path.join(SCRIPTS, "selftest")
MORE = os.path.join(SELFTEST, "more")
CHECKER = os.path.join(SCRIPTS, "check_solution.py")
CASES = 50

# The twelve broken checkers of the group review: the text taken out and the text put in its place,
# and the case of `more/` that notices it (None: one of the 40 does).
REVIEW = {
    "the last N row is the objective, not the first": (
        "    elif m.objective is None:\n        m.objective = name\n    else:\n        m.dropped.add(name)",
        "    else:\n        if m.objective is not None:\n            m.dropped.add(m.objective)\n        m.objective = name",
        "m4-good.sol"),
    "an exponent written with D is not read": (
        'Fraction(text.replace("d", "e").replace("D", "e"))', "Fraction(text)", "m4-good.sol"),
    "a reported objective of exactly 0 goes untested": (
        "if reported is not None and abs(objective - reported)", "if reported and abs(objective - reported)", "m4-zero-objective.sol"),
    "a value given twice in a point is taken, the last one": (
        '            if fields[0] in values:\n                raise Unreadable(f"{where}: {fields[0]} is given twice")\n', "", "m4-twice.sol"),
    "a row's limit is 1e-6 * max(1, |activity|), not of its side": (
        'note("row", excess(activity[i], lower, upper), name, beyond(activity[i], lower, upper))',
        'note("row", excess(activity[i], lower, upper), name, excess(activity[i], lower, upper) > TOLERANCE * max(1, abs(activity[i])))',
        "m4-good.sol"),
    "a second `# objective` line replaces the first": (
        '                    if reported is not None:\n                        raise Unreadable(f"{where}: a second `# objective` line")\n', "",
        "m4-two-objectives.sol"),
    "a second set of bounds is read over the first again": ('    one_set(m, "BOUNDS", given, where)\n', "", "m4-two-sets.mps"),
    "a number of any length is read again": ("        if len(text) > LONGEST:\n", "        if False:\n", "m4-long.sol"),
    "the excess over an upper bound is judged against the lower bound's size": (
        "(upper is not None and value - upper > TOLERANCE * max(1, abs(upper)))",
        "(upper is not None and value - upper > TOLERANCE * max(1, abs(lower if lower is not None else upper)))", "m4-good.sol"),
    "a `$` field in a COLUMNS line is data, not a comment": (
        "fields = without_comment(fields, 1, m.is_row)\n                if len(fields) >= 3 and fields[1].upper()",
        "if len(fields) >= 3 and fields[1].upper()", None),
    "the objective's limit is absolute": ("TOLERANCE * max(1, abs(reported))", "TOLERANCE", None),
    "an integer column is judged by its distance from the whole number below": (
        "distance = abs(x - round(x))", "distance = x - (x.numerator // x.denominator)", None),
}


def text(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


class RepDEF04cSelftestTests(unittest.TestCase):

    def setUp(self):
        self.root = tempfile.mkdtemp(prefix="def04c-")
        self.addCleanup(shutil.rmtree, self.root, True)

    def run_selftest(self, checker):
        """(exit code, output) of a copy of the self-test, with `checker` as the text of the checker."""
        folder = tempfile.mkdtemp(dir=self.root)
        shutil.copytree(SELFTEST, os.path.join(folder, "selftest"), ignore=shutil.ignore_patterns("*.py", "__pycache__"))
        shutil.copy(os.path.join(SCRIPTS, "selftest-check.sh"), folder)
        with open(os.path.join(folder, "check_solution.py"), "w", encoding="utf-8") as f:
            f.write(checker)
        done = subprocess.run(["bash", os.path.join(folder, "selftest-check.sh")], capture_output=True, text=True, timeout=300)
        return done.returncode, done.stdout

    def broken(self, changes):
        """{name: (exit code, output)} of the self-test for each {name: (old text, new text)}."""
        source = text(CHECKER)
        for name, (old, _) in changes.items():
            self.assertEqual(source.count(old), 1, f"premise: the text is in the checker once ({name})")
        with concurrent.futures.ThreadPoolExecutor(3) as pool:
            return dict(zip(changes, pool.map(lambda pair: self.run_selftest(source.replace(*pair)), changes.values())))

    def test_theSelftestPrints50Of50FromAnotherFolder(self):
        """Healthy: the checker as it is passes every case, the ten new ones among them."""
        done = subprocess.run(["bash", os.path.join(SCRIPTS, "selftest-check.sh")], capture_output=True, text=True, cwd=self.root)
        self.assertEqual((done.returncode, done.stdout, done.stderr), (0, f"{CASES} of {CASES}\n", ""))
        self.assertEqual(self.run_selftest(text(CHECKER)), (0, f"{CASES} of {CASES}\n"), "the copy the tests below change")

    def test_theSelftestIsRedForEachOfTheTwelveCheckersOfTheReview(self):
        """Defect: nine of these got `40 of 40`. The case meant for each is among those that fail."""
        for name, (code, out) in self.broken({name: change[:2] for name, change in REVIEW.items()}).items():
            with self.subTest(name):
                self.assertEqual(code, 1, out)
                self.assertRegex(out.splitlines()[-1], rf"^\d+ of {CASES}$")
                meant = REVIEW[name][2]
                self.assertTrue(any(l.startswith("FAILED ") and (meant is None or meant in l) for l in out.splitlines()), out)

    def test_theSelftestIsStillRedForTheNineteenOlderCheckers(self):
        spec = importlib.util.spec_from_file_location("older", os.path.join(HERE, "test_rep_def04_selftest.py"))
        older = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(older)
        self.assertEqual(len(older.MUTANTS), 19)
        for name, (code, out) in self.broken(older.MUTANTS).items():
            with self.subTest(name):
                self.assertEqual(code, 1, out)
                self.assertRegex(out.splitlines()[-1], rf"^\d+ of {CASES}$")
                self.assertIn("FAILED ", out)

    def test_theNewWantedLinesAreAnswersOfOneKind(self):
        """What `test_everyWantedLineIsAnAnswerOfOneKind` asks of the lines beside the older cases:
        valid JSON, one for each point, one reason or none, the header of the point in it."""
        reasons = {}
        for name in sorted(os.listdir(MORE)):
            if name.endswith(".json"):
                wanted, point = json.loads(text(os.path.join(MORE, name)), parse_float=Fraction), text(os.path.join(MORE, name[:-5] + ".sol"))
                self.assertEqual(wanted["accepted"], not wanted["reasons"], name)
                header = dict(re.findall(r"^# (objective|status) (\S+)$", point, re.M))
                self.assertEqual((wanted["reported"], wanted["status"]), (Fraction(header["objective"]), header["status"]), name)
                reasons[name[:-5]] = wanted["reasons"]
        self.assertEqual(reasons, {"m4-good": [], "m4-zero-good": [], "m4-zero-objective": ["objective"]})

    def test_theNewPointsLieWhereTheScriptSays(self):
        """The numbers by hand: the excess of `a` is half its limit and that of `big` is its limit
        exactly, both beyond the limit a broken checker would take; the two objectives beside the
        reported 0 lie on the two sides of 1e-6; a number of 500 characters is read, one of 501
        is not."""
        good = json.loads(text(os.path.join(MORE, "m4-good.json")), parse_float=Fraction)
        self.assertEqual((good["bound"], good["row"]), (Fraction(1000, 2 * 10 ** 6), Fraction(10 ** 6, 10 ** 6)))
        self.assertGreater(good["bound"], Fraction(1, 10 ** 6))  # the limit by the lower bound, 1
        self.assertGreater(good["row"], Fraction(10 ** 6 - 1, 10 ** 6))  # the limit by the activity, 999999
        inside, outside = (json.loads(text(os.path.join(MORE, f"m4-zero-{k}.json")), parse_float=Fraction)["objective"] for k in ("good", "objective"))
        self.assertLess(inside, Fraction(1, 10 ** 6))
        self.assertGreater(outside, Fraction(1, 10 ** 6))
        longest = {name: max(len(field) for field in text(os.path.join(MORE, name)).split()) for name in ("m4-zero-good.sol", "m4-long.sol")}
        self.assertEqual(longest, {"m4-zero-good.sol": 500, "m4-long.sol": 501})

    def test_theFixedLayoutCopyOfM4ReadsAsTheFreeModelAndStandsInTheFixedColumns(self):
        fields = [(2, 3), (5, 12), (15, 22), (25, 36), (40, 47), (50, 61)]
        free, fixed = (subprocess.run([sys.executable, "-I", CHECKER, "--dump", os.path.join(MORE, "m4" + e)], capture_output=True, text=True,
                                      check=True).stdout for e in (".mps", "-fixed.mps"))
        self.assertEqual(free, fixed)
        self.assertIn("\nobjective cost\nconstant 0\nrows 1\n", free)  # the first N row; the second is dropped
        for line in text(os.path.join(MORE, "m4-fixed.mps")).splitlines():
            if line.startswith(" "):
                for at in re.finditer(r"\S+", line):
                    self.assertTrue(any(a <= at.start() + 1 and at.end() <= b for a, b in fields), line)


if __name__ == "__main__":
    unittest.main()
