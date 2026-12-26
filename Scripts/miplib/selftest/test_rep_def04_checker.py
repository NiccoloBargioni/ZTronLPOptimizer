"""Tests of the repairs of check_solution.py after the review of DEF-04: what its reader refuses
instead of dropping it, and that nothing healthy is refused with it.

    python3 -I <this file>      (DEF04_SCRIPTS: the folder of the scripts)
"""
import json, os, re, resource, shutil, subprocess, sys, tempfile, unittest

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.abspath(os.environ.get("DEF04_SCRIPTS") or os.path.join(HERE, ".."))
CHECKER = os.path.join(SCRIPTS, "check_solution.py")

# min x + 2 y, g: x + y >= 1, l: x + y <= 9, x and y in [0, 4]
MODEL = """NAME tiny
ROWS
 N cost
 G g
 L l
COLUMNS
 x cost 1 g 1
 x l 1
 y cost 2 g 1
 y l 1
RHS
 rhs g 1 l 9
RANGES
 rng g 3
BOUNDS
 UP bnd x 4
 UP bnd y 4
ENDATA
"""


class Checker(unittest.TestCase):

    def setUp(self):
        self.root = os.path.realpath(tempfile.mkdtemp(prefix="def04rep-"))
        self.addCleanup(shutil.rmtree, self.root, True)

    def write(self, name, text):
        path = os.path.join(self.root, name)
        with open(path, "wb") as f:
            f.write(text.encode() if isinstance(text, str) else text)
        return path

    def call(self, *arguments, timeout=60):
        done = subprocess.run([sys.executable, "-I", CHECKER, *arguments], capture_output=True, text=True, timeout=timeout)
        return done.returncode, done.stdout, done.stderr

    def dump(self, text):
        code, out, err = self.call("--dump", self.write("m.mps", text))
        self.assertEqual((code, err), (0, ""), text)
        return out

    def judge(self, point, model=MODEL):
        return self.call(self.write("m.mps", model), self.write("p.sol", point))

    def assertRefused(self, answer, line, *words):
        """Exit 2, nothing on stdout, one line on stderr with the file's line and the words."""
        code, out, err = answer
        self.assertEqual((code, out, err.count("\n")), (2, "", 1), (code, out, err[-400:]))
        self.assertIn(f" line {line}: ", err)
        for word in words:
            self.assertIn(word, err)


class SectionLineTests(Checker):
    """Kit REP-reader (step 2, critical): a data line that starts in the first character."""

    def test_aDataLineInTheFirstCharacterIsRefusedInEverySection(self):
        lines = MODEL.splitlines()
        for old, new in ((" rhs g 1 l 9", "RHS g 5"), (" rhs g 1 l 9", "RHS g 5 l 9"), (" rhs g 1 l 9", "rhs l 9"),
                         (" rng g 3", "RANGES g 2"), (" UP bnd y 4", "BOUNDS y 4"), (" y l 1", "COLUMNS l 1"),
                         (" G g", "ROWS g"), ("ENDATA", "ENDATA g 5"), (" rhs g 1 l 9", "NAME g 5"), (" rng g 3", "name g 2")):
            k = lines.index(old)
            text = "\n".join(lines[:k] + [new] + lines[k + 1:]) + "\n"
            with self.subTest(new):
                self.assertRefused(self.call("--dump", self.write("m.mps", text)), k + 1)

    def test_aFieldThatNamesARowIsNoCommentOnASectionLine(self):
        text = MODEL.replace(" G g", " G $g").replace(" g 1", " $g 1").replace(" rng g 3", " rng $g 3")
        self.assertIn("row $g G [1, 4]", self.dump(text))
        self.assertRefused(self.call("--dump", self.write("m.mps", text.replace("\nRHS\n", "\nRHS $g 5\n"))), 11, "$g")

    def test_theSenseLineTakesOneWord(self):
        self.assertRefused(self.call("--dump", self.write("m.mps", MODEL.replace("ROWS", "OBJSENSE MAX 5\nROWS"))), 2)

    def test_aSectionLineOfItsNameAloneIsReadAsBefore(self):
        """Healthy: blanks and tabs after the name, a `$` comment, small letters, CR LF, a NAME of
        several words or none, OBJSENSE on one line, NAME after OBJSENSE."""
        plain = self.dump(MODEL)
        body = plain.split("\n", 1)[1]
        for text in (MODEL.replace("RHS\n", "RHS  \t \n"), MODEL.replace("RHS\n", "RHS $ the right-hand sides g 5\n"),
                     MODEL.replace("RANGES\n", "RANGES   $note\n"), MODEL.replace("ENDATA", "ENDATA $ g 5"),
                     MODEL.replace("ROWS", "rows").replace("RHS", "rhs").replace("BOUNDS", "Bounds").replace("ENDATA", "endata"),
                     MODEL.replace("\n", "\r\n"), MODEL.replace("RHS\n", "RHS\n g 1\nRHS\n").replace(" rhs g 1 l 9", " rhs l 9"),
                     MODEL.replace("ENDATA\n", "ENDATA")):
            self.assertEqual(self.dump(text), plain, text)
        for name in ("NAME", "NAME  a model (min) of 2 columns $ 5", "* NAME\nNAME x"):
            self.assertEqual(self.dump(MODEL.replace("NAME tiny", name)).split("\n", 1)[1], body, name)
        for sense in ("OBJSENSE MAX\n", "OBJSENSE\n    MAX\n", "OBJSENSE MAXIMIZE $ g 5\n"):
            self.assertEqual(self.dump(MODEL.replace("ROWS", sense + "ROWS")), plain.replace("sense min", "sense max"), sense)
            self.assertEqual(self.dump(sense + MODEL), plain.replace("sense min", "sense max"), sense)


class NumberTests(Checker):
    """Kit REP-numbers (steps 1 to 5): a number is refused by its size before anything is built."""

    LONG = ("0." + "1" * 5000, "1" * 5000, "1" * 501, "0." + "3" * 499, "1e5000", "1e-5000", "1.5e-5000", "1e501", "1e-501",
            "1D+501", "1e999999999", "-1e-999999999", "0e999999999", "1e30000000", "1e" + "9" * 5000)

    def test_aNumberTooLongOrTooLargeEndsWithExit2InUnderASecond(self):
        """A second of processor time: the machine that runs this may be busy."""
        spent = lambda: sum(resource.getrusage(resource.RUSAGE_CHILDREN)[:2])
        for number in self.LONG:
            for where, answer, line in (
                    ("COLUMNS", lambda t: self.call("--dump", self.write("m.mps", MODEL.replace(" x l 1", " x l " + t)), timeout=20), 8),
                    ("RHS", lambda t: self.call("--dump", self.write("m.mps", MODEL.replace(" l 9", " l " + t)), timeout=20), 12),
                    ("BOUNDS", lambda t: self.call("--dump", self.write("m.mps", MODEL.replace("x 4", "x " + t)), timeout=20), 16),
                    ("a point", lambda t: self.judge(f"x {t}\ny 1\n"), 1),
                    ("its header", lambda t: self.judge(f"# objective {t}\nx 1\ny 1\n"), 1)):
                with self.subTest(where, number=number[:12], characters=len(number)):
                    before = spent()
                    self.assertRefused(answer(number), line, "characters" if len(number) > 500 else "exponent")
                    self.assertLess(spent() - before, 1)

    def test_theMessageShowsTheBeginningOfALongNumberOnly(self):
        _, _, err = self.judge("x " + "7" * 5000 + "\ny 1\n")
        self.assertLess(len(err), 300 + len(self.root))
        self.assertIn("777", err)

    def test_everyNumberInsideTheBoundsIsReadExactlyAndPrinted(self):
        """Healthy: the largest and the smallest doubles, the longest numbers of the collection, a
        text of 500 characters and an exponent of 500 both ways. The two extremes together make
        the longest numbers the checker can print, and Python reads them back."""
        for number, value in (("-1.79769313486231e+308", None), ("4.9406564584124654e-324", None), ("2.2250738585072014E-308", None),
                              ("0.00000966666666666667", None), ("9.99999E+011", "999999000000"), ("1D+02", "100"),
                              ("0" * 499 + "7", "7"), ("7." + "0" * 498, "7"), ("1e+0005", "100000"), ("9" * 500, "9" * 500),
                              ("1e500", "1" + "0" * 500), ("1e-500", None), ("0e500", "0"), ("0." + "0" * 497 + "1", None)):
            code, out, err = self.judge(f"x {number}\ny 0\n", MODEL.replace(" UP bnd x 4\n", " FR bnd x\n"))
            self.assertEqual((code in (0, 1), err), (True, ""), (number[:30], err[-200:]))
            if value is not None:
                self.assertIn(f'"objective": {value}, ', out, number[:30])
        large, small = "9" * 496 + "e500", "0." + "0" * 492 + "1e-500"  # 500 characters each
        model = MODEL.replace("x cost 1", f"x cost {large}").replace("y cost 2", f"y cost {small}")
        model = model.replace(" UP bnd x 4\n UP bnd y 4\n", " FR bnd x\n FR bnd y\n")
        code, out, err = self.judge(f"x {large}\ny {small}\n", model)  # large * large + small * small
        self.assertEqual((code, err), (1, ""), err[-300:])
        longest = max(map(len, re.findall(r"[0-9]+(?:\.[0-9]+)?", out)))
        self.assertTrue(3900 < longest < 4300, longest)
        self.assertEqual(json.loads(out)["reasons"], ["row"])

    def test_anErrorNobodyExpectedIsOneLineAndExit2(self):
        """Exit 1 means `rejected`: a checker that breaks must not say it."""
        with open(CHECKER, encoding="utf-8") as f:
            source = f.read()
        old = "    pairs = evaluate(m, reported, values)" if source.count("    pairs = evaluate(m, reported, values)") == 1 else "pairs = evaluate(m, reported, values)"
        self.assertEqual(source.count(old), 1)
        for error in ("ValueError('a\\nb')", "RecursionError('deep')", "MemoryError()", "KeyError('k')"):
            broken = self.write("broken.py", source.replace(old, old.replace("evaluate(m, reported, values)", f"(_ for _ in ()).throw({error})")))
            done = subprocess.run([sys.executable, "-I", broken, self.write("m.mps", MODEL), self.write("p.sol", "x 1\ny 1\n")],
                                  capture_output=True, text=True)
            self.assertEqual((done.returncode, done.stdout, done.stderr.count("\n")), (2, "", 1), done.stderr)
            self.assertIn(error.split("(")[0], done.stderr)


class ObjectiveLineTests(Checker):
    """Kit REP-objective-line (steps 4 and 5): a header that is not read is not a comment."""

    def test_anObjectiveLineThatCannotBeReadIsRefusedWithItsLine(self):
        """The objective of the point is 3; none of these lines was tested against it before."""
        for header in ("# objective", "# objective 5 (best)", "# objective = 5", "# objective value 5", "# objective 3 3",
                       "#  objective\t5\t.", "# objective: 5", "# objective= 5", "# objective:", "# objective 3 $ a comment"):
            with self.subTest(header):
                self.assertRefused(self.judge(f"# status optimal\n{header}\nx 1\ny 1\n"), 2, "# objective <value>")
        for value in ("nan", "inf", "-1.#IND", "5,0", "0x5"):  # as before: the value itself
            with self.subTest(value):
                self.assertRefused(self.judge(f"# objective {value}\nx 1\ny 1\n"), 1, "is not a number")
        self.assertRefused(self.judge("# objective 3\nx 1\n# objective\ny 1\n"), 3)

    def test_everyOtherCommentIsStillAComment(self):
        """Healthy: a header without an objective (the runner leaves the line out when it has
        none), Gurobi's `# Objective value = 3`, and comments that speak of the objective."""
        for header, reported in (("# objective 3", "3"), ("#\tobjective  3.0  ", "3"), ("# objective +3e0\r", "3"), ("# objective 3.0000029", "3.0000029"),
                                 ("# status optimal", "null"), ("", "null"), ("#", "null"), ("# Objective value = 3", "null"),
                                 ("# the objective 5 is not mine", "null"), ("# objectives 5", "null"), ("# status objective 5", "null"),
                                 ("# Solution for model tiny", "null")):
            with self.subTest(header):
                code, out, err = self.judge(f"{header}\nx 1\ny 1\n")
                self.assertEqual((code, err), (0, ""), out)
                self.assertIn(f'"objective": 3, "reported": {reported}, ', out)


class SetNameTests(Checker):
    """Kit REP-bounds-set (step 3 F2, step 2 on the right-hand sides): one set for each section."""

    def test_aSecondSetIsRefusedInEverySectionWithItsLine(self):
        for old, new, line in (
                (" rhs g 1 l 9", " s1 g 1\n s2 l 9", 13), (" rhs g 1 l 9", " s1 g 1\n s2 cost -5", 13),
                (" rhs g 1 l 9", " s1 g 1\n l 9\n s2 cost -5", 14), (" rng g 3", " s1 g 3\n s2 l 9", 15),
                (" UP bnd y 4", " UP other y 4", 17), (" UP bnd y 4", " UP other x 10", 17), (" UP bnd y 4", " LO other y 1", 17),
                (" UP bnd y 4", " UP y 4\n FR other y", 18), (" UP bnd y 4", " MI other y 0", 17), (" UP bnd y 4", " BV other y", 17),
                (" UP bnd y 4", " PL other y", 17), (" UP bnd y 4", " FX other y 4", 17), (" UP bnd y 4", " UP BND y 4", 17),
                ("ENDATA", "RHS\n more cost 3\nENDATA", 19), ("ENDATA", "BOUNDS\n UP more y 3\nENDATA", 19)):
            with self.subTest(new):
                text = MODEL.replace(old, new)
                self.assertNotEqual(text, MODEL)
                self.assertRefused(self.call("--dump", self.write("m.mps", text)), line, "a second set")

    def test_aDummyNumberThatIsTheNameOfAColumnIsNotReadOverAnotherColumn(self):
        """`BV x 1` where a column is named `1`: read as column `1` of the set `x`, so `x` and `y`
        went without their bounds. The two sets `x` and `y` say that this is not what is meant."""
        text = MODEL.replace("RHS\n", " 1 cost 1\nRHS\n", 1).replace(" UP bnd x 4\n UP bnd y 4\n", " BV x 1\n BV y 1\n")
        self.assertRefused(self.call("--dump", self.write("m.mps", text)), 18, "a second set")

    def test_aRowGivenTwiceIsStillSaidToBe(self):
        self.assertRefused(self.call("--dump", self.write("m.mps", MODEL.replace(" rhs g 1 l 9", " s1 g 1 l 9\n s2 g 7"))), 13, "twice in RHS")

    def test_oneSetIsReadHoweverItsLinesAreWritten(self):
        """Healthy: lines without the name of the set before, between and after lines with it, a
        section that comes twice, sets named like the section, a row or a column, and types
        that take no number with and without one. All of them are the same model."""
        wanted = self.dump(MODEL)
        for edits in (((" rhs g 1 l 9", " g 1\n rhs l 9"),), ((" rhs g 1 l 9", " rhs g 1\n l 9"),), ((" rhs g 1 l 9", " g 1 l 9"),),
                      ((" rhs g 1 l 9", " RHS g 1 l 9"), (" rng g 3", " RHS g 3"), ("bnd", "RHS")),
                      ((" rhs g 1 l 9", " g g 1 l 9"), ("bnd", "x")), ((" rhs g 1 l 9", " g g 1\n g l 9"), ("bnd", "y")),
                      ((" UP bnd y 4", " UP y 4"),), ((" UP bnd x 4", " UP x 4"),),
                      ((" UP bnd y 4", " FR bnd y\n LO bnd y 0\n UP y 4"),), ((" UP bnd y 4", " PL bnd y 0\n MI y\n LO y 0\n UP bnd y 4"),),
                      ((" UP bnd y 4", " FR y 0\n LO bnd y 0\n UP bnd y 4"),),
                      (("ENDATA", "RHS\n rhs cost 0\nBOUNDS\n LO bnd y 0\nENDATA"),),
                      ((" UP bnd x 4\n UP bnd y 4\n", " UP           x                   4\n UP bnd       y                   4\n"),)):
            with self.subTest(edits):
                text = MODEL
                for old, new in edits:
                    self.assertIn(old, text)
                    text = text.replace(old, new)
                self.assertEqual(self.dump(text), wanted)

    def test_anUpperBoundBelowZeroRemovesTheLowerBoundForUPOnly(self):
        """What the header says, and what the package's reader does: UP does, UI does not."""
        for kind, wanted in (("UP", "(-inf, -5]"), ("UI", "[0, -5] integer")):
            self.assertIn(f"column y {wanted}\n", self.dump(MODEL.replace(" UP bnd y 4", f" {kind} bnd y -5")))


if __name__ == "__main__":
    unittest.main()
